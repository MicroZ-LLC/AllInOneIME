import AllInOneIMECore
import ApplicationServices
import Foundation

struct ConversationWebArea<Tree: AccessibilityTree> {
    static var role: String { "AXWebArea" }

    let tree: Tree
    let characters: Int, elements: Int
    private var lines: [String] = []
    private var count = 0, visited = 0
    private var holdsPanes = false

    init(tree: Tree, characters: Int, elements: Int) {
        (self.tree, self.characters, self.elements) = (tree, characters, elements)
    }

    private var full: Bool { holdsPanes || count >= characters || visited >= elements || tree.timeUp }

    mutating func source(in web: Tree.Element) -> FrontContext.Source? {
        collect(web, depth: 0)
        guard !lines.isEmpty, !holdsPanes else { return nil }
        let text = String(lines.reversed().joined(separator: "\n").suffix(characters))
        return .conversation(name: nil, messages: text.components(separatedBy: "\n"), rows: false)
    }

    private mutating func collect(_ element: Tree.Element, depth: Int) {
        guard !full, depth < Self.depthLimit else { return }
        visited += 1
        guard case let .told(told) = tree.answer(element, kAXRoleAttribute), let role = told,
              !Self.skippedRoles.contains(role),
              case let .told(subrole) = tree.answer(element, kAXSubroleAttribute),
              subrole != kAXSecureTextFieldSubrole as String else { return }
        if subrole.map(conversationPaneSubroles.contains) == true {
            holdsPanes = true
            return
        }
        if role == kAXStaticTextRole as String {
            if let text = tree.string(element, kAXValueAttribute) {
                lines.append(text)
                count += text.count
            }
            return
        }
        guard case let .told(children) = tree.answer(childrenOf: element) else { return }
        for child in children.reversed() {
            collect(child, depth: depth + 1)
            if full { return }
        }
    }

    private static var depthLimit: Int { 40 }

    private static var skippedRoles: Set<String> {
        [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, kAXToolbarRole, kAXMenuBarRole, kAXMenuRole, kAXTabGroupRole,
         "AXSecureTextField"]
    }
}
