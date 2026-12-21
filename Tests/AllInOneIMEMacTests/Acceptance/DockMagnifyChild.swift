import AllInOneIMETestSupport
import Foundation
import Testing

struct DockMagnifyChild: Sendable {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    let name: String
    let compiled: Result<URL, Error>

    init(name: String, scenarios: [(name: String, call: String)], body: String, seams: Bool = true) {
        self.name = name
        let program = Self.imports + Self.base + (seams ? Self.seams : "") + body + Self.main(scenarios)
        compiled = Result { try Self.compile(name: name, program: program) }
    }

    func run(_ scenario: String) throws {
        let result = try Self.command(try compiled.get(), [scenario], timeout: 60)
        #expect(result.status == 0 && result.output.contains("MAGNIFY PASS \(scenario)"), "\(result.output)")
    }

    static func compile(name: String, program: String) throws -> URL {
        let scratch = TestScratch.temporary("dock-magnify-\(name)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("Main.swift")
        try program.write(to: main, atomically: true, encoding: .utf8)
        let sources = ["CandidatePanel.swift", "CandidatePanel+Cells.swift", "CommandIcons.swift", "LiveSettings.swift"]
            .map { repository.appendingPathComponent("Sources/AllInOneIME/" + $0).path }
        let executable = scratch.appendingPathComponent("magnify")
        let result = try SourceCompiler.compile(repository: repository, sources: sources + [main.path],
                                                executable: executable, parseAsLibrary: true, timeout: 300)
        guard result.status == 0 else { throw Failure(result.output) }
        return executable
    }

    static func command(_ executable: URL, _ arguments: [String], timeout: TimeInterval) throws -> (status: Int32, output: String) {
        let log = TestScratch.temporary("dock-magnify-\(UUID().uuidString).log")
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
            throw Failure("\(executable.lastPathComponent) timed out after \(Int(timeout))s")
        }
        try handle.synchronize()
        return (process.terminationStatus, (try? String(contentsOf: log, encoding: .utf8)) ?? "")
    }

    static func main(_ scenarios: [(name: String, call: String)]) -> String {
        let cases = scenarios.map { "        case \"\($0.name)\": \($0.call)" }.joined(separator: "\n")
        return """

            @main struct Main {
                @MainActor static func main() {
                    _ = NSApplication.shared
                    let scenario = CommandLine.arguments.dropFirst().first ?? ""
                    switch scenario {
            \(cases)
                    default:
                        print("unknown scenario \\(scenario)")
                        exit(2)
                    }
                    print("\\(Check.failures == 0 ? "MAGNIFY PASS" : "MAGNIFY FAIL") \\(scenario): \\(Check.checks) checks, \\(Check.failures) failures")
                    exit(Check.failures == 0 ? 0 : 1)
                }
            }

            """
    }

    static let imports = """
        import AllInOneIMECore
        import AppKit
        import Foundation

        """

    static let base = #"""
        @MainActor enum Check {
            static var checks = 0
            static var failures = 0
            static func expect(_ condition: Bool, _ message: @autoclosure () -> String) {
                checks += 1
                if !condition {
                    failures += 1
                    print("FAIL: \(message())")
                }
            }
            static func near(_ seen: CGFloat, _ expected: CGFloat, _ label: String, tolerance: CGFloat = 0.5) {
                expect(abs(seen - expected) <= tolerance, "\(label): expected \(expected) (within \(tolerance)), saw \(seen)")
            }
            static func same(_ seen: NSRect, _ expected: NSRect, _ label: String, tolerance: CGFloat = 0.5) {
                expect(abs(seen.minX - expected.minX) <= tolerance && abs(seen.minY - expected.minY) <= tolerance
                       && abs(seen.width - expected.width) <= tolerance && abs(seen.height - expected.height) <= tolerance,
                       "\(label): expected \(expected) (within \(tolerance)), saw \(seen)")
            }
            static func inside(_ rect: NSRect, _ frame: NSRect, _ label: String) {
                expect(frame.insetBy(dx: -0.5, dy: -0.5).contains(rect), "\(label): expected \(rect) inside \(frame)")
            }
        }

        @MainActor enum Fixtures {
            typealias Row = PanelModel.Row
            static let anchor = NSRect(x: 500, y: 500, width: 1, height: 20)

            static let commands: [(String, String)] = [
                ("@translate", "Translate the selected text into English"),
                ("@improve", "Rewrite the selection so that it reads better"),
                ("@reminder", "Create a reminder from what you type"),
                ("@note", "Save a note in your notes app"),
                ("@open", "Open an app, a file or a link"),
                ("@ask", "Ask the AI a question about the selection"),
                ("@summarize", "Summarize the selected text in a few lines")]

            static func width(_ row: Row, selected: Bool) -> CGFloat {
                NSAttributedString(string: row.text, attributes: [.font: CandidateView.Fonts.text(for: row.kind, selected: selected)]).size().width
            }

            static func commandRows() -> [Row] {
                commands.enumerated().map { index, command in
                    Row(label: "\(index + 1)", text: command.0, comment: command.1, kind: .candidate, action: "Run")
                }
            }

            static func commandPanel(input: Bool = true, footer: Bool = true) -> PanelModel {
                PanelModel(rows: commandRows(), input: input ? PanelModel.Input(text: "@", caret: 1) : nil,
                           footer: footer ? "⏎ run · ↑↓ choose · Esc close" : "")
            }

            static func candidatePanel(input: Bool = true, footer: Bool = true) -> PanelModel {
                let texts = ["你好", "拟好", "Hello", "你", "泥"]
                let comments = ["nǐ hǎo", "nǐ hǎo", "", "", ""]
                let rows = texts.indices.map { Row(label: "\($0 + 1)", text: texts[$0], comment: comments[$0], kind: .candidate) }
                return PanelModel(rows: rows, input: input ? PanelModel.Input(text: "nihao", caret: 5) : nil,
                                  footer: footer ? "Space picks a word · ⏎ insert · ↑↓ choose" : "")
            }

            static func longCommandPanel() -> PanelModel {
                let long = String(repeating: "Translate the selected text into another language and keep its tone, ", count: 3)
                let rows = [
                    Row(label: "1", text: "@note", comment: "Save a note", kind: .candidate, action: "Run"),
                    Row(label: "2", text: "@translate-into-any-language", comment: long, kind: .candidate, action: "Run"),
                    Row(label: "3", text: "@open", comment: "Open an app", kind: .candidate, action: "Run")]
                return PanelModel(rows: rows, input: PanelModel.Input(text: "@", caret: 1), footer: "⏎ run · ↑↓ choose · Esc close")
            }

            static func horizontalPanel() -> PanelModel {
                let texts = ["你好", "拟好", "Hello world", "你", "泥巴"]
                let rows = texts.indices.map { Row(label: "\($0 + 1)", text: texts[$0], kind: .candidate) }
                return PanelModel(rows: rows, input: PanelModel.Input(text: "nihao", caret: 5), horizontal: true)
            }

            static func twoLinePanel() -> PanelModel {
                let rows = [
                    Row(label: "1", text: "Hello", comment: "greeting", kind: .translation, secondLine: "你好，世界"),
                    Row(label: "2", text: "Good morning", comment: "greeting", kind: .translation, secondLine: "早上好"),
                    Row(label: "3", text: "Thank you", kind: .translation, secondLine: "谢谢你"),
                    Row(label: "4", text: "Goodbye", kind: .translation, secondLine: "再见")]
                return PanelModel(rows: rows, footer: "⏎ insert · ↑↓ choose")
            }
        }

        """#

    static let seams = #"""
        nonisolated(unsafe) var fakeNow: CFTimeInterval = 1000

        @MainActor enum Rig {
            static func with(_ model: PanelModel, _ index: Int?) -> PanelModel {
                var copy = model
                copy.highlighted = index
                return copy
            }

            static func rest(_ model: PanelModel) -> CandidateView {
                CandidateView.magnifyReducesMotion = { true }
                let view = CandidateView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
                view.model = model
                return view
            }

            static func shown(_ model: PanelModel, selected: Int?, reduceMotion: Bool = false) -> CandidatePanel {
                fakeNow = 1000
                CandidateView.magnifyClock = { fakeNow }
                CandidateView.magnifyReducesMotion = { reduceMotion }
                let panel = CandidatePanel()
                panel.show(with(model, selected), anchor: Fixtures.anchor)
                return panel
            }

            static func select(_ panel: CandidatePanel, _ model: PanelModel, _ index: Int?) {
                panel.show(with(model, index), anchor: Fixtures.anchor)
            }

            static func each(_ model: PanelModel, from: Int, to: Int, steps: Int = 14, _ body: (CandidateView, Int) -> Void) {
                let panel = shown(model, selected: from)
                select(panel, model, to)
                for step in 0...steps {
                    body(panel.view, step)
                    fakeNow += 0.01
                }
            }

            static func parts(_ view: CandidateView, _ index: Int) -> MagnifiedParts {
                guard let parts = view.magnifiedParts(index) else {
                    Check.expect(false, "row \(index) has no parts")
                    return MagnifiedParts(scale: 1, primary: .zero, baseline: 0, keycap: nil, description: nil, descriptionText: nil, action: nil)
                }
                return parts
            }

            static func far(_ index: Int, _ count: Int) -> Int? { index >= 2 ? 0 : count - 1 - index >= 2 ? count - 1 : nil }
        }

        """#
}
