import AllInOneIMECore
import ApplicationServices
import Foundation

/// The visible text of the focused window of any app (`FrontContextReader`'s last way): its elements read through
/// Accessibility (`tree`, bounded by the reader's deadline) into `PageNode`s (`FrontWindowNodes.node`: what of an element
/// is kept), only those on screen in the window, then rendered as the window's text (`FrontWindowNodes.window`). A
/// field's text is its visible part (a document scrolled: what shows), never a password field's, nor anything in one.
/// Off the main thread, within the reader's deadline and `elements` elements.
public struct FrontWindowWalk<Tree: AccessibilityTree> {
    public let tree: Tree
    public let elements: Int
    public private(set) var visited = 0
    /// The characters read so far: the walk stops past what is sent (`FrontContext.limit`).
    private var characters = 0

    public init(tree: Tree, elements: Int) { (self.tree, self.elements) = (tree, elements) }

    /// `window` as the window's text, `title` its title.
    public mutating func read(_ window: Tree.Element, title: String?) -> FrontContext.Source {
        let viewport = tree.frame(of: window)
        let root = walk(window, viewport: viewport, depth: 0)
        return FrontWindowNodes.window(root, title: title, viewport: viewport)
    }

    /// `element` and what is in it on screen, depth first, within the budgets.
    private mutating func walk(_ element: Tree.Element, viewport: CGRect?, depth: Int) -> PageNode {
        visited += 1
        var node = FrontWindowNodes.node(attributes(of: element))
        characters += node.value?.count ?? 0
        guard FrontWindowNodes.goesInto(node), depth < 40 else { return node }
        for child in tree.children(of: element) {
            guard visited < elements, characters < ReplyContext.Limits.message * 2, !tree.timeUp else { break }
            // Off screen: not inside the window, or pinned to its edge with a height of 1 or less.
            if let viewport, let frame = tree.frame(of: child), frame.height <= 1 || !frame.intersects(viewport) { continue }
            node.children.append(walk(child, viewport: viewport, depth: depth + 1))
        }
        return node
    }

    /// `element`'s attributes for `FrontWindowNodes.node`: its role and subrole first, then only what its node keeps: a
    /// field's visible text (its value only where it tells none), a text's value, title and description. Nothing more of a
    /// password field; never a whole document's value across processes just to be dropped.
    private func attributes(of element: Tree.Element) -> [String: Any] {
        var attributes: [String: Any] = tree.strings(element, [kAXRoleAttribute, kAXSubroleAttribute])
        guard !attributes.isEmpty else { return [:] }
        if let frame = tree.frame(of: element) { attributes[FrontWindowNodes.frame] = frame }
        guard !FrontWindowNodes.isPassword(attributes) else { return attributes }
        let kind = FrontWindowNodes.node(attributes)
        if kind.isField {
            // Fail closed: a missing subrole in `strings` may be an AX timeout on a password field, so confirm subrole
            // explicitly via `answer` before reading any field text.
            if attributes[kAXSubroleAttribute] == nil {
                guard case let .told(subrole) = tree.answer(element, kAXSubroleAttribute),
                      subrole != kAXSecureTextFieldSubrole else { return attributes }
            }
            if let visible = tree.visibleText(of: element) {
                attributes[FrontWindowNodes.visibleText] = visible
            } else {
                attributes.merge(tree.strings(element, [kAXValueAttribute])) { $1 }
            }
        } else if FrontWindowNodes.textRoles.contains(kind.role) {
            attributes.merge(tree.strings(element, [kAXValueAttribute, kAXTitleAttribute, kAXDescriptionAttribute])) { $1 }
        }
        return attributes
    }
}
