@testable import AllInOneIMECore
import Foundation
import Testing
@testable import AllInOneIMERime

/// English words typed in the Chinese input without switching (`EnglishWordsEngine.englishFirst`, `spaced`), with the real
/// librime and rime-ice's English dictionary. In the serialized suite.
extension RimeEngineTests {
    /// Letters that are no pinyin and an English word: the word first, so Space puts it in (librime did so for these
    /// before, and still does).
    @Test func englishWordsThatAreNoPinyinComeFirst() throws {
        let (composer, _) = try englishFirstComposer()
        for word in ["hello", "github", "kubectl", "thanks", "world", "python"] {
            for ch in word { _ = composer.handleKeyDown(key(ch)) }
            let first = try #require(composer.engineState.candidates.first?.text)
            #expect(EnglishWords.key(first) == word, "\(word): \(composer.engineState.candidates.prefix(5).map(\.text))")
            let put = composer.handleKeyDown(space).effects.compactMap { if case let .commit(text) = $0 { text } else { nil } }
            #expect(put == [first], "\(word)")
        }
    }

    /// Letters that are pinyin too ("can", "he", and "the", which rime-ice reads as t-he) stay Chinese first; after an
    /// English word and a space, the English word comes first.
    @Test func pinyinThatIsAnEnglishWordAfterEnglish() throws {
        let (composer, engine) = try englishFirstComposer()
        for word in ["can", "he", "me", "long", "man", "the"] {
            for ch in word { _ = composer.handleKeyDown(key(ch)) }
            let first = try #require(composer.engineState.candidates.first?.text)
            #expect(first.containsHan, "\(word): \(composer.engineState.candidates.prefix(5).map(\.text))")
            _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.escape, characters: "\u{1B}"))
        }
        engine.englishBefore = true
        for word in ["can", "he", "me", "long", "man", "the"] {
            for ch in word { _ = composer.handleKeyDown(key(ch)) }
            #expect(composer.engineState.candidates.first?.text == word, "\(word): \(composer.engineState.candidates.prefix(5).map(\.text))")
            let put = composer.handleKeyDown(space).effects.compactMap { if case let .commit(text) = $0 { text } else { nil } }
            #expect(put == [word])
        }
        // Pinyin that is no English word stays Chinese.
        for ch in "nihao" { _ = composer.handleKeyDown(key(ch)) }
        #expect(composer.engineState.candidates.first?.text.containsHan == true)
        _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.escape, characters: "\u{1B}"))
    }

    @Test func anEnglishWordAfterALatinLetterTakesASpace() throws {
        let (composer, engine) = try englishFirstComposer()
        engine.spaceBefore = true
        for ch in "hello" { _ = composer.handleKeyDown(key(ch)) }
        let put = composer.handleKeyDown(space).effects.compactMap { if case let .commit(text) = $0 { text } else { nil } }
        #expect(put == [" hello"])
        for ch in "nihao" { _ = composer.handleKeyDown(key(ch)) }
        let chinese = composer.handleKeyDown(space).effects.compactMap { if case let .commit(text) = $0 { text } else { nil } }
        #expect(chinese.first?.hasPrefix(" ") == false && chinese.first?.containsHan == true, "\(chinese)")
    }

    private func englishFirstComposer() throws -> (Composer, EnglishWordsEngine) {
        _ = try RimeFixture.startup.get()
        let dictionary = try #require(RimeService.shared.englishDictionary(waitingUpTo: 30))
        let engine = EnglishWordsEngine(base: try RimeFixture.session(), dictionary: dictionary,
                                        words: EnglishWords.offered(.default, jargon: []))
        return (Composer(engine: engine, actionKey: .enter), engine)
    }
}
