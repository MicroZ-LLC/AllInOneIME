import Foundation

public struct GoingBack<Element> {
    public enum Reached: String, Sendable { case nowhere, app, window, field }

    public static var timeForApp: TimeInterval { 3 }
    private static var shortestPause: TimeInterval { 0.1 }
    private static var mostAsks: Int { 3 }
    private static var timeToRetake: TimeInterval { 1 }
    private static var timeUntilUseIsKnown: TimeInterval { 0.6 }

    public var isInFront: () -> Bool
    public var isUsedMeanwhile: () -> Bool
    public var stepsToRaise: (Element) -> [() -> Bool]
    public var isChosen: (Element) -> Bool?
    public var press: (Element) -> Void
    public var hasFocus: () -> Bool
    public var findField: () -> Element?
    public var focus: (Element) -> Void
    public var now: () -> TimeInterval
    public var pause: (TimeInterval) async -> Void

    public init(isInFront: @escaping () -> Bool, isUsedMeanwhile: @escaping () -> Bool,
                stepsToRaise: @escaping (Element) -> [() -> Bool], isChosen: @escaping (Element) -> Bool?,
                press: @escaping (Element) -> Void, hasFocus: @escaping () -> Bool, findField: @escaping () -> Element?,
                focus: @escaping (Element) -> Void, now: @escaping () -> TimeInterval, pause: @escaping (TimeInterval) async -> Void) {
        self.isInFront = isInFront
        self.isUsedMeanwhile = isUsedMeanwhile
        self.stepsToRaise = stepsToRaise
        self.isChosen = isChosen
        self.press = press
        self.hasFocus = hasFocus
        self.findField = findField
        self.focus = focus
        self.now = now
        self.pause = pause
    }

    public func go(to window: Element?, tabs: [Element], timeForField: TimeInterval, timeToKeep: TimeInterval = 0,
                   arrived: (_ isInField: Bool) -> Void = { _ in }) async -> Reached {
        guard await comesTrue(within: Self.timeForApp, isInFront) else { return .nowhere }
        guard !isUsedMeanwhile() else { return .app }
        let raised = window.map { stepsToRaise($0).allSatisfy { !isUsedMeanwhile() && $0() } } ?? false
        for tab in tabs where isChosen(tab) == false && !isUsedMeanwhile() { press(tab) }
        let isInField = await takesFocus(within: timeForField)
        if !isUsedMeanwhile() { arrived(isInField) }
        guard isInField, await keepsFocus(for: timeToKeep, isBack: { arrived(true) }) else { return raised ? .window : .app }
        return .field
    }

    private func takesFocus(within time: TimeInterval) async -> Bool {
        var asks = 0
        return await comesTrue(within: time, unless: isUsedMeanwhile) {
            if hasFocus() { return true }
            guard asks < Self.mostAsks, !isUsedMeanwhile(), let field = findField(), !isUsedMeanwhile() else { return false }
            focus(field)
            asks += 1
            return false
        }
    }

    private func keepsFocus(for time: TimeInterval, isBack: () -> Void) async -> Bool {
        let end = now() + time
        var timesLost = 0
        while now() < end, isInFront(), !isUsedMeanwhile() {
            await pause(Self.shortestPause)
            guard !hasFocus() else { continue }
            if await staysLostWithoutUse() {
                timesLost += 1
                guard timesLost <= Self.mostAsks, await takesFocus(within: Self.timeToRetake) else { return false }
            }
            if hasFocus(), isInFront(), !isUsedMeanwhile() { isBack() }
        }
        return true
    }

    private func staysLostWithoutUse() async -> Bool {
        let isLeft = { !isInFront() || isUsedMeanwhile() }
        let isBack = await comesTrue(within: Self.timeUntilUseIsKnown, unless: isLeft, hasFocus)
        return !isBack && !isLeft()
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
