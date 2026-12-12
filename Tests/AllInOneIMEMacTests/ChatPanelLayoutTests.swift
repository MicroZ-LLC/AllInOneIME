import AllInOneIMETestSupport
import Foundation
import Testing

/// An `@question` conversation drawn as a chat on the Mac's panel (0.7.8: `PanelModel.chat`, `ChatPanelLook`): the panel
/// as tall as the current round, the earlier rounds above it out of view (the rows moved up by them), the line of input
/// under the rows and above the footer, an earlier row highlighted brought into view, the wheel moving them and typing
/// bringing the current round back; a very long round no taller than the panel gets. The panel's sources and the chat's
/// are compiled with the core into a small program, as CandidatePanelLayoutTests does (offscreen windows only). With
/// ALLINONEIME_RENDER_CHAT set to a folder, it also writes the panel as PNGs there, light and dark, to look at:
///
///     swift build --build-tests && ALLINONEIME_RENDER_CHAT=/tmp/chat swift test --skip-build --filter ChatPanelLayoutTests
@Suite(.serialized)
struct ChatPanelLayoutTests {
    @Test func theChatIsSizedToItsCurrentRoundWithTheEarlierOnesAbove() throws {
        try Self.run("sizes")
    }

    /// Review of 0.7.8: a long conversation (40 rounds) draws only the rows in view, and lays its rows out again (a key
    /// typed on the line, a piece of an answer) from their sizes measured once.
    @Test func onlyTheRowsInViewAreDrawnTheirSizesMeasuredOnce() throws {
        try Self.run("drawn")
    }

    /// Review of 0.7.8: every row a digit picks shows its digit: an answer's (each round's, while the latest offered no
    /// versions) on a keycap in its badge's place, as a version's; one no digit picks keeps its badge.
    @Test func everyRowADigitPicksShowsItsDigit() throws {
        try Self.run("digits")
    }

    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run(_ scenario: String) throws {
        let render = ProcessInfo.processInfo.environment["ALLINONEIME_RENDER_CHAT"] ?? ""
        let result = try PinyinLineRender.command(try compiled.get(), [render, scenario], timeout: 60)
        #expect(result.status == 0 && result.output.contains("CHAT PASS \(scenario)"), "\(result.output)")
        print(result.output)
    }

    static func compile() throws -> URL {
        let repository = PinyinLineRender.repository
        let scratch = TestScratch.temporary("chat-panel-layout-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("Main.swift")
        try program.write(to: main, atomically: true, encoding: .utf8)
        let sources = ["CandidatePanel.swift", "CandidatePanel+Chat.swift", "CandidatePanel+ChatSelection.swift", "CommandIcons.swift",
                       "LiveSettings.swift"]
            .map { repository.appendingPathComponent("Sources/AllInOneIME/" + $0).path }
        let executable = scratch.appendingPathComponent("chat")
        let swiftc = try SourceCompiler.compile(repository: repository, sources: sources + [main.path], executable: executable,
                                                parseAsLibrary: true, timeout: 300)
        try #require(swiftc.status == 0, "\(swiftc.output)")
        return executable
    }

    static let program = #"""
    import AllInOneIMECore
    import AppKit
    import Foundation

    /// The rows drawn (`CandidateChatLook.drawRow`), in order, since last emptied.
    @MainActor enum Drawn { static var rows: [Int] = [] }

    /// The chat's own look, the rows it draws recorded (`Drawn`).
    struct RecordingLook: CandidateChatLook {
        let base = ChatPanelLook()
        var labelColumn: CGFloat { base.labelColumn }
        func header(_ view: CandidateView, _ chat: PanelModel.Chat) -> NSAttributedString { base.header(view, chat) }
        func layoutRow(_ view: CandidateView, _ row: PanelModel.Row, top: CGFloat, inset: CGFloat) -> (layout: CandidateView.RowLayout, width: CGFloat) {
            base.layoutRow(view, row, top: top, inset: inset)
        }
        func layoutInput(_ view: CandidateView, top: CGFloat, inset: CGFloat) -> (bottom: CGFloat, width: CGFloat)? {
            base.layoutInput(view, top: top, inset: inset)
        }
        func fit(_ view: CandidateView, height: CGFloat, rowsTop: CGFloat, rowsBottom: CGFloat, width: CGFloat) {
            base.fit(view, height: height, rowsTop: rowsTop, rowsBottom: rowsBottom, width: width)
        }
        func drawRow(_ view: CandidateView, _ row: PanelModel.Row, index: Int, layout: CandidateView.RowLayout, dark: Bool) {
            Drawn.rows.append(index)
            base.drawRow(view, row, index: index, layout: layout, dark: dark)
        }
        func drawField(_ view: CandidateView, dark: Bool) { base.drawField(view, dark: dark) }
        func beginFade(_ view: CandidateView) -> Bool { base.beginFade(view) }
        func endFade(_ view: CandidateView, _ begun: Bool) { base.endFade(view, begun) }
        func drawMarks(_ view: CandidateView, dark: Bool) { base.drawMarks(view, dark: dark) }
        func mouse(_ view: CandidateView, _ event: NSEvent) -> Bool { base.mouse(view, event) }
    }

    @main struct ChatMain {
        typealias Row = PanelModel.Row
        @MainActor static var failures = 0

        @MainActor static func expect(_ condition: Bool, _ message: String) {
            if !condition {
                failures += 1
                print("FAIL: \(message)")
            }
        }

        /// A round as the presenter makes it: "You" and the question (under the round's name with more than one round),
        /// "AI" and the answer, the versions: the latest round's numbered, an earlier one's on one line.
        static func round(_ number: Int, of count: Int, versions: [String], answer: String) -> [Row] {
            let latest = number == count, kind: Row.Kind = latest ? .translation : .original
            let asked = PanelModel.ChatLine.question(badge: "You", prefix: "Q: ", round: count > 1 ? "Round \(number)" : nil)
            var rows = [Row(label: "", text: "Q: reply to Mike, Tuesday works, more formal", kind: kind, pickable: false, chatLine: asked)]
            rows.append(Row(label: "", text: "A: " + answer, kind: kind, pickable: false, chatLine: .answer(badge: "AI", prefix: "A: ")))
            for (place, version) in versions.enumerated() {
                rows.append(Row(label: latest ? "\(place + 1)" : "", text: version, kind: kind, chatLine: .version, compact: !latest))
            }
            return rows
        }

        static func chat(rounds count: Int, highlighted: Int? = nil, typed: String = "", long: Bool = false) -> PanelModel {
            let versions = ["Hi Mike, thank you for reaching out. Next Tuesday works well for me. Please let me know what time suits you best.",
                            "Dear Mike, I am writing to confirm that I am available next Tuesday. I look forward to our meeting.",
                            "Hi Mike, next Tuesday is fine on my end. I would be glad to meet then. Kindly send over a time."]
            var rows: [Row] = [], current = 0
            for number in 1...count {
                if number == count { current = rows.count }
                let answer = long && number == count ? String(repeating: "A very long answer, line after line. ", count: 160)
                    : "Here are three versions, from friendly to formal:"
                rows += round(number, of: count, versions: versions, answer: answer)
            }
            let inserts = highlighted ?? rows.firstIndex { $0.label == "1" }
            var model = PanelModel(rows: rows, highlighted: highlighted, input: PanelModel.Input(text: typed, caret: typed.count),
                                   footer: "⏎ send · ⇧⏎ insert · 1–3 pick · Esc close", detail: "1.2s", transcript: true)
            model.chat = PanelModel.Chat(title: "Claude · Round \(count)", current: current, earlier: count > 1 ? "↑ Round \(count - 1)" : nil,
                                         inserts: inserts, insertKey: "⇧⏎", placeholder: "Continue…")
            return model
        }

        /// A conversation of `count` rounds without versions, each answer picked by its round's number (the latest's
        /// `latestLabel`, "" while it comes in), as the presenter makes it.
        static func answers(rounds count: Int, latestLabel: String? = nil) -> PanelModel {
            var rows: [Row] = []
            for number in 1...count {
                let kind: Row.Kind = number == count ? .translation : .original
                let asked = PanelModel.ChatLine.question(badge: "You", prefix: "Q: ", round: count > 1 ? "Round \(number)" : nil)
                rows.append(Row(label: "", text: "Q: question \(number)", kind: kind, pickable: false, chatLine: asked))
                rows.append(Row(label: number == count ? latestLabel ?? "\(number)" : "\(number)", text: "A: answer \(number)", kind: kind,
                                chatLine: .answer(badge: "AI", prefix: "A: ")))
            }
            var model = PanelModel(rows: rows, input: PanelModel.Input(text: "", caret: 0), footer: "⏎ send · ⇧⏎ insert · 1–\(count) pick · Esc close",
                                   transcript: true)
            model.chat = PanelModel.Chat(title: "Claude · Round \(count)", current: rows.count - 2, inserts: rows.count - 1, placeholder: "Continue…")
            return model
        }

        @MainActor static func main() {
            _ = NSApplication.shared
            NSApp.setActivationPolicy(.accessory)
            CandidateView.chatLook = RecordingLook()
            let arguments = Array(CommandLine.arguments.dropFirst())
            let output = arguments.first.flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
            let scenario = arguments.count > 1 ? arguments[1] : "sizes"
            switch scenario {
            case "drawn": drawn()
            case "digits": digits()
            default: sizes(output)
            }
            print(failures == 0 ? "CHAT PASS \(scenario)" : "CHAT FAIL: \(failures)")
            exit(failures == 0 ? 0 : 1)
        }

        /// 40 rounds: only the rows in view are drawn; laid out again (a key typed), from the sizes kept.
        @MainActor static func drawn() {
            let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let anchor = NSRect(x: screen.midX - 200, y: screen.maxY - 120, width: 1, height: 20)
            let panel = CandidatePanel()
            let view = panel.view
            panel.show(chat(rounds: 40), anchor: anchor)
            Drawn.rows = []
            if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) { view.cacheDisplay(in: view.bounds, to: rep) }
            let clip = view.rowsClip ?? .zero
            let inView = view.model.rows.indices.filter { view.rowFrame($0)?.intersects(clip) ?? false }
            expect(clip.height > 0 && !Drawn.rows.isEmpty && Set(Drawn.rows) == Set(inView),
                   "only the rows in view drawn: \(Drawn.rows) of \(view.model.rows.count), in view \(inView)")
            // The current round's answer: its size kept; laid out again with a key typed, from that size.
            let index = (view.model.chat?.current ?? 0) + 1
            let row = view.model.rows[index]
            let key = CandidateView.ChatMeasure(text: row.said, comment: row.comment, complete: row.isComplete, compact: row.compact,
                                                heavy: row.pickable)
            expect(CandidateView.chatMeasured[key] != nil, "the answer's size kept")
            CandidateView.chatMeasured[key] = NSSize(width: 50, height: 333)
            panel.show(chat(rounds: 40, typed: "x"), anchor: anchor)
            expect((view.rowFrame(index)?.height ?? 0) > 333, "laid out again from the size kept: \(String(describing: view.rowFrame(index)))")
            CandidateView.chatMeasured.removeAll()
            panel.hide()
        }

        /// The answers a digit picks show it on a keycap; one no digit picks (the latest coming in) its badge.
        @MainActor static func digits() {
            let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let anchor = NSRect(x: screen.midX - 200, y: screen.maxY - 120, width: 1, height: 20)
            let panel = CandidatePanel()
            let view = panel.view
            panel.show(answers(rounds: 3), anchor: anchor)
            let rows = view.model.rows
            expect(rows.map(CandidateView.chatMark) == [.badge("You"), .key("1"), .badge("You"), .key("2"), .badge("You"), .key("3")],
                   "\(rows.map(CandidateView.chatMark))")
            for index in [1, 3, 5] {
                let label = view.rowLayouts[index].labelFrame
                expect(label.width >= CandidateView.Metrics.keycapSize && label.height == CandidateView.Metrics.keycapSize,
                       "answer \(index): its digit on a keycap: \(label)")
            }
            panel.show(answers(rounds: 3, latestLabel: ""), anchor: anchor)
            expect(CandidateView.chatMark(view.model.rows[5]) == .badge("AI"), "an answer no digit picks: its badge")
            panel.hide()
        }

        /// The panel sized to the current round, the earlier ones above it.
        @MainActor static func sizes(_ output: URL?) {
            let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let anchor = NSRect(x: screen.midX - 200, y: screen.maxY - 120, width: 1, height: 20)
            let panel = CandidatePanel()
            let view = panel.view

            // One round: nothing above it, nothing scrolled; the line of input under the rows, above the footer.
            panel.show(chat(rounds: 1), anchor: anchor)
            let lastRow = view.rowFrame(view.model.rows.count - 1) ?? .zero
            expect(view.rowsShift == 0 && view.rowsClip == nil, "one round: nothing above it (\(view.rowsShift))")
            expect((view.inputFrame?.minY ?? 0) > lastRow.maxY && (view.inputFrame?.maxY ?? .infinity) < view.footerY,
                   "the line of input under the rows, above the footer: \(String(describing: view.inputFrame)), rows to \(lastRow.maxY), footer \(view.footerY)")
            let oneHeight = panel.frame.height
            render(view, "chat-round-1", to: output)

            // Three rounds: the panel as tall as the third (about as tall as round 1 alone, plus its start), the rows
            // moved up by the first two, the current round's start at the top of the rows.
            panel.show(chat(rounds: 3), anchor: anchor)
            let current = view.model.chat?.current ?? 0
            let start = view.rowFrame(current)?.minY ?? -1
            let peek = CandidateView.ChatMetrics.fadeHeight
            // (Under the fade where the panel has room for it: on a short screen the round alone fills it.)
            let below = start - (view.rowsClip?.minY ?? -100)
            expect(view.rowsShift > 0 && below > -0.5 && below < peek + 0.5,
                   "round 3 at the top of the rows, under the fade, rounds 1 and 2 above (shift \(view.rowsShift), start \(start), rows from \(view.rowsClip?.minY ?? -1))")
            expect(panel.frame.height < oneHeight + 60, "the panel sized to the current round: \(panel.frame.height) vs \(oneHeight) for one round")
            render(view, "chat-round-3", to: output)

            // An earlier round's version highlighted (↑ from version 1): brought into view.
            let earlier = view.model.rows.lastIndex { $0.compact } ?? 0
            panel.show(chat(rounds: 3, highlighted: earlier), anchor: anchor)
            let frame = view.rowFrame(earlier) ?? .zero, clip = view.rowsClip ?? .zero
            expect(frame.minY >= clip.minY + peek - 0.5 && frame.maxY <= clip.maxY + 0.5, "the earlier version highlighted is in view, under the fade: \(frame) in \(clip)")
            render(view, "chat-round-3-earlier", to: output)

            // The wheel moves them; typing brings the current round back.
            panel.show(chat(rounds: 3), anchor: anchor)
            let resting = view.rowsShift
            if let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 60, wheel2: 0, wheel3: 0)
                .flatMap(NSEvent.init(cgEvent:)) { view.scrollWheel(with: event) }
            let scrolled = view.rowsShift
            panel.show(chat(rounds: 3, typed: "shorter"), anchor: anchor)
            expect(scrolled < resting && view.rowsShift == resting, "scrolled up \(resting) → \(scrolled), typing brings it back: \(view.rowsShift)")

            // A very long current round: no taller than the panel gets, its end in view.
            panel.show(chat(rounds: 2, long: true), anchor: anchor)
            expect(view.maxHeight.map { panel.frame.height <= $0 + 1 } ?? false, "a long round: capped at \(view.maxHeight ?? 0): \(panel.frame.height)")
            let end = view.rowFrame(view.model.rows.count - 1) ?? .zero
            expect(end.maxY <= (view.rowsClip?.maxY ?? 0) + 0.5, "its end in view: \(end) in \(String(describing: view.rowsClip))")
            render(view, "chat-long", to: output)
            panel.hide()
        }

        /// The view as PNGs, light and dark, when a folder is given.
        @MainActor static func render(_ shown: CandidateView, _ name: String, to output: URL?) {
            guard let output else { return }
            try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            for (suffix, look) in [("light", NSAppearance.Name.aqua), ("dark", NSAppearance.Name.darkAqua)] {
                guard let appearance = NSAppearance(named: look) else { continue }
                let view = CandidateView()
                view.appearance = appearance
                view.screenHeight = shown.screenHeight
                view.model = shown.model
                view.frame = NSRect(origin: .zero, size: view.contentSize)
                appearance.performAsCurrentDrawingAppearance {
                    guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
                    view.cacheDisplay(in: view.bounds, to: rep)
                    let url = output.appendingPathComponent("\(name)-\(suffix).png")
                    if let png = rep.representation(using: .png, properties: [:]), (try? png.write(to: url)) != nil { print("RENDERED \(url.path)") }
                }
            }
        }
    }
    """#
}
