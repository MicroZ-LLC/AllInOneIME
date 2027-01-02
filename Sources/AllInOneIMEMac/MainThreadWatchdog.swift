import Foundation
import os

public struct StallWatch: Sendable, Equatable {
    public enum Event: Sendable, Equatable {
        case stalled(seconds: TimeInterval)
        case recovered(seconds: TimeInterval)
        case slow(seconds: TimeInterval)
    }

    public let limit: TimeInterval
    public let again: [TimeInterval]
    public let brief: TimeInterval?
    fileprivate var busySince: TimeInterval?
    public private(set) var sent: TimeInterval?
    public private(set) var stagesTold = 0

    public static let standard = StallWatch(limit: 1, again: [10, 30], brief: 0.25)

    public init(limit: TimeInterval, again: [TimeInterval] = [], brief: TimeInterval? = nil) {
        (self.limit, self.again, self.brief) = (limit, again, brief)
    }

    public var told: Bool { stagesTold > 0 }

    public mutating func tick(now: TimeInterval) -> (send: Bool, event: Event?) {
        guard let sent else {
            self.sent = busySince ?? now
            return (true, nil)
        }
        let stages = [limit] + again
        let elapsed = now - sent, previous = stagesTold
        while stagesTold < stages.count, reached(stages[stagesTold], after: elapsed) { stagesTold += 1 }
        return (false, stagesTold > previous ? .stalled(seconds: elapsed) : nil)
    }

    public mutating func answered(now: TimeInterval) -> Event? {
        guard let sent else { return nil }
        defer { (self.sent, stagesTold) = (nil, 0) }
        if told || reached(limit, after: now - sent) { return .recovered(seconds: now - sent) }
        guard let brief, now - sent >= brief else { return nil }
        return .slow(seconds: now - sent)
    }

    private func reached(_ stage: TimeInterval, after elapsed: TimeInterval) -> Bool {
        again.isEmpty ? elapsed > stage : elapsed >= stage
    }
}

public final class MainThreadWatchdog: Sendable {
    private let watch: OSAllocatedUnfairLock<StallWatch>
    private let timer: DispatchSourceTimer
    private let clock: @Sendable () -> TimeInterval
    private let report: @Sendable (String) -> Void
    private let stalled: @Sendable ([String]) -> Void
    private let stack: MainThreadStack
    private let interval: TimeInterval
    private let rest: OSAllocatedUnfairLock<WatchRest>

    @MainActor
    public init(watch: StallWatch, every interval: TimeInterval = 1,
                clock: @escaping @Sendable () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
                report: @escaping @Sendable (String) -> Void, stalled: @escaping @Sendable ([String]) -> Void = { _ in }) {
        self.watch = OSAllocatedUnfairLock(initialState: watch)
        self.interval = interval
        rest = OSAllocatedUnfairLock(initialState: WatchRest(insideRunLoop: CFRunLoopCopyCurrentMode(CFRunLoopGetMain()) != nil))
        timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "com.allinoneime.inputmethod.main-watchdog", qos: .utility))
        (self.clock, self.report, self.stalled, stack) = (clock, report, stalled, MainThreadStack())
        scheduleTicks()
        timer.setEventHandler { @Sendable [weak self] in self?.tick() }
        if watch.brief != nil {
            observeProgress()
            observeSleep()
        }
        timer.resume()
    }

    @MainActor
    public convenience init(limit: TimeInterval = 2, again: [TimeInterval] = [], brief: TimeInterval? = nil,
                            every interval: TimeInterval = 1,
                            clock: @escaping @Sendable () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
                            report: @escaping @Sendable (String) -> Void, stalled: @escaping @Sendable ([String]) -> Void = { _ in }) {
        self.init(watch: StallWatch(limit: limit, again: again, brief: brief), every: interval, clock: clock, report: report,
                  stalled: stalled)
    }

    deinit { timer.cancel() }

    @MainActor
    private func observeProgress() {
        watch.withLock { $0.busySince = clock() }
        let activities: CFRunLoopActivity = [.entry, .beforeSources, .beforeWaiting, .afterWaiting, .exit]
        let observer = CFRunLoopObserverCreateWithHandler(nil, activities.rawValue, true, 0) { [weak self] observer, phase in
            guard let self else { return CFRunLoopObserverInvalidate(observer) }
            self.watch.withLock { $0.busySince = phase == .beforeWaiting ? nil : self.clock() }
        }
        CFRunLoopAddObserver(CFRunLoopGetCurrent(), observer, .commonModes)
    }

    @MainActor
    private func observeSleep() {
        observeMainLoop([.entry, .afterWaiting], order: .min) { watchdog, phase in
            watchdog.rest.withLock { if phase == .entry ? $0.entered() : $0.wokeUp() { watchdog.scheduleTicks() } }
        }
        observeMainLoop(.exit, order: .max) { watchdog, _ in watchdog.rest.withLock { $0.exited() } }
        observeMainLoop(.beforeWaiting, order: .max) { watchdog, _ in watchdog.rest.withLock { $0.fellAsleep() } }
    }

    @MainActor
    private func observeMainLoop(_ activities: CFRunLoopActivity, order: CFIndex,
                                 _ body: @escaping (MainThreadWatchdog, CFRunLoopActivity) -> Void) {
        let observer = CFRunLoopObserverCreateWithHandler(nil, activities.rawValue, true, order) { [weak self] observer, phase in
            guard let self else { return CFRunLoopObserverInvalidate(observer) }
            body(self, phase)
        }
        CFRunLoopAddObserver(CFRunLoopGetCurrent(), observer, .commonModes)
    }

    private func scheduleTicks() {
        timer.schedule(deadline: .now() + interval, repeating: interval, leeway: .milliseconds(Int(interval * 250)))
    }

    private func restsWhileMainSleeps() -> Bool {
        rest.withLock { rest in
            guard rest.startsNow() else { return false }
            timer.schedule(deadline: .distantFuture)
            return true
        }
    }

    private func tick() {
        guard !restsWhileMainSleeps() else { return }
        let (send, event, first) = watch.withLock { watch in
            let told = watch.told
            let (send, event) = watch.tick(now: clock())
            return (send, event, !told)
        }
        if send {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let event = self.watch.withLock { watch in
                    let now = self.clock()
                    if watch.brief != nil { watch.busySince = now }
                    return watch.answered(now: now)
                }
                self.rest.withLock { $0.answered() }
                if let event { self.report(Self.line(event)) }
            }
        }
        guard let event else { return }
        report(Self.line(event))
        let frames = MainThreadStack.symbols(stack.addresses())
        for chunk in ExceptionLog.chunked(["main thread stack while stalled (\(frames.count) frames):"] + frames) { report(chunk) }
        let others = ThreadTops.read().filter { !$0.isMain }
        let header = "other threads while the main one is stalled (\(others.count) threads):"
        for chunk in ExceptionLog.chunked([header] + ThreadTops.lines(others)) { report(chunk) }
        if first { stalled(frames) }
    }

    static func line(_ event: StallWatch.Event) -> String {
        switch event {
        case .stalled(let seconds): String(format: "main thread stalled: no answer for %.1f s", seconds)
        case .recovered(let seconds): String(format: "main thread answers again after %.1f s", seconds)
        case .slow(let seconds): String(format: "main thread was slow: answered after %.2f s", seconds)
        }
    }
}
