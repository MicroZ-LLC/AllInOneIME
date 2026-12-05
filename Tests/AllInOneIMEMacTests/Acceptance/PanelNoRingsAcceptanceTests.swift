import AllInOneIMETestSupport
import Foundation
import Testing

/// Acceptance tests for the menu bar panel without the CPU, memory and battery rings (the owner, 2026-12-05), from the
/// spec, not from the code:
///
/// - The panel no longer shows the rings card. Its right column is the clock card alone (the date, the big clock and
///   the week strip under it), from where the cards beside it start to where they end.
/// - Everything that only served the rings is gone: the CPU and memory sampling (`host_statistics`), the IOKit battery
///   reading (IOPS) and its power source notification, `staleAfter`, their timers, and the types around them
///   (`SystemMetrics`, `SystemSampling`, `MachSystemSampler`, `BatteryReading`, `RingsWidget`, `RingGauge`, the
///   stand-ins' `FakeSampler`).
/// - Nothing in the panel samples the Mac: while it's down and seen, the right column's only timer is the clock's, on
///   the minute; none every 2 s (the CPU and memory samples) or 30 s (the battery's). `PanelClock` stays: its minute
///   timer and its refresh when the Mac wakes, its time is set or the day changes (PanelWidgetsAcceptanceTests,
///   PanelWidgetsFixesAcceptanceTests). The week strip still starts on the Mac's first weekday (the fixes' tests).
/// - The READMEs and the 0.7.7 changelog fragments no longer describe the rings (they never shipped).
///
/// The source scans read every Swift file in Sources/AllInOneIME and Sources/AllInOneIMEMac, comments included: a
/// comment naming what's gone is out of date. `NoRingsPanelChild` compiles all of Sources/AllInOneIME, main.swift's
/// dispatch replaced, and drives the real `FloatingPanel` with the self-test's stand-ins in an invisible window: what it
/// stores (Swift's reflection), the main run loop's timers (Core Foundation's description of the run loop, the one place
/// they're listed, each with how often it repeats), what VoiceOver finds in the right column, and the column's pixels
/// (drawn offscreen with the glass see-through, nothing behind it, as PanelWidgetsAcceptanceTests draws it: the cards
/// are what's more opaque than the glass). The child uses nothing the change removes, so it builds before and after it.
/// Offline: nothing real is read, nothing is sent.
@Suite(.serialized)
struct PanelNoRingsAcceptanceTests {
    // MARK: - Gone from the sources

    /// The CPU and memory sampling: the kernel's counters, and the types that read them and kept what they read.
    @Test func noPanelSourceSamplesTheCPUOrTheMemory() throws {
        try NoRingsSources.expectNone(of: ["host_statistics", "host_processor_info", "HOST_CPU_LOAD_INFO", "HOST_VM_INFO64",
                                           "vm_statistics64", "SystemMetrics", "SystemSampling", "MachSystemSampler",
                                           "cpuTicks"])
    }

    /// The battery: IOKit's power sources (`import IOKit.ps`, every `IOPS…` call and key), their change notification,
    /// and the battery's reading and its 30 s cadence.
    @Test func noPanelSourceReadsOrWatchesTheBattery() throws {
        try NoRingsSources.expectNone(of: ["IOKit.ps", "IOPS", "BatteryReading", "PowerSourceWatch", "watchPowerSources",
                                           "batteryInterval"])
    }

    /// The rings' views and what only they used: their labels, the battery's symbol, the stand-ins' fixed readings.
    @Test func noRingsViewIsLeft() throws {
        try NoRingsSources.expectNone(of: ["RingsWidget", "RingGauge", "batterySymbol", "cpuName", "memoryName",
                                           "FakeSampler"])
    }

    /// The readings' stale minute (`SystemMetrics.staleAfter`). Only Sources/AllInOneIME: IdentityHandover's
    /// `staleAfter` (Sources/AllInOneIMEMac) is the identity handover's own and stays.
    @Test func thePanelsStaleMinuteIsGone() throws {
        try NoRingsSources.expectNone(of: ["staleAfter"], in: ["Sources/AllInOneIME"])
    }

    // MARK: - The panel

    /// The panel keeps no reading of the Mac and nothing that reads one: among what `FloatingPanel` stores, nothing
    /// named or typed as metrics, a sampler, the battery or the CPU; `DashboardSources` (what the panel reads through)
    /// has no sampler.
    @Test func thePanelKeepsNoReadingOfTheMacAndNothingThatReadsOne() throws {
        let report = try NoRingsPanelChild.report.get()
        try NoRingsPanelChild.expect(report, "stored.panel")
        try NoRingsPanelChild.expect(report, "stored.sources")
    }

    /// Dropped down, and seen again after being hidden: the clock runs, and of the timers that came on the main run loop
    /// with the panel, none fires every 2 s or every 30 s; one is on the minute (the clock's).
    @Test func whileDownOnlyTheClocksMinuteTimerRunsNoneEveryTwoOrThirtySeconds() throws {
        let report = try NoRingsPanelChild.report.get()
        try NoRingsPanelChild.expect(report, "timers.down")
        try NoRingsPanelChild.expect(report, "timers.seenAgain")
    }

    /// In the panel as drawn (light and English, dark and Chinese, nothing listed, more than fits, a 600 pt screen and
    /// the same scrolled to its end): down the right column exactly one card, the clock's, starting where the cards beside
    /// it start (scrolled: at the top of what shows) and ending where they end; the date, the clock and the week strip in
    /// its middle, the week's seven days drawn under the clock.
    @Test func theRightColumnIsTheClockCardAloneEndingWithTheCardsBeside() throws {
        let report = try NoRingsPanelChild.report.get()
        for name in ["sample", "darkChinese", "empty", "many", "short", "shortScrolled"] {
            try NoRingsPanelChild.expect(report, "column.\(name)")
        }
    }

    /// What VoiceOver finds in the right column, in English and in Chinese: nothing names the CPU, the memory or the
    /// battery (处理器, 内存, 电池) or says a percent; the clock's card says the date (the stand-ins' 17 October) and the
    /// time (9:41).
    @Test func theColumnSaysNoCPUMemoryOrBatteryOnlyTheDateAndTheTime() throws {
        let report = try NoRingsPanelChild.report.get()
        try NoRingsPanelChild.expect(report, "said.sample")
        try NoRingsPanelChild.expect(report, "said.darkChinese")
    }

    // MARK: - The docs

    /// README.md, README.zh-CN.md and the 0.7.7 fragments that described the panel (changes/panel-widgets.md,
    /// changes/panel-widgets-fixes.md) no longer say it shows or reads the CPU, the memory or the battery. The pictures'
    /// alt text (`<img …>` lines) goes with the pictures, made again with `make panel-images`: not looked at here.
    @Test func theDocsNoLongerDescribeTheRings() throws {
        let root = NoRingsSources.repository
        let words: [(path: String, words: [String])] = [
            ("README.md", ["CPU", "battery", "Battery"]),
            ("README.zh-CN.md", ["处理器", "电池"]),
            ("changes/panel-widgets.md", ["CPU", "battery", "Battery", "处理器", "电池"]),
            ("changes/panel-widgets-fixes.md", ["CPU", "battery", "Battery", "处理器", "电池"]),
        ]
        for (path, forbidden) in words {
            let file = root.appendingPathComponent(path)
            guard FileManager.default.fileExists(atPath: file.path) else { continue }  // a fragment folded into another
            let lines = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n")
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

// MARK: - The sources

private enum NoRingsSources {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let panelFolders = ["Sources/AllInOneIME", "Sources/AllInOneIMEMac"]

    /// Every Swift file in `folders` (and folders in them): its path from the repository, and its lines.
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

    /// None of `names` anywhere in `folders`' Swift files (comments included): for each one still there, where.
    static func expectNone(of names: [String], in folders: [String] = panelFolders) throws {
        let files = try files(in: folders)
        #expect(files.count > 10, "only \(files.count) Swift files found in \(folders)")
        for name in names {
            let found = files.flatMap { file in
                file.lines.enumerated().filter { $0.element.contains(name) }.map { line in
                    "\(file.path):\(line.offset + 1): \(line.element.trimmingCharacters(in: .whitespaces).prefix(140))"
                }
            }
            let shown = found.prefix(6).joined(separator: "\n") + (found.count > 6 ? "\n…" : "")
            #expect(found.isEmpty, "\(name) is still in the panel's sources, on \(found.count) lines:\n\(shown)")
        }
    }
}

// MARK: - The whole panel

private enum NoRingsPanelChild {
    static let repository = NoRingsSources.repository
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

// MARK: - PanelNoRingsAcceptanceTests' child (in place of main.swift's dispatch)

/// "key<TAB>pass|fail<TAB>detail" for the test to read.
func result(_ key: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    let said = detail().replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\t", with: " ")
    print("\(key)\t\(ok ? "pass" : "fail")\t\(said)")
}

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

/// The sample with more reminders and tasks than the panel shows at once.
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

@MainActor func loaded(_ panel: FloatingPanel) -> Bool {
    if case .list = panel.reminders, case .list = panel.tasks { return true }
    return false
}

/// Loaded, and the tasks' replies read: nothing more changes by itself.
@MainActor func settled(_ panel: FloatingPanel) -> Bool {
    guard loaded(panel), case let .list(rows) = panel.tasks else { return false }
    return rows.allSatisfy { $0.reply != nil }
}

@MainActor func listed(_ panel: FloatingPanel) -> (reminders: Int, tasks: Int) {
    var counts = (reminders: 0, tasks: 0)
    if case let .list(items) = panel.reminders { counts.reminders = items.count }
    if case let .list(rows) = panel.tasks { counts.tasks = rows.count }
    return counts
}

// MARK: What it keeps

/// What `subject` stores (its stored properties, as Swift's reflection sees them) that is a reading of the Mac or what
/// reads one: named for metrics, a sampler, the battery or the CPU, or of such a type.
func readings(_ subject: Any) -> [String] {
    Mirror(reflecting: subject).children.compactMap { child -> String? in
        let label = child.label ?? "?"
        let type = String(describing: Swift.type(of: child.value))
        let named = ["metrics", "sampler", "sampling", "battery", "cpu"].contains { label.lowercased().contains($0) }
        let typed = ["SystemMetrics", "Sampler", "Sampling", "Battery", "Rings"].contains { type.contains($0) }
        return named || typed ? "\(label) (\(type))" : nil
    }
}

@MainActor func stored() {
    let sources = standIns().sources
    let panel = FloatingPanel(sources: sources)
    let inPanel = readings(panel)
    result("stored.panel", inPanel.isEmpty, "FloatingPanel keeps " + inPanel.joined(separator: ", "))
    let inSources = readings(sources)
    result("stored.sources", inSources.isEmpty, "DashboardSources has " + inSources.joined(separator: ", "))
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

/// The timers that came with the panel (on the run loop now, not before it dropped down): none every 2 s (the CPU and
/// memory samples) or 30 s (the battery's), and the clock running, a timer on the minute.
@MainActor func lookAtTimers(_ panel: FloatingPanel, before: [String: Double], _ key: String) {
    let now = runLoopTimers()
    let came = now.filter { before[$0.key] == nil }.values.sorted()
    func every(_ seconds: Double) -> Int { came.filter { abs($0 - seconds) < 0.001 }.count }
    var wrong: [String] = []
    if now.isEmpty { wrong.append("no timer found in the main run loop's description: can't tell") }
    if every(2) > 0 { wrong.append("\(every(2)) timer(s) every 2 s came with the panel (the CPU and memory samples)") }
    if every(30) > 0 { wrong.append("\(every(30)) timer(s) every 30 s came with the panel (the battery's)") }
    if !panel.clock.isRunning { wrong.append("the clock isn't running") }
    if every(60) == 0 { wrong.append("no timer on the minute came with the panel (the clock's)") }
    result(key, wrong.isEmpty, "the timers that came with the panel repeat every \(came) s (0: once); " + wrong.joined(separator: "; "))
}

@MainActor func timers() {
    let panel = FloatingPanel(sources: standIns().sources)
    _ = spin(0.3)
    let before = runLoopTimers()
    dropDown(panel)
    _ = spin(3) { loaded(panel) }
    _ = spin(0.3)
    lookAtTimers(panel, before: before, "timers.down")
    guard let window = panel.window else { return result("timers.seenAgain", false, "no window") }
    window.orderOut(nil)
    NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)
    _ = spin(0.2)
    window.orderFrontRegardless()
    NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)
    _ = spin(0.3)
    lookAtTimers(panel, before: before, "timers.seenAgain")
    panel.closeDropDown()
}

// MARK: The right column

/// The right column's width: what the panel leaves beside the grid of cards.
let columnWidth = FloatingPanel.width - 2 * FloatingPanelView.padding - FloatingPanelView.gridWidth - FloatingPanelView.gap

/// A pixel, 0…1 each, its color premultiplied by its alpha.
struct RGBA {
    var r, g, b, a: Double
    func differs(from other: RGBA) -> Double { max(abs(r - other.r), abs(g - other.g), abs(b - other.b), abs(a - other.a)) }
}

/// From `start` to `end`, in points from the picture's top (or left).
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

    /// On a card from `left` to `right`: whether the pixel at `x`, `y` is something drawn on it, unlike the card's own
    /// color (read 10 pt in from its left on the same row).
    func drawn(_ x: Int, _ y: Int, left: CGFloat) -> Bool {
        pixel(x, y).differs(from: pixel(Int(((left + 10) * scale).rounded(.down)), y)) > 0.12
    }

    /// The pixel columns 13 pt in from a card's sides.
    func inside(left: CGFloat, right: CGFloat) -> ClosedRange<Int> {
        let from = Int(((left + 13) * scale).rounded(.up)), to = Int(((right - 13) * scale).rounded(.down))
        return from...max(from, to)
    }

    /// The rows (pixels down) of a card from `left` to `right`, 4 pt in from its `top` and `bottom`, with something drawn
    /// on them.
    func drawnRows(left: CGFloat, right: CGFloat, top: CGFloat, bottom: CGFloat) -> [Int] {
        let first = Int(((top + 4) * scale).rounded(.up)), last = Int(((bottom - 4) * scale).rounded(.down))
        guard first < last else { return [] }
        let across = inside(left: left, right: right)
        return (first..<last).filter { y in across.contains { drawn($0, y, left: left) } }
    }

    /// `rows` in bands: rows closer than `apart` points together.
    func bands(_ rows: [Int], apart: CGFloat) -> [Run] {
        var bands: [Run] = []
        for row in rows {
            let y = CGFloat(row) / scale
            if let last = bands.last, y - last.end < apart { bands[bands.count - 1].end = y + 1 / scale } else {
                bands.append(Run(start: y, end: y + 1 / scale))
            }
        }
        return bands
    }

    /// Across the card from `left` to `right`, in `band`: the stretches (in points from the picture's left) where
    /// something is drawn, those closer than `apart` points joined.
    func marks(in band: Run, left: CGFloat, right: CGFloat, apart: CGFloat) -> [Run] {
        let rows = Int((band.start * scale).rounded(.down))..<Int((band.end * scale).rounded(.up))
        var marks: [Run] = []
        for x in inside(left: left, right: right) where rows.contains(where: { drawn(x, $0, left: left) }) {
            let at = CGFloat(x) / scale
            if let last = marks.last, at - last.end < apart { marks[marks.count - 1].end = at + 1 / scale } else {
                marks.append(Run(start: at, end: at + 1 / scale))
            }
        }
        return marks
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

/// Down the right column: a quarter, half and three quarters of the way across it, `left` its left edge.
func columnLines(_ left: CGFloat) -> [CGFloat] { [0.25, 0.5, 0.75].map { left + columnWidth * $0 } }

/// The clock card's date, time and week strip: what's drawn on it, in its middle (as much room above as below, 10 pt
/// either way), and in bands down it (8 pt or more apart: the date, the clock, the strip), the last of them the week
/// strip with seven days across it (each its weekday over its number; 3 pt or more apart). What's wrong, else nil; and
/// what was seen.
func clockCard(_ picture: Picture, left: CGFloat, card: Run) -> (wrong: [String], seen: String) {
    let right = left + columnWidth
    let rows = picture.drawnRows(left: left, right: right, top: card.start, bottom: card.end)
    let bands = picture.bands(rows, apart: 8)
    guard let first = bands.first, let strip = bands.last else { return (["nothing drawn on the clock's card \(card)"], "") }
    var wrong: [String] = []
    let above = first.start - card.start, below = card.end - strip.end
    if abs(above - below) > 10 {
        wrong.append("the date, the clock and the week \(first.start)–\(strip.end) aren't in the middle of the clock's card \(card)")
    }
    let days = picture.marks(in: strip, left: left, right: right, apart: 3)
    if bands.count < 3 {
        wrong.append("\(bands.count) bands drawn down the clock's card (\(bands)), not the date, the clock and the week strip")
    } else if days.count != 7 {
        wrong.append("\(days.count) marks across the clock card's last band \(strip) (\(days)), not the week strip's seven days")
    }
    return (wrong, "the clock's card \(card): bands \(bands), \(pt(above)) pt above, \(pt(below)) pt below, the last band's marks \(days)")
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

/// What VoiceOver finds in the right column (its own nodes, from `top` to `bottom` in the view, not the panel's whole):
/// nothing naming the CPU, the memory or the battery, nor a percent; the stand-ins' date (17 October) and time (9:41).
@MainActor func saidInColumn(_ panel: FloatingPanel, view: NSView, left: CGFloat, top: CGFloat, bottom: CGFloat,
                             chinese: Bool) -> (wrong: [String], seen: String) {
    guard let window = panel.window else { return (["no window"], "") }
    var seen = Set<ObjectIdentifier>()
    let unique = nodes(window).filter { seen.insert(ObjectIdentifier($0)).inserted }
    func place(_ node: NSObject) -> CGRect? {
        guard let frame = (ax(node, "accessibilityFrame") as? NSValue)?.rectValue, !frame.isEmpty else { return nil }
        let inView = view.convert(window.convertFromScreen(frame), from: nil)
        return view.isFlipped ? inView : CGRect(x: inView.minX, y: view.bounds.height - inView.maxY, width: inView.width, height: inView.height)
    }
    let inColumn = unique.compactMap { node -> String? in
        let text = said(node)
        guard !text.isEmpty, let frame = place(node), frame.midX > left, frame.midX < left + columnWidth,
              frame.width < columnWidth + 1, frame.midY > top, frame.midY < bottom else { return nil }
        return text
    }
    var wrong: [String] = []
    for word in ["CPU", "Memory", "Battery", "处理器", "内存", "电池", "%"] {
        let saying = inColumn.filter { $0.contains(word) }
        if !saying.isEmpty { wrong.append("the column says \"\(word)\": \(saying)") }
    }
    let all = inColumn.joined(separator: " | ")
    let month = chinese ? "10月" : "Oct"
    if !(all.contains(month) && all.contains("17")) { wrong.append("the date (\(month) 17) isn't said") }
    if !all.contains("9:41") { wrong.append("the time (9:41) isn't said") }
    return (wrong, "said in the column: \(inColumn)")
}

/// The panel's right column as drawn (its cards scrolled to their end when they scroll): one card, the clock's, from
/// where the cards beside it start (or the top of what shows, scrolled) to where they end; the clock's date, time and
/// week strip in its middle (`clockCard`). With `saying`, also what VoiceOver finds in the column (`saidInColumn`).
/// The panel's glass is drawn see-through (`FloatingPanelView.behind`, nothing behind it), so the cards are what's
/// more opaque than it.
@MainActor func column(_ panel: FloatingPanel, _ name: String, saying: Bool = false, chinese: Bool = false) {
    _ = spin(1.5) { panel.listHeight > 0 && panel.window?.frame.height == panel.height }
    _ = spin(0.3)
    guard let window = panel.window, let view = window.contentView else { return result("column.\(name)", false, "no window") }
    view.layoutSubtreeIfNeeded()
    guard let scroll = views(view).compactMap({ $0 as? NSScrollView }).first else {
        return result("column.\(name)", false, "no scroll view for the cards")
    }
    var scrolled = false
    if let document = scroll.documentView, document.frame.height > scroll.contentView.bounds.height + 1 {
        let clip = scroll.contentView
        clip.scroll(to: NSPoint(x: clip.bounds.minX, y: document.isFlipped ? document.frame.height - clip.bounds.height : 0))
        scroll.reflectScrolledClipView(clip)
        _ = spin(0.3)
        scrolled = true
    }
    guard let picture = picture(view) else { return result("column.\(name)", false, "nothing to draw into") }
    let shown = scroll.convert(scroll.bounds, to: view)
    let top = view.isFlipped ? shown.minY : view.bounds.height - shown.maxY, bottom = top + shown.height
    let card: (RGBA) -> Bool = { $0.a >= 0.76 }
    let padding = FloatingPanelView.padding, left = FloatingPanel.width - padding - columnWidth
    let gridLines = [padding + FloatingPanelView.wideColumn / 2,
                     padding + FloatingPanelView.wideColumn + FloatingPanelView.gap + FloatingPanelView.narrowColumn / 2,
                     padding + FloatingPanelView.gridWidth - FloatingPanelView.narrowColumn / 2]
    let beside = gridLines.map { picture.runs(x: $0, top: top, bottom: bottom, painted: card) }
    let lines = columnLines(left).map { picture.runs(x: $0, top: top, bottom: bottom, painted: card) }
    let cardsTop = beside.compactMap(\.first?.start).min() ?? -1, cardsEnd = beside.compactMap(\.last?.end).max() ?? -1
    var wrong: [String] = []
    var seen = ""
    if let odd = lines.first(where: { $0.count != 1 }) {
        wrong.append("\(odd.count) cards down the right column (\(odd)), not one: the clock's alone")
    }
    if let runs = lines.first, let clock = runs.first, let last = runs.last {
        if lines.contains(where: { abs(($0.first?.start ?? -99) - clock.start) > 1 || abs(($0.last?.end ?? -99) - last.end) > 1 }) {
            wrong.append("not the same cards across the column: \(lines)")
        }
        if scrolled ? clock.start > top + 1.5 : abs(clock.start - cardsTop) > 2 {
            wrong.append("the clock's card starts at \(pt(clock.start)), the cards beside at \(pt(cardsTop)) (shown from \(pt(top)))")
        }
        if abs(last.end - cardsEnd) > 2 { wrong.append("the column ends at \(pt(last.end)), the cards beside at \(pt(cardsEnd))") }
        if !scrolled {
            let drawn = clockCard(picture, left: left, card: clock)
            wrong += drawn.wrong
            seen = drawn.seen
        }
        if saying {
            let heard = saidInColumn(panel, view: view, left: left, top: clock.start - 1, bottom: last.end + 1, chinese: chinese)
            result("said.\(name)", heard.wrong.isEmpty, heard.wrong.joined(separator: "; ") + "; " + heard.seen)
        }
    } else {
        wrong.append("no card down the right column")
        if saying { result("said.\(name)", false, "no card down the right column") }
    }
    result("column.\(name)", wrong.isEmpty, "\(scrolled ? "scrolled to the end" : "all shown"), cards shown \(pt(top))–\(pt(bottom)): "
           + "the column \(lines.first ?? []), the cards beside \(beside); \(seen); " + wrong.joined(separator: "; "))
}

@MainActor func columns() {
    let sample = FloatingPanel(sources: standIns().sources)
    dropDown(sample)
    _ = spin(3) { settled(sample) }
    column(sample, "sample", saying: true)
    sample.closeDropDown()

    UIText.choice = "zh"
    NSApp.appearance = NSAppearance(named: .darkAqua)
    let chinese = FloatingPanel(sources: standIns(chinese: true).sources)
    dropDown(chinese)
    _ = spin(3) { settled(chinese) }
    column(chinese, "darkChinese", saying: true, chinese: true)
    chinese.closeDropDown()
    UIText.choice = "en"
    NSApp.appearance = nil

    let nothing = standIns()
    (nothing.reminders, nothing.sessions, nothing.week) = ([], [], nil)
    SavedNotesStore.save(SavedNotes(), to: nothing.defaults)
    let empty = FloatingPanel(sources: nothing.sources)
    dropDown(empty)
    _ = spin(3) { empty.reminders == .list([]) && empty.tasks == .list([]) }
    column(empty, "empty")
    empty.closeDropDown()

    let many = FloatingPanel(sources: crowded().sources)
    dropDown(many)
    _ = spin(3) { listed(many).reminders == 16 && listed(many).tasks > 4 }
    column(many, "many")
    many.closeDropDown()

    // A screen whose visible part is 600 pt tall: the sample, and more than fits scrolled to its end.
    let real = NSScreen.screens.first?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 875)
    let short = CGRect(x: real.minX, y: real.maxY - 600, width: real.width, height: 600)
    let capped = FloatingPanel(sources: standIns().sources)
    capped.visibleFrames = { [short] }
    dropDown(capped)
    _ = spin(3) { settled(capped) }
    column(capped, "short")
    capped.closeDropDown()
    let scrolled = FloatingPanel(sources: crowded().sources)
    scrolled.visibleFrames = { [short] }
    dropDown(scrolled)
    _ = spin(3) { listed(scrolled).reminders == 16 && listed(scrolled).tasks > 4 }
    column(scrolled, "shortScrolled")
    scrolled.closeDropDown()
}

MainActor.assumeIsolated {
    NSApplication.shared.setActivationPolicy(.accessory)
    UIText.choice = "en"
    FloatingPanelView.glass = false  // an offscreen drawing has nothing behind it to blur
    // The glass see-through (nothing behind it): the cards, more opaque than it, are told apart from it by their alpha.
    FloatingPanelView.behind = (NSImage(size: NSSize(width: 1, height: 1)), .zero)
    // As VoiceOver: SwiftUI's accessibility nodes are all there.
    _ = NSApp.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: true as NSNumber, with: "AXEnhancedUserInterface")
    stored()
    timers()
    columns()
    fflush(stdout)
}
exit(0)
"""#

    static func run() throws -> [String: String] {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("panel-no-rings-acceptance-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let home = TestScratch.temporary("panel-no-rings-acceptance-home-\(UUID().uuidString)", isDirectory: true)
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
        let executable = scratch.appendingPathComponent("panel-no-rings-acceptance")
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
