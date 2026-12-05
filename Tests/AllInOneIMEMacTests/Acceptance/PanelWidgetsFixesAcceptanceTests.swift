import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMETestSupport
import Foundation
import Testing

/// Acceptance tests for the fixes to the menu bar panel's widgets (after 0.7.7's), from the spec, not from the code:
///
/// 1. The 本周 (this week) card starts on the system's first weekday (`Calendar.current.firstWeekday`): Sunday, Monday
///    or Saturday as the Mac is set. Only how the week is cut changes: the days already stored are counted in the new
///    week and none of them is dropped. (The week strip under the clock, which started on the same day, went with the
///    clock card: the owner, 2026-12-05, PanelNoClockAcceptanceTests.)
/// 2. (The clock scheduled from the wall clock, read again when the Mac's time is set or the day changes) went with the
///    clock card (the owner, 2026-12-05: PanelNoClockAcceptanceTests).
/// 3. and 4. (the battery read off the main thread, every 30 s and on a power source change; a failed read changing
///    nothing) went with the rings card (the owner, 2026-12-05: PanelNoRingsAcceptanceTests).
/// 5. The panel is at most 600 pt tall, and never taller than its screen's visible height less a margin (the Dock):
///    `FloatingPanel.maxPanelHeight(screenVisibleHeight:)`, a pure function.
/// 6. The header (with the refresh button) stays put; only the cards scroll.
/// 7. The panel has its height (its fitting size, capped as in 5) before it is first shown: never shown 0 pt tall.
///
/// The seams these tests use that the code didn't have yet (the implementer adds exactly these):
/// - `FloatingPanel.maxPanelHeight(screenVisibleHeight: CGFloat) -> CGFloat` (static).
/// - `FloatingPanel.visibleFrames: () -> [CGRect]` (default `{ NSScreen.screens.map(\.visibleFrame) }`): the screens'
///   visible frames the panel is placed in and capped by, as `prepareWindow` a test's hook.
///
/// The app's executable can't be imported here. `FixPanelChild` compiles all of Sources/AllInOneIME, main.swift's
/// dispatch replaced, and drives the real `FloatingPanel` in an invisible window with the self-test's stand-ins. Offline.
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
    /// week stats' default calendar and a store made with it start on that day.
    @Test(arguments: zip([1, 2, 7], ["sun", "mon", "sat"]))
    func theSystemsFirstWeekdayRulesTheWeekCard(firstWeekday: Int, name: String) throws {
        let report = try FixPanelChild.run(["calendar", "\(firstWeekday)", "-AppleLocale", "en_US@fw=\(name)"])
        for key in ["calendar.system", "calendar.weekStats", "calendar.store"] {
            try FixPanelChild.expect(report, key)
        }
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

// MARK: 1. The week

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
        fitBeforeShown()
        shortScreen()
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
