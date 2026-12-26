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

    func endsPane(_ element: Element, role: String, subrole: String?, inPage: Bool) -> Bool {
        if ConversationShape.endsPane(role) { return true }
        guard inPage else { return false }
        if role == kAXSliderRole as String { return (frame(of: element)?.width ?? 0) <= conversationResizerWidth }
        return subrole.map(conversationBesideSubroles.contains) == true
    }
}

extension ConversationRows {
    static func newest(_ messages: [ChatTranscript.Message], characters: Int) -> [ChatTranscript.Message] {
        guard var last = messages.last else { return [] }
        last.text = String(last.text.suffix(characters))
        var kept = [last], left = characters - last.text.count
        for message in messages.dropLast().reversed() {
            left -= message.text.count
            guard left >= 0 else { break }
            kept.append(message)
        }
        return kept.reversed()
    }
}
