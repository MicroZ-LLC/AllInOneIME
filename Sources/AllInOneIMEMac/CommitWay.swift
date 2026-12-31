import AllInOneIMECore
import Foundation

public enum CommitWay: Equatable, Sendable {
    case over(NSRange)
    case afterSelection(NSRange)
    case asOneChange
    case marked
    case inserted(caretFollowsLines: Bool)
}

public struct Commit: Equatable, Sendable {
    public var text: String
    public var isByKey: Bool
    public var isHistoryRow: Bool
    public var movesCaret: Bool

    public init(text: String, isByKey: Bool, isHistoryRow: Bool, movesCaret: Bool) {
        (self.text, self.isByKey, self.isHistoryRow, self.movesCaret) = (text, isByKey, isHistoryRow, movesCaret)
    }

    public func way(in app: PlacingApp, pastedOver: () -> NSRange?, untoldSelectionEnd: () -> NSRange?, isSecure: () -> Bool) -> CommitWay {
        if let range = pastedOver() { return .over(range) }
        if let end = untoldSelectionEnd() { return .afterSelection(end) }
        if goesAsOneChange(in: app) { return .asOneChange }
        if isByKey, text.utf16.count < 2 { return .marked }
        let hasLines = text.contains(where: \.isNewline)
        return .inserted(caretFollowsLines: !movesCaret && hasLines && app.leavesTheCaretShortOfLines && !isSecure())
    }

    public func goesAsOneChange(in app: PlacingApp) -> Bool {
        app.undoesTypedTextByWord && text.utf16.count > 1 && !Composer.actsInTerminal(text)
            && (isHistoryRow || text.contains(where: \.isWhitespace))
    }
}
