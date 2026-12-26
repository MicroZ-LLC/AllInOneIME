import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct PanelHeaderAccessibilityTests {
    @Test func theHeaderIsStaticTextReadBeforeRowsStatusAndFooter() throws {
        try PanelHeaderChild.run("order")
    }

    @Test func everyHeaderLineIsInTheHeaderText() throws {
        try PanelHeaderChild.run("lines")
    }

    @Test func aPanelWithoutAHeaderHasNoExtraChild() throws {
        try PanelHeaderChild.run("none")
    }

    @Test func theHeaderTextFollowsTheHeader() throws {
        try PanelHeaderChild.run("follows")
    }

    @Test func aChatPanelHasItsHeaderTextOnce() throws {
        try PanelHeaderChild.run("chat")
    }
}

private enum PanelHeaderChild {
    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run(_ scenario: String) throws {
        let result = try PinyinLineRender.command(try compiled.get(), [scenario], timeout: 30)
        #expect(result.status == 0 && result.output.contains("HEADER PASS \(scenario)"), "\(result.output)")
    }

    static func compile() throws -> URL {
        let repository = PinyinLineRender.repository
        let scratch = TestScratch.temporary("panel-header-accessibility-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("Main.swift")
        try program.write(to: main, atomically: true, encoding: .utf8)
        let sources = ["CandidatePanel.swift", "CandidatePanel+Cells.swift", "CandidatePanel+Chat.swift",
                       "CandidatePanel+ChatSelection.swift", "CandidatePanel+ChatContinue.swift", "CommandIcons.swift",
                       "LiveSettings.swift"]
            .map { repository.appendingPathComponent("Sources/AllInOneIME/" + $0).path }
        let executable = scratch.appendingPathComponent("header")
        let swiftc = try SourceCompiler.compile(repository: repository, sources: sources + [main.path], executable: executable,
                                                parseAsLibrary: true, timeout: 300)
        try #require(swiftc.status == 0, "\(swiftc.output)")
        return executable
    }

    static let program = #"""
    import AllInOneIMECore
    import AppKit

    @MainActor enum Check {
        typealias Row = PanelModel.Row
        static var failures = 0
        static let header = "Slack: conversation, 4 messages"
        static let second = "The text of 2 files goes too"
        static let footer = "⏎ insert"
        static let status = "Answering…"
        static let rows = [Row(label: "1", text: "Tuesday works", kind: .candidate),
                           Row(label: "2", text: "See you then", kind: .candidate)]

        static func expect(_ condition: Bool, _ message: String) {
            if !condition { failures += 1; print("FAIL: " + message) }
        }

        static func panel(_ header: [String]) -> PanelModel {
            PanelModel(rows: rows, highlighted: 1, status: .loading(status), header: header, footer: footer)
        }

        static func show(_ model: PanelModel, in view: CandidateView) -> [NSAccessibilityElement] {
            view.model = model
            view.frame = NSRect(origin: .zero, size: view.contentSize)
            let children = view.accessibilityChildren() ?? []
            let elements = children.compactMap { $0 as? NSAccessibilityElement }
            expect(elements.count == children.count, "every child is an accessibility element")
            return elements
        }

        static func labels(_ elements: [NSAccessibilityElement]) -> [String] {
            elements.map { $0.accessibilityLabel() ?? "" }
        }

        static func expectRows(_ elements: [NSAccessibilityElement], of model: PanelModel) {
            let shown = elements.filter { $0.accessibilityRole() == .row }
            expect(labels(shown) == model.rows.map { PanelAccessibility.label($0) }, "rows as before: \(labels(shown))")
            expect(shown.map { $0.isAccessibilitySelected() } == model.rows.indices.map { $0 == model.highlighted },
                   "only the highlighted row is selected")
        }

        static func expectHeader(_ elements: [NSAccessibilityElement], lines: [String]) {
            let all = labels(elements)
            for line in lines {
                let times = all.reduce(0) { $0 + $1.components(separatedBy: line).count - 1 }
                expect(times == 1, "\"\(line)\" is in the tree once, not \(times) times: \(all)")
            }
            guard let place = all.firstIndex(where: { label in lines.allSatisfy { label.contains($0) } }) else {
                expect(false, "one child holds every header line: \(all)")
                return
            }
            let element = elements[place]
            expect(element.accessibilityRole() == .staticText, "the header is static text")
            let found = lines.compactMap { all[place].range(of: $0)?.lowerBound }
            expect(found == found.sorted(), "header lines in their drawn order: \(all[place])")
            let frame = element.accessibilityFrameInParentSpace()
            expect(frame.width > 0 && frame.height > 0, "the header's frame is not empty: \(frame)")
            guard let first = elements.firstIndex(where: { $0.accessibilityRole() == .row }) else {
                expect(false, "there are rows")
                return
            }
            expect(place < first, "the header is read before the rows: \(all)")
            let row = elements[first].accessibilityFrameInParentSpace()
            expect(frame.minY >= row.maxY, "the header lies above the first row: \(frame), row \(row)")
            for text in [status, "insert"] {
                if let later = all.firstIndex(where: { $0.contains(text) }) { expect(place < later, "the header is read before \(text)") }
            }
        }

        static func order() {
            let model = panel([header])
            let elements = show(model, in: CandidateView())
            expectHeader(elements, lines: [header])
            expectRows(elements, of: model)
            expect(elements.count == rows.count + 3, "header, rows, status and footer: \(labels(elements))")
        }

        static func lines() {
            expectHeader(show(panel([header, second]), in: CandidateView()), lines: [header, second])
        }

        static func none() {
            let model = panel([])
            let elements = show(model, in: CandidateView())
            expectRows(elements, of: model)
            expect(labels(elements) == rows.map { PanelAccessibility.label($0) } + [status, model.spokenFooter],
                   "only rows, status and footer: \(labels(elements))")
        }

        static func follows() {
            let view = CandidateView()
            let reading = "Reading…"
            expectHeader(show(panel([reading]), in: view), lines: [reading])
            let ready = show(panel([header]), in: view)
            expectHeader(ready, lines: [header])
            expect(!labels(ready).contains { $0.contains(reading) }, "the old header is gone: \(labels(ready))")
            let gone = show(panel([]), in: view)
            expect(!labels(gone).contains { $0.contains(header) }, "no header, no header text: \(labels(gone))")
            expect(gone.count == rows.count + 2, "no extra child once the header is gone: \(labels(gone))")
        }

        static func chat() {
            CandidateView.chatLook = ChatPanelLook()
            let asked = Row(label: "", text: "Q: reply to Mike", kind: .translation, pickable: false,
                            chatLine: .question(badge: "You", prefix: "Q: ", round: nil))
            let answered = Row(label: "1", text: "A: Tuesday works.", kind: .translation,
                               chatLine: .answer(badge: "AI", prefix: "A: "))
            var model = PanelModel(rows: [asked, answered], input: PanelModel.Input(text: "", caret: 0), header: [header, second],
                                   footer: footer, transcript: true)
            let button = PanelModel.Chat.ContinueButton(label: "↗ Continue in Claude", accessibilityLabel: "Continue in Claude",
                                                        hint: "Claude")
            model.chat = PanelModel.Chat(title: "Claude · Round 1", current: 0, inserts: 1, placeholder: "Ask a follow-up…",
                                         continueButton: button)
            let elements = show(model, in: CandidateView())
            expectHeader(elements, lines: [header, second])
            expectRows(elements, of: model)
            let buttons = elements.filter { $0.accessibilityRole() == .button }
            expect(labels(buttons) == [button.accessibilityLabel], "the continue button stays: \(labels(buttons))")
        }
    }

    @main struct Main {
        @MainActor static func main() {
            _ = NSApplication.shared
            let scenario = CommandLine.arguments.dropFirst().first ?? ""
            switch scenario {
            case "order": Check.order()
            case "lines": Check.lines()
            case "none": Check.none()
            case "follows": Check.follows()
            case "chat": Check.chat()
            default: Check.expect(false, "unknown scenario")
            }
            if Check.failures == 0 { print("HEADER PASS \(scenario)") } else { exit(1) }
        }
    }
    """#
}
