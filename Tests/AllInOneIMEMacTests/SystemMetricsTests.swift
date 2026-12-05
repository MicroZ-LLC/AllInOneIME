import AllInOneIMETestSupport
import Foundation
import Testing

/// The menu bar panel's readings of the Mac (`SystemMetrics`) and its clock (`PanelClock`), as its right column shows
/// them: the CPU as the change in the kernel's ticks between two samples (none on the first), every value into 0…1, the
/// last `capacity` samples kept for the sparklines, no battery when the sampler finds none (a failed read keeps the last
/// good one); one timer only between `start` and `stop` (none before, none after, one however often it's started), and
/// the clock read again on each new minute. Both are in the app's executable, which this target can't import: PanelSystemMetrics.swift is compiled here
/// with a small program, with a fake sampler and a fake timer (and the real one on the main run loop, for `stop`).
@Suite(.serialized)
struct SystemMetricsTests {
    @Test func theCPUIsTheChangeBetweenTwoSamplesAndNoneOnTheFirst() throws {
        try MetricsChild.run("cpu")
    }

    @Test func valuesAreClampedIntoZeroToOne() throws {
        try MetricsChild.run("clamp")
    }

    @Test func theHistoryKeepsTheLastCapacitySamples() throws {
        try MetricsChild.run("history")
    }

    @Test func noBatteryIsNilAndABatteryIsKept() throws {
        try MetricsChild.run("battery")
    }

    @Test func oneTimerOnlyBetweenStartAndStop() throws {
        try MetricsChild.run("timers")
    }

    @Test func theRealTimerStopsWithStop() throws {
        try MetricsChild.run("runloop")
    }

    @Test func startedAgainAfterLongerThanTheSparklinesSpanTheyStartAnew() throws {
        try MetricsChild.run("stale")
    }

    @Test func theClockIsReadAgainOnEachNewMinute() throws {
        try MetricsChild.run("clock")
    }
}

private enum MetricsChild {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run(_ scenario: String) throws {
        let result = try command(try compiled.get(), [scenario], timeout: 60)
        #expect(result.status == 0 && result.output.contains("METRICS PASS \(scenario)"), "\(result.output)")
    }

    /// PanelSystemMetrics.swift and `program`, against the core as `swift build` built it (.build/debug).
    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("system-metrics-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("Main.swift")
        try program.write(to: main, atomically: true, encoding: .utf8)
        let sources = [repository.appendingPathComponent("Sources/AllInOneIME/PanelSystemMetrics.swift").path]
        let executable = scratch.appendingPathComponent("metrics")
        let swiftc = try SourceCompiler.compile(repository: repository, sources: sources + [main.path], executable: executable,
                                                parseAsLibrary: true, timeout: 300)
        guard swiftc.status == 0 else { throw ChildError(swiftc.output) }
        return executable
    }

    struct ChildError: Error, CustomStringConvertible {
        var description: String
        init(_ description: String) { self.description = description }
    }

    static func command(_ executable: URL, _ arguments: [String], timeout: TimeInterval) throws -> (status: Int32, output: String) {
        // A file, not a pipe: the output can fill a pipe's buffer.
        let log = TestScratch.temporary("system-metrics-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close(); try? FileManager.default.removeItem(at: log) }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = repository
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
            throw ChildError("\(executable.lastPathComponent) timed out after \(Int(timeout))s")
        }
        try handle.synchronize()
        return (process.terminationStatus, (try? String(contentsOf: log, encoding: .utf8)) ?? "")
    }

    static let program = #"""
    import Foundation

    @MainActor enum Check {
        static var failures = 0
        static func expect(_ condition: Bool, _ message: @autoclosure () -> String) {
            if !condition {
                failures += 1
                print("FAIL: \(message())")
            }
        }
    }

    /// Readings given in turn: each call takes the next (the last one again once they run out; new ones start from their
    /// first); nil, none.
    final class FakeSampler: SystemSampling {
        var ticks: [(busy: UInt64, total: UInt64)?] = [] { didSet { tickIndex = 0 } }
        var memories: [(used: UInt64, total: UInt64)?] = [] { didSet { memoryIndex = 0 } }
        var batteries: [BatteryReading?] = [] { didSet { batteryIndex = 0 } }
        private(set) var calls = 0
        private var tickIndex = 0, memoryIndex = 0, batteryIndex = 0

        func cpuTicks() -> (busy: UInt64, total: UInt64)? {
            calls += 1
            defer { tickIndex += 1 }
            return ticks.isEmpty ? nil : ticks[min(tickIndex, ticks.count - 1)]
        }

        func memory() -> (used: UInt64, total: UInt64)? {
            defer { memoryIndex += 1 }
            return memories.isEmpty ? nil : memories[min(memoryIndex, memories.count - 1)]
        }

        func battery() -> BatteryReading? {
            defer { batteryIndex += 1 }
            return batteries.isEmpty ? nil : batteries[min(batteryIndex, batteries.count - 1)]
        }
    }

    /// A timer that only records: how it was started, whether it was stopped, and its `fire` to call by hand.
    final class FakeTimer: PanelTimer {
        let first: TimeInterval, every: TimeInterval
        let fire: @MainActor () -> Void
        private(set) var invalidated = false
        init(first: TimeInterval, every: TimeInterval, fire: @escaping @MainActor () -> Void) {
            (self.first, self.every, self.fire) = (first, every, fire)
        }
        func invalidate() { invalidated = true }
    }

    @MainActor final class Timers {
        var made: [FakeTimer] = []
        var schedule: PanelSchedule {
            { first, every, fire in
                let timer = FakeTimer(first: first, every: every, fire: fire)
                self.made.append(timer)
                return timer
            }
        }
    }

    func near(_ a: Double?, _ b: Double) -> Bool { a.map { abs($0 - b) < 0.000_001 } ?? false }

    @MainActor func cpuScenario() {
        let sampler = FakeSampler()
        sampler.ticks = [(100, 1000), (150, 1100), (150, 1200), (400, 1250), (10, 20), (60, 120)]
        let metrics = SystemMetrics(sampler: sampler, schedule: Timers().schedule)
        metrics.sample()
        Check.expect(metrics.cpu == nil && metrics.cpuHistory.isEmpty, "no CPU on the first sample: \(String(describing: metrics.cpu))")
        metrics.sample()
        Check.expect(near(metrics.cpu, 0.5), "50 of 100 ticks busy: \(String(describing: metrics.cpu))")
        metrics.sample()
        Check.expect(near(metrics.cpu, 0), "no tick busy: \(String(describing: metrics.cpu))")
        metrics.sample()
        Check.expect(near(metrics.cpu, 1), "more busy than in all is clamped to 1: \(String(describing: metrics.cpu))")
        metrics.sample()
        Check.expect(near(metrics.cpu, 1) && metrics.cpuHistory.count == 3, "a counter that went back gives no value: \(metrics.cpuHistory)")
        metrics.sample()
        Check.expect(near(metrics.cpu, 0.5) && metrics.cpuHistory.count == 4, "then the change from it again: \(metrics.cpuHistory)")
        // Started, the first sample is the CPU's first again: what was read before the panel went up isn't now's.
        sampler.ticks = [(160, 220), (170, 240)]
        metrics.start()
        Check.expect(near(metrics.cpu, 0.5) && metrics.cpuHistory.count == 4, "start's sample gives no CPU, the last one stays: \(metrics.cpuHistory)")
        metrics.sample()
        Check.expect(near(metrics.cpu, 0.5) && metrics.cpuHistory.count == 5, "the one after it does: \(metrics.cpuHistory)")
        metrics.stop()
    }

    @MainActor func clampScenario() {
        let sampler = FakeSampler()
        sampler.memories = [(8, 16), (20, 16), (5, 0), nil, (4, 16)]
        let metrics = SystemMetrics(sampler: sampler, schedule: Timers().schedule)
        metrics.sample()
        Check.expect(near(metrics.memory, 0.5), "8 of 16 used: \(String(describing: metrics.memory))")
        metrics.sample()
        Check.expect(near(metrics.memory, 1), "more used than installed is clamped to 1: \(String(describing: metrics.memory))")
        metrics.sample()
        metrics.sample()
        Check.expect(near(metrics.memory, 1) && metrics.memoryHistory.count == 2, "nothing installed, or nothing read, changes nothing: \(metrics.memoryHistory)")
        metrics.sample()
        Check.expect(near(metrics.memory, 0.25) && metrics.memoryHistory == [0.5, 1, 0.25], "\(metrics.memoryHistory)")
        Check.expect(SystemMetrics.clamp(-0.2) == 0 && SystemMetrics.clamp(1.7) == 1 && SystemMetrics.clamp(.nan) == 0
                     && SystemMetrics.clamp(0.3) == 0.3, "clamp")
    }

    @MainActor func historyScenario() {
        let sampler = FakeSampler()
        sampler.memories = (1...7).map { (UInt64($0), 10) }
        sampler.ticks = (0...7).map { (UInt64($0 * $0), UInt64($0 * 100)) }
        let metrics = SystemMetrics(sampler: sampler, capacity: 3, schedule: Timers().schedule)
        Check.expect(metrics.capacity == 3 && metrics.interval == 2, "capacity \(metrics.capacity), interval \(metrics.interval)")
        for _ in 0..<7 { metrics.sample() }
        Check.expect(metrics.memoryHistory.count == 3 && near(metrics.memoryHistory.first, 0.5) && near(metrics.memoryHistory.last, 0.7),
                     "the last 3 of 7, oldest first: \(metrics.memoryHistory)")
        Check.expect(metrics.cpuHistory.count == 3 && near(metrics.cpuHistory.last, 0.11) && near(metrics.cpu, 0.11),
                     "the CPU's last 3 of 6, oldest first: \(metrics.cpuHistory)")
        let defaults = SystemMetrics(sampler: sampler, schedule: Timers().schedule)
        Check.expect(defaults.capacity == 30 && defaults.interval == 2, "a minute at 2 s by default")
    }

    /// The main run loop turned until `done`, a second at most: the battery is read off the main thread and shown on it.
    @MainActor func waitFor(_ done: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(1)
        while !done(), Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) }
        return done()
    }

    /// The battery is read at the start and with every 15th sample (30 s at 2 s), not with each.
    @MainActor func batteryScenario() {
        let none = FakeSampler()
        let metrics = SystemMetrics(sampler: none, schedule: Timers().schedule)
        metrics.start()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        Check.expect(metrics.battery == nil, "no internal battery: nil, so no battery ring")
        metrics.stop()
        let some = FakeSampler()
        some.batteries = [BatteryReading(fraction: 0.82, charging: true), BatteryReading(fraction: 1.4, charging: false), nil]
        let timers = Timers()
        let laptop = SystemMetrics(sampler: some, schedule: timers.schedule)
        laptop.start()
        Check.expect(waitFor { laptop.battery == BatteryReading(fraction: 0.82, charging: true) }, "\(String(describing: laptop.battery))")
        for _ in 0..<14 { timers.made.first?.fire() }
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        Check.expect(laptop.battery == BatteryReading(fraction: 0.82, charging: true), "not read again with each sample")
        timers.made.first?.fire()
        Check.expect(waitFor { laptop.battery == BatteryReading(fraction: 1, charging: false) }, "clamped: \(String(describing: laptop.battery))")
        for _ in 0..<15 { timers.made.first?.fire() }
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        Check.expect(laptop.battery == BatteryReading(fraction: 1, charging: false),
                     "a read that fails keeps the last good one: \(String(describing: laptop.battery))")
        laptop.stop()
    }

    @MainActor func timersScenario() {
        let sampler = FakeSampler()
        sampler.ticks = [(0, 100), (30, 200), (40, 300)]
        sampler.memories = [(1, 4)]
        let timers = Timers()
        let metrics = SystemMetrics(sampler: sampler, schedule: timers.schedule)
        Check.expect(!metrics.isRunning && timers.made.isEmpty && sampler.calls == 0, "no timer and no sample before start")
        metrics.start()
        Check.expect(metrics.isRunning && timers.made.count == 1 && sampler.calls == 1, "start: a sample at once and one timer")
        Check.expect(timers.made.first.map { $0.first == 2 && $0.every == 2 } == true, "every 2 s, the first 2 s after start's sample")
        metrics.start()
        Check.expect(timers.made.count == 1 && sampler.calls == 1, "started twice: still one timer (\(timers.made.count))")
        timers.made.first?.fire()
        Check.expect(sampler.calls == 2 && near(metrics.cpu, 0.3), "the timer samples: \(String(describing: metrics.cpu))")
        metrics.stop()
        Check.expect(!metrics.isRunning && timers.made.first?.invalidated == true, "stop invalidates the timer")
        Check.expect(near(metrics.cpu, 0.3) && metrics.cpuHistory.count == 1 && metrics.memoryHistory.count == 2,
                     "stop keeps what was read: \(metrics.cpuHistory) \(metrics.memoryHistory)")
        metrics.stop()
        Check.expect(!metrics.isRunning && timers.made.count == 1, "stopped twice: nothing more")
        metrics.start()
        Check.expect(metrics.isRunning && timers.made.count == 2 && timers.made.last?.invalidated == false, "started again: a new timer")
        metrics.stop()
        Check.expect(timers.made.allSatisfy(\.invalidated), "every timer made was stopped")
    }

    @MainActor func runloopScenario() {
        let sampler = FakeSampler()
        sampler.memories = [(1, 4)]
        let metrics = SystemMetrics(sampler: sampler, interval: 0.05)
        metrics.start()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        let whileRunning = sampler.calls
        Check.expect(whileRunning >= 3, "the main run loop's timer samples: \(whileRunning) samples")
        metrics.stop()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        Check.expect(!metrics.isRunning && sampler.calls == whileRunning, "none after stop: \(sampler.calls) vs \(whileRunning)")
    }

    /// The sparklines span `capacity` × `interval` (0.1 s here, a minute in the panel): stopped for longer, what they
    /// held isn't the last span's any more, so a start begins them anew (the CPU too: it waits for its second sample, as
    /// on the first start); started again sooner, they go on.
    @MainActor func staleScenario() {
        let sampler = FakeSampler()
        sampler.ticks = (0...200).map { (UInt64($0 * 10), UInt64($0 * 100)) }
        sampler.memories = [(1, 4)]
        let metrics = SystemMetrics(sampler: sampler, interval: 0.05, capacity: 2)
        metrics.start()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        metrics.stop()
        Check.expect(metrics.memoryHistory.count == 2 && metrics.cpuHistory.count == 2 && metrics.cpu != nil,
                     "a full span read: \(metrics.memoryHistory) \(metrics.cpuHistory)")
        metrics.start()
        metrics.stop()
        Check.expect(metrics.memoryHistory.count == 2 && metrics.cpuHistory.count == 2 && metrics.cpu != nil,
                     "started again at once: they go on \(metrics.memoryHistory) \(metrics.cpuHistory)")
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        metrics.start()
        Check.expect(metrics.memoryHistory.count == 1 && metrics.cpuHistory.isEmpty && metrics.cpu == nil && metrics.memory != nil,
                     "started after longer than the span: anew \(metrics.memoryHistory) \(metrics.cpuHistory) \(String(describing: metrics.cpu))")
        metrics.stop()
    }

    @MainActor func clockScenario() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata") ?? .current  // a half-hour zone: minutes start alike
        func at(_ hour: Int, _ minute: Int, _ second: Int) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 10, day: 17, hour: hour, minute: minute, second: second)) ?? Date()
        }
        var now = at(9, 41, 30)
        let timers = Timers()
        let clock = PanelClock(now: { now }, schedule: timers.schedule)
        Check.expect(clock.date == now && !clock.isRunning && timers.made.isEmpty, "made: the time now, no timer")
        now = at(9, 41, 45)
        clock.start()
        Check.expect(clock.date == at(9, 41, 45) && clock.isRunning && timers.made.count == 1, "start: the time now and one timer")
        Check.expect(timers.made.first.map { abs($0.first - 15) < 0.001 && $0.every == 60 } == true,
                     "at the next whole minute (15 s on), then every 60 s: \(String(describing: timers.made.first?.first))")
        clock.start()
        Check.expect(timers.made.count == 1, "started twice: still one timer")
        now = at(9, 42, 0)
        timers.made.first?.fire()
        Check.expect(clock.date == at(9, 42, 0), "the minute changed: \(clock.date)")
        now = at(9, 43, 0)
        timers.made.first?.fire()
        Check.expect(clock.date == at(9, 43, 0), "and the next: \(clock.date)")
        clock.stop()
        Check.expect(!clock.isRunning && timers.made.first?.invalidated == true, "stop invalidates the timer")
        now = at(9, 44, 0)
        clock.refresh()
        Check.expect(clock.date == at(9, 44, 0), "refresh reads it again")
        Check.expect(PanelClock.untilNextMinute(from: at(9, 44, 0)) == 60 && abs(PanelClock.untilNextMinute(from: at(9, 44, 59)) - 1) < 0.001,
                     "a whole minute: 60 s to the next; a second before one: 1 s")
    }

    @main struct MetricsMain {
        @MainActor static func main() {
            let scenario = CommandLine.arguments.dropFirst().first ?? ""
            switch scenario {
            case "cpu": cpuScenario()
            case "clamp": clampScenario()
            case "history": historyScenario()
            case "battery": batteryScenario()
            case "timers": timersScenario()
            case "runloop": runloopScenario()
            case "stale": staleScenario()
            case "clock": clockScenario()
            default:
                print("FAIL: no scenario \(scenario)")
                exit(2)
            }
            print(Check.failures == 0 ? "METRICS PASS \(scenario)" : "METRICS FAIL \(scenario) (\(Check.failures))")
            exit(Check.failures == 0 ? 0 : 1)
        }
    }
    """#
}
