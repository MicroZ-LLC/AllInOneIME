import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized)
struct DesignFixesPanelAcceptanceTests {
    @Test func openRowsShowAWindowOfWholePagesThatMovesOnlyAsFarAsNeeded() throws { try DesignFixesChild.run("window") }

    @Test func openRowsShowNeverFewerThanTwoPages() throws { try DesignFixesChild.run("two") }

    @Test func pagesOfSeveralLinesAreSetApartAndOneLinePagesAreNot() throws { try DesignFixesChild.run("apart") }

    @Test func aCandidatesTextStandsStillAsTheHighlightChangesRows() throws { try DesignFixesChild.run("still") }

    @Test func theFooterDrawsDownMoreWithAKeyCap() throws { try DesignFixesChild.run("more") }

    @Test func aSymbolInTheIconSlotReadsInTheDark() throws { try DesignFixesChild.run("glyph") }

    @Test(arguments: ["note-plain", "note-chat"])
    func aWarningNeverBreaksInside(_ scenario: String) throws { try DesignFixesChild.run(scenario) }

    @Test(arguments: ["orange-plain", "orange-chat"])
    func theOrangeMarkReadsOnItsRow(_ scenario: String) throws { try DesignFixesChild.run(scenario) }

    @Test func theFollowUpPlaceholderReadsAndStaysWeakerThanTyping() throws { try DesignFixesChild.run("placeholder") }

    @Test func aClipboardRowsGreyTextIsNeverCutAndStandsEightPointsAfterIt() throws { try DesignFixesChild.run("clipboard-rows") }

    @Test(arguments: ["clean-width-below", "clean-width-above"])
    func theCleanSwitchKeepsTheWidthAndTheEdgeAtTheCaret(_ scenario: String) throws { try DesignFixesChild.run(scenario) }

    @Test func theCleanSwitchNeverRemovesThePreview() throws { try DesignFixesChild.run("clean-preview") }
}

private enum DesignFixesChild {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    static func run(_ scenario: String) throws {
        let executable = try compiled.get()
        let log = TestScratch.temporary("design-fixes-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close(); try? FileManager.default.removeItem(at: log) }
        let process = Process()
        process.executableURL = executable
        process.arguments = [scenario]
        process.currentDirectoryURL = repository
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(120)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
            throw Failure("\(scenario) timed out")
        }
        try handle.synchronize()
        let output = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        #expect(process.terminationStatus == 0 && output.contains("DESIGN PASS \(scenario)"), "\(output)")
    }

    static func compile() throws -> URL {
        let scratch = TestScratch.temporary("design-fixes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("Main.swift")
        try program.write(to: main, atomically: true, encoding: .utf8)
        let sources = ["CandidatePanel.swift", "CandidatePanel+Cells.swift", "CandidatePanel+Chat.swift",
                       "CandidatePanel+ChatSelection.swift", "CandidatePanel+ChatContinue.swift", "CommandIcons.swift",
                       "LiveSettings.swift", "TextPreview.swift", "ImagePreview.swift"]
            .map { repository.appendingPathComponent("Sources/AllInOneIME/" + $0).path }
        let executable = scratch.appendingPathComponent("design")
        let result = try SourceCompiler.compile(repository: repository, sources: sources + [main.path],
                                                executable: executable, parseAsLibrary: true, timeout: 600)
        guard result.status == 0 else { throw Failure(result.output) }
        return executable
    }

    static let program = #"""
    import AllInOneIMECore
    import AllInOneIMEMac
    import AllInOneIMETestSupport
    import AppKit
    import Foundation
    import os

    let log = Logger(subsystem: "design-fixes-tests", category: "panel")

    enum ClipboardHistoryShared {
        static func keptImage(thumbnail path: String) -> (image: ClipboardHistoryImage, file: URL)? { nil }
    }

    typealias Row = PanelModel.Row

    @MainActor enum Check {
        static var failures = 0
        static func expect(_ condition: Bool, _ message: @autoclosure () -> String) {
            if !condition { failures += 1; if failures <= 12 { print("FAIL: \(message())") } }
        }

        static let digits = ["一", "二", "三", "四", "五", "六"]

        static func open(_ lines: [Int], current: Int) -> PanelModel {
            var rows: [Row] = []
            var ranges: [Range<Int>] = []
            for (page, count) in lines.enumerated() {
                let start = rows.count
                for place in 0..<5 {
                    let tail = digits[page] + digits[place]
                    let text = count == 1 ? tail : count == 2 ? "很长的候选" + tail : "这个候选词真的非常长" + tail
                    rows.append(Row(label: page == current ? String(place + 1) : "", text: text, kind: .candidate))
                }
                ranges.append(start..<rows.count)
            }
            var model = PanelModel(rows: rows, highlighted: current * 5, footer: "← → move · Esc less",
                                   detail: "page \(current + 1)", horizontal: true)
            model.lines = ranges
            model.line = current
            return model
        }

        static func measuredLines(_ view: CandidateView, _ page: Int) -> Int {
            Set((page * 5..<page * 5 + 5).compactMap { view.shownRowFrame($0).map { Int($0.midY.rounded()) / 6 } }).count
        }

        static func shown(_ view: CandidateView, _ name: String) -> [Int] {
            let pages = view.model.lines.count
            return (0..<pages).filter { page in
                let count = (page * 5..<page * 5 + 5).filter { (view.shownRowFrame($0)?.height ?? 0) > 0 }.count
                expect(count == 0 || count == 5, "\(name): page \(page) shows \(count) of its 5 candidates")
                return count > 0
            }
        }

        static func followsWhatIsShown(_ view: CandidateView, _ pages: [Int], _ name: String) {
            let cells = Set(pages.flatMap { Array($0 * 5..<$0 * 5 + 5) })
            let spoken = (view.accessibilityChildren() ?? []).compactMap { $0 as? NSAccessibilityElement }
                .filter { $0.accessibilityRole() == .row }
            expect(spoken.count == cells.count, "\(name): VoiceOver has \(spoken.count) rows, \(cells.count) are shown")
            var hit: Set<Int> = []
            var y: CGFloat = 1
            while y < view.contentSize.height {
                var x: CGFloat = 1
                while x < view.contentSize.width {
                    if let index = view.row(at: NSPoint(x: x, y: y)) { hit.insert(index) }
                    x += 9
                }
                y += 5
            }
            expect(hit == cells, "\(name): clicks reach \(hit.sorted()), shown \(cells.sorted())")
        }

        static func view(_ model: PanelModel, in view: CandidateView = CandidateView()) -> CandidateView {
            view.model = model
            view.frame = NSRect(origin: .zero, size: view.contentSize)
            return view
        }

        static func window() {
            let panel = CandidateView()
            let steps: [(Int, [Int])] = [(0, [0, 1]), (1, [0, 1]), (2, [1, 2]), (3, [2, 3]), (4, [3, 4]), (3, [3, 4]),
                                         (2, [2, 3]), (1, [1, 2]), (0, [0, 1])]
            for (current, pages) in steps {
                _ = view(open([2, 2, 2, 2, 2], current: current), in: panel)
                let name = "two-line pages, page \(current) current"
                let found = shown(panel, name)
                expect(found == pages, "\(name): shows pages \(found), expected \(pages)")
                if found == pages {
                    for page in pages { expect(measuredLines(panel, page) == 2, "\(name): page \(page) wraps to 2 lines") }
                    followsWhatIsShown(panel, pages, name)
                }
            }
            let short = view(open([1, 1, 1, 1, 1], current: 1))
            expect(shown(short, "one-line pages") == [0, 1, 2, 3, 4], "five one-line pages all show")
            let mixed = view(open([2, 1, 1, 1, 2], current: 1))
            expect(shown(mixed, "mixed pages") == [0, 1, 2, 3], "5 lines of 2+1+1+1: \(shown(mixed, "mixed pages"))")
            let five = view(open([2, 2, 2, 2, 2], current: 0)).contentSize.height
            let two = view(open([2, 2], current: 0)).contentSize.height
            expect(abs(five - two) <= 1, "hidden pages take no height: \(five) with five pages, \(two) with the two shown")
        }

        static func two() {
            let tall = view(open([3, 3, 3, 3], current: 1))
            let found = shown(tall, "three-line pages")
            expect(found == [0, 1], "three-line pages show \(found), expected the first two")
            expect(measuredLines(tall, 0) == 3, "page 0 wraps to 3 lines, \(measuredLines(tall, 0))")
        }

        static func apart() {
            for (name, lines, separated) in [("two-line", [2, 2], true), ("one two-line page among one-line", [2, 1, 1], true),
                                             ("one-line", [1, 1, 1, 1, 1], false)] {
                let panel = view(open(lines, current: 0))
                panel.appearance = NSAppearance(named: .aqua)
                expect(shown(panel, name) == Array(lines.indices), "\(name): every page shows")
                let bitmap = Bitmap(panel)
                for page in 1..<lines.count {
                    let above = (page * 5 - 5..<page * 5).compactMap { panel.rowFrame($0)?.maxY }.max() ?? 0
                    let below = (page * 5..<page * 5 + 5).compactMap { panel.rowFrame($0)?.minY }.min() ?? 0
                    let gap = below - above
                    if separated {
                        expect(gap >= 5.9 && gap <= 8.6, "\(name): \(gap) pt between pages \(page - 1) and \(page), expected 6")
                    } else {
                        expect(abs(gap - CandidateView.Metrics.cellLineSpacing) < 0.6, "\(name): \(gap) pt between pages, as now")
                    }
                    if page == 1 { continue }
                    expect(bitmap.hairline(from: above, to: below) == separated,
                           "\(name): a hairline between pages \(page - 1) and \(page) is \(separated ? "missing" : "drawn")")
                }
                if lines == [2, 2] {
                    let above = (0..<5).compactMap { panel.rowFrame($0)?.maxY }.max() ?? 0
                    let below = (5..<10).compactMap { panel.rowFrame($0)?.minY }.min() ?? 0
                    expect(bitmap.hairline(from: above + 2.5, to: below), "\(name): no hairline between the two pages")
                }
            }
        }

        static func still() {
            for lines in [[1, 1, 1, 1, 1], [2, 2]] {
                let panel = CandidateView()
                var first: [NSRect] = [], texts: [CGFloat] = []
                for current in lines.indices {
                    _ = view(open(lines, current: current), in: panel)
                    let frames = panel.rowLayouts.map(\.frame), found = panel.rowLayouts.map(\.textFrame.minX)
                    if current == 0 {
                        (first, texts) = (frames, found)
                        continue
                    }
                    expect(found.count == texts.count && zip(found, texts).allSatisfy { abs($0 - $1) < 0.5 },
                           "lines \(lines), page \(current) current: texts moved sideways from \(texts.prefix(10)) to \(found.prefix(10))")
                    expect(frames.count == first.count && zip(frames, first).allSatisfy { abs($0.minX - $1.minX) < 0.5 && abs($0.width - $1.width) < 0.5 },
                           "lines \(lines), page \(current) current: cells moved or resized")
                }
                if lines.allSatisfy({ $0 == 1 }) {
                    for column in 0..<5 {
                        let xs = lines.indices.map { panel.rowLayouts[$0 * 5 + column].textFrame.minX }
                        expect(xs.allSatisfy { abs($0 - xs[0]) < 0.5 }, "column \(column) doesn't line up: \(xs)")
                    }
                }
            }
        }

        static func more() {
            let rows = (1...5).map { Row(label: String($0), text: "你好", kind: .candidate) }
            for word in ["more", "更多"] {
                var model = PanelModel(rows: rows, highlighted: 0, footer: "⏎ insert", horizontal: true)
                let without = view(model).footerWidth()
                model.detail = "↓ " + word
                let with = view(model).footerWidth()
                let hint = CandidateView.hintWidth(PanelModel.Hint("↓", word))
                expect(with - without >= hint + 12 && with - without <= hint + 18,
                       "↓ \(word) takes \(with - without) pt in the footer; a key cap and a word take \(hint) and the gap")
            }
        }

        static func glyph() {
            for dark in [false, true] {
                var row = Row(label: "1", text: "rightwards arrow", kind: .candidate)
                row.icon = IconToken(.emoji("→", fallback: .command), color: .gray)
                let panel = view(PanelModel(rows: [row]))
                panel.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                guard let frame = panel.rowLayouts.first?.iconFrame else { return expect(false, "no icon slot") }
                expect(frame.width == CandidateView.Metrics.iconSize, "the icon's box, \(frame)")
                let found = Bitmap(panel).strongest(frame)
                expect(found >= 3, "\(dark ? "dark" : "light"): the symbol's contrast is \(found)")
            }
        }

        static func single(_ row: Row, chat: Bool, highlighted: Bool) -> PanelModel {
            var row = row
            var rows: [Row] = [row]
            if chat {
                row.chatLine = .version
                rows = [row, Row(label: "2", text: "other", kind: .translation, chatLine: .version)]
            } else {
                rows = [row, Row(label: "2", text: "other", kind: .translation)]
            }
            var model = PanelModel(rows: rows, highlighted: highlighted ? 0 : 1)
            if chat {
                model.transcript = true
                model.chat = PanelModel.Chat(title: "AI", current: 0, placeholder: "Follow up…")
            }
            return model
        }

        static func note(chat: Bool) {
            var sameLine = 0, nextLine = 0
            for count in stride(from: 8, through: 80, by: 2) {
                let text = String(repeating: "word ", count: count) + "end"
                var row = Row(label: "1", text: text, kind: .translation)
                row.marks = PanelModel.RowMarks(changed: [], note: "3 pm → 4 pm → 5 pm → 6 pm")
                let panel = view(single(row, chat: chat, highlighted: false))
                panel.appearance = NSAppearance(named: .aqua)
                guard let layout = panel.rowLayouts.first else { return expect(false, "no row") }
                let bitmap = Bitmap(panel)
                let lines = bitmap.orangeLines(layout.frame)
                expect(lines.count == 1, "\(count) words: the warning is on \(lines.count) lines")
                guard lines.count == 1, let found = lines.first else { continue }
                let left = NSRect(x: layout.textFrame.minX, y: found.minY, width: max(0, found.minX - layout.textFrame.minX - 2),
                                  height: found.height)
                if left.width > 4, bitmap.strongest(left) > 3 {
                    sameLine += 1
                } else {
                    nextLine += 1
                    expect(found.minX >= layout.textFrame.minX - 1 && found.minX <= layout.textFrame.minX + 3,
                           "\(count) words: the warning starts at \(found.minX), the text at \(layout.textFrame.minX)")
                }
            }
            expect(sameLine > 0 && nextLine > 0, "both cases seen: \(sameLine) after the text, \(nextLine) on a line of its own")
            var row = Row(label: "1", text: "see you then", kind: .translation)
            row.marks = PanelModel.RowMarks(changed: [], note: String(repeating: "一二三四五六七八九十", count: 8) + " → 十")
            let panel = view(single(row, chat: chat, highlighted: false))
            panel.appearance = NSAppearance(named: .aqua)
            guard let layout = panel.rowLayouts.first else { return expect(false, "no row") }
            let lines = Bitmap(panel).orangeLines(layout.frame)
            expect(lines.count == 1, "a warning longer than a line is on \(lines.count) lines, expected one, cut")
            expect(lines.allSatisfy { $0.maxX <= layout.frame.maxX }, "the cut warning stays inside the row")
        }

        static func orange(chat: Bool) {
            let text = "see you on Wednesday then"
            var row = Row(label: "1", text: text, kind: .translation)
            row.marks = PanelModel.RowMarks(changed: [], warned: [11..<20])
            for dark in [false, true] {
                for highlighted in [false, true] {
                    let panel = view(single(row, chat: chat, highlighted: highlighted))
                    panel.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                    guard let layout = panel.rowLayouts.first else { return expect(false, "no row") }
                    let name = "\(dark ? "dark" : "light"), \(highlighted ? "highlighted" : "not highlighted")"
                    let bitmap = Bitmap(panel)
                    guard let found = bitmap.commonOrange(layout.frame) else { expect(false, "\(name): no orange"); continue }
                    let behind = bitmap.color(NSPoint(x: layout.textFrame.minX - 3, y: layout.textFrame.midY))
                    let ratio = Bitmap.contrast(found, behind)
                    expect(ratio >= 4.45, "\(name): the orange is \(ratio):1 against its row")
                }
            }
        }

        static func placeholder() {
            CandidateView.chatLook = ChatPanelLook()
            for dark in [false, true] {
                for said in ["Follow up…", "接着说…"] {
                    var ratios: [Double] = []
                    for typed in [false, true] {
                        var model = PanelModel(rows: [Row(label: "", text: "A: ok", kind: .translation,
                                                          chatLine: .answer(badge: "AI", prefix: "A: "))],
                                               input: PanelModel.Input(prompt: "", text: typed ? said : "", caret: 0))
                        model.transcript = true
                        model.chat = PanelModel.Chat(title: "AI", current: 0, placeholder: said)
                        let panel = view(model)
                        panel.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                        guard var frame = panel.inputFrame else { return expect(false, "no follow-up line") }
                        let caret = CandidateView.width("▏", CandidateView.Fonts.candidate) + 2
                        frame.origin.x += caret
                        frame.size.width = 120
                        ratios.append(Bitmap(panel).strongest(frame))
                    }
                    let name = "\(dark ? "dark" : "light") \(said)"
                    expect(ratios[0] >= 2.95, "\(name): the placeholder is \(ratios[0]):1")
                    expect(ratios[0] < ratios[1] - 1, "\(name): the placeholder \(ratios[0]) isn't weaker than typed text \(ratios[1])")
                }
            }
        }

        static func clipboardRows() {
            let texts = ["短", String(repeating: "很长的剪贴内容啊", count: 3) + "很长的", String(repeating: "很长的剪贴内容啊", count: 4),
                         String(repeating: "很长的剪贴内容啊", count: 7), String(repeating: "很长的剪贴内容啊", count: 10) + "…",
                         String(repeating: "clipboard text ", count: 6)]
            let grey = "1204 chars · 5 min. ago"
            for chosen in texts.indices {
                let rows = texts.map { Row(label: "", text: $0, comment: grey, kind: .candidate, fullText: $0) }
                let panel = view(PanelModel(rows: rows, highlighted: chosen))
                let height = panel.rowFrame(0)?.height ?? 0
                for index in texts.indices {
                    let name = "row \(index) (\(texts[index].count) characters), row \(chosen) chosen"
                    expect(abs((panel.rowFrame(index)?.height ?? 0) - height) < 0.5, "\(name): more than one line")
                    guard let parts = panel.restParts(index), let after = parts.description, let frame = panel.rowFrame(index) else {
                        expect(false, "\(name): no grey text beside the row's own")
                        continue
                    }
                    expect(parts.descriptionText == grey, "\(name): the grey text reads \(parts.descriptionText ?? "-")")
                    expect(after.maxX <= frame.maxX - CandidateView.Metrics.rowInsetX + 0.5, "\(name): the grey text runs out of the row")
                    if index == chosen || index < 5 {
                        let gap = after.minX - parts.primary.maxX
                        expect(abs(gap - 8) <= 1, "\(name): \(gap) pt between the text and the grey text")
                    }
                }
            }
        }

        static let fenced = "```\nlet greeting = makeGreeting(for: user, title: true, style: .formal)\n```"
        static let short = "```\nx = 1\n```"

        static func clipboard() -> FakeHost {
            let composer = Composer()
            composer.setInputMode(.english)
            let host = FakeHost(services: SessionServices(loadSettings: { .default }), composer: composer)
            host.clipboardNow = Date(timeIntervalSince1970: 1_000_000)
            host.clipboardHistory = [short, fenced].enumerated().map { index, text in
                ClipboardHistoryItem(text: text, copiedAt: host.clipboardNow.addingTimeInterval(-Double(index + 1) * 60))
            }
            host.clipboard = .text(short)
            host.keepClipboardHistory()
            host.focus()
            _ = host.press(FakeHost.controlV)
            return host
        }

        static func tap(_ host: FakeHost, at time: Double) {
            let down: Modifiers = [.option, Modifiers.side(.left, of: .option)]
            _ = host.modifiers(ModifierChange(key: .modifier(.option, .left), modifiers: down, timestamp: time))
            _ = host.modifiers(ModifierChange(key: .modifier(.option, .left), modifiers: [], timestamp: time + 0.1))
        }

        static func cleanWidth(above: Bool) {
            let host = clipboard()
            let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let anchor = NSRect(x: screen.minX + 200, y: above ? screen.minY + 10 : screen.maxY - 60, width: 1, height: 20)
            guard let original = host.panel else { return expect(false, "⌃V opens the history") }
            let panel = CandidatePanel()
            panel.show(original, anchor: anchor)
            let before = panel.frame
            for (round, time) in [1.0, 3.0, 5.0].enumerated() {
                tap(host, at: time)
                guard let model = host.panel else { return expect(false, "the history stays open") }
                expect((model.rows.map(\.text) != original.rows.map(\.text)) == (round % 2 == 0), "tap \(round + 1) switches the rows")
                panel.show(model, anchor: anchor)
                expect(abs(panel.frame.width - before.width) < 0.5, "tap \(round + 1): the width went from \(before.width) to \(panel.frame.width)")
                expect(abs(panel.frame.minX - before.minX) < 0.5, "tap \(round + 1): the panel moved sideways")
                let edge = above ? (panel.frame.minY, before.minY) : (panel.frame.maxY, before.maxY)
                expect(abs(edge.0 - edge.1) < 0.5, "tap \(round + 1): the edge at the caret moved from \(edge.1) to \(edge.0)")
            }
            panel.hide()
        }

        static func cleanPreview() {
            let host = clipboard()
            guard let original = host.panel else { return expect(false, "⌃V opens the history") }
            let panel = view(original)
            let before = original.rows.indices.map { ImagePreview.previewedText(of: panel, $0) }
            expect(before == [short, fenced], "both originals have a preview: \(before)")
            tap(host, at: 1)
            guard let cleaned = host.panel else { return expect(false, "the history stays open") }
            _ = view(cleaned, in: panel)
            let after = cleaned.rows.indices.map { ImagePreview.previewedText(of: panel, $0) }
            expect(cleaned.rows.map(\.text) != original.rows.map(\.text), "the tap cleans the rows")
            for index in after.indices {
                expect(after[index] != nil, "row \(index): the preview is gone after ⌥")
                expect(after[index]?.contains("```") == false, "row \(index): the preview shows \(after[index] ?? "-")")
            }
            tap(host, at: 3)
            guard let back = host.panel else { return expect(false, "the history stays open") }
            _ = view(back, in: panel)
            expect(back.rows.indices.map { ImagePreview.previewedText(of: panel, $0) } == before, "the second tap brings the originals back")
        }
    }

    @MainActor struct Bitmap {
        typealias RGB = (Double, Double, Double)
        let rep: NSBitmapImageRep
        static let scale: CGFloat = 2

        init(_ view: CandidateView) {
            let size = view.contentSize
            view.frame = NSRect(origin: .zero, size: size)
            let made = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * Self.scale),
                                        pixelsHigh: Int(size.height * Self.scale), bitsPerSample: 8, samplesPerPixel: 4,
                                        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            rep = made.retagging(with: .sRGB) ?? made
            rep.size = size
            view.cacheDisplay(in: view.bounds, to: rep)
        }

        func pixel(_ x: Int, _ y: Int) -> RGB {
            let at = min(max(y, 0), rep.pixelsHigh - 1) * rep.bytesPerRow + min(max(x, 0), rep.pixelsWide - 1) * 4
            let data = rep.bitmapData!
            let alpha = max(Double(data[at + 3]), 1)
            return (Double(data[at]) / alpha, Double(data[at + 1]) / alpha, Double(data[at + 2]) / alpha)
        }

        func color(_ point: NSPoint) -> RGB { pixel(Int(point.x * Self.scale), Int(point.y * Self.scale)) }

        static func luminance(_ rgb: RGB) -> Double {
            func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(rgb.0) + 0.7152 * linear(rgb.1) + 0.0722 * linear(rgb.2)
        }

        static func contrast(_ a: RGB, _ b: RGB) -> Double {
            let (x, y) = (luminance(a), luminance(b))
            return (max(x, y) + 0.05) / (min(x, y) + 0.05)
        }

        static func key(_ rgb: RGB) -> Int { Int(rgb.0 * 255) << 16 | Int(rgb.1 * 255) << 8 | Int(rgb.2 * 255) }

        func each(_ area: NSRect, _ body: (Int, Int, RGB) -> Void) {
            for y in Int(area.minY * Self.scale)..<Int(area.maxY * Self.scale) where y >= 0 && y < rep.pixelsHigh {
                for x in Int(area.minX * Self.scale)..<Int(area.maxX * Self.scale) where x >= 0 && x < rep.pixelsWide {
                    body(x, y, pixel(x, y))
                }
            }
        }

        func strongest(_ area: NSRect) -> Double {
            var seen: [Int: (count: Int, color: RGB)] = [:]
            each(area) { _, _, rgb in seen[Self.key(rgb), default: (0, rgb)].count += 1 }
            guard let behind = seen.values.max(by: { $0.count < $1.count })?.color else { return 1 }
            return seen.values.map { Self.contrast($0.color, behind) }.max() ?? 1
        }

        static func isOrange(_ rgb: RGB) -> Bool { rgb.0 - rgb.2 > 0.25 && rgb.0 > rgb.1 + 0.08 && rgb.1 >= rgb.2 - 0.02 }

        func commonOrange(_ area: NSRect) -> RGB? {
            var seen: [Int: (count: Int, color: RGB)] = [:]
            each(area) { _, _, rgb in if Self.isOrange(rgb) { seen[Self.key(rgb), default: (0, rgb)].count += 1 } }
            return seen.values.max { $0.count < $1.count }?.color
        }

        func orangeLines(_ area: NSRect) -> [NSRect] {
            var rows: [Int: (Int, Int)] = [:]
            each(area) { x, y, rgb in
                guard Self.isOrange(rgb) else { return }
                let found = rows[y] ?? (x, x)
                rows[y] = (min(found.0, x), max(found.1, x))
            }
            var lines: [(top: Int, bottom: Int, left: Int, right: Int)] = []
            for y in rows.keys.sorted() {
                let (left, right) = rows[y]!
                if let last = lines.last, y - last.bottom <= 6 {
                    lines[lines.count - 1] = (last.top, y, min(last.left, left), max(last.right, right))
                } else {
                    lines.append((y, y, left, right))
                }
            }
            return lines.map {
                NSRect(x: CGFloat($0.left) / Self.scale, y: CGFloat($0.top) / Self.scale,
                       width: CGFloat($0.right - $0.left + 1) / Self.scale, height: CGFloat($0.bottom - $0.top + 1) / Self.scale)
            }
        }

        func hairline(from top: CGFloat, to bottom: CGFloat) -> Bool {
            let left = Int(20 * Self.scale), right = rep.pixelsWide - Int(20 * Self.scale)
            let first = Int((top * Self.scale).rounded(.up)), end = Int(bottom * Self.scale)
            guard first < end else { return false }
            for y in first..<end {
                let behind = Self.luminance(pixel(Int(3 * Self.scale), y))
                let marked = (left..<right).filter { abs(Self.luminance(pixel($0, y)) - behind) > 0.02 }.count
                if Double(marked) > 0.9 * Double(right - left) { return true }
            }
            return false
        }
    }

    @main struct DesignMain {
        @MainActor static func main() {
            _ = NSApplication.shared
            NSApp.setActivationPolicy(.prohibited)
            CandidatePanel.invisible = true
            CandidateView.chatLook = ChatPanelLook()
            let scenario = CommandLine.arguments.dropFirst().first ?? ""
            switch scenario {
            case "window": Check.window()
            case "two": Check.two()
            case "apart": Check.apart()
            case "still": Check.still()
            case "more": Check.more()
            case "glyph": Check.glyph()
            case "note-plain": Check.note(chat: false)
            case "note-chat": Check.note(chat: true)
            case "orange-plain": Check.orange(chat: false)
            case "orange-chat": Check.orange(chat: true)
            case "placeholder": Check.placeholder()
            case "clipboard-rows": Check.clipboardRows()
            case "clean-width-below": Check.cleanWidth(above: false)
            case "clean-width-above": Check.cleanWidth(above: true)
            case "clean-preview": Check.cleanPreview()
            default: Check.expect(false, "unknown scenario \(scenario)")
            }
            print(Check.failures == 0 ? "DESIGN PASS \(scenario)" : "DESIGN FAIL \(scenario): \(Check.failures) failures")
            exit(Check.failures == 0 ? 0 : 1)
        }
    }
    """#
}
