import AllInOneIMEMac
import ApplicationServices
import Foundation

extension FocusedField {
    private static let noTextFieldBudget: TimeInterval = 1

    static func tellsNoTextField(in app: String?) -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + noTextFieldBudget
        guard let element = element(in: app) else { return false }
        var read = FocusShapeRead(deadline: deadline)
        let told = read.told(element)
        return !read.failed && told?.isNoTextField == true
    }
}

private struct FocusShapeRead {
    let deadline: TimeInterval
    private(set) var failed = false

    private static let ancestorLimit = 40
    private static let childLimit = 20
    private static let titleBarButtons: Set<String> = [
        "AXCloseButton", "AXMinimizeButton", "AXZoomButton", "AXFullScreenButton",
    ]

    init(deadline: TimeInterval) {
        self.deadline = deadline
    }

    mutating func told(_ element: AXUIElement) -> FocusTold? {
        guard let role = string(element, kAXRoleAttribute) else { return nil }
        let container = FocusTold.containerRoles.contains(role)
        let subrole = string(element, kAXSubroleAttribute)
        let above = ancestors(of: element)
        let editable = isEditable(element, holdsText: !FocusTold.valueControlRoles.contains(role))
        let contents = container && hasContents(element)
        return FocusTold(role: role, subrole: subrole, above: above, editable: editable, contents: contents)
    }

    private mutating func answered(_ element: AXUIElement, _ call: () -> AXError) -> Bool {
        guard !failed, ProcessInfo.processInfo.systemUptime < deadline else {
            failed = true
            return false
        }
        AXUIElementSetMessagingTimeout(element, 0.25)
        switch call() {
        case .success: return true
        case .noValue, .attributeUnsupported: return false
        default:
            failed = true
            return false
        }
    }

    private mutating func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        let told = answered(element) { AXUIElementCopyAttributeValue(element, name as CFString, &value) }
        return told ? value : nil
    }

    private mutating func string(_ element: AXUIElement, _ name: String) -> String? {
        value(element, name) as? String
    }

    private mutating func children(_ element: AXUIElement) -> [AXUIElement] {
        value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    private mutating func ancestors(of element: AXUIElement) -> [String] {
        var roles: [String] = []
        var current = element
        while roles.count < Self.ancestorLimit, roles.last != kAXApplicationRole {
            guard let found = value(current, kAXParentAttribute), CFGetTypeID(found) == AXUIElementGetTypeID() else { break }
            current = unsafeDowncast(found, to: AXUIElement.self)
            guard let role = string(current, kAXRoleAttribute) else { break }
            roles.append(role)
        }
        return roles
    }

    private mutating func isEditable(_ element: AXUIElement, holdsText: Bool) -> Bool {
        if value(element, "AXEditableAncestor") != nil { return true }
        var names: CFArray?
        if answered(element, { AXUIElementCopyAttributeNames(element, &names) }),
            (names as? [String])?.contains(kAXSelectedTextRangeAttribute) == true
        {
            return true
        }
        guard holdsText else { return false }
        var settable: DarwinBoolean = false
        let told = answered(element) { AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &settable) }
        return told && settable.boolValue
    }

    private mutating func hasContents(_ element: AXUIElement) -> Bool {
        for child in children(element).prefix(Self.childLimit) where tellsMore(child) {
            return true
        }
        return false
    }

    private mutating func tellsMore(_ child: AXUIElement) -> Bool {
        guard let role = string(child, kAXRoleAttribute), role != kAXStaticTextRole, role != kAXToolbarRole else { return false }
        if role == kAXButtonRole {
            return !Self.titleBarButtons.contains(string(child, kAXSubroleAttribute) ?? "")
        }
        return !FocusTold.containerRoles.contains(role) || !children(child).isEmpty
    }
}
