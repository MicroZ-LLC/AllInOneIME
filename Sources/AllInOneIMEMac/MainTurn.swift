import os

public final class MainTurn: Sendable {
    private enum Stage { case waiting, begun, givenUp }
    private let stage = OSAllocatedUnfairLock(initialState: Stage.waiting)

    public init() {}

    public func begin() -> Bool {
        stage.withLock { stage in
            guard stage == .waiting else { return false }
            stage = .begun
            return true
        }
    }

    public func giveUp() -> Bool {
        stage.withLock { stage in
            guard stage == .waiting else { return false }
            stage = .givenUp
            return true
        }
    }
}
