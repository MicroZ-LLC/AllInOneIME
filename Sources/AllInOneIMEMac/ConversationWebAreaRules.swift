import ApplicationServices
import CoreGraphics

public let webAreaRole = "AXWebArea"

public enum ConversationWebAreaRefusal: String, Sendable {
    case dialog = "a dialog in the page"
    case moreThanOneList = "more than one message list above the message box"
    case pageInList = "a page inside the message list"
    case leftOut = "the message box is in a part that is left out"
    case notWhole = "the page could not be checked whole"
    case noFocus = "the message box does not have the focus"
    case notInPage = "the message box is not in a page"
    case noList = "no message list yet"
    case framesUnknown = "the page did not tell where its text is on screen"
    case unanswered = "a read in the page was not answered yet"
    case noText = "a message has no text yet"
    case changed = "the page changed while it was read"

    public var isIncomplete: Bool {
        switch self {
        case .noFocus, .notInPage, .noList, .framesUnknown, .unanswered, .noText, .changed: return true
        case .dialog, .moreThanOneList, .pageInList, .leftOut, .notWhole: return false
        }
    }
}

public struct ConversationListSnapshot<Element> {
    public let list: Element
    public let parent: Element
    public let parentChildren: [Element]
    public let listChildren: [Element]
    public let frame: CGRect
    public let newest: Element
    public let newestValue: String
    public let texts: [Element]
    public let contributors: [Element]
    public let siblings: [(element: Element, frame: CGRect)]
}

public enum ConversationComposerRules {
    public static func refuses(role: String, subrole: String?) -> Bool {
        webAreaInputRoles.contains(role) || webAreaOverlayRoles.contains(role) || role == kAXStaticTextRole as String
            || webAreaLeftOutSubroles.contains(role)
            || marksUnrelated(role) || subrole.map(webAreaLeftOutSubroles.contains) == true
    }

    static func refusesPage(role: String, subrole: String?) -> Bool {
        refuses(role: role, subrole: subrole) || overlays(role: role, subrole: subrole)
    }

    private static func overlays(role: String, subrole: String?) -> Bool {
        webAreaOverlayRoles.contains(role)
            || [role, subrole ?? ""].contains { name in
                marksDialog(name) || overlayWords.contains(where: name.contains)
            }
    }

    static func marksUnrelated(_ name: String) -> Bool { unrelatedWords.contains(where: name.contains) }

    static func marksDialog(_ name: String) -> Bool { name.contains("Dialog") || name == kAXSheetRole as String }

    private static let unrelatedWords = ["Search", "Landmark", "Dialog"] + overlayWords

    private static let overlayWords = ["Alert", "Status", "Tooltip"]

    public static func allows(role: String?, subrole: String?) -> Bool {
        role == kAXTextAreaRole as String && subrole.map(webAreaLeftOutSubroles.contains) != true
    }
}

let webAreaDialogSubroles: Set<String> = ["AXApplicationAlertDialog", "AXApplicationDialog"]

let webAreaLeftOutSubroles: Set<String> = webAreaDialogSubroles.union([
    "AXApplicationAlert", "AXApplicationStatus", "AXUserInterfaceTooltip", "AXLandmarkBanner", "AXLandmarkSearch",
    "AXApplicationTimer", "AXApplicationMarquee", "AXApplicationLog", "AXLandmarkNavigation", "AXLandmarkComplementary",
    "AXTabPanel", "AXSecureTextField", "AXSearchField",
])

let webAreaInputRoles: Set<String> = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSecureTextField"]

let webAreaOverlayRoles: Set<String> = [kAXPopoverRole, kAXHelpTagRole, kAXMenuRole, kAXMenuBarRole]

let webAreaSkippedRoles = webAreaInputRoles.union(webAreaOverlayRoles).union([kAXToolbarRole, kAXTabGroupRole])

let webAreaLogSubrole = "AXApplicationLog"

let webAreaMainSubrole = "AXLandmarkMain"

extension CGRect {
    var isEmptyArea: Bool { width <= 0 || height <= 0 }
}
