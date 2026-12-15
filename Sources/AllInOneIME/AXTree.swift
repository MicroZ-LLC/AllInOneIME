import AllInOneIMEMac
import ApplicationServices
import Foundation

/// An app's Accessibility elements as the walks over the window in front read them (`ConversationWalk`,
/// `FrontWindowWalk`): each call bounded by what is left of `deadline` (`ConversationReader`'s rule, 50 ms at most),
/// none made once it is spent. Off the main thread: it waits on the app.
struct AXTree: AccessibilityTree {
    let deadline: TimeInterval

    var timeUp: Bool { ProcessInfo.processInfo.systemUptime >= deadline }

    func string(_ element: AXUIElement, _ name: String) -> String? { ConversationReader.string(element, name, by: deadline) }

    func answer(_ element: AXUIElement, _ name: String) -> AccessibilityAnswer<String?> {
        ask(element, name).map { value in
            let text = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return text?.isEmpty == false ? text : nil
        }
    }

    func answer(childrenOf element: AXUIElement) -> AccessibilityAnswer<[AXUIElement]> {
        ask(element, kAXChildrenAttribute).map { ($0 as? [AXUIElement]) ?? [] }
    }

    /// `name` of `element` as told (nil: it has none), or whether no answer came. A call that fails with less than a
    /// call's time left had the deadline's for its timeout: time up, never a busy app's no answer.
    private func ask(_ element: AXUIElement, _ name: String) -> AccessibilityAnswer<CFTypeRef?> {
        let left = deadline - ProcessInfo.processInfo.systemUptime
        guard left > 0 else { return .timeUp }
        AXUIElementSetMessagingTimeout(element, Float(max(0.001, min(Self.perCall, left))))
        var value: CFTypeRef?
        switch AXUIElementCopyAttributeValue(element, name as CFString, &value) {
        case .success: return .told(value)
        case .noValue, .attributeUnsupported: return .told(nil)
        // None in time (.cannotComplete), the element gone: as `FocusedField.isSecure`'s rule.
        default: return left < Self.perCall ? .timeUp : .unanswered
        }
    }

    /// The longest a call waits (`ConversationReader`'s rule).
    private static let perCall: TimeInterval = 0.05

    func strings(_ element: AXUIElement, _ names: [String]) -> [String: String] {
        let left = deadline - ProcessInfo.processInfo.systemUptime
        guard left > 0 else { return [:] }
        AXUIElementSetMessagingTimeout(element, Float(max(0.001, min(0.05, left))))
        var values: CFArray?
        AXUIElementCopyMultipleAttributeValues(element, names as CFArray, [], &values)
        let all = (values as? [Any]) ?? []
        var strings: [String: String] = [:]
        for (index, name) in names.enumerated() where index < all.count {
            if let value = all[index] as? String { strings[name] = value }
        }
        return strings
    }

    func parent(of element: AXUIElement) -> AXUIElement? { ConversationReader.element(element, kAXParentAttribute, by: deadline) }

    func children(of element: AXUIElement) -> [AXUIElement] { ConversationReader.children(element, by: deadline) }

    func frame(of element: AXUIElement) -> CGRect? { timeUp ? nil : PageContextReader.frame(element) }

    func visibleText(of element: AXUIElement) -> String? {
        var range: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXVisibleCharacterRangeAttribute as CFString, &range) == .success,
              let range, CFGetTypeID(range) == AXValueGetTypeID() else { return nil }
        var text: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, kAXStringForRangeParameterizedAttribute as CFString, range,
                                                         &text) == .success else { return nil }
        return text as? String
    }

    func selectsText(_ element: AXUIElement) -> Bool { ConversationReader.selectsText(element, by: deadline) }

    func same(_ element: AXUIElement, _ other: AXUIElement) -> Bool { CFEqual(element, other) }
}
