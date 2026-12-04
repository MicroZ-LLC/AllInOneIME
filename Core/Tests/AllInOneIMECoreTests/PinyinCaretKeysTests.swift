import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// A stand-in for librime with a caret of its own, as librime moves it (seen with rime-ice): `raw` typed, its syllables
/// ending at `ends`; the preedit spells the syllables before the caret apart and the letters after it as typed
/// ("d w z d w|da"), all of it apart with the caret at the end. ⌥← ⌥→ go a syllable back or on, round to the other end
/// from either end (librime's ⌥← at the start: the end, then a syllable back); ← → a letter; Home End to either end. A
/// move of the caret puts the highlight on the first candidate of the first page; the candidates are those for what is
/// before the caret. ↑↓ move the highlight, Page Up and Down turn the page.
final class CaretEngine: PinyinEngine {
    var raw: String
    let ends: [Int]
    var caret: Int
    var highlighted = 0
    var page = 0
    /// Every key given, in order.
    var keys: [(keycode: Int32, mask: Int32)] = []

    init(_ raw: String = "dwzdwda", ends: [Int] = [1, 2, 3, 4, 5, 7]) {
        (self.raw, self.ends, caret) = (raw, ends, raw.count)
    }

    /// The syllable boundaries the caret stops at with ⌥← ⌥→.
    var stops: [Int] { [0] + ends.filter { $0 < raw.count } + [raw.count] }

    var preedit: String {
        let letters = Array(raw)
        var parts: [String] = []
        var from = 0
        for end in ends where end <= caret && end > from {
            parts.append(String(letters[from..<end]))
            from = end
        }
        if caret > from { parts.append(String(letters[from..<caret])) }
        let before = parts.joined(separator: " ")
        guard caret < letters.count else { return before }
        return caret == 0 ? stopsSpelledOut : before + String(letters[caret...])
    }

    /// All of it apart (librime's preedit with the caret at the start).
    private var stopsSpelledOut: String {
        let letters = Array(raw)
        return zip(stops, stops.dropFirst()).map { String(letters[$0..<$1]) }.joined(separator: " ")
    }

    var cursor: Int {
        guard caret > 0 else { return 0 }
        return caret == raw.count ? preedit.count : preedit.count - (raw.count - caret)
    }

    private func move(to position: Int) {
        caret = position
        (highlighted, page) = (0, 0)
    }

    func processKey(_ keycode: Int32, mask: Int32) -> Bool {
        keys.append((keycode, mask))
        guard !raw.isEmpty || (0x61...0x7A).contains(keycode) else { return false }
        let alt = mask & RimeKey.altMask != 0
        switch keycode {
        case RimeKey.left where alt:
            if caret == 0 { move(to: raw.count) }
            move(to: stops.last { $0 < caret } ?? 0)
        case RimeKey.right where alt:
            move(to: caret == raw.count ? stops[1] : stops.first { $0 > caret } ?? raw.count)
        case RimeKey.left where mask == 0: move(to: max(caret - 1, 0))
        case RimeKey.right where mask == 0: move(to: min(caret + 1, raw.count))
        case RimeKey.home where mask == 0: move(to: 0)
        case RimeKey.end where mask == 0: move(to: raw.count)
        case RimeKey.down where mask == 0: highlighted = min(highlighted + 1, 2)
        case RimeKey.up where mask == 0: highlighted = max(highlighted - 1, 0)
        case RimeKey.pageDown where mask == 0: (page, highlighted) = (page + 1, 0)
        case RimeKey.pageUp where mask == 0: (page, highlighted) = (max(page - 1, 0), 0)
        case RimeKey.escape: raw = ""
        case 0x61...0x7A where mask == 0:
            raw.insert(Character(Unicode.Scalar(UInt8(keycode))), at: raw.index(raw.startIndex, offsetBy: caret))
            move(to: caret + 1)
        default: break
        }
        return true
    }

    func takeCommit() -> String? { nil }

    func snapshot() -> EngineSnapshot {
        guard !raw.isEmpty else { return EngineSnapshot() }
        let before = String(raw.prefix(caret == 0 ? raw.count : caret))
        let candidates = (1...3).map { EngineCandidate(label: String($0), text: "\(before)#\(page)-\($0)") }
        return EngineSnapshot(isComposing: true, preedit: preedit, cursor: cursor, candidates: candidates,
                              highlighted: highlighted, pageNumber: page, isLastPage: false)
    }

    /// Where what is picked ends, in letters (librime's ← there would take the pick back): the caret placed never goes
    /// before it.
    var picked = 0

    func placeCaret(atLetter letter: Int) -> Bool { PinyinCaret.place(self, atLetter: letter, start: picked) }

    func selectCandidate(onPage index: Int) -> Bool { false }
    func commitComposition() -> String? { nil }
    var rawInput: String { raw }
    func clearComposition() { raw = "" }
    func setAsciiMode(_ on: Bool) {}
}

/// librime on Wubi's lookup by pinyin, as it was seen on rime-wubi's wubi86: "zwo" typed, its hint "〔拼音〕" right after
/// the caret ("zwo|〔拼音〕", "zw|〔拼音〕o"); ← → a letter, none past either end; ↑↓ move the highlight.
final class HintEngine: PinyinEngine {
    let raw = "zwo"
    var caret = 3
    var highlighted = 0

    func processKey(_ keycode: Int32, mask: Int32) -> Bool {
        switch keycode {
        case RimeKey.left where mask == 0: (caret, highlighted) = (max(caret - 1, 0), 0)
        case RimeKey.right where mask == 0: (caret, highlighted) = (min(caret + 1, raw.count), 0)
        case RimeKey.down: highlighted = min(highlighted + 1, 2)
        case RimeKey.up: highlighted = max(highlighted - 1, 0)
        default: break
        }
        return true
    }

    func takeCommit() -> String? { nil }

    func snapshot() -> EngineSnapshot {
        let preedit = String(raw.prefix(caret)) + "〔拼音〕" + String(raw.dropFirst(caret))
        let candidates = ["我", "握", "窝"].enumerated().map { EngineCandidate(label: String($0.offset + 1), text: $0.element) }
        return EngineSnapshot(isComposing: true, preedit: preedit, cursor: caret, candidates: candidates, highlighted: highlighted)
    }

    func selectCandidate(onPage index: Int) -> Bool { false }
    func commitComposition() -> String? { nil }
    var rawInput: String { raw }
    func clearComposition() {}
    func setAsciiMode(_ on: Bool) {}
    func placeCaret(atLetter letter: Int) -> Bool { PinyinCaret.place(self, atLetter: letter) }
}

/// The caret in the pinyin (PINYIN-CARET-SPEC.md), over `CaretEngine`: in a row, with the highlight on the first
/// candidate, ← moves the caret to the syllable boundary before it (librime's ← a letter at a time, as a click places it)
/// and → (the caret inside the pinyin) a letter on, librime's → (owner, 2026-12-03, as Apple's Pinyin); → at the end and
/// ← → while browsing the candidates move the highlight; ← at the start does nothing. ⌘← ⌘→ go to the start and end, as
/// Home and End. In a column ← → turn the page as before. The line the panel shows: PinyinCaretDisplayAcceptanceTests.
@Suite(MacTerms())
struct PinyinCaretKeysTests {
    static let left = KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}")
    static let right = KeyEvent(keyCode: VirtualKey.right, characters: "\u{F703}")
    static let commandLeft = KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}", modifiers: .command)
    static let commandRight = KeyEvent(keyCode: VirtualKey.right, characters: "\u{F703}", modifiers: .command)

    /// `dwzdwda` typed over a `CaretEngine` (its preedit "d w z d w da"), the candidates in a row or a column.
    func typing(horizontal: Bool = true) -> (Composer, CaretEngine) {
        let engine = CaretEngine()
        let composer = Composer(engine: engine, actionKey: .enter)
        composer.horizontalCandidates = horizontal
        composer.refreshEngineState()
        engine.keys = []
        return (composer, engine)
    }

    /// The pinyin line with its caret, as `CaretEngine` shows it ("d w z d w|da").
    func line(_ composer: Composer) -> String {
        let state = composer.engineState
        return String(state.preedit.prefix(state.cursor)) + "|" + String(state.preedit.dropFirst(state.cursor))
    }

    func press(_ composer: Composer, _ key: KeyEvent, _ what: String) {
        let response = composer.handleKeyDown(key)
        #expect(response.handled && commits(response.effects).isEmpty && composer.engineState.isComposing, "\(what): taken, nothing put in")
    }

    @Test func leftMovesTheCaretASyllableBack() {
        let (composer, engine) = typing()
        #expect(line(composer) == "d w z d w da|")
        press(composer, Self.left, "←")
        #expect(line(composer) == "d w z d w|da", "← a syllable back: \(line(composer))")
        #expect(!engine.keys.isEmpty && engine.keys.allSatisfy { $0.keycode == RimeKey.left && $0.mask == 0 },
                "← is librime's ← to the syllable's start (\(engine.keys))")
        press(composer, Self.left, "← again")
        #expect(line(composer) == "d w z d|wda" && composer.engineState.highlighted == 0)
    }

    @Test func rightInsideThePinyinMovesTheCaretOnThenBrowsesAtTheEnd() {
        let (composer, engine) = typing()
        press(composer, Self.left, "←")
        press(composer, Self.left, "←")
        engine.keys = []
        press(composer, Self.right, "→ inside")
        #expect(line(composer) == "d w z d w|da", "→ a letter on: \(line(composer))")
        #expect(engine.keys.map(\.keycode) == [RimeKey.right] && engine.keys.map(\.mask) == [0], "librime's → (\(engine.keys))")
        press(composer, Self.right, "→ inside, into da")
        #expect(line(composer) == "d w z d w d|a" && composer.engineState.highlighted == 0)
        press(composer, Self.right, "→ inside")
        #expect(line(composer) == "d w z d w da|" && composer.engineState.highlighted == 0)
        press(composer, Self.right, "→ at the end")
        #expect(line(composer) == "d w z d w da|" && composer.engineState.highlighted == 1, "→ at the end: candidate 2")
    }

    @Test func leftWhileBrowsingGoesBackACandidateThenMovesTheCaret() {
        let (composer, _) = typing()
        press(composer, Self.right, "→ at the end")
        press(composer, Self.right, "→ at the end")
        #expect(composer.engineState.highlighted == 2)
        press(composer, Self.left, "← while browsing")
        press(composer, Self.left, "← while browsing")
        #expect(composer.engineState.highlighted == 0 && line(composer) == "d w z d w da|", "back on candidate 1, the caret at the end")
        press(composer, Self.left, "← on candidate 1")
        #expect(line(composer) == "d w z d w|da")
        // Another page is browsing too: ← there is librime's ↑, not the caret.
        press(composer, downKey, "↓")
        #expect(composer.engineState.pageNumber == 1)
        press(composer, Self.left, "← on another page")
        #expect(line(composer) == "d w z d w|da", "the caret stays while browsing")
    }

    @Test func leftAtTheStartDoesNothing() {
        let (composer, engine) = typing()
        for _ in 0..<6 { press(composer, Self.left, "←") }
        #expect(line(composer) == "|d w z d w da")
        engine.keys = []
        press(composer, Self.left, "← at the start")
        #expect(line(composer) == "|d w z d w da" && engine.keys.isEmpty, "← at the start: nothing (\(line(composer)), \(engine.keys))")
        press(composer, Self.right, "→ from the start")
        #expect(line(composer) == "d|wzdwda")
    }

    @Test func commandArrowsGoToTheStartAndTheEnd() {
        let (composer, engine) = typing()
        press(composer, Self.commandLeft, "⌘←")
        #expect(line(composer) == "|d w z d w da" && engine.keys.last?.keycode == RimeKey.home)
        press(composer, Self.commandRight, "⌘→")
        #expect(line(composer) == "d w z d w da|" && engine.keys.last?.keycode == RimeKey.end)
    }

    /// A click in the pinyin line, at a place in its text (`Composer.placeCaret(atIndex:)`): the caret after the letters
    /// before it (librime's ← → to get there, a letter at a time); before the line its start, past it its end.
    @Test func aClickPlacesTheCaret() {
        for (index, expected) in [(5, "d w z|dwda"), (6, "d w z|dwda"), (1, "d|wzdwda"), (0, "|d w z d w da"), (11, "d w z d w d|a"),
                                  (12, "d w z d w da|"), (99, "d w z d w da|"), (-3, "|d w z d w da")] {
            let (composer, engine) = typing()
            let effects = composer.placeCaret(atIndex: index)
            #expect(line(composer) == expected, "a click at \(index): \(line(composer))")
            #expect(engine.keys.allSatisfy { $0.mask == 0 && [RimeKey.left, RimeKey.right].contains($0.keycode) }, "\(engine.keys)")
            #expect(commits(effects).isEmpty && composer.engineState.highlighted == 0)
            #expect(effects.contains(.updateMarkedText) == (expected != "d w z d w da|"), "\(index): \(effects)")
        }
        // From a caret moved back, a click on its other side.
        let (composer, _) = typing()
        _ = composer.placeCaret(atIndex: 3)
        #expect(line(composer) == "d w|zdwda")
        // The line shows every syllable apart, "d w| z d w da": 9 is after its fifth letter.
        _ = composer.placeCaret(atIndex: 9)
        #expect(line(composer) == "d w z d w|da", "the line as it is now (\(line(composer)))")
    }

    /// A click never puts the caret into what is picked: to where it ends.
    @Test func aClickStopsWhereWhatIsPickedEnds() {
        let (composer, engine) = typing()
        engine.picked = 3
        _ = composer.placeCaret(atIndex: 1)
        #expect(engine.caret == 3, "\(line(composer))")
    }

    /// A click where the caret already is, while the candidates are browsed: the highlight back on the first.
    @Test func aClickWhileBrowsingHighlightsTheFirst() {
        let (composer, _) = typing()
        press(composer, Self.right, "→ at the end")
        #expect(composer.engineState.highlighted == 1)
        let effects = composer.placeCaret(atIndex: 12)
        #expect(composer.engineState.highlighted == 0 && line(composer) == "d w z d w da|" && effects.contains(.updateMarkedText))
    }

    /// With an English word first (`EnglishWordsEngine`: "Bedrock" before librime's candidates), → onto librime's first
    /// candidate (librime's own highlight still on it, 0) or further (librime's moved too), then a click at the end of
    /// the pinyin: the highlight back on the first row, the word, and the caret drawn again.
    @Test(arguments: [1, 3])
    func aClickWithAWordFirstHighlightsTheFirstRow(rights: Int) {
        let base = CaretEngine("bedrock", ends: [3, 5, 6, 7])
        let engine = EnglishWordsEngine(base: base, dictionary: EnglishDictionary([]), words: ["Bedrock"])
        let composer = Composer(engine: engine, actionKey: .enter)
        composer.horizontalCandidates = true
        composer.refreshEngineState()
        #expect(composer.engineState.candidates.first?.text == "Bedrock" && composer.engineState.highlighted == 0, "\(composer.engineState)")
        for _ in 0..<rights { press(composer, Self.right, "→ at the end") }
        #expect(composer.engineState.highlighted == rights && base.highlighted == rights - 1 && composer.hidesPinyinCaret)
        let effects = composer.placeCaret(atIndex: composer.engineState.preedit.count)
        #expect(composer.engineState.highlighted == 0 && composer.engineState.candidates.first?.text == "Bedrock", "\(composer.engineState)")
        #expect(!composer.hidesPinyinCaret && SessionText.panelInput(composer)?.caret == 7 && effects.contains(.updateMarkedText))
        #expect(base.caret == 7 && commits(effects).isEmpty)
    }

    /// The caret isn't drawn while the candidates are browsed (the highlight off the first page's first), and is again
    /// back on it; in either layout. In the panel's line of input: its caret nil.
    @Test(arguments: [true, false])
    func theCaretIsHiddenWhileBrowsing(horizontal: Bool) {
        let (composer, _) = typing(horizontal: horizontal)
        #expect(!composer.hidesPinyinCaret && SessionText.panelInput(composer)?.caret == 12)
        press(composer, horizontal ? Self.right : downKey, "the next candidate")
        #expect(composer.hidesPinyinCaret && SessionText.panelInput(composer)?.caret == nil, "browsing: no caret")
        #expect(SessionText.panelInput(composer)?.text == "d w z d w da")
        press(composer, horizontal ? Self.left : upKey, "back on the first")
        #expect(!composer.hidesPinyinCaret && SessionText.panelInput(composer)?.caret == 12)
        press(composer, horizontal ? downKey : Self.right, "the next page")
        #expect(composer.hidesPinyinCaret && SessionText.panelInput(composer)?.caret == nil, "another page: no caret")
    }

    /// Hindi's spellings, one @'s text and an engine without a caret of its own (FakeEngine's is at the end): a click on
    /// the line moves nothing; Hindi's caret is drawn while its spellings are browsed, as before.
    @Test func aClickWhereThereIsNoCaretToPlace() {
        let hindi = Composer(engine: FakeEngine(), actionKey: .enter)
        hindi.hindiTables = PackData.hindi
        hindi.inputLanguages = [.english, .hindi]
        hindi.setInputMode(.hindi)
        hindi.horizontalCandidates = true
        for character in "kamra" { _ = hindi.handleKeyDown(k(String(character))) }
        _ = hindi.handleKeyDown(Self.right)
        #expect(hindi.engineState.highlighted == 1 && hindi.placeCaret(atIndex: 0).isEmpty && !hindi.hidesPinyinCaret)
        #expect(SessionText.panelInput(hindi)?.caret != nil)
        let engine = CaretEngine("")
        let oneAt = Composer(engine: engine, voiceEnabled: false, actionKey: .enter)
        oneAt.commands = Command.builtins
        _ = oneAt.handleKeyDown(KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift))
        for character in "ni" { _ = oneAt.handleKeyDown(k(String(character))) }
        #expect(oneAt.oneAt != nil && oneAt.engineState.isComposing)
        #expect(oneAt.placeCaret(atIndex: 0).isEmpty && engine.caret == 2, "one @'s text: \(engine.caret)")
        let fake = Composer(engine: FakeEngine(), actionKey: .enter)
        for character in "nihao" { _ = fake.handleKeyDown(k(String(character))) }
        #expect(fake.placeCaret(atIndex: 0).isEmpty && fake.engineState.cursor == 5)
    }

    /// Through a field's session, as the Mac's panel reports a click on its line of input (`SessionEvent.placeCaret`):
    /// the panel shows the caret there and the candidates for the text before it; nothing goes into the field.
    @Test func aClickThroughASession() {
        let engine = CaretEngine("")
        var config = Config.default
        config.uiLanguage = "en"
        config.inputLanguages = [.chinese, .english]
        config.defaultInput = .chinese
        let fixed = config
        var services = SessionServices(loadSettings: { fixed })
        services.levelOne = { .engine(engine) }
        let host = FakeHost(services: services)
        host.focus()
        host.type("dwzdwda")
        #expect(host.panel?.input?.caret == 12 && host.panel?.input?.text == "d w z d w da", "\(String(describing: host.panel?.input))")
        host.send(.placeCaret(5))
        #expect(host.panel?.input?.caret == 5 && host.panel?.input?.text == "d w z d w da", "\(String(describing: host.panel?.input))")
        #expect(host.panel?.rows.first?.text == "dwz#0-1" && host.document.isEmpty)
    }

    /// Where a click on the panel's line of input places the caret (`PanelModel.Input.boundary(atDrawn:)`): the boundary
    /// of its text nearest the place in the line as drawn (prompt, text, "▏" at the caret) the shell's layout found, in
    /// UTF-16; either side of the caret drawn is its place, the prompt the text's start, past it the end.
    @Test func aClickOnTheLineFindsTheNearestBoundary() {
        let end = PanelModel.Input(text: "d w z d w da", caret: 12)
        #expect(end.line == "d w z d w da▏")
        #expect([-5, 0, 1, 6, 11, 12, 13, 99].map(end.boundary(atDrawn:)) == [0, 0, 1, 6, 11, 12, 12, 12])
        let moved = PanelModel.Input(text: "d w zdwda", caret: 5)
        #expect(moved.line == "d w z▏dwda")
        #expect([4, 5, 6, 7, 10, 11].map(moved.boundary(atDrawn:)) == [4, 5, 5, 6, 9, 9])
        let prompt = PanelModel.Input(prompt: "› ", text: "nihao", caret: nil)
        #expect([0, 1, 2, 3, 7, 99].map(prompt.boundary(atDrawn:)) == [0, 0, 0, 1, 5, 5])
    }

    /// A text that starts with a combining mark (pasted: U+0301, U+FE0F) makes one character with the prompt's last
    /// space: a click anywhere on the line still finds a boundary of the text (it crashed: the line was counted in
    /// characters, one fewer than the prompt's and the text's).
    @Test(arguments: ["\u{301}", "\u{FE0F}", "\u{200D}"])
    func aTextStartingWithACombiningMark(first: String) {
        for caret in [nil, 0, 1, 2, 4] {
            let input = PanelModel.Input(prompt: "refine › ", text: first + "abc", caret: caret)
            let found = (-2...(input.line.utf16.count + 3)).map(input.boundary(atDrawn:))
            #expect(found.allSatisfy { (0...4).contains($0) } && found == found.sorted() && found.last == 4, "\(String(describing: caret)): \(found)")
            let start = "refine › ".utf16.count
            #expect(input.boundary(atDrawn: start) == 0 && input.boundary(atDrawn: start + 1 + (caret == 0 ? 1 : 0)) == 1, "\(String(describing: caret)): \(found)")
        }
        #expect(PanelModel.Input(prompt: "refine › ", text: first + "abc", caret: 2).line == "refine › " + first + "a▏bc")
    }

    @Test func lettersLeaveTheDelimitersOut() {
        #expect(PinyinCaret.letters(before: 5, in: "d w z d w da") == 3)
        #expect(PinyinCaret.letters(before: 6, in: "xi'an") == 4 && PinyinCaret.letters(before: -1, in: "abc") == 0)
        #expect(PinyinCaret.letters(before: 5, in: "但我知道w da") == 5)
    }

    /// Wubi's codes move their caret as pinyin does (owner, 2026-12-02), a letter a step, as a click places it (librime's
    /// ← →: its ⌥← would go to the code's start), never into what is picked; → at the end moves the highlight.
    @Test func wubiMovesItsCaretALetterAtATime() {
        let (composer, engine) = typing()
        composer.pinyinScheme = .wubi
        press(composer, Self.left, "← in Wubi")
        #expect(engine.caret == 6 && !engine.keys.isEmpty && engine.keys.allSatisfy { $0.mask == 0 }, "← a letter back: \(engine.keys)")
        press(composer, Self.left, "← again")
        #expect(engine.caret == 5 && composer.engineState.highlighted == 0 && !composer.hidesPinyinCaret)
        press(composer, Self.right, "→ inside")
        press(composer, Self.right, "→ inside")
        #expect(engine.caret == 7 && composer.engineState.highlighted == 0, "→ a letter on, back to the end")
        press(composer, Self.right, "→ at the end")
        #expect(engine.caret == 7 && composer.engineState.highlighted == 1 && composer.hidesPinyinCaret, "→ at the end: candidate 2")
        #expect(!composer.placeCaret(atIndex: 0).isEmpty, "a click places it")

        // Where what is picked ends, ← does nothing: librime's ← there would take the pick back.
        let (picked, pickedEngine) = typing()
        picked.pinyinScheme = .wubi
        pickedEngine.picked = 6
        press(picked, Self.left, "← to where the pick ends")
        let atThePick = picked.engineState
        press(picked, Self.left, "← where the pick ends")
        #expect(pickedEngine.caret == 6 && picked.engineState == atThePick, "never into what is picked (\(pickedEngine.caret))")
    }

    /// Wubi's lookup by pinyin ("z" then pinyin) shows its hint after the caret ("zwo|〔拼音〕"): at the end of what is typed
    /// → moves the highlight, the caret staying, as at the end of any code.
    @Test func wubiLookupsHintIsNotWhereTheCaretGoes() {
        let engine = HintEngine()
        let composer = Composer(engine: engine, actionKey: .enter)
        composer.pinyinScheme = .wubi
        composer.horizontalCandidates = true
        composer.refreshEngineState()
        press(composer, Self.right, "→ at the end of the lookup")
        #expect(composer.engineState.highlighted == 1 && engine.caret == 3, "→ at the end: candidate 2 (\(composer.engineState))")
        press(composer, Self.left, "← while browsing")
        #expect(composer.engineState.highlighted == 0 && engine.caret == 3)
        press(composer, Self.left, "← on candidate 1")
        #expect(engine.caret == 2 && composer.engineState.preedit == "zw〔拼音〕o", "← a letter back: \(composer.engineState.preedit)")
    }

    @Test func aColumnTurnsThePageWithLeftAndRight() {
        let (composer, engine) = typing(horizontal: false)
        press(composer, Self.right, "→ in a column")
        press(composer, Self.left, "← in a column")
        #expect(engine.keys.map(\.keycode) == [RimeKey.pageDown, RimeKey.pageUp] && line(composer) == "d w z d w da|")
    }
}
