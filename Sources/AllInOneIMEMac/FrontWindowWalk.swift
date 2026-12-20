import AllInOneIMECore
import ApplicationServices
import Foundation

public struct FrontWindowWalk<Tree: AccessibilityTree> {
    public let tree: Tree
    public let elements: Int
    public private(set) var visited = 0
    private var characters = 0

    public init(tree: Tree, elements: Int) { (self.tree, self.elements) = (tree, elements) }

    public mutating func read(_ window: Tree.Element, title: String?) -> FrontContext.Source {
        let viewport = tree.frame(of: window)
        let root = walk(window, viewport: viewport, depth: 0)
        return FrontWindowNodes.window(root, title: title, viewport: viewport)
    }

    private mutating func walk(_ element: Tree.Element, viewport: CGRect?, depth: Int) -> PageNode {
        visited += 1
        var node = FrontWindowNodes.node(attributes(of: element))
        characters += node.value?.count ?? 0
        guard FrontWindowNodes.goesInto(node), depth < 40 else { return node }
        for child in tree.children(of: element) {
            guard visited < elements, characters < ReplyContext.Limits.message * 2, !tree.timeUp else { break }
            if let viewport, let frame = tree.frame(of: child), frame.height <= 1 || !frame.intersects(viewport) { continue }
            node.children.append(walk(child, viewport: viewport, depth: depth + 1))
        }
        return node
    }

    private func attributes(of element: Tree.Element) -> [String: Any] {
        var attributes: [String: Any] = tree.strings(element, [kAXRoleAttribute, kAXSubroleAttribute])
        guard !attributes.isEmpty else { return [:] }
        if let frame = tree.frame(of: element) { attributes[FrontWindowNodes.frame] = frame }
        guard !FrontWindowNodes.isPassword(attributes) else { return attributes }
        let kind = FrontWindowNodes.node(attributes)
        if kind.isField {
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
