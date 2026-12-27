import AllInOneIMECore
import ApplicationServices
import Foundation

public struct FrontWindowWalk<Tree: AccessibilityTree> {
    public let tree: Tree
    public let elements: Int
    public private(set) var visited = 0
    public private(set) var holdsNoText = false
    private var characters = 0
    private var emptyField = false
    private var missed = false

    private var pictureSide: CGFloat { 64 }

    public init(tree: Tree, elements: Int) { (self.tree, self.elements) = (tree, elements) }

    public mutating func read(_ window: Tree.Element, title: String?) -> FrontContext.Source {
        let viewport = tree.frame(of: window)
        let root = walk(window, viewport: viewport, depth: 0)
        let source = FrontWindowNodes.window(root, title: title, viewport: viewport)
        if case let .window(_, lines) = source {
            holdsNoText =
                emptyField && !missed && lines.isEmpty && !tree.timeUp && visited < elements
                && characters < ReplyContext.Limits.message * 2
        }
        return source
    }

    private mutating func walk(_ element: Tree.Element, viewport: CGRect?, depth: Int) -> PageNode {
        visited += 1
        let attributes = attributes(of: element)
        var node = FrontWindowNodes.node(attributes)
        characters += node.value?.count ?? 0
        note(node, attributes)
        guard FrontWindowNodes.goesInto(node) else { return node }
        guard depth < 40 else {
            missed = true
            return node
        }
        guard case let .told(children) = tree.answer(childrenOf: element) else {
            missed = true
            return node
        }
        for child in children {
            guard visited < elements, characters < ReplyContext.Limits.message * 2, !tree.timeUp else { break }
            if let viewport, let frame = tree.frame(of: child), frame.height <= 1 || !frame.intersects(viewport) { continue }
            node.children.append(walk(child, viewport: viewport, depth: depth + 1))
        }
        return node
    }

    private mutating func note(_ node: PageNode, _ attributes: [String: Any]) {
        if node.role.isEmpty || node.isPassword || isPicture(node, attributes) {
            missed = true
        } else if node.isField {
            if attributes[FrontWindowNodes.visibleText] == nil, attributes[kAXValueAttribute] == nil {
                missed = true
            } else if node.value == nil {
                emptyField = true
            }
        }
    }

    private func isPicture(_ node: PageNode, _ attributes: [String: Any]) -> Bool {
        guard node.role == kAXImageRole, let frame = attributes[FrontWindowNodes.frame] as? CGRect else { return false }
        return min(frame.width, frame.height) >= pictureSide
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
                    subrole != kAXSecureTextFieldSubrole
                else { return attributes }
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
