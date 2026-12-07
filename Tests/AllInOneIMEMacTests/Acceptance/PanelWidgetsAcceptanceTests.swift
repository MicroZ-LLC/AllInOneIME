import AllInOneIMETestSupport
import Foundation
import Testing

/// Acceptance tests for the menu bar panel's widgets (0.7.7), from the owner's decision, not from the code:
///
/// - Since the owner's decisions of 2026-12-05 the panel has no right column: the CPU, memory and battery rings card is
///   gone, and with it every reading of the Mac (PanelNoRingsAcceptanceTests pins that), and then the clock card
///   (「时钟不要」: PanelNoClockAcceptanceTests pins that). Since 2026-12-04 the CPU and memory sparkline cards
///   (`SparkWidget`) are gone too; `Sparkline` (and `Sparkline.points`) stays: the This Week card draws one.
/// - Nothing of the panel runs before it first drops down or once it's closed (`isIdle`).
/// - No new permission, setting, @ command or shortcut; nothing written, nothing sent.
/// - The week card's numbers come through `DashboardSources`; the states (loading, not allowed, failed, empty) still
///   draw; rows still open on a click and are removed by the right-click menu's / VoiceOver's Remove and a swipe.
///
/// The app's executable can't be imported here. `PanelChild` compiles all of Sources/AllInOneIME, main.swift's dispatch
/// replaced, and drives the real `FloatingPanel` with the self-test's stand-ins, in an invisible window, reading what it
/// shows through its accessibility tree and drawing it offscreen. Offline: nothing real is read.
@Suite(.serialized)
struct PanelWidgetsAcceptanceTests {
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

    @Test func nothingRunsBeforeThePanelFirstDropsDown() throws {
        try PanelChild.expect(try PanelChild.report.get(), "idle.neverOpened")
    }

    @Test func closedNothingRunsAndADisplayChangeClosesIt() throws {
        let report = try PanelChild.report.get()
        try PanelChild.expect(report, "closed.stopped")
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

    // MARK: - A short screen

    /// On a screen whose visible part is 600 pt tall, the sample's panel is capped under it.
    @Test func onAShortScreenThePanelIsCappedUnderIt() throws {
        try PanelChild.expect(try PanelChild.report.get(), "short.sampleCapped")
    }

    /// `SparkWidget` and the history are gone from the app; `Sparkline` stays for This Week's card (comments aside).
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
            for token in ["SparkWidget", "cpuHistory", "memoryHistory"] {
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
        let english = try [read("README.md"), ReleaseNotes.text(fragment: "panel-widgets.md", changelog: "CHANGELOG.md", root: root)].joined(separator: "\n")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        for phrase in ["over the last minute as lines", "the last minute is kept in memory", "last minute's numbers"] {
            #expect(!english.contains(phrase), "README.md or the panel-widgets notes still says \"\(phrase)\"")
        }
        let chinese = try [read("README.zh-CN.md"), ReleaseNotes.text(fragment: "panel-widgets.md", changelog: "CHANGELOG.zh-CN.md", root: root)].joined()
            .filter { !$0.isWhitespace }
        for phrase in ["最近一分钟的曲线", "最近一分钟的数字"] {
            #expect(!chinese.contains(phrase), "README.zh-CN.md or the panel-widgets notes still says 「\(phrase)」")
        }
    }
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

/// Never dropped down, then dropped down, closed, reopened, closed by a display change: nothing of it runs while it's
/// not down.
@MainActor func lifecycle() {
    let stand = standIns()
    let panel = FloatingPanel(sources: stand.sources)
    _ = spin(0.3)
    result("idle.neverOpened", panel.isIdle, "idle \(panel.isIdle)")

    dropDown(panel)
    _ = spin(1)
    panel.closeDropDown()
    result("closed.stopped", panel.isIdle && panel.window == nil, "idle \(panel.isIdle), window \(panel.window == nil ? "none" : "kept")")

    dropDown(panel)
    NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
    _ = spin(0.3) { !panel.droppedDown }
    result("displaysChanged.stopped", !panel.droppedDown && panel.isIdle, "down \(panel.droppedDown), idle \(panel.isIdle)")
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

/// On a screen whose visible part is 600 pt tall: the sample's panel capped under it.
@MainActor func shortScreen() {
    let real = NSScreen.screens.first?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 875)
    let short = CGRect(x: real.minX, y: real.maxY - 600, width: real.width, height: 600)
    let stand = standIns()
    let sample = FloatingPanel(sources: stand.sources)
    sample.visibleFrames = { [short] }
    dropDown(sample)
    _ = spin(3) { settled(sample) }
    result("short.sampleCapped", sample.height <= FloatingPanel.maxPanelHeight(screenVisibleHeight: 600) + 0.5, "\(sample.height) pt")
    sample.closeDropDown()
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
    // The glass see-through (nothing behind it, as `--showcase` draws it over its backdrop).
    FloatingPanelView.behind = (NSImage(size: NSSize(width: 1, height: 1)), .zero)
    // As VoiceOver: SwiftUI's accessibility nodes are all there.
    _ = NSApp.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: true as NSNumber, with: "AXEnhancedUserInterface")
    lifecycle()
    sample()
    darkChinese()
    states()
    shortScreen()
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
