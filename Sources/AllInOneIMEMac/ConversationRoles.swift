import AllInOneIMECore
import ApplicationServices

public let conversationCharacters = AutoLanguage.scanned
public let conversationElements = 300
let conversationNameElements = 60

let conversationNameIdentifiers: Set<String> = ["ConversationTitle", "NavigationBar_HeaderViewButton"]

let conversationTextRoles: Set<String> = [kAXStaticTextRole, kAXCellRole, "AXLink", "AXHeading"]
let conversationSkippedRoles: Set<String> = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, kAXToolbarRole,
                                             kAXMenuBarRole, kAXMenuRole, kAXScrollBarRole]
let conversationPageSkippedRoles: Set<String> = [kAXToolbarRole, kAXTabGroupRole, kAXMenuBarRole, kAXMenuRole]
let conversationPaneSubroles: Set<String> = ["AXApplicationDialog", "AXLandmarkMain", "AXLandmarkComplementary",
                                             "AXLandmarkNavigation", "AXTabPanel"]
let conversationBesideSubroles = conversationPaneSubroles.subtracting(["AXLandmarkMain"])
let conversationThreadFieldRoles: Set<String> = [kAXTextFieldRole, kAXTextAreaRole]
let conversationNestedPaneSubroles = conversationBesideSubroles.subtracting(["AXTabPanel"])
let conversationListRoles: Set<String> = [kAXListRole, kAXTableRole, kAXOutlineRole, kAXGridRole]
let conversationTypingCharacters = 60
let conversationTypingPieces = 2
let conversationIDScan = 10
let conversationResizerWidth: CGFloat = 8

extension AccessibilityTree {
    func words(inBalloon balloon: Element) -> String? {
        children(of: balloon).first { string($0, kAXRoleAttribute) == kAXTextAreaRole as String }
            .flatMap { string($0, kAXValueAttribute) }
    }
}
