import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// 速成 (Quick) moves its caret as Wubi 86 does (issue #234, owner approved 2026-12-04: "Keys and panel exactly as Wubi
// (#242/#245/#250)"; AGENTS.md rule 1). Written from that spec by a separate agent; the implementer doesn't edit it
// (AGENTS.md rule 11). Mirrors WubiCaretAcceptanceTests.
//
// A Quick code is letters (a–y as code, z as the data says), never syllables: in a row (the default layout), the
// highlight on the first candidate of the first page, ← moves the caret one letter back in the code, nothing at its start
// (the key still taken); → one letter on while the caret is inside the code; the candidates are those for the letters
// before the caret. → with the caret at the end, and ← → while the candidates are browsed, move the highlight (across
// pages); the caret isn't drawn while browsing (`Composer.hidesPinyinCaret`) and is again back on the first candidate.
// ⌘← ⌘→ go to the code's start and end. A click on the panel's line (`Composer.placeCaret(atIndex:)`) puts the caret
// between letters. In a column ← → turn the page and ↑↓ move. Space and digits pick; Return puts the code in as typed;
// ⌫, Esc as before; a code with one candidate waits for a pick; no shape codes (a tap of the right ⌥ types no "`", which
// would start Quick's lookup); at level two, in one @'s text, Hindi and voice: no caret. The panel's line shows the Latin
// letters typed, as Wubi's (not Rime's radicals 人火).
//
// Assumed (the spec's names): `PinyinScheme.quick`, the composer's `pinyinScheme`, "quick5" the schema selected.
// `QuickCaretEngine` stands in for librime on rime-quick's quick5 schema as the app patches it, moving its caret a letter
// at a time as librime does there (seen on this Mac with librime 1.16.1: ← → a letter, Home End to either end, the
// candidates those of the letters before the caret, at either end those of all of them); its line is the letters alone
// (librime's puts a space between the parts it reads, "of hi": the real librime is in Tests/AllInOneIMERimeTests/
// Acceptance/QuickCaretRimeAcceptanceTests.swift).

/// A stand-in for librime typing Quick (rime-quick's quick5 table as librime gave it, Hong Kong's characters, cut short;
/// five candidates a page, as the app shows them).
private final class QuickCaretEngine: PinyinEngine {
    static let pageSize = 5
    /// The candidates of each code used here, as librime gave them for quick5 (Hong Kong's characters).
    static let table: [String: [String]] = [
        "o": ["人"],
        "of": ["你", "無", "係", "焦", "偽", "鶴", "繁"],
        "ofh": ["人少", "仯", "你", "無", "係"],
        "ofhi": ["你的", "你得", "你我", "無私", "無風", "你等", "無我"],
        "h": ["竹", "丿"],
        "hi": ["的", "我", "等", "得", "風", "特"],
        "x": ["的"],
        "z": ["我"],
    ]

    /// The letters still typed (after what is picked), the caret among them, and what is picked of those before.
    private(set) var raw = ""
    private(set) var caret = 0
    private var picked = "", pickedLetters = ""
    private(set) var highlighted = 0
    private(set) var page = 0
    private var ascii = false
    private var pendingCommit: String?
    /// Every key given, in order.
    var keys: [(keycode: Int32, mask: Int32)] = []
    private(set) var selected: [String] = []

    /// What the candidates are for: the letters before the caret, all of them with the caret at either end.
    private var active: String { caret == 0 || caret == raw.count ? raw : String(raw.prefix(caret)) }
    private var all: [String] { raw.isEmpty ? [] : Self.table[active] ?? [active] }
    private var lastPage: Int { max((all.count - 1) / Self.pageSize, 0) }
    private var onPage: [String] { Array(all.dropFirst(page * Self.pageSize).prefix(Self.pageSize)) }

    private func move(to position: Int) {
        caret = min(max(position, 0), raw.count)
        (highlighted, page) = (0, 0)
    }

    func processKey(_ keycode: Int32, mask: Int32) -> Bool {
        keys.append((keycode, mask))
        if ascii { return false }
        if (0x61...0x7A).contains(keycode), mask == 0 {
            raw.insert(Character(Unicode.Scalar(UInt8(keycode))), at: raw.index(raw.startIndex, offsetBy: caret))
            move(to: caret + 1)
            return true
        }
        guard !raw.isEmpty else { return false }
        let jumps = mask & (RimeKey.altMask | RimeKey.controlMask) != 0
        switch keycode {
        case RimeKey.left: move(to: jumps ? 0 : caret - 1)
        case RimeKey.right: move(to: jumps ? raw.count : caret + 1)
        case RimeKey.home: move(to: 0)
        case RimeKey.end: move(to: raw.count)
        case RimeKey.down:
            if highlighted + 1 < onPage.count { highlighted += 1 } else if page < lastPage { (page, highlighted) = (page + 1, 0) }
        case RimeKey.up:
            if highlighted > 0 { highlighted -= 1 } else if page > 0 { page -= 1; highlighted = onPage.count - 1 }
        case RimeKey.pageDown: if page < lastPage { (page, highlighted) = (page + 1, 0) }
        case RimeKey.pageUp: if page > 0 { (page, highlighted) = (page - 1, 0) }
        case RimeKey.space: return pick(highlighted)
        case 0x31...0x35: return pick(Int(keycode - 0x31))
        case RimeKey.returnKey:
            emit(picked + raw)
            clear()
        case RimeKey.backSpace:
            guard caret > 0 else { return true }
            raw.remove(at: raw.index(raw.startIndex, offsetBy: caret - 1))
            move(to: caret - 1)
            if raw.isEmpty { clear() }
        case RimeKey.escape: clear()
        default: break
        }
        return true
    }

    /// Picks candidate `index` of the page for the letters it is for; the letters after it go on being typed, the caret
    /// at their end; all of it goes in once nothing is left.
    private func pick(_ index: Int) -> Bool {
        guard onPage.indices.contains(index) else { return true }
        let letters = active.count
        picked += onPage[index]
        pickedLetters += raw.prefix(letters)
        raw.removeFirst(letters)
        move(to: raw.count)
        if raw.isEmpty {
            emit(picked)
            clear()
        }
        return true
    }

    private func clear() {
        (raw, caret, picked, pickedLetters, highlighted, page) = ("", 0, "", "", 0, 0)
    }

    private func emit(_ text: String) { pendingCommit = (pendingCommit ?? "") + text }

    func takeCommit() -> String? {
        defer { pendingCommit = nil }
        return pendingCommit
    }

    func snapshot() -> EngineSnapshot {
        guard !raw.isEmpty else { return EngineSnapshot(isAsciiMode: ascii) }
        let candidates = onPage.enumerated().map { EngineCandidate(label: String($0.offset + 1), text: $0.element) }
        return EngineSnapshot(isComposing: true, preedit: picked + raw, cursor: picked.count + caret, candidates: candidates,
                              highlighted: highlighted, pageNumber: page, isLastPage: page == lastPage, isAsciiMode: ascii)
    }

    func selectCandidate(onPage index: Int) -> Bool { !raw.isEmpty && onPage.indices.contains(index) && pick(index) }

    func commitComposition() -> String? {
        guard !raw.isEmpty else { return nil }
        _ = pick(highlighted)
        if !raw.isEmpty {
            emit(picked + raw)
            clear()
        }
        return takeCommit()
    }

    var rawInput: String { pickedLetters + raw }
    func clearComposition() { clear() }
    func setAsciiMode(_ on: Bool) { ascii = on }

    func selectSchema(_ id: String) -> Bool {
        selected.append(id)
        return true
    }

    /// As librime's session places its caret (a letter at a time with its ← →), never into what is picked.
    func placeCaret(atLetter letter: Int) -> Bool { PinyinCaret.place(self, atLetter: letter, start: picked.count) }
}

@Suite(MacTerms())
struct QuickCaretAcceptanceTests {
    static let left = KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}")
    static let right = KeyEvent(keyCode: VirtualKey.right, characters: "\u{F703}")
    static let commandLeft = KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}", modifiers: .command)
    static let commandRight = KeyEvent(keyCode: VirtualKey.right, characters: "\u{F703}", modifiers: .command)
    static let home = KeyEvent(keyCode: VirtualKey.home, characters: "\u{F729}")
    static let end = KeyEvent(keyCode: VirtualKey.end, characters: "\u{F72B}")
    static let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    /// Each code's candidates on the first page (`QuickCaretEngine.pageSize` of them), what the panel shows before any
    /// browsing: the candidates compared below.
    static let table = QuickCaretEngine.table.mapValues { Array($0.prefix(QuickCaretEngine.pageSize)) }

    /// A composer typing Quick (`pinyinScheme` `.quick`) over `QuickCaretEngine`, `code` typed, the candidates in a row or
    /// a column; the engine's keys so far forgotten.
    private func quick(_ code: String = "ofhi", horizontal: Bool = true) -> (Composer, QuickCaretEngine) {
        let engine = QuickCaretEngine()
        let composer = Composer(engine: engine, actionKey: .enter)
        composer.pinyinScheme = .quick
        composer.horizontalCandidates = horizontal
        for character in code { _ = composer.handleKeyDown(k(String(character))) }
        engine.keys = []
        return (composer, engine)
    }

    /// The code with its caret ("of|hi").
    private func line(_ composer: Composer) -> String {
        let state = composer.engineState
        return String(state.preedit.prefix(state.cursor)) + "|" + String(state.preedit.dropFirst(state.cursor))
    }

    private func words(_ composer: Composer) -> [String] { composer.engineState.candidates.map(\.text) }

    /// `key` is taken: nothing goes to the app, nothing is put in, the code is still being typed.
    private func pressTaken(_ composer: Composer, _ key: KeyEvent, _ what: String,
                            sourceLocation: SourceLocation = #_sourceLocation) {
        let response = composer.handleKeyDown(key)
        #expect(response.handled, "\(what): taken, not the app's", sourceLocation: sourceLocation)
        #expect(commits(response.effects).isEmpty && composer.engineState.isComposing && composer.draft.isEmpty,
                "\(what): nothing put in (\(commits(response.effects)), \(line(composer)))", sourceLocation: sourceLocation)
    }

    // MARK: The line

    /// The panel's line is the Latin letters typed, the caret after them (not radicals, not in the field).
    @Test func thePanelShowsTheLettersTyped() {
        let (composer, _) = quick()
        let input = SessionText.panelInput(composer)
        #expect(input?.text == "ofhi" && input?.caret == 4, "\(String(describing: input))")
        #expect(input?.text.allSatisfy { $0.isASCII && $0.isLetter } == true, "Latin letters only: \(String(describing: input))")
    }

    // MARK: ← and → on the first candidate

    /// ← moves the caret one letter back, the candidates those of the letters before it, the first highlighted; the code
    /// stays as typed.
    @Test func leftMovesTheCaretOneLetterBack() {
        let (composer, engine) = quick()
        #expect(line(composer) == "ofhi|" && words(composer) == Self.table["ofhi"], "the caret starts at the end")
        pressTaken(composer, Self.left, "←")
        #expect(line(composer) == "ofh|i", "← one letter back: \(line(composer))")
        #expect(words(composer) == Self.table["ofh"] && composer.engineState.highlighted == 0, "the candidates of ofh: \(words(composer))")
        pressTaken(composer, Self.left, "← again")
        #expect(line(composer) == "of|hi" && words(composer) == Self.table["of"], "← again: \(line(composer)) \(words(composer))")
        #expect(!composer.hidesPinyinCaret, "the caret is drawn")
        #expect(engine.rawInput == "ofhi", "the code as typed (\(engine.rawInput))")
    }

    /// ← step by step to the start of the code; there ← does nothing, and is still taken (never the app's). → from the
    /// start moves the caret one letter on.
    @Test func leftAtTheStartDoesNothing() {
        let (composer, engine) = quick()
        for expected in ["ofh|i", "of|hi", "o|fhi", "|ofhi"] {
            pressTaken(composer, Self.left, "← toward the start")
            #expect(line(composer) == expected, "← one letter back: \(line(composer)), not \(expected)")
        }
        let atStart = composer.engineState
        for _ in 0..<3 {
            pressTaken(composer, Self.left, "← at the start")
            #expect(composer.engineState == atStart, "← at the start: nothing happens (\(line(composer)))")
        }
        pressTaken(composer, Self.right, "→ at the start")
        #expect(line(composer) == "o|fhi" && words(composer) == Self.table["o"], "→ from the start: \(line(composer))")
        #expect(engine.rawInput == "ofhi")
    }

    /// → with the caret inside the code moves it one letter on, back to the end, where the candidates are those of the
    /// whole code again; the next → browses: candidate 2, the caret staying at the end.
    @Test func rightInsideTheCodeMovesOneLetterOn() {
        let (composer, _) = quick()
        for _ in 0..<3 { pressTaken(composer, Self.left, "←") }
        #expect(line(composer) == "o|fhi")
        for (expected, code) in [("of|hi", "of"), ("ofh|i", "ofh"), ("ofhi|", "ofhi")] {
            pressTaken(composer, Self.right, "→ inside the code")
            #expect(line(composer) == expected && words(composer) == Self.table[code] && composer.engineState.highlighted == 0,
                    "→ one letter on: \(line(composer)) \(words(composer)), not \(expected)")
        }
        pressTaken(composer, Self.right, "→ at the end")
        #expect(composer.engineState.highlighted == 1 && line(composer) == "ofhi|", "→ at the end: candidate 2 (\(composer.engineState))")
        #expect(words(composer) == Self.table["ofhi"])
    }

    // MARK: Browsing the candidates

    /// With the caret at the end → highlights candidate 2 and the caret isn't drawn; ← goes back to candidate 1, the caret
    /// drawn again; the next ← moves the caret a letter back.
    @Test func rightAtTheEndBrowsesThenLeftComesBackThenMovesTheCaret() {
        let (composer, _) = quick()
        #expect(!composer.hidesPinyinCaret && SessionText.panelInput(composer)?.caret == 4, "the caret drawn at the end")
        pressTaken(composer, Self.right, "→ at the end")
        #expect(composer.engineState.highlighted == 1 && line(composer) == "ofhi|", "→: candidate 2 (\(composer.engineState))")
        #expect(composer.hidesPinyinCaret, "browsing: the caret isn't drawn")
        #expect(SessionText.panelInput(composer)?.caret == nil && SessionText.panelInput(composer)?.text == "ofhi",
                "browsing: the panel's line without a caret (\(String(describing: SessionText.panelInput(composer))))")
        pressTaken(composer, Self.left, "← while browsing")
        #expect(composer.engineState.highlighted == 0 && line(composer) == "ofhi|", "← while browsing: candidate 1 (\(composer.engineState))")
        #expect(!composer.hidesPinyinCaret && SessionText.panelInput(composer)?.caret == 4, "back on candidate 1: the caret drawn")
        pressTaken(composer, Self.left, "← on candidate 1")
        #expect(line(composer) == "ofh|i" && words(composer) == Self.table["ofh"], "← on candidate 1: the caret back (\(line(composer)))")
    }

    /// Another page is browsing too: → goes on from a page's last to the next page's first, ← back to the previous page's
    /// last; back on candidate 1 of the first page, ← moves the caret.
    @Test func browsingGoesAcrossPages() {
        let (composer, _) = quick("of")
        let size = QuickCaretEngine.pageSize
        for _ in 0..<size { pressTaken(composer, Self.right, "→ at the end") }
        #expect(composer.engineState.pageNumber == 1 && composer.engineState.highlighted == 0 && line(composer) == "of|",
                "→ past the page's last: the next page's first (\(composer.engineState))")
        #expect(composer.hidesPinyinCaret, "another page: the caret isn't drawn")
        pressTaken(composer, Self.left, "← on the next page's first")
        #expect(composer.engineState.pageNumber == 0 && composer.engineState.highlighted == size - 1,
                "← on the next page's first: the previous page's last (\(composer.engineState))")
        for _ in 0..<(size - 1) { pressTaken(composer, Self.left, "← while browsing") }
        #expect(composer.engineState.highlighted == 0 && composer.engineState.pageNumber == 0 && !composer.hidesPinyinCaret)
        pressTaken(composer, Self.left, "← on candidate 1")
        #expect(line(composer) == "o|f" && words(composer) == Self.table["o"], "← on candidate 1: the caret back (\(line(composer)))")
    }

    /// ↓ (in a row, the next page) is browsing too: ← there goes back to the previous page's last, not the caret.
    @Test func leftOnAPageTurnedIsStillBrowsing() {
        let (composer, _) = quick("of")
        pressTaken(composer, downKey, "↓")
        #expect(composer.engineState.pageNumber == 1 && composer.hidesPinyinCaret && line(composer) == "of|")
        pressTaken(composer, Self.left, "← on the next page")
        #expect(composer.engineState.pageNumber == 0 && composer.engineState.highlighted == QuickCaretEngine.pageSize - 1
                && line(composer) == "of|", "← on the next page: the previous page's last (\(composer.engineState))")
    }

    // MARK: ⌘← ⌘→ and Home End

    /// ⌘← goes to the start of the code, ⌘→ to its end (candidate 1, the whole code's candidates), from anywhere, browsing
    /// too; Home and End the same.
    @Test func commandArrowsGoToTheStartAndTheEnd() {
        let (composer, engine) = quick()
        pressTaken(composer, Self.commandLeft, "⌘←")
        #expect(line(composer) == "|ofhi" && composer.engineState.highlighted == 0, "⌘←: the start (\(line(composer)))")
        pressTaken(composer, Self.commandRight, "⌘→")
        #expect(line(composer) == "ofhi|" && words(composer) == Self.table["ofhi"], "⌘→: the end (\(line(composer)))")
        pressTaken(composer, Self.left, "←")
        pressTaken(composer, Self.left, "←")
        pressTaken(composer, Self.commandRight, "⌘→ from inside")
        #expect(line(composer) == "ofhi|" && composer.engineState.highlighted == 0, "⌘→ from inside: the end (\(line(composer)))")
        pressTaken(composer, Self.right, "→ at the end")
        #expect(composer.engineState.highlighted == 1, "→ at the end: candidate 2")
        pressTaken(composer, Self.commandLeft, "⌘← while browsing")
        #expect(line(composer) == "|ofhi" && composer.engineState.highlighted == 0 && !composer.hidesPinyinCaret,
                "⌘← while browsing: the start, candidate 1 (\(line(composer)) \(composer.engineState.highlighted))")
        pressTaken(composer, Self.end, "End")
        #expect(line(composer) == "ofhi|", "End: the end (\(line(composer)))")
        pressTaken(composer, Self.home, "Home")
        #expect(line(composer) == "|ofhi", "Home: the start (\(line(composer)))")
        #expect(engine.rawInput == "ofhi")
    }

    // MARK: A click on the panel's line

    /// A click on the code in the panel's line puts the caret between the letters there: the candidates those of the
    /// letters before it, the first highlighted; before the code its start, past it its end.
    @Test func aClickPutsTheCaretBetweenLetters() throws {
        let (probe, _) = quick()
        let text = probe.markedText, preedit = probe.engineState.preedit
        try #require(text.hasSuffix(preedit), "the panel's line ends with the code (\(text))")
        let start = text.count - preedit.count
        for (index, expected) in [(2, "of|hi"), (1, "o|fhi"), (3, "ofh|i"), (0, "|ofhi"), (4, "ofhi|"), (99, "ofhi|"), (-2, "|ofhi")] {
            let (composer, engine) = quick()
            if index != 4 { pressTaken(composer, Self.left, "← first, so that the click moves it") }
            let before = line(composer)
            let effects = composer.placeCaret(atIndex: start + index)
            #expect(line(composer) == expected, "a click at \(index): \(line(composer)), not \(expected)")
            #expect(commits(effects).isEmpty && composer.engineState.highlighted == 0 && engine.rawInput == "ofhi")
            #expect(effects.contains(.updateMarkedText) == (before != expected), "a click at \(index): the line redrawn (\(effects))")
            let letters = min(max(index, 0), 4)
            if letters > 0, letters < 4 {
                #expect(words(composer) == Self.table[String("ofhi".prefix(letters))], "a click at \(index): \(words(composer))")
            }
        }
    }

    /// A click while the candidates are browsed: the caret placed, the highlight back on candidate 1, the caret drawn.
    @Test func aClickWhileBrowsingHighlightsTheFirst() {
        let (composer, _) = quick()
        pressTaken(composer, Self.right, "→ at the end")
        #expect(composer.engineState.highlighted == 1 && composer.hidesPinyinCaret)
        let effects = composer.placeCaret(atIndex: composer.markedText.count - 2)
        #expect(line(composer) == "of|hi" && composer.engineState.highlighted == 0 && !composer.hidesPinyinCaret,
                "a click while browsing: \(line(composer)) ⟨\(composer.engineState.highlighted)⟩")
        #expect(SessionText.panelInput(composer)?.caret == composer.markedText.count - 2 && effects.contains(.updateMarkedText))
    }

    // MARK: Through a field's session

    /// Through a field's session, Quick picked in the settings, in a row: the panel shows the letters and the caret where
    /// it is, none while browsing; a click on its line (`SessionEvent.placeCaret`) places it; no key of the code's line
    /// reaches the app.
    @Test func throughASession() throws {
        let engine = QuickCaretEngine()
        var config = Config.default
        config.uiLanguage = "en"
        config.inputLanguages = [.chinese, .english]
        config.defaultInput = .chinese
        config.pinyinScheme = "quick5"
        config.candidateLayout = .horizontal
        let fixed = config
        var services = SessionServices(loadSettings: { fixed })
        services.levelOne = { .engine(engine) }
        let host = FakeHost(services: services)
        host.focus()
        host.type("ofhi")
        try #require(engine.selected.last == "quick5" && host.composer.pinyinScheme == .quick, "Quick typed (\(engine.selected))")
        func input() -> String { String(describing: host.panel?.input) }
        #expect(host.panel?.input?.text == "ofhi" && host.panel?.input?.caret == 4, "\(input())")
        #expect(host.press(Self.left), "←: taken")
        #expect(host.panel?.input?.caret == 3 && host.panel?.rows.map(\.text) == Self.table["ofh"], "←: \(input())")
        #expect(host.press(Self.right) && host.press(Self.right), "→ →: taken")
        #expect(host.panel?.highlighted == 1 && host.panel?.input?.caret == nil, "browsing: no caret drawn (\(input()))")
        #expect(host.press(Self.left), "← while browsing: taken")
        #expect(host.panel?.highlighted == 0 && host.panel?.input?.caret == 4, "candidate 1: the caret drawn again (\(input()))")
        host.send(.placeCaret(2))
        #expect(host.panel?.input?.caret == 2 && host.panel?.rows.map(\.text) == Self.table["of"], "a click: \(input())")
        let keys: [(KeyEvent, String)] = [
            (Self.left, "←"), (Self.left, "← at the start"), (Self.right, "→"), (Self.commandRight, "⌘→"), (Self.right, "→ at the end"),
            (Self.left, "← while browsing"), (Self.commandLeft, "⌘←"), (Self.end, "End"), (Self.home, "Home"), (downKey, "↓"), (upKey, "↑"),
        ]
        for (key, name) in keys {
            #expect(host.press(key), "\(name): taken, not the app's")
            #expect(host.document.isEmpty && host.composer.engineState.isComposing && engine.rawInput == "ofhi", "\(name): nothing put in")
        }
    }

    // MARK: A column

    /// In a column ↑↓ move the highlight and ← → turn the page, as before (AGENTS.md rule 1); ← on the first page does
    /// nothing; the caret stays at the end.
    @Test func aColumnKeepsItsKeys() {
        let (composer, engine) = quick("of", horizontal: false)
        pressTaken(composer, Self.right, "→ in a column")
        #expect(composer.engineState.pageNumber == 1 && line(composer) == "of|", "→ in a column: the next page (\(composer.engineState))")
        pressTaken(composer, Self.left, "← in a column")
        #expect(composer.engineState.pageNumber == 0 && line(composer) == "of|", "← in a column: the page before (\(composer.engineState))")
        let first = composer.engineState
        pressTaken(composer, Self.left, "← in a column, on the first page")
        #expect(composer.engineState == first, "← on the first page: nothing, the caret stays at the end (\(line(composer)))")
        pressTaken(composer, downKey, "↓ in a column")
        #expect(composer.engineState.highlighted == 1 && line(composer) == "of|", "↓: candidate 2 (\(composer.engineState))")
        pressTaken(composer, upKey, "↑ in a column")
        #expect(composer.engineState == first, "↑: candidate 1")
        #expect(engine.keys.map(\.keycode) == [RimeKey.pageDown, RimeKey.pageUp, RimeKey.pageUp, RimeKey.down, RimeKey.up],
                "in a column: ← → turn the page, ↑↓ move (\(engine.keys.map(\.keycode)))")
    }

    // MARK: What stays as Wubi's

    /// Space and the digits pick; Space with the caret moved picks the candidate of the letters before it, the rest going
    /// on being typed.
    @Test func spaceAndDigitsPick() {
        let (space, _) = quick()
        #expect(commits(space.handleKeyDown(spaceKey)) == ["你的"] && !space.engineState.isComposing)
        let (digit, _) = quick()
        #expect(commits(digit.handleKeyDown(k("2"))) == ["你得"] && !digit.engineState.isComposing)
        let (moved, _) = quick()
        pressTaken(moved, Self.left, "←")
        pressTaken(moved, Self.left, "←")
        var put = commits(moved.handleKeyDown(spaceKey))
        #expect(put.isEmpty && moved.engineState.isComposing && words(moved) == Self.table["hi"],
                "Space with the caret moved: 你 picked, hi still typed (\(put), \(line(moved)))")
        put += commits(moved.handleKeyDown(spaceKey))
        #expect(put.joined() == "你的" && !moved.engineState.isComposing, "then Space: all of it (\(put))")
    }

    /// Return with the caret at the end puts the code in as typed.
    @Test func returnPutsTheCodeInAsTyped() {
        let (composer, _) = quick()
        let response = composer.handleKeyDown(enterKey)
        #expect(response.handled && commits(response).joined() + composer.draft == "ofhi" && !composer.engineState.isComposing,
                "Return: \(commits(response)), \(composer.draft)")
    }

    /// ⌫ takes the last letter back, Esc clears (nothing put in); browsing too.
    @Test func backspaceAndEscape() {
        let (composer, engine) = quick()
        let response = composer.handleKeyDown(backspaceKey)
        #expect(response.handled && commits(response).isEmpty && engine.rawInput == "ofh" && words(composer) == Self.table["ofh"])
        for browse in [false, true] {
            let (cleared, clearedEngine) = quick()
            if browse { pressTaken(cleared, Self.right, "→") }
            let esc = cleared.handleKeyDown(escKey)
            #expect(esc.handled && commits(esc).isEmpty && !cleared.engineState.isComposing && clearedEngine.rawInput.isEmpty,
                    "Esc (browsing: \(browse)): cleared, nothing put in")
        }
    }

    /// A code with one candidate (x 的, z 我) waits for a pick: nothing goes in by itself.
    @Test(arguments: [("x", "的"), ("z", "我")])
    func oneCandidateWaitsForAPick(_ code: String, _ word: String) {
        let (composer, engine) = quick(code)
        #expect(composer.engineState.isComposing && words(composer) == [word] && engine.rawInput == code && composer.draft.isEmpty)
        #expect(commits(composer.handleKeyDown(spaceKey)) == [word])
    }

    /// Quick has no shape codes: a tap of the right Option types no "`" (Quick's lookup key) into the code.
    @Test func noShapeCodeTapInQuick() {
        let (composer, engine) = quick()
        composer.shapeCode = .moqi
        _ = composer.handleFlagsChanged(key: .modifier(.option, .right), modifiers: [.option, .rightOption], timestamp: 1)
        _ = composer.handleFlagsChanged(key: .modifier(.option, .right), modifiers: [], timestamp: 1.1)
        #expect(engine.rawInput == "ofhi" && !engine.keys.contains { $0.keycode == 0x60 }, "\(engine.keys.map(\.keycode))")
    }

    // MARK: Where there is no caret

    /// One @'s line of pills with Quick picked is unchanged: ← → move along it in either layout, never a caret.
    @Test(arguments: [true, false])
    func oneAtsLineOfPillsIsUnchanged(horizontal: Bool) throws {
        let engine = QuickCaretEngine()
        let composer = Composer(engine: engine, voiceEnabled: false, actionKey: .enter)
        composer.pinyinScheme = .quick
        composer.commands = Command.builtins
        composer.horizontalCandidates = horizontal
        _ = composer.handleKeyDown(Self.at)
        for character in "ofhi" { _ = composer.handleKeyDown(k(String(character))) }
        try #require(composer.oneAt != nil && composer.engineState.isComposing && composer.engineState.candidates.count > 1)
        engine.keys = []
        for key in [Self.right, Self.left, Self.left] { #expect(composer.handleKeyDown(key).handled) }
        #expect(engine.keys.map(\.keycode) == [RimeKey.down, RimeKey.up, RimeKey.up],
                "one @'s pills: ← → move along them, as before (\(engine.keys.map(\.keycode)))")
        #expect(composer.engineState.cursor == composer.engineState.preedit.count && composer.oneAt != nil)
        #expect(composer.placeCaret(atIndex: 0).isEmpty && engine.caret == 4, "one @'s text: no caret to place")
    }

    /// A follow-up's Quick after results (level two) is unchanged: its line of pills, ← → moving along it.
    @Test(arguments: [true, false])
    func aFollowUpsCodeIsUnchanged(horizontal: Bool) throws {
        let engine = QuickCaretEngine()
        let composer = Composer(engine: engine, actionKey: .enter)
        composer.pinyinScheme = .quick
        composer.horizontalCandidates = horizontal
        composer.setInputMode(.english)
        _ = composer.handleKeyDown(Self.at)
        _ = composer.handleKeyDown(k("i"))
        _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.tab, characters: "\t"))
        for character in "hello" { _ = composer.handleKeyDown(k(String(character))) }
        _ = composer.handleKeyDown(enterKey)
        _ = composer.receive(ConversionResult(versions: [CandidateLine("Hi."), CandidateLine("Howdy.")]), isFinal: true, id: 1)
        try #require(composer.canRefine)
        _ = composer.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .shift, timestamp: 1)
        _ = composer.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [], timestamp: 1.1)
        for character in "ofhi" { _ = composer.handleKeyDown(k(String(character))) }
        try #require(composer.refineIsComposing)
        engine.keys = []
        for key in [Self.right, Self.left, Self.left] { _ = composer.handleKeyDown(key) }
        #expect(engine.keys.map(\.keycode) == [RimeKey.down, RimeKey.up, RimeKey.up],
                "a follow-up's pills: ← → move along them, as before (\(engine.keys.map(\.keycode)))")
        #expect(engine.caret == 4 && composer.refineLine == "ofhi" && composer.placeCaret(atIndex: 0).isEmpty)
    }

    /// Hindi with Quick picked for Chinese is unchanged: its spellings, no caret; ← → move the highlight in a row.
    @Test func hindiIsUnchanged() {
        let composer = Composer(engine: FakeEngine(), actionKey: .enter)
        composer.pinyinScheme = .quick
        composer.hindiTables = PackData.hindi
        composer.inputLanguages = [.english, .hindi]
        composer.setInputMode(.hindi)
        composer.horizontalCandidates = true
        for character in "kamra" { _ = composer.handleKeyDown(k(String(character))) }
        pressTaken(composer, Self.right, "Hindi →")
        #expect(composer.engineState.highlighted == 1, "Hindi: → the next spelling")
        #expect(!composer.hidesPinyinCaret && composer.placeCaret(atIndex: 0).isEmpty, "Hindi: no caret to hide or place")
        pressTaken(composer, Self.left, "Hindi ←")
        #expect(composer.engineState.highlighted == 0, "Hindi: ← the previous spelling")
        let before = composer.engineState
        pressTaken(composer, Self.left, "Hindi ← on the first")
        #expect(composer.engineState == before, "Hindi: ← does nothing more")
    }

    /// Voice: holding the voice key while a code is typed puts the code's candidate in first, as before; while listening
    /// there is no caret to hide or place.
    @Test func voiceHasNoCaret() {
        let (composer, _) = quick()
        let effects = composer.startVoice()
        #expect(commits(effects) == ["你的"] || composer.draft.hasPrefix("你的"), "the code put in before the voice (\(effects), \(composer.draft))")
        #expect(composer.voice != .off && !composer.engineState.isComposing)
        #expect(!composer.hidesPinyinCaret && composer.placeCaret(atIndex: 0).isEmpty)
    }
}
