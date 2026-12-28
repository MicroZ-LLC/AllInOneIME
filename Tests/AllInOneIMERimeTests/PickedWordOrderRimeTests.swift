@testable import AllInOneIMECore
@testable import AllInOneIMERime
import Foundation
import Testing

extension RimeEngineTests {
    @Test(arguments: [("yyds", 4), ("gongyi", 2)])
    func aWordPickedOnceComesFirst(letters: String, length: Int) throws {
        let composer = try PickedWord.composer()
        let shown = PickedWord.shown(letters, composer)
        let word = try #require(shown.dropFirst().first { $0.count == length && $0.containsHan && $0 != shown.first }, "\(shown)")
        try PickedWord.pick(word, for: letters, composer)
        #expect(PickedWord.first(letters, composer) == word)
    }

    @Test(arguments: [("xswl", "笑死我了"), ("nsdd", "南山大道"), ("shiji", "市级")])
    func aWordPickedAgainAfterItWasDeletedComesFirst(letters: String, word: String) throws {
        let composer = try PickedWord.composer()
        #expect(PickedWord.first(letters, composer) != word, "not first before it's picked")
        for _ in 0..<2 {
            try PickedWord.pick(word, for: letters, composer)
            PickedWord.delete(word, composer)
        }
        #expect(PickedWord.first(letters, composer) == word)
    }

    @Test func aWordPickedByMistakeAndDeletedIsNotLearned() throws {
        let composer = try PickedWord.composer()
        let before = PickedWord.first("bhys", composer)
        #expect(before != "碧海银沙")
        try PickedWord.pick("碧海银沙", for: "bhys", composer)
        PickedWord.delete("碧海银沙", composer)
        #expect(PickedWord.first("bhys", composer) == before)
    }

    @Test func aWordOfTheUsersOwnPickedInBetweenMakesItAMistakeAgain() throws {
        let words = EnglishWordsEngine(base: try RimeFixture.session(), dictionary: EnglishDictionary([]), words: ["zorblax"])
        let composer = Composer(engine: words, actionKey: .enter)
        let before = PickedWord.first("bhys", composer)
        #expect(before != "碧海银沙")
        try PickedWord.pick("碧海银沙", for: "bhys", composer)
        PickedWord.delete("碧海银沙", composer)
        try PickedWord.pick("zorblax", for: "zorblax", composer)
        try PickedWord.pick("碧海银沙", for: "bhys", composer)
        PickedWord.delete("碧海银沙", composer)
        #expect(PickedWord.first("bhys", composer) == before)
    }

    @Test func aSessionHandedBackKeepsNoPickForTheNextOne() throws {
        let session = try RimeFixture.session()
        let composer = Composer(engine: session, actionKey: .enter)
        let before = PickedWord.first("bhys", composer)
        #expect(before != "碧海银沙")
        try PickedWord.pick("碧海银沙", for: "bhys", composer)
        PickedWord.delete("碧海银沙", composer)
        RimeService.shared.handBack(session)
        let next = try PickedWord.composer()
        try PickedWord.pick("碧海银沙", for: "bhys", next)
        PickedWord.delete("碧海银沙", next)
        #expect(PickedWord.first("bhys", next) == before)
    }

    @Test func aWordPickedAgainAfterItWasDeletedStaysFirstInTheNextSession() throws {
        let composer = try PickedWord.composer()
        let word = try #require(PickedWord.shown("ssmy", composer).dropFirst().first { $0.count == 4 && $0.containsHan })
        for _ in 0..<3 {
            try PickedWord.pick(word, for: "ssmy", composer)
            PickedWord.delete(word, composer)
        }
        RimeService.shared.redeploy()
        #expect(RimeService.shared.waitUntilReady(timeout: 120))
        #expect(PickedWord.first("ssmy", try PickedWord.composer()) == word)
    }
}

private enum PickedWord {
    static func composer() throws -> Composer {
        Composer(engine: try RimeFixture.session(), actionKey: .enter)
    }

    static func typeIn(_ letters: String, _ composer: Composer) {
        for letter in letters { _ = composer.handleKeyDown(key(letter)) }
    }

    static func shown(_ letters: String, _ composer: Composer) -> [String] {
        typeIn(letters, composer)
        defer { _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.escape, characters: "\u{1B}")) }
        return composer.engineState.candidates.map(\.text)
    }

    static func first(_ letters: String, _ composer: Composer) -> String? { shown(letters, composer).first }

    static func pick(_ word: String, for letters: String, _ composer: Composer) throws {
        typeIn(letters, composer)
        for _ in 0..<15 {
            if let index = composer.engineState.candidates.firstIndex(where: { $0.text == word }) {
                _ = composer.choose(index: index)
                #expect(!composer.engineState.isComposing)
                return
            }
            _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.pageDown, characters: "\u{F72D}"))
        }
        Issue.record("\(word) isn't among the candidates for \(letters)")
    }

    static func delete(_ word: String, _ composer: Composer) {
        for _ in word {
            let backspace = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}"))
            #expect(!backspace.handled, "the app deletes the character")
        }
    }
}
