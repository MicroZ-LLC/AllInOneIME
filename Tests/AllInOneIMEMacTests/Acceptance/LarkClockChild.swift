enum LarkClockChild {
    static let source = #"""

final class WVClock: @unchecked Sendable {
    static let shared = WVClock()
    private static let overshoot: TimeInterval = 0.002

    private struct Event {
        var after: TimeInterval
        var run: () -> Void
    }

    private let lock = NSLock()
    private var time = ProcessInfo.processInfo.systemUptime
    private var reader: pthread_t?
    private var app = ""
    private var held: (() -> Bool)?
    private var afterStart: [Event] = [], afterSwitch: [Event] = []
    private var startedAt: TimeInterval?, switchedAt: TimeInterval?
    private var awaitedSwitch = false

    var now: TimeInterval { lock.withLock { time } }

    func install(app: String) {
        self.app = app
        let uptime = #selector(getter: ProcessInfo.systemUptime), sleep = #selector(Thread.sleep(forTimeInterval:))
        guard let uptimeMethod = class_getInstanceMethod(object_getClass(ProcessInfo.processInfo), uptime),
              let sleepMethod = class_getClassMethod(Thread.self, sleep) else { WVClock.fail("no uptime or sleep to replace") }
        let told: @convention(block) (AnyObject) -> TimeInterval = { _ in WVClock.shared.now }
        method_setImplementation(uptimeMethod, imp_implementationWithBlock(told))
        let slept: @convention(block) (AnyObject, TimeInterval) -> Void = { _, seconds in WVClock.shared.sleep(seconds) }
        method_setImplementation(sleepMethod, imp_implementationWithBlock(slept))
        guard ProcessInfo.processInfo.systemUptime == now else { WVClock.fail("the uptime isn't the test's clock") }
    }

    func onceSwitched(after seconds: TimeInterval, _ run: @escaping () -> Void) {
        lock.withLock { Self.insert(Event(after: seconds, run: run), in: &afterSwitch) }
    }

    func onceStarted(after seconds: TimeInterval, _ run: @escaping () -> Void) {
        lock.withLock { Self.insert(Event(after: seconds, run: run), in: &afterStart) }
    }

    func hold(while held: @escaping () -> Bool) { self.held = held }

    func startReader() {
        let before = now
        lock.withLock { reader = pthread_self() }
        Thread.sleep(forTimeInterval: 0)
        guard now > before else { WVClock.fail("a sleep doesn't move the test's clock") }
        lock.withLock { startedAt = time }
    }

    static func probing(_ bundleID: String) -> Bool {
        let branded = Mirror(reflecting: AllInOneIMEInputController.chromiumApps).children.first { $0.label == "branded" }?.value
        let probing = branded.flatMap { Mirror(reflecting: $0).children.first { $0.label == "probing" }?.value as? Set<String> }
        return probing?.contains(bundleID) ?? false
    }

    static func really(_ seconds: Double, until done: () -> Bool) {
        let limit = clock_gettime_nsec_np(CLOCK_UPTIME_RAW) + UInt64(seconds * 1e9)
        while !done(), clock_gettime_nsec_np(CLOCK_UPTIME_RAW) < limit { usleep(500) }
    }

    private static func insert(_ event: Event, in events: inout [Event]) {
        let place = events.firstIndex { $0.after > event.after } ?? events.endIndex
        events.insert(event, at: place)
    }

    private static func fail(_ why: String) -> Never {
        print("KV\tFAIL\t" + Data(why.utf8).base64EncodedString())
        fflush(stdout)
        exit(3)
    }

    private func sleep(_ seconds: TimeInterval) {
        guard lock.withLock({ reader }).map({ pthread_equal($0, pthread_self()) != 0 }) == true else {
            usleep(UInt32(max(0, seconds) * 1_000_000))
            return
        }
        letTheBackgroundFinish(before: seconds)
        let target = now + seconds + Self.overshoot
        while let run = next(by: target) { run() }
        lock.withLock { time = target }
    }

    private func letTheBackgroundFinish(before seconds: TimeInterval) {
        guard held?() != true else { return }
        Self.really(10) { !Self.probing(WV.clockedApp) }
        guard lock.withLock({ switchedAt }) == nil else { return }
        let polls = seconds >= 0.05
        if polls, !awaitedSwitch {
            awaitedSwitch = true
            Self.really(5) { switchedOn }
        }
        if switchedOn { lock.withLock { switchedAt = time } }
    }

    private var switchedOn: Bool { Self.enhancedSets(app).contains("true") }

    static func enhancedSets(_ app: String) -> [String] {
        guard let pointer = wvCalls() else { return [] }
        defer { free(pointer) }
        let prefix = "set|\(app)|AXEnhancedUserInterface|"
        return String(cString: pointer).split(separator: "\n").filter { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count).prefix { $0 != "|" }) }
    }

    private func next(by target: TimeInterval) -> (() -> Void)? {
        lock.withLock {
            let started = startedAt.flatMap { start in afterStart.first.map { start + $0.after } } ?? .infinity
            let switched = switchedAt.flatMap { start in afterSwitch.first.map { start + $0.after } } ?? .infinity
            guard min(started, switched) <= target else { return nil }
            time = max(time, min(started, switched))
            return started <= switched ? afterStart.removeFirst().run : afterSwitch.removeFirst().run
        }
    }
}

extension WV {
    nonisolated(unsafe) static var clockedApp = ""

    static func useTestClock(for bundleID: String) {
        clockedApp = bundleID
        WVClock.shared.install(app: appElement)
    }

    static func pumpUntilThePageIsLetGo() {
        let app = appElement
        guard WVClock.enhancedSets(app).contains("true") else {
            pump(0.8)
            return
        }
        pump(2) { WVClock.enhancedSets(app).last == "false" }
        pump(0.05)
    }
}

"""#
}
