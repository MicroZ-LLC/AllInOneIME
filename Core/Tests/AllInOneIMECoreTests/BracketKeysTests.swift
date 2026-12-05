import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// "[" and "]" with a candidate highlighted, and the ";" Microsoft, Sogou and Ziguang Shuangpin type a final with (0.7.7),
// beyond the acceptance tests (which type in the real librime): the shared rules, and the engines over a stand-in for
// librime that lets a mark through with nothing composed (English punctuation's). Every word and phrase is made up.

/// FakeEngine in whatever scheme is selected: ";" is one of its letters while composing (Microsoft, Sogou and Ziguang
/// Shuangpin's final), and a mark it doesn't take with nothing composed, as FakeEngine's "[" (English punctuation's).
private final class SchemeEngine: PinyinEngine {
    let base = FakeEngine()

    init() { base.dictionary["lim"] = ["里面", "厘米"] }

    func selectSchema(_ id: String) -> Bool { true }
    func processKey(_ keycode: Int32, mask: Int32) -> Bool {
        if keycode == 0x3B, mask == 0, !base.input.isEmpty {
            base.input.append(";")
            return true
        }
        return base.processKey(keycode, mask: mask)
    }

    func takeCommit() -> String? { base.takeCommit() }
    func snapshot() -> EngineSnapshot { base.snapshot() }
    func selectCandidate(onPage index: Int) -> Bool { base.selectCandidate(onPage: index) }
    func deleteCandidate(onPage index: Int) -> Bool { base.deleteCandidate(onPage: index) }
    func commitComposition() -> String? { base.commitComposition() }
    var rawInput: String { base.rawInput }
    func clearComposition() { base.clearComposition() }
    func setAsciiMode(_ on: Bool) { base.setAsciiMode(on) }
}

@Suite("Bracket keys")
struct BracketKeysTests {
    static let word = "Limvex"
    static let chinesePhrase = "示例短语"
    static let semicolonSchemes: Set<PinyinScheme> = [.microsoft, .sogou, .ziguang]

    static func key(_ character: Character) -> Int32 { Int32(character.asciiValue ?? 0) }

    static func type(_ keys: String, into engine: PinyinEngine) {
        engine.clearComposition()
        _ = engine.takeCommit()
        for key in keys.unicodeScalars { _ = engine.processKey(Int32(key.value), mask: 0) }
    }

    /// The made-up word offered among the candidates of `scheme`, the Text Replacement `phrase` for "wo".
    static func engine(_ scheme: PinyinScheme, phrase: String = chinesePhrase) -> TextReplacementsEngine {
        let level = EnglishWordsEngine(base: SchemeEngine(), dictionary: EnglishDictionary([]), words: [word])
        _ = level.selectSchema(scheme.schema)
        return TextReplacementsEngine(base: level) { ["wo": phrase] }
    }

    /// The keys a scheme types with among the punctuation keys: ";" in three Shuangpin schemes and Zhuyin, Zhuyin's
    /// , . / - too; never with a modifier (⇧; is ":", punctuation everywhere), never "[" or "]".
    @Test(arguments: PinyinScheme.allCases)
    func theKeysASchemeTypesWith(_ scheme: PinyinScheme) {
        let semicolon = Self.semicolonSchemes.contains(scheme) || scheme == .zhuyin
        #expect(scheme.typesWith(Self.key(";"), mask: 0) == semicolon, "\(scheme)")
        #expect(!scheme.typesWith(Self.key(":"), mask: RimeKey.shiftMask) && !scheme.typesWith(Self.key(";"), mask: RimeKey.shiftMask))
        for key: Character in [",", ".", "/", "-"] { #expect(scheme.typesWith(Self.key(key), mask: 0) == (scheme == .zhuyin)) }
        for key: Character in ["[", "]", "'", "\\"] { #expect(!scheme.typesWith(Self.key(key), mask: 0), "\(scheme): \(key)") }
    }

    /// A phrase's character "[" and "]" put in: the first and last of one in Chinese, its spaces and lines aside, in
    /// full pinyin and Shuangpin; none (the whole phrase, then the mark) in Latin text, in Wubi and Zhuyin, for another key.
    @Test func thePhrasesCharacter() {
        let (left, right) = (Self.key("["), Self.key("]"))
        func character(_ phrase: String, _ key: Int32, _ scheme: PinyinScheme = .full, mask: Int32 = 0) -> String? {
            TextReplacementsEngine.character(of: phrase, for: key, mask: mask, scheme: scheme)
        }
        #expect(character(Self.chinesePhrase, left) == "示" && character(Self.chinesePhrase, right) == "语")
        #expect(character(Self.chinesePhrase, right, .microsoft) == "语" && character(Self.chinesePhrase, left, .xiaohe) == "示")
        #expect(character(" 示例\n短语\n", left) == "示" && character(" 示例\n短语\n", right) == "语")
        #expect(character("Example 示例", left) == "E", "Chinese with Latin text in it: its first character all the same")
        #expect(character("Example phrase", left) == nil && character("Example phrase", right) == nil)
        #expect(character(Self.chinesePhrase, left, .wubi) == nil && character(Self.chinesePhrase, right, .zhuyin) == nil)
        #expect(character(Self.chinesePhrase, Self.key(",")) == nil && character(Self.chinesePhrase, left, mask: RimeKey.shiftMask) == nil)
    }

    /// An English word highlighted: "[" and "]" put it in, then the mark as librime puts it in with nothing composed;
    /// one librime doesn't take (English punctuation's) is let through to the field, never swallowed.
    @Test(arguments: [PinyinScheme.full, .xiaohe, .microsoft])
    func anEnglishWordGoesInThenTheBracket(_ scheme: PinyinScheme) {
        let engine = Self.engine(scheme)
        for bracket: Character in ["[", "]"] {
            Self.type("limvex", into: engine)
            #expect(engine.snapshot().candidates.first?.text == Self.word && engine.snapshot().highlighted == 0)
            let handled = engine.processKey(Self.key(bracket), mask: 0)
            #expect(engine.takeCommit() == Self.word && !handled, "\(scheme), \(bracket): the word, then the key let through")
            #expect(!engine.snapshot().isComposing)
        }
    }

    /// ";" with an English word highlighted: a final in Microsoft, Sogou and Ziguang Shuangpin (nothing goes in, the
    /// composition goes on), else a mark after the word; ⇧; (":") a mark after the word in every scheme.
    @Test(arguments: [PinyinScheme.full, .xiaohe, .microsoft, .sogou, .ziguang])
    func theSemicolonWithAnEnglishWordHighlighted(_ scheme: PinyinScheme) {
        let engine = Self.engine(scheme)
        Self.type("limvex", into: engine)
        _ = engine.processKey(Self.key(";"), mask: 0)
        if Self.semicolonSchemes.contains(scheme) {
            #expect(engine.takeCommit() == nil && engine.rawInput == "limvex;", "\(scheme)")
        } else {
            #expect(engine.takeCommit() == Self.word && engine.rawInput.isEmpty, "\(scheme)")
        }
        Self.type("limvex", into: engine)
        let handled = engine.processKey(Self.key(":"), mask: RimeKey.shiftMask)
        #expect(engine.takeCommit() == Self.word && !handled && engine.rawInput.isEmpty, "\(scheme): ⇧;")
    }

    /// A Text Replacement phrase in Chinese moved onto: "[" and "]" its first or last character alone in full pinyin and
    /// Shuangpin, the composition ended; in Wubi the whole phrase, then the mark (let through here), as before.
    @Test func aChinesePhrasesCharacterInPinyinTheWholePhraseInWubi() {
        for scheme in [PinyinScheme.full, .sogou] {
            let engine = Self.engine(scheme)
            for (bracket, wanted) in [("[", "示"), ("]", "语")] as [(Character, String)] {
                Self.type("wo", into: engine)
                _ = engine.processKey(RimeKey.down, mask: 0)
                #expect(engine.snapshot().highlighted == 1)
                let handled = engine.processKey(Self.key(bracket), mask: 0)
                #expect(engine.takeCommit() == wanted && handled && engine.rawInput.isEmpty, "\(scheme), \(bracket)")
            }
        }
        let wubi = Self.engine(.wubi)
        Self.type("wo", into: wubi)
        _ = wubi.processKey(RimeKey.down, mask: 0)
        let handled = wubi.processKey(Self.key("["), mask: 0)
        #expect(wubi.takeCommit() == Self.chinesePhrase && !handled && wubi.rawInput.isEmpty)
    }

    /// A Text Replacement phrase in Latin text moved onto, then "[": the phrase, then the bracket librime doesn't take
    /// with nothing composed, let through to the field.
    @Test func aLatinPhraseThenTheBracketLetThrough() {
        let engine = Self.engine(.full, phrase: "Example phrase")
        Self.type("wo", into: engine)
        _ = engine.processKey(RimeKey.down, mask: 0)
        let handled = engine.processKey(Self.key("["), mask: 0)
        #expect(engine.takeCommit() == "Example phrase" && !handled && engine.rawInput.isEmpty)
    }
}

/// The same in a field: the key the engine lets through after the candidate goes in after it.
@Suite(.serialized)
struct BracketKeysSessionTests {
    @Test func theBracketReachesTheFieldAfterTheWord() async {
        await withInterfaceLanguage("en") {
            var config = Config.default
            config.uiLanguage = "en"
            config.setOrder([Language.chinese, .english])
            config.englishWords = [BracketKeysTests.word]
            let settings = config
            var services = SessionServices(loadSettings: { settings })
            services.levelOne = { .engine(SchemeEngine()) }
            services.englishDictionary = { EnglishDictionary([]) }  // the words are offered where rime-ice's dictionary is
            let host = FakeHost(services: services)
            host.appTypesKeys = true
            host.focus()
            host.type("limvex")
            #expect(host.composer.engineState.candidates.first?.text == BracketKeysTests.word)
            host.type("[")
            #expect(host.document == BracketKeysTests.word + "[" && host.marked.isEmpty)
        }
    }
}
