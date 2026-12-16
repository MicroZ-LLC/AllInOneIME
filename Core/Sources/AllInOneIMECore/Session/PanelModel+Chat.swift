import Foundation

extension PanelModel {
    /// An `@question` conversation drawn as a chat (owner, 0.7.8; `PanelPresenter.chatModel`), in the friendly native
    /// look of the panel: a light header (`title`), the whole conversation as the rows, oldest first, none of it folded
    /// (`ChatLine`: "你" and what the user asked, under the round's name, "AI" and the answer, the versions to insert), and the
    /// line of input at the bottom, above the footer (`input`; `placeholder` while nothing is typed), drawn as the field
    /// it is, ringed while it is selected (no row highlighted). The panel is sized to the current round, from `current`
    /// on (its question, the answer, its versions; at most as tall as the panel gets, then it scrolls): the earlier rounds
    /// sit above it, out of view, reached by scrolling or swiping up, or with ↑ from version 1 (the highlighted row is
    /// scrolled into view). A fade at the top with `earlier` on it and a thin scroll indicator say there is more above.
    /// Typing on the line or a new answer brings the view back to the current round. The row ⇧⏎ inserts has a faint mark
    /// (`inserts`).
    public struct Chat: Equatable, Sendable {
        /// The header: who answers and the round, "Claude · 第 2 轮".
        public var title: String
        /// The first row of the current round (the latest): the rows before it are the earlier rounds.
        public var current: Int
        /// Over the fade at the top, while earlier rounds are above the view: "↑ 第 1 轮", the round just above the current
        /// one. Nil: none (the first round).
        public var earlier: String?
        /// The row ⇧⏎ inserts (`Composer.chatInsertChoice`: the highlighted one, else the latest version 1 or answer), marked
        /// faintly with `insertKey` on its right. Nil: none (an answer coming in).
        public var inserts: Int?
        /// The key that inserts, as the footer names it: "⇧⏎".
        public var insertKey: String
        /// The line of input while nothing is typed on it: "继续说…".
        public var placeholder: String
        /// Part of a message dragged over with the mouse (`Composer.chatSelected`), drawn highlighted in its row: only while
        /// that part of the row still reads what was selected (an answer coming in). Nil: none.
        public var selection: ChatTextSelection?
        /// At the title's right end: one click goes on where ⌘⏎'s first would (`Composer.continueTarget`, owner
        /// 2026-12-15), for the mouse only: it never takes the keys. Nil: none (an answer coming in, ⌘⏎'s list shown).
        public var continueButton: ContinueButton?

        public init(title: String, current: Int, earlier: String? = nil, inserts: Int? = nil, insertKey: String = "⇧⏎",
                    placeholder: String = "", selection: ChatTextSelection? = nil, continueButton: ContinueButton? = nil) {
            self.title = title
            self.current = current
            self.earlier = earlier
            self.inserts = inserts
            self.insertKey = insertKey
            self.placeholder = placeholder
            self.selection = selection
            self.continueButton = continueButton
        }

        /// The conversation's button (`continueButton`): what it says ("↗ 在 Claude 中继续"), what VoiceOver reads (no
        /// arrow), and its tooltip, naming where it goes in full and ⌘⏎, the keys' way to every place.
        public struct ContinueButton: Equatable, Sendable {
            public var label: String
            public var accessibilityLabel: String
            public var hint: String

            public init(label: String, accessibilityLabel: String, hint: String) {
                self.label = label
                self.accessibilityLabel = accessibilityLabel
                self.hint = hint
            }
        }
    }

    /// What a row of a conversation drawn as a chat is (`Row.chatLine`).
    public enum ChatLine: Equatable, Sendable {
        /// What the user asked: the row's text after `prefix` ("问：", "Q: ", what a list of rows reads, as before 0.7.8),
        /// drawn after a small badge saying who (`badge`: "你", "You"; `Row.said`). `round`: the round's name ("第 2 轮")
        /// once there is more than one, drawn above it, small between two thin lines.
        case question(badge: String, prefix: String, round: String?)
        /// The AI's answer, its text after `prefix` ("答：", "A: "), drawn after its badge ("AI"). It is what a round
        /// without versions picks: the digit that does (`Row.label`, the round's number, while the latest round offered
        /// none) is drawn in the badge's place, on a keycap as a version's (review of 0.7.8: every row a digit picks
        /// shows it).
        case answer(badge: String, prefix: String)
        /// A version offered to insert, with its number (`Row.label`; once the latest round offered versions, only its own
        /// have one) or a dot in its place; an earlier round's on one line (`Row.compact`).
        case version
    }
}

extension PanelModel.Row {
    /// A conversation's row as drawn after its badge: its text without the prefix its line names (`ChatLine`).
    public var said: String {
        switch chatLine {
        case let .question(_, prefix, _)?, let .answer(_, prefix)?:
            return text.hasPrefix(prefix) ? String(text.dropFirst(prefix.count)) : text
        case .version?, nil:
            return text
        }
    }

    /// The round's name a conversation's question row starts with (`ChatLine.question`), if any.
    public var roundName: String? {
        if case let .question(_, _, round)? = chatLine { return round }
        return nil
    }
}

extension PanelModel.Row {
    /// What ⌘C copies (and ⇧⏎ inserts) of `range` of the message as drawn (`said`, Characters; `ChatTextSelection`): that
    /// part as it reads, but where a row on one line (`compact`) draws " ↵ " for a line break, the line break. Nil: the range
    /// isn't in it.
    public func copiedText(_ range: Range<Int>) -> String? {
        let characters = Array(said)
        guard range.lowerBound >= 0, range.upperBound <= characters.count else { return nil }
        guard compact else { return String(characters[range]) }
        var pieces = characters.map { String($0) }
        for index in characters.indices.dropFirst().dropLast()
        where characters[index] == "↵" && characters[index - 1] == " " && characters[index + 1] == " " {
            (pieces[index - 1], pieces[index], pieces[index + 1]) = ("", "\n", "")
        }
        return range.map { pieces[$0] }.joined()
    }
}
