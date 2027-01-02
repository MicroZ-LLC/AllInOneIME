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
    private static let triesToTellChat = 3
    private static let timeToFindBox: TimeInterval = 0.4
    private static let timeBeforeSearch: TimeInterval = 0.4
    private static let timeForChat: TimeInterval = 6
    private static let timeToKeepInChat: TimeInterval = 5
    private static let timeForField: TimeInterval = 1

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

    static func isStillInItsChat(_ spot: AgentSpot) -> Bool {
        guard isReadable(spot.app), let field = spot.field else { return false }
        let told = (0..<triesToTellChat).lazy.map { _ in pane(of: field, in: spot.app) }.first { $0 != .unknown }
        return told == spot.pane
    }

    static func isOnScreen(_ spot: AgentSpot) -> Bool {
        isReadable(spot.app) && spot.pane != .unknown && spot.field.map { pane(of: $0, in: spot.app) } == spot.pane
    }

    static func isInItsChat(_ spot: AgentSpot) -> Bool {
        (spot.pane == .unknown && !AgentPlace.isMail(spot.app)) || (0..<triesToTellChat).contains { _ in hasFocus(spot) }
    }

    static func goBack(to spot: AgentSpot, on visit: AgentSpotVisit, arrived: @Sendable (_ isInField: Bool) -> Void) async -> Reached {
        let (readable, start) = (isReadable(spot.app), ProcessInfo.processInfo.systemUptime)
        let surroundings = readable ? spot.surroundings : nil
        return await GoingBack<AXUIElement>(
            isInFront: { isInFront(spot.app) }, isUsedMeanwhile: { visit.isOver }, stepsToRaise: stepsToRaise, isChosen: isChosen,
            press: { AXUIElementPerformAction($0, kAXPressAction as CFString) }, hasFocus: { hasFocus(spot) },
            findField: { field(of: spot, searches: ProcessInfo.processInfo.systemUptime - start > timeBeforeSearch) },
            focus: { _ = set($0, kAXFocusedAttribute, kCFBooleanTrue) },
            now: { ProcessInfo.processInfo.systemUptime }, pause: { try? await Task.sleep(for: .seconds($0)) }
        ).go(to: surroundings?.window, tabs: surroundings?.tabs ?? [], timeForField: readable ? timeToLook(for: spot) : 0,
             timeToKeep: spot.pane == .unknown ? 0 : timeToKeepInChat, arrived: arrived)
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

    private static func field(of spot: AgentSpot, searches: Bool) -> AXUIElement? {
        let known = spot.pane == .unknown || isOnScreen(spot) ? spot.field.flatMap(element) : nil
        return known ?? (searches ? box(of: spot) : nil)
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

    static func isInFront(_ app: String) -> Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: app).contains(where: \.isActive)
    }

    private static func stepsToRaise(_ window: AXUIElement) -> [() -> Bool] {
        let isMinimized = value(of: window, kAXMinimizedAttribute) as? Bool == true
        return (isMinimized ? [{ set(window, kAXMinimizedAttribute, kCFBooleanFalse) }] : []) + [
            { set(window, kAXMainAttribute, kCFBooleanTrue) },
            { AXUIElementPerformAction(window, kAXRaiseAction as CFString) == .success },
            {
                var process: pid_t = 0
                guard AXUIElementGetPid(window, &process) == .success, NSRunningApplication(processIdentifier: process)?.isActive == false,
                      let application = FocusedField.application(process) else { return true }
                return set(application, kAXFrontmostAttribute, kCFBooleanTrue)
            },
        ]
    }

    private static func set(_ element: AXUIElement, _ attribute: String, _ value: CFBoolean) -> Bool {
        AXUIElementSetAttributeValue(element, attribute as CFString, value)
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
