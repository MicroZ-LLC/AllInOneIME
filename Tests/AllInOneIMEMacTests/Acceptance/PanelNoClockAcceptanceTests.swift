import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct PanelNoClockAcceptanceTests {

    @Test func noSourceHasTheClockCardItsColumnOrItsWeekStrip() throws {
        try NoClockSources.expectNone(of: ["ClockWidget", "ClockColumn", "WeekStrip"])
    }

    @Test func noSourceHasThePanelsClock() throws {
        try NoClockSources.expectNone(of: ["PanelClock", "panel.clock", "untilNextMinute"])
    }

    @Test func nothingListensForTheMacsTimeBeingSetOrTheDayChanging() throws {
        try NoClockSources.expectNone(of: ["NSSystemClockDidChange", "NSCalendarDayChanged"])
    }

    @Test func theTimerHelpersOnlyTheClockUsedAreGone() throws {
        try NoClockSources.expectNone(of: ["PanelTimer", "PanelSchedule"])
    }

    @Test func thePanelIsNoWiderThanItsGridOfCards() throws {
        let report = try NoClockPanelChild.report.get()
        try NoClockPanelChild.expect(report, "width.constant")
        try NoClockPanelChild.expect(report, "width.window")
    }

    @Test func thePanelShowsItsSixCardsAndNoDateOrTime() throws {
        let report = try NoClockPanelChild.report.get()
        try NoClockPanelChild.expect(report, "cards.sample")
        try NoClockPanelChild.expect(report, "cards.darkChinese")
    }

    @Test func thePanelKeepsNoClock() throws {
        try NoClockPanelChild.expect(try NoClockPanelChild.report.get(), "stored.clock")
    }

    @Test func whileDownNoTimerOnTheMinuteComesWithThePanel() throws {
        let report = try NoClockPanelChild.report.get()
        try NoClockPanelChild.expect(report, "timers.down")
        try NoClockPanelChild.expect(report, "timers.seenAgain")
    }

    @Test func theDocsNoLongerDescribeAClockInThePanel() throws {
        let root = NoClockSources.repository
        func notes(_ fragment: String, _ changelog: String) throws -> String {
            try ReleaseNotes.text(fragment: fragment, version: "0.7.7", changelog: changelog, root: root)
        }
        let texts: [(path: String, text: String, words: [String])] = try [
            ("README.md", String(contentsOf: root.appendingPathComponent("README.md"), encoding: .utf8), ["clock", "Clock"]),
            ("docs/README.md", String(contentsOf: root.appendingPathComponent("docs/README.md"), encoding: .utf8), ["clock", "Clock"]),
            ("docs/privacy.md", String(contentsOf: root.appendingPathComponent("docs/privacy.md"), encoding: .utf8), ["clock", "Clock"]),
            ("README.zh-CN.md", String(contentsOf: root.appendingPathComponent("README.zh-CN.md"), encoding: .utf8), ["时钟"]),
            ("docs/zh-CN/README.md", String(contentsOf: root.appendingPathComponent("docs/zh-CN/README.md"), encoding: .utf8), ["时钟"]),
            ("docs/zh-CN/privacy.md", String(contentsOf: root.appendingPathComponent("docs/zh-CN/privacy.md"), encoding: .utf8), ["时钟"]),
            ("the notes of panel-widgets", notes("panel-widgets.md", "CHANGELOG.md"), ["clock", "Clock", "时钟"]),
            ("the notes of panel-widgets-fixes", notes("panel-widgets-fixes.md", "CHANGELOG.zh-CN.md"), ["clock", "Clock", "时钟"]),
        ]
        for (path, text, forbidden) in texts {
            let lines = text.components(separatedBy: "\n")
            for word in forbidden {
                let found = lines.enumerated().filter { line in
                    line.element.contains(word) && !line.element.trimmingCharacters(in: .whitespaces).hasPrefix("<img")
                }
                let quoted = found.prefix(3).map { "line \($0.offset + 1): \($0.element.prefix(160))" }.joined(separator: " | ")
                #expect(found.isEmpty, "\(path) still says \"\(word)\": \(quoted)")
            }
        }
    }
}

private enum NoClockSources {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static func files(in folders: [String]) throws -> [(path: String, lines: [String])] {
        var files: [(path: String, lines: [String])] = []
        for folder in folders {
            let url = repository.appendingPathComponent(folder)
            guard let walk = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil) else { continue }
            for case let file as URL in walk where file.pathExtension == "swift" {
                let text = try String(contentsOf: file, encoding: .utf8)
                files.append((folder + "/" + file.path.dropFirst(url.path.count + 1), text.components(separatedBy: "\n")))
            }
        }
        return files.sorted { $0.path < $1.path }
    }

    static func expectNone(of names: [String], in folders: [String] = ["Sources"]) throws {
        let files = try files(in: folders)
        #expect(files.count > 10, "only \(files.count) Swift files found in \(folders)")
        for name in names {
            let found = files.flatMap { file in
                file.lines.enumerated().filter { $0.element.contains(name) }.map { line in
                    "\(file.path):\(line.offset + 1): \(line.element.trimmingCharacters(in: .whitespaces).prefix(140))"
                }
            }
            let shown = found.prefix(6).joined(separator: "\n") + (found.count > 6 ? "\n…" : "")
            #expect(found.isEmpty, "\(name) is still in the sources (the clock is gone), on \(found.count) lines:\n\(shown)")
        }
    }
}

private enum NoClockPanelChild {
    static let repository = NoClockSources.repository
    static let report: Result<[String: String], Error> = Result { try run() }

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    static func expect(_ report: [String: String], _ key: String) throws {
        let failed = report.filter { $0.value == "fail" }.keys.sorted().joined(separator: ", ")
        let result = try #require(report[key], "no \(key) in the child's report; its output ends:\n\(report["output"]?.suffix(1500) ?? "")")
        #expect(result == "pass", "\(key): \(report["detail.\(key)"]?.prefix(2000) ?? "") (failed: \(failed))")
    }

    static let harness = #"""

// MARK: - PanelNoClockAcceptanceTests' child (in place of main.swift's dispatch)

/// "key<TAB>pass|fail<TAB>detail" for the test to read.
func result(_ key: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    let said = detail().replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\t", with: " ")
    print("\(key)\t\(ok ? "pass" : "fail")\t\(said)")
}

func pt(_ value: CGFloat) -> String { String(format: "%.1f", Double(value)) }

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

@MainActor func standIns(chinese: Bool = false) -> PanelStandIns {
    let stand = PanelStandIns()
    stand.sample(chinese: chinese)
    return stand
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

// MARK: What it keeps

/// What `FloatingPanel` stores (its stored properties, as Swift's reflection sees them) named or typed as a clock.
@MainActor func stored() {
    let panel = FloatingPanel(sources: standIns().sources)
    let clocks = Mirror(reflecting: panel).children.compactMap { child -> String? in
        let label = child.label ?? "?"
        let type = String(describing: Swift.type(of: child.value))
        return label.lowercased().contains("clock") || type.contains("Clock") ? "\(label) (\(type))" : nil
    }
    result("stored.clock", clocks.isEmpty, "FloatingPanel keeps a clock: " + clocks.joined(separator: ", "))
}

// MARK: How wide

/// The panel as wide as its grid of cards and the padding either side: the constant, and its window and view dropped down.
@MainActor func width() {
    let width = FloatingPanel.width, grid = FloatingPanelView.gridWidth, padding = FloatingPanelView.padding
    let needed = grid + 2 * padding
    result("width.constant", abs(width - needed) < 0.5,
           "FloatingPanel.width is \(pt(width)) pt; the grid of cards (\(pt(grid))) and the padding either side (\(pt(padding))) "
           + "need \(pt(needed)): \(pt(width - needed)) pt more (a right column)")
    let panel = FloatingPanel(sources: standIns().sources)
    dropDown(panel)
    _ = spin(3) { settled(panel) }
    _ = spin(0.3)
    let window = panel.window?.frame.width ?? 0
    let view = panel.window?.contentView?.bounds.width ?? 0
    result("width.window", abs(window - needed) < 0.5 && abs(view - needed) < 0.5,
           "dropped down, its window is \(pt(window)) pt wide and its view \(pt(view)); the grid and its padding need \(pt(needed))")
    panel.closeDropDown()
}

// MARK: Its timers

/// The main run loop's timers that are on, each once (one in the common modes is listed under each mode), by address:
/// every how many seconds it repeats (0: it fires once). Core Foundation's description of the run loop is the one
/// place they're all listed.
@MainActor func runLoopTimers() -> [String: Double] {
    let text: String = CFCopyDescription(CFRunLoopGetMain()).map { $0 as String } ?? ""
    let pattern = "<CFRunLoopTimer (0x[0-9a-fA-F]+)[^>]*>\\{valid = Yes[^}]*?interval = ([0-9.]+)"
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return [:] }
    var timers: [String: Double] = [:]
    for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
        guard let address = Range(match.range(at: 1), in: text), let every = Range(match.range(at: 2), in: text) else { continue }
        timers[String(text[address])] = Double(text[every]) ?? -1
    }
    return timers
}

/// The timers that came with the panel (on the run loop now, not before it dropped down): none on the minute.
@MainActor func lookAtTimers(before: [String: Double], _ key: String) {
    let now = runLoopTimers()
    let came = now.filter { before[$0.key] == nil }.values.sorted()
    let onTheMinute = came.filter { abs($0 - 60) < 0.001 }.count
    var wrong: [String] = []
    if now.isEmpty { wrong.append("no timer found in the main run loop's description: can't tell") }
    if onTheMinute > 0 {
        wrong.append("\(onTheMinute) timer(s) every 60 s came with the panel, its own reminders and tasks timers set to 47 s and 13 s: "
                     + "a clock's")
    }
    result(key, wrong.isEmpty, "the timers that came with the panel repeat every \(came) s (0: once); " + wrong.joined(separator: "; "))
}

@MainActor func timers() {
    let panel = FloatingPanel(sources: standIns().sources)
    // Its own timers off the minute: a timer on the minute that comes with it can only be a clock's.
    panel.reminderInterval = 47
    panel.agentInterval = 13
    _ = spin(0.3)
    let before = runLoopTimers()
    dropDown(panel)
    _ = spin(3) { loaded(panel) }
    _ = spin(0.3)
    lookAtTimers(before: before, "timers.down")
    guard let window = panel.window else { return result("timers.seenAgain", false, "no window") }
    window.orderOut(nil)
    NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)
    _ = spin(0.2)
    window.orderFrontRegardless()
    NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)
    _ = spin(0.3)
    lookAtTimers(before: before, "timers.seenAgain")
    panel.closeDropDown()
}

// MARK: Its cards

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

/// What each node in the panel's window says, each node once.
@MainActor func spoken(_ panel: FloatingPanel) -> [String] {
    guard let window = panel.window else { return [] }
    var seen = Set<ObjectIdentifier>()
    return nodes(window).filter { seen.insert(ObjectIdentifier($0)).inserted }.map(said).filter { !$0.isEmpty }
}

/// Two background commands, one done and one running, as `--showcase` shows them: the Background commands card shows.
@MainActor func backgroundRuns(_ stand: PanelStandIns, chinese: Bool) -> [ScriptTasks.Run] {
    func command(_ name: String, _ title: String) -> ScriptCommand {
        ScriptCommand(file: URL(fileURLWithPath: "/sample/\(name).sh"), name: name, title: title)
    }
    return [
        ScriptTasks.Run(id: 1, command: command("export", chinese ? "导出 PDF" : "Export to PDF"), started: stand.now - 3600,
                        finished: stand.now - 3540, outcome: .done, output: nil, detached: true),
        ScriptTasks.Run(id: 2, command: command("resize", chinese ? "压缩图片" : "Resize images"), started: stand.now - 180,
                        detached: true),
    ]
}

/// The panel dropped down with the sample and two background commands: VoiceOver finds the six cards (each card's
/// title; This Week's card is said by its row, "132 commands this week, …"), and nothing says today's date or the time
/// now (the stand-ins' 17 October, 9:41).
@MainActor func cards(chinese: Bool) {
    let name = chinese ? "darkChinese" : "sample"
    UIText.choice = chinese ? "zh" : "en"
    NSApp.appearance = chinese ? NSAppearance(named: .darkAqua) : nil
    let stand = standIns(chinese: chinese)
    ScriptTasks.shared.showSamples(backgroundRuns(stand, chinese: chinese))
    defer {
        ScriptTasks.shared.showSamples([])
        UIText.choice = "en"
        NSApp.appearance = nil
    }
    let panel = FloatingPanel(sources: stand.sources)
    dropDown(panel)
    _ = spin(3) { settled(panel) && panel.scriptRuns.count == 2 }
    _ = spin(0.5)
    let texts = spoken(panel)
    let titles = chinese ? ["提醒事项", "笔记", "本周 132 次指令", "Claude 任务", "续写（Beta）", "后台命令"]
        : ["Reminders", "Notes", "132 commands this week", "Claude Tasks", "Autocomplete (Beta)", "Background Commands"]
    var wrong: [String] = []
    // A card's title said on its own (This Week's row with what follows it).
    let missing = titles.filter { title in !texts.contains { $0.hasPrefix(title) } }
    if !missing.isEmpty { wrong.append("VoiceOver doesn't find the card(s) \(missing)") }
    if panel.scriptRuns.count != 2 { wrong.append("\(panel.scriptRuns.count) background commands listed, not the two samples") }
    let today = chinese ? ["10月17日"] : ["Oct 17", "17 Oct"]
    for word in today + ["9:41"] {
        let saying = texts.filter { $0.contains(word) }
        if !saying.isEmpty { wrong.append("the panel says \"\(word)\" (a clock: today's date or the time now): \(saying)") }
    }
    result("cards.\(name)", wrong.isEmpty, wrong.joined(separator: "; ") + "; said in the panel: \(texts)")
    panel.closeDropDown()
}

MainActor.assumeIsolated {
    NSApplication.shared.setActivationPolicy(.accessory)
    UIText.choice = "en"
    FloatingPanelView.glass = false  // nothing behind its invisible window to blur
    // As VoiceOver: SwiftUI's accessibility nodes are all there.
    _ = NSApp.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: true as NSNumber, with: "AXEnhancedUserInterface")
    stored()
    width()
    timers()
    cards(chinese: false)
    cards(chinese: true)
    fflush(stdout)
}
exit(0)
"""#

    static func run() throws -> [String: String] {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("panel-no-clock-acceptance-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let home = TestScratch.temporary("panel-no-clock-acceptance-home-\(UUID().uuidString)", isDirectory: true)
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
        let executable = scratch.appendingPathComponent("panel-no-clock-acceptance")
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
            }
        }
        values["output"] = String(output.suffix(4000))
        return values
    }
}
