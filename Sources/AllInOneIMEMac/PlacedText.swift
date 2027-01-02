import Foundation

public enum PageField: Sendable {
    case text, password, untold
}

public struct PlacedText: Sendable {
    private static let compared = 24
    private static let blanksAround = 8
    private let ending: String

    public init(_ text: String) { ending = String(Self.inked(text).suffix(Self.compared)) }

    public var readLength: Int { ending.utf16.count * 2 + Self.blanksAround }

    public func ends(_ beforeCaret: String) -> Bool { !ending.isEmpty && Self.inked(beforeCaret).hasSuffix(ending) }

    private static func inked(_ text: String) -> String {
        text.filter { !$0.isWhitespace && !$0.isNewline && !["\u{FFFC}", "\u{200B}", "\u{FEFF}"].contains($0) }
    }
}
