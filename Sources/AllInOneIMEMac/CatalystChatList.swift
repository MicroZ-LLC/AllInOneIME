import ApplicationServices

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
}
