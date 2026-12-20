import AllInOneIMECore
import CoreGraphics

public enum ConversationRows {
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

    static func side(of row: [Piece], in list: CGRect?) -> ChatTranscript.Speaker {
        let frames = row.filter { !$0.label && !$0.link }.compactMap(\.frame)
        guard let list, list.width > 0, let first = frames.first else { return .unknown }
        let box = frames.dropFirst().reduce(first) { $0.union($1) }
        let (minX, maxX) = ((box.minX - list.minX) / list.width, (box.maxX - list.minX) / list.width)
        if minX >= 0.2, maxX >= 0.85 { return .me }
        return minX < 0.2 && maxX < 0.85 ? .them : .unknown
    }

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

    public static func isMessageID(_ id: String?) -> Bool {
        guard let last = id?.split(separator: "_").last else { return false }
        let parts = last.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2, let seconds = parts.first, let fraction = parts.last else { return false }
        let digits = { (part: Substring) in !part.isEmpty && part.allSatisfy { $0.isASCII && $0.isNumber } }
        return digits(seconds) && digits(fraction) && seconds.count >= 9 && seconds.first != "0"
    }
}
