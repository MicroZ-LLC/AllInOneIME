import Foundation
import os

public final class MainTurn: Sendable {
    public enum Standing: Sendable, Equatable {
        case neverBegun
        case running
        case ended(taken: Bool)
    }

    private struct State {
        var standing = Standing.neverBegun
        var leftAlone = false
    }

    public let askedAt = ProcessInfo.processInfo.systemUptime
    private let state = OSAllocatedUnfairLock(initialState: State())

    public init() {}

    public func begin() -> Bool {
        state.withLock { state in
            guard !state.leftAlone else { return false }
            state.standing = .running
            return true
        }
    }

    public func end(taken: Bool) -> Bool {
        state.withLock { state in
            state.standing = .ended(taken: taken)
            return state.leftAlone
        }
    }

    public func leaveAlone() -> Standing {
        state.withLock { state in
            state.leftAlone = true
            return state.standing
        }
    }
}
