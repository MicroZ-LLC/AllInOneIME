import AllInOneIMECore
import ApplicationServices
import CoreGraphics
import Foundation

public let webAreaRole = "AXWebArea"

public enum ConversationWebAreaRefusal: String, Sendable {
    case paneBeside = "a pane beside the chat in the page"
    case notWhole = "the page could not be checked whole"
    case noBox = "no single message box in the page"
    case noPane = "no single conversation pane above the message box"
    case textBeside = "text beside the message box"
}

struct ConversationWebArea<Tree: AccessibilityTree> {
    private struct Node {
        let element: Tree.Element
        let parent: Int?
        let role: String?
        var children: [Int] = []
        var holdsText = false
        var isBox = false
        var isText: Bool { role == kAXStaticTextRole as String }
    }

    let tree: Tree
    let characters: Int, elements: Int
    private var nodes: [Node] = []
    private(set) var refusal: ConversationWebAreaRefusal?
    private(set) var cutShort = false

    init(tree: Tree, characters: Int, elements: Int) {
        (self.tree, self.characters, self.elements) = (tree, characters, elements)
    }

    mutating func source(in web: Tree.Element) -> FrontContext.Source? {
        survey(web, parent: nil, depth: 0)
        if refusal == nil, tree.timeUp { refusal = .notWhole }
        guard refusal == nil else { return nil }
        markText()
        guard let box = singleBox() else { return refuse(.noBox) }
        let parts = partsBefore(box)
        let boxFrame = tree.frame(of: nodes[box].element)
        guard !parts.isEmpty, standInOneColumn(parts, of: boxFrame), parts.map(listsHoldingText).reduce(0, +) < 2 else {
            return refuse(.noPane)
        }
        guard let lines = newest(in: parts, boxFrame: boxFrame), !lines.isEmpty else { return nil }
        let text = String(lines.reversed().joined(separator: "\n").suffix(characters))
        return .conversation(name: nil, messages: text.components(separatedBy: "\n"), rows: false)
    }

    private mutating func refuse(_ reason: ConversationWebAreaRefusal) -> FrontContext.Source? {
        refusal = reason
        return nil
    }

    private mutating func attribute(_ element: Tree.Element, _ name: String) -> String?? {
        guard case let .told(value) = tree.answer(element, name) else {
            cutShort = true
            refusal = .notWhole
            return nil
        }
        return .some(value)
    }

    private mutating func survey(_ element: Tree.Element, parent: Int?, depth: Int) {
        guard refusal == nil else { return }
        guard nodes.count < elements, !tree.timeUp else {
            refusal = .notWhole
            return
        }
        guard let role = attribute(element, kAXRoleAttribute) else { return }
        let skipped = role.map(webAreaSkippedRoles.contains) == true
        let readsSubrole = !skipped || role == kAXTextAreaRole as String
        let subrole = readsSubrole ? attribute(element, kAXSubroleAttribute) : .some(nil)
        guard let subrole else { return }
        let secure = subrole == kAXSecureTextFieldSubrole as String
        let index = nodes.count
        nodes.append(Node(element: element, parent: parent, role: role))
        if let parent { nodes[parent].children.append(index) }
        if skipped {
            nodes[index].isBox = role == kAXTextAreaRole as String && !secure
            return
        }
        if subrole.map(conversationBesideSubroles.contains) == true {
            refusal = .paneBeside
            return
        }
        guard !nodes[index].isText else { return }
        surveyChildren(of: element, index: index, depth: depth)
    }

    private mutating func surveyChildren(of element: Tree.Element, index: Int, depth: Int) {
        guard case let .told(children) = tree.answer(childrenOf: element) else {
            cutShort = true
            refusal = .notWhole
            return
        }
        guard depth < Self.depthLimit || children.isEmpty else {
            refusal = .notWhole
            return
        }
        for child in children { survey(child, parent: index, depth: depth + 1) }
    }

    private mutating func markText() {
        for index in nodes.indices.reversed() {
            if nodes[index].isText { nodes[index].holdsText = true }
            if nodes[index].holdsText, let parent = nodes[index].parent { nodes[parent].holdsText = true }
        }
    }

    private func singleBox() -> Int? {
        let boxes = nodes.indices.filter { nodes[$0].isBox }
        return boxes.count == 1 ? boxes[0] : nil
    }

    private func partsBefore(_ box: Int) -> [Int] {
        var branch = box
        while let parent = nodes[branch].parent {
            guard let at = nodes[parent].children.firstIndex(of: branch) else { return [] }
            let parts = nodes[parent].children[..<at].filter { nodes[$0].holdsText }
            if !parts.isEmpty { return Array(parts) }
            branch = parent
        }
        return []
    }

    private func standInOneColumn(_ parts: [Int], of boxFrame: CGRect?) -> Bool {
        guard parts.count > 1 else { return true }
        guard let boxFrame else { return false }
        return parts.allSatisfy { part in tree.frame(of: nodes[part].element).map { Self.overlaps($0, boxFrame) } == true }
    }

    private func listsHoldingText(in index: Int) -> Int {
        let node = nodes[index]
        if node.holdsText, node.role.map(webAreaListRoles.contains) == true { return 1 }
        return node.children.reduce(0) { $0 + listsHoldingText(in: $1) }
    }

    private func texts(in index: Int) -> [Int] {
        nodes[index].isText ? [index] : nodes[index].children.flatMap(texts)
    }

    private mutating func newest(in parts: [Int], boxFrame: CGRect?) -> [String]? {
        var lines: [String] = [], count = 0
        for index in parts.flatMap(texts).reversed() {
            guard count < characters else { break }
            let element = nodes[index].element
            guard let text = tree.string(element, kAXValueAttribute) else { continue }
            guard Self.stands(in: boxFrame, tree.frame(of: element)) else {
                refusal = .textBeside
                return nil
            }
            lines.append(text)
            count += text.count
        }
        return lines
    }

    private static func stands(in box: CGRect?, _ frame: CGRect?) -> Bool {
        switch (box, frame) {
        case let (box?, frame?): return overlaps(frame, box)
        case (nil, nil): return true
        default: return false
        }
    }

    private static func overlaps(_ frame: CGRect, _ box: CGRect) -> Bool {
        frame.minX < box.maxX && frame.maxX > box.minX
    }

    private static var depthLimit: Int { 40 }
}

private let webAreaListRoles: Set<String> = [kAXListRole, kAXTableRole, kAXOutlineRole, kAXGridRole]

private let webAreaSkippedRoles: Set<String> = [
    kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, kAXToolbarRole, kAXMenuBarRole, kAXMenuRole, kAXTabGroupRole,
    "AXSecureTextField",
]
