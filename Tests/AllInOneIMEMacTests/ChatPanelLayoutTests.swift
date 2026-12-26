import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct ChatPanelLayoutTests {
    @Test func theChatIsSizedToItsCurrentRoundWithTheEarlierOnesAbove() throws {
        try Self.run("sizes")
    }

    @Test func onlyTheRowsInViewAreDrawnTheirSizesMeasuredOnce() throws {
        try Self.run("drawn")
    }

    @Test func everyRowADigitPicksShowsItsDigit() throws {
        try Self.run("digits")
    }

    @Test func aDragLaysTheRowOutOnceAndRedrawsOnlyIt() throws {
        try Self.run("drag")
    }

    @Test func aDragEndsWithTheConversation() throws {
        try Self.run("gone")
    }

    @Test func aDragKeepsTheRowsWhereTheWheelPutThem() throws {
        try Self.run("keep")
    }

    @Test func theApplicationsOwnDispatchDragsAndClicksOnTheNeverKeyPanel() throws {
        try Self.run("routed")
    }

    @Test func theContinueButtonSitsAtTheTitlesEndAndClicksThrough() throws {
        try Self.run("continue")
    }

    @Test func theLightKnowsWhatFollowsTheCaret() throws {
        try Self.run("caret")
        try Self.run("suggestion")
    }

    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run(_ scenario: String, _ look: String = "light") throws {
        let render = ProcessInfo.processInfo.environment["ALLINONEIME_RENDER_CHAT"] ?? ""
        let result = try PinyinLineRender.command(try compiled.get(), [render, scenario, look], timeout: 60)
        #expect(result.status == 0 && result.output.contains("CHAT PASS \(scenario)"), "\(result.output)")
        print(result.output)
    }

    static func compile() throws -> URL {
        let repository = PinyinLineRender.repository
        let scratch = TestScratch.temporary("chat-panel-layout-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("Main.swift"), earlier = scratch.appendingPathComponent("EarlierRound.swift")
        try program.write(to: main, atomically: true, encoding: .utf8)
        try EarlierRoundChild.source.write(to: earlier, atomically: true, encoding: .utf8)
        let sources = ["CandidatePanel.swift", "CandidatePanel+Cells.swift", "CandidatePanel+Chat.swift", "CandidatePanel+ChatSelection.swift", "CommandIcons.swift",
                       "LiveSettings.swift", "CandidatePanel+ChatContinue.swift", "GhostLight.swift"]
            .map { repository.appendingPathComponent("Sources/AllInOneIME/" + $0).path }
        let executable = scratch.appendingPathComponent("chat")
        let swiftc = try SourceCompiler.compile(repository: repository, sources: sources + [main.path, earlier.path], executable: executable,
                                                parseAsLibrary: true, timeout: 300)
        try #require(swiftc.status == 0, "\(swiftc.output)")
        return executable
    }

    static let program = #"""
    import AllInOneIMECore
    import AppKit
    import Foundation
    import ObjectiveC

    /// The rows drawn (`CandidateChatLook.drawRow`), in order, since last emptied.
    @MainActor enum Drawn { static var rows: [Int] = [] }

    /// The parts of the panel's view marked to be drawn again (`setNeedsDisplay(_:)`, which `needsDisplay = true` goes
    /// through too), since last emptied: recorded by swapping NSView's method for one that notes them, in this program only.
    @MainActor enum Invalidated {
        static var rects: [NSRect] = []
        static func record() {
            let original = #selector(NSView.setNeedsDisplay(_:) as (NSView) -> (NSRect) -> Void)
            guard let from = class_getInstanceMethod(NSView.self, original),
                  let to = class_getInstanceMethod(NSView.self, #selector(NSView.recordedNeedsDisplay(_:))) else { return }
            method_exchangeImplementations(from, to)
        }
    }

    extension NSView {
        @objc func recordedNeedsDisplay(_ rect: NSRect) {
            if self is CandidateView { MainActor.assumeIsolated { Invalidated.rects.append(rect) } }
            recordedNeedsDisplay(rect)  // swapped: NSView's own
        }
    }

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
        func mouse(_ view: CandidateView, _ event: NSEvent?) -> Bool { base.mouse(view, event) }
    }

    extension CandidateView {
        static func inputLine(_ drawn: String) -> NSAttributedString {
            let parts = drawn.split(separator: "▏", maxSplits: 1, omittingEmptySubsequences: false)
            return inputLine(PanelModel.Input(text: parts.joined(), caret: parts.count > 1 ? parts[0].count : nil))
        }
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
                                   footer: "⏎ ask · ⇧⏎ insert · 1–3 pick · Esc close", detail: "1.2s", transcript: true)
            model.chat = PanelModel.Chat(title: "Claude · Round \(count)", current: current, earlier: count > 1 ? "↑ Round \(count - 1)" : nil,
                                         inserts: inserts, insertKey: "⇧⏎", placeholder: "Ask a follow-up…")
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
            var model = PanelModel(rows: rows, input: PanelModel.Input(text: "", caret: 0), footer: "⏎ ask · ⇧⏎ insert · 1–\(count) pick · Esc close",
                                   transcript: true)
            model.chat = PanelModel.Chat(title: "Claude · Round \(count)", current: rows.count - 2, inserts: rows.count - 1, placeholder: "Ask a follow-up…")
            return model
        }

        @MainActor static func main() {
            _ = NSApplication.shared
            NSApp.setActivationPolicy(.accessory)
            CandidateView.chatLook = RecordingLook()
            Invalidated.record()
            let arguments = Array(CommandLine.arguments.dropFirst())
            let output = arguments.first.flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
            let scenario = arguments.count > 1 ? arguments[1] : "sizes"
            switch scenario {
            case "drawn": drawn()
            case "digits": digits()
            case "drag": drag()
            case "gone": gone()
            case "keep": keep()
            case "caret": afterTheCaret()
            case "suggestion": suggestionLight()
            case "routed": routed()
            case "continue": continueButton(output)
            case "behind", "fade", "one", "top": earlierRound(scenario, arguments.last ?? "light")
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

        /// Where the panel goes: near the top of the main screen.
        @MainActor static var anchor: NSRect {
            let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            return NSRect(x: screen.midX - 200, y: screen.maxY - 120, width: 1, height: 20)
        }

        /// A mouse event of `type` at `point` (the view's), as AppKit makes one for the panel's window.
        @MainActor static func mouse(_ view: CandidateView, _ type: NSEvent.EventType, at point: NSPoint) -> NSEvent? {
            guard let window = view.window else { return nil }
            return NSEvent.mouseEvent(with: type, location: view.convert(point, to: nil), modifierFlags: [],
                                      timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                                      eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)
        }

        /// The event handed to the view itself.
        @MainActor static func press(_ view: CandidateView, _ type: NSEvent.EventType, at point: NSPoint) {
            guard let event = mouse(view, type, at: point) else { return expect(false, "no window for \(type)") }
            switch type {
            case .leftMouseDown: view.mouseDown(with: event)
            case .leftMouseDragged: view.mouseDragged(with: event)
            default: view.mouseUp(with: event)
            }
        }

        /// What the view tells of clicks and drags: the rows picked, the selections.
        @MainActor final class Told {
            var picked: [Int] = []
            var selected: [ChatTextSelection?] = []
        }

        @MainActor static func listen(_ view: CandidateView) -> Told {
            let told = Told()
            view.pointer.take(by: told, PanelPointer.Handlers(select: { told.picked.append($0) }, delete: nil, scroll: nil, chip: nil,
                                                              handoff: nil, text: { told.selected.append($0) }))
            return told
        }

        /// A point on the first line of row `index`'s text, `x` points into it, within the rows shown.
        @MainActor static func point(_ view: CandidateView, row index: Int, x: CGFloat) -> NSPoint {
            let frame = view.rowLayouts[index].textFrame, clip = view.rowsClip ?? view.bounds
            return NSPoint(x: frame.minX + x, y: max(frame.minY, clip.minY + 30) + 8)
        }

        /// A long answer dragged over: laid out once, only its row redrawn, the selection told once, nothing picked.
        @MainActor static func drag() {
            let panel = CandidatePanel()
            let view = panel.view, told = listen(view)
            panel.show(chat(rounds: 2, long: true), anchor: anchor)
            let index = (view.model.chat?.current ?? 0) + 1
            let start = point(view, row: index, x: 4)
            expect(view.rowLayouts[index].frame.contains(start) && (view.rowsClip?.contains(start) ?? true), "the press on the long answer")
            CandidateView.chatLayoutsMade = 0
            press(view, .leftMouseDown, at: start)
            for step in 1...30 { press(view, .leftMouseDragged, at: NSPoint(x: start.x + CGFloat(step) * 6, y: start.y)) }
            expect(CandidateView.chatLayoutsMade <= 1, "laid out once for the press, not on each move: \(CandidateView.chatLayoutsMade)")
            expect(told.selected.isEmpty, "nothing told while dragging: \(told.selected)")
            // A move: only the row marked to be drawn again (an offscreen window isn't drawn as the screen's are: what a
            // display of that part draws, `drawsRow`, can't be seen here).
            let row = view.rowLayouts[index].frame
            Invalidated.rects = []
            press(view, .leftMouseDragged, at: NSPoint(x: start.x + 200, y: start.y))
            expect(!Invalidated.rects.isEmpty && Invalidated.rects.allSatisfy { row.insetBy(dx: -0.5, dy: -0.5).contains($0) },
                   "only the row \(row) drawn again: \(Invalidated.rects)")
            press(view, .leftMouseUp, at: NSPoint(x: start.x + 200, y: start.y))
            let selected = told.selected.first ?? nil
            expect(told.selected.count == 1 && selected?.row == index && selected?.text.isEmpty == false,
                   "told once, as the button goes up: \(told.selected)")
            expect(told.picked.isEmpty, "a drag picks nothing: \(told.picked)")
            panel.hide()
        }

        /// The conversation gone mid-drag (a plain panel in its place, or hidden): the drag goes with it.
        @MainActor static func gone() {
            let panel = CandidatePanel()
            let view = panel.view
            panel.show(chat(rounds: 1), anchor: anchor)
            press(view, .leftMouseDown, at: point(view, row: 1, x: 2))
            press(view, .leftMouseDragged, at: point(view, row: 1, x: 80))
            expect(view.chatSelectionRange(1) != nil, "dragging: drawn selected")
            panel.show(PanelModel(rows: [Row(label: "", text: "Couldn't answer", kind: .original, pickable: false)], footer: "Esc close"),
                       anchor: anchor)
            expect(CandidateView.chatPress == nil, "the drag ends with the conversation")
            panel.show(chat(rounds: 1), anchor: anchor)
            expect(view.chatSelectionRange(1) == nil, "the next conversation: nothing drawn selected")
            press(view, .leftMouseDown, at: point(view, row: 1, x: 2))
            press(view, .leftMouseDragged, at: point(view, row: 1, x: 80))
            panel.hide()
            expect(CandidateView.chatPress == nil, "the drag ends as the panel hides")
            panel.show(chat(rounds: 1), anchor: anchor)
            expect(view.chatSelectionRange(1) == nil, "shown again: nothing drawn selected")
            panel.hide()
        }

        /// Scrolled up with the wheel, the line's selection taken away by a drag's selection: the rows stay.
        @MainActor static func keep() {
            let panel = CandidatePanel()
            let view = panel.view
            var model = chat(rounds: 3, typed: "shorter")
            model.input?.selection = 0..<7
            panel.show(model, anchor: anchor)
            let resting = view.rowsShift
            let wheel = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 60, wheel2: 0, wheel3: 0)
            wheel?.flags = []
            if let event = wheel.flatMap(NSEvent.init(cgEvent:)) { view.scrollWheel(with: event) }
            let scrolled = view.rowsShift
            model.input?.selection = nil
            model.chat?.selection = ChatTextSelection(row: 1, range: 0..<4, text: "Here")
            panel.show(model, anchor: anchor)
            expect(scrolled < resting && view.rowsShift == scrolled, "scrolled up \(resting) → \(scrolled), stays after the drag: \(view.rowsShift)")
            panel.hide()
        }

        @MainActor static func suggestionLight() {
            var allowed = true
            let light = GhostLight(isAllowed: { allowed }), caret = NSRect(x: -4000, y: -4000, width: 0, height: 17)
            let overlay = NSPanel(contentRect: caret, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
            light.show(caret: caret, around: NSRect(x: -4000, y: -4000, width: 120, height: 17), field: nil, typed: "tomorrow", below: overlay)
            expect(light.shows, "the light beside a suggestion")
            allowed = false
            light.followDisplayOptions()
            expect(!light.shows, "no light once Increase Contrast is on")
            allowed = true
            light.followDisplayOptions()
            expect(light.shows, "the light is back beside the same suggestion once it is off")
            light.hide()
            light.followDisplayOptions()
            expect(!light.shows, "no light after the suggestion is gone")
        }

        @MainActor static func afterTheCaret() {
            var waiting = chat(rounds: 1), among = chat(rounds: 1, typed: "shorter")
            waiting.status = .loading("…")
            among.input?.caret = 2
            expect(chat(rounds: 1).afterCaret == .hint, "the placeholder follows the caret")
            expect(waiting.hint == nil && waiting.afterCaret == .nothing, "no placeholder while the answer is awaited, so the light is at its longest")
            expect(chat(rounds: 1, typed: "x").afterCaret == .nothing, "nothing follows the typed text")
            expect(among.afterCaret == .text, "the rest of the text follows the caret")
            let word = Row(label: "1", text: "hello", kind: .candidate)
            var command = word
            command.icon = IconToken(.improve, color: .purple)
            expect(PanelModel(rows: [word]).isPicking && !PanelModel(rows: [command]).isPicking, "words one under the other are picked, commands aren't")
            var calculated = PanelModel(rows: [word])
            calculated.showsSettings = true
            expect(!calculated.isPicking, "a result in the @ list isn't a word to pick")
            let bare = CandidateView.inputLine("ab").size().width, end = CandidateView.inputLine("ab▏").size().width, inside = CandidateView.inputLine("a▏b").size().width
            expect(abs(end - bare - CandidateView.Metrics.caretRoom) < 0.5 && abs(inside - bare - CandidateView.Metrics.caretRoom) < 0.5, "the caret takes its room and no more: \(bare) \(end) \(inside)")
            let gap = CandidateView.inputLine("ab▏").attribute(.kern, at: 1, effectiveRange: nil) as? CGFloat
            expect((gap ?? 0) > 1, "room between the last letter and the caret, with the light or without it: \(String(describing: gap))")
            let typedMark = CandidateView.inputLine(PanelModel.Input(prompt: "é › ", text: "a▏b", caret: 3), drawsCaret: false)
            let clear = (0..<typedMark.length).filter { typedMark.attribute(.foregroundColor, at: $0, effectiveRange: nil) as? NSColor == .clear }
            expect(clear == [typedMark.length - 1], "the caret is where the typing goes on, not at a ▏ in the text: \(clear) in \(typedMark.string)")
            let panel = CandidatePanel()
            panel.show(chat(rounds: 1, typed: "a▏b"), anchor: anchor)
            let afterMark = panel.view.caretFrame?.minX ?? 0
            panel.show(chat(rounds: 1, typed: "a"), anchor: anchor)
            expect(afterMark > (panel.view.caretFrame?.minX ?? 0) + 5, "the light is after the b")
            panel.show(chat(rounds: 1, typed: "x"), anchor: anchor)
            expect(panel.view.showsLight == CandidateView.seesThrough, "the light only on glass: \(panel.view.showsLight)")
            let drawn = panel.view.inputString().flatMap { $0.attribute(.foregroundColor, at: $0.length - 1, effectiveRange: nil) as? NSColor }
            expect((drawn == .clear) == panel.view.showsLight, "one caret: the light's, or the one drawn")
            panel.hide()
            expect(!panel.view.showsLight, "no light once the panel is hidden")
        }

        /// Through `NSApp.sendEvent`, as AppKit hands on what the window server sends: a drag over version 1 selects, picks
        /// nothing; a click on version 2 picks it; the panel never key.
        @MainActor static func routed() {
            let panel = CandidatePanel()
            let view = panel.view, told = listen(view)
            panel.show(chat(rounds: 1), anchor: anchor)
            guard let first = view.model.rows.firstIndex(where: { $0.label == "1" }), let second = view.model.rows.firstIndex(where: { $0.label == "2" })
            else { return expect(false, "the versions are on the panel") }
            func send(_ type: NSEvent.EventType, _ point: NSPoint) {
                guard let event = mouse(view, type, at: point) else { return expect(false, "no window for \(type)") }
                NSApp.sendEvent(event)
            }
            let start = point(view, row: first, x: 2)
            send(.leftMouseDown, start)
            for step in 1...4 { send(.leftMouseDragged, NSPoint(x: start.x + CGFloat(step) * 20, y: start.y)) }
            send(.leftMouseUp, NSPoint(x: start.x + 80, y: start.y))
            let selected = told.selected.last ?? nil
            expect(selected?.row == first && selected?.text.isEmpty == false && told.picked.isEmpty,
                   "a drag selects part of version 1 and picks nothing: \(told.selected), picked \(told.picked)")
            let click = point(view, row: second, x: 10)
            send(.leftMouseDown, click)
            send(.leftMouseUp, click)
            expect(told.picked == [second], "a click on version 2 picks it: \(told.picked)")
            expect(!panel.isKeyWindow && NSApp.keyWindow !== panel, "the panel never key")
            panel.hide()
        }

        /// A conversation of `count` rounds as the presenter makes it in Chinese (`chinese`) or English, its title `title`,
        /// its button `button` (the presenter's `PanelPresenter.continueButton`).
        static func continuing(_ title: String, chinese: Bool, rounds count: Int, button: PanelModel.Chat.ContinueButton?) -> PanelModel {
            let (you, asked, said) = chinese ? ("你", "问：", "答：") : ("You", "Q: ", "A: ")
            let question = chinese ? "下周二的会改到几点比较好？" : "What time works best for next Tuesday's meeting?"
            let answer = chinese ? "下午两点到四点之间最合适：上午大家多在处理邮件，傍晚又容易被别的事打断。"
                : "Between 2 and 4 pm: mornings go to email, and late afternoon gets interrupted."
            var rows: [Row] = []
            for number in 1...count {
                let kind: Row.Kind = number == count ? .translation : .original
                let round = count > 1 ? (chinese ? "第 \(number) 轮" : "Round \(number)") : nil
                rows.append(Row(label: "", text: asked + question, kind: kind, pickable: false,
                                chatLine: .question(badge: you, prefix: asked, round: round)))
                rows.append(Row(label: "\(number)", text: said + answer, kind: kind, chatLine: .answer(badge: "AI", prefix: said)))
            }
            let footer = chinese ? "⏎ 追问 · ⇧⏎ 上屏 · 1–\(count) 选 · Esc 关闭" : "⏎ ask · ⇧⏎ insert · 1–\(count) pick · Esc close"
            var model = PanelModel(rows: rows, input: PanelModel.Input(text: "", caret: 0), footer: footer, detail: "1.2s", transcript: true)
            model.chat = PanelModel.Chat(title: title, current: rows.count - 2, earlier: nil, inserts: rows.count - 1,
                                         placeholder: chinese ? "接着问…" : "Ask a follow-up…", continueButton: button)
            return model
        }

        /// The button: where it is, a click, VoiceOver's button, the tooltip; none without one. Rendered.
        @MainActor static func continueButton(_ output: URL?) {
            final class Told {
                var handoff: [Int] = []
                var picked: [Int] = []
            }
            let panel = CandidatePanel()
            let view = panel.view, told = Told()
            view.pointer.take(by: told, PanelPointer.Handlers(select: { told.picked.append($0) }, delete: nil, scroll: nil, chip: nil,
                                                              handoff: { told.handoff.append($0) }))
            let session = { (chinese: Bool) in
                PanelModel.Chat.ContinueButton(label: chinese ? "↗ 在 Claude 中继续" : "↗ Continue in Claude",
                                               accessibilityLabel: chinese ? "在 Claude 中继续" : "Continue in Claude",
                                               hint: chinese ? "Claude Code（接着这个会话） · ⌘⏎ 看所有可以接着聊的地方"
                                                   : "Claude Code (this session) · ⌘⏎ for every place to continue")
            }
            // A Claude model's answer goes on in Claude Code (owner 2026-12-15: the model's maker's CLI).
            let provider = { (chinese: Bool) in
                PanelModel.Chat.ContinueButton(label: chinese ? "↗ 在 Claude Code 中继续" : "↗ Continue in Claude Code",
                                               accessibilityLabel: chinese ? "在 Claude Code 中继续" : "Continue in Claude Code",
                                               hint: chinese ? "Claude Code · ⌘⏎ 看所有可以接着聊的地方" : "Claude Code · ⌘⏎ for every place to continue")
            }
            let cases: [(String, PanelModel)] = [
                ("continue-session-zh", continuing("Claude · 第 2 轮", chinese: true, rounds: 2, button: session(true))),
                ("continue-session-en", continuing("Claude · Round 2", chinese: false, rounds: 2, button: session(false))),
                ("continue-provider-zh", continuing("Claude Haiku 4.5", chinese: true, rounds: 1, button: provider(true))),
                ("continue-provider-en", continuing("Claude Haiku 4.5", chinese: false, rounds: 1, button: provider(false))),
            ]
            for (name, model) in cases {
                panel.show(model, anchor: anchor)
                guard let chat = model.chat, let button = chat.continueButton, let frame = view.continueFrame(),
                      let header = view.headerFrame else { return expect(false, "\(name): no button laid out") }
                let line = ceil(CandidateView.Fonts.action.ascender - CandidateView.Fonts.action.descender + CandidateView.Fonts.action.leading)
                var bare = chat
                bare.continueButton = nil
                let title = view.chatHeader(bare).size().width
                expect(frame.maxX <= view.bounds.width - CandidateView.Metrics.padding + 0.5 && frame.minX >= header.minX + title + 8,
                       "\(name): at the right end, clear of the title (\(title) wide from \(header.minX)): \(frame) in \(view.bounds)")
                expect(abs(frame.midY - (header.minY + line / 2)) <= 1.5, "\(name): on the title's line: \(frame) vs \(header)")
                // A click through the application, as the window server's: the button's, no row picked, the panel not key.
                (told.handoff, told.picked) = ([], [])
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    guard let event = mouse(view, type, at: NSPoint(x: frame.midX, y: frame.midY)) else { return expect(false, "no window") }
                    NSApp.sendEvent(event)
                }
                expect(told.handoff == [0] && told.picked.isEmpty, "\(name): a click goes on (handoff 0), picks nothing: \(told.handoff), \(told.picked)")
                expect(!panel.isKeyWindow && NSApp.keyWindow !== panel, "\(name): the panel never key")
                // VoiceOver: a button first, its label without the arrow, the hint as its help; pressing it does the same.
                let element = view.accessibilityChildren()?.first as? NSAccessibilityElement
                expect(element?.accessibilityRole() == .button && element?.accessibilityLabel() == button.accessibilityLabel
                       && element?.accessibilityHelp() == button.hint, "\(name): VoiceOver's button: \(String(describing: element))")
                told.handoff = []
                expect(element?.accessibilityPerformPress() == true && told.handoff == [0], "\(name): pressed: \(told.handoff)")
                expect(view.view(view, stringForToolTip: 0, point: NSPoint(x: frame.midX, y: frame.midY), userData: nil) == button.hint,
                       "\(name): the tooltip is the hint")
                render(view, name, to: output)
            }
            // None: nothing there, a click there picks nothing, no button for VoiceOver.
            panel.show(continuing("Claude · Round 2", chinese: false, rounds: 2, button: nil), anchor: anchor)
            expect(view.continueFrame() == nil, "no button")
            (told.handoff, told.picked) = ([], [])
            let corner = NSPoint(x: view.bounds.width - 30, y: (view.headerFrame?.minY ?? 0) + 6)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let event = mouse(view, type, at: corner) { NSApp.sendEvent(event) }
            }
            expect(told.handoff.isEmpty, "without a button the title's end does nothing: \(told.handoff)")
            let first = view.accessibilityChildren()?.first as? NSAccessibilityElement
            expect(first?.accessibilityRole() != .button, "no button for VoiceOver")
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
            let wheel = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 60, wheel2: 0, wheel3: 0)
            wheel?.flags = []
            if let event = wheel.flatMap(NSEvent.init(cgEvent:)) { view.scrollWheel(with: event) }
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
