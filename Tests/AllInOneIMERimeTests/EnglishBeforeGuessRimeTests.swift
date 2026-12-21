@testable import AllInOneIMECore
import Foundation
import Testing
@testable import AllInOneIMERime

extension RimeEngineTests {
    @Test func englishWordsComeBeforeGuessesFromInitials() throws {
        let composer = try englishBeforeGuessComposer()
        for word in ["what", "that", "test", "must", "for"] {
            for ch in word { _ = composer.handleKeyDown(key(ch)) }
            let first = try #require(composer.engineState.candidates.first?.text)
            #expect(first == word, "\(word): \(composer.engineState.candidates.prefix(5).map(\.text))")
            let put = composer.handleKeyDown(space).effects.compactMap { if case let .commit(text) = $0 { text } else { nil } }
            #expect(put == [word], "\(word)")
            _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.escape, characters: "\u{1B}"))
        }
    }

    @Test func pinyinAndAbbreviationsStayChineseFirst() throws {
        let composer = try englishBeforeGuessComposer()
        for word in ["women", "ta", "hao", "wo", "he", "she", "you", "can", "wsm", "css"] {
            for ch in word { _ = composer.handleKeyDown(key(ch)) }
            let first = try #require(composer.engineState.candidates.first?.text)
            #expect(first.containsHan, "\(word): \(composer.engineState.candidates.prefix(5).map(\.text))")
            _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.escape, characters: "\u{1B}"))
        }
    }

    private func englishBeforeGuessComposer() throws -> Composer {
        _ = try RimeFixture.startup.get()
        let dictionary = try #require(RimeService.shared.englishDictionary(waitingUpTo: 30))
        let engine = EnglishWordsEngine(base: try RimeFixture.session(), dictionary: dictionary,
                                        words: EnglishWords.offered(.default, jargon: []))
        return Composer(engine: engine, actionKey: .enter)
    }
}
