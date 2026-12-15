import Foundation
import os

/// The tap's deadline covers the whole request, including synchronous calls into a client. Work already running
/// may finish after the tap gives up. Work still queued at the deadline is replaced by `late`.
public enum MainQueueAsk {
    /// Answered directly on the main thread. From another thread, nil if no answer came within `limit` seconds.
    public static func ask<T: Sendable>(within limit: TimeInterval, late: @escaping @Sendable @MainActor () -> Void = {},
                                        _ work: @escaping @Sendable @MainActor () -> T) -> T? {
        if Thread.isMainThread { return MainActor.assumeIsolated { work() } }
        let deadline = DispatchTime.now() + limit
        let answer = OSAllocatedUnfairLock<T?>(initialState: nil)
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.main.async {
            guard DispatchTime.now() < deadline else { return late() }
            let result = work()
            guard DispatchTime.now() < deadline else { return }
            answer.withLock { $0 = result }
            done.signal()
        }
        guard done.wait(timeout: deadline) == .success else { return nil }
        return answer.withLock { $0 }
    }
}
