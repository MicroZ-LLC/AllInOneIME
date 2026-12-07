import AllInOneIMECore
import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMERime

/// The caret in the pinyin with the real librime (rime-ice), beyond what PinyinCaretRimeAcceptanceTests checks: with a part
/// picked ("但我知道w da"), the start of the pinyin is where what is picked ends: ← there does nothing (librime's ⌥←
/// would go round to the end) and the part stays picked; with English words among the candidates (`EnglishWordsEngine`)
/// ← → move the caret as with librime alone.
extension RimeEngineTests {
    @Suite(.enabled(if: PinyinCaretRime.dataAvailable || RimeFixture.dataRequired, "needs rime-ice's data (make deps)"))
    struct PinyinCaretRimeTests {
        static let left = KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}")
        static let right = KeyEvent(keyCode: VirtualKey.right, characters: "\u{F703}")

        /// A composer over `engine` in a row, `typed` typed in `scheme`.
        static func typing(_ engine: PinyinEngine, _ typed: String = "dwzdwda", scheme: PinyinScheme = .full) -> Composer {
            let composer = Composer(engine: engine, actionKey: .enter)
            composer.pinyinScheme = scheme
            composer.horizontalCandidates = true
            for character in typed { _ = composer.handleKeyDown(key(character)) }
            return composer
        }

        static func line(_ state: EngineSnapshot) -> String {
            String(state.preedit.prefix(state.cursor)) + "|" + String(state.preedit.dropFirst(state.cursor))
        }

        static func press(_ composer: Composer, _ event: KeyEvent, _ what: String) {
            let response = composer.handleKeyDown(event)
            #expect(response.handled && commits(response.effects).isEmpty, "\(what): taken, nothing put in")
        }

        /// "但我知道" picked (the second candidate), "w da" left: ← moves the caret back to where the pick ends, then does
        /// nothing there; the pick stays, the candidates are those for what follows it.
        @Test func leftStopsWhereWhatIsPickedEnds() throws {
            let composer = Self.typing(try RimeFixture.session())
            defer { composer.engine?.clearComposition() }
            let index = try #require(composer.engineState.candidates.firstIndex { $0.text == "但我知道" }, "\(composer.engineState)")
            Self.press(composer, key(Character(String(index + 1))), "\(index + 1) picks 但我知道")
            try #require(Self.line(composer.engineState) == "但我知道w da|", "\(Self.line(composer.engineState))")
            Self.press(composer, Self.left, "←")
            #expect(Self.line(composer.engineState) == "但我知道w|da", "\(Self.line(composer.engineState))")
            Self.press(composer, Self.left, "←")
            let start = composer.engineState
            #expect(Self.line(start) == "但我知道|w da", "\(Self.line(start))")
            for _ in 0..<2 {
                Self.press(composer, Self.left, "← at the start")
                #expect(composer.engineState == start, "← at the start: nothing (\(Self.line(composer.engineState)))")
            }
            Self.press(composer, Self.right, "→ from the start")
            #expect(Self.line(composer.engineState) == "但我知道w|da", "\(Self.line(composer.engineState))")
        }

        /// With English words (`EnglishWordsEngine`, as the app has it): the same caret, the same keys. "bedrock" has the
        /// word first (the letters as typed, the caret at their end): ← moves librime's caret, and the page is librime's for
        /// the letters before it; back at the end (→ a letter at a time), the word is first again, highlighted.
        @Test(arguments: ["dwzdwda", "bedrock"])
        func englishWordsMoveTheSameCaret(typed: String) throws {
            _ = try RimeFixture.startup.get()
            let dictionary = try #require(RimeService.shared.englishDictionary(waitingUpTo: 30))
            let alone = Self.typing(try RimeFixture.session(), typed)
            let english = Self.typing(EnglishWordsEngine(base: try RimeFixture.session(), dictionary: dictionary,
                                                         words: EnglishWords.offered(.default, jargon: [])), typed)
            defer { alone.engine?.clearComposition(); english.engine?.clearComposition() }
            let start = english.engineState
            if typed == "bedrock" { #expect(start.candidates.first?.text == "Bedrock" && start.highlighted == 0, "\(start)") }
            for (event, name) in [(Self.left, "←"), (Self.left, "←"), (Self.right, "→")] {
                Self.press(alone, event, name)
                Self.press(english, event, name)
                #expect(Self.line(english.engineState) == Self.line(alone.engineState) && english.engineState.cursor < english.engineState.preedit.count,
                        "\(name): \(Self.line(english.engineState)), librime alone: \(Self.line(alone.engineState))")
                #expect(english.engineState.candidates.map(\.text) == alone.engineState.candidates.map(\.text) && english.engineState.highlighted == 0,
                        "\(name): librime's page for the letters before the caret (\(english.engineState.candidates.map(\.text)))")
            }
            // → a letter at a time (owner, 2026-12-03: as Apple's Pinyin) to the end.
            for _ in 0..<typed.count where english.engineState.cursor < english.engineState.preedit.count {
                Self.press(english, Self.right, "→ to the end")
            }
            #expect(english.engineState == start, "back at the end: as typed (\(english.engineState))")
        }

        /// "Bedrock" first (`EnglishWordsEngine`), → onto librime's first candidate (librime's own highlight still on it)
        /// or further, then a click at the end of the pinyin: the highlight back on the word, the caret drawn again.
        @Test(arguments: [1, 3])
        func aClickWithAnEnglishWordFirstHighlightsIt(rights: Int) throws {
            _ = try RimeFixture.startup.get()
            let dictionary = try #require(RimeService.shared.englishDictionary(waitingUpTo: 30))
            let base = try RimeFixture.session()
            let english = Self.typing(EnglishWordsEngine(base: base, dictionary: dictionary, words: EnglishWords.offered(.default, jargon: [])), "bedrock")
            defer { english.engine?.clearComposition() }
            let start = english.engineState
            try #require(start.candidates.first?.text == "Bedrock" && start.highlighted == 0, "\(start)")
            for _ in 0..<rights { Self.press(english, Self.right, "→ at the end") }
            #expect(english.engineState.highlighted == rights && base.snapshot().highlighted == rights - 1 && english.hidesPinyinCaret)
            // At the end of the line as the panel shows it (`markedText`: the pinyin in syllables, not librime's own line).
            let effects = english.placeCaret(atIndex: english.markedText.count)
            #expect(english.engineState == start && !english.hidesPinyinCaret, "\(english.engineState)")
            #expect(effects.contains(.updateMarkedText) && commits(effects).isEmpty)
        }

        /// rime-ice's reverse lookup by a character's parts (`uU`, its tips "〔拆字〕"): librime keeps the tips out of the
        /// preedit ("shui", the caret at its end), so → there browses the candidates as at the end of any pinyin, never
        /// librime's ⌥→ (rime-ice's right_by_syllable, which goes round to the start).
        @Test func rightAtTheEndOfAReverseLookupBrowses() throws {
            let composer = Self.typing(try RimeFixture.session(), "uUshui")
            defer { composer.engine?.clearComposition() }
            let start = composer.engineState
            try #require(start.cursor == start.preedit.count && start.candidates.count > 2, "\(Self.line(start)) \(start.candidates)")
            Self.press(composer, Self.right, "→ at the end")
            Self.press(composer, Self.right, "→ again")
            #expect(composer.engineState.highlighted == 2 && Self.line(composer.engineState) == Self.line(start) && composer.hidesPinyinCaret,
                    "\(Self.line(composer.engineState)), highlighted \(composer.engineState.highlighted)")
        }

        /// Each place in the line clicked (`Composer.placeCaret(atIndex:)`): the caret after the letters before it.
        @Test func aClickPlacesTheCaret() throws {
            try Self.checkClicks("full pinyin", typed: "dwzdwda", exact: true) { try RimeFixture.session() }
            try Self.checkClicks("full pinyin", typed: "nihaoshijie", exact: true) { try RimeFixture.session() }
        }

        /// A click with a part picked: in the part, the caret goes to where it ends; after it, between the letters
        /// clicked. The part stays picked.
        @Test func aClickKeepsWhatIsPicked() throws {
            let composer = Self.typing(try RimeFixture.session())
            defer { composer.engine?.clearComposition() }
            Self.press(composer, key("2"), "2 picks 但我知道")
            try #require(Self.line(composer.engineState) == "但我知道w da|", "\(Self.line(composer.engineState))")
            _ = composer.placeCaret(atIndex: 1)
            #expect(Self.line(composer.engineState) == "但我知道|w da", "in the part picked: \(Self.line(composer.engineState))")
            _ = composer.placeCaret(atIndex: 6)
            #expect(Self.line(composer.engineState) == "但我知道w|da", "after it: \(Self.line(composer.engineState))")
            _ = composer.placeCaret(atIndex: 99)
            #expect(Self.line(composer.engineState) == "但我知道w da|", "past the end: \(Self.line(composer.engineState))")
        }

        /// A click where the caret is while the candidates are browsed: the highlight back on the first, the caret drawn.
        @Test func aClickWhileBrowsingHighlightsTheFirst() throws {
            let composer = Self.typing(try RimeFixture.session())
            defer { composer.engine?.clearComposition() }
            Self.press(composer, Self.right, "→ at the end")
            Self.press(composer, Self.right, "→ at the end")
            #expect(composer.engineState.highlighted == 2 && composer.hidesPinyinCaret)
            // At the end of the line as the panel shows it (`markedText`: the pinyin in syllables, not librime's own line).
            let effects = composer.placeCaret(atIndex: composer.markedText.count)
            #expect(composer.engineState.highlighted == 0 && Self.line(composer.engineState) == "d w z d w da|" && !composer.hidesPinyinCaret)
            #expect(effects.contains(.updateMarkedText) && commits(effects).isEmpty)
        }

        /// Every place in `typed`'s line (as typed, the caret at its end) clicked, each on a composition of its own made by
        /// `make`: the caret goes to the stop nearest the letters before the click (`PinyinCaret.letters`), of those
        /// librime's caret has (its own ← → from Home, a letter at a time: a Shuangpin key spells out more than one, so
        /// it has fewer stops than letters; `exact`: one at each letter). The highlight on the first candidate of the
        /// first page, nothing put in, the pinyin as typed.
        static func checkClicks(_ label: String, typed: String, scheme: PinyinScheme = .full, exact: Bool,
                                make: () throws -> PinyinEngine) throws {
            let reference = Self.typing(try make(), typed, scheme: scheme)
            let line = reference.engineState.preedit
            let engine = try #require(reference.engine)
            _ = engine.processKey(RimeKey.home, mask: 0)
            var stops = [PinyinCaret.letters(before: engine.snapshot().cursor, in: engine.snapshot().preedit)]
            for _ in 0..<typed.count {
                _ = engine.processKey(RimeKey.right, mask: 0)
                stops.append(PinyinCaret.letters(before: engine.snapshot().cursor, in: engine.snapshot().preedit))
            }
            engine.clearComposition()
            for index in 0...line.count {
                let composer = Self.typing(try make(), typed, scheme: scheme)
                defer { composer.engine?.clearComposition() }
                let effects = composer.placeCaret(atIndex: index)
                let state = composer.engineState
                let target = PinyinCaret.letters(before: index, in: line)
                let got = PinyinCaret.letters(before: state.cursor, in: state.preedit)
                let nearest = stops.map { abs($0 - target) }.min() ?? 0
                #expect(stops.contains(got) && abs(got - target) == nearest && (!exact || got == target),
                        "\(label) \(typed): a click at \(index) of \"\(line)\": \(Self.line(state)), the stops \(stops)")
                #expect(state.highlighted == 0 && state.pageNumber == 0 && commits(effects).isEmpty && composer.engine?.rawInput == typed,
                        "\(label) \(typed): a click at \(index): \(state)")
            }
        }
    }
}
