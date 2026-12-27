import AllInOneIMECore
import CoreGraphics
import Foundation

public enum ConversationRows {
    public struct Piece: Equatable, Sendable {
        public var text: String
        public var row: Int?
        public var link = false
        public var label = false
        public var frame: CGRect?
        public var sent: Date?

        public init(
            text: String, row: Int? = nil, link: Bool = false, label: Bool = false, frame: CGRect? = nil,
            sent: Date? = nil
        ) {
            (self.text, self.row, self.link, self.label, self.frame) = (text, row, link, label, frame)
            self.sent = sent
        }
    }

    public static func messages(_ pieces: [Piece], list: CGRect? = nil, timeZone: TimeZone = .current) -> [String] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var day: String?
        return told(pieces, list: list).flatMap { row -> [String] in
            let speaker = row.message.speaker
            let line = speaker != .unknown ? "\(speaker.rawValue): \(row.message.text)" : row.message.text
            guard let its = row.sent.map({ dayLine($0, calendar) }), its != day else { return [line] }
            day = its
            return [its, line]
        }
    }

    public static func spoken(_ pieces: [Piece], list: CGRect? = nil) -> [ChatTranscript.Message] {
        told(pieces, list: list).map(\.message)
    }

    private struct Told {
        var message: ChatTranscript.Message
        var sent: Date?
    }

    private static func told(_ pieces: [Piece], list: CGRect?) -> [Told] {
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
            message(row).map { text in
                Told(message: ChatTranscript.Message(speaker: labelled ? side : .unknown, text: text), sent: row.first?.sent)
            }
        }
    }

    private static let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    private static func dayLine(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day, let weekday = parts.weekday else { return "" }
        return weekdays[weekday - 1] + String(format: " %04d-%02d-%02d", year, month, day)
    }

    private static let sentTimes: Range<TimeInterval> = 1_000_000_000..<4_102_444_800

    public static func sent(_ id: String?) -> Date? {
        guard isMessageID(id), let stamp = id?.split(separator: "_").last?.split(separator: ".").first,
            let seconds = TimeInterval(stamp), sentTimes.contains(seconds)
        else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }

    static func side(of row: [Piece], in list: CGRect?) -> ChatTranscript.Speaker {
        let frames = row.filter { !$0.label && !$0.link }.compactMap(\.frame)
        guard let list, list.width > 0, let first = frames.first else { return .unknown }
        let box = frames.dropFirst().reduce(first) { $0.union($1) }
        let (minX, maxX) = ((box.minX - list.minX) / list.width, (box.maxX - list.minX) / list.width)
        if minX >= 0.2, maxX >= 0.85 { return .me }
        return minX < 0.2 && maxX < 0.85 ? .them : .unknown
    }

    static func newestIsMine(_ pieces: [Piece], in list: CGRect?) -> Bool {
        guard let row = pieces.first(where: { $0.row != nil && !$0.label && !$0.link })?.row else { return false }
        return side(of: pieces.filter { $0.row == row }, in: list) == .me
    }

    static func standsInTheMiddle(_ row: ArraySlice<Piece>, of list: CGRect) -> Bool {
        let frames = row.compactMap(\.frame)
        guard let first = frames.first else { return false }
        return abs(frames.dropFirst().reduce(first) { $0.union($1) }.midX - list.midX) <= list.width * 0.02
    }

    public static func isBubbleChat(_ app: String) -> Bool { bubbleChats.contains(app.lowercased()) }

    static func messageRow(in app: String) -> ((String?) -> Bool)? {
        switch app.lowercased() {
        case "com.tinyspeck.slackmacgap": isMessageID
        case "com.hnc.discord", "com.hnc.discordptb", "com.hnc.discordcanary": { $0?.hasPrefix("chat-messages-") == true }
        default: nil
        }
    }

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

    public static func isMessageID(_ id: String?) -> Bool {
        guard let last = id?.split(separator: "_").last else { return false }
        let parts = last.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2, let seconds = parts.first, let fraction = parts.last else { return false }
        let digits = { (part: Substring) in !part.isEmpty && part.allSatisfy { $0.isASCII && $0.isNumber } }
        return digits(seconds) && digits(fraction) && seconds.count >= 9 && seconds.first != "0"
    }
}
