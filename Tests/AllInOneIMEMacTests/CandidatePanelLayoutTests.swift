import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct CandidatePanelLayoutTests {
    @Test func belowTheCaretThePinyinCandidatesAreOnTopAndTheRowsUnderThem() throws {
        try LayoutChild.run("below")
    }

    @Test func aboveTheCaretThePinyinCandidatesAreOnTopAndTheRowsUnderThemToo() throws {
        try LayoutChild.run("above")
    }

    @Test func aSelectionsHeaderStaysJustAboveTheRowsOnEitherSide() throws {
        try LayoutChild.run("selection")
    }

    @Test func whileTypingOnALineThePanelStaysOnItsSideOfTheCaret() throws {
        try LayoutChild.run("steady")
    }

    @Test func fromTheCommandsToTheWordsToPickThePanelGoesWhereNormalTypingShowsIt() throws {
        try LayoutChild.run("words")
    }

    @Test func whileItShowsThePanelOnlyWidensAndAfterHidingItIsAsWideAsItsRows() throws {
        try LayoutChild.run("width")
    }

    @Test func thePinyinCandidatesInARowKeepTheirPanelsWidthTheSameWay() throws {
        try LayoutChild.run("row")
    }

    @Test func aConversationStaysPutWhileItsNextQuestionsPinyinIsComposed() throws {
        try LayoutChild.run("conversation")
    }

    @Test func whereAConversationGoesOnIsKeysToClickAboveTheRows() throws {
        try LayoutChild.run("handoff")
    }

    @Test func aListOpenedInACommandStandsBesideItAndTheCommandStaysPut() throws {
        try LayoutChild.run("beside")
    }

    @Test func aFooterOfOnlyItsDetailStillShows() throws {
        try LayoutChild.run("detail")
    }

    @Test func aListTallerThanTheScreenScrollsItsRowsToTheHighlightedOne() throws {
        try LayoutChild.run("tall")
    }

    @Test func voiceOverSaysNothingOnceHiddenAndFollowsTheLayout() throws {
        try LayoutChild.run("accessibility")
    }

    @Test func voiceInputsSoundBarsMoveAsSpecifiedAndSitSharpOnTheStatusLine() throws {
        try LayoutChild.run("bars")
    }

    @Test func aClickOnTheLineOfInputPlacesTheCaret() throws {
        try LayoutChild.run("caret")
    }

    @Test func aClickOnAWrappedLineOfInputPlacesTheCaretOnTheLineClicked() throws {
        try LayoutChild.run("caretwrap")
    }
}

private enum LayoutChild {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run(_ scenario: String) throws {
        let result = try command(try compiled.get(), [scenario], timeout: 60)
        #expect(result.status == 0 && result.output.contains("LAYOUT PASS \(scenario)"), "\(result.output)")
    }

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("candidate-panel-layout-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("Main.swift")
        try program.write(to: main, atomically: true, encoding: .utf8)
        let sources = ["CandidatePanel.swift", "CandidatePanel+Cells.swift", "CandidatePanel+Chat.swift", "CandidatePanel+ChatSelection.swift", "CommandIcons.swift",
                       "LiveSettings.swift", "CandidatePanel+ChatContinue.swift"]
            .map { repository.appendingPathComponent("Sources/AllInOneIME/" + $0).path }
        let executable = scratch.appendingPathComponent("layout")
        let swiftc = try SourceCompiler.compile(repository: repository, sources: sources + [main.path],
            executable: executable,
            parseAsLibrary: true, timeout: 300)
        guard swiftc.status == 0 else { throw ChildError(swiftc.output) }
        return executable
    }

    struct ChildError: Error, CustomStringConvertible {
        var description: String
        init(_ description: String) { self.description = description }
    }

    static func command(_ executable: URL, _ arguments: [String], timeout: TimeInterval) throws -> (status: Int32, output: String) {
        let log = TestScratch.temporary("candidate-panel-layout-\(UUID().uuidString).log")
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
            throw ChildError("\(executable.lastPathComponent) timed out after \(Int(timeout))s")
        }
        try handle.synchronize()
        return (process.terminationStatus, (try? String(contentsOf: log, encoding: .utf8)) ?? "")
    }

    static let program = #"""
    import AllInOneIMECore
    import AppKit
    import Foundation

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
    }

    final class Pinyin: PinyinEngine {
        private(set) var rawInput = ""
        func processKey(_ keycode: Int32, mask: Int32) -> Bool {
            guard let letter = UInt8(exactly: keycode), (0x61...0x7A).contains(letter) else { return false }
            rawInput.append(Character(Unicode.Scalar(letter)))
            return true
        }
        func takeCommit() -> String? { nil }
        func snapshot() -> EngineSnapshot {
            guard !rawInput.isEmpty else { return EngineSnapshot() }
            return EngineSnapshot(isComposing: true, preedit: rawInput, cursor: rawInput.count, candidates: [EngineCandidate(label: "1", text: "你好")])
        }
        func selectCandidate(onPage index: Int) -> Bool { false }
        func commitComposition() -> String? { nil }
        func clearComposition() { rawInput = "" }
        func setAsciiMode(_ on: Bool) {}
    }

    @MainActor enum Layout {
        typealias Row = PanelModel.Row
        typealias Spans = [Int: ClosedRange<CGFloat>]

        /// One @'s rows for 你好 as the presenter makes them (no numbers, an icon each, the command dimmed on the right),
        /// seven of more (the list scrolls), while "nihao" is composed: its candidates on a line of their own.
        static var composing: PanelModel {
            func row(_ text: String, _ command: Command) -> Row {
                Row(label: "", text: text, comment: "@" + command.name, kind: .candidate, icon: IconToken.command(command))
            }
            return PanelModel(
                rows: [row("Ask AI", .question), row("Improve", .improve), row("Translate into English", .translate),
                       row("Reminder: tomorrow 3:00 PM 你好", .reminder), row("note", .note), row("open", .open),
                       row("Open Notes", .open)],
                highlighted: 0, candidates: "1 你好   2 拟好   3 你   4 泥   5 尼", footer: "Space picks a word · ⏎ do the highlighted row · ↑↓ choose",
                detail: "1–7 / 9")
        }

        /// The same once 你好 is picked: no line of candidates.
        static var picked: PanelModel {
            var model = composing
            model.candidates = nil
            model.footer = "⏎ do it · ↑↓ choose · Esc as typed"
            return model
        }

        static var screen: NSRect { NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900) }
        /// A caret's line high on the screen (room below it), and one near its bottom (none: the panel goes above).
        static var high: NSRect { NSRect(x: screen.midX, y: screen.maxY - 150, width: 1, height: 20) }
        static var low: NSRect { NSRect(x: screen.midX, y: screen.minY + 40, width: 1, height: 20) }
        static let gap: CGFloat = 4

        /// How far the candidates' line takes: its text and the space around it.
        static func room(_ line: NSRect) -> CGFloat { line.height + 2 * CandidateView.Metrics.rowInsetY }

        static func event(_ type: NSEvent.EventType, _ panel: CandidatePanel, at point: NSPoint) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: panel.view.convert(point, to: nil), modifierFlags: [], timestamp: 0,
                               windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }

        /// The row the pointer at `point` (the view's, from its top) highlights.
        static func hovered(_ panel: CandidatePanel, at point: NSPoint) -> Int? {
            panel.view.mouseMoved(with: event(.mouseMoved, panel, at: point))
            return panel.view.hovered
        }

        /// What a click at `point` picks.
        static func click(_ panel: CandidatePanel, at point: NSPoint) -> [Int] {
            var picked: [Int] = []
            panel.take(by: panel, .init(select: { picked.append($0) }, delete: nil, scroll: nil, chip: nil, handoff: nil))
            panel.view.mouseDown(with: event(.leftMouseDown, panel, at: point))
            return picked
        }

        /// Where each row is, from the top of the panel: what the pointer highlights, moved down it a point at a time.
        static func spans(_ panel: CandidatePanel) -> Spans {
            var rows: Spans = [:]
            let view = panel.view
            for y in stride(from: CGFloat(0.5), to: view.bounds.height, by: 1) {
                guard let row = hovered(panel, at: NSPoint(x: view.bounds.midX, y: y)) else { continue }
                rows[row] = rows[row].map { $0.lowerBound...y } ?? y...y
            }
            return rows
        }

        static func moved(_ rows: Spans, by distance: CGFloat) -> Spans {
            rows.mapValues { ($0.lowerBound + distance)...($0.upperBound + distance) }
        }

        static func expect(_ condition: Bool, _ message: @autoclosure () -> String) { Check.expect(condition, message()) }

        static func stands(_ panel: CandidatePanel, at anchor: NSRect, _ side: CandidatePanel.Side, _ what: String) {
            let view = panel.view, frame = panel.frame
            expect(view.side == side, "\(what): \(side) the caret, laid out for it (\(view.side))")
            expect(side == .above ? frame.minY >= anchor.maxY : frame.maxY <= anchor.minY, "\(what): \(side) the caret, not over it: \(frame) for \(anchor)")
            expect(panel.shows(view.model, anchor: anchor), "\(what): shown as it would be placed again")
        }

        /// The panel on `side` of the caret at `anchor`, not over it, its rows all there one under the other, and the
        /// candidates' line (if any) at the top, right under the text typed, on either side. The rows.
        @discardableResult
        static func placed(_ panel: CandidatePanel, at anchor: NSRect, _ side: CandidatePanel.Side, _ what: String) -> Spans {
            stands(panel, at: anchor, side, what)
            let view = panel.view
            let rows = spans(panel), count = view.model.rows.count
            expect(rows.keys.sorted() == Array(0..<count), "\(what): every row is under the pointer somewhere: \(rows.keys.sorted())")
            guard rows.count == count, count > 0 else { return rows }
            for index in 1..<count {
                expect(rows[index - 1]!.upperBound < rows[index]!.lowerBound, "\(what): row \(index - 1) above row \(index): \(rows)")
            }
            let first = rows[0]!, last = rows[count - 1]!
            let top = CandidateView.Metrics.padding + CandidateView.Metrics.rowInsetY + 0.5
            expect(view.footerY > last.upperBound && view.footerY < view.bounds.height, "\(what): the footer under the rows: \(view.footerY)")
            if let line = view.candidatesFrame {
                expect(line.minY <= top, "\(what): the candidates' line at the top: \(line)")
                expect(line.maxY < first.lowerBound, "\(what): the rows under the candidates' line: \(line), first row \(first)")
            } else if view.headerFrame == nil {
                expect(first.lowerBound <= CandidateView.Metrics.padding + 1, "\(what): the rows at the top: \(first)")
            }
            return rows
        }

        static func run(above: Bool) {
            let anchor = above ? low : high
            let side: CandidatePanel.Side = above ? .above : .below
            let panel = CandidatePanel()
            let view = panel.view
            let model = composing
            panel.show(model, anchor: anchor)
            let frame = panel.frame
            let rows = placed(panel, at: anchor, side, "pinyin composed")
            guard rows.count == model.rows.count, let line = view.candidatesFrame else {
                return expect(false, "the rows and the candidates' line are drawn")
            }

            // A click on a row picks that row; the pointer over the candidates highlights nothing, and a click there picks nothing.
            let x = view.bounds.midX
            for (index, row) in rows {
                expect(click(panel, at: NSPoint(x: x, y: (row.lowerBound + row.upperBound) / 2)) == [index], "a click on row \(index) picks it")
            }
            expect(hovered(panel, at: NSPoint(x: x, y: line.midY)) == nil, "the pointer over the candidates highlights no row")
            expect(click(panel, at: NSPoint(x: x, y: line.midY)).isEmpty, "a click on the candidates picks no row")

            // The wheel over the candidates' line moves the list as anywhere on the panel.
            var steps: [Int] = []
            panel.take(by: panel, .init(select: nil, delete: nil, scroll: { steps.append($0) }, chip: nil, handoff: nil))
            let wheel = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: -3, wheel2: 0, wheel3: 0)
            wheel?.flags = []
            if let event = wheel.flatMap(NSEvent.init(cgEvent:)) {
                view.scrollWheel(with: event)
                expect(steps.count == 1 && steps[0] != 0, "the wheel moves the list: \(steps)")
            }

            // Pinyin picked: the line goes, the panel shorter by it only, on the same side, the rows up by the line in it,
            // all together. Below the caret its top stays under the caret; above it its bottom stays at the caret.
            panel.show(picked, anchor: anchor)
            expect(view.candidatesFrame == nil, "no candidates' line without pinyin")
            let after = placed(panel, at: anchor, side, "pinyin picked"), shorter = frame.height - panel.frame.height
            expect(shorter == room(line), "shorter by the candidates' line only: \(shorter) (\(room(line)))")
            expect(after == moved(rows, by: -room(line)), "the rows up by the line, together: \(after) / \(rows)")
            if above {
                expect(panel.frame.minY == frame.minY, "above the caret, its bottom stays at the caret: \(panel.frame) / \(frame)")
            } else {
                expect(panel.frame.maxY == frame.maxY, "below the caret, its top stays under the caret: \(panel.frame) / \(frame)")
            }
            expect(panel.frame.minX == frame.minX, "no sideways jump: \(panel.frame.minX) / \(frame.minX)")
            for (index, row) in after {
                expect(click(panel, at: NSPoint(x: x, y: (row.lowerBound + row.upperBound) / 2)) == [index], "still: a click on row \(index) picks it")
            }

            // Pinyin again: as it was.
            panel.show(model, anchor: anchor)
            expect(panel.frame == frame && spans(panel) == rows && view.candidatesFrame == line, "the same panel again: \(panel.frame) / \(frame)")
            panel.hide()
        }

        /// With text selected, its line (the header) stays just above the rows: the candidates' line, the header, the rows.
        static func selection() {
            for side in [CandidatePanel.Side.below, .above] {
                let anchor = side == .above ? low : high
                let panel = CandidatePanel()
                let view = panel.view
                var model = composing
                model.header = ["On the selection: “hello there” (11 characters)"]
                panel.show(model, anchor: anchor)
                let rows = placed(panel, at: anchor, side, "\(side), a selection")
                guard let first = rows[0], let header = view.headerFrame, let line = view.candidatesFrame else {
                    expect(false, "\(side): the header, the rows and the candidates' line are drawn")
                    continue
                }
                expect(header.maxY < first.lowerBound && first.lowerBound - header.maxY <= 2 * CandidateView.Metrics.rowInsetY + 1,
                       "\(side): the header just above the first row: \(header), \(first)")
                expect(line.maxY < header.minY, "\(side): the candidates' line above the header: \(line), \(header)")
                // Picked: the header and the rows as they were, but for the line.
                panel.show(picked.with(header: model.header), anchor: anchor)
                let shift = -room(line)
                expect(view.headerFrame == header.offsetBy(dx: 0, dy: shift), "\(side): the header moves with the rows: \(String(describing: view.headerFrame))")
                expect(spans(panel) == moved(rows, by: shift), "\(side): the rows as they were")
                panel.hide()
            }
        }

        /// A line with room under it for the panel without the candidates' line, not with it: the line puts it above, and
        /// while typing on that line it stays there (pinyin picked, typed again, the caret moving along the line), its
        /// bottom at the caret, instead of flipping with each key. On another line, or once it has hidden, where it goes is
        /// decided again.
        static func steady() {
            let panel = CandidatePanel()
            let view = panel.view
            panel.show(composing, anchor: high)
            let tall = panel.frame.height
            panel.show(picked, anchor: high)
            let short = panel.frame.height
            panel.hide()
            expect(tall > short, "the candidates' line takes room: \(tall) / \(short)")
            let line = NSRect(x: screen.midX, y: screen.minY + gap + ((tall + short) / 2).rounded(), width: 1, height: 20)

            panel.show(picked, anchor: line)
            placed(panel, at: line, .below, "the rows alone fit under the line")
            let belowFrame = panel.frame
            panel.show(composing, anchor: line)
            placed(panel, at: line, .above, "with the candidates' line they don't: above")
            let bottom = panel.frame.minY
            expect(bottom == line.maxY + gap, "its bottom at the caret: \(panel.frame) for \(line)")
            for (key, model) in [picked, composing, picked, composing, picked].enumerated() {
                panel.show(model, anchor: line)
                placed(panel, at: line, .above, "key \(key + 1) on the line")
                expect(panel.frame.minY == bottom, "key \(key + 1): its bottom stays at the caret: \(panel.frame)")
                expect(view.candidatesFrame == nil || view.candidatesFrame!.maxY <= view.footerY, "key \(key + 1): the candidates' line above the footer")
            }
            // The caret further along the line (the pinyin typed before it): still above.
            let further = line.offsetBy(dx: 30, dy: 0)
            panel.show(composing, anchor: further)
            placed(panel, at: further, .above, "the caret further along the line")
            // On another line, higher, with room under it: below.
            let higher = line.offsetBy(dx: 0, dy: tall + 40)
            panel.show(composing, anchor: higher)
            placed(panel, at: higher, .below, "another line, with room under it")
            // Hidden, then up again on the first line: below, where the rows alone fit, as at first.
            panel.hide()
            panel.show(picked, anchor: line)
            placed(panel, at: line, .below, "up again after hiding")
            expect(panel.frame == belowFrame, "as at first: \(panel.frame) / \(belowFrame)")
            panel.hide()

            // Too tall for either side: the side with more room (then moved onto the screen).
            let huge = NSSize(width: 300, height: screen.height)
            expect(CandidatePanel.placement(for: huge, anchor: low).side == .above, "too tall: above a caret near the bottom")
            expect(CandidatePanel.placement(for: huge, anchor: high).side == .below, "too tall: below a caret near the top")
        }

        static func words() {
            let panel = CandidatePanel()
            let composer = Composer(engine: Pinyin()), presenter = PanelPresenter(config: .default, language: "en")
            composer.commands = Command.catalog([])
            _ = composer.handleKeyDown(KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift))
            let commands = presenter.model(for: composer).shown
            for letter in "nihao" { _ = composer.handleKeyDown(KeyEvent(keyCode: 0, characters: String(letter))) }
            let words = presenter.model(for: composer).shown
            expect(commands.rows.count > 1 && words.rows.map(\.text) == ["你好"], "the premise: \(commands.rows.map(\.text)) / \(words.rows.map(\.text))")
            panel.show(commands, anchor: high)
            let tall = panel.frame.height
            panel.show(words, anchor: high)
            let short = panel.frame.height
            panel.hide()
            expect(tall > short, "the commands take more room than the words: \(tall) / \(short)")
            let line = NSRect(x: screen.midX, y: screen.minY + gap + ((tall + short) / 2).rounded(), width: 1, height: 20)

            panel.show(commands, anchor: line)
            stands(panel, at: line, .above, "the commands don't fit under the line")
            panel.show(words, anchor: line)
            stands(panel, at: line, .below, "the words to pick do")
            let further = line.offsetBy(dx: 30, dy: 0)
            panel.show(words, anchor: further)
            stands(panel, at: further, .below, "typing on")
            panel.show(commands, anchor: further)
            stands(panel, at: further, .above, "the commands listed again")
            panel.hide()
        }

        /// Rows one under another, each on its number's keycap, the first highlighted, a footer; `pending` more on their way.
        static func column(_ texts: [String], pending: Int = 0) -> PanelModel {
            PanelModel(rows: texts.enumerated().map { Row(label: "\($0.offset + 1)", text: $0.element, kind: .candidate) },
                       highlighted: 0, footer: "⏎ do it · ↑↓ choose", pending: pending)
        }

        /// The same candidates side by side (`PanelModel.horizontal`), as pinyin shows them in a row, without the footer:
        /// as wide as they are.
        static func inARow(_ texts: [String]) -> PanelModel {
            var model = column(texts)
            model.horizontal = true
            model.footer = ""
            return model
        }

        /// How big `model` is laid out on its own: in a panel that has never shown.
        static func natural(_ model: PanelModel) -> NSSize {
            let view = CandidateView()
            view.model = model
            return view.contentSize
        }

        /// The panel shows `model` at `size`, laid out at that size itself (not only its window).
        static func shown(_ panel: CandidatePanel, _ size: NSSize, _ what: String) {
            expect(panel.frame.size == size && panel.view.contentSize == size && panel.view.bounds.size == size,
                   "\(what): \(size) (window \(panel.frame.size), laid out \(panel.view.contentSize), view \(panel.view.bounds.size))")
        }

        /// Every row reaches the panel's right side, as at a natural width: the pointer just inside it is on the row, just
        /// past it (in the padding) on none.
        static func across(_ panel: CandidatePanel, _ what: String) {
            let right = panel.view.bounds.width - CandidateView.Metrics.padding
            let rows = spans(panel)
            expect(rows.count == panel.view.model.rows.count, "\(what): every row under the pointer: \(rows.keys.sorted())")
            let padded = right
            for (index, span) in rows {
                let y = (span.lowerBound + span.upperBound) / 2
                let right = index == panel.view.model.highlighted ? panel.view.selectionFrame?.maxX ?? padded : padded
                expect(hovered(panel, at: NSPoint(x: right - 0.5, y: y)) == index && hovered(panel, at: NSPoint(x: right + 0.5, y: y)) == nil,
                       "\(what): row \(index) as wide as the panel, less its padding (\(right))")
            }
        }

        /// The owner's example: `@` needs a little, `@t` more, `@tr` and `@tra` less: the panel stays as wide as at `@t`,
        /// its height following the rows, its rows across all of it, until it hides; the next `@` starts at its own width.
        static func width() {
            let panel = CandidatePanel()
            let view = panel.view
            let anchor = high
            let short = column(["你好"])
            let long = column(["你好", "A row much longer than the narrowest panel would be"])
            let middle = column(["你好", "A row longer than the narrowest", "拟好"])
            let (shortSize, longSize, middleSize) = (natural(short), natural(long), natural(middle))
            expect(shortSize.width < middleSize.width && middleSize.width < longSize.width && middleSize.height > longSize.height,
                   "the rows need \(shortSize), \(middleSize), \(longSize)")

            panel.show(short, anchor: anchor)
            shown(panel, shortSize, "first shown")
            let first = panel.frame
            panel.show(long, anchor: anchor)
            shown(panel, longSize, "a longer row: wider")
            across(panel, "wider")
            panel.show(middle, anchor: anchor)
            shown(panel, NSSize(width: longSize.width, height: middleSize.height), "a shorter row: as wide, its height the rows'")
            across(panel, "kept, three rows")
            expect(panel.shows(middle, anchor: anchor), "shown as it would be shown again")
            let kept = panel.frame
            panel.show(middle, anchor: anchor)
            expect(panel.frame == kept, "shown again: as it is (\(panel.frame) / \(kept))")
            panel.show(short, anchor: anchor)
            shown(panel, NSSize(width: longSize.width, height: shortSize.height), "the shortest row: as wide, its height the row's")
            across(panel, "kept, one row")
            expect(panel.frame.minX == first.minX && panel.frame.maxY == first.maxY, "no sideways jump, its top under the caret: \(panel.frame)")

            // Hidden (Esc, a pick), then up again: as wide as its rows need.
            panel.hide()
            panel.show(short, anchor: anchor)
            shown(panel, shortSize, "up again after hiding")
            expect(panel.frame == first, "as at first: \(panel.frame) / \(first)")
            across(panel, "up again")

            // The rows on their way: their bars as long for the kept width as for a natural one.
            let waiting = column(["你好"], pending: 2)
            func bars() -> CGFloat? { view.subviews.first?.frame.width }
            panel.hide()
            panel.show(waiting, anchor: anchor)
            let naturalBars = bars(), naturalWidth = panel.frame.width
            panel.hide()
            panel.show(long, anchor: anchor)
            panel.show(waiting, anchor: anchor)
            shown(panel, NSSize(width: longSize.width, height: natural(waiting).height), "rows on their way: as wide")
            if CandidateView.reducesMotion {
                print("(Reduce Motion: no light over the bars to measure them by)")
            } else if let naturalBars, let keptBars = bars() {
                let grown = (longSize.width - naturalWidth) * CandidateView.Metrics.skeletonBars[0]
                expect(abs(keptBars - naturalBars - grown) <= 1, "the bars grow with the panel: \(naturalBars) → \(keptBars) (+\(grown))")
            } else {
                expect(false, "the bars of the rows on their way are drawn")
            }

            // One @'s rows with pinyin being composed: the candidates' line shorter, the panel as wide.
            panel.hide()
            panel.show(composing, anchor: anchor)
            let wide = natural(composing)
            shown(panel, wide, "one @ while composing")
            var fewer = composing
            fewer.rows = [composing.rows[0]]
            fewer.candidates = "1 你"
            fewer.footer = "Space picks a word"
            fewer.detail = nil
            expect(natural(fewer).width < wide.width, "fewer rows need less: \(natural(fewer)) / \(wide)")
            panel.show(fewer, anchor: anchor)
            shown(panel, NSSize(width: wide.width, height: natural(fewer).height), "one @, fewer rows and candidates: as wide")
            expect(view.candidatesFrame != nil, "the candidates' line still there")
            across(panel, "one @, kept")
            panel.hide()

            // Near the screen's right edge: placed as any panel that wide (moved left onto the screen), not past it.
            let edge = NSRect(x: screen.maxX - 60, y: high.minY, width: 1, height: 20)
            panel.show(short, anchor: edge)
            panel.show(long, anchor: edge)
            panel.show(short, anchor: edge)
            let placed = CandidatePanel.placement(for: panel.frame.size, anchor: edge, textInset: view.textInset, keeping: view.side)
            expect(panel.frame.width == longSize.width && panel.frame.origin == placed.origin && panel.frame.maxX <= screen.maxX,
                   "at the right edge, kept as wide and placed as that wide a panel: \(panel.frame) / \(placed.origin)")
            panel.hide()
        }

        /// The pinyin candidates in a row: a longer line widens the panel, a shorter one leaves it as wide (its height the
        /// line's), the candidates where they were; once hidden, as wide as its candidates need.
        static func row() {
            let panel = CandidatePanel()
            let view = panel.view
            let anchor = high
            let few = inARow(["你", "好"])
            let many = inARow(["你好", "拟好", "A candidate long enough to be cut short with an ellipsis", "泥", "尼", "你号", "逆好"])
            let two = inARow(["你好", "拟好"])
            let (fewSize, manySize, twoSize) = (natural(few), natural(many), natural(two))
            expect(fewSize.width < twoSize.width && twoSize.width < manySize.width && twoSize.height < manySize.height,
                   "the candidates need \(fewSize), \(twoSize), \(manySize)")

            panel.show(few, anchor: anchor)
            shown(panel, fewSize, "in a row, first shown")
            let first = panel.frame, inset = view.textInset
            panel.show(many, anchor: anchor)
            shown(panel, manySize, "in a row, more: wider")
            panel.show(two, anchor: anchor)
            shown(panel, NSSize(width: manySize.width, height: twoSize.height), "in a row, fewer: as wide, its height the line's")
            expect(view.textInset == inset && panel.frame.minX == first.minX, "the first candidate where it was: \(view.textInset) / \(inset)")
            expect(panel.shows(two, anchor: anchor), "in a row: shown as it would be shown again")
            let line = Set(stride(from: CGFloat(0.5), to: view.bounds.width, by: 1).compactMap { hovered(panel, at: NSPoint(x: $0, y: view.bounds.midY)) })
            expect(line == [0, 1], "both candidates under the pointer, nothing in the room after them: \(line.sorted())")

            panel.hide()
            panel.show(two, anchor: anchor)
            shown(panel, twoSize, "in a row, up again after hiding")
            panel.hide()
        }

        /// An @question conversation as the presenter makes it (0.7.8: drawn as a chat, `PanelModel.chat`): `rounds` rounds,
        /// "You" and the question (under the round's name), "AI" and the answer (picked by its round's number), the panel
        /// sized to the latest round, the next question's line at the bottom, selected (no row highlighted).
        static func chat(rounds: Int) -> PanelModel {
            var rows: [Row] = []
            for round in 1...rounds {
                let kind: Row.Kind = round == rounds ? .translation : .original
                let asked = PanelModel.ChatLine.question(badge: "You", prefix: "Q: ", round: rounds > 1 ? "Round \(round)" : nil)
                rows.append(Row(label: "", text: "Q: question \(round)", kind: kind, pickable: false, chatLine: asked))
                rows.append(Row(label: "\(round)", text: "A: the answer to question \(round), a line long", kind: kind, choice: round - 1,
                                chatLine: .answer(badge: "AI", prefix: "A: ")))
            }
            var model = PanelModel(rows: rows, input: PanelModel.Input(text: "", caret: 0),
                                   footer: "⏎ ask · ⇧⏎ insert · 1–\(min(rounds, 9)) pick · Esc close", transcript: true)
            model.chat = PanelModel.Chat(title: "Claude · Round \(rounds)", current: rows.count - 2,
                                         earlier: rounds > 1 ? "↑ Round \(rounds - 1)" : nil, inserts: rows.count - 1, placeholder: "Ask a follow-up…")
            return model
        }

        /// The same while its next question's pinyin is composed: the rows as they were, the candidates on a line of their own.
        static func asking(_ chat: PanelModel) -> PanelModel {
            var model = chat
            model.input = PanelModel.Input(text: "nihao", caret: 5)
            model.candidates = "1 你好   2 拟好   3 你   4 泥   5 尼"
            model.candidatesHint = PanelModel.Hint("Space", "picks a word")
            model.footer = "Space picks · ⏎ ask · ⇧⏎ insert the answer · Esc clear the pinyin"
            model.hints = [PanelModel.Hint("⏎", "ask"), PanelModel.Hint("⇧⏎", "insert the answer")]
            return model
        }

        /// A conversation (drawn as a chat, as it ships) while its next question's pinyin is composed, on either side of
        /// the caret: its rows stay where they are, the candidates' line under its next question's line, just above the
        /// footer, on either side (the owner's mock-up, 0.7.8); the panel keeps its side, its edge at the caret and its
        /// left, never narrower. One much longer than the panel is tall is as tall as its latest round, which is in view.
        static func conversation() {
            for side in [CandidatePanel.Side.below, .above] {
                let anchor = side == .above ? low : high
                let panel = CandidatePanel()
                let view = panel.view
                let plain = chat(rounds: 2)
                panel.show(plain, anchor: anchor)
                let frame = panel.frame, rows = spans(panel)
                expect(view.side == side && rows[3] != nil && Set(rows.keys).isSubset(of: [1, 3]),
                       "\(side): the answers under the pointer, the latest in view: \(rows.keys.sorted())")
                panel.show(asking(plain), anchor: anchor)
                guard let line = view.candidatesFrame, let field = view.inputFrame, let last = rows[3] else {
                    expect(false, "\(side): the latest answer, the next question's line and the candidates' line are drawn")
                    continue
                }
                expect(view.side == side, "\(side): on the same side (\(view.side))")
                expect(panel.frame.minX == frame.minX && panel.frame.width >= frame.width, "\(side): no sideways jump, no narrower: \(panel.frame) / \(frame)")
                expect(line.minY > last.upperBound && line.minY >= field.maxY && line.maxY <= view.footerY,
                       "\(side): the line under the rows and the next question's line, above the footer: \(line), field \(field)")
                expect(side == .below ? panel.frame.maxY == frame.maxY : panel.frame.minY == frame.minY,
                       "\(side): its edge stays at the caret: \(panel.frame) / \(frame)")
                expect(spans(panel) == rows, "\(side): the rows where they were: \(spans(panel)) / \(rows)")
                // The pinyin picked: the line goes, the rows as at first.
                panel.show(plain, anchor: anchor)
                expect(view.candidatesFrame == nil && spans(panel) == rows && panel.frame.minX == frame.minX, "\(side): the rows as at first")
                panel.hide()

                // A long conversation: as tall as its latest round, no taller than the panel gets; with the line too, its
                // latest answer in view.
                let long = chat(rounds: 40)
                panel.show(long, anchor: anchor)
                let tall = panel.frame
                expect(view.maxHeight.map { tall.height <= $0 + 1 } ?? false && tall.height < frame.height + 60,
                       "\(side): as tall as its latest round: \(tall) / two rounds \(frame)")
                panel.show(asking(long), anchor: anchor)
                // (Wider only if the candidates' line needs it: a panel that shows only widens.)
                expect(panel.frame.minX == tall.minX && panel.frame.width >= tall.width
                       && (side == .below ? panel.frame.maxY == tall.maxY : panel.frame.minY == tall.minY),
                       "\(side): a long conversation keeps its place: \(panel.frame) / \(tall)")
                let shown = spans(panel)
                expect(shown[79] != nil, "\(side): the latest answer in view: \(shown.keys.sorted())")
                if let line = view.candidatesFrame, let latest = shown[79] {
                    expect(line.minY >= 0 && line.maxY <= view.footerY && line.minY > latest.upperBound,
                           "\(side): the candidates' line in the panel, under the latest answer: \(line), \(latest)")
                } else {
                    expect(false, "\(side): the candidates' line is drawn")
                }
                panel.hide()
            }
        }
    }

    extension Layout {
        /// Where an @question conversation can go on, on top: its title, then each choice its key on a small keycap (the
        /// footer's) and its name, three a line with five, all above the rows. The pointer over one highlights it and no
        /// row; a click on it goes on there by its place, as its ⌘digit would, and picks no row.
        static func handoff() {
            let panel = CandidatePanel()
            let view = panel.view
            var model = chat(rounds: 2)
            model.handoff = PanelModel.Handoff(title: "2 rounds in: continue in Claude or another AI", choices: [
                .init(shortcut: "⌥1", name: "Claude Code"), .init(shortcut: "⌥2", name: "Gemini CLI"), .init(shortcut: "⌥3", name: "Claude"),
                .init(shortcut: "⌥4", name: "ChatGPT"), .init(shortcut: "⌥5", name: "Copy")])
            panel.show(model, anchor: high)
            let targets = view.handoffTargets, rows = spans(panel)
            expect(targets.map(\.shortcut) == ["⌥1", "⌥2", "⌥3", "⌥4", "⌥5"], "every choice, in order: \(targets.map(\.shortcut))")
            expect(rows[3] != nil && Set(rows.keys).isSubset(of: [1, 3]), "the answers under the pointer: \(rows.keys.sorted())")
            guard targets.count == 5, let first = rows[rows.keys.min() ?? 3] else { return }
            let lines = targets.map(\.targetFrame.minY)
            expect(Set(lines.prefix(3)).count == 1 && Set(lines.suffix(2)).count == 1 && lines[3] > lines[0],
                   "three on the first line, two on the next: \(targets.map(\.targetFrame))")
            for (index, target) in targets.enumerated() {
                let digit = index + 1
                expect(target.keycapFrame.height == CandidateView.Metrics.smallKeycapHeight && target.targetFrame.contains(target.keycapFrame),
                       "⌥\(digit) on a small keycap, in what a click takes: \(target.keycapFrame) \(target.targetFrame)")
                expect(view.bounds.contains(target.targetFrame) && target.targetFrame.maxY < first.lowerBound,
                       "⌥\(digit) in the panel, above the rows: \(target.targetFrame), first answer \(first)")
                if index % 3 != 0 {
                    expect(targets[index - 1].targetFrame.maxX < target.targetFrame.minX, "⌥\(digit) apart from the one before it")
                }
                let point = NSPoint(x: target.targetFrame.midX, y: target.targetFrame.midY)
                expect(hovered(panel, at: point) == nil && view.hoveredHandoff == index, "the pointer over ⌥\(digit) highlights it, no row")
                var digits: [Int] = [], picked: [Int] = []
                panel.take(by: panel, .init(select: { picked.append($0) }, delete: nil, scroll: nil, chip: nil, handoff: { digits.append($0) }))
                view.mouseDown(with: event(.leftMouseDown, panel, at: point))
                expect(digits == [digit] && picked.isEmpty, "a click on ⌥\(digit) goes on there, no row picked: \(digits) \(picked)")
            }
            // Gone again (Esc): nothing of them left to click, the answers still are.
            panel.show(chat(rounds: 2), anchor: high)
            expect(view.handoffTargets.isEmpty && spans(panel)[3] != nil, "without them, the answers as before")
            panel.hide()
        }
    }

    extension Layout {
        /// The pinyin line "d w z d w da", its caret at `caret` (nil: not drawn), over the candidates in a row: clicks a
        /// point right of each boundary, past either end and on a candidate, and says what each was taken for.
        static func caret() {
            for caret in [12, 5, nil] {
                let panel = CandidatePanel()
                let view = panel.view
                var model = inARow(["但我知道伟大", "但我知道", "弹丸之地"])
                let text = "d w z d w da"
                model.input = PanelModel.Input(text: text, caret: caret)
                panel.show(model, anchor: high)
                var carets: [Int] = [], picked: [Int] = []
                panel.take(by: panel, .init(select: { picked.append($0) }, delete: nil, scroll: nil, chip: nil, handoff: nil,
                                            caret: { carets.append($0) }))
                // The line as drawn (`CandidateView.inputLine`: the caret narrowed to its stroke), from the panel's padding.
                let left = CandidateView.Metrics.padding + CandidateView.Metrics.rowInsetX
                let y = CandidateView.Metrics.padding + CandidateView.Metrics.rowInsetY + 8
                func x(_ k: Int) -> CGFloat {
                    var drawn = String(text.prefix(k))
                    if let caret, k > caret { drawn.insert("▏", at: drawn.index(drawn.startIndex, offsetBy: caret)) }
                    return left + CandidateView.inputLine(drawn).size().width
                }
                // The caret drawn is no wider than its stroke and a little room: the letter after it close by.
                if let caret { expect(x(caret + 1) - x(caret) < CandidateView.inputLine(String(text.dropFirst(caret).prefix(1))).size().width + 4, "a narrow caret") }
                for k in [0, 1, 3, 5, 6, 11, 12] {
                    carets = []
                    view.mouseDown(with: event(.leftMouseDown, panel, at: NSPoint(x: x(k) + 1, y: y)))
                    expect(carets == [k] && picked.isEmpty, "caret \(String(describing: caret)): a click just right of boundary \(k): \(carets) \(picked)")
                }
                carets = []
                view.mouseDown(with: event(.leftMouseDown, panel, at: NSPoint(x: view.bounds.maxX - 4, y: y)))
                view.mouseDown(with: event(.leftMouseDown, panel, at: NSPoint(x: 2, y: y)))
                expect(carets == [12, 0], "past the end: the end; before the start: the start (\(carets))")
                carets = []
                if let row = view.rowFrame(1) { view.mouseDown(with: event(.leftMouseDown, panel, at: NSPoint(x: row.midX, y: row.midY))) }
                expect(picked == [1] && carets.isEmpty, "a click on a candidate picks it, no caret: \(picked) \(carets)")
                panel.hide()
            }
        }
    }

    extension Layout {
        /// 20 syllables of pinyin, wider than the line's box: it wraps after the last word that fits (with its space).
        /// Clicks just right of boundaries on the second line and on the first, and right of the first line's end.
        static func caretWrapped() {
            let text = "wo jin tian xia wu yao qu chao shi mai yi xie dong xi ran hou hui jia zuo fan"
            for caret in [text.count, 30] {
                let panel = CandidatePanel()
                let view = panel.view
                var model = inARow(["我今天下午要去超市买一些东西然后回家做饭", "我"])
                model.input = PanelModel.Input(text: text, caret: caret)
                panel.show(model, anchor: high)
                var carets: [Int] = []
                panel.take(by: panel, .init(select: nil, delete: nil, scroll: nil, chip: nil, handoff: nil, caret: { carets.append($0) }))
                let drawn = String(text.prefix(caret)) + "▏" + String(text.dropFirst(caret))
                func width(_ part: String) -> CGFloat { CandidateView.inputLine(part).size().width }
                // The characters on the first line, its last space too: the most whole words that fit in the box.
                var first = 0
                for words in 1...20 {
                    let line = drawn.split(separator: " ").prefix(words).joined(separator: " ")
                    guard width(line) <= CandidateView.Metrics.maxTextWidth else { break }
                    first = line.count + 1
                }
                let firstLine = String(drawn.prefix(first)), secondLine = String(drawn.dropFirst(first))
                expect(first > 0 && !secondLine.isEmpty, "caret \(caret): \"\(drawn)\" wraps (\(first))")
                let left = CandidateView.Metrics.padding + CandidateView.Metrics.rowInsetX
                let top = CandidateView.Metrics.padding + CandidateView.Metrics.rowInsetY
                let height = CandidateView.inputLine("w").size().height
                // A boundary of the line drawn (its "▏" left out) as one of the text's.
                func boundary(_ drawnIndex: Int) -> Int { drawnIndex > caret ? drawnIndex - 1 : drawnIndex }
                for k in [0, 1, 4, 10, 25, secondLine.count - 1] where k < secondLine.count && !secondLine.prefix(k).hasSuffix("▏") {
                    carets = []
                    let x = left + width(String(secondLine.prefix(k))) + 1
                    view.mouseDown(with: event(.leftMouseDown, panel, at: NSPoint(x: x, y: top + height * 1.5)))
                    expect(carets == [boundary(first + k)], "caret \(caret): the second line \"\(secondLine)\" at \(k): \(carets), not \(boundary(first + k))")
                }
                for k in [0, 3, 14, 40] where !firstLine.prefix(k).hasSuffix("▏") {
                    carets = []
                    view.mouseDown(with: event(.leftMouseDown, panel, at: NSPoint(x: left + width(String(firstLine.prefix(k))) + 1, y: top + height / 2)))
                    expect(carets == [boundary(k)], "caret \(caret): the first line at \(k): \(carets)")
                }
                // Right of the first line's end, under the box's edge: where it wraps (after its last letter or its space).
                carets = []
                view.mouseDown(with: event(.leftMouseDown, panel, at: NSPoint(x: left + CandidateView.Metrics.maxTextWidth - 2, y: top + height / 2)))
                expect(carets.count == 1 && [boundary(first - 1), boundary(first)].contains(carets[0]), "caret \(caret): right of the first line: \(carets)")
                carets = []
                view.mouseDown(with: event(.leftMouseDown, panel, at: NSPoint(x: left + CandidateView.Metrics.maxTextWidth - 2, y: top + height * 1.5)))
                expect(carets == [text.count], "caret \(caret): right of the second line: the end (\(carets))")
                panel.hide()
            }
        }
    }

    extension Layout {
        /// The key hints off: a footer of only its detail ("1–7 / 9") laid out and drawn, as tall as with its keys.
        static func detail() {
            var paged = column(["one", "two", "three"])
            paged.detail = "1–7 / 9"
            let bare = paged.withoutKeyHints
            expect(bare.footer.isEmpty && bare.hints.isEmpty && bare.note == nil && bare.detail == "1–7 / 9", "only the detail left")
            var none = bare
            none.detail = nil
            let view = CandidateView()
            view.model = bare
            let size = view.contentSize
            expect(view.footerY > 0, "a footer laid out for the detail alone: \(view.footerY)")
            expect(size.height > natural(none).height, "taller than with no detail: \(size) \(natural(none))")
            expect(size.height == natural(paged).height, "as tall as with its keys: \(size) \(natural(paged))")
        }
    }

    extension Layout {
        /// A list of `count` rows, each a few lines long, under a title, with a footer, `highlighted` chosen.
        static func long(_ count: Int, highlighted: Int) -> PanelModel {
            let text = String(repeating: "A long line that wraps onto a few lines of the panel, as an @improve result does. ", count: 4)
            return PanelModel(rows: (0..<count).map { Row(label: "\($0 % 10)", text: "\($0) " + text, kind: .translation) },
                              highlighted: highlighted, header: ["The title"], footer: "⏎ do it · ↑↓ choose · Esc as typed")
        }

        /// A vertical list taller than the screen: the panel no taller than the screen less its margins, on it on either
        /// side of the caret, the title and the footer in it; the highlighted row wholly in view as ↑↓ move it down to
        /// the last and up to the first, the rows moving by as little as that takes. One that fits is laid out as before.
        static func tall() {
            let margin = CandidateView.Metrics.screenMargin
            for anchor in [high, low] {
                let panel = CandidatePanel()
                let view = panel.view
                panel.show(long(40, highlighted: 0), anchor: anchor)
                let frame = panel.frame
                expect(frame.height <= screen.height - 2 * margin + 1 && screen.contains(frame),
                       "the panel on the screen: \(frame) on \(screen)")
                expect(view.footerY > 0 && view.footerY < view.bounds.height, "the footer in the panel: \(view.footerY), \(view.bounds)")
                guard let title = view.headerFrame else { expect(false, "the title is drawn"); continue }
                var shifts: [CGFloat] = []
                for index in Array(0..<40) + Array((0..<40).reversed()) {
                    panel.show(long(40, highlighted: index), anchor: anchor)
                    shifts.append(view.rowsShift)
                    let row = view.rowFrame(index) ?? .zero
                    expect(row.minY >= title.maxY && row.maxY <= view.footerY, "row \(index) in view: \(row), title \(title), footer \(view.footerY)")
                    expect(panel.frame == frame, "the panel stays put with row \(index): \(panel.frame) / \(frame)")
                }
                expect(shifts.first == 0 && shifts[39] > 0 && shifts.last == 0, "down to the last and back up to the first: \(shifts)")
                // ↓ from the first row moves nothing until a row is past the bottom; the rows then move by about a row.
                let steps = zip(shifts, shifts.dropFirst()).map { $1 - $0 }
                expect(steps.allSatisfy { abs($0) <= 120 }, "the rows move a row at a time: \(steps)")
                expect(shifts[1] == 0, "the second row was in view already: \(shifts)")
                panel.hide()
            }
            // One that fits: the screen's height changes nothing.
            let view = CandidateView()
            view.model = long(3, highlighted: 2)
            let free = (view.contentSize, view.rowFrame(2), view.footerY)
            view.screenHeight = screen.height
            expect(view.contentSize == free.0 && view.rowFrame(2) == free.1 && view.footerY == free.2 && view.rowsShift == 0,
                   "a list that fits as before: \(view.contentSize) / \(free.0)")
            // A short screen: no taller than it, the highlighted row in view.
            view.screenHeight = 300
            expect(view.contentSize.height <= 300 - 2 * margin && view.contentSize.height < free.0.height,
                   "no taller than a short screen: \(view.contentSize)")
            let last = view.rowFrame(2) ?? .zero
            expect(last.maxY <= view.footerY && last.minY >= (view.headerFrame?.maxY ?? 0), "the highlighted row in view: \(last)")
            shortWithCandidates()
        }

        static func shortWithCandidates() {
            for side in [CandidatePanel.Side.below, .above] {
                let view = CandidateView()
                var model = long(3, highlighted: 2)
                model.candidates = composing.candidates
                view.model = model
                view.side = side
                let line = view.candidatesFrame, pills = view.pills.map(\.frame)
                view.screenHeight = 300
                expect(view.overflow > 0 && line != nil && !pills.isEmpty, "\(side): the rows scroll under the candidates' line")
                expect(view.candidatesFrame == line && view.pills.map(\.frame) == pills, "\(side): the line stays on top: \(view.pills.map(\.frame)) / \(pills)")
            }
        }
    }

    extension Layout {
        static func accessibility() {
            let panel = CandidatePanel()
            var spoken: [String] = []
            panel.view.announceAccessibility = { spoken.append($0) }
            panel.show(long(3, highlighted: 0), anchor: high)
            panel.hide()
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            expect(spoken.isEmpty, "a hidden panel says nothing of what it showed: \(spoken)")

            let view = CandidateView()
            view.model = long(3, highlighted: 0)
            view.setFrameSize(view.contentSize)
            func widths() -> [CGFloat] {
                (view.accessibilityChildren() ?? []).compactMap { $0 as? NSAccessibilityElement }.filter { $0.accessibilityRole() == .row }
                    .map { $0.accessibilityFrameInParentSpace().width }
            }
            _ = widths()
            view.minimumWidth = view.contentSize.width + 200
            view.setFrameSize(view.contentSize)
            let rowWidth = view.rowFrame(0)?.width ?? 0
            let element = widths().first ?? 0
            expect(element >= rowWidth - 0.5 && element <= view.bounds.width, "laid out wider: its row's element as wide (\(widths()), row \(rowWidth))")
        }
    }

    extension Layout {
        static func near(_ a: [CGFloat], _ b: [CGFloat]) -> Bool { a.count == b.count && zip(a, b).allSatisfy { abs($0 - $1) < 1e-6 } }

        /// Where a status line of `text` alone has its baseline, from its top: as it is with the mark's room before it.
        static func baseline(_ text: String) -> CGFloat {
            let storage = NSTextStorage(string: text, attributes: [.font: CandidateView.Fonts.status])
            let layout = NSLayoutManager(), container = NSTextContainer(size: NSSize(width: 1000, height: 1000))
            container.lineFragmentPadding = 0
            layout.addTextContainer(container)
            storage.addLayoutManager(layout)
            return layout.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil).minY + layout.location(forGlyphAt: 0).y
        }

        /// Voice input's sound bars. Listening: at the rhythm's start (phase 0) the first bar at 45 % of its height and
        /// each next one further up (it is where the one before was 0.15 s earlier), all between 45 % and full height,
        /// the rhythm 1.1 s long; following the loudness, silence low and still (30 %), loud near full height. Recognizing:
        /// still at 45 %. Reduce Motion: still at full height. At 2× and the status's 13 points: each bar 4 pixels wide, 2
        /// apart, its sides on whole pixels, all centered on one pixel line, as tall as the profile (6, 13, 19, 11, 5)
        /// says, the tallest 14 points (the text's size and a point more). On the panel: over the status line's room for
        /// them, centered on the middle of the text's capitals, the line no taller for them (in Chinese as in English),
        /// moving only while the panel shows, gone once voice is over.
        static func bars() {
            let start = VoiceBars.shares(listening: true, time: 0)
            expect(abs(start[0] - 0.45) < 1e-6 && zip(start, start.dropFirst()).allSatisfy { $0 < $1 }, "phase 0: \(start)")
            for time in stride(from: 0.0, through: 2.2, by: 0.05) {
                let shares = VoiceBars.shares(listening: true, time: time)
                expect(shares.allSatisfy { $0 > 0.45 - 1e-6 && $0 < 1 + 1e-6 }, "between 45 % and all of it at \(time): \(shares)")
                let later = VoiceBars.shares(listening: true, time: time + 0.15), again = VoiceBars.shares(listening: true, time: time + 1.1)
                expect(near(Array(later.dropFirst()), Array(shares.dropLast())) && near(again, shares),
                       "each bar 0.15 s after the one before, again after 1.1 s, at \(time): \(shares) \(later) \(again)")
            }
            expect(VoiceBars.shares(listening: true, time: 0.55)[0] > 1 - 1e-6, "the first bar at full height half a period in")
            expect(near(VoiceBars.shares(listening: false, time: 0.7), [0.45, 0.45, 0.45, 0.45, 0.45]), "recognizing: still and low")
            expect(near(VoiceBars.shares(listening: false, time: 0.7, reduceMotion: true), [0.45, 0.45, 0.45, 0.45, 0.45]),
                   "recognizing with Reduce Motion: the same")
            for time in [0.0, 0.3, 0.8] {
                expect(near(VoiceBars.shares(listening: true, time: time, reduceMotion: true), [1, 1, 1, 1, 1]),
                       "Reduce Motion: still at full height at \(time)")
                expect(near(VoiceBars.shares(listening: true, time: time, level: 0), [0.3, 0.3, 0.3, 0.3, 0.3]),
                       "silence: low and still at \(time)")
                let loud = VoiceBars.shares(listening: true, time: time, level: 1)
                expect(loud.allSatisfy { $0 > 0.86 - 1e-6 && $0 < 1 + 1e-6 }, "loud: near full height at \(time): \(loud)")
            }

            let font = NSFont.systemFont(ofSize: 13), height = VoiceBars.height(font)
            expect(height == 14, "the text's size and a point more: \(height)")
            let full = VoiceBars.rects([1, 1, 1, 1, 1], midY: 9.6, height: height, scale: 2)
            expect(full.map(\.minX) == [0, 3, 6, 9, 12] && full.allSatisfy { $0.width == 2 }, "4 px wide, 2 apart: \(full)")
            expect(full.allSatisfy { abs($0.midY - 9.5) < 1e-9 }, "centered on one pixel line: \(full.map(\.midY))")
            expect(near(full.map { $0.height / height }, VoiceBars.heights.map { $0 / 19 }), "the profile: \(full.map(\.height))")
            expect(VoiceBars.width(height: height, scale: 2) == 14 && VoiceBars.width(height: height, scale: 1) == 14,
                   "14 points wide, at 1× as at 2×")
            let sharp = VoiceBars.rects([1, 1, 1, 1, 1], midY: 9.6, height: height, scale: 1)
            expect(sharp.map(\.minX) == [0, 3, 6, 9, 12] && sharp.allSatisfy { $0.width == 2 }, "at 1×: 2 px wide, 1 apart: \(sharp)")
            let silent = VoiceBars.rects(VoiceBars.shares(listening: true, time: 0.3, level: 0), midY: 9.6, height: height, scale: 2)
            let loud = VoiceBars.rects(VoiceBars.shares(listening: true, time: 0.3, level: 1), midY: 9.6, height: height, scale: 2)
            expect(near(silent.map(\.height), full.map { $0.height * 0.3 }) && silent.map(\.minX) == full.map(\.minX),
                   "silence: 30 % as tall, in the same places: \(silent.map(\.height))")
            expect(zip(loud, full).allSatisfy { $0.height > $1.height * 0.86 - 1e-6 && $0.height < $1.height + 1e-6 && $0.minX == $1.minX }
                   && loud.allSatisfy { abs($0.midY - 9.5) < 1e-9 }, "loud: near full height, in the same places: \(loud.map(\.height))")
            let low = VoiceBars.rects(VoiceBars.shares(listening: false, time: 0), midY: 9.6, height: height, scale: 2)
            expect(near(low.map(\.height), full.map { $0.height * 0.45 }) && low.map(\.minX) == full.map(\.minX),
                   "recognizing: 45 % as tall, in the same places")

            let panel = CandidatePanel()
            var listening = PanelModel(status: .hint("Listening…"), statusIcon: .listening, input: .init(text: "hello", caret: 5),
                                       footer: "Release fn to stop · Esc cancel")
            panel.show(listening, anchor: high)
            let bars = panel.view.subviews.compactMap { $0 as? VoiceBarsView }.first
            guard let bars else { return expect(false, "the bars are on the panel") }
            expect(bars.icon == .listening && bars.shown && bars.frame.width == VoiceBars.width(height: height, scale: 2),
                   "listening: shown, moving, as wide as the mark: \(bars.frame)")
            for status in ["Listening…", "正在听…"] {
                var model = listening
                model.status = .hint(status)
                panel.show(model, anchor: high)
                let marks = VoiceBars.rects([1, 1, 1, 1, 1], midY: bars.midY, height: bars.markHeight, scale: 2)
                expect(marks.allSatisfy { $0.minY >= 0 && $0.maxY <= bars.frame.height },
                       "\(status): in the status's line: \(marks), \(bars.frame)")
                expect(abs(bars.midY - (baseline(status) - font.capHeight / 2)) < 1e-9,
                       "\(status): on the middle of the text's capitals: \(bars.midY), baseline \(baseline(status))")
                let plain = CandidateView(), marked = CandidateView()
                (plain.model, marked.model) = (model, model)
                plain.model.statusIcon = nil
                expect(marked.contentSize.height == plain.contentSize.height,
                       "\(status): the line no taller with the mark: \(marked.contentSize) \(plain.contentSize)")
            }
            panel.show(listening, anchor: high)
            panel.hide()
            expect(!bars.shown, "hidden: still at once")
            listening.statusIcon = .recognizing
            panel.show(listening, anchor: high)
            expect(bars.icon == .recognizing && bars.shown, "recognizing: the same view")
            panel.show(PanelModel(status: .hint("hello")), anchor: high)
            expect(bars.icon == nil, "voice over: no bars")
            panel.hide()
        }
    }

    extension PanelModel {
        func with(header: [String]) -> PanelModel {
            var model = self
            model.header = header
            return model
        }
    }

    extension CandidateView {
        static func inputLine(_ drawn: String) -> NSAttributedString {
            let parts = drawn.split(separator: "▏", maxSplits: 1, omittingEmptySubsequences: false)
            return inputLine(PanelModel.Input(text: parts.joined(), caret: parts.count > 1 ? parts[0].count : nil))
        }
    }

    extension Layout {
        static func beside() {
            beside(at: high, "below the caret")
            beside(at: low, "above the caret")
            besideNearTheBottom()
            besideACommandThatFillsTheScreen()
            besideOnceTheCaretMovesToWhereBothFit()
            besideAConversationReadBack()
            besideACommandThatMovesOn()
        }

        private static func besideNearTheBottom() {
            let panel = CandidatePanel(), kept = KeptCommandPanel.shared
            var command = column(["Add to Reminders"])
            command.input = PanelModel.Input(text: "@reminder", caret: 9)
            panel.show(command, anchor: high)
            let anchor = NSRect(x: screen.minX + 40, y: screen.minY + panel.frame.height + 10, width: 1, height: 20)
            panel.show(command, anchor: anchor)
            expect(panel.frame.maxY <= anchor.minY, "near the bottom: the command just fits below the caret")
            var list = column((1...9).map { "row \($0)" })
            list.commandPanel = command
            panel.show(list, anchor: anchor)
            guard let stays = kept.frame else { return expect(false, "near the bottom: the command's panel is kept") }
            expect(panel.frame.height > stays.height && (panel.frame.minY >= anchor.maxY || panel.frame.maxY <= anchor.minY),
                   "near the bottom: the taller list leaves the caret's line clear: \(panel.frame) / \(anchor)")
            panel.hide()
        }

        private static func besideACommandThatFillsTheScreen() {
            let panel = CandidatePanel(), kept = KeptCommandPanel.shared
            var command = column((1...80).map { "answer \($0)" })
            command.input = PanelModel.Input(text: "@improve", caret: 8)
            panel.show(command, anchor: high)
            panel.setFrame(NSRect(x: screen.minX, y: screen.minY, width: screen.width - 40, height: panel.frame.height), display: false)
            panel.show(command, anchor: high)
            let alone = panel.frame
            expect(alone.width >= screen.width - 40 && alone.height > screen.height - 120, "no room at all: the command fills the screen: \(alone)")
            var list = column(["gamma", "beta"])
            list.commandPanel = command
            for time in ["opened", "shown again"] {
                panel.show(list, anchor: high)
                expect(!kept.isShown && !kept.panel.isVisible, "no room at all, \(time): the list stands alone, over no command")
                expect(screen.contains(panel.frame) && panel.view.model.rows.count == 2, "no room at all, \(time): on the screen: \(panel.frame)")
                expect(panel.shows(list, anchor: high), "no room at all, \(time): shown as it would be shown again")
            }
            panel.show(column(["Translate"]), anchor: high)
            var small = column(["gamma"])
            small.commandPanel = column(["Translate"])
            panel.hide()
            panel.show(column(["Translate"]), anchor: high)
            panel.show(small, anchor: high)
            expect(kept.isShown, "room again: the command stays beside the list")
            panel.hide()
        }

        private static func besideOnceTheCaretMovesToWhereBothFit() {
            let panel = CandidatePanel(), kept = KeptCommandPanel.shared
            func height(_ model: PanelModel) -> CGFloat {
                panel.show(model, anchor: high)
                defer { panel.hide() }
                return panel.frame.height
            }
            func answers(_ count: Int) -> PanelModel { column((1...count).map { "answer \($0)" }) }
            var list = column(["gamma", "beta"])
            let listHeight = height(list), row = (height(answers(9)) - height(answers(5))) / 4
            let count = Int((screen.height - 36 - listHeight - height(answers(1))) / row) + 1
            let command = answers(count), slack = screen.height - 32 - height(command)
            let top = NSRect(x: screen.midX, y: screen.maxY - 20, width: 1, height: 20)
            let middle = top.offsetBy(dx: 0, dy: -(slack / 2).rounded(.down))
            panel.show(command, anchor: middle)
            panel.setFrame(NSRect(x: screen.minX, y: screen.minY, width: screen.width - 40, height: panel.frame.height), display: false)
            panel.show(command, anchor: middle)
            list.commandPanel = command
            panel.show(list, anchor: middle)
            expect(!kept.isShown && panel.shows(list, anchor: middle), "too little room over and under the command: the list alone: \(panel.frame)")
            expect(!panel.shows(list, anchor: top), "the caret moved: to be shown again")
            panel.show(list, anchor: top)
            guard let stays = kept.frame else { return expect(false, "the caret moved to where both fit: the command is back") }
            expect(kept.panel.isVisible && !panel.frame.intersects(stays) && screen.contains(panel.frame), "both fit: \(panel.frame) / \(stays)")
            expect(kept.panel.view.model.footer == command.footer && kept.panel.view.model.rows == command.rows, "the command back as it was")
            panel.show(list, anchor: middle)
            expect(!kept.isShown, "back to where they don't both fit: the list alone")
            panel.show(list, anchor: top)
            kept.giveWay(at: KeptCommandPanel.Place(anchor: top, visible: screen.insetBy(dx: 0, dy: 100), command: command, rows: 2))
            expect(!kept.isShown, "set up: alone, as on a smaller display")
            NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
            RunLoop.main.run(until: Date().addingTimeInterval(1))
            expect(kept.frame.map { !$0.intersects(panel.frame) } ?? false, "the display grew: the command is back")
            let placed = panel.frame, commandPlaced = kept.frame
            panel.setFrameOrigin(NSPoint(x: screen.maxX - 30, y: placed.minY))
            kept.panel.view.screenHeight = 200
            NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
            RunLoop.main.run(until: Date().addingTimeInterval(1))
            expect(kept.panel.view.screenHeight == screen.height && kept.frame == commandPlaced, "the command is as tall as this display lets it")
            expect(panel.frame == placed, "the display shrank under the list: back on it whole: \(panel.frame) / \(placed)")
            panel.show(list, anchor: middle)
            list.commandPanel = column(["Translate"])
            expect(!panel.shows(list, anchor: middle), "the command changed: to be shown again")
            panel.show(list, anchor: middle)
            expect(kept.frame.map { !$0.intersects(panel.frame) } ?? false, "the command got shorter where the caret was: it is back")
            list.commandPanel = command
            panel.show(list, anchor: middle)
            expect(!kept.isShown, "as tall as before: the list alone")
            panel.hide()
            expect(kept.gaveWayAt == nil && kept.panel.view.model == PanelModel(), "hidden while it stood alone: nothing typed is kept")
        }

        private static func besideACommandThatMovesOn() {
            let panel = CandidatePanel(), kept = KeptCommandPanel.shared
            for (before, now, shown) in [(PanelModel.Status.hint("Tap ⌥"), PanelModel.Status.none, PanelModel.Status.hint("Tap ⌥")),
                                         (.loading("Asking…"), .none, .none), (.loading("Asking…"), .error("Offline"), .error("Offline"))] {
                var command = column(["Translate"]), list = column(["gamma"])
                command.status = before
                panel.show(command, anchor: high)
                command.status = now
                list.commandPanel = command
                panel.show(list, anchor: high)
                expect(kept.panel.view.model.status == shown, "\(before), then \(now): \(kept.panel.view.model.status)")
                panel.hide()
            }
        }

        private static func besideAConversationReadBack() {
            let panel = CandidatePanel(), kept = KeptCommandPanel.shared, talk = chat(rounds: 40)
            panel.show(talk, anchor: high)
            panel.view.scrollRows(by: -300)
            let read = panel.view.rowsShift
            var list = column(["gamma", "beta"])
            list.commandPanel = talk
            panel.show(list, anchor: high)
            expect(kept.isShown && kept.panel.view.rowsShift == read, "a conversation read back: it stays there: \(kept.panel.view.rowsShift) / \(read)")
            panel.show(talk, anchor: high)
            expect(panel.view.rowsShift == read && read < panel.view.overflow, "closed: still there: \(panel.view.rowsShift) / \(read)")
            panel.show(list, anchor: high)
            kept.panel.view.scrollRows(by: -100)
            let further = kept.panel.view.rowsShift
            panel.show(talk, anchor: high)
            expect(further < read && panel.view.rowsShift == further, "read further beside the list, then closed: there: \(panel.view.rowsShift) / \(further)")
            panel.hide()
        }

        private static func inputLine(_ panel: CandidatePanel) -> CGFloat? {
            panel.view.inputFrame.map { panel.frame.maxY - $0.minY }
        }

        private static func beside(at anchor: NSRect, _ place: String) {
            let panel = CandidatePanel(), kept = KeptCommandPanel.shared
            var command = column(["Add to Reminders", "Translate"])
            command.input = PanelModel.Input(text: "@reminder tomorrow at 3", caret: 23)
            command.showsSettings = true
            panel.show(command, anchor: anchor)
            let alone = panel.frame, line = inputLine(panel)
            expect(!kept.isShown && line != nil, "\(place), no list: one panel")

            var quiet = command
            (quiet.highlighted, quiet.footer) = (nil, "")
            var list = column(["gamma", "beta"])
            list.commandPanel = quiet
            panel.show(list, anchor: anchor)
            guard let stays = kept.frame else { return expect(false, "\(place): the command's panel is kept") }
            expect(kept.panel.isVisible && kept.panel.view.model.input == command.input, "\(place): what was typed is still shown")
            expect(kept.panel.view.model.footer == command.footer, "\(place): its footer stays, dimmed")
            expect(panel.view.ringView == nil && kept.panel.view.ringView.map { $0.alphaValue < 1 && !$0.isMoving } ?? false,
                   "\(place): the settings button's ring dims with it and stands still")
            expect(stays == alone && inputLine(kept.panel) == line, "\(place): it didn't move: \(stays) / \(alone)")
            expect(!panel.frame.intersects(stays) && !panel.frame.intersects(anchor), "\(place): the list covers neither: \(panel.frame) / \(stays)")
            expect(panel.view.model.rows.map(\.text) == ["gamma", "beta"], "\(place): the panel with the keys is the list")
            let first = panel.frame
            list.highlighted = 1
            panel.show(list, anchor: anchor)
            expect(panel.frame == first && kept.frame == stays, "\(place): choosing a row moves neither")
            expect(panel.shows(list, anchor: anchor), "\(place): shown as it would be shown again")

            panel.show(command, anchor: anchor)
            expect(!kept.isShown && !kept.panel.isVisible && panel.frame == alone, "\(place), closed: the command where it was: \(panel.frame) / \(alone)")
            expect(panel.view.ringView?.alphaValue == 1, "\(place), closed: its settings button is bright again")
            panel.show(list, anchor: anchor)
            panel.hide()
            expect(!kept.isShown && !kept.panel.isVisible, "\(place), hidden: both go")
            expect(kept.panel.view.model == PanelModel() && panel.view.model.commandPanel == nil, "\(place), hidden: nothing typed is kept")
        }
    }

    @main struct LayoutMain {
        @MainActor static func main() {
            let scenario = CommandLine.arguments.dropFirst().first ?? ""
            _ = NSApplication.shared
            NSApp.setActivationPolicy(.prohibited)
            // A conversation as it ships (review of 0.7.8): drawn as a chat, as the input method sets it.
            CandidateView.chatLook = ChatPanelLook()
            switch scenario {
            case "below": Layout.run(above: false)
            case "above": Layout.run(above: true)
            case "selection": Layout.selection()
            case "steady": Layout.steady()
            case "words": Layout.words()
            case "width": Layout.width()
            case "row": Layout.row()
            case "conversation": Layout.conversation()
            case "handoff": Layout.handoff()
            case "detail": Layout.detail()
            case "beside": Layout.beside()
            case "tall": Layout.tall()
            case "accessibility": Layout.accessibility()
            case "bars": Layout.bars()
            case "caret": Layout.caret()
            case "caretwrap": Layout.caretWrapped()
            default:
                print("unknown scenario \(scenario)")
                exit(2)
            }
            print("\(Check.failures == 0 ? "LAYOUT PASS" : "LAYOUT FAIL") \(scenario): \(Check.checks) checks, \(Check.failures) failures")
            exit(Check.failures == 0 ? 0 : 1)
        }
    }
    """#
}
