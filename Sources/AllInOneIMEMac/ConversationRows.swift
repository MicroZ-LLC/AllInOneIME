import AllInOneIMECore
import CoreGraphics

/// What `ConversationWalk` read above a chat's composer, piece by piece, and the messages it makes of them where they are
/// rows of a list: a message is a row, its sender and its text once (0.7.7, revision 7). Where the pieces are no list's
/// rows, nothing can tell where one message ends: the reader says lines then (`FrontContext.Source.conversation`'s
/// `rows`).
public enum ConversationRows {
    /// A piece of text as the walk read it: the row of the list it is in (numbered as the walk came to them, last row
    /// first), whether it is in a link (a link may show again a text its message shows: Slack's), and whether it is a
    /// label (a button's title: a sender's name, before its message's text; the buttons after it are reactions and
    /// actions); a row's text's frame, where it tells one (`side`).
    public struct Piece: Equatable, Sendable {
        public var text: String
        public var row: Int?
        public var link = false
        public var label = false
        public var frame: CGRect?

        public init(text: String, row: Int? = nil, link: Bool = false, label: Bool = false, frame: CGRect? = nil) {
            (self.text, self.row, self.link, self.label, self.frame) = (text, row, link, label, frame)
        }
    }

    /// The messages `pieces` (as the walk read them: nearest the field first) are, oldest first, one a line: each row's
    /// pieces in their order, its labels before its first text only, a link's text left out where another piece of the
    /// row shows it, line breaks as spaces. Pieces in no row are none. A bubble chat's, where `list` (the list's frame)
    /// tells both sides (`side`): "them: …" and "me: …", as a screenshot's transcript (`ChatTranscript`).
    public static func messages(_ pieces: [Piece], list: CGRect? = nil) -> [String] {
        var rows: [[Piece]] = []
        var current: Int?
        for piece in pieces.reversed() {
            guard let row = piece.row else { continue }
            if row != current || rows.isEmpty { rows.append([]) }
            current = row
            rows[rows.count - 1].append(piece)
        }
        let sides = rows.map { side(of: $0, in: list) }
        let labelled = sides.contains(.them) && sides.contains(.me)
        return zip(rows, sides).compactMap { row, side in
            message(row).map { labelled && side != .unknown ? "\(side.rawValue): \($0)" : $0 }
        }
    }

    /// The side of a bubble chat a row's texts (not its labels, nor its links': a time in the avatars' column) are on,
    /// by where they lie across `list`: the other party's within its left part (from its first fifth, short of its last
    /// sixth), the user's reaching its right edge from past its first fifth; else, and where frames aren't told, unknown
    /// (a layout of full-width rows, Slack's: its texts all from the left).
    static func side(of row: [Piece], in list: CGRect?) -> ChatTranscript.Speaker {
        let frames = row.filter { !$0.label && !$0.link }.compactMap(\.frame)
        guard let list, list.width > 0, let first = frames.first else { return .unknown }
        let box = frames.dropFirst().reduce(first) { $0.union($1) }
        let (minX, maxX) = ((box.minX - list.minX) / list.width, (box.maxX - list.minX) / list.width)
        if minX >= 0.2, maxX >= 0.85 { return .me }
        return minX < 0.2 && maxX < 0.85 ? .them : .unknown
    }

    /// Whether `app` (a bundle id, any case) shows a conversation in a native list as bubbles, the other party's on the
    /// left and the user's on the right: WeChat, Messages, WhatsApp, Telegram. Only theirs are told apart by side
    /// (`ConversationWalk.tellsSides`; a per-app rule, rule 1: the owner's decision of 2026-12-15): never Slack's or
    /// another app's whose texts all start from the left, where a long message and a timestamp in the avatars' column
    /// look like both sides.
    public static func isBubbleChat(_ app: String) -> Bool { bubbleChats.contains(app.lowercased()) }

    static let bubbleChats: Set<String> = [
        "com.tencent.xinwechat", "com.apple.mobilesms", "net.whatsapp.whatsapp", "ru.keepcoder.telegram",
        "org.telegram.desktop", "com.tdesktop.telegram",
    ]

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
