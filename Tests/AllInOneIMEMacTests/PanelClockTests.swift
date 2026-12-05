import AllInOneIMETestSupport
import Foundation
import Testing

/// The menu bar panel's clock (`PanelClock`), as its right column shows it: the time read again on each new minute, one
/// timer only between `start` and `stop`. It's in the app's executable, which this target can't import: PanelClock.swift
/// is compiled here with a small program, with a fake timer.
@Suite(.serialized)
struct PanelClockTests {
    @Test func theClockIsReadAgainOnEachNewMinute() throws {
        try PanelClockChild.run("clock")
    }
}

private enum PanelClockChild {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run(_ scenario: String) throws {
        let result = try command(try compiled.get(), [scenario], timeout: 60)
        #expect(result.status == 0 && result.output.contains("CLOCK PASS \(scenario)"), "\(result.output)")
    }

    /// PanelClock.swift and `program`, against the core as `swift build` built it (.build/debug).
    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("panel-clock-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("Main.swift")
        try program.write(to: main, atomically: true, encoding: .utf8)
        let sources = [repository.appendingPathComponent("Sources/AllInOneIME/PanelClock.swift").path]
        let executable = scratch.appendingPathComponent("clock")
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
        let log = TestScratch.temporary("panel-clock-\(UUID().uuidString).log")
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

    @main struct ClockMain {
        @MainActor static func main() {
            let scenario = CommandLine.arguments.dropFirst().first ?? ""
            switch scenario {
            case "clock": clockScenario()
            default:
                print("FAIL: no scenario \(scenario)")
                exit(2)
            }
            print(Check.failures == 0 ? "CLOCK PASS \(scenario)" : "CLOCK FAIL \(scenario) (\(Check.failures))")
            exit(Check.failures == 0 ? 0 : 1)
        }
    }
    """#
}
