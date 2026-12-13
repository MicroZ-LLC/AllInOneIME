import Foundation

/// One line of text edited as in a text field (0.7.8: the conversation's next question, `Composer.refineText`): its text,
/// a caret anywhere in it, a selection, and the edits to undo and redo, all in Characters (an emoji or a flag is one).
/// A run of typing with nothing else between is one step to undo, as is a run of ⌫; a paste, a cut, a word or the line
/// deleted (⌥⌫ ⌘⌫), and a selection replaced or deleted are a step each. A new edit drops what could be redone. Text put in
/// may join the Character before or after it into one (a combining accent, a skin tone, a second regional indicator): the
/// text then has fewer Characters than went in, so the caret is counted back from what follows it, and every offset is
/// kept within the text. Text put in may carry marks (`Mark`: a pasted address's site), which stay on what they cover
/// through every edit, undo and redo. Nothing here knows keys: the composer maps them (Composer+ChatLine.swift).
public struct LineEditor: Equatable, Sendable {
    /// What an edit is, for undo (`record`).
    public enum Edit: Sendable {
        /// Typed (pinyin picked too): a run of them is one step.
        case typing
        /// ⌫ with nothing selected: a run of them is one step.
        case deleting
        /// A paste, a cut: a step each.
        case other
    }

    /// How far a move goes.
    public enum Stride: Sendable {
        case character, word, line
    }

    /// A span of the text marked as it went in (`insert(_:as:limit:marking:)`), and what it stands for (the site of an
    /// address pasted: `Composer.followUpPasted`). An edit inside it widens it, one over its ends narrows it, and it goes
    /// once none of what it covered is left.
    public struct Mark: Equatable, Sendable {
        public var range: Range<Int>
        public var tag: String

        public init(_ range: Range<Int>, tag: String) {
            (self.range, self.tag) = (range, tag)
        }

        /// The mark once `edited` of a text `count` Characters long was replaced, the text `now` long after it: what
        /// was after the edit counted back from the end (as the caret is); nil when none of what it covered is left.
        func moved(_ edited: Range<Int>, count: Int, now: Int) -> Mark? {
            func fromEnd(_ offset: Int) -> Int { now - (count - offset) }
            let lower = range.lowerBound < edited.lowerBound ? range.lowerBound : fromEnd(max(range.lowerBound, edited.upperBound))
            let upper = range.upperBound <= edited.lowerBound ? range.upperBound
                : range.upperBound > edited.upperBound ? fromEnd(range.upperBound) : edited.lowerBound
            let kept = max(lower, 0)..<max(min(upper, now), max(lower, 0))
            return kept.isEmpty ? nil : Mark(kept, tag: tag)
        }
    }

    /// What undo and redo bring back.
    struct State: Equatable, Sendable {
        var text: String
        var caret: Int
        var anchor: Int?
        var marks: [Mark]
    }

    public private(set) var text: String
    /// Where the caret is, 0 … `text.count`; with a selection, its end that moves.
    public private(set) var caret: Int
    /// The end of the selection that stays put (nil, or the caret's place: nothing selected).
    private(set) var anchor: Int?
    /// The marks on the text (`Mark`), in the order they went in.
    public private(set) var marks: [Mark] = []
    private var undoSteps: [State] = []
    private var redoSteps: [State] = []
    /// The last edit, while the next of the same kind adds to its step (nil: a move, an undo or nothing since).
    private var lastEdit: Edit?

    /// `text` with the caret at its end, nothing selected, nothing to undo.
    public init(_ text: String = "") {
        self.text = text
        caret = text.count
    }

    /// The selection, in Characters; nil: none.
    public var selection: Range<Int>? {
        guard let anchor, anchor != caret else { return nil }
        return min(anchor, caret)..<max(anchor, caret)
    }

    /// The text selected, if any.
    public var selectedText: String? {
        selection.map { String(characters(in: $0)) }
    }

    public var canUndo: Bool { !undoSteps.isEmpty }
    public var canRedo: Bool { !redoSteps.isEmpty }

    /// Where an insertion goes: in the selection's place, else at the caret.
    var insertion: Range<Int> { selection ?? caret..<caret }

    // MARK: - Edits

    /// `string` at the caret, in the selection's place, as much of it as keeps the text within `limit` Characters, with
    /// `marking`'s marks (their ranges in `string`) on what of it went in. Whether anything changed.
    @discardableResult
    public mutating func insert(_ string: String, as edit: Edit, limit: Int = .max, marking: [Mark] = []) -> Bool {
        let place = insertion
        let room = max(limit - (text.count - place.count), 0)
        let added = String(string.prefix(room))
        guard !added.isEmpty || !place.isEmpty else { return false }
        record(place.isEmpty ? edit : .other)
        replace(place, with: added)
        let start = min(place.lowerBound, caret)
        marks += marking.compactMap { mark in
            let lower = start + mark.range.lowerBound, upper = min(start + mark.range.upperBound, caret)
            return lower < upper ? Mark(lower..<upper, tag: mark.tag) : nil
        }
        // Typing over a selection was a step of its own: what is typed after it is a run of its own.
        if !place.isEmpty { lastEdit = nil }
        return true
    }

    /// ⌫ (`.character`): the selection, else the Character before the caret. ⌥⌫ (`.word`: back to where ⌥← goes) and
    /// ⌘⌫ (`.line`: back to the start), a step of their own each: the selection, else what is before the caret that far.
    /// Whether anything changed.
    @discardableResult
    public mutating func deleteBackward(_ stride: Stride = .character) -> Bool {
        if let selection {
            record(.other)
            replace(selection, with: "")
            lastEdit = nil
            return true
        }
        let start: Int
        switch stride {
        case .character: start = caret - 1
        case .word: start = Self.wordStart(before: caret, in: Array(text))
        case .line: start = 0
        }
        guard start >= 0, start < caret else { return false }
        record(stride == .character ? .deleting : .other)
        replace(start..<caret, with: "")
        if stride != .character { lastEdit = nil }
        return true
    }

    /// The selection taken out (a cut), as a step of its own: what it was, nil when nothing is selected.
    public mutating func cut() -> String? {
        guard let selection, let cut = selectedText else { return nil }
        record(.other)
        replace(selection, with: "")
        lastEdit = nil
        return cut
    }

    /// The last step taken back, the text, caret and selection as they were before it. Whether there was one.
    @discardableResult
    public mutating func undo() -> Bool {
        guard let state = undoSteps.popLast() else { return false }
        redoSteps.append(current)
        restore(state)
        return true
    }

    /// The last step taken back done again. Whether there was one.
    @discardableResult
    public mutating func redo() -> Bool {
        guard let state = redoSteps.popLast() else { return false }
        undoSteps.append(current)
        restore(state)
        return true
    }

    // MARK: - The caret and the selection

    /// The caret moved left (`forward` false) or right by `stride`; `extending`, the selection with it (its other end
    /// stays), else the selection goes: a plain move by a Character with one only lands on its left or right end.
    public mutating func move(_ stride: Stride, forward: Bool, extending: Bool) {
        lastEdit = nil
        if !extending, let selection {
            anchor = nil
            caret = forward ? selection.upperBound : selection.lowerBound
            if stride == .character { return }
        }
        let target: Int
        switch stride {
        case .character: target = forward ? caret + 1 : caret - 1
        case .word: target = forward ? Self.wordEnd(after: caret, in: Array(text)) : Self.wordStart(before: caret, in: Array(text))
        case .line: target = forward ? text.count : 0
        }
        place(min(max(target, 0), text.count), extending: extending)
    }

    /// The caret at `offset` (clamped to the text), nothing selected.
    public mutating func placeCaret(at offset: Int) {
        lastEdit = nil
        anchor = nil
        caret = min(max(offset, 0), text.count)
    }

    /// The whole text selected (nothing for an empty one).
    public mutating func selectAll() {
        lastEdit = nil
        anchor = 0
        caret = text.count
        if text.isEmpty { anchor = nil }
    }

    /// Nothing selected, the caret where it is.
    public mutating func deselect() {
        anchor = nil
    }

    /// The line as a panel draws it while `composing` (pinyin, nil: none) is typed at the caret, in the selection's place:
    /// the text with it there, the caret after it, and the selection (none while something is composed).
    public func shown(composing: String?) -> (text: String, caret: Int, selection: Range<Int>?) {
        guard let composing, !composing.isEmpty else { return (text, caret, selection) }
        let characters = Array(text), place = clamped(insertion)
        let shown = String(characters[..<place.lowerBound]) + composing + String(characters[place.upperBound...])
        // The pinyin may join a mark after it into one Character: the caret no further than the text shown.
        return (shown, min(place.lowerBound + composing.count, shown.count), nil)
    }

    // MARK: - Words

    /// What a Character is to a move by a word: a word goes on while its kind does.
    enum Kind: Equatable {
        case space, mark, word, ideograph
    }

    static func kind(_ c: Character) -> Kind {
        if c.isWhitespace { return .space }
        if Composer.isCJK(c) { return c.isPunctuation || c.isSymbol ? .mark : .ideograph }
        if c.isLetter || c.isNumber || c == "_" || c.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation }) { return .word }
        return .mark
    }

    /// Where ⌥← goes from `offset`: past the spaces and marks before it, to the start of the word before them.
    static func wordStart(before offset: Int, in characters: [Character]) -> Int {
        var i = offset
        while i > 0, [.space, .mark].contains(kind(characters[i - 1])) { i -= 1 }
        guard i > 0 else { return 0 }
        let word = kind(characters[i - 1])
        while i > 0, kind(characters[i - 1]) == word { i -= 1 }
        return i
    }

    /// Where ⌥→ goes from `offset`: past the spaces and marks after it, to the end of the word after them.
    static func wordEnd(after offset: Int, in characters: [Character]) -> Int {
        var i = offset
        while i < characters.count, [.space, .mark].contains(kind(characters[i])) { i += 1 }
        guard i < characters.count else { return characters.count }
        let word = kind(characters[i])
        while i < characters.count, kind(characters[i]) == word { i += 1 }
        return i
    }

    // MARK: - Inside

    private var current: State { State(text: text, caret: caret, anchor: anchor, marks: marks) }

    /// `range` within the text: 0 … `text.count` at both ends.
    private func clamped(_ range: Range<Int>) -> Range<Int> {
        let count = text.count, lower = min(max(range.lowerBound, 0), count)
        return lower..<min(max(range.upperBound, lower), count)
    }

    /// The String indices of `range` (Characters), within the text.
    private func indices(_ range: Range<Int>) -> Range<String.Index> {
        let range = clamped(range)
        let start = text.index(text.startIndex, offsetBy: range.lowerBound)
        return start..<text.index(start, offsetBy: range.count)
    }

    private func characters(in range: Range<Int>) -> Substring {
        text[indices(range)]
    }

    /// Before an edit: a step to undo, unless it goes on a run of the same (typing, ⌫); nothing to redo after it.
    private mutating func record(_ edit: Edit) {
        if edit == .other || edit != lastEdit { undoSteps.append(current) }
        redoSteps.removeAll()
        lastEdit = edit
    }

    /// `range` replaced with `string`, the caret after it, nothing selected, the marks moved with the text (`Mark`).
    /// What went in may have joined the Character before it or after it (`string.count` is then too many): the caret is
    /// counted back from the end by the Characters that were after the range, and kept within the text.
    private mutating func replace(_ range: Range<Int>, with string: String) {
        let count = text.count, edited = clamped(range)
        text.replaceSubrange(indices(range), with: string)
        caret = min(max(text.count - (count - edited.upperBound), 0), text.count)
        anchor = nil
        marks = marks.compactMap { $0.moved(edited, count: count, now: text.count) }
    }

    private mutating func place(_ offset: Int, extending: Bool) {
        if extending {
            anchor = anchor ?? caret
            caret = offset
            if anchor == caret { anchor = nil }
        } else {
            anchor = nil
            caret = offset
        }
    }

    private mutating func restore(_ state: State) {
        (text, caret, anchor, marks) = (state.text, min(max(state.caret, 0), state.text.count), state.anchor, state.marks)
        if let anchor, !(0...text.count).contains(anchor) || anchor == caret { self.anchor = nil }
        lastEdit = nil
    }
}
