import Foundation

extension PanelModel {
    /// An `@question` conversation drawn as a chat (owner, 0.7.8; `PanelPresenter.chatModel`), in the friendly native
    /// look of the panel: a light header (`title`), the whole conversation as the rows, oldest first, none of it folded
    /// (`ChatLine`: a round's start, "你" and what the user asked, "AI" and the answer, the versions to insert), and the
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

        public init(title: String, current: Int, earlier: String? = nil, inserts: Int? = nil, insertKey: String = "⇧⏎",
                    placeholder: String = "") {
            self.title = title
            self.current = current
            self.earlier = earlier
            self.inserts = inserts
            self.insertKey = insertKey
            self.placeholder = placeholder
        }
    }

    /// What a row of a conversation drawn as a chat is (`Row.chatLine`).
    public enum ChatLine: Equatable, Sendable {
        /// A round's start, its name the row's text ("第 2 轮"), small between two thin lines: every round has one once
        /// there is more than one.
        case round
        /// What the user asked, after a small badge saying who: `badge` ("你", "You").
        case question(badge: String)
        /// The AI's answer, after its badge ("AI"). It is what a round without versions picks: the digit that does
        /// (`Row.label`, the round's number) isn't drawn, the badge is (the round's start names its number).
        case answer(badge: String)
        /// A version offered to insert, with its number (`Row.label`; once the latest round offered versions, only its own
        /// have one) or a dot in its place; an earlier round's on one line (`Row.compact`).
        case version
    }
}
