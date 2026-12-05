import AllInOneIMETestSupport
import Foundation
import Testing

/// Acceptance tests for the menu bar panel's widgets (0.7.7), from the owner's decision, not from the code:
///
/// - The right column shows the Mac's real readings. CPU: the change in the host's CPU ticks between two samples,
///   busy over total, into 0…1; one sample alone gives none. Memory: used (app + wired + compressed) over the memory
///   installed, 0…1. Sampled every 2 s only while the panel is down and seen; the sparklines keep about the last minute
///   (`capacity` samples, the oldest dropped), in memory only.
/// - The clock and date: read again on each new minute, only while the panel is visible; no timer while it's closed.
/// - The battery from the injected sampler; none (nil) hides the battery ring, leaving CPU and memory. Since the panel
///   widgets' fixes (PanelWidgetsFixesAcceptanceTests) it's read off the main thread, at the start, every 30 s and on a
///   power source change, not with every 2 s sample: it's there a moment after the start, not at once.
/// - No new permission, setting, @ command or shortcut; nothing written, nothing sent.
/// - The week card's numbers come through `DashboardSources`; the states (loading, not allowed, failed, empty) still
///   draw; rows still open on a click and are removed by the right-click menu's / VoiceOver's Remove and a swipe.
/// - The new labels in Chinese and English (`tr`).
///
/// The app's executable can't be imported here. `ReadingsChild` compiles PanelSystemMetrics.swift alone with a program
/// driving `SystemMetrics` and `PanelClock` on a virtual run loop (an injected `PanelSchedule` whose time is advanced
/// by hand: no real waiting but for a moment's delivery of the battery to the main thread); `PanelChild` compiles all of Sources/AllInOneIME, main.swift's dispatch replaced, and
/// drives the real `FloatingPanel` with the self-test's stand-ins and a counting fake sampler, in an invisible window,
/// reading what it shows through its accessibility tree. Offline: nothing real is read but the Mac's own counters.
@Suite(.serialized)
struct PanelWidgetsAcceptanceTests {
    // MARK: - The readings and the clock

    @Test func theCPUIsBusyOverTotalTicksBetweenTwoSamplesAndNoneFromOneAlone() throws {
        try ReadingsChild.run("cpu")
    }

    @Test func aTickCounterThatDoesNotMoveGivesNoNaNAndNoCrash() throws {
        try ReadingsChild.run("flat")
    }

    @Test func memoryIsUsedOverInstalledIntoZeroToOne() throws {
        try ReadingsChild.run("memory")
    }

    @Test func theHistoryKeepsTheNewestSamplesOldestFirstAboutAMinute() throws {
        try ReadingsChild.run("history")
    }

    @Test func samplesEveryTwoSecondsOnlyBetweenStartAndStop() throws {
        try ReadingsChild.run("cadence")
    }

    @Test func reopenedTheCPUIsTheChangeSinceReopeningNotOverTheClosedTime() throws {
        try ReadingsChild.run("restart")
    }

    @Test func theBatteryIsWhatTheSamplerReads() throws {
        try ReadingsChild.run("battery")
    }

    @Test func theClockIsReadAgainOnTheMinuteBoundaryOfTheInjectedNow() throws {
        try ReadingsChild.run("clock")
    }

    @Test func aClockNeverStartedHasNoTimerAndStaysPut() throws {
        try ReadingsChild.run("clockIdle")
    }

    @Test func theMacsOwnCountersGiveSensibleReadings() throws {
        try ReadingsChild.run("real")
    }

    /// The readings and the clock run with a home, a temporary folder and a working folder of their own, all empty:
    /// they're still empty afterwards.
    @Test func theReadingsWriteNothingToDisk() throws {
        let fm = FileManager.default
        let root = TestScratch.temporary("panel-widgets-disk-\(UUID().uuidString)", isDirectory: true)
        let folders = ["home", "tmp", "work"].map { root.appendingPathComponent($0, isDirectory: true) }
        for folder in folders { try fm.createDirectory(at: folder, withIntermediateDirectories: true) }
        defer { try? fm.removeItem(at: root) }
        let environment = ["HOME": folders[0].path, "CFFIXED_USER_HOME": folders[0].path, "TMPDIR": folders[1].path + "/"]
        let result = try ReadingsChild.output("session", environment: environment, directory: folders[2])
        #expect(result.status == 0 && result.output.contains("READINGS PASS session"), "\(result.output)")
        for folder in folders {
            let left = try fm.contentsOfDirectory(atPath: folder.path)
            #expect(left.isEmpty, "\(folder.lastPathComponent) got \(left)")
        }
    }

    /// What reads the Mac uses no setting, no stored value, no file, no network and nothing that asks for a permission
    /// (comments aside).
    @Test func theReadingsUseNoSettingFileNetworkOrPermission() throws {
        let file = ReadingsChild.repository.appendingPathComponent("Sources/AllInOneIME/PanelSystemMetrics.swift")
        let code = try String(contentsOf: file, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false)
            .map { line -> Substring in
                guard let comment = line.range(of: "//") else { return line }
                return line[..<comment.lowerBound]
            }
            .joined(separator: "\n")
        let forbidden = ["UserDefaults", "LiveConfig", "Config.", "defaults", "FileManager", "FileHandle", ".write(",
                         "fopen", "URLSession", "URLRequest", "Process(", "NSEvent", "addGlobalMonitor", "AXIsProcessTrusted",
                         "requestAccess", "CGRequest", "AVCaptureDevice", "EKEventStore", "Keychain", "SecItem"]
        for token in forbidden {
            #expect(!code.contains(token), "PanelSystemMetrics.swift uses \(token)")
        }
    }

    // MARK: - The panel

    @Test func everyStateDrawsWithAFakeSampler() throws {
        let report = try PanelChild.report.get()
        for state in ["sample", "loading", "notDetermined", "denied", "failed", "notInstalled", "empty", "many", "swiped",
                      "darkChineseNoBattery", "darkChineseBattery"] {
            try PanelChild.expect(report, "draw.\(state)")
        }
        for state in ["loading", "notDetermined", "denied", "failed", "notInstalled", "empty", "many"] {
            try PanelChild.expect(report, "state.\(state)")
        }
    }

    @Test func noReadingAndNoTimerBeforeThePanelFirstDropsDown() throws {
        try PanelChild.expect(try PanelChild.report.get(), "idle.neverOpened")
    }

    @Test func droppedDownItSamplesAtOnceAndTheCPUWaitsForASecondSample() throws {
        let report = try PanelChild.report.get()
        try PanelChild.expect(report, "open.running")
        try PanelChild.expect(report, "open.firstSample")
        try PanelChild.expect(report, "open.clock")
    }

    @Test func hiddenWhileDownTheReadingsAndTheClockStopAndSeenAgainTheyStart() throws {
        let report = try PanelChild.report.get()
        try PanelChild.expect(report, "hidden.stopped")
        try PanelChild.expect(report, "seen.started")
    }

    @Test func closedNothingRunsAndReopenedItRunsAgain() throws {
        let report = try PanelChild.report.get()
        try PanelChild.expect(report, "closed.stopped")
        try PanelChild.expect(report, "closed.noMoreSamples")
        try PanelChild.expect(report, "reopened.running")
        try PanelChild.expect(report, "displaysChanged.stopped")
    }

    @Test func theBatteryRingOnlyWithABatteryTheRingsCardKeepsCPUAndMemory() throws {
        let report = try PanelChild.report.get()
        for key in ["rings.withBattery", "rings.withoutBattery", "shown.batteryRing", "shown.noBatteryRing",
                    "shown.cpuAndMemoryWithoutBattery"] {
            try PanelChild.expect(report, key)
        }
    }

    @Test func theWeekCardShowsWhatDashboardSourcesGives() throws {
        let report = try PanelChild.report.get()
        try PanelChild.expect(report, "week.asked")
        try PanelChild.expect(report, "week.shown")
        try PanelChild.expect(report, "week.refreshed")
        try PanelChild.expect(report, "week.none")
    }

    @Test func rowsStillOpenOnAClickAndAreRemovedByRemoveAndBySwipe() throws {
        let report = try PanelChild.report.get()
        for key in ["row.noteOpens", "row.taskOpens", "row.reminderOpens", "row.reminderRemoved", "row.taskRemoved", "row.clickClosesSwipe",
                    "row.swipedRemoved"] {
            try PanelChild.expect(report, key)
        }
    }

    @Test func theNewLabelsAreInChineseAndEnglish() throws {
        let report = try PanelChild.report.get()
        try PanelChild.expect(report, "labels.english")
        try PanelChild.expect(report, "labels.chinese")
        // `tr`'s English is the String Catalog's key: the other languages' translations are made from it.
        let catalog = try String(contentsOf: PanelChild.repository.appendingPathComponent("Resources/Localizable.xcstrings"),
                                 encoding: .utf8)
        for name in [report["value.cpuName"], report["value.memoryName"]] {
            let name = try #require(name)
            #expect(catalog.contains("\"\(name)\" : {"), "\(name) isn't in the String Catalog")
        }
    }
}

// MARK: - SystemMetrics and PanelClock alone

private enum ReadingsChild {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    static func run(_ scenario: String) throws {
        let result = try output(scenario, environment: [:], directory: repository)
        #expect(result.status == 0 && result.output.contains("READINGS PASS \(scenario)"), "\(result.output)")
    }

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("panel-readings-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("Main.swift")
        try program.write(to: main, atomically: true, encoding: .utf8)
        let source = repository.appendingPathComponent("Sources/AllInOneIME/PanelSystemMetrics.swift").path
        let executable = scratch.appendingPathComponent("readings")
        let swiftc = try SourceCompiler.compile(repository: repository, sources: [source, main.path], executable: executable,
                                                parseAsLibrary: true, timeout: 300)
        guard swiftc.status == 0 else { throw Failure(description: swiftc.output) }
        return executable
    }

    static func output(_ scenario: String, environment: [String: String], directory: URL) throws -> (status: Int32, output: String) {
        let executable = try compiled.get()
        // A file, not a pipe (a pipe's buffer can fill), and outside the folders the child is watched in.
        let log = TestScratch.temporary("panel-readings-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close(); try? FileManager.default.removeItem(at: log) }
        let process = Process()
        process.executableURL = executable
        process.arguments = [scenario]
        process.currentDirectoryURL = directory
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(60)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
            throw Failure(description: "the readings child timed out on \(scenario)")
        }
        try handle.synchronize()
        return (process.terminationStatus, (try? String(contentsOf: log, encoding: .utf8)) ?? "")
    }

    static let program = #"""
    import Darwin
    import Foundation

    @MainActor enum Spec {
        static var failures = 0
        static func check(_ ok: Bool, _ what: @autoclosure () -> String) {
            if !ok {
                failures += 1
                print("FAIL: \(what())")
            }
        }
    }

    func near(_ value: Double?, _ expected: Double, within: Double = 1e-9) -> Bool {
        value.map { abs($0 - expected) <= within } ?? false
    }

    func same(_ date: Date, _ expected: Date) -> Bool { abs(date.timeIntervalSince(expected)) < 1e-6 }

    func near(_ values: [Double], _ expected: [Double]) -> Bool {
        values.count == expected.count && zip(values, expected).allSatisfy { abs($0 - $1) <= 1e-9 }
    }

    /// A number in 0…1 (or none).
    func sane(_ value: Double?) -> Bool { value.map { $0.isFinite && $0 >= 0 && $0 <= 1 } ?? true }
    func sane(_ values: [Double]) -> Bool { values.allSatisfy { sane($0) } }

    /// The run loop turned for a moment (no virtual time passes): what was sent to the main thread arrives.
    @MainActor func settle(_ seconds: TimeInterval = 0.2) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    /// The run loop turned until `done`, a second at most.
    @MainActor func waitFor(_ seconds: TimeInterval = 1, _ done: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while !done(), Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) }
        return done()
    }

    /// The Mac as a script: each reading by the index of the call (nil: couldn't be read). The battery is read off the
    /// main thread (any thread); the power source watchers it was asked for are told of a change by hand.
    final class Script: SystemSampling, @unchecked Sendable {
        final class Watch: PanelTimer {
            let changed: @MainActor () -> Void
            private(set) var invalidated = false
            init(_ changed: @escaping @MainActor () -> Void) { self.changed = changed }
            func invalidate() { invalidated = true }
        }

        var tick: (Int) -> (busy: UInt64, total: UInt64)? = { _ in nil }
        var used: (Int) -> (used: UInt64, total: UInt64)? = { _ in nil }
        private(set) var cpuReads = 0, memoryReads = 0
        private(set) var watches: [Watch] = []
        private let lock = NSLock()
        private var reading: (Int) -> BatteryReading? = { _ in nil }
        private var reads = 0

        var power: (Int) -> BatteryReading? {
            get { lock.withLock { reading } }
            set { lock.withLock { reading = newValue } }
        }
        var batteryReads: Int { lock.withLock { reads } }

        func cpuTicks() -> (busy: UInt64, total: UInt64)? {
            defer { cpuReads += 1 }
            return tick(cpuReads)
        }

        func memory() -> (used: UInt64, total: UInt64)? {
            defer { memoryReads += 1 }
            return used(memoryReads)
        }

        func battery() -> BatteryReading? {
            let (index, read) = lock.withLock { () -> (Int, (Int) -> BatteryReading?) in
                defer { reads += 1 }
                return (reads, reading)
            }
            return read(index)
        }

        func watchPowerSources(_ changed: @escaping @MainActor () -> Void) -> (any PanelTimer)? {
            let watch = Watch(changed)
            watches.append(watch)
            return watch
        }

        /// A power source changed (plugged in, unplugged): what IOKit tells the watchers still watching.
        @MainActor func powerChanged() {
            for watch in watches where !watch.invalidated { watch.changed() }
        }

        /// The values in turn, the last one again past the end.
        static func each<T>(_ values: [T?]) -> (Int) -> T? {
            { index in values.isEmpty ? nil : values[min(index, values.count - 1)] }
        }
    }

    /// A run loop whose time only moves when told: every timer not invalidated fires when its time comes, as a
    /// `Timer` on the main run loop would.
    @MainActor final class VirtualLoop {
        final class Entry: PanelTimer {
            var due: TimeInterval
            let every: TimeInterval
            let fire: @MainActor () -> Void
            private(set) var invalidated = false
            init(due: TimeInterval, every: TimeInterval, fire: @escaping @MainActor () -> Void) {
                (self.due, self.every, self.fire) = (due, every, fire)
            }
            func invalidate() { invalidated = true }
        }

        private(set) var elapsed: TimeInterval = 0
        private(set) var made: [Entry] = []
        var live: Int { made.filter { !$0.invalidated }.count }

        var schedule: PanelSchedule {
            { first, every, fire in
                let entry = Entry(due: self.elapsed + first, every: every, fire: fire)
                self.made.append(entry)
                return entry
            }
        }

        func advance(_ seconds: TimeInterval) {
            let end = elapsed + seconds
            while let next = made.filter({ !$0.invalidated && $0.due <= end + 1e-9 }).min(by: { $0.due < $1.due }) {
                elapsed = next.due
                next.due += max(next.every, 0.001)
                next.fire()
            }
            elapsed = end
        }
    }

    @MainActor func cpuScenario() {
        let mac = Script()
        mac.tick = Script.each([(1000, 4000), (1300, 5000), (1700, 5400), (1750, 6400)])
        let metrics = SystemMetrics(sampler: mac, schedule: VirtualLoop().schedule)
        Spec.check(metrics.cpu == nil && metrics.cpuHistory.isEmpty, "nothing before a sample")
        metrics.sample()
        Spec.check(metrics.cpu == nil && metrics.cpuHistory.isEmpty, "one sample alone gives no CPU: \(String(describing: metrics.cpu))")
        metrics.sample()
        Spec.check(near(metrics.cpu, 0.3), "300 busy of 1000 ticks is 0.3: \(String(describing: metrics.cpu))")
        metrics.sample()
        Spec.check(near(metrics.cpu, 1), "400 busy of 400 is 1: \(String(describing: metrics.cpu))")
        metrics.sample()
        Spec.check(near(metrics.cpu, 0.05), "50 busy of 1000 is 0.05: \(String(describing: metrics.cpu))")
        Spec.check(near(metrics.cpuHistory, [0.3, 1, 0.05]), "the history, oldest first: \(metrics.cpuHistory)")
    }

    @MainActor func flatScenario() {
        let mac = Script()
        // Two good samples, then the counter standing still twice, busy moving without the total, a failed read, and
        // two good samples again.
        mac.tick = Script.each([(500, 2000), (800, 3000), (800, 3000), (800, 3000), (900, 3000), nil, (1300, 4000), (1400, 5000)])
        mac.used = { _ in (1, 2) }
        let metrics = SystemMetrics(sampler: mac, schedule: VirtualLoop().schedule)
        metrics.sample()
        metrics.sample()
        Spec.check(near(metrics.cpu, 0.3), "300 of 1000: \(String(describing: metrics.cpu))")
        for step in 0..<4 {
            metrics.sample()
            Spec.check(sane(metrics.cpu) && metrics.cpu != nil, "odd sample \(step): a number in 0…1 still: \(String(describing: metrics.cpu))")
            Spec.check(sane(metrics.cpuHistory), "odd sample \(step): no NaN or infinity in the history: \(metrics.cpuHistory)")
        }
        metrics.sample()
        metrics.sample()
        Spec.check(near(metrics.cpu, 0.1), "after it, 100 of 1000 again: \(String(describing: metrics.cpu))")
        Spec.check(sane(metrics.cpuHistory) && near(metrics.cpuHistory.last, 0.1), "\(metrics.cpuHistory)")
        Spec.check(near(metrics.memory, 0.5) && metrics.memoryHistory.count == 8, "memory went on: \(metrics.memoryHistory)")
    }

    @MainActor func memoryScenario() {
        let gib: UInt64 = 1 << 30
        let mac = Script()
        mac.used = Script.each([(6 * gib, 16 * gib), (16 * gib, 16 * gib), (0, 16 * gib), (5, 0), nil, (12 * gib, 16 * gib)])
        let metrics = SystemMetrics(sampler: mac, schedule: VirtualLoop().schedule)
        Spec.check(metrics.memory == nil, "nothing before a sample")
        metrics.sample()
        Spec.check(near(metrics.memory, 0.375), "6 of 16 GiB: \(String(describing: metrics.memory))")
        metrics.sample()
        Spec.check(near(metrics.memory, 1), "all of it: \(String(describing: metrics.memory))")
        metrics.sample()
        Spec.check(near(metrics.memory, 0), "none of it: \(String(describing: metrics.memory))")
        metrics.sample()
        Spec.check(sane(metrics.memory) && sane(metrics.memoryHistory), "nothing installed: no NaN: \(metrics.memoryHistory)")
        metrics.sample()
        Spec.check(sane(metrics.memory) && sane(metrics.memoryHistory), "not read: no NaN: \(metrics.memoryHistory)")
        metrics.sample()
        Spec.check(near(metrics.memory, 0.75), "12 of 16 GiB: \(String(describing: metrics.memory))")
        Spec.check(near(metrics.memoryHistory.last, 0.75) && Array(metrics.memoryHistory.prefix(3)) == [0.375, 1, 0],
                   "oldest first: \(metrics.memoryHistory)")
        Spec.check(metrics.cpu == nil && metrics.cpuHistory.isEmpty, "no CPU read: none")
    }

    @MainActor func historyScenario() {
        let mac = Script()
        // CPU 0.1, 0.2, … from the second sample on; memory 0.1, 0.2, … from the first.
        mac.tick = { index in (UInt64(5 * index * (index + 1) + 100), UInt64(100 * index + 1000)) }
        mac.used = { index in (UInt64(100 * (index + 1)), 1000) }
        let metrics = SystemMetrics(sampler: mac, capacity: 5, schedule: VirtualLoop().schedule)
        for _ in 0..<3 { metrics.sample() }
        Spec.check(near(metrics.memoryHistory, [0.1, 0.2, 0.3]) && near(metrics.cpuHistory, [0.1, 0.2]),
                   "fewer than the capacity: all of them, nothing padded: \(metrics.memoryHistory) \(metrics.cpuHistory)")
        for _ in 3..<9 { metrics.sample() }
        Spec.check(near(metrics.memoryHistory, [0.5, 0.6, 0.7, 0.8, 0.9]), "the newest 5 of 9, oldest first: \(metrics.memoryHistory)")
        Spec.check(near(metrics.cpuHistory, [0.4, 0.5, 0.6, 0.7, 0.8]), "the CPU's newest 5 of 8, oldest first: \(metrics.cpuHistory)")
        Spec.check(near(metrics.cpu, 0.8) && near(metrics.memory, 0.9), "the values now are the newest")

        // By default: a sample every 2 s, about a minute of them kept.
        let loop = VirtualLoop()
        let steady = Script()
        steady.used = { _ in (1, 4) }
        steady.tick = { index in (UInt64(index * 10), UInt64(index * 100)) }
        let defaults = SystemMetrics(sampler: steady, schedule: loop.schedule)
        Spec.check(defaults.interval == 2, "every 2 s: \(defaults.interval)")
        Spec.check(abs(Double(defaults.capacity) * defaults.interval - 60) <= 2, "about 60 s kept: \(defaults.capacity) samples")
        defaults.start()
        loop.advance(300)
        let kept = Double(defaults.memoryHistory.count) * defaults.interval
        Spec.check(defaults.memoryHistory.count == defaults.capacity && abs(kept - 60) <= 2,
                   "after 5 minutes the last minute's: \(defaults.memoryHistory.count) samples")
        Spec.check(defaults.cpuHistory.count == defaults.capacity, "the CPU's too: \(defaults.cpuHistory.count)")
        defaults.stop()
    }

    @MainActor func cadenceScenario() {
        let loop = VirtualLoop()
        let mac = Script()
        mac.used = { _ in (1, 2) }
        mac.tick = { index in (UInt64(index * 10), UInt64(index * 100)) }
        let metrics = SystemMetrics(sampler: mac, schedule: loop.schedule)
        Spec.check(!metrics.isRunning && loop.made.isEmpty && mac.memoryReads == 0, "made: no timer, nothing read")
        loop.advance(30)
        Spec.check(mac.memoryReads == 0, "nothing read before start: \(mac.memoryReads)")
        metrics.start()
        // The samples' timer, and the battery's 30 s one if it has its own (everything through the schedule): no more.
        let running = loop.live
        Spec.check(metrics.isRunning && (1...2).contains(running) && mac.memoryReads == 1,
                   "start: a sample at once, the samples' timer and at most the battery's (\(running))")
        loop.advance(1.9)
        Spec.check(mac.memoryReads == 1, "not before 2 s: \(mac.memoryReads)")
        loop.advance(0.1)
        Spec.check(mac.memoryReads == 2, "at 2 s: \(mac.memoryReads)")
        loop.advance(8)
        Spec.check(mac.memoryReads == 6, "at 4, 6, 8 and 10 s: \(mac.memoryReads)")
        metrics.start()
        let afterSecondStart = mac.memoryReads
        Spec.check(loop.live == running && loop.made.count == running,
                   "started again while running: no timer more (\(loop.live) live, \(loop.made.count) made)")
        loop.advance(10)
        Spec.check(mac.memoryReads - afterSecondStart == 5, "still every 2 s, not more often: \(mac.memoryReads - afterSecondStart) in 10 s")
        metrics.stop()
        settle()  // a battery read sent off the main thread before the stop has landed
        let stopped = mac.memoryReads, batteryStopped = mac.batteryReads
        Spec.check(!metrics.isRunning && loop.live == 0, "stop: no timer left (\(loop.live))")
        Spec.check((1...2).contains(batteryStopped),
                   "20 s, \(stopped) samples: the battery read at the start, not with every sample (\(batteryStopped) reads)")
        loop.advance(120)
        settle()
        Spec.check(mac.memoryReads == stopped && mac.cpuReads == stopped && mac.batteryReads == batteryStopped,
                   "stopped, two minutes go by on the schedule: nothing read (\(mac.memoryReads) vs \(stopped), "
                   + "the battery \(mac.batteryReads) vs \(batteryStopped))")
        Spec.check(metrics.memory != nil && !metrics.memoryHistory.isEmpty, "stopped, what was read is still there to show")
        let made = loop.made.count
        metrics.stop()
        Spec.check(loop.live == 0 && loop.made.count == made, "stopped twice: no timer (\(loop.made.count) made)")
        metrics.start()
        Spec.check(metrics.isRunning && loop.live == running && mac.memoryReads == stopped + 1,
                   "started after stop: a sample at once, the same timers (\(loop.live))")
        loop.advance(4)
        Spec.check(mac.memoryReads == stopped + 3, "and every 2 s again: \(mac.memoryReads - stopped)")
        metrics.stop()
        Spec.check(loop.live == 0, "stopped: no timer left")
    }

    @MainActor func restartScenario() {
        let loop = VirtualLoop()
        let mac = Script()
        // Open: 50% busy. Closed for a while, 80% busy meanwhile. Reopened: 20% busy.
        mac.tick = Script.each([(100, 1000), (150, 1100), (950, 2100), (970, 2200)])
        let metrics = SystemMetrics(sampler: mac, schedule: loop.schedule)
        metrics.start()
        loop.advance(2)
        Spec.check(near(metrics.cpu, 0.5) && near(metrics.cpuHistory, [0.5]), "open: 0.5 \(metrics.cpuHistory)")
        metrics.stop()
        loop.advance(600)
        metrics.start()
        Spec.check(!metrics.cpuHistory.contains { abs($0 - 0.8) < 1e-9 }, "no value over the time it was closed: \(metrics.cpuHistory)")
        loop.advance(2)
        Spec.check(near(metrics.cpu, 0.2), "reopened: the change since reopening, 20 of 100: \(String(describing: metrics.cpu))")
        Spec.check(!metrics.cpuHistory.contains { abs($0 - 0.8) < 1e-9 } && near(metrics.cpuHistory.last, 0.2), "\(metrics.cpuHistory)")
        metrics.stop()
    }

    /// What the sampler reads, as it's read now: off the main thread at the start, on a power source change and every
    /// 30 s, there a moment later (not at once, not with each sample).
    @MainActor func batteryScenario() {
        let desktop = Script()
        desktop.used = { _ in (1, 2) }
        let mini = SystemMetrics(sampler: desktop, schedule: VirtualLoop().schedule)
        mini.start()
        _ = waitFor { desktop.batteryReads >= 1 }
        desktop.powerChanged()
        _ = waitFor { desktop.batteryReads >= 2 }
        settle()
        Spec.check(desktop.batteryReads >= 2 && mini.battery == nil,
                   "no battery: none (\(desktop.batteryReads) reads): \(String(describing: mini.battery))")
        mini.stop()

        let laptop = Script()
        laptop.used = { _ in (1, 2) }
        laptop.power = Script.each([BatteryReading(fraction: 0.07, charging: false), BatteryReading(fraction: 0.07, charging: true),
                                    BatteryReading(fraction: 0.5, charging: true)])
        let loop = VirtualLoop()
        let book = SystemMetrics(sampler: laptop, schedule: loop.schedule)
        Spec.check(book.battery == nil, "nothing before the start")
        book.start()
        Spec.check(waitFor { book.battery == BatteryReading(fraction: 0.07, charging: false) },
                   "started: 7%, on battery: \(String(describing: book.battery))")
        laptop.powerChanged()
        Spec.check(waitFor { book.battery == BatteryReading(fraction: 0.07, charging: true) },
                   "plugged in (a power source changed): \(String(describing: book.battery))")
        loop.advance(30)
        Spec.check(waitFor { book.battery == BatteryReading(fraction: 0.5, charging: true) },
                   "charged up, read again 30 s on: \(String(describing: book.battery))")
        book.stop()
    }

    @MainActor func clockScenario() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kathmandu") ?? .current  // UTC+5:45
        func at(_ hour: Int, _ minute: Int, _ second: Int, _ fraction: Double = 0) -> Date {
            let whole = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: hour, minute: minute, second: second))
            return (whole ?? Date(timeIntervalSinceReferenceDate: 0)).addingTimeInterval(fraction)
        }
        Spec.check(abs(PanelClock.untilNextMinute(from: at(9, 41, 50)) - 10) < 1e-6, "09:41:50: 10 s to 09:42")
        Spec.check(abs(PanelClock.untilNextMinute(from: at(9, 41, 50, 0.25)) - 9.75) < 1e-6, "09:41:50.25: 9.75 s")
        Spec.check(abs(PanelClock.untilNextMinute(from: at(23, 59, 59)) - 1) < 1e-6, "23:59:59: 1 s to midnight")
        let onTheMinute = PanelClock.untilNextMinute(from: at(9, 42, 0))
        Spec.check(onTheMinute > 0 && onTheMinute <= 60 + 1e-6, "on the minute: the next one, in (0, 60]: \(onTheMinute)")

        let loop = VirtualLoop()
        let start = at(9, 41, 50)
        let clock = PanelClock(now: { start.addingTimeInterval(loop.elapsed) }, schedule: loop.schedule)
        Spec.check(same(clock.date, start) && !clock.isRunning && loop.made.isEmpty, "made: the time now, no timer")
        clock.start()
        Spec.check(clock.isRunning && loop.live == 1 && same(clock.date, start), "start: the time now, one timer")
        loop.advance(9.9)
        Spec.check(same(clock.date, start), "09:41:59.9: not read again yet: \(clock.date)")
        loop.advance(0.1)
        Spec.check(same(clock.date, at(9, 42, 0)), "on 09:42:00 exactly: \(clock.date)")
        loop.advance(59)
        Spec.check(same(clock.date, at(9, 42, 0)), "09:42:59: still 09:42: \(clock.date)")
        loop.advance(1)
        Spec.check(same(clock.date, at(9, 43, 0)), "on 09:43:00: \(clock.date)")
        loop.advance(120)
        Spec.check(same(clock.date, at(9, 45, 0)), "every minute after: \(clock.date)")
        clock.start()
        Spec.check(loop.live == 1, "started again: still one timer (\(loop.live))")
        clock.stop()
        Spec.check(!clock.isRunning && loop.live == 0, "stop: no timer left")
        let shown = clock.date
        loop.advance(600)
        Spec.check(same(clock.date, shown), "stopped, ten minutes go by: not read again: \(clock.date)")
        clock.start()
        Spec.check(clock.isRunning && loop.live == 1 && same(clock.date, at(9, 55, 0)), "started again: the time now: \(clock.date)")
        clock.stop()
    }

    @MainActor func clockIdleScenario() {
        let loop = VirtualLoop()
        let start = Date(timeIntervalSinceReferenceDate: 820_000_000)
        let clock = PanelClock(now: { start.addingTimeInterval(loop.elapsed) }, schedule: loop.schedule)
        loop.advance(3600)
        Spec.check(!clock.isRunning && loop.made.isEmpty, "never started: no timer was ever made (\(loop.made.count))")
        Spec.check(same(clock.date, start), "and it isn't read again by itself: \(clock.date)")
        clock.stop()
        Spec.check(!clock.isRunning && loop.made.isEmpty, "stop before any start: still nothing")
    }

    /// Memory used as Activity Monitor counts it, read here on its own: app memory (anonymous pages not purgeable),
    /// wired and compressed, of the memory installed.
    func memoryUsedNow() -> Double? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return nil }
        let page = UInt64(getpagesize())
        let app = UInt64(stats.internal_page_count) - min(UInt64(stats.purgeable_count), UInt64(stats.internal_page_count))
        let used = (app + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
        return Double(used) / Double(ProcessInfo.processInfo.physicalMemory)
    }

    /// Waits (this program's main thread, nothing else on it: no run loop source to wait on) until the CPU's ticks
    /// moved on from `since`, a second at most: the kernel counts them every 50 ms or so, now and then after half a second.
    func ticksMoved(_ mac: MachSystemSampler, since: (busy: UInt64, total: UInt64)?) -> (busy: UInt64, total: UInt64)? {
        let deadline = Date().addingTimeInterval(1)
        var now = mac.cpuTicks()
        while now?.total == since?.total, Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
            now = mac.cpuTicks()
        }
        return now
    }

    @MainActor func realScenario() {
        let mac = MachSystemSampler()
        let first = mac.cpuTicks()
        let second = ticksMoved(mac, since: first)
        Spec.check(first != nil && second != nil, "the CPU's ticks are read")
        if let first, let second {
            Spec.check(first.busy <= first.total && second.busy <= second.total, "busy within all: \(first) \(second)")
            Spec.check(second.total > first.total && second.busy >= first.busy, "they count up: \(first) → \(second)")
        }
        let memory = mac.memory()
        Spec.check(memory?.total == ProcessInfo.processInfo.physicalMemory, "of the memory installed: \(String(describing: memory))")
        Spec.check(memory.map { $0.used > 0 && $0.used <= $0.total } == true, "some used, not more than all: \(String(describing: memory))")
        if let battery = mac.battery() {
            Spec.check(sane(battery.fraction), "a battery in 0…1: \(battery)")
        }

        let loop = VirtualLoop()
        let metrics = SystemMetrics(sampler: mac, schedule: loop.schedule)
        metrics.start()
        let expected = memoryUsedNow()
        Spec.check(metrics.cpu == nil, "the first sample alone gives no CPU")
        Spec.check(expected != nil && near(metrics.memory, expected ?? -1, within: 0.03),
                   "app + wired + compressed over installed: \(String(describing: metrics.memory)) vs \(String(describing: expected))")
        _ = ticksMoved(mac, since: mac.cpuTicks())
        loop.advance(2)
        Spec.check(metrics.cpu != nil && sane(metrics.cpu), "the second sample gives the CPU: \(String(describing: metrics.cpu))")
        Spec.check(sane(metrics.cpuHistory) && sane(metrics.memoryHistory), "every value in 0…1")
        metrics.stop()
    }

    /// The real thing for a moment: the Mac's counters on the main run loop's timer, the clock, then both stopped.
    @MainActor func sessionScenario() {
        let metrics = SystemMetrics(sampler: MachSystemSampler(), interval: 0.1)
        let clock = PanelClock()
        metrics.start()
        clock.start()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        Spec.check(metrics.memoryHistory.count >= 3, "sampled on the main run loop: \(metrics.memoryHistory.count)")
        metrics.stop()
        clock.stop()
        let read = metrics.memoryHistory.count
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        Spec.check(!metrics.isRunning && !clock.isRunning && metrics.memoryHistory.count == read, "stopped: nothing more read")
    }

    @main struct ReadingsMain {
        @MainActor static func main() {
            let scenario = CommandLine.arguments.dropFirst().first ?? ""
            switch scenario {
            case "cpu": cpuScenario()
            case "flat": flatScenario()
            case "memory": memoryScenario()
            case "history": historyScenario()
            case "cadence": cadenceScenario()
            case "restart": restartScenario()
            case "battery": batteryScenario()
            case "clock": clockScenario()
            case "clockIdle": clockIdleScenario()
            case "real": realScenario()
            case "session": sessionScenario()
            default:
                print("FAIL: no scenario \(scenario)")
                exit(2)
            }
            print(Spec.failures == 0 ? "READINGS PASS \(scenario)" : "READINGS FAIL \(scenario) (\(Spec.failures))")
            exit(Spec.failures == 0 ? 0 : 1)
        }
    }
    """#
}

// MARK: - The whole panel

private enum PanelChild {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let report: Result<[String: String], Error> = Result { try run() }

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    /// `key` passed in the child's report; what it said when it didn't, and what else failed.
    static func expect(_ report: [String: String], _ key: String) throws {
        let failed = report.filter { $0.value == "fail" }.keys.sorted().joined(separator: ", ")
        let result = try #require(report[key], "no \(key) in the child's report; its output ends:\n\(report["output"]?.suffix(1500) ?? "")")
        #expect(result == "pass", "\(key): \(report["detail.\(key)"]?.prefix(1500) ?? "") (failed: \(failed))")
    }

    static let harness = #"""

// MARK: - PanelWidgetsAcceptanceTests' child (in place of main.swift's dispatch)

/// "key<TAB>pass|fail<TAB>detail" for the test to read.
func result(_ key: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    let said = detail().replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\t", with: " ")
    print("\(key)\t\(ok ? "pass" : "fail")\t\(said)")
}

func value(_ key: String, _ text: String) { print("value.\(key)\t\(text)") }

/// The design's fixed readings (or another sampler's), counting how often the Mac is read.
final class CountingSampler: SystemSampling {
    let inner: any SystemSampling
    private(set) var reads = 0
    init(_ inner: any SystemSampling) { self.inner = inner }
    func cpuTicks() -> (busy: UInt64, total: UInt64)? {
        reads += 1
        return inner.cpuTicks()
    }
    func memory() -> (used: UInt64, total: UInt64)? { inner.memory() }
    func battery() -> BatteryReading? { inner.battery() }
}

final class Gate { var closed = true }
struct CannotRead: LocalizedError { var errorDescription: String? { "The list can't be read right now" } }

@MainActor func spin(_ seconds: TimeInterval, until done: () -> Bool = { false }) -> Bool {
    let deadline = Date().addingTimeInterval(seconds)
    while !done(), Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
    return done()
}

@MainActor func anchor() -> CGRect {
    let screen = NSScreen.screens.first?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 875)
    return CGRect(x: screen.maxX - 260, y: screen.maxY, width: 22, height: 24)
}

/// Dropped down in an invisible, click-through window; it's "seen" while its window is ordered in.
@MainActor func dropDown(_ panel: FloatingPanel) {
    panel.prepareWindow = { window in
        window.alphaValue = 0
        window.ignoresMouseEvents = true
    }
    panel.checksOcclusion = false
    panel.show(below: anchor())
}

@MainActor func dropDown(_ sources: DashboardSources) -> FloatingPanel {
    let panel = FloatingPanel(sources: sources)
    dropDown(panel)
    return panel
}

@MainActor func loaded(_ panel: FloatingPanel) -> Bool {
    if case .list = panel.reminders, case .list = panel.tasks { return true }
    return false
}

/// Loaded, and the tasks' replies read: nothing more changes by itself.
@MainActor func settled(_ panel: FloatingPanel) -> Bool {
    guard loaded(panel), case let .list(rows) = panel.tasks else { return false }
    return rows.allSatisfy { $0.reply != nil }
}

@MainActor func standIns(chinese: Bool = false) -> PanelStandIns {
    let stand = PanelStandIns()
    stand.sample(chinese: chinese)
    return stand
}

/// The panel's view drawn offscreen at its width and the height it measured: more than one flat color was drawn.
@MainActor func draw(_ panel: FloatingPanel, _ name: String) {
    _ = spin(1.5) { panel.listHeight > 0 && panel.window?.frame.height == panel.height }
    _ = spin(0.15)
    guard let view = panel.window?.contentView else { return result("draw.\(name)", false, "no window") }
    view.layoutSubtreeIfNeeded()
    guard view.bounds.width > 0, view.bounds.height > 0, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
        return result("draw.\(name)", false, "nothing to draw into: \(view.bounds)")
    }
    view.cacheDisplay(in: view.bounds, to: rep)
    var painted = 0
    var colors = Set<Int>()
    for x in stride(from: 0, to: rep.pixelsWide, by: 5) {
        for y in stride(from: 0, to: rep.pixelsHigh, by: 5) {
            guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), color.alphaComponent > 0 else { continue }
            painted += 1
            colors.insert(Int(color.redComponent * 15) << 8 | Int(color.greenComponent * 15) << 4 | Int(color.blueComponent * 15))
        }
    }
    result("draw.\(name)", painted > 0 && colors.count > 3 && view.bounds.width == FloatingPanel.width && panel.height > 0,
           "\(Int(view.bounds.width))x\(Int(view.bounds.height)), \(painted) painted, \(colors.count) colors")
}

// What VoiceOver finds in the panel's window: SwiftUI's accessibility nodes, asked by name.
func ax(_ node: NSObject, _ key: String) -> Any? { node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil }

func nodes(_ node: NSObject, depth: Int = 0) -> [NSObject] {
    guard depth < 60 else { return [node] }
    return [node] + ((ax(node, "accessibilityChildren") as? [NSObject]) ?? []).flatMap { nodes($0, depth: depth + 1) }
}

func said(_ node: NSObject) -> String {
    [ax(node, "accessibilityLabel"), ax(node, "accessibilityTitle"), ax(node, "accessibilityValue")]
        .compactMap { $0 as? String }.filter { !$0.isEmpty }.joined(separator: " ")
}

@MainActor func spoken(_ panel: FloatingPanel) -> [(node: NSObject, text: String)] {
    guard let window = panel.window else { return [] }
    return nodes(window).map { ($0, said($0)) }.filter { !$0.text.isEmpty }
}

/// A click (the mouse down and up, sent to the panel's window) in the middle of the row whose words start with `text`
/// (a row's, not its check circle's "Complete …"), found where VoiceOver finds it.
@MainActor func click(_ text: String, in panel: FloatingPanel) -> Bool {
    guard let window = panel.window, let node = spoken(panel).first(where: { $0.text.hasPrefix(text) })?.node,
          let frame = (ax(node, "accessibilityFrame") as? NSValue)?.rectValue, !frame.isEmpty else { return false }
    let middle = window.convertPoint(fromScreen: NSPoint(x: frame.midX, y: frame.midY))
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        guard let event = NSEvent.mouseEvent(with: type, location: middle, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                             windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                                             pressure: type == .leftMouseDown ? 1 : 0) else { return false }
        window.sendEvent(event)
    }
    return true
}

/// The action named `name` (the right-click menu's Remove, also VoiceOver's) of the row that says `text`.
@MainActor func act(_ name: String, on text: String, in panel: FloatingPanel) -> Bool {
    for (node, _) in spoken(panel).filter({ $0.text.contains(text) }) {
        let actions = (ax(node, "accessibilityCustomActions") as? [NSAccessibilityCustomAction]) ?? []
        guard let action = actions.first(where: { $0.name == name }) else { continue }
        if let handler = action.handler { return handler() }
        if let target = action.target as? NSObject, let selector = action.selector {
            _ = target.perform(selector, with: action)
            return true
        }
    }
    return false
}

@MainActor func reminderIDs(_ panel: FloatingPanel) -> [String] {
    if case let .list(items) = panel.reminders { return items.map(\.id) }
    return []
}

@MainActor func taskIDs(_ panel: FloatingPanel) -> [String] {
    if case let .list(rows) = panel.tasks { return rows.map(\.id) }
    return []
}

@MainActor func week(_ count: String) -> WeekStatsMenuBar.Row {
    let title = "\(count) commands this week"
    return WeekStatsMenuBar.Row(title: title, percent: "9%", trend: .up, destination: .weekStats,
                                spoken: "\(title), from the sources", count: count, unit: "commands", days: [2, 5, 7])
}

func hasHan(_ text: String) -> Bool { text.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) } }

/// Never dropped down, then dropped down, hidden, seen, closed, reopened, closed by a display change.
@MainActor func lifecycle() {
    let stand = standIns()
    let counting = CountingSampler(FakeSampler.design())
    var sources = stand.sources
    sources.sampler = counting
    let panel = FloatingPanel(sources: sources)
    _ = spin(0.3)
    result("idle.neverOpened", panel.isIdle && !panel.metrics.isRunning && !panel.clock.isRunning && counting.reads == 0,
           "running \(panel.metrics.isRunning)/\(panel.clock.isRunning), \(counting.reads) reads")

    dropDown(panel)
    result("open.running", panel.metrics.isRunning && panel.clock.isRunning)
    let memory = panel.metrics.memory ?? -1
    let (firstReads, firstCPU) = (counting.reads, panel.metrics.cpu)
    // The battery is read off the main thread: it's there a moment later (well before the next sample, at 2 s).
    let battery = spin(1) { panel.metrics.battery == BatteryReading(fraction: 0.82, charging: false) }
    result("open.firstSample", firstReads == 1 && firstCPU == nil && abs(memory - 0.61) < 1e-6 && battery,
           "\(firstReads) reads, cpu \(String(describing: firstCPU)), memory \(memory), "
           + "within a second \(String(describing: panel.metrics.battery))")
    result("open.clock", panel.clock.date == stand.now, "\(panel.clock.date) vs \(stand.now)")

    guard let window = panel.window else { return result("hidden.stopped", false, "no window") }
    window.orderOut(nil)
    NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)
    _ = spin(0.2)
    result("hidden.stopped", panel.droppedDown && !panel.metrics.isRunning && !panel.clock.isRunning,
           "down \(panel.droppedDown), running \(panel.metrics.isRunning)/\(panel.clock.isRunning)")
    window.orderFrontRegardless()
    NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)
    _ = spin(0.2)
    result("seen.started", panel.metrics.isRunning && panel.clock.isRunning,
           "running \(panel.metrics.isRunning)/\(panel.clock.isRunning)")

    // Closed a second after the readings (re)started: a timer left running would sample at 2 s, within the next 1.3.
    _ = spin(1)
    panel.closeDropDown()
    let reads = counting.reads
    result("closed.stopped", !panel.metrics.isRunning && !panel.clock.isRunning && panel.isIdle && panel.window == nil,
           "running \(panel.metrics.isRunning)/\(panel.clock.isRunning), idle \(panel.isIdle)")
    _ = spin(1.3)
    result("closed.noMoreSamples", counting.reads == reads, "\(counting.reads - reads) more reads while closed")

    dropDown(panel)
    result("reopened.running", panel.metrics.isRunning && panel.clock.isRunning && counting.reads == reads + 1,
           "running \(panel.metrics.isRunning)/\(panel.clock.isRunning), \(counting.reads - reads) reads")
    NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
    _ = spin(0.3) { !panel.droppedDown }
    result("displaysChanged.stopped", !panel.droppedDown && !panel.metrics.isRunning && !panel.clock.isRunning && panel.isIdle,
           "down \(panel.droppedDown), running \(panel.metrics.isRunning)/\(panel.clock.isRunning)")
    panel.closeDropDown()
}

/// The sample with a battery, in English: what it shows, the week card, the rows' clicks and Remove.
@MainActor func sample() {
    let stand = standIns()
    var asked = 0
    var row: WeekStatsMenuBar.Row? = week("4242")
    var sources = stand.sources
    sources.weekStats = {
        asked += 1
        return row
    }
    let panel = dropDown(sources)
    _ = spin(3) { loaded(panel) }
    draw(panel, "sample")
    result("rings.withBattery", panel.metrics.battery != nil && RingsWidget.rings(battery: panel.metrics.battery) == [.cpu, .memory, .battery],
           "\(String(describing: panel.metrics.battery))")
    let texts = spoken(panel).map(\.text)
    let batteries = texts.filter { $0.contains("Battery") }
    result("shown.batteryRing", !batteries.isEmpty, "\(texts)")
    result("week.asked", asked >= 1, "asked \(asked) times")
    result("week.shown", panel.weekStats == week("4242") && texts.contains { $0.contains("4242 commands this week, from the sources") },
           "\(texts)")
    row = week("4300")
    panel.refresh()
    _ = spin(0.5)
    let refreshed = spoken(panel).map(\.text)
    result("week.refreshed", refreshed.contains { $0.contains("4300 commands this week, from the sources") }
           && !refreshed.contains { $0.contains("4242 commands") }, "\(refreshed)")
    row = nil
    panel.refresh()
    _ = spin(0.5)
    let none = spoken(panel).map(\.text)
    result("week.none", panel.weekStats == nil && !none.contains { $0.contains("commands this week, from the sources") }, "\(none)")

    // Clicks, and Remove as the right-click menu and VoiceOver do it (one action, `swipeable`'s).
    _ = spin(3) { settled(panel) }
    _ = spin(0.3)
    let noteTitle = "Weekly meeting notes"
    let clickedNote = click(noteTitle, in: panel)
    result("row.noteOpens", clickedNote && spin(2) { stand.shownNotes == ["x-coredata://sample/p1"] },
           "clicked \(clickedNote), shown \(stand.shownNotes)")
    let clickedTask = click("Refactor the login module", in: panel)
    result("row.taskOpens", clickedTask && spin(1) { stand.openedAgents == ["a1b2c3d4"] },
           "clicked \(clickedTask), opened \(stand.openedAgents)")
    let clickedReminder = click("Call Alex", in: panel)
    result("row.reminderOpens", clickedReminder && spin(1) { stand.openedReminders == 1 } && stand.completed.isEmpty,
           "clicked \(clickedReminder), Reminders opened \(stand.openedReminders) times, completed \(stand.completed)")
    let removedReminder = act("Remove", on: "Call Alex", in: panel)
    _ = spin(0.5)
    result("row.reminderRemoved", removedReminder && !reminderIDs(panel).contains("call") && reminderIDs(panel).contains("rent")
           && !spoken(panel).contains { $0.text.contains("Call Alex") },
           "acted \(removedReminder), reminders \(reminderIDs(panel))")
    let removedTask = act("Remove", on: "Write unit tests", in: panel)
    _ = spin(0.5)
    result("row.taskRemoved", removedTask && !taskIDs(panel).contains("e5f6a7b8") && taskIDs(panel).contains("a1b2c3d4"),
           "acted \(removedTask), tasks \(taskIDs(panel))")
    // A row swiped open: a click elsewhere only closes it; its Remove removes it.
    panel.showSwiped(.note("x-coredata://sample/p2"))
    let shownBefore = stand.shownNotes
    _ = spin(0.3)
    let clickedWhileSwiped = click(noteTitle, in: panel)
    _ = spin(0.5)
    result("row.clickClosesSwipe", clickedWhileSwiped && panel.swipedRow == nil && stand.shownNotes == shownBefore,
           "clicked \(clickedWhileSwiped), swiped \(String(describing: panel.swipedRow)), shown \(stand.shownNotes)")
    panel.showSwiped(.task("a1b2c3d4"))
    panel.dismiss(.task("a1b2c3d4"))
    result("row.swipedRemoved", panel.swipedRow == nil && !taskIDs(panel).contains("a1b2c3d4"), "tasks \(taskIDs(panel))")

    value("cpuName", SystemColumn.cpuName)
    value("memoryName", SystemColumn.memoryName)
    result("labels.english", SystemColumn.cpuName.contains("CPU") && SystemColumn.memoryName.lowercased().hasPrefix("mem")
           && batteries.allSatisfy { !hasHan($0) }, "\(SystemColumn.cpuName), \(SystemColumn.memoryName), \(batteries)")
    panel.closeDropDown()
}

/// A Mac without a battery, dark, in Chinese.
@MainActor func noBattery() {
    UIText.choice = "zh"
    NSApp.appearance = NSAppearance(named: .darkAqua)
    defer {
        UIText.choice = "en"
        NSApp.appearance = nil
    }
    let stand = standIns(chinese: true)
    var sources = stand.sources
    sources.sampler = FakeSampler.design(battery: false)
    let panel = dropDown(sources)
    _ = spin(3) { settled(panel) }
    draw(panel, "darkChineseNoBattery")
    result("rings.withoutBattery", panel.metrics.battery == nil && RingsWidget.rings(battery: nil) == [.cpu, .memory],
           "\(String(describing: panel.metrics.battery))")
    let without = Set(spoken(panel).map(\.text))
    let cpu = SystemColumn.cpuName, memory = SystemColumn.memoryName
    result("shown.cpuAndMemoryWithoutBattery", without.contains { $0.contains(cpu) } && without.contains { $0.contains(memory) },
           "\(cpu), \(memory) in \(without.sorted())")
    panel.closeDropDown()

    // The same Mac with a battery, the same readings: what it shows besides is the battery's ring, named in Chinese.
    let laptop = dropDown(standIns(chinese: true).sources)
    _ = spin(3) { settled(laptop) }
    draw(laptop, "darkChineseBattery")
    let with = Set(spoken(laptop).map(\.text))
    let ring = with.subtracting(without)
    result("shown.noBatteryRing", !ring.isEmpty && !without.contains { $0.contains("Battery") || $0.contains("电池") },
           "only with a battery: \(ring.sorted()); without: \(without.sorted())")
    result("labels.chinese", hasHan(memory) && !ring.isEmpty && ring.allSatisfy { hasHan($0) && !$0.contains("Battery") },
           "\(cpu), \(memory), the battery ring: \(ring.sorted())")
    laptop.closeDropDown()
}

@MainActor func states() {
    // Loading: nothing read yet.
    let gate = Gate()
    var holding = standIns().sources
    holding.reminderAccess = {
        while gate.closed { try? await Task.sleep(nanoseconds: 10_000_000) }
        return .allowed
    }
    holding.listAgents = {
        while gate.closed { try? await Task.sleep(nanoseconds: 10_000_000) }
        return []
    }
    let loading = dropDown(holding)
    draw(loading, "loading")
    result("state.loading", loading.reminders == .loading && loading.tasks == .loading)
    loading.closeDropDown()
    gate.closed = false

    for (name, access) in [("notDetermined", ReminderAccess.notDetermined), ("denied", .denied)] {
        let stand = standIns()
        stand.access = access
        let panel = dropDown(stand.sources)
        let expected: FloatingPanel.RemindersState = access == .denied ? .denied : .notDetermined
        result("state.\(name)", spin(3) { panel.reminders == expected }, "\(panel.reminders)")
        draw(panel, name)
        panel.closeDropDown()
    }

    var failing = standIns().sources
    failing.reminders = { _ in throw CannotRead() }
    failing.listAgents = { throw CannotRead() }
    let failed = dropDown(failing)
    result("state.failed", spin(3) {
        if case .failed = failed.reminders, case .failed = failed.tasks { return true }
        return false
    }, "\(failed.reminders) \(failed.tasks)")
    draw(failed, "failed")
    failed.closeDropDown()

    let noClaude = standIns()
    noClaude.sessions = nil
    let notInstalled = dropDown(noClaude.sources)
    result("state.notInstalled", spin(3) { notInstalled.tasks == .notInstalled }, "\(notInstalled.tasks)")
    draw(notInstalled, "notInstalled")
    notInstalled.closeDropDown()

    let nothing = standIns()
    (nothing.reminders, nothing.sessions, nothing.week) = ([], [], nil)
    SavedNotesStore.save(SavedNotes(), to: nothing.defaults)
    let empty = dropDown(nothing.sources)
    result("state.empty", spin(3) { empty.reminders == .list([]) && empty.tasks == .list([]) } && empty.notes.isEmpty
           && empty.weekStats == nil, "\(empty.reminders) \(empty.tasks) \(empty.notes.count) notes")
    draw(empty, "empty")
    empty.closeDropDown()

    let crowded = standIns()
    crowded.reminders += (1...14).map {
        RemindersBridge.Reminder(id: "extra\($0)", title: "Errand \($0)", due: nil, hasTime: false, overdue: false)
    }
    crowded.sessions = (crowded.sessions ?? []) + (1...9).map {
        AgentSession(id: "extra\($0)", sessionId: "extra\($0)", name: "Batch job \($0)", state: $0 % 2 == 0 ? "done" : "working",
                     startedAt: crowded.now.timeIntervalSince1970 * 1000 - Double($0) * 1_800_000)
    }
    let many = dropDown(crowded.sources)
    result("state.many", spin(3) { reminderIDs(many).count == 16 && taskIDs(many).count > 4 },
           "\(reminderIDs(many).count) reminders, \(taskIDs(many).count) tasks")
    draw(many, "many")
    if let first = reminderIDs(many).first {
        many.showSwiped(.reminder(first))
        draw(many, "swiped")
    } else {
        result("draw.swiped", false, "no reminder to swipe")
    }
    many.closeDropDown()
}

MainActor.assumeIsolated {
    NSApplication.shared.setActivationPolicy(.accessory)
    UIText.choice = "en"
    FloatingPanelView.glass = false  // an offscreen drawing has nothing behind it to blur
    // As VoiceOver: SwiftUI's accessibility nodes are all there.
    _ = NSApp.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: true as NSNumber, with: "AXEnhancedUserInterface")
    lifecycle()
    sample()
    noBattery()
    states()
    fflush(stdout)
}
exit(0)
"""#

    static func run() throws -> [String: String] {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("panel-widgets-acceptance-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let home = TestScratch.temporary("panel-widgets-acceptance-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no dispatch line") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + harness).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("panel-widgets-acceptance")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else { throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n\(swift.output)") }

        let log = scratch.appendingPathComponent("child.log")
        fm.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = executable
        process.currentDirectoryURL = repository
        process.environment = ProcessInfo.processInfo.environment.merging(["CFFIXED_USER_HOME": home.path, "HOME": home.path]) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(180)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
            throw Failure(description: "the panel child timed out:\n\((try? String(contentsOf: log, encoding: .utf8))?.suffix(3000) ?? "")")
        }
        try handle.synchronize()
        let output = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        guard process.terminationStatus == 0 else {
            throw Failure(description: "the panel child failed (\(process.terminationStatus)):\n\(output.suffix(3000))")
        }
        var values: [String: String] = [:]
        for line in output.split(separator: "\n") {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            if fields.count == 3 {
                values[fields[0]] = fields[1]
                values["detail.\(fields[0])"] = fields[2]
            } else if fields.count == 2, fields[0].hasPrefix("value.") {
                values[fields[0]] = fields[1]
            }
        }
        values["output"] = String(output.suffix(4000))
        return values
    }
}
