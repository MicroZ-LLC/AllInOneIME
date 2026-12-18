import AllInOneIMECore
import AppKit

/// Quit jobs run independently. A stalled file write must not hold up stopping child processes.
public enum QuitCleanup {
    public typealias Job = @Sendable () -> Void
    private static let started = Locked(initialState: false)

    /// Quit and SIGTERM can race. Arm the watchdog once, even if the main thread is stuck.
    public static func begin() -> Bool {
        started.withLock {
            guard !$0 else { return false }
            $0 = true
            DispatchQueue.global().asyncAfter(deadline: .now() + 2) { _exit(0) }
            return true
        }
    }

    /// Writers registered to be waited for (`waitFor`), any thread.
    private static let drains = Locked<[Job]>(initialState: [])

    /// `drain` run by every quit with its jobs (`run`): a writer of the app's that registers itself once it has work
    /// (the input method's recent questions, `QuestionHistoryStore`), so the quit needn't name it. Within the watchdog's
    /// time, as every job. Any thread.
    public static func waitFor(_ drain: @escaping Job) {
        drains.withLock { $0.append(drain) }
    }

    /// Only taking the snapshot needs the main thread. AppKit runs a modal loop awaiting the reply to terminate. The
    /// writers registered (`waitFor`) run with `jobs`.
    public static func run(_ jobs: [Job], snapshot: (@MainActor @Sendable () -> [Job])? = nil,
                           completion: @escaping Job) {
        let group = DispatchGroup()
        let queue = DispatchQueue.global(qos: .userInitiated)
        for job in jobs + drains.withLock({ $0 }) { queue.async(group: group, execute: job) }
        if let snapshot {
            group.enter()
            RunLoop.main.perform(inModes: [.common, .modalPanel]) {
                let writes = MainActor.assumeIsolated { snapshot() }
                for write in writes { queue.async(group: group, execute: write) }
                group.leave()
            }
        }
        group.notify(queue: queue, execute: completion)
    }
}
