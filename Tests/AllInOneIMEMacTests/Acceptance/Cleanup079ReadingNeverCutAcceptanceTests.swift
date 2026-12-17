import Foundation
import Testing

// Acceptance tests for the UI cleanup of 0.7.9, round 1, requirement R10 ("A candidate's reading is never cut"), written
// from the spec (aio-notes/cleanup079/SPEC-r1.md, R10) by a separate agent (AGENTS.md rule 11): the implementer never
// edits this file; if a test looks wrong, say so in the PR.
//
// R10.1 In the candidate strip (`PanelModel.horizontal`), when a candidate and its grey reading (the row's `comment`,
//       "[wo shi yi ge zhong guo ren]") together are wider than the cell allows, the reading is not drawn (today it is
//       cut: "[wo shi yi ge zhong guo r…").
// R10.2 The candidate itself is drawn in full when it fits the cell alone; a candidate wider than the cell alone is cut
//       with "…" as today.
// R10.3 A reading that fits is drawn as today.
// Must not change: the Core row still holds the reading (VoiceOver reads it); the cell widths' limits.
//
// How it is seen: the Mac's real CandidateView, compiled with AppKit into a small program as CandidatePanelLayoutTests
// and PanelContrastTests do, shows one strip in which the same candidate comes twice, once with a reading too long to fit
// beside it and once with none. The reading not drawn means the two cells are drawn alike: the same text frame, no cut
// (`RowLayout.cut` nil), and the same pixels beside their number keycaps (both not highlighted, rendered with
// `cacheDisplay`; the keycaps, 2 and 3, differ). Neither is the first cell (the first may be as wide as the row:
// `cellTextLimit`). A reading that fits widens its cell beside its twin without one; a candidate too long alone is
// still cut (`cut` set).
@Suite(.serialized)
struct Cleanup079ReadingNeverCutAcceptanceTests {
    @Test func aReadingTooLongBesideItsCandidateIsNotDrawn() throws {
        try ReadingChild.run("toolong")
    }

    @Test func aCandidateTooLongAloneIsStillCutAndAReadingThatFitsIsDrawn() throws {
        try ReadingChild.run("asbefore")
    }
}

private enum ReadingChild {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    static func run(_ scenario: String) throws {
        let result = try command(try compiled.get(), [scenario], timeout: 60)
        #expect(result.status == 0 && result.output.contains("READING PASS \(scenario)"), "\(result.output)")
    }

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent("cleanup079-reading-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("Main.swift")
        try program.write(to: main, atomically: true, encoding: .utf8)
        let sources = ["CandidatePanel.swift", "CandidatePanel+Cells.swift", "CandidatePanel+Chat.swift", "CandidatePanel+ChatSelection.swift",
                       "CommandIcons.swift", "LiveSettings.swift", "CandidatePanel+ChatContinue.swift"]
            .map { repository.appendingPathComponent("Sources/AllInOneIME/" + $0).path }
        let executable = scratch.appendingPathComponent("reading")
        let result = try SourceCompiler.compile(repository: repository, sources: sources + [main.path], executable: executable,
                                                parseAsLibrary: true, timeout: 300)
        guard result.status == 0 else { throw Failure(result.output) }
        return executable
    }

    static func command(_ executable: URL, _ arguments: [String], timeout: TimeInterval) throws -> (status: Int32, output: String) {
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("cleanup079-reading-\(UUID().uuidString).log")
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
            throw Failure("the reading child timed out after \(Int(timeout))s")
        }
        try handle.synchronize()
        return (process.terminationStatus, (try? String(contentsOf: log, encoding: .utf8)) ?? "")
    }

    static let program = #"""
    import AppKit
    import AllInOneIMECore
    import Foundation

    @MainActor enum Check {
        typealias Row = PanelModel.Row
        static var failures = 0
        static func expect(_ condition: Bool, _ message: String) {
            if !condition { failures += 1; print("FAIL: " + message) }
        }

        static let candidate = "我是一个中国人"
        static let tooLong = "[wo shi yi ge zhong guo ren, wo ai wo de zu guo he ta de ren min]"

        /// Candidates side by side, the first highlighted, as pinyin shows them in a row.
        static func strip(_ rows: [(String, String)]) -> PanelModel {
            var model = PanelModel(rows: rows.enumerated().map { Row(label: "\($0.offset + 1)", text: $0.element.0, comment: $0.element.1, kind: .candidate) },
                                   highlighted: 0, footer: "")
            model.horizontal = true
            return model
        }

        static func shown(_ model: PanelModel) -> CandidatePanel {
            let panel = CandidatePanel()
            panel.show(model, anchor: NSRect(x: 400, y: 700, width: 1, height: 20))
            panel.view.layoutSubtreeIfNeeded()
            return panel
        }

        /// The part of a cell beside its number keycap: the two cells compared are candidates 2 and 3, so their keycaps differ.
        static func beside(_ layout: CandidateView.RowLayout) -> NSRect {
            NSRect(x: layout.labelFrame.maxX, y: layout.frame.minY,
                   width: layout.frame.maxX - layout.labelFrame.maxX, height: layout.frame.height)
        }

        /// The pixels of `rect` of `view`, as it draws them.
        static func pixels(_ view: NSView, _ rect: NSRect) -> (width: Int, height: Int, bytes: [UInt8])? {
            guard let rep = view.bitmapImageRepForCachingDisplay(in: rect) else { return nil }
            view.cacheDisplay(in: rect, to: rep)
            guard let data = rep.bitmapData else { return nil }
            return (rep.pixelsWide, rep.pixelsHigh, Array(UnsafeBufferPointer(start: data, count: rep.bytesPerRow * rep.pixelsHigh)))
        }

        static func toolong() {
            // Cell 2 has the reading too long to fit beside the candidate; cell 3 the same candidate with none.
            let model = strip([("你", "[ni]"), (candidate, tooLong), (candidate, ""), ("好", "")])
            let panel = shown(model)
            let view = panel.view
            let layouts = view.rowLayouts
            expect(layouts.count == 4, "four cells laid out: \(layouts.count)")
            guard layouts.count == 4 else { return }
            // The premise: the candidate alone fits its cell (no cut), and it is narrower than the cell allows.
            expect(layouts[2].cut == nil, "the premise: the candidate alone fits: cut \(String(describing: layouts[2].cut))")
            expect(layouts[2].textFrame.width < CandidateView.Metrics.maxCellTextWidth,
                   "the premise: the candidate alone is narrower than a cell: \(layouts[2].textFrame.width)")
            // R10.1, R10.2: the reading not drawn, the candidate in full: drawn as its twin without a reading.
            expect(layouts[1].cut == nil, "R10.1: the cell with the long reading is cut (the reading cut with …): \(String(describing: layouts[1].cut))")
            expect(layouts[1].textFrame.size == layouts[2].textFrame.size,
                   "R10.1: the cell with the long reading is \(layouts[1].textFrame.size), its twin without one \(layouts[2].textFrame.size)")
            expect(layouts[1].frame.size == layouts[2].frame.size,
                   "R10.1: cell sizes \(layouts[1].frame.size) / \(layouts[2].frame.size)")
            if let a = pixels(view, beside(layouts[1])), let b = pixels(view, beside(layouts[2])) {
                let same = a.width == b.width && a.height == b.height && a.bytes.count == b.bytes.count
                let differing = same ? zip(a.bytes, b.bytes).filter { abs(Int($0) - Int($1)) > 8 }.count : Int.max
                expect(same && differing <= a.bytes.count / 200,
                       "R10.1: the cell with the long reading draws something its twin doesn't (\(differing) of \(a.bytes.count) bytes differ)")
            } else {
                expect(false, "the cells could not be rendered")
            }
            // Must not change: the row still holds the reading (VoiceOver reads it).
            expect(view.model.rows[1].comment == tooLong, "the row keeps its reading: \(view.model.rows[1].comment)")
            panel.hide()
        }

        static func asbefore() {
            let long = "A candidate long enough on its own to be cut short with an ellipsis, and a little more"
            let model = strip([("你", ""), (long, ""), ("好", "[hao]"), ("好", "")])
            let panel = shown(model)
            let layouts = panel.view.rowLayouts
            expect(layouts.count == 4, "four cells laid out: \(layouts.count)")
            guard layouts.count == 4 else { return }
            // R10.2: a candidate wider than the cell alone is cut, as today.
            expect(layouts[1].cut != nil, "R10.2: the long candidate is cut with …: \(layouts[1].textFrame.width)")
            // R10.3: a reading that fits is drawn: its cell is wider than its twin's without one, and nothing is cut.
            expect(layouts[2].cut == nil && layouts[2].textFrame.width > layouts[3].textFrame.width,
                   "R10.3: the short reading is drawn: \(layouts[2].textFrame.width) vs \(layouts[3].textFrame.width)")
            panel.hide()
        }
    }

    @main struct Main {
        @MainActor static func main() {
            _ = NSApplication.shared
            NSApp.setActivationPolicy(.prohibited)
            CandidateView.chatLook = ChatPanelLook()
            let scenario = CommandLine.arguments.dropFirst().first ?? ""
            switch scenario {
            case "toolong": Check.toolong()
            case "asbefore": Check.asbefore()
            default: Check.expect(false, "unknown scenario \(scenario)")
            }
            if Check.failures == 0 { print("READING PASS \(scenario)") } else { exit(1) }
        }
    }
    """#
}
