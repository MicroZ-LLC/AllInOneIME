import AllInOneIMECore
import AppKit

public enum QuitCleanup {
    public typealias Job = @Sendable () -> Void
    private static let started = Locked(initialState: false)

    public static func begin() -> Bool {
        started.withLock {
            guard !$0 else { return false }
            $0 = true
            DispatchQueue.global().asyncAfter(deadline: .now() + 2) { _exit(0) }
            return true
        }
    }

    private static let drains = Locked<[Job]>(initialState: [])

    public static func waitFor(_ drain: @escaping Job) {
        drains.withLock { $0.append(drain) }
    }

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
