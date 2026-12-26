import Foundation

public struct GoingBack<Element> {
    public enum Reached: String, Sendable { case nowhere, app, window, field }

    public static var looksForApp: Int { 30 }
    private static var mostAsks: Int { 3 }

    public var isInFront: () -> Bool
    public var isUsedMeanwhile: () -> Bool
    public var raise: (Element) -> Bool
    public var isChosen: (Element) -> Bool?
    public var press: (Element) -> Void
    public var hasFocus: () -> Bool
    public var askForFocus: () -> Bool
    public var pause: () async -> Void

    public init(isInFront: @escaping () -> Bool, isUsedMeanwhile: @escaping () -> Bool, raise: @escaping (Element) -> Bool,
                isChosen: @escaping (Element) -> Bool?, press: @escaping (Element) -> Void, hasFocus: @escaping () -> Bool,
                askForFocus: @escaping () -> Bool, pause: @escaping () async -> Void) {
        self.isInFront = isInFront
        self.isUsedMeanwhile = isUsedMeanwhile
        self.raise = raise
        self.isChosen = isChosen
        self.press = press
        self.hasFocus = hasFocus
        self.askForFocus = askForFocus
        self.pause = pause
    }

    public func go(to window: Element?, tabs: [Element], looksForField: Int) async -> Reached {
        guard await comesTrue(within: Self.looksForApp, isInFront) else { return .nowhere }
        guard !isUsedMeanwhile() else { return .app }
        let raised = window.map(raise) ?? false
        for tab in tabs where isChosen(tab) == false && !isUsedMeanwhile() { press(tab) }
        var asks = 0
        let focused = await comesTrue(within: looksForField) {
            if hasFocus() { return true }
            if asks < Self.mostAsks, !isUsedMeanwhile(), askForFocus() { asks += 1 }
            return false
        }
        return focused ? .field : raised ? .window : .app
    }

    private func comesTrue(within looks: Int, _ done: () -> Bool) async -> Bool {
        for look in 0..<looks {
            if look > 0 { await pause() }
            if done() { return true }
        }
        return false
    }
}
