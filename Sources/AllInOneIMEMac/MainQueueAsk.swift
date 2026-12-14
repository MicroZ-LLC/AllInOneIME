import Foundation
import os

/// Work asked of the main thread from another that can't wait for it long (0.7.8: the key tap's thread, which every key
/// of every app waits on): the main thread gets `limit` to start it; past that the asker goes on without an answer, and
/// the work never runs (the main thread runs `late` in its place, once it gets to it). Work the main thread started in
/// time is waited for to its end, so that what it did (a key it took) and what the asker does next agree.
public enum MainQueueAsk {
    private enum Phase: Sendable { case waiting, started, gaveUp }

    /// `work`'s answer on the main thread: at once on the main thread itself; from another, nil when the main thread
    /// didn't start it within `limit` seconds.
    public static func ask<T: Sendable>(within limit: TimeInterval, late: @escaping @Sendable @MainActor () -> Void = {},
                                        _ work: @escaping @Sendable @MainActor () -> T) -> T? {
        if Thread.isMainThread { return MainActor.assumeIsolated { work() } }
        let phase = OSAllocatedUnfairLock(initialState: Phase.waiting)
        let answer = OSAllocatedUnfairLock<T?>(initialState: nil)
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.main.async {
            let starts = phase.withLock { phase in
                guard phase == .waiting else { return false }
                phase = .started
                return true
            }
            guard starts else { return MainActor.assumeIsolated { late() } }
            let result = MainActor.assumeIsolated { work() }
            answer.withLock { $0 = result }
            done.signal()
        }
        if done.wait(timeout: .now() + limit) == .timedOut {
            let gaveUp = phase.withLock { phase in
                guard phase == .waiting else { return false }
                phase = .gaveUp
                return true
            }
            if gaveUp { return nil }
            // Started in time: its end waited for, on the asking thread (never the main one: answered above).
            // swiftlint:disable:next blocking_call
            done.wait()
        }
        return answer.withLock { $0 }
    }
}
