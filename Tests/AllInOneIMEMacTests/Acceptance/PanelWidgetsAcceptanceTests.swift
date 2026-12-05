import AllInOneIMETestSupport
import Foundation
import Testing

/// Acceptance tests for the menu bar panel's widgets (0.7.7), from the owner's decision, not from the code:
///
/// - Since the owner's decision of 2026-12-05 the right column is the clock card alone: the CPU, memory and battery
///   rings card is gone, and with it every reading of the Mac (PanelNoRingsAcceptanceTests pins that). The column
///   starts where the cards beside it start and ends where they end, in light and dark, Chinese and English, on a short
///   screen: no empty space. The clock card takes any height it's given, its date, clock and week strip in its middle.
///   Since 2026-12-04 the CPU and memory sparkline cards (`SparkWidget`) are gone too; `Sparkline` (and
///   `Sparkline.points`) stays: the This Week card draws one.
/// - The clock and date: read again on each new minute, only while the panel is visible; no timer while it's closed.
///   Its timer is on the minute (60 s), never every 2 s or 30 s.
/// - No new permission, setting, @ command or shortcut; nothing written, nothing sent.
/// - The week card's numbers come through `DashboardSources`; the states (loading, not allowed, failed, empty) still
///   draw; rows still open on a click and are removed by the right-click menu's / VoiceOver's Remove and a swipe.
///
/// The app's executable can't be imported here. `ClockChild` compiles the clock's file (the one with `PanelClock` and
/// the `PanelSchedule` it's given, wherever it is in Sources/AllInOneIME) alone with a program driving `PanelClock` on a
/// virtual run loop (an injected `PanelSchedule` whose time is advanced by hand, and an injected `now` moving with
/// it: no real waiting); `PanelChild` compiles all of Sources/AllInOneIME, main.swift's dispatch replaced, and drives
/// the real `FloatingPanel` with the self-test's stand-ins, in an invisible window, reading what it shows through its
/// accessibility tree and, for the column's layout, its pixels: drawn offscreen with the glass see-through
/// (`FloatingPanelView.behind`, nothing behind it), the cards are what's more opaque than the glass, looked at down
/// lines across the right column and the cards beside it; the clock's card (`ClockWidget`) is also drawn alone at
/// heights from 300 to 900 pt. Offline: nothing real is read.
@Suite(.serialized)
struct PanelWidgetsAcceptanceTests {
    // MARK: - The clock

    /// On the minute boundary of the time it's given; one timer, on the minute (60 s), never every 2 s or 30 s.
    @Test func theClockIsReadAgainOnTheMinuteBoundaryOfTheInjectedNow() throws {
        try ClockChild.run("clock")
    }

    @Test func aClockNeverStartedHasNoTimerAndStaysPut() throws {
        try ClockChild.run("clockIdle")
    }

    /// The clock runs with a home, a temporary folder and a working folder of its own, all empty: they're still empty
    /// afterwards.
    @Test func theClockWritesNothingToDisk() throws {
        let fm = FileManager.default
        let root = TestScratch.temporary("panel-widgets-disk-\(UUID().uuidString)", isDirectory: true)
        let folders = ["home", "tmp", "work"].map { root.appendingPathComponent($0, isDirectory: true) }
        for folder in folders { try fm.createDirectory(at: folder, withIntermediateDirectories: true) }
        defer { try? fm.removeItem(at: root) }
        let environment = ["HOME": folders[0].path, "CFFIXED_USER_HOME": folders[0].path, "TMPDIR": folders[1].path + "/"]
        let result = try ClockChild.output("session", environment: environment, directory: folders[2])
        #expect(result.status == 0 && result.output.contains("CLOCK PASS session"), "\(result.output)")
        for folder in folders {
            let left = try fm.contentsOfDirectory(atPath: folder.path)
            #expect(left.isEmpty, "\(folder.lastPathComponent) got \(left)")
        }
    }

    /// The clock's file uses no setting, no stored value, no file, no network and nothing that asks for a permission
    /// (comments aside).
    @Test func theClockUsesNoSettingFileNetworkOrPermission() throws {
        for file in try ClockChild.clockSources() {
            let code = try String(contentsOfFile: file, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false)
                .map { line -> Substring in
                    guard let comment = line.range(of: "//") else { return line }
                    return line[..<comment.lowerBound]
                }
                .joined(separator: "\n")
            let forbidden = ["UserDefaults", "LiveConfig", "Config.", "defaults", "FileManager", "FileHandle", ".write(",
                             "fopen", "URLSession", "URLRequest", "Process(", "NSEvent", "addGlobalMonitor", "AXIsProcessTrusted",
                             "requestAccess", "CGRequest", "AVCaptureDevice", "EKEventStore", "Keychain", "SecItem"]
            for token in forbidden {
                #expect(!code.contains(token), "\(URL(fileURLWithPath: file).lastPathComponent) uses \(token)")
            }
        }
    }

    // MARK: - The panel

    @Test func everyStateDraws() throws {
        let report = try PanelChild.report.get()
        for state in ["sample", "loading", "notDetermined", "denied", "failed", "notInstalled", "empty", "many", "swiped",
                      "darkChinese"] {
            try PanelChild.expect(report, "draw.\(state)")
        }
        for state in ["loading", "notDetermined", "denied", "failed", "notInstalled", "empty", "many"] {
            try PanelChild.expect(report, "state.\(state)")
        }
    }

    @Test func noClockTimerBeforeThePanelFirstDropsDown() throws {
        try PanelChild.expect(try PanelChild.report.get(), "idle.neverOpened")
    }

    @Test func droppedDownTheClockRunsAndShowsTheTimeNow() throws {
        let report = try PanelChild.report.get()
        try PanelChild.expect(report, "open.running")
        try PanelChild.expect(report, "open.clock")
    }

    @Test func hiddenWhileDownTheClockStopsAndSeenAgainItStarts() throws {
        let report = try PanelChild.report.get()
        try PanelChild.expect(report, "hidden.stopped")
        try PanelChild.expect(report, "seen.started")
    }

    @Test func closedNothingRunsAndReopenedItRunsAgain() throws {
        let report = try PanelChild.report.get()
        try PanelChild.expect(report, "closed.stopped")
        try PanelChild.expect(report, "reopened.running")
        try PanelChild.expect(report, "displaysChanged.stopped")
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

    // MARK: - The right column: no empty space (2026-12-04), the clock card alone (2026-12-05)

    /// In the panel as drawn, light English and dark Chinese, a little listed or more than fits: down the right column
    /// the clock's card first, the cards the same across the column, the gap between any two the only empty space; the
    /// column starts and ends where the cards beside it do; the clock's date, time and week in the middle of its card,
    /// the time said by it. (That the clock's card is the column's only card: PanelNoRingsAcceptanceTests.)
    @Test func theColumnStartsWithTheClockCardAndEndsWithTheCardsBeside() throws {
        let report = try PanelChild.report.get()
        for name in ["sample", "darkChinese", "empty", "many"] {
            try PanelChild.expect(report, "layout.\(name)")
        }
    }

    /// On a screen whose visible part is 600 pt tall: the same, with the sample, and with more than fits scrolled to
    /// the end (the clock's card reaching up to the top of what shows).
    @Test func onAShortScreenTheColumnStillEndsWithTheCardsBeside() throws {
        let report = try PanelChild.report.get()
        for key in ["short.sampleCapped", "layout.short", "layout.shortScrolled"] {
            try PanelChild.expect(report, key)
        }
    }

    /// The clock's card alone, as wide as the column, at 300 to 900 pt, light and dark, Chinese and English: it takes
    /// all the height it's given, its content in its middle.
    @Test func theClockCardFillsAnyHeightItsContentInTheMiddle() throws {
        let report = try PanelChild.report.get()
        for look in ["lightEnglish", "darkChinese", "lightChinese", "darkEnglish"] {
            try PanelChild.expect(report, "alone.\(look)")
        }
    }

    /// `SparkWidget`, the history and the clock card's cap are gone from the app; `Sparkline` stays for This Week's card
    /// (comments aside).
    @Test func theSparkCardsAndTheHistoryAreGoneTheWeekCardsSparklineStays() throws {
        try PanelChild.expect(try PanelChild.report.get(), "sparkline.stays")
        let folder = PanelChild.repository.appendingPathComponent("Sources/AllInOneIME")
        var all = ""
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) where file.pathExtension == "swift" {
            let code = try String(contentsOf: file, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false)
                .map { line -> Substring in
                    guard let comment = line.range(of: "//") else { return line }
                    return line[..<comment.lowerBound]
                }
                .joined(separator: "\n")
            for token in ["SparkWidget", "cpuHistory", "memoryHistory", "ClockWidget.maxHeight"] {
                #expect(!code.contains(token), "\(file.lastPathComponent) still has \(token)")
            }
            all += code
        }
        #expect(all.contains("struct Sparkline"), "Sparkline is gone")
        #expect(all.contains("Sparkline(values:"), "nothing draws a Sparkline (This Week's card did)")
    }

    /// The docs no longer promise the CPU and memory lines or a minute kept in memory.
    @Test func theDocsNoLongerMentionTheLastMinutesLines() throws {
        let root = PanelChild.repository
        func read(_ path: String) throws -> String {
            try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
        }
        // Wrapped lines joined: English with a space, Chinese with nothing.
        let english = try ["README.md", "changes/panel-widgets.md"].map { try read($0) }.joined(separator: "\n")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        for phrase in ["over the last minute as lines", "the last minute is kept in memory", "last minute's numbers"] {
            #expect(!english.contains(phrase), "README.md or changes/panel-widgets.md still says \"\(phrase)\"")
        }
        let chinese = try ["README.zh-CN.md", "changes/panel-widgets.md"].map { try read($0) }.joined()
            .filter { !$0.isWhitespace }
        for phrase in ["最近一分钟的曲线", "最近一分钟的数字"] {
            #expect(!chinese.contains(phrase), "README.zh-CN.md or changes/panel-widgets.md still says 「\(phrase)」")
        }
    }
}

// MARK: - PanelClock alone

private enum ClockChild {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    static func run(_ scenario: String) throws {
        let result = try output(scenario, environment: [:], directory: repository)
        #expect(result.status == 0 && result.output.contains("CLOCK PASS \(scenario)"), "\(result.output)")
    }

    /// The file(s) in Sources/AllInOneIME that declare the clock and what it's given (`PanelClock`, `PanelSchedule`,
    /// `PanelTimer`, `PanelTimers`; comments aside), wherever they are.
    static func clockSources() throws -> [String] {
        let folder = repository.appendingPathComponent("Sources/AllInOneIME")
        let declarations = ["class PanelClock", "typealias PanelSchedule", "protocol PanelTimer", "enum PanelTimers"]
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }.sorted { $0.path < $1.path }
        let found = try files.filter { file in
            try String(contentsOf: file, encoding: .utf8).split(separator: "\n").contains { line in
                let code = line.trimmingCharacters(in: .whitespaces)
                return !code.hasPrefix("//") && declarations.contains { code.contains($0) }
            }
        }
        guard !found.isEmpty else { throw Failure(description: "no file in Sources/AllInOneIME declares PanelClock") }
        return found.map(\.path)
    }

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("panel-clock-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("Main.swift")
        try program.write(to: main, atomically: true, encoding: .utf8)
        let sources = try clockSources()
        let executable = scratch.appendingPathComponent("clock")
        let swiftc = try SourceCompiler.compile(repository: repository, sources: sources + [main.path], executable: executable,
                                                parseAsLibrary: true, timeout: 300)
        guard swiftc.status == 0 else {
            throw Failure(description: "compiling the clock's file alone (\(sources.map { URL(fileURLWithPath: $0).lastPathComponent })) "
                          + "with the program:\n\(swiftc.output)")
        }
        return executable
    }

    static func output(_ scenario: String, environment: [String: String], directory: URL) throws -> (status: Int32, output: String) {
        let executable = try compiled.get()
        // A file, not a pipe (a pipe's buffer can fill), and outside the folders the child is watched in.
        let log = TestScratch.temporary("panel-clock-\(UUID().uuidString).log")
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
            throw Failure(description: "the clock child timed out on \(scenario)")
        }
        try handle.synchronize()
        return (process.terminationStatus, (try? String(contentsOf: log, encoding: .utf8)) ?? "")
    }

    static let program = #"""
    import Combine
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

    func same(_ date: Date, _ expected: Date) -> Bool { abs(date.timeIntervalSince(expected)) < 1e-6 }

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
        Spec.check(loop.live == 1, "four minutes on: still one timer (\(loop.live))")
        Spec.check(loop.made.allSatisfy { abs($0.every - 60) < 1e-6 },
                   "every timer it made is on the minute (60 s), none every 2 s or 30 s: \(loop.made.map(\.every))")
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

    /// The real thing for a moment: the clock on the main run loop's timer, then stopped.
    @MainActor func sessionScenario() {
        let clock = PanelClock()
        clock.start()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        Spec.check(clock.isRunning && abs(clock.date.timeIntervalSinceNow) < 5, "running on the main run loop, the time now: \(clock.date)")
        clock.stop()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        Spec.check(!clock.isRunning, "stopped: no timer")
    }

    @main struct ClockMain {
        @MainActor static func main() {
            let scenario = CommandLine.arguments.dropFirst().first ?? ""
            switch scenario {
            case "clock": clockScenario()
            case "clockIdle": clockIdleScenario()
            case "session": sessionScenario()
            default:
                print("FAIL: no scenario \(scenario)")
                exit(2)
            }
            print(Spec.failures == 0 ? "CLOCK PASS \(scenario)" : "CLOCK FAIL \(scenario) (\(Spec.failures))")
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

import SwiftUI  // the column drawn alone (`aloneColumn`)

/// "key<TAB>pass|fail<TAB>detail" for the test to read.
func result(_ key: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    let said = detail().replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\t", with: " ")
    print("\(key)\t\(ok ? "pass" : "fail")\t\(said)")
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

/// Never dropped down, then dropped down, hidden, seen, closed, reopened, closed by a display change: the clock runs only
/// while it's down and seen.
@MainActor func lifecycle() {
    let stand = standIns()
    let panel = FloatingPanel(sources: stand.sources)
    _ = spin(0.3)
    result("idle.neverOpened", panel.isIdle && !panel.clock.isRunning,
           "idle \(panel.isIdle), the clock running \(panel.clock.isRunning)")

    dropDown(panel)
    result("open.running", panel.clock.isRunning)
    result("open.clock", panel.clock.date == stand.now, "\(panel.clock.date) vs \(stand.now)")

    guard let window = panel.window else { return result("hidden.stopped", false, "no window") }
    window.orderOut(nil)
    NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)
    _ = spin(0.2)
    result("hidden.stopped", panel.droppedDown && !panel.clock.isRunning,
           "down \(panel.droppedDown), the clock running \(panel.clock.isRunning)")
    window.orderFrontRegardless()
    NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)
    _ = spin(0.2)
    result("seen.started", panel.clock.isRunning, "the clock running \(panel.clock.isRunning)")

    _ = spin(1)
    panel.closeDropDown()
    result("closed.stopped", !panel.clock.isRunning && panel.isIdle && panel.window == nil,
           "the clock running \(panel.clock.isRunning), idle \(panel.isIdle)")

    dropDown(panel)
    result("reopened.running", panel.clock.isRunning, "the clock running \(panel.clock.isRunning)")
    NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
    _ = spin(0.3) { !panel.droppedDown }
    result("displaysChanged.stopped", !panel.droppedDown && !panel.clock.isRunning && panel.isIdle,
           "down \(panel.droppedDown), the clock running \(panel.clock.isRunning)")
    panel.closeDropDown()
}

/// The sample, in English: what it shows, the week card, the rows' clicks and Remove.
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
    layout(panel, "sample")
    let texts = spoken(panel).map(\.text)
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
    panel.closeDropDown()
}

/// The sample in Chinese, dark.
@MainActor func darkChinese() {
    UIText.choice = "zh"
    NSApp.appearance = NSAppearance(named: .darkAqua)
    defer {
        UIText.choice = "en"
        NSApp.appearance = nil
    }
    let panel = dropDown(standIns(chinese: true).sources)
    _ = spin(3) { settled(panel) }
    draw(panel, "darkChinese")
    layout(panel, "darkChinese")
    panel.closeDropDown()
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
    layout(empty, "empty")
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
    layout(many, "many")
    many.closeDropDown()
}

// MARK: - The right column's layout (the owner, 2026-12-04: no empty space; 2026-12-05: the clock card alone)

/// A pixel, 0…1 each, its color premultiplied by its alpha.
struct RGBA {
    var r, g, b, a: Double
    func differs(from other: RGBA) -> Double { max(abs(r - other.r), abs(g - other.g), abs(b - other.b), abs(a - other.a)) }
}

/// From `start` to `end`, in points from the picture's top.
struct Run: CustomStringConvertible {
    var start: CGFloat
    var end: CGFloat
    var length: CGFloat { end - start }
    var description: String { "\(pt(start))–\(pt(end))" }
}

func pt(_ value: CGFloat) -> String { String(format: "%.1f", Double(value)) }

/// A view as drawn, two pixels a point, read by the point from its top left.
struct Picture {
    let rep: NSBitmapImageRep
    let scale: CGFloat
    private let data: UnsafeMutablePointer<UInt8>?

    init(_ rep: NSBitmapImageRep, scale: CGFloat) {
        (self.rep, self.scale, data) = (rep, scale, rep.bitmapData)
    }

    func pixel(_ x: Int, _ y: Int) -> RGBA {
        guard let data, x >= 0, y >= 0, x < rep.pixelsWide, y < rep.pixelsHigh else { return RGBA(r: 0, g: 0, b: 0, a: 0) }
        let base = y * rep.bytesPerRow + x * rep.bitsPerPixel / 8
        return RGBA(r: Double(data[base]) / 255, g: Double(data[base + 1]) / 255, b: Double(data[base + 2]) / 255,
                    a: Double(data[base + 3]) / 255)
    }

    /// Down the line at `x` from `top` to `bottom`: the stretches where `painted` holds, those under 3 pt left out.
    func runs(x: CGFloat, top: CGFloat, bottom: CGFloat, painted: (RGBA) -> Bool) -> [Run] {
        let column = Int((x * scale).rounded(.down))
        let first = max(0, Int((top * scale).rounded())), last = min(rep.pixelsHigh, Int((bottom * scale).rounded()))
        var found: [Run] = []
        var start: Int?
        for y in first..<max(first, last) {
            let on = painted(pixel(column, y))
            if on, start == nil { start = y }
            if !on, let begun = start {
                found.append(Run(start: CGFloat(begun) / scale, end: CGFloat(y) / scale))
                start = nil
            }
        }
        if let begun = start { found.append(Run(start: CGFloat(begun) / scale, end: CGFloat(last) / scale)) }
        return found.filter { $0.length >= 3 }
    }

    /// What's drawn on a card from `left` to `right`, `top` to `bottom`: the first and the last row (4 pt in from its
    /// edges, 13 pt in from its sides) with a pixel unlike the card's own color on that row (10 pt in from its left).
    func content(left: CGFloat, right: CGFloat, top: CGFloat, bottom: CGFloat) -> Run? {
        let reference = Int(((left + 10) * scale).rounded(.down))
        let from = Int(((left + 13) * scale).rounded(.up)), to = Int(((right - 13) * scale).rounded(.down))
        let first = Int(((top + 4) * scale).rounded(.up)), last = Int(((bottom - 4) * scale).rounded(.down))
        guard from < to, first < last else { return nil }
        var rows: [Int] = []
        for y in first..<last {
            let card = pixel(reference, y)
            if (from...to).contains(where: { pixel($0, y).differs(from: card) > 0.12 }) { rows.append(y) }
        }
        guard let top = rows.first, let bottom = rows.last else { return nil }
        return Run(start: CGFloat(top) / scale, end: CGFloat(bottom + 1) / scale)
    }
}

@MainActor func picture(_ view: NSView) -> Picture? {
    let scale: CGFloat = 2
    let size = view.bounds.size
    guard size.width > 0, size.height > 0,
          let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
    rep.size = size
    view.cacheDisplay(in: view.bounds, to: rep)
    return Picture(rep, scale: scale)
}

@MainActor func views(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap { views($0) } }

/// The right column's width: what the panel leaves beside the grid of cards.
let columnWidth = FloatingPanel.width - 2 * FloatingPanelView.padding - FloatingPanelView.gridWidth - FloatingPanelView.gap

/// Down the right column: a quarter, half and three quarters of the way across it, `left` its left edge.
func columnLines(_ left: CGFloat) -> [CGFloat] { [0.25, 0.5, 0.75].map { left + columnWidth * $0 } }

/// The column's cards down `lines`: some, the same at each line, any two `gap` apart; what's wrong, else nothing.
func cards(_ lines: [[Run]]) -> [String] {
    guard let first = lines.first, !first.isEmpty else { return ["nothing down the column"] }
    let same = lines.allSatisfy { runs in
        runs.count == first.count && !zip(runs, first).contains { abs($0.start - $1.start) > 1 || abs($0.end - $1.end) > 1 }
    }
    if !same { return ["not the same cards across the column: \(lines)"] }
    return zip(first, first.dropFirst()).compactMap { upper, lower in
        let space = lower.start - upper.end
        return abs(space - FloatingPanelView.gap) > 2.5 ? "\(pt(space)) pt between two cards, not \(pt(FloatingPanelView.gap))" : nil
    }
}

/// The clock's date, time and week in the middle of its card: as much room above as below (10 pt either way: the
/// date's letters start a little under the top of its line). What's wrong, or nil; and the room above and below.
func centred(_ picture: Picture, left: CGFloat, card: Run) -> (wrong: String?, room: String) {
    guard let drawn = picture.content(left: left, right: left + columnWidth, top: card.start, bottom: card.end) else {
        return ("nothing drawn in the clock's card \(card)", "")
    }
    let above = drawn.start - card.start, below = card.end - drawn.end
    let room = "the clock \(pt(above)) pt under its card's top, \(pt(below)) pt over its bottom"
    return (abs(above - below) <= 10 ? nil : "the clock's date, time and week \(drawn) aren't in the middle of its card \(card)", room)
}

/// The panel's right column as drawn (its cards scrolled to their end when they scroll): the clock's card first; from
/// where the cards beside it start (or the top of what shows, scrolled) to where they end, with no empty space but the
/// gap between cards; the clock in the middle of its card, the time said by it. The panel's glass is drawn see-through
/// (`FloatingPanelView.behind`, nothing behind it), so the cards are what's more opaque than it.
@MainActor func layout(_ panel: FloatingPanel, _ name: String) {
    guard panel.window != nil else { return }
    _ = spin(1.5) { panel.listHeight > 0 && panel.window?.frame.height == panel.height }
    _ = spin(0.3)
    guard let window = panel.window, let view = window.contentView else { return result("layout.\(name)", false, "no window") }
    view.layoutSubtreeIfNeeded()
    guard let scroll = views(view).compactMap({ $0 as? NSScrollView }).first else {
        return result("layout.\(name)", false, "no scroll view for the cards")
    }
    var scrolled = false
    if let document = scroll.documentView, document.frame.height > scroll.contentView.bounds.height + 1 {
        let clip = scroll.contentView
        clip.scroll(to: NSPoint(x: clip.bounds.minX, y: document.isFlipped ? document.frame.height - clip.bounds.height : 0))
        scroll.reflectScrolledClipView(clip)
        _ = spin(0.3)
        scrolled = true
    }
    guard let picture = picture(view) else { return result("layout.\(name)", false, "nothing to draw into") }
    let shown = scroll.convert(scroll.bounds, to: view)
    let top = view.isFlipped ? shown.minY : view.bounds.height - shown.maxY, bottom = top + shown.height
    let card: (RGBA) -> Bool = { $0.a >= 0.76 }
    let padding = FloatingPanelView.padding, left = FloatingPanel.width - padding - columnWidth
    let gridLines = [padding + FloatingPanelView.wideColumn / 2,
                     padding + FloatingPanelView.wideColumn + FloatingPanelView.gap + FloatingPanelView.narrowColumn / 2,
                     padding + FloatingPanelView.gridWidth - FloatingPanelView.narrowColumn / 2]
    let beside = gridLines.map { picture.runs(x: $0, top: top, bottom: bottom, painted: card) }
    let column = columnLines(left).map { picture.runs(x: $0, top: top, bottom: bottom, painted: card) }
    let cardsTop = beside.compactMap(\.first?.start).min() ?? -1, cardsEnd = beside.compactMap(\.last?.end).max() ?? -1
    var wrong = cards(column)
    var room = ""
    if wrong.isEmpty, let runs = column.first, let clock = runs.first, let last = runs.last {
        if scrolled ? clock.start > top + 1.5 : abs(clock.start - cardsTop) > 2 {
            wrong.append("the clock's card starts at \(pt(clock.start)), the cards beside at \(pt(cardsTop)) (shown from \(pt(top)))")
        }
        if abs(last.end - cardsEnd) > 2 { wrong.append("the column ends at \(pt(last.end)), the cards beside at \(pt(cardsEnd))") }
        if !scrolled {
            let middle = centred(picture, left: left, card: clock)
            room = middle.room
            if let off = middle.wrong { wrong.append(off) }
            wrong += timeSaid(panel, view: view, column: left, clock: clock)
        }
    }
    result("layout.\(name)", wrong.isEmpty, "\(scrolled ? "scrolled to the end" : "all shown"), cards shown \(pt(top))–\(pt(bottom)): "
           + "the column \(column.first ?? []), the cards beside \(beside); \(room); " + wrong.joined(separator: "; "))
}

/// What VoiceOver finds in the column: the stand-ins' time (9:41), said by the clock's card.
@MainActor func timeSaid(_ panel: FloatingPanel, view: NSView, column left: CGFloat, clock: Run) -> [String] {
    guard let window = panel.window else { return ["no window"] }
    var seen = Set<ObjectIdentifier>()
    let unique = nodes(window).filter { seen.insert(ObjectIdentifier($0)).inserted }
    func place(_ node: NSObject) -> CGRect? {
        guard let frame = (ax(node, "accessibilityFrame") as? NSValue)?.rectValue, !frame.isEmpty else { return nil }
        let inView = view.convert(window.convertFromScreen(frame), from: nil)
        return view.isFlipped ? inView : CGRect(x: inView.minX, y: view.bounds.height - inView.maxY, width: inView.width, height: inView.height)
    }
    // The column's own (not the header's refresh button above it, nor the panel's whole).
    let times = unique.compactMap { node -> (text: String, frame: CGRect)? in
        let text = said(node)
        guard text.contains("9:41"), let frame = place(node), frame.midX > left, frame.midX < left + columnWidth,
              frame.width < columnWidth + 1 else { return nil }
        return (text, frame)
    }
    if times.isEmpty { return ["the time (9:41) isn't said in the column"] }
    return times.filter { !($0.frame.midY > clock.start && $0.frame.midY < clock.end) }
        .map { "\"\($0.text)\" at \(pt($0.frame.midY)), not in the clock's card \(clock)" }
}

/// The clock's card alone, as wide as the column, given `height` (drawn in a picture 24 pt bigger all round, for its
/// shadow), its time fixed: one card, taking all the height, its content in its middle.
@MainActor func aloneClock(height: CGFloat, dark: Bool, chinese: Bool) -> (ok: Bool, detail: String) {
    UIText.choice = chinese ? "zh" : "en"
    defer { UIText.choice = "en" }
    let now = Date()
    let margin: CGFloat = 24
    let size = CGSize(width: columnWidth + 2 * margin, height: height + 2 * margin)
    let host = NSHostingView(rootView: AnyView(ClockWidget(date: now)
        .frame(width: columnWidth, height: height).frame(width: size.width, height: size.height)))
    host.sizingOptions = []
    let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20000, y: -20000), size: size), styleMask: [.borderless],
                          backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.isOpaque = false
    window.backgroundColor = .clear
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    host.appearance = window.appearance
    window.contentView = host
    host.frame = CGRect(origin: .zero, size: size)
    host.layoutSubtreeIfNeeded()
    _ = spin(0.3)
    defer { window.close() }
    guard let picture = picture(host) else { return (false, "nothing to draw into") }
    let column = columnLines(margin).map { picture.runs(x: $0, top: margin - 3, bottom: margin + height + 3, painted: { $0.a >= 0.5 }) }
    var wrong = column.contains { $0.count != 1 } ? ["not one card down it: \(column)"] : cards(column)
    var room = ""
    if wrong.isEmpty, let card = column.first?.first {
        if abs(card.start - margin) > 1.5 { wrong.append("the clock's card starts \(pt(card.start - margin)) pt down") }
        if abs(card.end - (margin + height)) > 1.5 { wrong.append("the clock's card ends \(pt(margin + height - card.end)) pt before the end") }
        let middle = centred(picture, left: margin, card: card)
        if let off = middle.wrong { wrong.append(off) }
        room = middle.room
    }
    let measured: [Run] = column.first ?? []
    let shifted = measured.map { Run(start: $0.start - margin, end: $0.end - margin) }
    return (wrong.isEmpty, "\(Int(height)) pt: \(shifted), \(room)" + (wrong.isEmpty ? "" : "; " + wrong.joined(separator: "; ")))
}

/// The clock's card alone at heights from a short panel's to a crowded one's, light and dark, Chinese and English.
@MainActor func alone() {
    let looks = [("lightEnglish", false, false), ("darkChinese", true, true), ("lightChinese", false, true), ("darkEnglish", true, false)]
    for (name, dark, chinese) in looks {
        var ok = true
        var details: [String] = []
        for height in [300, 400, 520, 680, 900] as [CGFloat] {
            let drawn = aloneClock(height: height, dark: dark, chinese: chinese)
            ok = ok && drawn.ok
            details.append(drawn.detail)
        }
        result("alone.\(name)", ok, details.joined(separator: " | "))
    }
}

/// On a screen whose visible part is 600 pt tall (the panel capped under it): the sample, and more than fits.
@MainActor func shortScreen() {
    let real = NSScreen.screens.first?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 875)
    let short = CGRect(x: real.minX, y: real.maxY - 600, width: real.width, height: 600)
    let stand = standIns()
    let sample = FloatingPanel(sources: stand.sources)
    sample.visibleFrames = { [short] }
    dropDown(sample)
    _ = spin(3) { settled(sample) }
    result("short.sampleCapped", sample.height <= FloatingPanel.maxPanelHeight(screenVisibleHeight: 600) + 0.5, "\(sample.height) pt")
    layout(sample, "short")
    sample.closeDropDown()

    let crowded = standIns()
    crowded.reminders += (1...14).map {
        RemindersBridge.Reminder(id: "extra\($0)", title: "Errand \($0)", due: nil, hasTime: false, overdue: false)
    }
    crowded.sessions = (crowded.sessions ?? []) + (1...9).map {
        AgentSession(id: "extra\($0)", sessionId: "extra\($0)", name: "Batch job \($0)", state: $0 % 2 == 0 ? "done" : "working",
                     startedAt: crowded.now.timeIntervalSince1970 * 1000 - Double($0) * 1_800_000)
    }
    let many = FloatingPanel(sources: crowded.sources)
    many.visibleFrames = { [short] }
    dropDown(many)
    _ = spin(3) { reminderIDs(many).count == 16 && taskIDs(many).count > 4 }
    layout(many, "shortScrolled")
    many.closeDropDown()
}

/// `Sparkline` stays for the This Week card: its points across, the highest value the highest.
@MainActor func sparklineStays() {
    let points = Sparkline.points([1, 3, 2], in: CGSize(width: 100, height: 40))
    result("sparkline.stays", points.count == 3 && points[0].x < points[1].x && points[1].x < points[2].x
           && points[1].y < points[0].y && points[1].y < points[2].y, "\(points)")
}

MainActor.assumeIsolated {
    NSApplication.shared.setActivationPolicy(.accessory)
    UIText.choice = "en"
    FloatingPanelView.glass = false  // an offscreen drawing has nothing behind it to blur
    // The glass see-through (nothing behind it, as `--showcase` draws it over its backdrop): the cards, more opaque
    // than it, are told apart from it by their alpha alone, in light and dark (`layout`).
    FloatingPanelView.behind = (NSImage(size: NSSize(width: 1, height: 1)), .zero)
    // As VoiceOver: SwiftUI's accessibility nodes are all there.
    _ = NSApp.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: true as NSNumber, with: "AXEnhancedUserInterface")
    lifecycle()
    sample()
    darkChinese()
    states()
    shortScreen()
    alone()
    sparklineStays()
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
