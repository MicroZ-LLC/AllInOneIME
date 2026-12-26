import Foundation

public struct GoingBack<Element> {
    public enum Reached: String, Sendable { case nowhere, app, window, field }

    public static var timeForApp: TimeInterval { 3 }
    private static var shortestPause: TimeInterval { 0.1 }
    private static var mostAsks: Int { 3 }
    private static var timeToRetake: TimeInterval { 1 }

    public var isInFront: () -> Bool
    public var isUsedMeanwhile: () -> Bool
    public var raise: (Element) -> Bool
    public var isChosen: (Element) -> Bool?
    public var press: (Element) -> Void
    public var hasFocus: () -> Bool
    public var askForFocus: () -> Bool
    public var now: () -> TimeInterval
    public var pause: (TimeInterval) async -> Void

    public init(isInFront: @escaping () -> Bool, isUsedMeanwhile: @escaping () -> Bool, raise: @escaping (Element) -> Bool,
                isChosen: @escaping (Element) -> Bool?, press: @escaping (Element) -> Void, hasFocus: @escaping () -> Bool,
                askForFocus: @escaping () -> Bool, now: @escaping () -> TimeInterval, pause: @escaping (TimeInterval) async -> Void) {
        self.isInFront = isInFront
        self.isUsedMeanwhile = isUsedMeanwhile
        self.raise = raise
        self.isChosen = isChosen
        self.press = press
        self.hasFocus = hasFocus
        self.askForFocus = askForFocus
        self.now = now
        self.pause = pause
    }

    public func go(to window: Element?, tabs: [Element], timeForField: TimeInterval, timeToKeep: TimeInterval = 0) async -> Reached {
        guard await comesTrue(within: Self.timeForApp, isInFront) else { return .nowhere }
        guard !isUsedMeanwhile() else { return .app }
        let raised = window.map(raise) ?? false
        for tab in tabs where isChosen(tab) == false && !isUsedMeanwhile() { press(tab) }
        guard await takesFocus(within: timeForField), await keepsFocus(for: timeToKeep) else { return raised ? .window : .app }
        return .field
    }

    private func takesFocus(within time: TimeInterval) async -> Bool {
        var asks = 0
        return await comesTrue(within: time, unless: isUsedMeanwhile) {
            if hasFocus() { return true }
            if asks < Self.mostAsks, !isUsedMeanwhile(), askForFocus() { asks += 1 }
            return false
        }
    }

    private func keepsFocus(for time: TimeInterval) async -> Bool {
        let end = now() + time
        var timesTaken = 0
        while now() < end, isInFront(), !isUsedMeanwhile() {
            await pause(Self.shortestPause)
            guard !hasFocus(), isInFront(), !isUsedMeanwhile() else { continue }
            timesTaken += 1
            guard timesTaken <= Self.mostAsks, await takesFocus(within: Self.timeToRetake) else { return false }
        }
        return true
    }

    private func comesTrue(within time: TimeInterval, unless isOver: () -> Bool = { false }, _ done: () -> Bool) async -> Bool {
        guard time > 0 else { return false }
        let end = now() + time
        while true {
            let start = now()
            if done() { return true }
            let looked = now()
            guard looked < end, !isOver() else { return false }
            await pause(max(Self.shortestPause, looked - start))
        }
    }
}
