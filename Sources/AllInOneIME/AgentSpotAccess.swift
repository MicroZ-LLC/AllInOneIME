import AllInOneIMECore
import AllInOneIMEMac
import AppKit

enum AgentSpotAccess {
    struct Surroundings: @unchecked Sendable {
        let window: AXUIElement
        var tabs: [AXUIElement] = []
    }

    enum Reached: String, Sendable { case app, window, field }

    private static let timeToRead: TimeInterval = 1.5
    private static let timeToComeToFront: TimeInterval = 3
    private static let timeToShowChat: TimeInterval = 4
    private static let timeToTakeFocus: TimeInterval = 1
    private static let mostTries = 3

    static func surroundings(of spot: AgentSpot) -> Surroundings? {
        guard AXIsProcessTrusted() else { return nil }
        guard let field = spot.field.flatMap(element) else {
            guard let app = FocusedField.process(of: spot.app).map(AXUIElementCreateApplication) else { return nil }
            return child(of: app, kAXFocusedWindowAttribute).map { Surroundings(window: $0) }
        }
        guard let window = child(of: field, kAXWindowAttribute) else { return nil }
        let tree = AXTree(deadline: ProcessInfo.processInfo.systemUptime + timeToRead)
        var tabs = ChosenTabs(in: tree) { isChosen($0) == true }
        return Surroundings(window: window, tabs: tabs.outermostFirst(around: field))
    }

    static func isOnScreen(_ spot: AgentSpot) -> Bool {
        AXIsProcessTrusted() && spot.pane != .unknown && spot.field.map { pane(of: $0, in: spot.app) } == spot.pane
    }

    static func goBack(to spot: AgentSpot) async -> Reached {
        let start = ProcessInfo.processInfo.systemUptime
        guard AXIsProcessTrusted(), await wait(timeToComeToFront, for: { isInFront(spot.app) }) else { return .app }
        let raised = spot.surroundings.map { raise($0.window) } ?? false
        for tab in spot.surroundings?.tabs ?? [] where isChosen(tab) == false { perform(kAXPressAction, on: tab) }
        var tries = 0
        let reached = await wait(spot.pane == .unknown ? timeToTakeFocus : timeToShowChat) {
            if hasFocus(spot) { return true }
            guard tries < mostTries, !isUsed(since: start), let field = spot.field, spot.pane == .unknown || isOnScreen(spot) else { return false }
            tries += 1
            set(kAXFocusedAttribute, to: true, of: field)
            return false
        }
        return reached ? .field : raised ? .window : .app
    }

    private static func hasFocus(_ spot: AgentSpot) -> Bool {
        guard let focused = FocusedField.element(in: spot.app, chromium: spot.pane != .unknown).map({ FieldIdentity(element: $0) })
        else { return false }
        return spot.pane == .unknown ? focused == spot.field : pane(of: focused, in: spot.app) == spot.pane
    }

    private static func pane(of field: FieldIdentity, in app: String) -> AgentPane {
        guard let element = element(field) else { return .unknown }
        return AgentFieldAccess.pane(of: FieldRead(field: field, told: true, place: FocusedField.place(of: element)), in: app)
    }

    private static func isUsed(since start: TimeInterval) -> Bool {
        RecentInput.shared.used([.press, .key], within: ProcessInfo.processInfo.systemUptime - start)
    }

    private static func isInFront(_ app: String) -> Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: app).contains(where: \.isActive)
    }

    private static func wait(_ seconds: TimeInterval, for done: () -> Bool) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + seconds
        while !done() {
            guard ProcessInfo.processInfo.systemUptime < deadline else { return false }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return true
    }

    private static func raise(_ window: AXUIElement) -> Bool {
        if value(of: window, kAXMinimizedAttribute) as? Bool == true {
            AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        }
        return perform(kAXRaiseAction, on: window)
    }

    @discardableResult
    private static func perform(_ action: String, on element: AXUIElement) -> Bool {
        AXUIElementPerformAction(element, action as CFString) == .success
    }

    private static func set(_ attribute: String, to on: Bool, of field: FieldIdentity) {
        guard let element = element(field) else { return }
        AXUIElementSetAttributeValue(element, attribute as CFString, on as CFBoolean)
    }

    private static func isChosen(_ tab: AXUIElement) -> Bool? {
        (value(of: tab, kAXValueAttribute) as? NSNumber)?.boolValue ?? value(of: tab, kAXSelectedAttribute) as? Bool
    }

    private static func element(_ field: FieldIdentity) -> AXUIElement? {
        CFGetTypeID(field.element) == AXUIElementGetTypeID() ? unsafeDowncast(field.element, to: AXUIElement.self) : nil
    }

    private static func child(of element: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let child = value(of: element, attribute), CFGetTypeID(child) == AXUIElementGetTypeID() else { return nil }
        return unsafeDowncast(child, to: AXUIElement.self)
    }

    private static func value(of element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        AXUIElementSetMessagingTimeout(element, 0.5)
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }
}
