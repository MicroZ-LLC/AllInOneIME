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

    /// Only taking the snapshot needs the main thread. AppKit runs a modal loop awaiting the reply to terminate.
    public static func run(_ jobs: [Job], snapshot: (@MainActor @Sendable () -> [Job])? = nil,
                           completion: @escaping Job) {
        let group = DispatchGroup()
        let queue = DispatchQueue.global(qos: .userInitiated)
        for job in jobs { queue.async(group: group, execute: job) }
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
