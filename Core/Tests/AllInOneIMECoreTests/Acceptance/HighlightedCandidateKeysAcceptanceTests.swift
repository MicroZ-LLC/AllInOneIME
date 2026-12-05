import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance contract for 0.7.7's "highlighted candidate and punctuation" (spec item 1) and the core's half
// of "the spell checker only when the switch is on" (spec item 3), written from the spec's text only. Implementers do
// not edit Acceptance tests.
//
// Item 1, as the spec says it: "After the user browses with Down (or Right / Tab browsing) so a candidate other than the
// first is highlighted, a punctuation key (Chinese punctuation such as , . etc.), "[" and "]" (pinyin's page/punct keys
// as implemented), and Wubi's auto-commit … must commit the HIGHLIGHTED candidate, then the punctuation, as Apple's
// Pinyin does. … One rule for every candidate (AGENTS rule 1): ordinary candidates, snippet, English-word and the
// text-replacement phrase."
// Read here as:
//   - Down in a column (`candidateLayout` vertical), Right in a row (horizontal) are the browsing keys (Tab inserts, rule
//     1: "Return/Tab insert", so it is no browsing key and isn't tested as one).
//   - A punctuation key (, . ; : ? ! \) puts in the highlighted row, then its Chinese mark (librime's default: ， 。 ； ：
//     ？ ！ 、), and the composition ends.
//   - "[" and "]" "as implemented": rime-ice's pick of the highlighted candidate's first or last character (its
//     `select_first_character: bracketleft`, `select_last_character: bracketright`). On the text-replacement phrase,
//     which is no word of characters, what goes in is left open: only that it is never the engine's first row.
//   - Wubi: this product has no auto-commit (its patch's `speller/auto_select: false`: "nothing goes in by itself",
//     WubiTests). Seen with the real librime on rime-wubi's schema as the app deploys it (2026-12-04): after ↓ a fifth
//     code key commits nothing, it lengthens the code ("wqvbt": 你好和…) and the highlight goes back to the first. So no
//     test for a fifth key; Wubi's punctuation after ↓ is tested instead, "[" and "]" among it (rime-wubi's schema has no
//     `select_character`: they are 【 】, after the candidate highlighted, as librime does it).
//   - Snippets are `@` commands, never among the candidates typed: not here.
// The stand-in engine is librime as these keys reach it: Down/Up move its own highlight; a punctuation key, Space, "["
// and "]" act on its highlighted candidate (librime confirms the current selection before the mark). What the user sees
// is the field's text (`FakeHost.document`) and the panel's rows. Every Text Replacement here is made up.

/// Made-up Text Replacements.
private enum Fake {
    static let phrase = "Example phrase"
}

/// librime with rime-ice's keys, as far as these tests need it: a dictionary of whole codes; letters compose; ↓ ↑ move
/// its highlight; Space, a digit, a punctuation key, "[" and "]" act on its highlighted candidate; Return puts the letters
/// in as typed. While "wubi86" is selected its codes are Wubi's and "[" "]" are punctuation (rime-wubi's schema has no
/// `select_character`).
private final class HighlightEngine: PinyinEngine {
    static let pinyin = ["shishi": ["事实", "实施", "时事"], "wo": ["我", "窝", "握"]]
    static let wubi = ["wqvb": ["你好", "您好"], "trnt": ["我", "特性"]]
    /// librime's default Chinese punctuation (rime-ice's default.yaml, half shape).
    static let marks: [Character: String] = [",": "，", ".": "。", ";": "；", ":": "：", "?": "？", "!": "！", "\\": "、",
                                            "[": "【", "]": "】"]

    private var dictionary = HighlightEngine.pinyin
    private var wubiSelected = false
    private var input = ""
    private var highlighted = 0
    private var ascii = false
    private var pending: String?
    /// Every key given, in order.
    private(set) var keys: [Int32] = []

    private var words: [String] { input.isEmpty ? [] : dictionary[input] ?? [input] }

    func selectSchema(_ id: String) -> Bool {
        wubiSelected = id == "wubi86"
        dictionary = wubiSelected ? Self.wubi : Self.pinyin
        return true
    }

    var language: Language { .chinese }

    func processKey(_ keycode: Int32, mask: Int32) -> Bool {
        if ascii || mask & RimeKey.releaseMask != 0 { return false }
        keys.append(keycode)
        let composing = !input.isEmpty
        switch keycode {
        case 0x61...0x7A:
            input.append(Character(Unicode.Scalar(UInt8(keycode))))
            highlighted = 0
            return true
        case RimeKey.space where composing:
            return commit(words[highlighted])
        case 0x31...0x39 where composing:
            let place = Int(keycode - 0x31)
            return words.indices.contains(place) ? commit(words[place]) : true
        case RimeKey.returnKey where composing:
            return commit(input)
        case RimeKey.backSpace where composing:
            input.removeLast()
            highlighted = 0
            return true
        case RimeKey.escape where composing:
            input = ""
            return true
        case RimeKey.down where composing:
            highlighted = min(highlighted + 1, words.count - 1)
            return true
        case RimeKey.up where composing:
            highlighted = max(highlighted - 1, 0)
            return true
        case 0x5B where composing && !wubiSelected:
            // rime-ice's select_character: the highlighted candidate's first character.
            return commit(String(words[highlighted].prefix(1)))
        case 0x5D where composing && !wubiSelected:
            return commit(String(words[highlighted].suffix(1)))
        default:
            if (0x20...0x7E).contains(keycode), let mark = Self.marks[Character(Unicode.Scalar(UInt8(keycode)))] {
                if composing { emit(words[highlighted]) }
                input = ""
                highlighted = 0
                emit(mark)
                return true
            }
            return composing
        }
    }

    private func commit(_ text: String) -> Bool {
        emit(text)
        input = ""
        highlighted = 0
        return true
    }

    private func emit(_ text: String) { pending = (pending ?? "") + text }

    func takeCommit() -> String? {
        defer { pending = nil }
        return pending
    }

    func snapshot() -> EngineSnapshot {
        EngineSnapshot(isComposing: !input.isEmpty, preedit: input, cursor: input.count,
                       candidates: words.enumerated().map { EngineCandidate(label: String($0.offset + 1), text: $0.element) },
                       highlighted: highlighted, isAsciiMode: ascii)
    }

    func selectCandidate(onPage index: Int) -> Bool {
        guard words.indices.contains(index) else { return false }
        return commit(words[index])
    }

    func deleteCandidate(onPage index: Int) -> Bool { false }
    func setRemovedCandidates(_ texts: [String]) {}

    func commitComposition() -> String? {
        guard !input.isEmpty else { return nil }
        _ = commit(words[highlighted])
        return takeCommit()
    }

    var rawInput: String { input }
    func clearComposition() {
        input = ""
        highlighted = 0
    }
    func setAsciiMode(_ on: Bool) { ascii = on }
}

/// A text field typing Chinese, Chinese and English the inputs, with the Mac's Text Replacements as the shell reads them
/// (`World.replacements`, read `World.reads` times) and the candidates laid out as asked.
private final class HighlightRig {
    final class World: @unchecked Sendable {
        var config: Config
        var replacements: [String: String]
        var reads = 0

        init(_ config: Config, _ replacements: [String: String]) {
            self.config = config
            self.replacements = replacements
        }
    }

    let world: World
    let engine = HighlightEngine()
    let host: FakeHost

    init(_ replacements: [String: String] = [:], layout: CandidateArrangement = .vertical,
         englishDictionary: [String]? = nil, settings: (inout Config) -> Void = { _ in }) {
        var config = Config.default
        config.uiLanguage = "en"
        config.setOrder([Language.chinese, .english])
        config.candidateLayout = layout
        settings(&config)
        let world = World(config, replacements)
        self.world = world
        var services = SessionServices(loadSettings: { world.config })
        let engine = self.engine
        services.levelOne = { .engine(engine) }
        services.textReplacements = {
            world.reads += 1
            return world.replacements
        }
        let dictionary = englishDictionary.map { EnglishDictionary($0) }
        services.englishDictionary = { dictionary }
        host = FakeHost(services: services)
        host.focus()
    }

    /// The candidate panel's rows as shown.
    var rows: [String] { host.panel?.rows.map(\.text) ?? [] }
    var highlighted: Int? { host.panel?.highlighted }

    /// Types `keys`: the rows then.
    @discardableResult
    func type(_ keys: String) -> [String] {
        host.type(keys)
        return rows
    }

    /// The browsing key of the layout: ↓ in a column, → in a row.
    func browse(_ times: Int = 1) {
        let key = world.config.candidateLayout == .horizontal ? FakeHost.right : FakeHost.down
        for _ in 0..<times { host.press(key) }
    }

    /// Nothing composed any more, no panel.
    var ended: Bool { engine.rawInput.isEmpty && host.marked.isEmpty && rows.isEmpty }
}

@Suite("Highlighted candidate and punctuation", .serialized)
struct HighlightedCandidateKeysAcceptanceTests {
    /// The punctuation keys and the Chinese marks librime puts in for them.
    static let marks: [(String, String)] = [(",", "，"), (".", "。"), (";", "；"), (":", "："), ("?", "？"), ("!", "！"),
                                            ("\\", "、")]
    static let layouts: [CandidateArrangement] = [.vertical, .horizontal]

    // MARK: Ordinary candidates

    /// The spec's first question: is it already true for ordinary candidates? ↓ (→ in a row) onto the second row, then a
    /// punctuation key: the second row goes in, then the mark.
    @Test(arguments: layouts, marks)
    func anOrdinaryCandidateBrowsedToGoesInBeforeTheMark(_ layout: CandidateArrangement, _ mark: (String, String)) throws {
        let rig = HighlightRig(layout: layout)
        #expect(rig.type("shishi") == ["事实", "实施", "时事"])
        #expect(rig.highlighted == 0)
        rig.browse()
        try #require(rig.highlighted == 1, "\(layout): the browsing key moved the highlight: \(String(describing: rig.highlighted))")
        rig.host.type(mark.0)
        #expect(rig.host.document == "实施" + mark.1, "\(layout) then \(mark.0): \(rig.host.document)")
        #expect(rig.ended, "\(rig.rows)")
    }

    @Test(arguments: layouts)
    func theThirdRowBrowsedToGoesInBeforeTheMark(_ layout: CandidateArrangement) throws {
        let rig = HighlightRig(layout: layout)
        rig.type("shishi")
        rig.browse(2)
        try #require(rig.highlighted == 2)
        rig.host.type(",")
        #expect(rig.host.document == "时事，")
    }

    /// rime-ice's "[" and "]": the first or the last character of the candidate highlighted, not the first row's.
    @Test(arguments: layouts)
    func bracketsPickACharacterOfTheCandidateBrowsedTo(_ layout: CandidateArrangement) throws {
        let first = HighlightRig(layout: layout)
        first.type("shishi")
        first.browse()
        try #require(first.highlighted == 1)
        first.host.type("[")
        #expect(first.host.document == "实", "\(layout) [: \(first.host.document)")
        #expect(first.ended)
        let last = HighlightRig(layout: layout)
        last.type("shishi")
        last.browse()
        try #require(last.highlighted == 1)
        last.host.type("]")
        #expect(last.host.document == "施", "\(layout) ]: \(last.host.document)")
        #expect(last.ended)
    }

    /// Nothing browsed: the first row, as before.
    @Test func withNothingBrowsedTheFirstRowGoesInBeforeTheMark() {
        let rig = HighlightRig()
        rig.type("shishi")
        rig.host.type(",")
        #expect(rig.host.document == "事实，")
        rig.type("shishi")
        rig.host.type("[")
        #expect(rig.host.document == "事实，事")
    }

    // MARK: The text-replacement phrase

    /// The phrase, second (the engine has candidates of its own), browsed to: a punctuation key puts the whole phrase in,
    /// then the mark; nothing of the engine's first row.
    @Test(arguments: layouts, marks)
    func theTextReplacementBrowsedToGoesInBeforeTheMark(_ layout: CandidateArrangement, _ mark: (String, String)) throws {
        let rig = HighlightRig(["shishi": Fake.phrase], layout: layout)
        #expect(rig.type("shishi") == ["事实", Fake.phrase, "实施", "时事"])
        #expect(rig.highlighted == 0)
        rig.browse()
        try #require(rig.highlighted == 1, "\(layout): the phrase highlighted: \(String(describing: rig.highlighted))")
        rig.host.type(mark.0)
        #expect(rig.host.document == Fake.phrase + mark.1, "\(layout) then \(mark.0): \(rig.host.document)")
        #expect(rig.ended, "\(rig.rows)")
    }

    /// Past the phrase: the engine's second candidate, the third row, goes in before the mark.
    @Test(arguments: layouts)
    func theRowAfterTheTextReplacementBrowsedToGoesInBeforeTheMark(_ layout: CandidateArrangement) throws {
        let rig = HighlightRig(["shishi": Fake.phrase], layout: layout)
        rig.type("shishi")
        rig.browse(2)
        try #require(rig.highlighted == 2)
        rig.host.type(",")
        #expect(rig.host.document == "实施，", "\(rig.host.document)")
    }

    /// Browsed onto the phrase and back to the first row: the first row goes in before the mark.
    @Test func browsedBackOffTheTextReplacementTheFirstRowGoesIn() throws {
        let rig = HighlightRig(["shishi": Fake.phrase])
        rig.type("shishi")
        rig.host.press(FakeHost.down)
        rig.host.press(FakeHost.up)
        try #require(rig.highlighted == 0)
        rig.host.type(",")
        #expect(rig.host.document == "事实，")
    }

    /// "[" or "]" with the phrase highlighted never puts in the engine's first row, nor a character of it (what it puts in
    /// of a phrase, which has no characters to pick as a word has, the spec leaves open).
    @Test(arguments: ["[", "]"])
    func aBracketOnTheTextReplacementNeverPutsInTheFirstRow(_ bracket: String) throws {
        let rig = HighlightRig(["shishi": Fake.phrase])
        rig.type("shishi")
        rig.browse()
        try #require(rig.highlighted == 1)
        rig.host.type(bracket)
        #expect(!rig.host.document.contains("事") && !rig.host.document.contains("实"),
                "\(bracket) on the phrase put in the first row's: \(rig.host.document)")
    }

    // MARK: English words

    /// An English word of the user's ("Shishi", made up: `Config.englishWords`) among librime's candidates, second (its
    /// letters are all that was typed, and pinyin too), browsed to: the word, then the mark.
    @Test(arguments: layouts)
    func anEnglishWordBrowsedToGoesInBeforeTheMark(_ layout: CandidateArrangement) throws {
        let rig = HighlightRig(layout: layout, englishDictionary: []) { $0.englishWords = ["Shishi"] }
        let rows = rig.type("shishi")
        try #require(rows.first == "事实" && rows.dropFirst().first == "Shishi", "the word second: \(rows)")
        rig.browse()
        try #require(rig.highlighted == 1)
        rig.host.type(",")
        #expect(rig.host.document == "Shishi，", "\(layout): \(rig.host.document)")
        #expect(rig.ended)
    }

    // MARK: Wubi

    /// Wubi 86: ↓ (→) onto its second candidate, then a punctuation key: that candidate, then the mark.
    @Test(arguments: layouts)
    func inWubiTheCandidateBrowsedToGoesInBeforeTheMark(_ layout: CandidateArrangement) throws {
        let rig = HighlightRig(layout: layout) { $0.pinyinScheme = "wubi86" }
        #expect(rig.type("wqvb") == ["你好", "您好"])
        rig.browse()
        try #require(rig.highlighted == 1)
        rig.host.type(",")
        #expect(rig.host.document == "您好，", "\(layout): \(rig.host.document)")
        #expect(rig.ended)
    }

    /// Wubi 86 with a Text Replacement whose shortcut is the code typed: browsed onto the phrase, a punctuation key puts
    /// it in before the mark.
    @Test(arguments: layouts)
    func inWubiTheTextReplacementBrowsedToGoesInBeforeTheMark(_ layout: CandidateArrangement) throws {
        let rig = HighlightRig(["wqvb": Fake.phrase], layout: layout) { $0.pinyinScheme = "wubi86" }
        #expect(rig.type("wqvb") == ["你好", Fake.phrase, "您好"])
        rig.browse()
        try #require(rig.highlighted == 1)
        rig.host.type(",")
        #expect(rig.host.document == Fake.phrase + "，", "\(layout): \(rig.host.document)")
        #expect(rig.ended)
    }

    /// Wubi 86: "[" and "]" are punctuation there (【 】): the candidate browsed to, then the mark.
    @Test(arguments: ["[", "]"])
    func inWubiABracketPutsInTheCandidateBrowsedToBeforeItsMark(_ bracket: String) throws {
        let mark = bracket == "[" ? "【" : "】"
        let ordinary = HighlightRig { $0.pinyinScheme = "wubi86" }
        ordinary.type("wqvb")
        ordinary.browse()
        try #require(ordinary.highlighted == 1)
        ordinary.host.type(bracket)
        #expect(ordinary.host.document == "您好" + mark, "\(ordinary.host.document)")
        let phrase = HighlightRig(["wqvb": Fake.phrase]) { $0.pinyinScheme = "wubi86" }
        #expect(phrase.type("wqvb") == ["你好", Fake.phrase, "您好"])
        phrase.browse()
        try #require(phrase.highlighted == 1)
        phrase.host.type(bracket)
        #expect(phrase.host.document == Fake.phrase + mark, "\(phrase.host.document)")
    }

    // MARK: Item 3, the core's half: the list is asked for only while the switch is on

    /// Off: compositions never ask the shell for the Mac's list (on the Mac, asking makes the spell checker). Turned on
    /// later, with no restart: the next composition asks.
    @Test func offTheListIsNeverAskedForAndTurnedOnLaterItIs() {
        let rig = HighlightRig(["shishi": Fake.phrase]) { $0.textReplacements = false }
        for keys in ["shishi", "wo", "xyz"] {
            rig.type(keys)
            rig.host.press(FakeHost.escape)
        }
        rig.type("shishi")
        rig.host.press(FakeHost.space)
        #expect(rig.world.reads == 0, "asked for the list \(rig.world.reads) times with the switch off")
        #expect(rig.host.document == "事实")
        rig.world.config.textReplacements = true
        _ = rig.host.session.applySettings()  // as the shell does when the settings change
        #expect(rig.world.reads == 0, "asked for the list as the switch turned on, before a composition")
        #expect(rig.type("shishi") == ["事实", Fake.phrase, "实施", "时事"])
        #expect(rig.world.reads == 1)
    }
}
