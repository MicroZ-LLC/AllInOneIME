import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct PanelWidgetsStateTests {
    private func report() throws -> [String: String] { try PanelWidgetsStateChild.report.get() }

    @Test func everyStateRendersAtThePanelsSize() throws {
        let report = try report()
        for state in ["loading", "notDetermined", "denied", "failed", "notInstalled", "empty", "sample", "many", "swiped", "returning", "returningMany"] {
            #expect(report["render.\(state)"] == "true", "\(state) wasn't drawn: \(report["output"] ?? "")")
        }
    }

    @Test func eachStateIsTheOneDrawn() throws {
        let report = try report()
        for key in ["state.loading", "state.notDetermined", "state.denied", "state.failed", "state.notInstalled", "state.empty",
                    "state.many", "state.swiped", "state.loadingAfterRender"] {
            #expect(report[key] == "true", "\(key): \(report["output"] ?? "")")
        }
    }

    @Test func aTaskWhoseResultGoesBackToItsBoxIsListedApart() throws {
        let report = try report()
        #expect(report["state.returning"] == "true", "\(report["output"] ?? "")")
        #expect(report["returning.none"] == "true", "with no such task the two groups look like one list: \(report["output"] ?? "")")
        #expect(report["returning.changed"] == "true", "the open panel keeps saying what is no longer so: \(report["output"] ?? "")")
        #expect(report["returning.bothInSight"] == "true", "many tasks of one group push the other out of sight: \(report["output"] ?? "")")
        #expect(report["returning.drawnApart"] == "true", "a group isn't drawn, or nothing says how to use the empty one: \(report["output"] ?? "")")
        #expect(report["returning.sameHeight"] == "true", "two long groups make the panel grow: \(report["output"] ?? "")")
        #expect(report["returning.shortRows"] == "true", "rows without a reply show more of the list than five: \(report["output"] ?? "")")
        #expect(report["returning.keptListed"] == "true", "newer tasks push out a result still to come: \(report["output"] ?? "")")
    }

    @Test func aLongGroupUnfoldsAndFoldsByItself() throws {
        let report = try report()
        #expect(report["fold.folded"] == "true", "the two long groups don't start folded: \(report["output"] ?? "")")
        #expect(report["fold.unfolded"] == "true", "“3 more…” doesn't show its group's rows, or opens the other too: \(report["output"] ?? "")")
        #expect(report["fold.foldedAgain"] == "true", "“Show less” doesn't fold it back: \(report["output"] ?? "")")
    }

    @Test func aTaskGoesBackToWhereItWasAskedOrToTerminalOnRequest() throws {
        let report = try report()
        #expect(report["spots.listed"] == "true", "the open panel doesn't learn where a task was asked: \(report["output"] ?? "")")
        #expect(report["spots.inTerminal"] == "true", "Open in Terminal does something else: \(report["output"] ?? "")")
        #expect(report["spots.opened"] == "true", "a click doesn't go back: \(report["output"] ?? "")")
        #expect(report["spots.outOfTheWay"] == "true", "the panel stays over the place it led to: \(report["output"] ?? "")")
        #expect(report["spots.arrows"] == "true", "a task that ended without a reply says it goes back, but opens in Terminal: \(report["output"] ?? "")")
        #expect(report["spots.answered"] == "true", "a click on a question of Claude's doesn't open it, or the panel stays in its way: \(report["output"] ?? "")")
    }

    @Test func theWholeOpenGearOpensSettingsAndNotTheWeekBehindIt() throws {
        let report = try report()
        #expect(report["gear.closed"] == "true", "beside the closed gear, a click doesn't open the week: \(report["output"] ?? "")")
        #expect(report["gear.open"] == "true", "a click on the word out of the gear doesn't open Settings alone: \(report["output"] ?? "")")
    }

    @Test func aFailedTaskDoesNotLookDone() throws {
        let report = try report()
        #expect(report["cutShort.steady"] == "true", "the same list is drawn differently each time: \(report["output"] ?? "")")
        #expect(report["cutShort.differs"] == "true", "a failed task is drawn as a finished one: \(report["output"] ?? "")")
    }

    @Test func theWeekCardReadsThroughDashboardSources() throws {
        let report = try report()
        #expect(report["week.first"] == "true", "the card's numbers aren't the sources' value: \(report["output"] ?? "")")
        #expect(report["week.refreshed"] == "true", "Refresh doesn't read the sources again: \(report["output"] ?? "")")
        #expect(report["week.none"] == "true", "no card before the first command: \(report["output"] ?? "")")
    }

    @Test func aMeasuredHeightIsTakenOnALaterTurnTheLastOne() throws {
        let report = try report()
        for key in ["height.ignored", "height.notInsideTheCall", "height.lastOneLater", "height.back", "height.atOnce"] {
            #expect(report[key] == "true", "\(key): \(report["output"] ?? "")")
        }
    }

    @Test func theIconsSecondClickAndEscCloseThePanel() throws {
        let report = try report()
        #expect(report["close.icon"] == "true", "the click on the icon closed the panel before the icon was told, which opens it again: \(report["output"] ?? "")")
        #expect(report["close.outside"] == "true", "\(report["output"] ?? "")")
        #expect(report["close.esc"] == "true", "\(report["output"] ?? "")")
    }

    @Test func escClosesThePanelJustOpenedFromTheMenuBar() throws {
        let report = try report()
        #expect(report["esc.closes"] == "true", "Esc right after the click on the icon leaves the panel open: \(report["output"] ?? "")")
        #expect(report["esc.searchField"] == "true", "Esc in the search field doesn't reach the field: \(report["output"] ?? "")")
        #expect(report["esc.clearsTheSearchFirst"] == "true", "a search left from before isn't cleared first: \(report["output"] ?? "")")
        #expect(report["esc.letGo"] == "true", "Esc stays taken from the other apps once the panel is closed: \(report["output"] ?? "")")
    }

    @Test func noWidgetReadsTheStatsStore() throws {
        let folder = PanelWidgetsStateChild.repository.appendingPathComponent("Sources/AllInOneIME")
        for name in ["PanelWidgets.swift", "PanelWidgetLists.swift", "PanelWidgetExtras.swift", "PanelParts.swift"] {
            let source = try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
            #expect(!source.contains("WeekStatsShared") && !source.contains("WeekStatsStore"), "\(name) reads the stats store")
        }
    }
}

enum PanelWidgetsStateChild {
    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    static let report: Result<[String: String], Error> = Result { try run() }

    struct Failure: Error, CustomStringConvertible { var description: String }

    static let harness = #"""

import SwiftUI

final class Hold { var on = true }
struct Unreadable: LocalizedError { var errorDescription: String? { "The list couldn't be read" } }

func say(_ key: String, _ value: Bool) { print("\(key)\t\(value)") }

@MainActor func pump(_ seconds: TimeInterval, until done: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(seconds)
    while !done(), Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
    return done()
}

@MainActor func shown(_ sources: DashboardSources) -> FloatingPanel {
    let screen = NSScreen.screens.first?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 875)
    let panel = FloatingPanel(sources: sources)
    panel.prepareWindow = { window in
        window.alphaValue = 0
        window.ignoresMouseEvents = true
    }
    panel.checksOcclusion = false
    panel.show(below: CGRect(x: screen.maxX - 200, y: screen.maxY, width: 22, height: 24))
    if panel.listHeight <= 0 || panel.window?.frame.height != panel.height {
        Opened.atItsHeight = false
        print("opened at \(panel.window?.frame.height ?? -1), measured \(panel.listHeight)")
    }
    return panel
}

@MainActor enum Opened { static var atItsHeight = true }

@MainActor func render(_ panel: FloatingPanel, _ name: String) {
    _ = pump(1) { panel.listHeight > 0 && panel.window?.frame.height == panel.height }
    RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    guard let window = panel.window, let view = window.contentView else { return say("render.\(name)", false) }
    view.layoutSubtreeIfNeeded()
    guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return say("render.\(name)", false) }
    view.cacheDisplay(in: view.bounds, to: rep)
    var drawn = 0
    for x in stride(from: 0, to: rep.pixelsWide, by: 9) {
        for y in stride(from: 0, to: rep.pixelsHigh, by: 9) where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0 { drawn += 1 }
    }
    print("drawn\t\(name)\t\(Int(view.bounds.width))x\(Int(view.bounds.height))\t\(drawn)")
    say("render.\(name)", drawn > 0 && view.bounds.width == FloatingPanel.width && panel.listHeight > 0
        && view.bounds.height == panel.height && panel.height == min(panel.listHeight, FloatingPanel.maxPanelHeight(
            screenVisibleHeight: NSScreen.screens.first?.visibleFrame.height ?? 875)))
}

final class HeldEscape: EscapeKey {
    var pressed: (@MainActor () -> Void)?
    func take(_ pressed: @escaping @MainActor () -> Void) { self.pressed = pressed }
    func letGo() { pressed = nil }
}

@MainActor func escClosesWithoutAClickFirst(below icon: CGRect) {
    let escape = HeldEscape(), panel = FloatingPanel(sources: standIns().sources)
    panel.checksOcclusion = false
    panel.prepareWindow = { window in
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.escapeKey = escape
    }
    panel.show(below: icon)
    let taken = escape.pressed != nil
    panel.window?.becomeKey()
    let leftToTheSearchField = escape.pressed == nil
    panel.window?.resignKey()
    let takenAgain = escape.pressed != nil
    escape.pressed?()
    print("esc: \(taken) \(leftToTheSearchField) \(takenAgain) \(panel.droppedDown) \(escape.pressed == nil)")
    say("esc.closes", taken && takenAgain && !panel.droppedDown)
    say("esc.searchField", leftToTheSearchField)
    panel.show(below: icon)
    panel.closeDropDown()
    say("esc.letGo", escape.pressed == nil)
    panel.taskQuery = "x"
    panel.show(below: icon)
    let loading = panel.tasks == .loading
    escape.pressed?()
    let clearedWhileLoading = !loading || (panel.taskQuery.isEmpty && panel.droppedDown)
    panel.taskQuery = "x"
    let listed = pump(5) { if case let .list(rows) = panel.tasks { !rows.isEmpty } else { false } }
    escape.pressed?()
    let clearedFirst = panel.taskQuery.isEmpty && panel.droppedDown
    escape.pressed?()
    print("esc.search: \(loading) \(clearedWhileLoading) \(listed) \(clearedFirst) \(panel.droppedDown)")
    say("esc.clearsTheSearchFirst", clearedWhileLoading && listed && clearedFirst && !panel.droppedDown)
}

@MainActor func enhanced(_ on: Bool) {
    _ = NSApp.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: on as NSNumber, with: "AXEnhancedUserInterface")
}

@MainActor func ax(_ node: NSObject, _ key: String) -> Any? { node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil }

@MainActor func nodes(_ node: NSObject) -> [NSObject] { [node] + ((ax(node, "accessibilityChildren") as? [NSObject]) ?? []).flatMap(nodes) }

@MainActor func press(_ label: String, in panel: FloatingPanel) -> Bool {
    enhanced(true)
    defer { enhanced(false) }
    let press = NSSelectorFromString("accessibilityPerformPress")
    var button: NSObject?
    _ = pump(2) {
        button = panel.window.map(nodes)?.first { ax($0, "accessibilityLabel") as? String == label && $0.responds(to: press) }
        return button != nil
    }
    _ = button?.perform(press)
    return button != nil
}

@MainActor func unfoldsAndFolds(_ panel: FloatingPanel) {
    let (others, comesBack, less) = ("3 more…", "6 more…", "Show less ▴")
    let folded = texts(in: panel)
    say("fold.folded", folded.isSuperset(of: [others, comesBack]) && !folded.contains(less))
    var open = folded
    let unfolds = press(others, in: panel) && pump(2) {
        open = texts(in: panel)
        return open.contains(less)
    }
    let added = open.subtracting(folded).filter { $0.hasPrefix("Background task") }
    print("unfolded: \(added.sorted())")
    say("fold.unfolded", unfolds && added.count == 3 && open.contains(comesBack) && !open.contains(others))
    say("fold.foldedAgain", press(less, in: panel) && pump(2) {
        let again = texts(in: panel)
        return again.isSuperset(of: [others, comesBack]) && !again.contains(less) && again.isDisjoint(with: added)
    })
}

final class FirstClickHost: NSHostingView<AnyView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor func opensWithAClickBesideTheGear(pointing: Bool) -> [String] {
    var opened: [String] = []
    let stand = standIns()
    stand.week = week("77")
    var sources = stand.sources
    sources.openWeekStats = { opened.append("week") }
    let panel = shown(sources), size = CGSize(width: 364, height: 32)
    defer { panel.closeDropDown() }
    let row = WeekAndSettings(panel: panel, gap: FloatingPanelView.gap, openSettings: { opened.append("settings") }, pointing: pointing)
    let host = FirstClickHost(rootView: AnyView(row.frame(width: size.width, height: size.height)))
    let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.alphaValue = 0
    window.ignoresMouseEvents = true
    window.contentView = host
    window.orderBack(nil)
    defer { window.close() }
    _ = pump(0.5) { false }
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        let event = NSEvent.mouseEvent(with: type, location: CGPoint(x: size.width - SettingsRing.side - 28, y: size.height / 2), modifierFlags: [],
                                       timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                                       eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0)
        event.map(window.sendEvent)
        _ = pump(0.1) { false }
    }
    _ = pump(1) { !opened.isEmpty }
    print("beside the gear, pointing \(pointing): \(opened)")
    return opened
}

@MainActor func texts(in panel: FloatingPanel) -> Set<String> {
    enhanced(true)
    defer { enhanced(false) }
    guard let window = panel.window else { return [] }
    var found: Set<String> = []
    _ = pump(2) {
        found = Set(nodes(window).flatMap { node in ["accessibilityLabel", "accessibilityValue"].compactMap { ax(node, $0) as? String } })
        return found.contains { $0.hasPrefix("Other background tasks") }
    }
    return found
}

@MainActor func heightOfTasksWithoutReply(_ count: Int) -> CGFloat {
    let stand = standIns()
    stand.sessions = (1...count).map {
        AgentSession(id: "short\($0)", sessionId: "short\($0)", name: "Background task \($0)", state: "working",
                     startedAt: stand.now.timeIntervalSince1970 * 1000 - Double($0) * 60_000)
    }
    let panel = shown(stand.sources)
    defer { panel.closeDropDown() }
    _ = pump(3) {
        guard case let .list(rows) = panel.tasks else { return false }
        return rows.count == count
    }
    _ = pump(0.3) { false }
    return panel.listHeight
}

@MainActor func picture(taskState state: String) -> Data? {
    let stand = standIns()
    stand.sessions = [AgentSession(id: "e5f6a7b8", sessionId: "e5f6a7b8", name: "Clean the logs", state: state,
                                   startedAt: stand.now.timeIntervalSince1970 * 1000 - 3_600_000)]
    let panel = shown(stand.sources)
    defer { panel.closeDropDown() }
    guard pump(3, until: { if case let .list(rows) = panel.tasks { rows.count == 1 } else { false } }),
          pump(1, until: { panel.listHeight > 0 && panel.window?.frame.height == panel.height }),
          !pump(0.3, until: { false }), let view = panel.window?.contentView,
          let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
    view.cacheDisplay(in: view.bounds, to: rep)
    return rep.tiffRepresentation
}

@MainActor func measuring(_ panel: FloatingPanel) {
    _ = pump(1) { panel.listHeight > 0 && panel.window?.frame.height == panel.height }
    guard let window = panel.window else { return say("height.ignored", false) }
    let (settled, frame) = (panel.listHeight, window.frame)
    for height in [CGFloat.nan, .infinity, -.infinity, settled + 0.5, settled - 0.4] { panel.measured(height: height) }
    _ = pump(0.3) { false }
    say("height.ignored", panel.listHeight == settled && window.frame == frame)
    panel.measured(height: settled - 60)
    panel.measured(height: settled - 40)
    let inside = panel.listHeight == settled && window.frame == frame
    var later: (list: CGFloat, window: CGFloat)?
    DispatchQueue.main.async { MainActor.assumeIsolated { later = (panel.listHeight, window.frame.height) } }
    _ = pump(1) { later != nil }
    say("height.notInsideTheCall", inside)
    say("height.lastOneLater", later?.list == settled - 40 && later?.window == min(settled - 40, panel.heightCap))
    panel.measured(height: settled)
    say("height.back", pump(1) { panel.listHeight == settled && window.frame == frame })
}

@MainActor func standIns() -> PanelStandIns {
    let stand = PanelStandIns()
    stand.sample(chinese: false)
    return stand
}

@MainActor func week(_ count: String) -> WeekStatsMenuBar.Row {
    WeekStatsMenuBar.Row(title: "\(count) commands this week", percent: "5%", trend: .down, destination: .weekStats,
                         spoken: "\(count) commands this week", count: count, unit: "commands", days: [3, 9, 4])
}

MainActor.assumeIsolated {
    NSApplication.shared.setActivationPolicy(.accessory)
    UIText.choice = "en"
    FloatingPanelView.glass = false

    let hold = Hold()
    var holding = standIns().sources
    holding.reminderAccess = { while hold.on { try? await Task.sleep(nanoseconds: 10_000_000) }; return .allowed }
    holding.listAgents = { while hold.on { try? await Task.sleep(nanoseconds: 10_000_000) }; return [] }
    let loading = shown(holding)
    say("state.loading", loading.reminders == .loading && loading.tasks == .loading)
    render(loading, "loading")
    say("state.loadingAfterRender", loading.reminders == .loading && loading.tasks == .loading)
    loading.closeDropDown()
    hold.on = false

    for (name, access) in [("notDetermined", ReminderAccess.notDetermined), ("denied", .denied)] {
        let stand = standIns()
        stand.access = access
        let panel = shown(stand.sources)
        say("state.\(name)", pump(3) { panel.reminders == (access == .denied ? .denied : .notDetermined) })
        render(panel, name)
        panel.closeDropDown()
    }

    var failing = standIns().sources
    failing.reminders = { _ in throw Unreadable() }
    failing.listAgents = { throw Unreadable() }
    let failed = shown(failing)
    say("state.failed", pump(3) {
        if case .failed = failed.reminders, case .failed = failed.tasks { return true }
        return false
    })
    render(failed, "failed")
    failed.closeDropDown()

    let noClaude = standIns()
    noClaude.sessions = nil
    let notInstalled = shown(noClaude.sources)
    say("state.notInstalled", pump(3) { notInstalled.tasks == .notInstalled })
    render(notInstalled, "notInstalled")
    notInstalled.closeDropDown()

    let nothing = standIns()
    (nothing.reminders, nothing.sessions, nothing.week) = ([], [], nil)
    SavedNotesStore.save(SavedNotes(), to: nothing.defaults)
    let empty = shown(nothing.sources)
    say("state.empty", pump(3) { empty.reminders == .list([]) && empty.tasks == .list([]) } && empty.notes.isEmpty
        && empty.weekStats == nil)
    render(empty, "empty")
    empty.closeDropDown()

    let weekly = standIns()
    weekly.week = week("77")
    let sample = shown(weekly.sources)
    _ = pump(3) { if case .list = sample.tasks { return true }; return false }
    say("week.first", sample.weekStats == week("77") && sample.weekStats?.days == [3, 9, 4])
    render(sample, "sample")
    measuring(sample)
    weekly.week = week("78")
    say("week.stale", sample.weekStats?.count == "77")
    sample.refresh()
    say("week.refreshed", sample.weekStats?.count == "78")
    weekly.week = nil
    sample.refresh()
    say("week.none", sample.weekStats == nil)
    sample.closeDropDown()

    say("gear.closed", opensWithAClickBesideTheGear(pointing: false) == ["week"])
    say("gear.open", !CandidateView.seesThrough || opensWithAClickBesideTheGear(pointing: true) == ["settings"])

    let crowded = standIns()
    crowded.reminders += (1...20).map {
        RemindersBridge.Reminder(id: "more\($0)", title: "To-do \($0)", due: nil, hasTime: false, overdue: false)
    }
    crowded.sessions = (crowded.sessions ?? []) + (1...12).map {
        AgentSession(id: "more\($0)", sessionId: "more\($0)", name: "Background task \($0)", state: "done",
                     startedAt: crowded.now.timeIntervalSince1970 * 1000 - Double($0) * 3_600_000)
    }
    let many = shown(crowded.sources)
    say("state.many", pump(3) {
        if case let .list(items) = many.reminders, items.count == 22, case let .list(rows) = many.tasks, rows.count > 5 { return true }
        return false
    })
    say("returning.none", {
        guard case let .list(rows) = many.tasks else { return false }
        return AgentTaskList.groups(rows).map { [$0.rows.count, $0.shown] } == [[0, 0], [14, 5]]
    }())
    render(many, "many")
    let heightWithOneLongGroup = many.listHeight
    let onlyOthers = texts(in: many)
    for number in 1...8 { crowded.returns["more\(number)"] = .putIn }
    NotificationCenter.default.post(name: .allInOneIMEAgentReturnsChanged, object: nil)
    say("returning.bothInSight", pump(1) {
        guard case let .list(rows) = many.tasks else { return false }
        return AgentTaskList.groups(rows).map { [$0.rows.count, $0.shown] } == [[8, 2], [6, 3]]
    })
    render(many, "returningMany")
    say("returning.sameHeight", abs(many.listHeight - heightWithOneLongGroup) < 60)
    say("returning.drawnApart", onlyOthers.isSuperset(of: ["Back to the message box", "Other background tasks · 14",
            "Use \(many.commandTrigger)agent in a Slack message box, and its result goes back there"])
        && texts(in: many).isSuperset(of: ["Back to the message box · 8", "Other background tasks · 6"]))
    unfoldsAndFolds(many)
    say("returning.shortRows", heightOfTasksWithoutReply(8) - heightOfTasksWithoutReply(5) < 60)
    if case let .list(rows) = many.tasks, let row = rows.first {
        many.showSwiped(.task(row.id))
        say("state.swiped", many.swipedRow == .task(row.id))
        render(many, "swiped")
    }
    many.closeDropDown()

    let (doneOnce, doneAgain, failedOnce) = (picture(taskState: "done"), picture(taskState: "done"), picture(taskState: "failed"))
    say("cutShort.steady", doneOnce != nil && doneOnce == doneAgain)
    say("cutShort.differs", failedOnce != nil && failedOnce != doneOnce)

    let returning = standIns()
    returning.returns = ["e5f6a7b8": .putIn]
    let grouped = shown(returning.sources)
    say("state.returning", pump(3) {
        guard case let .list(rows) = grouped.tasks else { return false }
        return AgentTaskList.groups(rows).map { $0.rows.map(\.id) } == [["e5f6a7b8"], ["a1b2c3d4"]]
    })
    render(grouped, "returning")
    returning.sessions = returning.sessions?.map { session in
        var session = session
        session.state = "done"
        return session
    }
    grouped.refresh()
    _ = pump(3) {
        guard case let .list(rows) = grouped.tasks else { return false }
        return rows.allSatisfy { $0.progress == .done }
    }
    let looksBefore = returning.agentLooks
    returning.returns["a1b2c3d4"] = .putIn
    NotificationCenter.default.post(name: .allInOneIMEAgentReturnsChanged, object: nil)
    say("returning.changed", pump(1) {
        guard case let .list(rows) = grouped.tasks else { return false }
        return AgentTaskList.groups(rows).map(\.rows.count) == [2, 0]
    } && returning.agentLooks == looksBefore)
    returning.askedIn = ["a1b2c3d4": "com.apple.Notes"]
    NotificationCenter.default.post(name: .allInOneIMEAgentSpotsChanged, object: nil)
    say("spots.listed", pump(1) {
        guard case let .list(rows) = grouped.tasks else { return false }
        return rows.filter(\.goesBack).map(\.id) == ["a1b2c3d4"]
    })
    let asked = if case let .list(rows) = grouped.tasks { rows.first(where: \.goesBack) } else { AgentTaskRow?.none }
    if let asked { grouped.showSwiped(.task(asked.id)) }
    asked.map(grouped.openInTerminal)
    say("spots.inTerminal", returning.openedAgents.isEmpty && returning.openedInTerminal == ["a1b2c3d4"] && grouped.isShowing
        && grouped.swipedRow == nil)
    returning.sessions = [AgentSession(id: "asks", sessionId: "asks", state: "blocked", startedAt: returning.now.timeIntervalSince1970 * 1000)]
    returning.askedIn = ["asks": "com.apple.Notes"]
    grouped.refresh()
    var asks: AgentTaskRow?
    _ = pump(3) {
        if case let .list(rows) = grouped.tasks { asks = rows.first { $0.id == "asks" } }
        return asks != nil
    }
    asks.map(grouped.open)
    say("spots.answered", asks != nil && returning.openedAgents == ["asks"] && returning.openedInTerminal == ["a1b2c3d4"] && !grouped.isShowing)
    asked.map(grouped.open)
    say("spots.opened", returning.openedAgents == ["asks", "a1b2c3d4"] && returning.openedInTerminal.count == 1)
    say("spots.outOfTheWay", !grouped.isShowing)
    let ended = [("working", nil), ("done", nil), ("done", "All set")].map { state, reply in
        var row = AgentTaskRow(id: state, title: state, progress: state == "done" ? .done : .working, started: nil, reply: reply)
        row.askedIn = "com.apple.Notes"
        return row
    }
    say("spots.arrows", ended.map(\.leadsBack) == [true, false, true])

    let busy = standIns()
    let ann = FieldPlace(window: "Ann (DM) - Team - Slack", label: "Message Ann")
    busy.returns["e5f6a7b8"] = AgentPlace(app: "com.tinyspeck.slackmacgap", place: ann).map { AgentTaskReturn(to: $0) }
    busy.sessions = (busy.sessions ?? []) + (1...35).map {
        AgentSession(id: "newer\($0)", sessionId: "newer\($0)", state: "done", startedAt: busy.now.timeIntervalSince1970 * 1000 + Double($0))
    }
    let full = shown(busy.sources)
    say("returning.keptListed", pump(3) {
        guard case let .list(rows) = full.tasks else { return false }
        return rows.count == AgentTaskList.limit && rows.first?.id == "e5f6a7b8"
    })
    full.closeDropDown()
    let icon = CGRect(x: 600, y: 700, width: 22, height: 24)
    func click(_ x: CGFloat, _ y: CGFloat) -> NSEvent {
        NSEvent.mouseEvent(with: .leftMouseDown, location: NSPoint(x: x, y: y), modifierFlags: [], timestamp: 0, windowNumber: 0,
                           context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    let clicked = shown(standIns().sources)
    clicked.pressed(click(610, 710), whileBelow: icon)
    let staysForTheIcon = clicked.droppedDown
    clicked.toggleDropDown(below: icon)
    say("close.icon", staysForTheIcon && !clicked.droppedDown)
    clicked.toggleDropDown(below: icon)
    clicked.pressed(click(100, 100), whileBelow: icon)
    say("close.outside", !clicked.droppedDown)
    clicked.toggleDropDown(below: icon)
    clicked.window?.cancelOperation(nil)
    say("close.esc", !clicked.droppedDown)
    escClosesWithoutAClickFirst(below: icon)
    say("height.atOnce", Opened.atItsHeight)
    fflush(stdout)
}
exit(0)
"""#

    static func run() throws -> [String: String] {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("panel-widgets-child-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let home = fm.temporaryDirectory.appendingPathComponent("panel-widgets-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: scratch); try? fm.removeItem(at: home) }
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no dispatch line") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + harness).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("panel-widgets")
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
        let deadline = Date().addingTimeInterval(120)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
            throw Failure(description: "the child timed out:\n\((try? String(contentsOf: log, encoding: .utf8))?.suffix(3000) ?? "")")
        }
        try handle.synchronize()
        let output = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        guard process.terminationStatus == 0 else { throw Failure(description: "the child failed (\(process.terminationStatus)):\n\(output.suffix(3000))") }
        var values: [String: String] = [:]
        for line in output.split(separator: "\n") {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            if fields.count == 2 { values[fields[0]] = fields[1] }
        }
        values["output"] = String(output.suffix(2500))
        return values
    }
}
