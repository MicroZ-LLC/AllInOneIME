import AllInOneIMECore
import ApplicationServices

public struct FocusTold: Sendable {
    public var role: String
    public var subrole: String?
    public var above: [String]
    public var editable: Bool
    public var contents: Bool

    public init(role: String, subrole: String? = nil, above: [String], editable: Bool = false, contents: Bool = false) {
        self.role = role
        self.subrole = subrole
        self.above = above
        self.editable = editable
        self.contents = contents
    }

    public static let containerRoles: Set<String> = [kAXWindowRole, kAXGroupRole, kAXScrollAreaRole, kAXSplitGroupRole]

    public static let valueControlRoles: Set<String> = [
        "AXCheckBox", "AXRadioButton", "AXRadioGroup", "AXPopUpButton", "AXSlider", "AXDisclosureTriangle", "AXTabGroup",
    ]

    private static let controlRoles: Set<String> = valueControlRoles.union([
        "AXList", "AXOutline", "AXTable", "AXBrowser", "AXGrid", "AXRow", "AXCell", "AXColumn", "AXButton", "AXMenuButton", "AXImage",
    ])

    private var isText: Bool {
        PageNode.fieldRoles.contains(role) || role == "AXSecureTextField" || subrole == kAXSecureTextFieldSubrole
    }

    public var isNoTextField: Bool {
        guard !editable, !isText, role != "AXWebArea", !above.contains("AXWebArea"),
            above.last == kAXApplicationRole
        else { return false }
        if Self.controlRoles.contains(role) { return true }
        guard Self.containerRoles.contains(role) else { return false }
        return contents || above == [kAXScrollAreaRole, kAXApplicationRole]
    }
}
