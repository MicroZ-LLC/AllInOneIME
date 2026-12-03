import Foundation

// MARK: - The caret in the pinyin (0.7.7, PINYIN-CARET-SPEC.md)

/// The arrows on the engine's candidates and the caret in the pinyin being typed, as macOS's own Pinyin has them in its row
/// of candidates: with the highlight on the first candidate of the first page, ← moves the caret a syllable back and →
/// (the caret inside the pinyin) a syllable on, as librime's ⌥← ⌥→; → with the caret at the end, and ← → while the
/// candidates are browsed, move the highlight. ⌘← ⌘→ go to the pinyin's start and end, as Home and End. The caret isn't
/// drawn while the candidates are browsed (`hidesPinyinCaret`); a click in the pinyin line puts it there
/// (`placeCaret(atIndex:)`). Wubi 86's codes the same way, a letter a step (owner, 2026-12-02: one behaviour everywhere).
extension Composer {
    enum CandidateKey {
        /// The engine gets this key instead.
        case send(Key)
        /// Done here (the caret moved, `effects` to show it; none: nothing to do, no other page or the caret at the start).
        case done([Effect])
    }

    /// The pinyin being typed has a caret of the engine's that ← → move: the engine's Chinese (librime's full pinyin,
    /// double pinyin, Zhuyin and Wubi 86, whose caret moves the same way) composed in level one; not one @'s text (its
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

    /// An arrow key on the engine's candidates, as macOS's own panel has them. In a row (`inARow`): ← → are the previous
    /// and next candidate (the engine's ↑↓, which go on from a page's last to the next page's first and back from its
    /// first to the previous page's last), ↑↓ the previous and next page (its Page Up and Down); but where the pinyin has
    /// a caret (`hasPinyinCaret`) and the highlight is on the first page's first candidate, ← moves the caret a
    /// syllable back (nothing at the start) and → a syllable on while it is inside the pinyin (`moveCaret`; Wubi's code a
    /// letter); where it can't go on (a lookup's hint after it at the end, Wubi's "zwo|〔拼音〕") → moves the highlight. In
    /// a column ↑↓ are the engine's own (the same, down the column) and ← → turn the page; the caret moves with ⌥← ⌥→ (a
    /// syllable at a time) in either. Hindi's spellings are one page: its page keys do nothing. Nil for the other keys
    /// (- = turn the page in either).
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

    /// The caret a syllable back or on, as librime moves it with ⌥← ⌥→. Its ⌥← at the start goes round to the end, then
    /// a syllable back: the start is where what is picked ends ("但我知道|w da"), or the pinyin's own, and ← does nothing
    /// there, so Home takes it back (librime's Home: to where the pick ends). Where it is is told by the letters before
    /// it: the line may be spelled anew as it moves (English words' letters as typed, "bedrock", then librime's
    /// "b e d ro c|k"). Wubi's codes have no syllables (librime's ⌥← goes to the code's start there): a letter back or on,
    /// placed as a click places it (`PinyinEngine.placeCaret`, librime's ← →), never into what is picked (librime's ←
    /// there would take the pick back). Nil when the caret can't move that way (at the start of what is left, or at the
    /// end with a lookup's hint after it).
    private func moveCaret(back: Bool, _ engine: PinyinEngine) -> [Effect]? {
        func letters() -> Int { let state = engine.snapshot(); return PinyinCaret.letters(before: state.cursor, in: state.preedit) }
        let before = letters()
        if pinyinScheme == .wubi {
            guard engine.placeCaret(atLetter: before + (back ? -1 : 1)) else { return nil }
        } else {
            _ = engine.processKey(back ? RimeKey.left : RimeKey.right, mask: RimeKey.altMask)
            if back, letters() > before { _ = engine.processKey(RimeKey.home, mask: 0) }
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
    /// a shell reports it (`SessionEvent.placeCaret`): the caret in the pinyin to the letter boundary nearest it (before
    /// the pinyin: its start; after it: its end), the candidates the engine's for the text before it, the first
    /// highlighted. Nothing where the line has no such caret (`hasPinyinCaret`) or the engine has none to place.
    public func placeCaret(atIndex index: Int) -> [Effect] {
        guard hasPinyinCaret, let engine else { return [] }
        let preedit = engineState.preedit
        // Where the pinyin starts in the line: the caret's place in it, less the caret's in the pinyin.
        let start = markedCursor - min(max(engineState.cursor, 0), preedit.count)
        let offset = min(max(index - start, 0), preedit.count)
        guard engine.placeCaret(atLetter: PinyinCaret.letters(before: offset, in: preedit)) else { return [] }
        return forField(afterEngineChange(engine, effects: []))
    }
}
