import Foundation

/// The caret in the pinyin an engine composes, placed where the panel's pinyin line was clicked
/// (`PinyinEngine.placeCaret(atLetter:)`), with the engine's own keys: ← → a letter at a time. librime keeps a part
/// picked ("但我知道w da") as its caret moves so; its caret set outright (`set_caret_pos`) drops it.
public enum PinyinCaret {
    /// What a preedit puts between syllables (librime's " ", and "'" where they could be read otherwise): no letters.
    static let delimiters: Set<Character> = [" ", "'"]

    /// How many letters of `preedit` come before its character `index`: its characters but the delimiters (a part picked
    /// counts a letter for each of its characters).
    public static func letters(before index: Int, in preedit: String) -> Int {
        preedit.prefix(max(index, 0)).filter { !delimiters.contains($0) }.count
    }

    /// Moves `engine`'s caret, a letter at a time with its ← and →, to after the `letter`th letter of its preedit, or to
    /// the stop nearest it (a Shuangpin key spells out more than a letter); never before its `start`th letter, where what
    /// is picked ends (librime's ← there takes the pick back). The highlight ends on the first candidate of the first
    /// page, as after a key that moves the caret: where the caret was already, it goes a letter away and back. False
    /// when the engine's caret doesn't move.
    public static func place(_ engine: PinyinEngine, atLetter letter: Int, start: Int = 0) -> Bool {
        let first = engine.snapshot()
        let target = max(letter, start)
        var now = letters(before: first.cursor, in: first.preedit)
        let from = now
        var steps = engine.rawInput.count + 2  // no more keys than letters, whatever the engine does with them
        func step(back: Bool) -> (letters: Int, atEnd: Bool) {
            _ = engine.processKey(back ? RimeKey.left : RimeKey.right, mask: 0)
            let state = engine.snapshot()
            return (letters(before: state.cursor, in: state.preedit), state.cursor >= state.preedit.count)
        }
        var atEnd = first.cursor >= first.preedit.count
        while now > target, now > start, steps > 0 {
            steps -= 1
            let next = step(back: true)
            guard next.letters < now else { break }
            // Past it, and farther than where it was: back there.
            if next.letters < target, target - next.letters > now - target { _ = step(back: false); break }
            (now, atEnd) = (next.letters, next.atEnd)
        }
        while now < target, !atEnd, steps > 0 {
            steps -= 1
            let next = step(back: false)
            guard next.letters > now else { break }
            if next.letters > target, next.letters - target > target - now { _ = step(back: true); break }
            (now, atEnd) = (next.letters, next.atEnd)
        }
        let moved = engine.snapshot()
        guard moved.cursor == first.cursor, moved.preedit == first.preedit else { return true }
        // Where it was already: only the highlight goes back to the first candidate (a letter away and back).
        guard first.highlighted != 0 || first.pageNumber != 0 else { return now != from }
        if !atEnd { _ = step(back: false); _ = step(back: true) } else if now > start { _ = step(back: true); _ = step(back: false) }
        return true
    }
}
