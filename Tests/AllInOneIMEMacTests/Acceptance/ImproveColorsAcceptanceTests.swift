import AllInOneIMECore
import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized)
struct ImproveColorsAcceptanceTests {
    static let panels = ["plain", "chat"]
    @Test(arguments: panels)
    func aChangedWordIsGreenAndBoldWithNoLine(_ panel: String) throws { try ImproveColorsChild.child.holds("changed", panel) }

    @Test(arguments: panels)
    func aWarnedWordIsOrangeBoldAndUnderlined(_ panel: String) throws { try ImproveColorsChild.child.holds("warned", panel) }

    @Test(arguments: panels)
    func orangeWinsOverGreen(_ panel: String) throws { try ImproveColorsChild.child.holds("both", panel) }

    @Test(arguments: panels)
    func theNoteIsOrangeAfterTheText(_ panel: String) throws { try ImproveColorsChild.child.holds("note", panel) }

    @Test(arguments: panels)
    func aRowWithNoMarksHasNoGreenAndNoOrange(_ panel: String) throws { try ImproveColorsChild.child.holds("unmarked", panel) }

    @Test(arguments: panels)
    func aMarkedRowShowsAllItsWordsAfterTheSameTextWithoutMarks(_ panel: String) throws { try ImproveColorsChild.child.holds("again", panel) }

    @Test func whatIsInsertedIsThePlainText() throws {
        let server = "improve-colors-\(UUID().uuidString.lowercased()).test"
        let versions = ["I will see you at 4pm on Tuesday.", "I look forward to seeing you at 3pm on Tuesday.", "See you Tuesday at 3pm."]
        TMAccStub.enqueue(server, .answer("```drafts\n" + versions.joined(separator: "\n---\n") + "\n```"))
        var config = Config.default
        config.uiLanguage = "en"
        config.setOrder([Language.chinese, .english])
        config.provider = .anthropic
        config.anthropic.baseURL = "https://\(server)"
        config.outputLanguages = [.english]
        let settings = config
        let converter = Converter(client: BedrockClient(session: TMAccStub.session()), loadConfig: { settings },
                                  loadKey: { _, _ in "sk-test" }, loadJargon: { _ in [] })
        var services = SessionServices(converter: converter, loadSettings: { settings })
        services.levelOne = { .engine(FakeEngine()) }
        let host = FakeHost(services: services)
        host.focus()
        host.composer.setInputMode(.english)
        host.type("@improve I will see you at 3pm on Tuesday.")
        host.press(FakeHost.enter)
        try #require(host.settle { host.composer.phase == .choosing && host.panel != nil }, "no versions on screen")

        let rows = try #require(host.panel).rows
        let row = try #require(rows.first { $0.text == versions[0] }, "\(rows.map(\.text))")
        let marks = try #require(row.marks, "the changed time has no mark")
        #expect(marks.note == "3pm → 4pm")
        #expect(marks.warned.map { String(Array(row.text)[$0]) } == ["4pm"])
        #expect(rows.first { $0.text == versions[1] }?.marks?.changed.isEmpty == false)
        host.press(KeyEvent(keyCode: 0, characters: row.label))
        #expect(host.settle { !host.document.isEmpty }, "the row's digit \(row.label) inserts it")
        #expect(host.document == versions[0])
    }
}

private enum ImproveColorsChild {
    static let child = RuleChild(of: "CandidatePanel.swift", "CandidatePanel+Cells.swift", "CandidatePanel+Chat.swift", "CandidatePanel+ChatSelection.swift",
                                 "CandidatePanel+ChatContinue.swift", "CommandIcons.swift", "LiveSettings.swift", program: program)

    static let program = #"""
    import AllInOneIMECore
    import AppKit
    \#(RuleChild.reporting)
    typealias RGB = (red: Double, green: Double, blue: Double)
    typealias Marks = PanelModel.RowMarks

    enum Hue: String {
        case green, orange

        func matches(_ rgb: RGB) -> Bool {
            switch self {
            case .green: return rgb.green > rgb.red + 0.12 && rgb.green > rgb.blue + 0.08
            case .orange: return rgb.red > rgb.blue + 0.25 && rgb.red > rgb.green + 0.08 && rgb.green >= rgb.blue - 0.02
            }
        }
    }

    struct Look {
        var chat: Bool, dark: Bool, highlighted: Bool
        var name: String { "\(chat ? "chat" : "plain"), \(dark ? "dark" : "light"), \(highlighted ? "highlighted" : "not highlighted")" }
    }

    @MainActor struct Picture {
        static let scale = 2
        let width: Int, height: Int
        let pixels: [RGB]
        let ground: RGB

        init?(_ text: String, _ marks: Marks?, _ look: Look) {
            var row = PanelModel.Row(label: "1", text: text, kind: .translation)
            var other = PanelModel.Row(label: "2", text: "other", kind: .translation)
            row.marks = marks
            if look.chat { (row.chatLine, other.chatLine) = (.version, .version) }
            var model = PanelModel(rows: [row, other], highlighted: look.highlighted ? 0 : 1)
            if look.chat {
                model.transcript = true
                model.chat = PanelModel.Chat(title: "AI", current: 0, placeholder: "Follow up…")
            }
            let view = CandidateView()
            view.appearance = NSAppearance(named: look.dark ? .darkAqua : .aqua)
            view.model = model
            let size = view.contentSize
            view.frame = NSRect(origin: .zero, size: size)
            guard let layout = view.rowLayouts.first,
                  let made = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * Self.scale, pixelsHigh: Int(size.height) * Self.scale,
                                              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                              colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
            let rep = made.retagging(with: .sRGB) ?? made
            rep.size = size
            view.cacheDisplay(in: view.bounds, to: rep)
            guard let data = rep.bitmapData else { return nil }
            func pixel(_ x: Int, _ y: Int) -> RGB {
                let at = y * rep.bytesPerRow + x * 4, alpha = max(Double(data[at + 3]), 1)
                return (Double(data[at]) / alpha, Double(data[at + 1]) / alpha, Double(data[at + 2]) / alpha)
            }
            let scale = CGFloat(Self.scale)
            let left = Int((layout.textFrame.minX - 1) * scale), right = min(Int((layout.frame.maxX - 6) * scale), rep.pixelsWide)
            let top = max(Int((layout.textFrame.minY - 2) * scale), 0), bottom = min(Int((layout.textFrame.maxY + 2) * scale), rep.pixelsHigh)
            guard left > 4, right > left, bottom > top else { return nil }
            (width, height) = (right - left, bottom - top)
            pixels = (top..<bottom).flatMap { y in (left..<right).map { x in pixel(x, y) } }
            ground = pixel(left - 4, Int(layout.textFrame.midY * scale))
        }

        static func contrast(_ a: RGB, _ b: RGB) -> Double {
            func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            func luminance(_ c: RGB) -> Double { 0.2126 * linear(c.red) + 0.7152 * linear(c.green) + 0.0722 * linear(c.blue) }
            let (x, y) = (luminance(a), luminance(b))
            return (max(x, y) + 0.05) / (min(x, y) + 0.05)
        }

        func at(_ x: Int, _ y: Int) -> RGB { pixels[y * width + x] }

        func isInk(_ rgb: RGB) -> Bool { Self.contrast(rgb, ground) > 1.5 }

        func words() -> [Range<Int>] {
            var found: [Range<Int>] = []
            for x in 0..<width where (0..<height).contains(where: { isInk(at(x, $0)) }) {
                if let last = found.last, x - last.upperBound < 6 {
                    found[found.count - 1] = last.lowerBound..<x + 1
                } else {
                    found.append(x..<x + 1)
                }
            }
            return found
        }

        func count(_ hue: Hue, _ columns: Range<Int>) -> Int {
            (0..<height).reduce(0) { sum, y in sum + columns.filter { hue.matches(at($0, y)) }.count }
        }

        func hasLine(_ columns: Range<Int>, _ hue: Hue? = nil) -> Bool {
            (0..<height).contains { y in
                let marked = columns.filter { x in hue.map { $0.matches(at(x, y)) } ?? isInk(at(x, y)) }.count
                return Double(marked) > 0.9 * Double(columns.count)
            }
        }

        func common(_ hue: Hue, _ columns: Range<Int>) -> RGB? {
            var seen: [Int: (count: Int, color: RGB)] = [:]
            for y in 0..<height {
                for x in columns {
                    let rgb = at(x, y)
                    guard hue.matches(rgb) else { continue }
                    let key = Int(rgb.red * 255) << 16 | Int(rgb.green * 255) << 8 | Int(rgb.blue * 255)
                    seen[key, default: (0, rgb)].count += 1
                }
            }
            return seen.values.max { $0.count < $1.count }?.color
        }
    }

    @MainActor enum Check {
        static let text = "we like the commitment then"
        static let word = 12..<22, place = 3

        static func looks(_ chat: Bool, _ body: (Look) -> Void) {
            NSApplication.shared.setActivationPolicy(.prohibited)
            CandidateView.chatLook = ChatPanelLook()
            for (dark, highlighted) in [(false, false), (false, true), (true, false), (true, true)] {
                body(Look(chat: chat, dark: dark, highlighted: highlighted))
            }
        }

        static func pair(_ marks: Marks, _ look: Look) -> (marked: Picture, plain: Picture, words: [Range<Int>], before: [Range<Int>])? {
            guard let marked = Picture(text, marks, look), let plain = Picture(text, nil, look) else {
                expect(false, "\(look.name): no picture")
                return nil
            }
            let (words, before) = (marked.words(), plain.words())
            guard before.count == 5, words.count >= 5 else {
                expect(false, "\(look.name): 5 words expected, \(before.count) without marks, \(words.count) with them")
                return nil
            }
            return (marked, plain, words, before)
        }

        static func bold(_ marked: Range<Int>, _ plain: Range<Int>, _ look: Look) {
            func width(_ weight: NSFont.Weight) -> CGFloat {
                let font = NSFont.systemFont(ofSize: look.chat ? 14 : 15, weight: weight)
                return NSAttributedString(string: "commitment", attributes: [.font: font]).size().width
            }
            let wider = CGFloat(marked.count - plain.count) / CGFloat(Picture.scale)
            let expected = width(.bold) - width(look.highlighted ? .medium : .regular)
            expect(wider > 0.6 * expected, "\(look.name): the marked word is \(wider) pt wider, bold makes it \(expected)")
        }

        static func one(_ hue: Hue, _ marks: Marks, chat: Bool) {
            looks(chat) { look in
                guard let (marked, plain, words, before) = pair(marks, look) else { return }
                let other: Hue = hue == .green ? .orange : .green, own = words[place]
                expect(marked.count(hue, own) > 40, "\(look.name): the marked word isn't \(hue)")
                expect(marked.count(other, 0..<marked.width) == 0, "\(look.name): \(other) in a row with \(hue) only")
                let line = hue == .orange ? marked.hasLine(own, .orange) : !marked.hasLine(own)
                expect(line, "\(look.name): a line under the \(hue) word is \(hue == .orange ? "missing" : "drawn")")
                bold(own, before[place], look)
                if let color = marked.common(hue, own) {
                    let ratio = Picture.contrast(color, marked.ground)
                    expect(ratio >= 4.45, "\(look.name): the \(hue) is \(ratio):1 against its row")
                }
                for index in [0, 1, 2, 4] {
                    expect(marked.count(hue, words[index]) == 0 && !marked.hasLine(words[index]), "\(look.name): word \(index) is marked too")
                    expect(abs(words[index].count - before[index].count) <= 2, "\(look.name): word \(index) changed its weight")
                }
                var different = 0
                for y in 0..<min(marked.height, plain.height) {
                    for x in 0..<max(own.lowerBound - 3, 0) {
                        let (a, b) = (marked.at(x, y), plain.at(x, y))
                        if max(abs(a.red - b.red), abs(a.green - b.green), abs(a.blue - b.blue)) > 0.1 { different += 1 }
                    }
                }
                expect(different == 0, "\(look.name): \(different) pixels of the words before the marked one differ from a row with no marks")
            }
        }

        static func both(chat: Bool) {
            looks(chat) { look in
                guard let (marked, _, words, _) = pair(Marks(changed: [0..<text.count], warned: [word]), look) else { return }
                for (index, columns) in words.enumerated() {
                    let warned = index == place, (green, orange) = (marked.count(.green, columns), marked.count(.orange, columns))
                    expect(warned ? orange > 40 && green == 0 : green > 20 && orange == 0,
                           "\(look.name): word \(index) has \(green) green and \(orange) orange pixels")
                    let line = warned ? marked.hasLine(columns, .orange) : !marked.hasLine(columns)
                    expect(line, "\(look.name): word \(index), a line is \(warned ? "missing" : "drawn")")
                }
            }
        }

        static func note(chat: Bool) {
            looks(chat) { look in
                guard let (marked, _, words, _) = pair(Marks(changed: [], warned: [word], note: "3pm → 4pm"), look) else { return }
                let after = words[4].upperBound..<marked.width
                let columns = after.filter { x in marked.count(.orange, x..<x + 1) > 0 }
                let width = ((columns.last ?? 0) - (columns.first ?? 0)) / Picture.scale
                expect(width > 35 && width < 100, "\(look.name): the orange note after the text is \(width) pt wide")
                expect(marked.count(.orange, words[4]) == 0, "\(look.name): the word before the note is orange")
            }
        }

        static func unmarked(chat: Bool) {
            looks(chat) { look in
                for marks in [nil, Marks(changed: [])] {
                    guard let picture = Picture(text, marks, look) else { return expect(false, "\(look.name): no picture") }
                    let all = 0..<picture.width
                    expect(picture.words().count == 5, "\(look.name): the row shows its 5 words")
                    expect(picture.count(.green, all) == 0 && picture.count(.orange, all) == 0, "\(look.name): a color in a row with no marks")
                }
            }
        }

        static func again(chat: Bool) {
            let said = "we can use the room on the second floor for a review tomorrow", last = said.count - 8
            looks(chat) { look in
                let plain = Picture(said, nil, look)?.words().count
                guard let marked = Picture(said, Marks(changed: [0..<last], warned: [last..<said.count]), look) else {
                    return expect(false, "\(look.name): no picture")
                }
                let words = marked.words()
                expect(plain == 13 && words.count == 13, "\(look.name): \(words.count) of 13 words show with marks, \(plain ?? 0) without")
                expect(words.last.map { marked.count(.orange, $0) > 40 } == true, "\(look.name): the last word, a warned one, isn't shown")
            }
        }
    }

    run([
        "changed": { panel in MainActor.assumeIsolated { Check.one(.green, Marks(changed: [Check.word]), chat: panel == "chat") } },
        "warned": { panel in MainActor.assumeIsolated { Check.one(.orange, Marks(changed: [], warned: [Check.word]), chat: panel == "chat") } },
        "both": { panel in MainActor.assumeIsolated { Check.both(chat: panel == "chat") } },
        "note": { panel in MainActor.assumeIsolated { Check.note(chat: panel == "chat") } },
        "unmarked": { panel in MainActor.assumeIsolated { Check.unmarked(chat: panel == "chat") } },
        "again": { panel in MainActor.assumeIsolated { Check.again(chat: panel == "chat") } },
    ])
    """#
}
