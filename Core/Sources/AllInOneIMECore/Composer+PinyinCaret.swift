import Foundation

// MARK: - The caret in the pinyin (0.7.7, PINYIN-CARET-SPEC.md; Apple's arrows and line, owner 2026-12-03)

/// The arrows on the engine's candidates and the caret in the pinyin being typed, as macOS's own Pinyin has them in its row
/// of candidates: with the highlight on the first candidate of the first page, ← moves the caret to the syllable
/// boundary before it (inside a syllable to its start, at a boundary a syllable back) and → (the caret inside the pinyin)
/// a letter on, librime's own → (a key: double pinyin's and Zhuyin's too); → with the caret at the end, and ← → while
/// the candidates are browsed, move the highlight. ⌘← ⌘→ go to the pinyin's start and end, as Home and End; ⌥← ⌥→ are
/// librime's own, a syllable at a time. The line shows the whole pinyin in syllables, the caret's syllable letter by
/// letter (`pinyinLine`, PinyinLine.swift); the caret isn't drawn while the candidates are browsed (`hidesPinyinCaret`);
/// a click in the line puts it there (`placeCaret(atIndex:)`). Wubi 86's codes the same way, a letter a step (owner,
/// 2026-12-02: one behaviour everywhere), its line as the engine writes it; Quick's (速成) as Wubi's (`typesCodes`).
extension Composer {
    enum CandidateKey {
        /// The engine gets this key instead.
        case send(Key)
        /// Done here (the caret moved, `effects` to show it; none: nothing to do, no other page or the caret at the start).
        case done([Effect])
    }

    /// The pinyin being typed has a caret of the engine's that ← → move: the engine's Chinese (librime's full pinyin,
    /// double pinyin, Zhuyin, Wubi 86 and Quick, whose caret moves the same way) composed in level one; not one @'s text (its
    /// line of pills), a follow-up's pinyin (level two) or Hindi's spellings (one page, no caret).
    var hasPinyinCaret: Bool {
        guard let engine, engine.language == .chinese else { return false }
        return engineState.isComposing && !isLevelTwo && oneAt == nil && voice == .off
    }

    /// The highlight isn't on the first candidate of the first page: ← → move it (in a row), and the caret isn't drawn.
    var browsesCandidates: Bool { engineState.highlighted != 0 || engineState.pageNumber != 0 }

    /// The pinyin line draws no caret now (`PanelModel.Input.caret`): the candidates are browsed. Back on the first
    /// candidate, it is drawn again.
    public var hidesPinyinCaret: Bool { hasPinyinCaret && browsesCandidates }

    // MARK: The line

    /// The engine's line with its caret at either end is the whole pinyin in its syllables: kept, with the keys it is of,
    /// for while the caret is inside, where the engine writes what follows it as typed (`pinyinWhole`). Not while the
    /// candidates are browsed: librime writes the highlighted one's syllables then, the rest as typed ("zhe shixitong…").
    func rememberWholePinyin() {
        guard engineState.isComposing, engineState.cursor <= 0 || engineState.cursor >= engineState.preedit.count,
              !browsesCandidates, let engine, engine.language == .chinese, !writesEnglishWord(engine) else { return }
        wholePinyinSeen = (engine.rawInput, engineState.preedit)
    }

    /// The engine writes the letters as typed for an English word it has highlighted (rime-ice's own, or
    /// `EnglishWordsEngine`'s: "bedrock" with Bedrock first), not the syllables librime reads in them ("b e d ro c k").
    private func writesEnglishWord(_ engine: PinyinEngine) -> Bool {
        let state = engineState
        guard state.preedit == engine.rawInput, state.candidates.indices.contains(state.highlighted) else { return false }
        return !state.candidates[state.highlighted].text.containsHan
    }

    /// The whole pinyin in syllables where the line shows them (`hasPinyinCaret`, not Wubi's or Quick's codes,
    /// `PinyinScheme.typesCodes`): the engine's line with its caret at either end and the first candidate highlighted;
    /// else (the caret inside, the candidates browsed) that line as it was then, while the keys are the same; else, the
    /// caret inside (letters typed or deleted there), full pinyin's letters in syllables (`PinyinLine.split`). Nil where
    /// none is known (double pinyin's or Zhuyin's keys changed inside, the candidates browsed) and for an English word's
    /// letters as typed (`writesEnglishWord`): the line is the engine's own.
    var pinyinWhole: PinyinLine.Whole? {
        guard hasPinyinCaret, !pinyinScheme.typesCodes, let engine else { return nil }
        let preedit = engineState.preedit, cursor = engineState.cursor, raw = engine.rawInput
        let all = PinyinCaret.letters(before: preedit.count, in: preedit), atAnEnd = cursor <= 0 || cursor >= preedit.count
        let whole: PinyinLine.Whole
        if atAnEnd, !browsesCandidates {
            guard !writesEnglishWord(engine) else { return nil }
            whole = PinyinLine.Whole(preedit)
        } else if let seen = wholePinyinSeen, seen.raw == raw {
            whole = PinyinLine.Whole(seen.preedit)
        } else if !atAnEnd, !browsesCandidates, pinyinScheme == .full, !preedit.containsHan, all == raw.count,
                  let split = PinyinLine.split(raw) {
            whole = PinyinLine.Whole(syllables: split.enumerated().map { PinyinLine.Syllable($1, before: $0 == 0 ? "" : " ") })
        } else {
            return nil
        }
        // The same picked part, the caret's letters in it (full pinyin: all its letters, a key a letter).
        guard PinyinLine.Whole(preedit).picked == whole.picked, PinyinCaret.letters(before: cursor, in: preedit) <= whole.letters,
              pinyinScheme != .full || all == whole.letters else { return nil }
        return whole
    }

    /// The pinyin line as the panel shows it (`markedText`, `markedCursor`): its text and the caret's place in it. The
    /// whole pinyin in syllables (`pinyinWhole`), the caret after as many letters as the engine's (inside a syllable, full
    /// pinyin's letters apart); all of it whole while the candidates are browsed (no caret drawn). The engine's own line
    /// where it has none.
    var pinyinLine: (text: String, caret: Int) {
        let preedit = engineState.preedit, cursor = min(max(engineState.cursor, 0), preedit.count)
        guard let whole = pinyinWhole else { return (preedit, cursor) }
        let letters = browsesCandidates ? whole.letters : PinyinCaret.letters(before: cursor, in: preedit)
        return whole.line(caretAfter: letters, apart: pinyinScheme == .full)
    }

    // MARK: The keys

    /// An arrow key on the engine's candidates, as macOS's own panel has them. In a row (`inARow`): ← → are the previous
    /// and next candidate (the engine's ↑↓, which go on from a page's last to the next page's first and back from its
    /// first to the previous page's last), ↑↓ the previous and next page (its Page Up and Down); but where the pinyin has
    /// a caret (`hasPinyinCaret`) and the highlight is on the first page's first candidate, ← moves the caret to the
    /// syllable boundary before it (nothing at the start) and → a letter on while it is inside the pinyin (`moveCaret`);
    /// where it can't go on (a lookup's hint after it at the end, Wubi's "zwo|〔拼音〕") → moves the highlight. In a column
    /// ↑↓ are the engine's own (the same, down the column) and ← → turn the page; the caret moves with ⌥← ⌥→ (a syllable
    /// at a time) in either. Hindi's spellings are one page: its page keys do nothing. Nil for the other keys (- = turn
    /// the page in either).
    func candidateKey(_ key: Key, _ engine: PinyinEngine, inARow: Bool) -> CandidateKey? {
        let page: (Key) -> CandidateKey = { engine.language == .hindi ? .done([]) : .send($0) }
        let movesCaret = inARow && hasPinyinCaret && !browsesCandidates
        switch key {
        case .arrow(.left):
            if movesCaret { return .done(engineState.cursor > 0 ? moveCaret(back: true, engine) ?? [] : []) }
            return inARow ? .send(.arrow(.up)) : page(.pageUp)
        case .arrow(.right):
            if movesCaret, engineState.cursor < engineState.preedit.count, let moved = moveCaret(back: false, engine) {
                return .done(moved)
            }
            return inARow ? .send(.arrow(.down)) : page(.pageDown)
        case .arrow(.up): return inARow ? page(.pageUp) : nil
        case .arrow(.down): return inARow ? page(.pageDown) : nil
        default: return nil
        }
    }

    /// The caret back to the syllable boundary before it, or a letter on, as Apple's Pinyin moves it. → is the engine's
    /// own → (librime's: a key, double pinyin's and Zhuyin's too). ← goes to the start of the syllable the caret is inside,
    /// or of the one before it at a boundary (`PinyinLine.Whole.syllableStart`), placed as a click places it
    /// (`PinyinEngine.placeCaret`, librime's ← a letter at a time), never into what is picked ("但我知道|w da": librime's ←
    /// there would take the pick back); where the syllables aren't known, librime's ⌥← (#242): it goes round to the end at
    /// the start, so Home takes it back there. Where it is is told by the letters before it: the line may be spelled anew
    /// as it moves ("z he shi x|"). Wubi's and Quick's codes have no syllables: a letter back or on, placed (Quick's line
    /// is spelled anew in its parts as it moves, "of hi|", "o fh|i": counted in letters too). Nil when the caret can't
    /// move that way (at the start of what is left, or at the end with a lookup's hint after it).
    private func moveCaret(back: Bool, _ engine: PinyinEngine) -> [Effect]? {
        func letters() -> Int { let state = engine.snapshot(); return PinyinCaret.letters(before: state.cursor, in: state.preedit) }
        let before = letters()
        if pinyinScheme.typesCodes {
            guard engine.placeCaret(atLetter: before + (back ? -1 : 1)) else { return nil }
        } else if !back {
            let was = engine.snapshot()
            _ = engine.processKey(RimeKey.right, mask: 0)
            let now = engine.snapshot()
            guard now.cursor != was.cursor || now.preedit != was.preedit else { return nil }
        } else if let start = pinyinWhole?.syllableStart(before: before) {
            guard engine.placeCaret(atLetter: start) else { return nil }
        } else {
            _ = engine.processKey(RimeKey.left, mask: RimeKey.altMask)
            if letters() > before { _ = engine.processKey(RimeKey.home, mask: 0) }
        }
        return afterEngineChange(engine, effects: [])
    }

    /// ⌘← ⌘→ (`ModifierRoles.lineEdge`) while the pinyin has a caret: to its start or end, as Home and End (librime has
    /// none for ⌘), from anywhere, the candidates browsed too: there librime's Home and End take the highlight back to
    /// the first candidate first (its selector's), so the key goes once more for the caret. Nil: the key as before (a
    /// command's text has its own: `moveCursor`, its pinyin put in first).
    func pinyinLineEdge(_ event: KeyEvent) -> Response? {
        guard let edge = modifierRoles.lineEdge, event.modifiers.subtracting(.capsLock) == Modifiers.kind(edge),
              event.key == .arrow(.left) || event.key == .arrow(.right), hasPinyinCaret, let engine else { return nil }
        var key = event.replacingKey(event.key == .arrow(.left) ? .home : .end)
        key.modifiers = []
        if browsesCandidates { _ = engine.processKey(event.key == .arrow(.left) ? RimeKey.home : RimeKey.end, mask: 0) }
        return handleLevelOne(key)
    }

    /// A click on the panel's line of input at `index` of its text (`markedText`, the panel's `PanelModel.Input.text`), as
    /// a shell reports it (`SessionEvent.placeCaret`): the caret in the pinyin to the letter boundary nearest it, counted
    /// in the line as shown (`pinyinLine`: a space between syllables, and between the letters of the caret's, counts no
    /// letter; before the pinyin: its start; after it: its end), the candidates the engine's for the text before it, the
    /// first highlighted. Nothing where the line has no such caret (`hasPinyinCaret`) or the engine has none to place.
    /// A conversation's line (0.7.8): its caret there (`placeLineCaret`).
    public func placeCaret(atIndex index: Int) -> [Effect] {
        if let effects = placeLineCaret(index) { return effects }
        guard hasPinyinCaret, let engine else { return [] }
        let line = pinyinLine
        // Where the pinyin starts in the line: the caret's place in it, less the caret's in the pinyin.
        let start = markedCursor - line.caret
        let offset = min(max(index - start, 0), line.text.count)
        guard engine.placeCaret(atLetter: PinyinCaret.letters(before: offset, in: line.text)) else { return [] }
        return forField(afterEngineChange(engine, effects: []))
    }
}
