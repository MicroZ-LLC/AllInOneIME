import Foundation
import os

/// When the main thread stops answering, and when it answers again: what `MainThreadWatchdog` decides on each tick, by
/// the times it is given (any clock that only goes forward). One ping in flight at a time; a stall is told when the ping
/// reaches a stage (`limit`, then each of `again`: its stack then may show what it waits on by now), and its
/// end once, when that ping is answered; a ping answered after `brief` or more, never told as a stall, is told as slow.
public struct StallWatch: Sendable, Equatable {
    public enum Event: Sendable, Equatable {
        /// No answer for `seconds`, the ping still waiting.
        case stalled(seconds: TimeInterval)
        /// Answered again after `seconds` without answering.
        case recovered(seconds: TimeInterval)
        /// Answered after `seconds` (at least `brief`), never told as stalled.
        case slow(seconds: TimeInterval)
    }

    public let limit: TimeInterval
    /// The waits past which a stall already told is told again, the shortest first (each more than `limit`).
    public let again: [TimeInterval]
    /// The shortest wait told as slow; nil: none is.
    public let brief: TimeInterval?
    /// Last progress on the main thread while awake. Nil while the run loop waits for input.
    fileprivate var busySince: TimeInterval?
    /// Start of the current wait, including work already in progress when the ping was sent.
    public private(set) var sent: TimeInterval?
    /// How many of the stall's stages (`limit`, then `again`'s) were told for the wait for `sent`.
    public private(set) var stagesTold = 0

    /// The input method's (0.7.8's audit, after a freeze): a wait of a quarter second told as slow, a stall told at
    /// 1 s, and again at 10 and 30 s.
    public static let standard = StallWatch(limit: 1, again: [10, 30], brief: 0.25)

    public init(limit: TimeInterval, again: [TimeInterval] = [], brief: TimeInterval? = nil) {
        (self.limit, self.again, self.brief) = (limit, again, brief)
    }

    /// Whether the wait for `sent` was told as a stall.
    public var told: Bool { stagesTold > 0 }

    /// A tick at `now`: whether to send a ping (none waiting), and the stall to tell (once per stage).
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

    /// The ping answered at `now`: the stall's end if one was told, or if the wait reached `limit` before a tick told it
    /// (by how long it took, not by the ticks); else a slow answer if it took `brief` or more.
    public mutating func answered(now: TimeInterval) -> Event? {
        guard let sent else { return nil }
        defer { (self.sent, stagesTold) = (nil, 0) }
        if told || reached(limit, after: now - sent) { return .recovered(seconds: now - sent) }
        guard let brief, now - sent >= brief else { return nil }
        return .slow(seconds: now - sent)
    }

    /// Whether a wait of `elapsed` reached `stage`. The original single limit allowed an answer exactly at the limit;
    /// stages are deadlines.
    private func reached(_ stage: TimeInterval, after elapsed: TimeInterval) -> Bool {
        again.isEmpty ? elapsed > stage : elapsed >= stage
    }
}

/// A watch on the main thread (0.7.8, after a hang that froze typing in every app for minutes): a timer on a utility
/// queue of its own sends the main queue a ping each tick; when one waits past the watch's limit, the stall is logged
/// with the main thread's stack as it waits (`MainThreadStack`) and the top frames of every other thread of the process
/// (`ThreadTops`: the one the main thread waits for may be among them), again past each later stage, and its end when the
/// main thread answers, with how long it took; a wait answered under the limit but past `brief` is logged as slow, without
/// a stack. The main thread only notes the time it answered; nothing is ever stopped, killed or waited on.
public final class MainThreadWatchdog: Sendable {
    private let watch: OSAllocatedUnfairLock<StallWatch>
    private let timer: DispatchSourceTimer
    private let clock: @Sendable () -> TimeInterval
    private let report: @Sendable (String) -> Void
    private let stalled: @Sendable ([String]) -> Void
    private let stack: MainThreadStack

    /// Starts watching with `watch` (`StallWatch.standard`: the input method's), a tick each `interval`; made on the main
    /// thread (`MainThreadStack` takes its stack from the thread it is made on). `report` gets each line to log, on the
    /// watchdog's queue or (a stall's end, a slow answer) the main thread; `stalled` each stall, at its first stage, with
    /// the main thread's frames as it waits, on the watchdog's queue (`@reportissue`'s recent problems).
    @MainActor
    public init(watch: StallWatch, every interval: TimeInterval = 1,
                clock: @escaping @Sendable () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
                report: @escaping @Sendable (String) -> Void, stalled: @escaping @Sendable ([String]) -> Void = { _ in }) {
        self.watch = OSAllocatedUnfairLock(initialState: watch)
        timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "com.allinoneime.inputmethod.main-watchdog", qos: .utility))
        (self.clock, self.report, self.stalled, stack) = (clock, report, stalled, MainThreadStack())
        // A quarter of the tick's leeway (250 ms on the 1 s tick): the system can wake it with others, and a stall is
        // still told within its limit and a tick.
        timer.schedule(deadline: .now() + interval, repeating: interval, leeway: .milliseconds(Int(interval * 250)))
        // Sendable: made here on the main actor, an isolated closure would trap on the watchdog's queue.
        timer.setEventHandler { @Sendable [weak self] in self?.tick() }
        if watch.brief != nil { observeProgress() }
        timer.resume()
    }

    /// Starts watching with a `StallWatch(limit:again:brief:)`.
    @MainActor
    public convenience init(limit: TimeInterval = 2, again: [TimeInterval] = [], brief: TimeInterval? = nil,
                            every interval: TimeInterval = 1,
                            clock: @escaping @Sendable () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
                            report: @escaping @Sendable (String) -> Void, stalled: @escaping @Sendable ([String]) -> Void = { _ in }) {
        self.init(watch: StallWatch(limit: limit, again: again, brief: brief), every: interval, clock: clock, report: report,
                  stalled: stalled)
    }

    deinit { timer.cancel() }

    /// A ping can land near the end of a short stall. Count from the last sign of progress in the current
    /// run-loop turn, excluding idle time. Once a ping is pending its start is fixed until the answer comes.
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

    /// On the watchdog's queue: a ping sent, or a stall told.
    private func tick() {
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
                if let event { self.report(Self.line(event)) }
            }
        }
        guard let event else { return }
        // The line first: reading the stack's symbols waits on dyld's lock, which the stalled thread may hold.
        report(Self.line(event))
        let frames = MainThreadStack.symbols(stack.addresses())
        for chunk in ExceptionLog.chunked(["main thread stack while stalled (\(frames.count) frames):"] + frames) { report(chunk) }
        // The others: the main thread may wait for one of them (a lock it holds, a reply it hasn't sent).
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
