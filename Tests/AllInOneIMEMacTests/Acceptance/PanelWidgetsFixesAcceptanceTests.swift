import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMETestSupport
import Foundation
import Testing

/// Acceptance tests for the fixes to the menu bar panel's widgets (after 0.7.7's), from the spec, not from the code:
///
/// 1. One week everywhere: the week strip under the clock and the 本周 (this week) card both start on the system's
///    first weekday (`Calendar.current.firstWeekday`): Sunday, Monday or Saturday as the Mac is set. Only how the week
///    is cut changes: the days already stored are counted in the new week and none of them is dropped.
/// 2. The clock is scheduled from the wall clock: each next update at the next minute boundary of the time now, and
///    read again at once when the Mac's clock is set (`NSSystemClockDidChange`) or the day changes
///    (`NSCalendarDayChanged`); never more than one timer, and nothing listens while it's stopped.
/// 3. The battery is read off the main thread and less often: at once when the readings start, then every 30 s, and
///    when a power source changes (IOKit's notification); what it read is delivered on the main thread.
/// 4. A failed battery read changes nothing: the last good value stays (no flashing ring). A Mac without a battery
///    never has one: its ring stays hidden.
/// 5. The panel is at most 600 pt tall, and never taller than its screen's visible height less a margin (the Dock):
///    `FloatingPanel.maxPanelHeight(screenVisibleHeight:)`, a pure function.
/// 6. The header (with the refresh button) stays put; only the cards scroll.
/// 7. The panel has its height (its fitting size, capped as in 5) before it is first shown: never shown 0 pt tall.
///
/// The seams these tests use that the code didn't have yet (the implementer adds exactly these):
/// - `SystemSampling.watchPowerSources(_ changed: @escaping @MainActor () -> Void) -> (any PanelTimer)?`: a requirement
///   with a default implementation (an extension returning nil: nothing watched), so that other samplers needn't have
///   it; `MachSystemSampler`'s adds IOKit's `IOPSNotificationCreateRunLoopSource` to the main run loop and calls
///   `changed` there, until the token it returns is invalidated. `SystemMetrics` watches between `start` and `stop`.
/// - `SystemMetrics` and `PanelClock` time everything through their injected `PanelSchedule` (the battery's 30 s too),
///   and `PanelClock` listens to `NotificationCenter.default` between `start` and `stop`.
/// - `FloatingPanel.maxPanelHeight(screenVisibleHeight: CGFloat) -> CGFloat` (static).
/// - `FloatingPanel.visibleFrames: () -> [CGRect]` (default `{ NSScreen.screens.map(\.visibleFrame) }`): the screens'
///   visible frames the panel is placed in and capped by, as `prepareWindow` a test's hook.
/// - `WeekStrip.days(now: Date, calendar: Calendar) -> [Date]` (static): the strip's seven days, which its view shows
///   for `Calendar.current`.
///
/// The app's executable can't be imported here. `FixReadingsChild` compiles PanelSystemMetrics.swift alone with a
/// program driving `SystemMetrics` and `PanelClock` on a virtual run loop (time advanced by hand, the wall clock set by
/// hand: no real waiting but for a moment's delivery to the main thread); `FixPanelChild` compiles all of
/// Sources/AllInOneIME, main.swift's dispatch replaced, and drives the real `FloatingPanel` in an invisible window with
/// the self-test's stand-ins. Offline; no IOKit call (the samplers are fakes).
@Suite(.serialized)
struct PanelWidgetsFixesAcceptanceTests {
    // MARK: - 1. The week starts on the system's first weekday

    /// Every day of a week as today, the week's first day Sunday (1), Monday (2) or Saturday (7).
    @Test(arguments: [1, 2, 7])
    func theWeeksDaysStartOnTheCalendarsFirstWeekday(firstWeekday: Int) throws {
        let calendar = Week.calendar(firstWeekday)
        for today in try Week.todays(calendar) {
            let stats = WeekStats(now: { today }, calendar: calendar)
            let start = try Week.start(of: today, calendar)
            let expected = try (0..<7).map { try Week.key(Week.day($0, from: start, calendar), calendar) }
            let current = stats.snapshot(for: .current)
            let named = "first weekday \(firstWeekday), today \(Week.key(today, calendar))"
            #expect(current.days.map { Week.key($0.date, calendar) } == expected, "\(named)")
            let first = try #require(current.days.first, "\(named)")
            #expect(calendar.component(.weekday, from: first.date) == firstWeekday, "\(named)")
            let index = try #require(expected.firstIndex(of: Week.key(today, calendar)), "\(named): today not in \(expected)")
            #expect(current.todayIndex == index, "\(named)")
            #expect(current.days.map(\.isFuture) == (0..<7).map { $0 > index }, "\(named)")
            let before = try (-7 ..< 0).map { try Week.key(Week.day($0, from: start, calendar), calendar) }
            #expect(stats.snapshot(for: .previous).days.map { Week.key($0.date, calendar) } == before, "\(named): last week")
        }
    }

    /// This week counts from its first day through today; last week, and the same days of last week it's compared with,
    /// are the seven days before. The menu bar card's sparkline has this week's days so far, the first day first; the
    /// bars' weekday names and "through Friday" name the days they are.
    @Test(arguments: [1, 2, 7])
    func thisWeeksCountRunsFromTheFirstWeekdayThroughToday(firstWeekday: Int) throws {
        let calendar = Week.calendar(firstWeekday)
        for today in try Week.someTodays(calendar) {
            let clock = MovableNow(today)
            let stats = WeekStats(now: { clock.date }, calendar: calendar)
            let recorded = try Week.record(into: stats, clock: clock, today: today, calendar: calendar)
            try Week.expectWeeks(stats, recorded: recorded, today: today, calendar: calendar)
        }
    }

    /// Days stored while weeks started on Monday (usage.json, as the store wrote it), read with the system's first
    /// weekday: counted in its weeks; written back, none of them is dropped or changed.
    @Test(arguments: [1, 7, 2])
    func daysStoredWithMondayWeeksCountInTheSystemsWeekAndStay(firstWeekday: Int) async throws {
        let root = TestScratch.temporary("panel-fixes-week-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let mondays = Week.calendar(2)
        let calendar = Week.calendar(firstWeekday)
        for today in try Week.someTodays(calendar) {
            let folder = root.appendingPathComponent(Week.key(today, calendar), isDirectory: true)
            let keychain: SecretStore = .inMemory()
            let clock = MovableNow(today)
            let before = WeekStatsStore(applicationSupportDirectory: folder, now: { clock.date }, calendar: mondays, keychain: keychain)
            var recorded = try Week.record(into: before.stats, clock: clock, today: today, calendar: mondays)
            try await before.flush()
            let file = folder.appendingPathComponent("AllInOneIME/usage.json")
            let stored = try Week.storedDays(file)
            #expect(Set(stored.keys) == Set(recorded.keys), "stored: \(stored.keys.sorted())")

            clock.date = today
            let after = WeekStatsStore(applicationSupportDirectory: folder, now: { clock.date }, calendar: calendar, keychain: keychain)
            try Week.expectWeeks(after.stats, recorded: recorded, today: today, calendar: calendar)
            after.stats.recordCommand(id: "sig", source: .builtIn, bundleID: nil, usedAI: false)
            recorded[Week.key(today, calendar), default: 0] += 1
            try await after.flush()
            let rewritten = try Week.storedDays(file)
            let todayKey = Week.key(today, calendar)
            for (key, day) in stored where key != todayKey {
                #expect(rewritten[key] == day, "first weekday \(firstWeekday), today \(todayKey): \(key) changed or dropped")
            }
            #expect(Set(rewritten.keys).isSuperset(of: stored.keys), "\(rewritten.keys.sorted())")
            try Week.expectWeeks(after.stats, recorded: recorded, today: today, calendar: calendar)
        }
    }

    /// The calendar the app's week stats use by default is the system's: its first weekday (this test process's Mac).
    @Test func theDefaultWeekCalendarHasTheSystemsFirstWeekday() throws {
        let system = Calendar.current.firstWeekday
        #expect(WeekStats.defaultCalendar().firstWeekday == system)
        let today = Date()
        let first = try #require(WeekStats(now: { today }).snapshot(for: .current).days.first)
        #expect(Calendar.current.component(.weekday, from: first.date) == system)
    }

    /// The Mac set to start weeks on Sunday, Monday or Saturday (the child's locale, `-AppleLocale en_US@fw=…`): the
    /// week stats' default calendar, a store made with it, and the strip under the clock all start on that day, and
    /// the strip's days are the week stats' days.
    @Test(arguments: zip([1, 2, 7], ["sun", "mon", "sat"]))
    func theSystemsFirstWeekdayRulesTheStripAndTheWeekCard(firstWeekday: Int, name: String) throws {
        let report = try FixPanelChild.run(["calendar", "\(firstWeekday)", "-AppleLocale", "en_US@fw=\(name)"])
        for key in ["calendar.system", "calendar.weekStats", "calendar.store", "calendar.strip"] {
            try FixPanelChild.expect(report, key)
        }
    }

    /// The strip's seven days are the week stats' for the same calendar, today among them, whatever the first weekday.
    @Test func theWeekStripsDaysAreTheWeekStatsDays() throws {
        let report = try FixPanelChild.report.get()
        for key in ["strip.firstWeekday1", "strip.firstWeekday2", "strip.firstWeekday7"] {
            try FixPanelChild.expect(report, key)
        }
    }

    // MARK: - 2. The clock follows the wall clock

    @Test func theClockSetBackIsReadAgainAtOnceAndTheNextMinuteComesOnTime() throws {
        try FixReadingsChild.run("clockBack")
    }

    @Test func theClockSetBackUnnoticedIsOnTimeByTheNextMinute() throws {
        try FixReadingsChild.run("clockBackUnnoticed")
    }

    @Test func aNewDayIsReadAgainAtOnce() throws {
        try FixReadingsChild.run("clockDayChanged")
    }

    @Test func aStoppedClockHearsNoTimeChange() throws {
        try FixReadingsChild.run("clockClosed")
    }

    // MARK: - 3. The battery off the main thread, every 30 s and on a power change

    @Test func theBatteryIsReadOffTheMainThreadAndShownOnIt() throws {
        try FixReadingsChild.run("batteryOffMain")
    }

    @Test func theBatteryIsReadAtStartThenEveryThirtySeconds() throws {
        try FixReadingsChild.run("batteryEvery30s")
    }

    @Test func aPowerSourceChangeReadsTheBatteryOnlyWhileRunning() throws {
        try FixReadingsChild.run("batteryPowerChange")
    }

    @Test func thePanelReadsItsBatteryOffTheMainThread() throws {
        try FixPanelChild.expect(try FixPanelChild.report.get(), "battery.panelOffMain")
    }

    // MARK: - 4. A failed read changes nothing

    @Test func aFailedBatteryReadKeepsTheLastGoodValue() throws {
        try FixReadingsChild.run("batteryKeep")
    }

    @Test func aMacWithoutABatteryNeverShowsOne() throws {
        try FixReadingsChild.run("batteryNone")
    }

    // MARK: - 5. Never taller than the screen leaves

    @Test func theMostThePanelIsTallIs600OrTheScreensVisibleHeightLessAMargin() throws {
        try FixPanelChild.expect(try FixPanelChild.report.get(), "height.rule")
    }

    @Test func onAShortScreenThePanelIsCappedAndStaysAboveTheDock() throws {
        let report = try FixPanelChild.report.get()
        for key in ["short.cappedFromTheStart", "short.capped", "short.onScreen"] {
            try FixPanelChild.expect(report, key)
        }
    }

    // MARK: - 6. The header stays; the cards scroll

    @Test func scrolledToTheEndTheHeaderAndItsRefreshButtonStayPut() throws {
        let report = try FixPanelChild.report.get()
        try FixPanelChild.expect(report, "header.cardsScroll")
        try FixPanelChild.expect(report, "header.fixed")
    }

    // MARK: - 7. Sized before it's shown

    @Test func firstShownThePanelAlreadyHasItsFittingHeight() throws {
        let report = try FixPanelChild.report.get()
        try FixPanelChild.expect(report, "fit.neverShownAtZero")
        try FixPanelChild.expect(report, "fit.fittingFromTheStart")
    }
}

// MARK: - Weeks by hand

/// A `now` a test moves.
private final class MovableNow {
    var date: Date
    init(_ date: Date) { self.date = date }
}

private enum Week {
    static let zone = TimeZone(identifier: "Asia/Shanghai") ?? .current
    static let english = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    static let englishFull = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    static let chinese = ["日", "一", "二", "三", "四", "五", "六"]

    struct Missing: Error, CustomStringConvertible {
        let description: String
    }

    static func calendar(_ firstWeekday: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    /// "2026-11-29", as the stats' file names a day.
    static func key(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        func two(_ value: Int?) -> String { value.map { $0 < 10 ? "0\($0)" : "\($0)" } ?? "00" }
        return "\(parts.year ?? 0)-\(two(parts.month))-\(two(parts.day))"
    }

    /// The start of the day `offset` days after `date`'s.
    static func day(_ offset: Int, from date: Date, _ calendar: Calendar) throws -> Date {
        guard let moved = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: date)) else {
            throw Missing(description: "no day \(offset) from \(date)")
        }
        return calendar.startOfDay(for: moved)
    }

    /// The latest day on or before `date` that is the calendar's first weekday.
    static func start(of date: Date, _ calendar: Calendar) throws -> Date {
        var day = calendar.startOfDay(for: date)
        for _ in 0..<7 {
            if calendar.component(.weekday, from: day) == calendar.firstWeekday { return day }
            day = try Self.day(-1, from: day, calendar)
        }
        throw Missing(description: "no first weekday \(calendar.firstWeekday) in the week before \(date)")
    }

    /// Sunday 29 November to Saturday 5 December 2026, each at 15:00.
    static func todays(_ calendar: Calendar) throws -> [Date] {
        guard let sunday = calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 15)) else {
            throw Missing(description: "no 29 November 2026")
        }
        return try (0..<7).map { try day($0, from: sunday, calendar).addingTimeInterval(15 * 3600) }
    }

    /// A Sunday, a Wednesday and a Saturday: each the first or the last day of some first weekday's week.
    static func someTodays(_ calendar: Calendar) throws -> [Date] {
        let all = try todays(calendar)
        return [all[0], all[3], all[6]]
    }

    /// Commands on each of the 21 days up to `today`, a different number each day (1 the oldest … 21 today), at noon;
    /// `now` back to `today` afterwards. The counts by day.
    static func record(into stats: WeekStats, clock: MovableNow, today: Date, calendar: Calendar) throws -> [String: Int] {
        var recorded: [String: Int] = [:]
        for index in 0..<21 {
            let day = try day(index - 20, from: today, calendar)
            clock.date = day.addingTimeInterval(12 * 3600)
            for _ in 0...index { stats.recordCommand(id: "sig", source: .builtIn, bundleID: nil, usedAI: false) }
            recorded[key(day, calendar)] = index + 1
        }
        clock.date = today
        return recorded
    }

    /// This week and last as `stats` shows them for `today`, against what was recorded.
    static func expectWeeks(_ stats: WeekStats, recorded: [String: Int], today: Date, calendar: Calendar) throws {
        let named = "first weekday \(calendar.firstWeekday), today \(key(today, calendar))"
        let start = try start(of: today, calendar)
        let thisWeek = try (0..<7).map { try day($0, from: start, calendar) }
        let lastWeek = try (-7 ..< 0).map { try day($0, from: start, calendar) }
        let index = try #require(thisWeek.firstIndex { calendar.isDate($0, inSameDayAs: today) }, "\(named)")
        let counts = thisWeek.enumerated().map { $0.offset > index ? 0 : recorded[key($0.element, calendar)] ?? 0 }
        let lastCounts = lastWeek.map { recorded[key($0, calendar)] ?? 0 }
        let soFar = counts.prefix(index + 1).reduce(0, +)
        let sameDaysLastWeek = lastCounts.prefix(index + 1).reduce(0, +)

        let current = stats.snapshot(for: .current)
        #expect(current.days.map { key($0.date, calendar) } == thisWeek.map { key($0, calendar) }, "\(named)")
        #expect(current.days.map(\.commandCount) == counts, "\(named): each day's count")
        #expect(current.commandCount == soFar, "\(named): this week so far")
        #expect(current.comparison?.count == soFar, "\(named)")
        #expect(current.comparison?.lastWeekCount == sameDaysLastWeek, "\(named): the same days of last week")
        let previous = stats.snapshot(for: .previous)
        #expect(previous.days.map(\.commandCount) == lastCounts, "\(named): last week's days")
        #expect(previous.commandCount == lastCounts.reduce(0, +), "\(named): last week")

        let row = try #require(WeekStatsMenuBar.row(stats: stats, language: "en"), "\(named): no card")
        #expect(row.days == Array(counts.prefix(index + 1)), "\(named): the card's days so far, the first day first")
        #expect(row.count == "\(soFar)", "\(named): the card's count")

        let weekdays = thisWeek.map { calendar.component(.weekday, from: $0) - 1 }
        #expect(WeekStatsText(current, language: "en").weekdayLabels(forShare: true) == weekdays.map { english[$0] }, "\(named)")
        #expect(WeekStatsText(current, language: "zh-Hans").weekdayLabels(forShare: true) == weekdays.map { chinese[$0] }, "\(named)")
        let subtitle = WeekStatsText(current, language: "en").dateSubtitle
        #expect(subtitle.hasSuffix("through " + englishFull[weekdays[index]]), "\(named): \(subtitle)")
    }

    /// usage.json's days, each as its JSON (keys sorted).
    static func storedDays(_ file: URL) throws -> [String: Data] {
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: file))
        let days = try #require((object as? [String: Any])?["days"] as? [String: Any], "no days in \(file.lastPathComponent)")
        return try days.mapValues { try JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys]) }
    }
}

// MARK: - SystemMetrics and PanelClock alone

private enum FixReadingsChild {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    static func run(_ scenario: String) throws {
        let result = try output(scenario)
        #expect(result.status == 0 && result.output.contains("FIXES PASS \(scenario)"), "\(result.output)")
    }

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("panel-fixes-readings-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("Main.swift")
        try program.write(to: main, atomically: true, encoding: .utf8)
        let source = repository.appendingPathComponent("Sources/AllInOneIME/PanelSystemMetrics.swift").path
        let executable = scratch.appendingPathComponent("readings")
        let swiftc = try SourceCompiler.compile(repository: repository, sources: [source, main.path], executable: executable,
                                                parseAsLibrary: true, timeout: 300)
        guard swiftc.status == 0 else { throw Failure(description: "compiling PanelSystemMetrics.swift with the program:\n\(swiftc.output)") }
        return executable
    }

    static func output(_ scenario: String) throws -> (status: Int32, output: String) {
        let executable = try compiled.get()
        // A file, not a pipe (a pipe's buffer can fill).
        let log = TestScratch.temporary("panel-fixes-readings-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close(); try? FileManager.default.removeItem(at: log) }
        let process = Process()
        process.executableURL = executable
        process.arguments = [scenario]
        process.currentDirectoryURL = repository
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

    /// The Mac as a script, its battery read from any thread: each reading by the index of the call (nil: couldn't be
    /// read); the power source watchers it was asked for, which a test tells of a change by hand.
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
        private var reads = 0, readsOnMain = 0

        var power: (Int) -> BatteryReading? {
            get { lock.withLock { reading } }
            set { lock.withLock { reading = newValue } }
        }
        var batteryReads: Int { lock.withLock { reads } }
        var batteryReadsOnMain: Int { lock.withLock { readsOnMain } }
        /// The watchers not invalidated.
        var watching: Int { watches.filter { !$0.invalidated }.count }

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
                defer {
                    reads += 1
                    if Thread.isMainThread { readsOnMain += 1 }
                }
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

    /// Every value `SystemMetrics.battery` was set to, and whether each was set on the main thread.
    @MainActor final class BatteryLog {
        private(set) var values: [BatteryReading?] = []
        private(set) var offMain = 0
        private var watching: AnyCancellable?
        init(_ metrics: SystemMetrics) {
            watching = metrics.$battery.sink { [weak self] value in
                if !Thread.isMainThread { self?.offMain += 1 }
                self?.values.append(value)
            }
        }
        /// After the first good value, none went (nil).
        var neverLost: Bool { values.drop { $0 == nil }.allSatisfy { $0 != nil } }
        func stop() { watching?.cancel() }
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

    /// The Mac's wall clock: the virtual run loop's time from `start`, plus however far the clock was set since.
    @MainActor final class Wall {
        let start: Date
        let loop: VirtualLoop
        var offset: TimeInterval = 0
        init(_ start: Date, _ loop: VirtualLoop) { (self.start, self.loop) = (start, loop) }
        var now: Date { start.addingTimeInterval(loop.elapsed + offset) }
    }

    let kathmandu: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kathmandu") ?? .current  // UTC+5:45
        return calendar
    }()

    func at(_ hour: Int, _ minute: Int, _ second: Int, _ fraction: Double = 0, day: Int = 3) -> Date {
        let whole = kathmandu.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute, second: second))
        return (whole ?? Date(timeIntervalSinceReferenceDate: 0)).addingTimeInterval(fraction)
    }

    func minute(_ date: Date) -> Int { kathmandu.component(.minute, from: date) }

    @MainActor func post(_ name: Notification.Name) {
        NotificationCenter.default.post(name: name, object: nil)
        settle(0.05)
    }

    // MARK: The clock

    @MainActor func clockBackScenario() {
        let loop = VirtualLoop()
        let wall = Wall(at(9, 41, 50), loop)
        let clock = PanelClock(now: { wall.now }, schedule: loop.schedule)
        clock.start()
        loop.advance(5)  // 09:41:55
        wall.offset = -30.5  // the Mac's clock set back: 09:41:24.5
        post(.NSSystemClockDidChange)
        Spec.check(same(clock.date, at(9, 41, 24, 0.5)), "set back: read again at once: \(clock.date)")
        Spec.check(loop.live == 1, "set back: still one timer (\(loop.live))")
        loop.advance(35.4)  // 09:41:59.9
        Spec.check(minute(clock.date) == 41, "09:41:59.9: still 09:41: \(clock.date)")
        loop.advance(0.6)  // 09:42:00.5
        Spec.check(minute(clock.date) == 42 && clock.date >= at(9, 42, 0), "09:42:00.5: 09:42, not up to a minute late: \(clock.date)")
        loop.advance(60)  // 09:43:00.5
        Spec.check(minute(clock.date) == 43, "09:43:00.5: 09:43: \(clock.date)")
        Spec.check(loop.live == 1, "one timer (\(loop.live))")

        wall.offset += 3600 + 15  // set forward: 10:43:15.5
        post(.NSSystemClockDidChange)
        Spec.check(same(clock.date, wall.now), "set forward: read again at once: \(clock.date) vs \(wall.now)")
        loop.advance(44.4)  // 10:43:59.9
        Spec.check(minute(clock.date) == 43, "10:43:59.9: still 10:43: \(clock.date)")
        loop.advance(0.6)  // 10:44:00.5
        Spec.check(minute(clock.date) == 44 && clock.date >= at(10, 44, 0), "10:44:00.5: 10:44 on time: \(clock.date)")
        Spec.check(loop.live == 1, "one timer (\(loop.live))")
        clock.stop()
        Spec.check(!clock.isRunning && loop.live == 0, "stop: no timer left (\(loop.live))")
    }

    /// The clock set back while nothing was told (the notification missed): the next update finds the time and
    /// schedules the one after from it.
    @MainActor func clockBackUnnoticedScenario() {
        let loop = VirtualLoop()
        let wall = Wall(at(9, 41, 50), loop)
        let clock = PanelClock(now: { wall.now }, schedule: loop.schedule)
        clock.start()
        loop.advance(5)
        wall.offset = -30.5  // 09:41:24.5, nobody told
        loop.advance(36)  // 09:42:00.5
        Spec.check(minute(clock.date) == 42 && clock.date >= at(9, 42, 0),
                   "09:42:00.5 on the Mac's clock: 09:42 shown, not a minute late: \(clock.date)")
        loop.advance(60)  // 09:43:00.5
        Spec.check(minute(clock.date) == 43, "09:43:00.5: 09:43: \(clock.date)")
        Spec.check(loop.live == 1, "one timer (\(loop.live))")
        clock.stop()
        Spec.check(loop.live == 0, "stop: no timer left")
    }

    @MainActor func clockDayChangedScenario() {
        let loop = VirtualLoop()
        let wall = Wall(at(23, 59, 30), loop)
        let clock = PanelClock(now: { wall.now }, schedule: loop.schedule)
        clock.start()
        loop.advance(2)  // 23:59:32
        wall.offset = 40  // asleep a moment: 00:00:12 on 4 December
        post(.NSCalendarDayChanged)
        Spec.check(same(clock.date, wall.now), "a new day: read again at once: \(clock.date) vs \(wall.now)")
        Spec.check(loop.live == 1, "one timer (\(loop.live))")
        loop.advance(48.5)  // 00:01:00.5
        Spec.check(minute(clock.date) == 1 && kathmandu.component(.day, from: clock.date) == 4,
                   "00:01:00.5: 00:01 of the 4th, on time: \(clock.date)")
        clock.stop()
        Spec.check(loop.live == 0, "stop: no timer left")
    }

    @MainActor func clockClosedScenario() {
        let loop = VirtualLoop()
        let wall = Wall(at(9, 41, 50), loop)
        let clock = PanelClock(now: { wall.now }, schedule: loop.schedule)
        wall.offset = -100
        post(.NSSystemClockDidChange)
        post(.NSCalendarDayChanged)
        Spec.check(!clock.isRunning && loop.made.isEmpty && same(clock.date, at(9, 41, 50)),
                   "never started: a time change starts nothing and reads nothing (\(loop.made.count) timers, \(clock.date))")
        clock.start()
        loop.advance(3)
        clock.stop()
        let made = loop.made.count, shown = clock.date
        wall.offset = -200
        post(.NSSystemClockDidChange)
        post(.NSCalendarDayChanged)
        Spec.check(!clock.isRunning && loop.live == 0 && loop.made.count == made && same(clock.date, shown),
                   "stopped: a time change starts nothing and reads nothing (\(loop.made.count - made) more timers, \(clock.date))")
        clock.start()
        Spec.check(clock.isRunning && loop.live == 1 && same(clock.date, wall.now), "started again: the time now, one timer")
        clock.stop()
    }

    // MARK: The battery

    let half = BatteryReading(fraction: 0.5, charging: false)

    @MainActor func steadyMac() -> Script {
        let mac = Script()
        mac.used = { _ in (1, 2) }
        mac.tick = { index in (UInt64(index * 10), UInt64(index * 100)) }
        return mac
    }

    @MainActor func batteryOffMainScenario() {
        let loop = VirtualLoop()
        let mac = steadyMac()
        mac.power = { _ in BatteryReading(fraction: 0.82, charging: false) }
        let metrics = SystemMetrics(sampler: mac, schedule: loop.schedule)
        let log = BatteryLog(metrics)
        metrics.start()
        let shown = waitFor { metrics.battery == BatteryReading(fraction: 0.82, charging: false) }
        Spec.check(shown, "started: the battery read and shown within a second: \(String(describing: metrics.battery))")
        Spec.check(mac.batteryReads >= 1 && mac.batteryReadsOnMain == 0,
                   "read off the main thread: \(mac.batteryReadsOnMain) of \(mac.batteryReads) reads on it")
        Spec.check(log.offMain == 0, "shown (set) on the main thread: \(log.offMain) times off it")
        loop.advance(30)
        _ = waitFor { mac.batteryReads >= 2 }
        settle()
        Spec.check(mac.batteryReads >= 2 && mac.batteryReadsOnMain == 0 && log.offMain == 0,
                   "30 s on: read again off the main thread (\(mac.batteryReadsOnMain) of \(mac.batteryReads) on it)")
        metrics.stop()
        log.stop()
    }

    @MainActor func batteryEvery30sScenario() {
        let loop = VirtualLoop()
        let mac = steadyMac()
        mac.power = { _ in half }
        let metrics = SystemMetrics(sampler: mac, schedule: loop.schedule)
        settle()
        Spec.check(mac.batteryReads == 0, "made: nothing read (\(mac.batteryReads))")
        metrics.start()
        Spec.check(waitFor { mac.batteryReads == 1 } && waitFor { metrics.battery == half }, "start: one read at once (\(mac.batteryReads))")
        loop.advance(28)
        settle()
        Spec.check(mac.batteryReads == 1, "not every 2 s: \(mac.batteryReads) reads in 28 s")
        Spec.check(mac.memoryReads == 15, "the CPU and the memory still every 2 s: \(mac.memoryReads) in 28 s")
        loop.advance(2)
        Spec.check(waitFor { mac.batteryReads == 2 }, "at 30 s: read again (\(mac.batteryReads))")
        loop.advance(29.9)
        settle()
        Spec.check(mac.batteryReads == 2, "not before 60 s: \(mac.batteryReads)")
        loop.advance(0.1)
        Spec.check(waitFor { mac.batteryReads == 3 }, "at 60 s: \(mac.batteryReads)")
        loop.advance(300)
        _ = waitFor { mac.batteryReads >= 13 }
        settle()
        Spec.check(mac.batteryReads == 13, "five minutes more: every 30 s, ten reads: \(mac.batteryReads - 3)")
        metrics.stop()
        let stopped = mac.batteryReads
        loop.advance(120)
        settle()
        Spec.check(mac.batteryReads == stopped, "stopped, two minutes: nothing read (\(mac.batteryReads - stopped))")
        metrics.start()
        Spec.check(waitFor { mac.batteryReads == stopped + 1 }, "started again: a read at once (\(mac.batteryReads - stopped))")
        metrics.stop()
        Spec.check(mac.batteryReadsOnMain == 0, "none on the main thread: \(mac.batteryReadsOnMain)")
    }

    @MainActor func batteryPowerChangeScenario() {
        let loop = VirtualLoop()
        let mac = steadyMac()
        mac.power = { _ in half }
        let metrics = SystemMetrics(sampler: mac, schedule: loop.schedule)
        Spec.check(mac.watches.isEmpty, "made: no power source watched (\(mac.watches.count))")
        metrics.start()
        _ = waitFor { mac.batteryReads == 1 && metrics.battery == half }
        Spec.check(mac.watching == 1, "started: the power sources watched, once (\(mac.watching))")
        let plugged = BatteryReading(fraction: 0.5, charging: true)
        mac.power = { _ in plugged }
        mac.powerChanged()  // plugged in
        Spec.check(waitFor { metrics.battery == plugged }, "a power source changed: read again at once: \(String(describing: metrics.battery))")
        Spec.check(mac.batteryReads == 2 && mac.batteryReadsOnMain == 0, "one more read, off the main thread (\(mac.batteryReads), \(mac.batteryReadsOnMain) on it)")
        metrics.start()
        Spec.check(mac.watching == 1, "started again while running: still watched once (\(mac.watching))")
        metrics.stop()
        Spec.check(mac.watching == 0, "stopped: no longer watched (\(mac.watching))")
        let stopped = mac.batteryReads
        mac.powerChanged()
        loop.advance(60)
        settle()
        Spec.check(mac.batteryReads == stopped, "stopped: nothing read (\(mac.batteryReads - stopped))")
        metrics.start()
        Spec.check(mac.watching == 1 && waitFor { mac.batteryReads == stopped + 1 }, "started again: watched and read at once")
        metrics.stop()
        Spec.check(mac.watching == 0, "stopped: no longer watched")
    }

    @MainActor func batteryKeepScenario() {
        let loop = VirtualLoop()
        let mac = steadyMac()
        let lower = BatteryReading(fraction: 0.4, charging: true)
        mac.power = Script.each([half, nil, nil, lower])
        let metrics = SystemMetrics(sampler: mac, schedule: loop.schedule)
        let log = BatteryLog(metrics)
        metrics.start()
        Spec.check(waitFor { metrics.battery == half }, "the first read: 50%: \(String(describing: metrics.battery))")
        mac.powerChanged()
        Spec.check(waitFor { mac.batteryReads == 2 }, "read again on a power change (\(mac.batteryReads))")
        settle()
        Spec.check(metrics.battery == half, "a failed read changes nothing: \(String(describing: metrics.battery))")
        loop.advance(30)
        Spec.check(waitFor { mac.batteryReads == 3 }, "read again at 30 s (\(mac.batteryReads))")
        settle()
        Spec.check(metrics.battery == half, "nor a second one: \(String(describing: metrics.battery))")
        mac.powerChanged()
        Spec.check(waitFor { metrics.battery == lower }, "a good read again: shown: \(String(describing: metrics.battery))")
        Spec.check(log.neverLost, "the ring never went in between: \(log.values)")
        Spec.check(log.offMain == 0, "set on the main thread: \(log.offMain) times off it")
        metrics.stop()
        log.stop()
    }

    @MainActor func batteryNoneScenario() {
        let loop = VirtualLoop()
        let mac = steadyMac()
        mac.power = { _ in nil }
        let metrics = SystemMetrics(sampler: mac, schedule: loop.schedule)
        let log = BatteryLog(metrics)
        metrics.start()
        _ = waitFor { mac.batteryReads == 1 }
        settle()
        mac.powerChanged()
        _ = waitFor { mac.batteryReads == 2 }
        loop.advance(30)
        _ = waitFor { mac.batteryReads == 3 }
        settle()
        Spec.check(mac.batteryReads == 3, "read at start, on the change and at 30 s: \(mac.batteryReads)")
        Spec.check(metrics.battery == nil && log.values.allSatisfy { $0 == nil }, "no battery: never one (\(log.values))")
        metrics.stop()
        log.stop()
    }

    @main struct FixReadingsMain {
        @MainActor static func main() {
            let scenario = CommandLine.arguments.dropFirst().first ?? ""
            switch scenario {
            case "clockBack": clockBackScenario()
            case "clockBackUnnoticed": clockBackUnnoticedScenario()
            case "clockDayChanged": clockDayChangedScenario()
            case "clockClosed": clockClosedScenario()
            case "batteryOffMain": batteryOffMainScenario()
            case "batteryEvery30s": batteryEvery30sScenario()
            case "batteryPowerChange": batteryPowerChangeScenario()
            case "batteryKeep": batteryKeepScenario()
            case "batteryNone": batteryNoneScenario()
            default:
                print("FAIL: no scenario \(scenario)")
                exit(2)
            }
            print(Spec.failures == 0 ? "FIXES PASS \(scenario)" : "FIXES FAIL \(scenario) (\(Spec.failures))")
            exit(Spec.failures == 0 ? 0 : 1)
        }
    }
    """#
}

// MARK: - The whole panel

private enum FixPanelChild {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }
    static let report: Result<[String: String], Error> = Result { try run(["panel"]) }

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

// MARK: - PanelWidgetsFixesAcceptanceTests' child (in place of main.swift's dispatch)

/// "key<TAB>pass|fail<TAB>detail" for the test to read.
func result(_ key: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    let said = detail().replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\t", with: " ")
    print("\(key)\t\(ok ? "pass" : "fail")\t\(said)")
}

final class Gate { var closed = true }

@MainActor func spin(_ seconds: TimeInterval, until done: () -> Bool = { false }) -> Bool {
    let deadline = Date().addingTimeInterval(seconds)
    while !done(), Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
    return done()
}

@MainActor func realScreen() -> CGRect {
    NSScreen.screens.first?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 875)
}

/// The menu bar icon's frame over `screen`'s visible frame.
func anchor(on screen: CGRect) -> CGRect { CGRect(x: screen.maxX - 260, y: screen.maxY, width: 22, height: 24) }

/// The panel's window each time it was ordered in or out, at that moment (`isVisible` observed): visible, how tall.
final class Orderings {
    var seen: [(visible: Bool, height: CGFloat)] = []
    var observations: [NSKeyValueObservation] = []
}
let orderings = Orderings()

/// Dropped down in an invisible, click-through window, "seen" while ordered in; its orderings recorded.
@MainActor func invisible(_ panel: FloatingPanel) {
    panel.prepareWindow = { window in
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        orderings.observations.append(window.observe(\.isVisible, options: [.new]) { window, _ in
            orderings.seen.append((visible: window.isVisible, height: window.frame.height))
        })
    }
    panel.checksOcclusion = false
}

@MainActor func standIns() -> PanelStandIns {
    let stand = PanelStandIns()
    stand.sample(chinese: false)
    return stand
}

/// Many reminders and tasks: more than a short screen shows.
@MainActor func crowded() -> PanelStandIns {
    let crowded = standIns()
    crowded.reminders += (1...14).map {
        RemindersBridge.Reminder(id: "extra\($0)", title: "Errand \($0)", due: nil, hasTime: false, overdue: false)
    }
    crowded.sessions = (crowded.sessions ?? []) + (1...9).map {
        AgentSession(id: "extra\($0)", sessionId: "extra\($0)", name: "Batch job \($0)", state: $0 % 2 == 0 ? "done" : "working",
                     startedAt: crowded.now.timeIntervalSince1970 * 1000 - Double($0) * 1_800_000)
    }
    return crowded
}

@MainActor func reminderIDs(_ panel: FloatingPanel) -> [String] {
    if case let .list(items) = panel.reminders { return items.map(\.id) }
    return []
}

@MainActor func taskIDs(_ panel: FloatingPanel) -> [String] {
    if case let .list(rows) = panel.tasks { return rows.map(\.id) }
    return []
}

/// Dropped down below `anchor`, its window looked at right away and then on every turn of the run loop for `seconds`:
/// whether it was on screen, and how tall.
@MainActor func showWatched(_ panel: FloatingPanel, below anchor: CGRect, for seconds: TimeInterval) -> [(visible: Bool, height: CGFloat)] {
    var seen: [(visible: Bool, height: CGFloat)] = []
    func look() {
        if let window = panel.window {
            seen.append((visible: window.isVisible, height: window.frame.height))
        } else {
            seen.append((visible: false, height: 0))
        }
    }
    panel.show(below: anchor)
    look()
    let deadline = Date().addingTimeInterval(seconds)
    while Date() < deadline {
        RunLoop.main.run(until: Date().addingTimeInterval(0.002))
        look()
    }
    return seen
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

/// What it says and where it is on the screen, each node that says something.
@MainActor func shown(_ panel: FloatingPanel) -> [(text: String, frame: CGRect)] {
    guard let window = panel.window else { return [] }
    return nodes(window).compactMap { node -> (text: String, frame: CGRect)? in
        let text = said(node)
        guard !text.isEmpty, let frame = (ax(node, "accessibilityFrame") as? NSValue)?.rectValue else { return nil }
        return (text: text, frame: frame)
    }
}

@MainActor func views(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap { views($0) } }

func dayKey(_ date: Date, _ calendar: Calendar) -> String { WeekStats.key(date, calendar: calendar) }

// MARK: 1. The week strip

@MainActor func strip() {
    for firstWeekday in [1, 2, 7] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        calendar.firstWeekday = firstWeekday
        var wrong: [String] = []
        let sunday = calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 15)) ?? Date()
        for offset in 0..<7 {
            let today = calendar.date(byAdding: .day, value: offset, to: sunday) ?? sunday
            let days = WeekStrip.days(now: today, calendar: calendar).map { dayKey($0, calendar) }
            let week = WeekStats(now: { today }, calendar: calendar).snapshot(for: .current).days.map { dayKey($0.date, calendar) }
            let first = WeekStrip.days(now: today, calendar: calendar).first.map { calendar.component(.weekday, from: $0) }
            if days != week || days.count != 7 || first != firstWeekday || !days.contains(dayKey(today, calendar)) {
                wrong.append("today \(dayKey(today, calendar)): strip \(days), week \(week)")
            }
        }
        result("strip.firstWeekday\(firstWeekday)", wrong.isEmpty, wrong.joined(separator: "; "))
    }
}

/// The Mac set (this child's locale) to start weeks on `expected`.
@MainActor func systemCalendar(_ expected: Int) {
    let system = Calendar.current
    result("calendar.system", system.firstWeekday == expected,
           "the child's calendar starts weeks on \(system.firstWeekday) (\(Locale.current.identifier)); expected \(expected)")
    let today = Date()
    let week = WeekStats(now: { today }).snapshot(for: .current).days.map(\.date)
    let firstOfWeek = week.first.map { system.component(.weekday, from: $0) }
    result("calendar.weekStats", WeekStats.defaultCalendar().firstWeekday == expected && firstOfWeek == expected
           && week.contains { system.isDate($0, inSameDayAs: today) },
           "default calendar's \(WeekStats.defaultCalendar().firstWeekday), the week starts on \(String(describing: firstOfWeek))")
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("panel-fixes-calendar-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = WeekStatsStore(applicationSupportDirectory: folder, now: { today })
    let stored = store.stats.snapshot(for: .current).days.first.map { system.component(.weekday, from: $0.date) }
    result("calendar.store", stored == expected, "a store's week starts on \(String(describing: stored))")
    let days = WeekStrip.days(now: today, calendar: system).map { dayKey($0, system) }
    result("calendar.strip", days == week.map { dayKey($0, system) }, "strip \(days), week \(week.map { dayKey($0, system) })")
}

// MARK: 5. The height rule

@MainActor func heightRule() {
    var wrong: [String] = []
    for tall in [2160, 1415, 1055, 900, 800, 700] as [CGFloat] {
        let most = FloatingPanel.maxPanelHeight(screenVisibleHeight: tall)
        if most != 600 { wrong.append("a \(tall) pt screen: \(most), not 600") }
    }
    let margin = 500 - FloatingPanel.maxPanelHeight(screenVisibleHeight: 500)
    if !(margin > 0 && margin <= 48) { wrong.append("the margin under a 500 pt screen is \(margin)") }
    for short in [240, 300, 400, 450, 560, 600] as [CGFloat] {
        let most = FloatingPanel.maxPanelHeight(screenVisibleHeight: short)
        if abs(most - (short - margin)) > 0.001 { wrong.append("a \(short) pt screen: \(most), not \(short - margin)") }
    }
    var last: CGFloat = 0
    for tall in stride(from: CGFloat(100), through: 2000, by: 10) {
        let most = FloatingPanel.maxPanelHeight(screenVisibleHeight: tall)
        if most < last || most > 600 || most > tall || most < 0 { wrong.append("a \(tall) pt screen: \(most) after \(last)") }
        last = most
    }
    result("height.rule", wrong.isEmpty, wrong.prefix(8).joined(separator: "; "))
}

// MARK: 7. Sized before it's shown

@MainActor func fitBeforeShown() {
    // Nothing read yet (the reminders and the tasks held): nothing changes its height while it's watched.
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
    let panel = FloatingPanel(sources: holding)
    invisible(panel)
    orderings.seen = []
    let seen = showWatched(panel, below: anchor(on: realScreen()), for: 1)
    let onScreen = seen.filter(\.visible)
    // The moment it was ordered in (as it happened); else the first look after `show`.
    let orderedIn = orderings.seen.first { $0.visible }
    let first = (orderedIn ?? onScreen.first)?.height ?? 0
    let settled = panel.window?.frame.height ?? 0
    var changes: [Int] = []
    for height in onScreen.map({ Int($0.height.rounded()) }) where changes.last != height { changes.append(height) }
    let when = orderedIn == nil ? "first looked at" : "ordered in"
    result("fit.neverShownAtZero", !onScreen.isEmpty && first >= 1 && onScreen.allSatisfy { $0.height >= 1 },
           "\(when) \(first) pt tall, then \(changes) over \(onScreen.count) looks")
    result("fit.fittingFromTheStart", settled > 0 && abs(first - settled) <= 1,
           "\(when) \(first) pt tall, \(settled) pt once laid out (heights in turn \(changes))")
    panel.closeDropDown()
    gate.closed = false
}

// MARK: 5 and 6 on a short screen

@MainActor func shortScreen() {
    let real = realScreen()
    let short = CGRect(x: real.minX, y: real.maxY - 240, width: real.width, height: 240)
    let most = FloatingPanel.maxPanelHeight(screenVisibleHeight: short.height)
    let panel = FloatingPanel(sources: crowded().sources)
    panel.visibleFrames = { [short] }
    invisible(panel)
    orderings.seen = []
    let seen = showWatched(panel, below: anchor(on: short), for: 0.3)
    let onScreen = seen.filter(\.visible)
    let first = (orderings.seen.first { $0.visible } ?? onScreen.first)?.height ?? 0
    result("short.cappedFromTheStart", abs(first - most) <= 1 && onScreen.allSatisfy { $0.height <= most + 0.5 },
           "at most \(most): ordered in \(first) pt tall, then \(onScreen.map { Int($0.height.rounded()) }.prefix(20))")
    _ = spin(3) { reminderIDs(panel).count == 16 && taskIDs(panel).count > 4 }
    _ = spin(0.5)
    guard let window = panel.window else {
        for key in ["short.capped", "short.onScreen", "header.cardsScroll", "header.fixed"] { result(key, false, "no window") }
        return
    }
    result("short.capped", abs(window.frame.height - most) <= 1, "\(window.frame.height) pt tall, at most \(most)")
    result("short.onScreen", window.frame.minY >= short.minY - 0.5 && window.frame.maxY <= short.maxY + 0.5,
           "\(window.frame) on \(short)")
    headerStays(panel, window)
    panel.closeDropDown()
}

/// Scrolled from one end to the other, the cards move and the refresh button doesn't.
@MainActor func headerStays(_ panel: FloatingPanel, _ window: NSWindow) {
    func refresh() -> CGRect? { shown(panel).first { $0.text == "Refresh" }?.frame }
    let scrolls = window.contentView.map(views)?.compactMap { $0 as? NSScrollView }
        .filter { ($0.documentView?.frame.height ?? 0) > $0.contentView.bounds.height + 1 } ?? []
    guard let scroll = scrolls.first, let before = refresh() else {
        let all = window.contentView.map(views)?.compactMap { $0 as? NSScrollView }.map { "\($0.documentView?.frame.height ?? 0) in \($0.contentView.bounds.height)" } ?? []
        result("header.cardsScroll", false, "nothing to scroll: scroll views \(all)")
        result("header.fixed", false, "refresh button at \(String(describing: refresh())), scroll views \(all)")
        return
    }
    let cards = shown(panel).filter { $0.text != "Refresh" }
    let clip = scroll.contentView
    let travel = (scroll.documentView?.frame.height ?? 0) - clip.bounds.height
    let end: CGFloat = clip.bounds.origin.y < travel / 2 ? travel : 0
    clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: end))
    scroll.reflectScrolledClipView(clip)
    _ = spin(0.3)
    let after = refresh()
    let now = shown(panel)
    let moved = cards.filter { card in !now.contains { $0.text == card.text && abs($0.frame.minY - card.frame.minY) <= 1 } }
    result("header.cardsScroll", !moved.isEmpty, "scrolled \(travel) pt: \(moved.count) of \(cards.count) cards moved")
    let stayed = after.map { abs($0.minY - before.minY) <= 0.5 && abs($0.minX - before.minX) <= 0.5 } ?? false
    result("header.fixed", stayed && after.map { window.frame.insetBy(dx: -1, dy: -1).contains($0) } == true,
           "refresh button at \(before), scrolled to the end at \(String(describing: after)), the window \(window.frame)")
}

// MARK: 3. The panel's battery off the main thread

/// The design's readings, counting the battery's reads on the main thread.
final class OffMainSampler: SystemSampling, @unchecked Sendable {
    let inner: any SystemSampling
    private let lock = NSLock()
    private var reads = 0, onMain = 0
    init(_ inner: any SystemSampling) { self.inner = inner }
    var counts: (reads: Int, onMain: Int) { lock.withLock { (reads, onMain) } }
    func cpuTicks() -> (busy: UInt64, total: UInt64)? { inner.cpuTicks() }
    func memory() -> (used: UInt64, total: UInt64)? { inner.memory() }
    func battery() -> BatteryReading? {
        lock.withLock {
            reads += 1
            if Thread.isMainThread { onMain += 1 }
        }
        return BatteryReading(fraction: 0.82, charging: false)
    }
}

@MainActor func batteryInPanel() {
    let sampler = OffMainSampler(FakeSampler.design())
    var sources = standIns().sources
    sources.sampler = sampler
    let panel = FloatingPanel(sources: sources)
    invisible(panel)
    panel.show(below: anchor(on: realScreen()))
    let read = spin(1) { panel.metrics.battery != nil }
    let counts = sampler.counts
    result("battery.panelOffMain", read && counts.reads > 0 && counts.onMain == 0
           && panel.metrics.battery == BatteryReading(fraction: 0.82, charging: false),
           "\(counts.onMain) of \(counts.reads) reads on the main thread, shown \(String(describing: panel.metrics.battery))")
    panel.closeDropDown()
}

MainActor.assumeIsolated {
    NSApplication.shared.setActivationPolicy(.accessory)
    UIText.choice = "en"
    FloatingPanelView.glass = false  // an offscreen drawing has nothing behind it to blur
    // As VoiceOver: SwiftUI's accessibility nodes are all there.
    _ = NSApp.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: true as NSNumber, with: "AXEnhancedUserInterface")
    switch arguments.first ?? "panel" {
    case "calendar":
        systemCalendar(arguments.dropFirst().first.flatMap { Int($0) } ?? 0)
    default:
        heightRule()
        strip()
        fitBeforeShown()
        shortScreen()
        batteryInPanel()
    }
    fflush(stdout)
}
exit(0)
"""#

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("panel-fixes-acceptance-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no dispatch line") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + harness).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("panel-fixes-acceptance")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else { throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n\(swift.output)") }
        return executable
    }

    /// The child run with `arguments` (the scenario first), in a home of its own: its report.
    static func run(_ arguments: [String]) throws -> [String: String] {
        let fm = FileManager.default
        let executable = try compiled.get()
        let home = TestScratch.temporary("panel-fixes-acceptance-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        let log = TestScratch.temporary("panel-fixes-acceptance-\(UUID().uuidString).log")
        fm.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close(); try? fm.removeItem(at: log) }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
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
            }
        }
        values["output"] = String(output.suffix(4000))
        return values
    }
}
