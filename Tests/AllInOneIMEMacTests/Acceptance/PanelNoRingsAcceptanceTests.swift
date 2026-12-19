import AllInOneIMETestSupport
import Foundation
import Testing

/// Acceptance tests for the menu bar panel without the CPU, memory and battery rings (the owner, 2026-12-05), from the
/// spec, not from the code:
///
/// - The panel no longer shows the rings card. (Since the owner's later decision the same day, the clock card that was
///   left in the right column is gone too, and with it the column: PanelNoClockAcceptanceTests.)
/// - Everything that only served the rings is gone: the CPU and memory sampling (`host_statistics`), the IOKit battery
///   reading (IOPS) and its power source notification, `staleAfter`, their timers, and the types around them
///   (`SystemMetrics`, `SystemSampling`, `MachSystemSampler`, `BatteryReading`, `RingsWidget`, `RingGauge`, the
///   stand-ins' `FakeSampler`).
/// - Nothing in the panel samples the Mac: while it's down and seen, none of the timers that came with it fires every
///   2 s (the CPU and memory samples) or 30 s (the battery's).
/// - The READMEs and the 0.7.7 changelog fragments no longer describe the rings (they never shipped).
///
/// The source scans read every Swift file in Sources/AllInOneIME and Sources/AllInOneIMEMac, comments included: a
/// comment naming what's gone is out of date. `NoRingsPanelChild` compiles all of Sources/AllInOneIME, main.swift's
/// dispatch replaced, and drives the real `FloatingPanel` with the self-test's stand-ins in an invisible window: what it
/// stores (Swift's reflection), and the main run loop's timers (Core Foundation's description of the run loop, the one
/// place they're listed, each with how often it repeats). The child uses nothing the change removes, so it builds before
/// and after it. Offline: nothing real is read, nothing is sent.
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

    /// Dropped down, and seen again after being hidden: of the timers that came on the main run loop with the panel, none
    /// fires every 2 s or every 30 s.
    @Test func whileDownNoTimerFiresEveryTwoOrThirtySeconds() throws {
        let report = try NoRingsPanelChild.report.get()
        try NoRingsPanelChild.expect(report, "timers.down")
        try NoRingsPanelChild.expect(report, "timers.seenAgain")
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
                // The name as a whole word: `staleAfter`, not `staleAfterBackspace` (another thing, Core #25's switch).
                file.lines.enumerated().filter { $0.element.range(of: "\\b\(name)\\b", options: .regularExpression) != nil }.map { line in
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

@MainActor func loaded(_ panel: FloatingPanel) -> Bool {
    if case .list = panel.reminders, case .list = panel.tasks { return true }
    return false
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
/// memory samples) or 30 s (the battery's).
@MainActor func lookAtTimers(before: [String: Double], _ key: String) {
    let now = runLoopTimers()
    let came = now.filter { before[$0.key] == nil }.values.sorted()
    func every(_ seconds: Double) -> Int { came.filter { abs($0 - seconds) < 0.001 }.count }
    var wrong: [String] = []
    if now.isEmpty { wrong.append("no timer found in the main run loop's description: can't tell") }
    if every(2) > 0 { wrong.append("\(every(2)) timer(s) every 2 s came with the panel (the CPU and memory samples)") }
    if every(30) > 0 { wrong.append("\(every(30)) timer(s) every 30 s came with the panel (the battery's)") }
    result(key, wrong.isEmpty, "the timers that came with the panel repeat every \(came) s (0: once); " + wrong.joined(separator: "; "))
}

@MainActor func timers() {
    let panel = FloatingPanel(sources: standIns().sources)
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

MainActor.assumeIsolated {
    NSApplication.shared.setActivationPolicy(.accessory)
    UIText.choice = "en"
    FloatingPanelView.glass = false  // nothing behind its invisible window to blur
    stored()
    timers()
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
