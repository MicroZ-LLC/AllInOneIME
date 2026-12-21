import AllInOneIMECore
import ApplicationServices
import CoreGraphics
import Foundation

public let webAreaRole = "AXWebArea"

public enum ConversationWebAreaRefusal: String, Sendable {
    case paneBeside = "a pane beside the chat in the page"
    case notWhole = "the page could not be checked whole"
    case boxes = "more than one message box in the page"
    case framesUnknown = "the page did not tell where its text is on screen"
    case noBox = "no message box yet"
    case noMessages = "no messages yet"

    public var isIncomplete: Bool { self == .noBox || self == .noMessages }
}

struct ConversationWebArea<Tree: AccessibilityTree> {
    private struct Placed {
        let element: Tree.Element
        let frame: CGRect?
        var leftOut = false
    }

    let tree: Tree
    let characters: Int, elements: Int
    private var visited = 0
    private var texts: [Placed] = []
    private var boxes: [Placed] = []
    private(set) var refusal: ConversationWebAreaRefusal?
    private(set) var cutShort = false

    init(tree: Tree, characters: Int, elements: Int) {
        (self.tree, self.characters, self.elements) = (tree, characters, elements)
    }

    mutating func source(in web: Tree.Element) -> FrontContext.Source? {
        survey(web, depth: 0, leftOut: false)
        if refusal == nil, tree.timeUp { refusal = .notWhole }
        guard refusal == nil else { return nil }
        guard let box = singleBox() else { return refuse(boxes.isEmpty ? .noBox : .boxes) }
        guard let boxFrame = box.frame, !boxFrame.isEmptyArea, !texts.contains(where: { $0.frame == nil }) else {
            return refuse(tree.timeUp ? .notWhole : .framesUnknown)
        }
        let above = texts.filter { !$0.leftOut && Self.stands(above: boxFrame, $0.frame) }
        let lines = newest(in: above)
        guard refusal == nil else { return nil }
        guard !lines.isEmpty else { return refuse(.noMessages) }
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

    private mutating func survey(_ element: Tree.Element, depth: Int, leftOut: Bool) {
        guard refusal == nil else { return }
        guard visited < elements, !tree.timeUp else {
            refusal = .notWhole
            return
        }
        guard let role = attribute(element, kAXRoleAttribute) else { return }
        let skipped = role.map(webAreaSkippedRoles.contains) == true
        let readsSubrole = !skipped || role == kAXTextAreaRole as String
        let subrole = readsSubrole ? attribute(element, kAXSubroleAttribute) : .some(nil)
        guard let subrole else { return }
        visited += 1
        if skipped {
            if role == kAXTextAreaRole as String, subrole != kAXSecureTextFieldSubrole as String {
                boxes.append(Placed(element: element, frame: tree.frame(of: element)))
            }
            return
        }
        if subrole.map(webAreaRefusedSubroles.contains) == true {
            refusal = .paneBeside
            return
        }
        if role == kAXStaticTextRole as String {
            texts.append(Placed(element: element, frame: tree.frame(of: element), leftOut: leftOut))
            return
        }
        surveyChildren(of: element, depth: depth, leftOut: leftOut || subrole.map(webAreaLeftOutSubroles.contains) == true)
    }

    private mutating func surveyChildren(of element: Tree.Element, depth: Int, leftOut: Bool) {
        guard case let .told(children) = tree.answer(childrenOf: element) else {
            cutShort = true
            refusal = .notWhole
            return
        }
        guard depth < Self.depthLimit || children.isEmpty else {
            refusal = .notWhole
            return
        }
        for child in children { survey(child, depth: depth + 1, leftOut: leftOut) }
    }

    private func singleBox() -> Placed? { boxes.count == 1 ? boxes[0] : nil }

    private mutating func newest(in candidates: [Placed]) -> [String] {
        var lines: [String] = [], count = 0
        for text in candidates.reversed() {
            guard count < characters else { break }
            guard let value = tree.string(text.element, kAXValueAttribute), !value.isEmpty else { continue }
            lines.append(value)
            count += value.count
        }
        if tree.timeUp { refusal = .notWhole }
        return lines
    }

    private static func stands(above box: CGRect, _ frame: CGRect?) -> Bool {
        guard let frame, !frame.isEmptyArea else { return false }
        return frame.maxY <= box.minY && frame.minX < box.maxX && frame.maxX > box.minX
    }

    private static var depthLimit: Int { 40 }
}

private let webAreaSkippedRoles: Set<String> = [
    kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, kAXToolbarRole, kAXMenuBarRole, kAXMenuRole, kAXTabGroupRole,
    "AXSecureTextField",
]

private let webAreaRefusedSubroles = conversationBesideSubroles.union(["AXApplicationAlertDialog"])

private let webAreaLeftOutSubroles: Set<String> = [
    "AXApplicationAlert", "AXApplicationStatus", "AXUserInterfaceTooltip", "AXLandmarkBanner", "AXLandmarkSearch",
]

private extension CGRect {
    var isEmptyArea: Bool { width <= 0 || height <= 0 }
}
