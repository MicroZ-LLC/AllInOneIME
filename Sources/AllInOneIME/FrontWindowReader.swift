import AllInOneIMECore
import AllInOneIMEMac
import ApplicationServices
import Foundation

/// The visible text of the focused window of any app (`FrontContextReader`'s last way): its elements read through
/// Accessibility into `PageNode`s (`FrontWindowNodes.node`: what of an element is kept), only those on screen in the
/// window, then rendered as lines by the core (`FrontContext.windowLines`). A field's text is its visible part (a
/// document scrolled: what shows), never a password field's, nor anything in one. Off the main thread, within the
/// reader's deadline and `PageContextReader.elementLimit` elements.
struct FrontWindowReader {
    let deadline: TimeInterval
    private(set) var visited = 0
    /// The characters read so far: the walk stops past what is sent (`FrontContext.limit`).
    private var characters = 0

    init(deadline: TimeInterval) { self.deadline = deadline }

    /// The focused window of `application` as lines, and its title; nil without one.
    mutating func read(_ application: AXUIElement) -> FrontContext.Source? {
        guard let window = ConversationReader.element(application, kAXFocusedWindowAttribute, by: deadline, perCall: 0.25)
        else { return nil }
        let viewport = PageContextReader.frame(window)
        let root = walk(window, viewport: viewport, depth: 0)
        let lines = FrontContext.windowLines(root, viewport: viewport)
        let title = ConversationReader.string(window, kAXTitleAttribute, by: deadline, perCall: 0.1)
        return .window(title: title, lines: lines)
    }

    /// `element` and what is in it on screen, depth first, within the budgets.
    private mutating func walk(_ element: AXUIElement, viewport: CGRect?, depth: Int) -> PageNode {
        visited += 1
        var node = FrontWindowNodes.node(attributes(of: element))
        characters += node.value?.count ?? 0
        guard FrontWindowNodes.goesInto(node), depth < 40 else { return node }
        for child in ConversationReader.children(element, by: deadline) {
            guard visited < PageContextReader.elementLimit, characters < ReplyContext.Limits.message * 2,
                  ProcessInfo.processInfo.systemUptime < deadline else { break }
            // Off screen: not inside the window, or pinned to its edge with a height of 1 or less.
            if let viewport, let frame = PageContextReader.frame(child), frame.height <= 1 || !frame.intersects(viewport) { continue }
            node.children.append(walk(child, viewport: viewport, depth: depth + 1))
        }
        return node
    }

    /// `element`'s attributes for `FrontWindowNodes.node`, read at once; a field's visible text only for a field that
    /// isn't a password field.
    private func attributes(of element: AXUIElement) -> [String: Any] {
        let names = [kAXRoleAttribute, kAXSubroleAttribute, kAXValueAttribute, kAXTitleAttribute, kAXDescriptionAttribute]
        var values: CFArray?
        let left = deadline - ProcessInfo.processInfo.systemUptime
        guard left > 0 else { return [:] }
        AXUIElementSetMessagingTimeout(element, Float(max(0.001, min(0.05, left))))
        AXUIElementCopyMultipleAttributeValues(element, names as CFArray, [], &values)
        let all = (values as? [Any]) ?? []
        var attributes: [String: Any] = [:]
        for (index, name) in names.enumerated() where index < all.count { attributes[name] = all[index] as? String }
        if let frame = PageContextReader.frame(element) { attributes[FrontWindowNodes.frame] = frame }
        if !FrontWindowNodes.isPassword(attributes), FrontWindowNodes.node(attributes).isField, let visible = visibleText(of: element) {
            attributes[FrontWindowNodes.visibleText] = visible
        }
        return attributes
    }

    /// The part of a field's text on screen (`kAXVisibleCharacterRangeAttribute`); nil where the field doesn't tell it.
    private func visibleText(of element: AXUIElement) -> String? {
        var range: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXVisibleCharacterRangeAttribute as CFString, &range) == .success,
              let range, CFGetTypeID(range) == AXValueGetTypeID() else { return nil }
        var text: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, kAXStringForRangeParameterizedAttribute as CFString, range,
                                                         &text) == .success else { return nil }
        return text as? String
    }
}
