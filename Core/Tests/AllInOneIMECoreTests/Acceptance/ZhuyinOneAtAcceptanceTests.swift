import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance contract for #298 (0.7.8): with Zhuyin picked as the Typing, the text after the command trigger
// (one @) is typed in Zhuyin exactly as pinyin is typed there. Implementers do not edit Acceptance tests.
//
// From the issue: the keys after "@" compose a Zhuyin reading (5 j 4 u p give ㄓㄨˋ ㄧㄣ), its candidates on their line
// with the command rows, picked with the same keys as pinyin's (Space, → along the line); after a pick the next keys
// compose again. The rows still work (letters still find a command by name: ZhuyinTests); while a reading is open its
// digits, a tone's too, stay Zhuyin keys and pick no candidate or row by number. With Characters set to Traditional, what
// the candidates give stays Traditional all the way to what a row sends.
//
// Sessions are `FakeHost`s whose engine is `BopomofoAtEngine`: rime-bopomofo as far as these tests need it.

/// rime-bopomofo's `bopomofo` schema on the Standard (Daqian) layout, standing in for librime: a key that is a Zhuyin
/// symbol (letters, 1 2 5 8 9 0 and , . / ; -) starts a reading or goes on with one; a tone (6 ˊ, 3 ˇ, 4 ˋ, 7 ˙) only goes on
/// with one; Space after a tone picks the candidate highlighted. The line shows the reading in Bopomofo, a space after
/// each tone (ㄓㄨˋ ㄧㄣ). Its dictionary is the test's, in the characters the Characters' patch has Rime give.
final class BopomofoAtEngine: PinyinEngine {
    static let symbols: [Character: String] = [
        "1": "ㄅ", "q": "ㄆ", "a": "ㄇ", "z": "ㄈ", "2": "ㄉ", "w": "ㄊ", "s": "ㄋ", "x": "ㄌ", "e": "ㄍ", "d": "ㄎ",
        "c": "ㄏ", "r": "ㄐ", "f": "ㄑ", "v": "ㄒ", "5": "ㄓ", "t": "ㄔ", "g": "ㄕ", "b": "ㄖ", "y": "ㄗ", "h": "ㄘ",
        "n": "ㄙ", "u": "ㄧ", "j": "ㄨ", "m": "ㄩ", "8": "ㄚ", "i": "ㄛ", "k": "ㄜ", ",": "ㄝ", "9": "ㄞ", "o": "ㄟ",
        "l": "ㄠ", ".": "ㄡ", "0": "ㄢ", "p": "ㄣ", ";": "ㄤ", "/": "ㄥ", "-": "ㄦ",
    ]
    static let tones: [Character: String] = ["6": "ˊ", "3": "ˇ", "4": "ˋ", "7": "˙"]

    var dictionary: [String: [String]] = [
        "5j4up": ["注音", "註音", "住"],
        "5j4": ["注", "住", "註"],
        "c04m3": ["漢語", "漢", "汗"],
        "su3": ["你", "妳", "擬"],
        "su3284": ["你大", "你達"],
        "-6": ["兒", "而"],
    ]
    private(set) var selected: [String] = []
    private(set) var keys: [Int32] = []
    private var input = ""
    private var highlighted = 0
    private var commit: String?
    private var ascii = false

    func selectSchema(_ id: String) -> Bool { selected.append(id); return true }

    /// The candidates for what is typed and how many keys a pick uses up: the whole reading's, else those of the longest
    /// reading it starts with, else the Bopomofo itself.
    private func menu() -> (words: [String], length: Int) {
        guard !input.isEmpty else { return ([], 0) }
        for n in stride(from: input.count, to: 0, by: -1) {
            if let words = dictionary[String(input.prefix(n))] { return (words, n) }
        }
        return ([preedit], input.count)
    }

    private var preedit: String {
        var line = "", toned = false
        for c in input {
            if let tone = Self.tones[c] { line += tone; toned = true; continue }
            if toned { line += " "; toned = false }
            line += Self.symbols[c] ?? String(c)
        }
        return line
    }

    func processKey(_ keycode: Int32, mask: Int32) -> Bool {
        keys.append(keycode)
        if ascii { return false }
        let composing = !input.isEmpty
        if mask == 0, (0x20..<0x7F).contains(keycode), let scalar = Unicode.Scalar(UInt32(keycode)) {
            let c = Character(scalar)
            if Self.symbols[c] != nil || composing && Self.tones[c] != nil {
                input.append(c)
                highlighted = 0
                return true
            }
            if c == " ", composing, let last = input.last, Self.tones[last] != nil { return select(highlighted) }
        }
        switch keycode {
        case RimeKey.returnKey where composing:
            commit = preedit
            input = ""
            return true
        case RimeKey.backSpace where composing:
            input.removeLast()
            highlighted = 0
            return true
        case RimeKey.escape where composing:
            input = ""
            return true
        case RimeKey.down where composing:
            highlighted = min(highlighted + 1, menu().words.count - 1)
            return true
        case RimeKey.up where composing:
            highlighted = max(highlighted - 1, 0)
            return true
        default:
            return composing
        }
    }

    private func select(_ index: Int) -> Bool {
        let (words, length) = menu()
        guard words.indices.contains(index) else { return true }
        commit = (commit ?? "") + words[index]
        input.removeFirst(length)
        highlighted = 0
        return true
    }

    func takeCommit() -> String? { defer { commit = nil }; return commit }
    func snapshot() -> EngineSnapshot {
        let words = menu().words
        return EngineSnapshot(isComposing: !input.isEmpty, preedit: preedit, cursor: preedit.count,
                              candidates: words.enumerated().map { EngineCandidate(label: "\($0.offset + 1)", text: $0.element) },
                              highlighted: highlighted, isAsciiMode: ascii)
    }
    func selectCandidate(onPage index: Int) -> Bool { select(index) }
    func commitComposition() -> String? {
        guard !input.isEmpty else { return nil }
        defer { input = "" }
        let words = menu().words
        return words.indices.contains(highlighted) ? words[highlighted] : preedit
    }
    var rawInput: String { input }
    func clearComposition() { input = ""; highlighted = 0 }
    func setAsciiMode(_ on: Bool) { ascii = on }
}

@Suite("Zhuyin after the magic key (#298)", .serialized)
struct ZhuyinOneAtAcceptanceTests {
    static let shiftReturn = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .shift)

    /// A text field typing Chinese in Zhuyin (Settings → Chinese typing → Zhuyin), `adjust`ed.
    private func field(_ engine: BopomofoAtEngine, config adjust: (inout Config) -> Void = { _ in },
                       services more: (inout SessionServices) -> Void = { _ in }) -> FakeHost {
        var config = Config.default
        config.setOrder([Language.chinese, .english])
        config.pinyinScheme = "bopomofo"
        adjust(&config)
        let fixed = config
        var services = SessionServices(loadSettings: { fixed })
        services.levelOne = { .engine(engine) }
        services.englishDictionary = { EnglishDictionary([]) }
        more(&services)
        let host = FakeHost(services: services)
        host.focus()
        return host
    }

    /// "@" then ㄓㄨˋ ㄧㄣ: the reading is composed (not put in the text as typed), its line shows Bopomofo, its candidates
    /// are on their line with one @'s rows, which are for the text with the first candidate; ↑↓ are the rows'.
    @Test func zhuyinKeysAfterTheMagicKeyComposeAReadingWithItsCandidatesLineAndTheRows() throws {
        let engine = BopomofoAtEngine()
        let host = field(engine)
        host.type("@5j4up")
        #expect(engine.selected.last == "bopomofo")
        #expect(engine.rawInput == "5j4up", "the keys after @ reach Zhuyin: \(engine.rawInput)")
        #expect(host.composer.draft == "@" && host.document.isEmpty, "\(host.composer.draft) | \(host.document)")
        #expect(host.preedit.contains("ㄓㄨˋ") && host.preedit.contains("ㄧㄣ"), "the reading in Bopomofo: \(host.preedit)")
        #expect(!host.preedit.contains("5j4up"), "never the keys as typed: \(host.preedit)")

        let panel = try #require(host.panel)
        let line = try #require(panel.candidates, "Zhuyin's candidates on their own line, as pinyin's after @")
        #expect(line.contains("注音") && line.contains("註音"), "\(line)")
        #expect(panel.candidatesHighlighted == 0, "the first candidate chosen")
        #expect(host.composer.oneAt?.text == "注音", "\(String(describing: host.composer.oneAt))")
        let rows = host.composer.oneAtRows
        try #require(rows.count > 1, "one @'s rows for 注音: \(rows.map(\.id))")
        #expect(panel.rows.count == host.composer.oneAtVisible.count, "the rows are one @'s: \(panel.rows.map(\.text))")
        #expect(!panel.rows.contains { $0.text == "註音" }, "the candidates are not rows: \(panel.rows.map(\.text))")
        #expect(panel.highlighted == 0, "the first row chosen")

        // ↓ ↑ move among the rows while the reading is open; the reading and its candidates stay.
        host.press(FakeHost.down)
        #expect(host.panel?.highlighted == 1 && host.composer.oneAtHighlighted == 1)
        #expect(engine.rawInput == "5j4up" && host.panel?.candidatesHighlighted == 0)
        host.press(FakeHost.up)
        #expect(host.panel?.highlighted == 0)
        #expect(host.document.isEmpty)
    }

    /// Right after "@", a mark that is a Zhuyin key (- ㄦ, , ㄝ) starts the reading, as a letter does.
    @Test func aZhuyinKeyThatIsAMarkStartsTheReadingRightAfterTheMagicKey() {
        let engine = BopomofoAtEngine()
        let host = field(engine)
        host.type("@-6")  // ㄦˊ
        #expect(engine.rawInput == "-6", "\(engine.rawInput)")
        #expect(host.composer.draft == "@" && host.document.isEmpty, "\(host.composer.draft) | \(host.document)")
        #expect(host.composer.oneAt?.text == "兒")
        #expect(host.panel?.candidates?.contains("兒") == true, "\(String(describing: host.panel?.candidates))")
    }

    /// Space after a tone picks the candidate into one @'s text; the next keys compose a reading again, → moves along the
    /// candidates line and Space picks that one: pinyin's keys after @. ⇧⏎ then puts the text in as it is.
    @Test func aCandidatePickedGoesIntoTheTextAndTheNextKeysComposeAgain() throws {
        let engine = BopomofoAtEngine()
        let host = field(engine)
        host.type("@c04m3")  // ㄏㄢˋ ㄩˇ
        #expect(host.composer.oneAt?.text == "漢語", "\(String(describing: host.composer.oneAt))")
        host.press(FakeHost.space)
        #expect(host.composer.draft == "@漢語" && engine.rawInput.isEmpty, "\(host.composer.draft) | \(engine.rawInput)")
        #expect(host.document.isEmpty, "a pick stays in one @'s text: \(host.document)")
        #expect(host.composer.oneAt?.text == "漢語" && !host.composer.oneAtRows.isEmpty)

        host.type("5j4")  // ㄓㄨˋ
        #expect(engine.rawInput == "5j4" && host.composer.draft == "@漢語", "\(engine.rawInput) | \(host.composer.draft)")
        #expect(host.composer.oneAt?.text == "漢語注", "\(String(describing: host.composer.oneAt))")
        #expect(host.panel?.candidates?.contains("住") == true, "\(String(describing: host.panel?.candidates))")
        host.press(FakeHost.right)
        #expect(host.panel?.candidatesHighlighted == 1, "→ moves along the candidates line")
        #expect(host.composer.oneAt?.text == "漢語住", "the rows follow the candidate chosen")
        host.press(FakeHost.space)
        #expect(host.composer.draft == "@漢語住" && engine.rawInput.isEmpty, "\(host.composer.draft)")
        #expect(host.document.isEmpty)

        host.press(Self.shiftReturn)
        #expect(host.document == "@漢語住", "\(host.document)")
    }

    /// While a reading is open, a tone's digit and a digit that is a Zhuyin symbol (2 ㄉ, 8 ㄚ) are the reading's keys:
    /// never a candidate's number (as a digit is in full pinyin) nor a row's; nothing goes in, no command is written.
    @Test func digitsWhileAReadingIsOpenAreZhuyinKeysNotACandidateOrARowNumber() {
        let engine = BopomofoAtEngine()
        let host = field(engine)
        host.type("@su")  // ㄋㄧ
        for (key, typed) in [("3", "su3"), ("2", "su32"), ("8", "su328"), ("4", "su3284")] {  // ˇ, then ㄉ ㄚ ˋ
            host.type(key)
            #expect(engine.rawInput == typed, "\(key): \(engine.rawInput)")
            #expect(host.composer.draft == "@" && host.document.isEmpty, "\(key): \(host.composer.draft) | \(host.document)")
            #expect(host.composer.draftCommand == nil && host.composer.oneAt != nil, "\(key): still one @")
            #expect(host.composer.oneAtHighlighted == 0 && host.panel?.highlighted == 0, "\(key): no row picked by number")
            #expect(host.panel?.candidatesHighlighted == 0, "\(key): no candidate picked by number")
        }
        #expect(host.composer.oneAt?.text == "你大", "\(String(describing: host.composer.oneAt))")
    }

    /// Characters set to Traditional (Taiwan): Rime gives Traditional candidates (the Characters' patch), and one @ keeps
    /// them so: the line, the text the rows act on, the pick, and what @improve's row sends, whose prompt names Taiwan's.
    @Test(MemorySecrets()) func traditionalCharactersStayTraditionalFromTheCandidatesToWhatARowSends() async throws {
        var config = TCA.config(.taiwan)
        config.pinyinScheme = "bopomofo"
        let fixed = config
        let server = fixed.anthropic.baseURL.flatMap { URL(string: $0)?.host } ?? ""
        RAStubProtocol.enqueue(server, .answer("OK"))
        try await withInterfaceLanguage("en") {
            let engine = BopomofoAtEngine()
            let host = field(engine, config: { $0 = fixed }) { services in
                services.programInstalled = { _ in true }
                services.converter = Converter(client: BedrockClient(session: RAStubProtocol.session()), loadConfig: { fixed },
                                               loadKey: { _, _ in "sk-test" }, loadJargon: { _ in [] })
            }
            #expect(host.composer.chineseCharacters == .taiwan)
            host.type("@c04m3")  // ㄏㄢˋ ㄩˇ
            let line = try #require(host.panel?.candidates)
            #expect(line.contains("漢語") && !line.contains("汉语"), "\(line)")
            #expect(host.composer.oneAt?.text == "漢語")
            host.press(FakeHost.space)
            #expect(host.composer.draft == "@漢語", "\(host.composer.draft)")
            let shown = (host.panel?.rows ?? []).map(\.text).joined(separator: " ")
            #expect(TCA.simplified(in: shown).isEmpty, "\(shown)")

            let rows = host.composer.oneAtRows
            let improve = try #require(rows.firstIndex { if case let .write(command) = $0 { command.name == "improve" } else { false } },
                                       "@improve's row for a Chinese text: \(rows.map(\.id))")
            for _ in 0..<improve { host.press(FakeHost.down) }
            #expect(host.composer.oneAtHighlighted == improve)
            host.press(FakeHost.enter)
            #expect(host.settle { !RAStubProtocol.bodies(server).isEmpty }, "nothing was sent")
            let sent = try #require(try RAStubProtocol.bodies(server).map(TCA.Sent.init).first)
            #expect(sent.last.contains("漢語") && TCA.simplified(in: sent.last).isEmpty, "\(sent.last)")
            #expect(sent.system.contains("Traditional Chinese (Taiwan)"), "\(sent.system)")
            #expect(!sent.system.contains("Simplified Chinese"), "\(sent.system)")
        }
    }
}
