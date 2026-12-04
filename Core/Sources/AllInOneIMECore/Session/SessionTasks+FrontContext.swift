import Foundation

// MARK: - What is in front: the web page, the window

extension SessionTasks {
    /// The web page (`PageSource.reader`): a blocking read of up to seconds, on a queue of its own rather than the pool
    /// (`offThePool`), answered even once the field is gone. Its id: what `TaskUpdate.page` answers.
    public func readPage(_ read: @escaping @Sendable () -> PageContext?) -> TaskID {
        start(nil) { post in post(.page(await Self.offThePool(read))) }
    }

    /// The window in front for request `id` (`SessionServices.frontContext`). `read` blocks (Accessibility, up to seconds):
    /// it runs off the pool (`offThePool`), waited for at most `FrontContext.timeout`, a screenshot's rule (one not over by
    /// then is left to end on its own). The answer: `TaskUpdate.front`. Only its kind and length are logged, never its text.
    public func readFront(_ read: @escaping @Sendable () -> FrontContext?, id: Int) {
        let started = Date()
        start(nil) { post in
            do {
                let context = try await ScreenText.firstOf(seconds: FrontContext.timeout) { await Self.offThePool(read) }
                let length = context?.text(limit: .max).count ?? 0, seconds = String(format: "%.2f", Date().timeIntervalSince(started))
                Self.log.notice("front context \(id): \(context?.kind ?? "nothing readable"), \(length) chars in \(seconds)s")
                post(.front(context, timedOut: false, request: id))
            } catch {
                Self.log.notice("front context \(id): not read in time")
                post(.front(nil, timedOut: true, request: id))
            }
        }
    }

    /// `work`'s result, worked out on a global queue: it blocks, and the pool's threads are few.
    static func offThePool<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async { continuation.resume(returning: work()) }
        }
    }
}
