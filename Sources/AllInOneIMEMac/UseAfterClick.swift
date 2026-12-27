import Foundation

public struct UseAfterClick: Sendable {
    private let start: TimeInterval
    private let doubleClick: TimeInterval
    private var isPressedElsewhere = false

    public init(from start: TimeInterval, doubleClick: TimeInterval) {
        (self.start, self.doubleClick) = (start, doubleClick)
    }

    public mutating func pressed(at time: TimeInterval, clicks: Int) {
        guard time > start, clicks < 2 || time > start + doubleClick else { return }
        isPressedElsewhere = true
    }

    public func isSeen(lastKey: TimeInterval, lastPress: TimeInterval) -> Bool {
        isPressedElsewhere || lastKey > start || lastPress > start + doubleClick
    }
}
