import Foundation

public enum ReplaceWay: Equatable, Sendable {
    case selectedAgain
    case clearedAtCaret
    case markedAfter
    case kept
    case byKey(KeyResultWay)
    case inPlace
}

public enum KeyResultWay: Equatable, Sendable {
    case cleared
    case clearedThenPut
    case marked
    case inserted

    public init(_ text: String, range: NSRange) {
        if text.isEmpty {
            self = .cleared
        } else if range.location != NSNotFound {
            self = .clearedThenPut
        } else {
            self = text.utf16.count < 2 ? .marked : .inserted
        }
    }
}

public struct Replacement: Equatable, Sendable {
    public var text: String
    public var range: NSRange
    public var isByKey: Bool

    public init(text: String, range: NSRange, isByKey: Bool) {
        (self.text, self.range, self.isByKey) = (text, range, isByKey)
    }

    public func way(isMarked: Bool, tellsNoField: () -> Bool, keysReach: () -> Bool) -> ReplaceWay {
        guard isMarked else {
            return isByKey && (text.isEmpty || !tellsNoField()) ? .byKey(KeyResultWay(text, range: range)) : .inPlace
        }
        if keysReach() { return .selectedAgain }
        guard text.isEmpty else { return .markedAfter }
        return isByKey ? .clearedAtCaret : .kept
    }
}
