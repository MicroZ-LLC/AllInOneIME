@testable import AllInOneIMEMac
import CoreGraphics
import Foundation

protocol MountsBefore {}

extension MountsBefore where Self == Mounts {
    init(points: [(path: String, isLocal: Bool)], sources: [String: String], images: [String: String]) {
        self = Mounts(points: points)
    }

    func isInternal(_ path: String) -> Bool { true }
}

extension Mounts: MountsBefore {}

protocol WindowWalkBefore {}

extension WindowWalkBefore {
    var holdsNoText: Bool { false }
}

extension FrontWindowWalk: WindowWalkBefore {}

protocol KnownBefore {}

extension KnownBefore where Self == ChromiumApps.Known {
    init(now: @escaping () -> TimeInterval, listFrameworks: @escaping (URL) -> [String]?,
         helperPaths: @escaping (String) -> [String], locate: @escaping (String) -> URL?) {
        self.init(now: now, listFrameworks: listFrameworks, locate: locate)
    }
}

extension ChromiumApps.Known: KnownBefore {}

protocol PieceBefore {}

extension PieceBefore where Self == ConversationRows.Piece {
    init(text: String, row: Int? = nil, link: Bool = false, label: Bool = false, frame: CGRect? = nil, sent: Date?) {
        self = ConversationRows.Piece(text: text, row: row, link: link, label: label, frame: frame)
    }

    var sent: Date? { nil }
}

extension ConversationRows.Piece: PieceBefore {}

protocol RowsBefore {}

extension RowsBefore where Self == ConversationRows {
    static func sent(_ id: String?) -> Date? { nil }

    static func messages(_ pieces: [ConversationRows.Piece], list: CGRect? = nil, timeZone: TimeZone) -> [String] {
        ConversationRows.messages(pieces, list: list)
    }
}

extension ConversationRows: RowsBefore {}

protocol CardBefore {}

extension CardBefore where Self == MagicKeyLayout {
    static var cardGap: CGFloat { 0 }
}

extension MagicKeyLayout: CardBefore {}

protocol PostedKeysBefore {}

extension PostedKeysBefore where Self == PostedKeys {
    @discardableResult
    static func reconnectApps(isSelected: () -> Bool, mayPost: () -> Bool, flags: CGEventFlags,
                              post: (CGEvent) -> Void) -> Bool { false }
}

extension PostedKeys: PostedKeysBefore {}
