enum PackSwitchStandIns {
    static let swift = #"""
    import AllInOneIMECore
    import AllInOneIMEMac
    import Dispatch
    import Foundation
    import os

    let log = Logger(subsystem: "com.allinoneime.tests.packs", category: "child")

    extension Notification.Name {
        static let allInOneIMEConfigChanged = Notification.Name("AllInOneIMEConfigChanged")
    }

    final class ChildClock: @unchecked Sendable {
        private struct Sleeper {
            let id: UUID
            let due: TimeInterval
            let wakesATask: @Sendable () -> Bool
        }

        static let shared = ChildClock()
        private let lock = NSLock()
        private var uptime: TimeInterval = 100_000
        private var asleep: TimeInterval = 0
        private var sleepers: [Sleeper] = []

        var now: TimeInterval { lock.withLock { uptime } }
        var date: TimeInterval { lock.withLock { 800_000_000 + uptime + asleep } }

        func closeTheLid(for seconds: TimeInterval) { lock.withLock { asleep += seconds } }

        func wake(after delay: TimeInterval, id: UUID = UUID(), _ wakesATask: @escaping @Sendable () -> Bool) {
            lock.withLock { sleepers.append(Sleeper(id: id, due: uptime + delay, wakesATask: wakesATask)) }
            Trace.touch()
        }

        func drop(_ id: UUID) { lock.withLock { sleepers.removeAll { $0.id == id } } }

        func advance(by seconds: TimeInterval) -> Int {
            let end = now + seconds
            var tasks = 0
            while let next = next(until: end) {
                if next.wakesATask() { tasks += 1 }
            }
            lock.withLock { uptime = max(uptime, end) }
            return tasks
        }

        private func next(until end: TimeInterval) -> Sleeper? {
            lock.withLock {
                let due = sleepers.indices.filter { sleepers[$0].due <= end }
                guard let first = due.min(by: { sleepers[$0].due < sleepers[$1].due }) else { return nil }
                uptime = max(uptime, sleepers[first].due)
                return sleepers.remove(at: first)
            }
        }
    }

    enum Trace {
        private static let lock = NSLock()
        private static var touches = 0

        static var count: Int { lock.withLock { touches } }
        static func touch() { lock.withLock { touches += 1 } }

        static func add(_ event: String) {
            touch()
            print("EVENT \(Int(ChildClock.shared.now - 100_000)) s: \(event)")
            fflush(stdout)
        }
    }

    final class ProcessInfo: @unchecked Sendable {
        static let processInfo = ProcessInfo()
        var systemUptime: TimeInterval { ChildClock.shared.now }
    }

    extension Date {
        init() { self.init(timeIntervalSinceReferenceDate: ChildClock.shared.date) }
    }

    final class DispatchQueue: @unchecked Sendable {
        static let main = DispatchQueue(Dispatch.DispatchQueue.main)
        static func global(qos: DispatchQoS.QoSClass = .default) -> DispatchQueue { DispatchQueue(Dispatch.DispatchQueue.global(qos: qos)) }
        private let queue: Dispatch.DispatchQueue

        private init(_ queue: Dispatch.DispatchQueue) { self.queue = queue }

        func async(execute work: @escaping @Sendable () -> Void) { queue.async(execute: work) }

        func asyncAfter(deadline: DispatchTime, execute work: @escaping @MainActor () -> Void) {
            let ahead = (Double(deadline.uptimeNanoseconds) - Double(DispatchTime.now().uptimeNanoseconds)) / 1_000_000_000
            ChildClock.shared.wake(after: (ahead * 10).rounded(.up) / 10) {
                Task { @MainActor in work() }
                return false
            }
        }
    }

    private final class ChildSleep: @unchecked Sendable {
        private let lock = NSLock()
        private var sleeping: CheckedContinuation<Void, Never>?
        private var over = false

        func begin(_ continuation: CheckedContinuation<Void, Never>, setTheClock: () -> Void) {
            let isOver = lock.withLock { () -> Bool in
                if !over {
                    sleeping = continuation
                    setTheClock()
                }
                return over
            }
            if isOver { continuation.resume() }
        }

        @discardableResult
        func end() -> Bool {
            let waiting = lock.withLock { () -> CheckedContinuation<Void, Never>? in
                defer { (sleeping, over) = (nil, true) }
                return sleeping
            }
            waiting?.resume()
            return waiting != nil
        }
    }

    extension Task where Success == Never, Failure == Never {
        @MainActor static func sleep(for duration: Duration, tolerance: Duration) async throws {
            let parts = duration.components
            let seconds = Double(parts.seconds) + Double(parts.attoseconds) / 1e18
            let (sleep, id) = (ChildSleep(), UUID())
            await withTaskCancellationHandler {
                await withCheckedContinuation { continuation in
                    sleep.begin(continuation) { ChildClock.shared.wake(after: seconds, id: id) { sleep.end() } }
                }
            } onCancel: {
                sleep.end()
                ChildClock.shared.drop(id)
            }
            Trace.touch()
            try checkCancellation()
        }

        static func sleep(for duration: Duration) async throws { try await sleep(for: duration, tolerance: .zero) }
    }

    final class UserDefaults: @unchecked Sendable {
        static let standard = UserDefaults()
        static let argumentDomain = Foundation.UserDefaults.argumentDomain
        private let file = Places.home.appendingPathComponent("defaults.json")
        private let lock = NSLock()

        func string(forKey key: String) -> String? { lock.withLock { read()[key] } }
        func set(_ value: Any?, forKey key: String) { change { $0[key] = value as? String } }
        func removeObject(forKey key: String) { change { $0[key] = nil } }
        func volatileDomain(forName name: String) -> [String: Any] { [:] }
        func setVolatileDomain(_ domain: [String: Any], forName name: String) {}

        private func change(_ body: (inout [String: String]) -> Void) {
            lock.withLock {
                var values = read()
                body(&values)
                try? JSONEncoder().encode(values).write(to: file, options: .atomic)
            }
        }

        private func read() -> [String: String] {
            (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
        }
    }

    final class RimeService: @unchecked Sendable {
        struct Load {
            let version: String
            let at: TimeInterval
            let checksEverything: Bool
        }

        struct StartFailure: Error {}

        static let shared = RimeService()
        private(set) var isStarted = false
        private(set) var loads: [Load] = []
        private(set) var trials: [String] = []
        private(set) var failedStarts = 0
        var failsToStart = false
        var readyAfter: [String: TimeInterval] = [:]
        var deadSessions: [String: Int] = [:]
        var onLoad: (String) -> Void = { _ in }
        var onTrial: (String) -> Void = { _ in }
        private var typesNow = false

        var loaded: String { loads.last?.version ?? "none" }
        var takesKeys: Bool { loads.last.map { ChildClock.shared.now >= $0.at + readyAfter[$0.version, default: 2] } ?? false }

        var isReady: Bool {
            Trace.touch()
            return takesKeys
        }

        func start(sharedDataDir: URL, userDataDir: URL, logDir: URL, fullCheck: Bool, openCCDir: URL?) throws {
            guard !failsToStart else {
                failedStarts += 1
                Trace.add("Rime throws from its start")
                throw StartFailure()
            }
            isStarted = true
            load(checksEverything: fullCheck)
        }

        func redeploy() { load(checksEverything: true) }

        func types(_ scheme: PinyinScheme) -> Bool? {
            guard takesKeys else { return nil }
            trials.append(loaded)
            Trace.add("does \(loaded) type?")
            onTrial(loaded)
            if let left = deadSessions[loaded], left > 0 {
                deadSessions[loaded] = left - 1
                return nil
            }
            return typesNow
        }

        private func load(checksEverything: Bool) {
            let store = LanguagePackStore()
            let version = store.installed(.chinesePinyin)?.version ?? "none"
            typesNow = (try? String(contentsOf: store.folder(.chinesePinyin).appendingPathComponent(PackShelf.typesFile), encoding: .utf8)) == "yes"
            loads.append(Load(version: version, at: ChildClock.shared.now, checksEverything: checksEverything))
            Trace.add("Rime loads \(version)\(checksEverything ? ", checks everything" : "")")
            onLoad(version)
        }
    }

    final class RimeReadinessLogger {
        static let shared = RimeReadinessLogger()
        func start() {}
    }

    enum RimeFuzzy {
        static let schemaListWritten = false
        static func write(_ ids: [String], characters: ChineseCharacters, scheme: PinyinScheme, shapeCode: ShapeCode?) -> FuzzyPinyin.Outcome? {
            .unchanged
        }
    }

    enum LiveConfig {
        static var currentIfValid: Config? = {
            var config = Config.default
            config.setOrder([Language.chinese, .english])
            config.checkForUpdates = true
            return config
        }()
    }

    enum UpdateLocations {
        static var runningIsInstalled = true
    }

    @MainActor
    final class UpdateController {
        enum State {
            case idle
            case available(UpdateManifest)
            case installing(UpdateManifest)
        }

        static let shared = UpdateController()
        var state = State.idle
        var checksInBackground = true
        var lastKey = ChildClock.shared.now
        private(set) var asks = 0
        var onAsk: @MainActor () -> Void = {}

        func quiet() -> UpdateQuiet {
            asks += 1
            Trace.touch()
            var quiet = UpdateQuiet(lastKey: lastKey)
            quiet.transferring = LanguagePackManager.shared.isTransferring
            onAsk()
            return quiet
        }
    }
    """#
}
