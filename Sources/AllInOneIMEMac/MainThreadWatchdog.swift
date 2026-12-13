import Foundation
import os

/// When the main thread stops answering, and when it answers again: what `MainThreadWatchdog` decides on each tick, by
/// the times it is given (any clock that only goes forward). One ping in flight at a time; a stall is told once, when
/// the ping has waited more than `limit`, and its end once, when that ping is answered.
public struct StallWatch: Sendable, Equatable {
    public enum Event: Sendable, Equatable {
        /// No answer for `seconds` (more than `limit`), the ping still waiting.
        case stalled(seconds: TimeInterval)
        /// Answered again after `seconds` without answering.
        case recovered(seconds: TimeInterval)
    }

    public let limit: TimeInterval
    /// When the ping waiting for its answer was sent; nil: none waiting.
    public private(set) var sent: TimeInterval?
    /// Whether the wait for `sent` was told as a stall.
    public private(set) var told = false

    public init(limit: TimeInterval) { self.limit = limit }

    /// A tick at `now`: whether to send a ping (none waiting), and the stall to tell (once per stall).
    public mutating func tick(now: TimeInterval) -> (send: Bool, event: Event?) {
        guard let sent else {
            self.sent = now
            return (true, nil)
        }
        guard !told, now - sent > limit else { return (false, nil) }
        told = true
        return (false, .stalled(seconds: now - sent))
    }

    /// The ping answered at `now`: the stall's end if one was told.
    public mutating func answered(now: TimeInterval) -> Event? {
        guard let sent else { return nil }
        defer { (self.sent, told) = (nil, false) }
        return told ? .recovered(seconds: now - sent) : nil
    }
}

/// A watch on the main thread (0.7.8, after a hang that froze typing in every app for minutes): a timer on a utility
/// queue of its own sends the main queue a ping each second; when one waits more than two seconds, the stall is logged
/// once, with the main thread's stack as it waits (`MainThreadStack`), and again when the main thread answers, with how
/// long it took. The main thread only notes the time it answered; nothing is ever stopped, killed or waited on.
public final class MainThreadWatchdog: Sendable {
    private let watch: OSAllocatedUnfairLock<StallWatch>
    private let timer: DispatchSourceTimer
    private let clock: @Sendable () -> TimeInterval
    private let report: @Sendable (String) -> Void
    private let stalled: @Sendable ([String]) -> Void
    private let stack: MainThreadStack

    /// Starts watching; made on the main thread (`MainThreadStack` takes its stack from the thread it is made on).
    /// `report` gets each line to log, on the watchdog's queue or (a stall's end) the main thread; `stalled` each stall
    /// told, with the main thread's frames as it waits, on the watchdog's queue (`@reportissue`'s recent problems).
    @MainActor
    public init(limit: TimeInterval = 2, every interval: TimeInterval = 1,
                clock: @escaping @Sendable () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
                report: @escaping @Sendable (String) -> Void, stalled: @escaping @Sendable ([String]) -> Void = { _ in }) {
        watch = OSAllocatedUnfairLock(initialState: StallWatch(limit: limit))
        timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "com.allinoneime.inputmethod.main-watchdog", qos: .utility))
        (self.clock, self.report, self.stalled, stack) = (clock, report, stalled, MainThreadStack())
        // A quarter of the tick's leeway (250 ms on the 1 s tick): the system can wake it with others, and a stall is
        // still told within its limit and a tick.
        timer.schedule(deadline: .now() + interval, repeating: interval, leeway: .milliseconds(Int(interval * 250)))
        // Sendable: made here on the main actor, an isolated closure would trap on the watchdog's queue.
        timer.setEventHandler { @Sendable [weak self] in self?.tick() }
        timer.resume()
    }

    deinit { timer.cancel() }

    /// On the watchdog's queue: a ping sent, or a stall told.
    private func tick() {
        let (send, event) = watch.withLock { $0.tick(now: clock()) }
        if send {
            DispatchQueue.main.async { [weak self] in
                guard let self, let event = self.watch.withLock({ $0.answered(now: self.clock()) }) else { return }
                self.report(Self.line(event))
            }
        }
        guard let event else { return }
        // The line first: reading the stack's symbols waits on dyld's lock, which the stalled thread may hold.
        report(Self.line(event))
        let frames = MainThreadStack.symbols(stack.addresses())
        for chunk in ExceptionLog.chunked(["main thread stack while stalled (\(frames.count) frames):"] + frames) { report(chunk) }
        stalled(frames)
    }

    static func line(_ event: StallWatch.Event) -> String {
        switch event {
        case .stalled(let seconds): String(format: "main thread stalled: no answer for %.1f s", seconds)
        case .recovered(let seconds): String(format: "main thread answers again after %.1f s", seconds)
        }
    }
}
