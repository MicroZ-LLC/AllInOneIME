import Foundation

/// The last character the user typed straight into the text field: a key the input method let through that types one,
/// or one whose character went in with what the input method inserted for it (a terminal gets "@x" in one piece). A
/// terminal tells nothing of its text, so this is how an "@" right after a word ("ssh user@host") is known there
/// (`Composer.characterBeforeCaret`). Not known after any other key (an arrow, ⏎, a shortcut), after text the input
/// method inserted (a result, a conversion, a draft as typed: no word being typed; Code's word held, though, is what was
/// typed: `typedIn`), nor in another text field. The exception is `insertedCharacter`: the last character of that text
/// the input method inserted, kept until what forgets the rest (for the magic key, which opens the list only at the start).
/// ⌫ alone, gone on to the app, takes the last one typed out again: the one typed before it is the last (`run`), and
/// what it took out is kept (`deleted`) for a field that hasn't caught up (`InputSession.characterBeforeTrigger`).
public struct LastTyped: Equatable, Sendable {
    public private(set) var character: Character?
    /// The characters typed straight in one after another, the last one `character` (the newest `runLimit` of them):
    /// what ⌫ goes back through. Empty where `character` is nil.
    private var run: [Character] = []
    /// What ⌫ took out of `run` since the last character typed, in the order taken (the newest `runLimit`): a field
    /// that still tells one of these before the caret tells where its caret was before the ⌫ (Microsoft Teams's web
    /// view does). Empty after any other key.
    public private(set) var deleted: [Character] = []
    /// The most characters `run` and `deleted` keep.
    public static let runLimit = 64
    /// The field's last ASCII digit, including one committed by the input method for a different key.
    public private(set) var fieldCharacter: Character?
    /// The last character the input method itself put in (a candidate picked with a key or a click, a voice result, its
    /// punctuation, a row), while nothing came after it: where the field can't tell the character before the caret, the
    /// magic key goes by it (`InputSession.characterBeforeTrigger`). Not after a key typed straight in (that is
    /// `character`); forgotten as `character` is.
    public private(set) var insertedCharacter: Character?
    /// When it was typed (`ProcessInfo.systemUptime`): a click since may have moved the caret.
    public private(set) var time: TimeInterval = 0 { didSet { ownClick = 0 } }
    /// How long after `time` a mouse button used was the click that put it in (`clicked`), none of the field's: 0 but
    /// for a candidate's row clicked.
    public private(set) var ownClick: TimeInterval = 0

    /// How long a click on a candidate's row may take to let its button go: the row picks on the button's down, and the
    /// system tells only when a button was last used.
    public static let clickLetGo: TimeInterval = 1

    public init() {}

    /// `key` was answered: it went on to the app (`passedOn`), and `inserted` is the last text the input method put in
    /// during it (nil: none). A committed digit is kept even when a candidate key did not itself type that digit.
    public mutating func answered(_ key: KeyEvent, passedOn: Bool, inserted: String?, at time: TimeInterval) {
        let typed = key.printableText
        if passedOn, Self.deletesBackward(key) {
            // The last one typed is out again; nothing typed is left to take: nothing is known, as after any such key.
            guard let taken = run.popLast() else { return forget() }
            deleted = Array((deleted + [taken]).suffix(Self.runLimit))
            (character, fieldCharacter, insertedCharacter, self.time) = (run.last, Self.asciiDigit(run.last.map(String.init)), nil, time)
        } else if passedOn {
            run = typed?.last.map { Array((run + [$0]).suffix(Self.runLimit)) } ?? []
            (character, fieldCharacter, insertedCharacter, self.time, deleted) = (typed?.last, Self.asciiDigit(typed), nil, time, [])
        } else if let inserted {
            // What went in ends with the key's character: typed. Else it was a result or a conversion.
            character = typed.flatMap { inserted.hasSuffix($0) ? $0.last : nil }
            (fieldCharacter, insertedCharacter, self.time) = (Self.asciiDigit(inserted), inserted.last, time)
            (run, deleted) = (character.map { [$0] } ?? [], [])
        }
        // Taken by the input method with nothing inserted (pinyin, a move in the list): the field is as it was.
    }

    /// What the input method just put in (`committed`) came from a click on a candidate's row: it is the character before
    /// the caret as one picked with a key is (owner, 2026-12-03); the click's own button, down before the pick and up
    /// after it, moved no caret (`clickLetGo`), only one used after that may have.
    public mutating func clicked() { ownClick = Self.clickLetGo }

    /// The input method inserted text outside a key (a click on a result, dictation, after a key), or another text field.
    public mutating func forget() { character = nil; fieldCharacter = nil; insertedCharacter = nil; run = []; deleted = [] }

    /// Whether `key` is ⌫ alone (Caps Lock aside): the key that takes out the character before the caret, one a time.
    /// Not ⌥⌫ or ⌘⌫ (a word, a line), nor ⌦.
    public static func deletesBackward(_ key: KeyEvent) -> Bool {
        key.key == .backspace && key.modifiers.subtracting(.capsLock).isEmpty
    }

    /// Text the input method put in that is followed no further (a suggestion's row): as `forget`, its last character
    /// kept as `insertedCharacter`.
    public mutating func forget(after text: String, at time: TimeInterval) {
        forget()
        (insertedCharacter, self.time) = (text.last, time)
    }

    /// Text inserted without a pass-through key: no word being typed; its last character an ASCII digit for digit
    /// punctuation, and as `insertedCharacter`.
    public mutating func committed(_ text: String, at time: TimeInterval) {
        (character, fieldCharacter, insertedCharacter, self.time) = (nil, Self.asciiDigit(text), text.last, time)
        (run, deleted) = ([], [])
    }

    private static func asciiDigit(_ text: String?) -> Character? {
        guard let last = text?.last, last >= "0", last <= "9" else { return nil }
        return last
    }

    /// What the user typed went in at `time` without the key that typed it: Code's word held in the panel, put in as
    /// typed (→ or Esc on its rows, decision 33). Its last character is the last one typed.
    public mutating func typedIn(_ text: String, at time: TimeInterval) {
        guard let last = text.last else { return }
        (character, fieldCharacter, insertedCharacter, self.time) = (last, Self.asciiDigit(text), last, time)
        (run, deleted) = ([last], [])
    }
}
