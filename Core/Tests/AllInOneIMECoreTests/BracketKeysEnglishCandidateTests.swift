import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// "[" and "]" with librime's own candidate highlighted that isn't Chinese (rime-ice's English words, from its melt_eng
// dictionary), beyond BracketKeysTests: the candidate goes in whole, then the bracket, as a word offered does; not its
// first or last letter, as rime-ice's own keys would put in. Over a stand-in for librime whose "[" and "]" while
// composing are rime-ice's. Every word is made up.

/// FakeEngine in whatever scheme is selected, its "[" and "]" while composing rime-ice's `select_first_character` and
/// `select_last_character`: the highlighted candidate's first or last character alone, the composition ended. With
/// nothing composed it takes neither (English punctuation's: let through to the field).
private final class RimeIceBrackets: PinyinEngine {
    let base = FakeEngine()

    init() {
        base.dictionary["zorvex"] = ["Zorvex", "左"]
        base.dictionary["lim"] = ["里面", "厘米"]
    }

    func selectSchema(_ id: String) -> Bool { true }
    func processKey(_ keycode: Int32, mask: Int32) -> Bool {
        guard EnglishWordsEngine.isBracket(keycode), mask == 0, !base.input.isEmpty else { return base.processKey(keycode, mask: mask) }
        let text = base.candidates()[base.highlighted]
        if let character = keycode == 0x5B ? text.first : text.last {
            base.clearComposition()
            _ = base.takeCommit()
            committed = String(character)
        }
        return true
    }

    private var committed: String?
    func takeCommit() -> String? {
        defer { committed = nil }
        return committed ?? base.takeCommit()
    }

    func snapshot() -> EngineSnapshot { base.snapshot() }
    func selectCandidate(onPage index: Int) -> Bool { base.selectCandidate(onPage: index) }
    func commitComposition() -> String? { base.commitComposition() }
    var rawInput: String { base.rawInput }
    func clearComposition() { base.clearComposition() }
    func setAsciiMode(_ on: Bool) { base.setAsciiMode(on) }
}

@Suite("Bracket keys on librime's English candidates")
struct BracketKeysEnglishCandidateTests {
    static let candidate = "Zorvex"
    /// Offered as a word the user taught: its letters begin with the candidate's, so it shows after it on the page.
    static let longer = "Zorvexal"

    static func key(_ character: Character) -> Int32 { Int32(character.asciiValue ?? 0) }

    /// The engines as the app stacks them on librime, in `scheme`, offering `words`.
    static func engine(_ scheme: PinyinScheme, words: [String] = []) -> (TextReplacementsEngine, EnglishWordsEngine) {
        let level = EnglishWordsEngine(base: RimeIceBrackets(), dictionary: EnglishDictionary([]), words: words)
        _ = level.selectSchema(scheme.schema)
        return (TextReplacementsEngine(base: level) { [:] }, level)
    }

    /// What reaches the field (what went in, then the key where it was let through), and whether anything is left
    /// composed.
    struct Typed: Equatable {
        var document: String
        var composing = false
    }

    /// `letters` typed, ↓ `down` times, then `bracket`.
    static func type(_ letters: String, down: Int = 0, then bracket: Character, into engine: PinyinEngine) -> Typed {
        engine.clearComposition()
        _ = engine.takeCommit()
        for key in letters.unicodeScalars { _ = engine.processKey(Int32(key.value), mask: 0) }
        for _ in 0..<down { _ = engine.processKey(RimeKey.down, mask: 0) }
        let handled = engine.processKey(Self.key(bracket), mask: 0)
        return Typed(document: (engine.takeCommit() ?? "") + (handled ? "" : String(bracket)), composing: engine.snapshot().isComposing)
    }

    /// librime's own page, its English candidate highlighted: the candidate whole, then the bracket, in full pinyin and
    /// Shuangpin; its Chinese one still cut to its first or last character by rime-ice's keys.
    @Test(arguments: [PinyinScheme.full, .xiaohe, .microsoft])
    func librimesEnglishCandidateGoesInWholeThenTheBracket(_ scheme: PinyinScheme) {
        let (engine, _) = Self.engine(scheme)
        for bracket: Character in ["[", "]"] {
            let typed = Self.type("zorvex", then: bracket, into: engine)
            #expect(typed == Typed(document: Self.candidate + String(bracket)), "\(scheme), \(bracket)")
        }
        #expect(Self.type("zorvex", down: 1, then: "[", into: engine) == Typed(document: "左"), "\(scheme): a Chinese one, rime-ice's")
        #expect(Self.type("lim", down: 1, then: "]", into: engine) == Typed(document: "米"), "\(scheme)")
    }

    /// A page with a word put in after librime's English candidate: the candidate highlighted goes in whole, then the
    /// bracket; ↓ onto the word, the word.
    @Test func onAPageWithAWordPutIn() {
        let (engine, _) = Self.engine(.full, words: [Self.longer])
        engine.clearComposition()
        for key in "zorvex".unicodeScalars { _ = engine.processKey(Int32(key.value), mask: 0) }
        #expect(engine.snapshot().candidates.map(\.text).prefix(2) == [Self.candidate, Self.longer])
        #expect(Self.type("zorvex", then: "[", into: engine) == Typed(document: Self.candidate + "["))
        #expect(Self.type("zorvex", down: 1, then: "]", into: engine) == Typed(document: Self.longer + "]"))
    }

    /// Right after a Latin letter, the English candidate takes a space before it, as with any punctuation mark after it.
    @Test func afterALatinLetterAsWithAnyMark() {
        let (engine, level) = Self.engine(.full)
        level.spaceBefore = true
        #expect(Self.type("zorvex", then: "[", into: engine) == Typed(document: " " + Self.candidate + "["))
        #expect(Self.type("lim", then: "[", into: engine) == Typed(document: "里"), "a Chinese character takes none")
    }

    /// Wubi and Quick keep their schemas' keys (and Zhuyin, whose keys are librime's whatever the page): the bracket is
    /// the engine's, whatever is highlighted.
    @Test(arguments: [PinyinScheme.wubi, .quick])
    func codesKeepTheirSchemasKeys(_ scheme: PinyinScheme) {
        let (engine, _) = Self.engine(scheme)
        #expect(Self.type("zorvex", then: "[", into: engine) == Typed(document: "Z"), "\(scheme)")
    }

    /// The rule: only "[" and "]" alone, only in full pinyin and Shuangpin, only a candidate without Han.
    @Test func theRule() {
        let (left, right) = (Self.key("["), Self.key("]"))
        #expect(EnglishWordsEngine.putsInWhole("centimeter", before: left, mask: 0, scheme: .full))
        #expect(EnglishWordsEngine.putsInWhole("😀", before: right, mask: 0, scheme: .sogou))
        #expect(!EnglishWordsEngine.putsInWhole("厘米", before: left, mask: 0, scheme: .full))
        #expect(!EnglishWordsEngine.putsInWhole("T恤", before: left, mask: 0, scheme: .full), "Chinese with Latin in it")
        #expect(!EnglishWordsEngine.putsInWhole("centimeter", before: Self.key(","), mask: 0, scheme: .full))
        #expect(!EnglishWordsEngine.putsInWhole("centimeter", before: left, mask: RimeKey.shiftMask, scheme: .full))
        for scheme in [PinyinScheme.wubi, .quick, .zhuyin] {
            #expect(!EnglishWordsEngine.putsInWhole("centimeter", before: left, mask: 0, scheme: scheme), "\(scheme)")
        }
    }
}
