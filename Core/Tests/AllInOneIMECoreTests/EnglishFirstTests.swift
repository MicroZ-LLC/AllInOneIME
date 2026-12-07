import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// English words typed in the Chinese input without switching (`EnglishWordsEngine.englishFirst`, `spaced`): with a
/// stand-in for librime whose pages the test sets.
struct EnglishFirstTests {
    func composer(words: [String] = [], removed: [String] = [], _ pages: [String: [String]] = [:]) -> (Composer, EnglishWordsEngine) {
        let fake = FakeEngine()
        for (letters, page) in pages { fake.dictionary[letters] = page }
        let engine = EnglishWordsEngine(base: fake, dictionary: EnglishDictionary(["hello", "can", "kubectl", "the"]), words: words,
                                        removedCandidates: removed)
        return (Composer(engine: engine, actionKey: .enter), engine)
    }

    func type(_ letters: String, _ composer: Composer) {
        for character in letters { _ = composer.handleKeyDown(KeyEvent(keyCode: 0, characters: String(character))) }
    }

    func shown(_ composer: Composer) -> [String] { composer.engineState.candidates.map(\.text) }

    func commits(_ response: Composer.Response) -> [String] {
        response.effects.compactMap { if case let .commit(text) = $0 { text } else { nil } }
    }

    @Test func lettersThatAreNoPinyinAndAnEnglishWordHaveTheWordFirst() {
        // librime puts its English word second, after a reading of the letters as initials.
        let (composer, _) = composer(["hello": ["合理了", "hello", "何鲁丽"]])
        type("hello", composer)
        #expect(shown(composer) == ["hello", "合理了", "何鲁丽"])
        #expect(commits(composer.handleKeyDown(FakeHost.space)) == ["hello"])
        // A word rime-ice has that the page doesn't show: librime offers those itself where they are no pinyin.
        type("kubectl", composer)
        #expect(shown(composer).first == "kubectl")
    }

    @Test func pinyinStaysChineseFirstUnlessEnglishIsBeforeTheCaret() {
        let (composer, engine) = composer(["can": ["参", "残"], "the": ["他和", "她和"]])
        type("can", composer)
        #expect(shown(composer) == ["参", "残"], "pinyin: as before")
        _ = composer.handleKeyDown(FakeHost.escape)
        engine.englishBefore = true
        type("can", composer)
        #expect(shown(composer) == ["can", "参", "残"])
        #expect(commits(composer.handleKeyDown(FakeHost.space)) == ["can"])
        type("the", composer)
        #expect(shown(composer).first == "the")
        _ = composer.handleKeyDown(FakeHost.escape)
        // Letters that are no word stay as they were.
        type("nihao", composer)
        #expect(shown(composer).first == "你好")
    }

    @Test func theUsersOwnWordsAndRemovedOnes() {
        let (own, ownEngine) = composer(words: ["Bedrock"], ["bedrock": ["被的rock"]])
        ownEngine.englishBefore = true
        type("bedrock", own)
        #expect(shown(own).first == "Bedrock")
        let (removed, _) = composer(removed: ["hello"], ["hello": ["合理了", "hello"]])
        type("hello", removed)
        #expect(shown(removed).first == "合理了", "removed: never put first")
    }

    @Test func aWordPickedRightAfterALatinLetterGoesInAfterASpace() {
        let (composer, engine) = composer(["hello": ["合理了", "hello"]])
        engine.spaceBefore = true
        type("hello", composer)
        #expect(commits(composer.handleKeyDown(FakeHost.space)) == [" hello"])
        // A digit picks as Space does.
        type("hello", composer)
        #expect(commits(composer.handleKeyDown(KeyEvent(keyCode: 0, characters: "1"))) == [" hello"])
        // Chinese goes in as it is; so do the letters put in as typed with Return.
        type("nihao", composer)
        #expect(commits(composer.handleKeyDown(FakeHost.space)) == ["你好"])
        type("hello", composer)
        #expect(commits(composer.handleKeyDown(FakeHost.enter)) == ["hello"])
        engine.spaceBefore = false
        type("hello", composer)
        #expect(commits(composer.handleKeyDown(FakeHost.space)) == ["hello"])
    }

    /// A Shuangpin scheme's keys read nearly every pair of letters as pinyin: nothing is put first there.
    @Test func onlyInFullPinyin() {
        let fake = FakeEngine()
        fake.dictionary["can"] = ["参", "残"]
        fake.dictionary["hello"] = ["合理了", "hello"]
        let engine = EnglishWordsEngine(base: SchemaTaking(fake), dictionary: EnglishDictionary(["hello", "can"]))
        let composer = Composer(engine: engine, actionKey: .enter)
        #expect(engine.selectSchema(PinyinScheme.xiaohe.schema) && engine.scheme == .xiaohe)
        engine.englishBefore = true
        type("can", composer)
        #expect(shown(composer).first == "参")
        _ = composer.handleKeyDown(FakeHost.escape)
        type("hello", composer)
        #expect(shown(composer).first == "合理了")
    }
}

/// `base`, taking any schema it is given (`FakeEngine` takes none).
private final class SchemaTaking: PinyinEngine {
    let base: FakeEngine
    init(_ base: FakeEngine) { self.base = base }
    func processKey(_ keycode: Int32, mask: Int32) -> Bool { base.processKey(keycode, mask: mask) }
    func takeCommit() -> String? { base.takeCommit() }
    func snapshot() -> EngineSnapshot { base.snapshot() }
    func selectCandidate(onPage index: Int) -> Bool { base.selectCandidate(onPage: index) }
    func commitComposition() -> String? { base.commitComposition() }
    var rawInput: String { base.rawInput }
    func clearComposition() { base.clearComposition() }
    func setAsciiMode(_ on: Bool) { base.setAsciiMode(on) }
    func selectSchema(_ id: String) -> Bool { true }
}
