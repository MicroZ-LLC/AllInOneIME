/// What `ConversationWalk` read above a chat's composer, piece by piece, and the messages it makes of them where they are
/// rows of a list: a message is a row, its sender and its text once (0.7.7, revision 7). Where the pieces are no list's
/// rows, nothing can tell where one message ends: the reader says lines then (`FrontContext.Source.conversation`'s
/// `rows`).
public enum ConversationRows {
    /// A piece of text as the walk read it: the row of the list it is in (numbered as the walk came to them, last row
    /// first), whether it is in a link (a link may show again a text its message shows: Slack's), and whether it is a
    /// label (a button's title: a sender's name, before its message's text; the buttons after it are reactions and
    /// actions).
    public struct Piece: Equatable, Sendable {
        public var text: String
        public var row: Int?
        public var link = false
        public var label = false

        public init(text: String, row: Int? = nil, link: Bool = false, label: Bool = false) {
            (self.text, self.row, self.link, self.label) = (text, row, link, label)
        }
    }

    /// The messages `pieces` (as the walk read them: nearest the field first) are, oldest first, one a line: each row's
    /// pieces in their order, its labels before its first text only, a link's text left out where another piece of the
    /// row shows it, line breaks as spaces. Pieces in no row are none.
    public static func messages(_ pieces: [Piece]) -> [String] {
        var rows: [[Piece]] = []
        var current: Int?
        for piece in pieces.reversed() {
            guard let row = piece.row else { continue }
            if row != current || rows.isEmpty { rows.append([]) }
            current = row
            rows[rows.count - 1].append(piece)
        }
        return rows.compactMap(message)
    }

    private static func message(_ row: [Piece]) -> String? {
        var kept: [String] = []
        var texted = false
        for piece in row {
            if piece.label, texted { continue }
            if piece.link, row.contains(where: { !$0.link && $0.text.contains(piece.text) }) { continue }
            texted = texted || !piece.label
            kept.append(piece.text.split(whereSeparator: \.isNewline).joined(separator: " "))
        }
        let text = kept.joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : text
    }

    /// Whether a list's item's DOM id is a message's: it ends in its time, seconds since 1970 (ten digits or so, not all
    /// noughts), a dot and their fraction (Slack's `message-list_1700000000.000100`). Where some items of a list tell
    /// one, those are its messages, and the others are not: a day's divider and its pinned date, the conversation's
    /// foreword, a spacer.
    public static func isMessageID(_ id: String?) -> Bool {
        guard let last = id?.split(separator: "_").last else { return false }
        let parts = last.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2, let seconds = parts.first, let fraction = parts.last else { return false }
        let digits = { (part: Substring) in !part.isEmpty && part.allSatisfy { $0.isASCII && $0.isNumber } }
        return digits(seconds) && digits(fraction) && seconds.count >= 9 && seconds.first != "0"
    }
}
