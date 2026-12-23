import ApplicationServices
import Foundation

public struct CatalystChatList: Equatable, Sendable {
    public let identifier: String
    public let rowsHoldBalloons: Bool

    public static func list(in app: String?) -> CatalystChatList? {
        switch app?.lowercased() {
        case "net.whatsapp.whatsapp": CatalystChatList(identifier: "ChatMessagesTableView", rowsHoldBalloons: false)
        case "com.apple.mobilesms": CatalystChatList(identifier: "TranscriptCollectionView", rowsHoldBalloons: true)
        default: nil
        }
    }

    static func isNote(_ role: String?) -> Bool { role == kAXStaticTextRole || role == "AXHeading" }

    static let ownMarks: Set<Unicode.Scalar> = ["\u{200E}", "\u{200F}"]

    static func typedWords(in text: String, role: String) -> String? {
        guard role != kAXButtonRole as String else { return nil }
        guard text.unicodeScalars.contains(where: ownMarks.contains) else { return text }
        var parts = text.split { ",，、،".contains($0) }.map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { part in part.unicodeScalars.first.map { !ownMarks.contains($0) } == true }
        if parts.last?.range(of: "[0-9][:.][0-9]{2}", options: .regularExpression) != nil { parts.removeLast() }
        guard let day = parts.popLast() else { return nil }
        return parts.isEmpty ? day : parts.joined(separator: ", ") + "\n" + day
    }
}
