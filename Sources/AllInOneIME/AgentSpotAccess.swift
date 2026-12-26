import AllInOneIMECore
import AllInOneIMEMac
import AppKit

enum AgentSpotAccess {
    typealias Reached = GoingBack<AXUIElement>.Reached

    struct Surroundings: @unchecked Sendable {
        let window: AXUIElement
        var tabs: [AXUIElement] = []
    }

    private static let timeToRead: TimeInterval = 0.7
    private static let timeToFindBox: TimeInterval = 0.4
    private static let timeBeforeSearch: TimeInterval = 0.4
    private static let timeForChat: TimeInterval = 6
    private static let timeToKeepInChat: TimeInterval = 3
    private static let timeForField: TimeInterval = 1
    private static let doubleClick: TimeInterval = 0.5

    static func surroundings(of spot: AgentSpot) -> Surroundings? {
        guard isReadable(spot.app) else { return nil }
        let field = spot.field.flatMap(element)
        guard let window = field.flatMap({ child(of: $0, kAXWindowAttribute) }) ?? focusedWindow(of: spot.app) else { return nil }
        var tabs = chosenTabs(), inPages = chosenTabs()
        return Surroundings(window: window, tabs: tabs.inWindow(window) + (field.map { inPages.inPagesOutermostFirst(around: $0) } ?? []))
    }

    private static func chosenTabs() -> ChosenTabs<AXTree> {
        ChosenTabs(in: AXTree(deadline: ProcessInfo.processInfo.systemUptime + timeToRead)) { isChosen($0) == true }
    }

    static func isOnScreen(_ spot: AgentSpot) -> Bool {
        isReadable(spot.app) && spot.pane != .unknown && spot.field.map { pane(of: $0, in: spot.app) } == spot.pane
    }

    static func goBack(to spot: AgentSpot, clicked: TimeInterval) async -> Reached {
        let (readable, start) = (isReadable(spot.app), ProcessInfo.processInfo.systemUptime)
        let surroundings = readable ? spot.surroundings : nil
        return await GoingBack<AXUIElement>(
            isInFront: { isInFront(spot.app) }, isUsedMeanwhile: { isUsed(since: clicked + doubleClick) }, raise: raise, isChosen: isChosen,
            press: { AXUIElementPerformAction($0, kAXPressAction as CFString) }, hasFocus: { hasFocus(spot) },
            askForFocus: { askForFocus(spot, searches: ProcessInfo.processInfo.systemUptime - start > timeBeforeSearch) },
            now: { ProcessInfo.processInfo.systemUptime }, pause: { try? await Task.sleep(for: .seconds($0)) }
        ).go(to: surroundings?.window, tabs: surroundings?.tabs ?? [], timeForField: readable ? timeToLook(for: spot) : 0,
             timeToKeep: spot.pane == .unknown ? 0 : timeToKeepInChat)
    }

    private static func isReadable(_ app: String) -> Bool { AXIsProcessTrusted() && !FocusedField.isOwn(app: app) }

    static func timeToLook(for spot: AgentSpot) -> TimeInterval {
        if spot.pane != .unknown { return timeForChat }
        return spot.field != nil && FieldPlace.tellsConversationsApart(nil, app: spot.app) ? timeForField : 0
    }

    private static func hasFocus(_ spot: AgentSpot) -> Bool {
        guard let focused = FocusedField.element(in: spot.app, chromium: spot.pane != .unknown).map({ FieldIdentity(element: $0) })
        else { return false }
        return spot.pane == .unknown ? focused == spot.field : pane(of: focused, in: spot.app) == spot.pane
    }

    private static func askForFocus(_ spot: AgentSpot, searches: Bool) -> Bool {
        let known = spot.pane == .unknown || isOnScreen(spot) ? spot.field.flatMap(element) : nil
        guard let field = known ?? (searches ? box(of: spot) : nil) else { return false }
        AXUIElementSetAttributeValue(field, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        return true
    }

    private static func box(of spot: AgentSpot) -> AXUIElement? {
        guard spot.pane != .unknown, let start = FocusedField.element(in: spot.app, chromium: true) ?? focusedWindow(of: spot.app) else { return nil }
        var fields = NearbyFields(in: AXTree(deadline: ProcessInfo.processInfo.systemUptime + timeToFindBox))
        return fields.first(near: start) { pane(of: FieldIdentity(element: $0), in: spot.app) == spot.pane }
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

    private static func raise(_ window: AXUIElement) -> Bool {
        if value(of: window, kAXMinimizedAttribute) as? Bool == true {
            AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        }
        AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
        guard AXUIElementPerformAction(window, kAXRaiseAction as CFString) == .success else { return false }
        var process: pid_t = 0
        if AXUIElementGetPid(window, &process) == .success, NSRunningApplication(processIdentifier: process)?.isActive == false,
           let application = FocusedField.application(process) {
            AXUIElementSetAttributeValue(application, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        }
        return true
    }

    private static func isChosen(_ tab: AXUIElement) -> Bool? {
        (value(of: tab, kAXValueAttribute) as? NSNumber)?.boolValue ?? value(of: tab, kAXSelectedAttribute) as? Bool
    }

    private static func focusedWindow(of app: String) -> AXUIElement? {
        FocusedField.process(of: app).flatMap(FocusedField.application).flatMap { child(of: $0, kAXFocusedWindowAttribute) }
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
