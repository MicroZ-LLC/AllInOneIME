import AllInOneIMECore
import ApplicationServices
import CoreGraphics
import Foundation

struct ConversationWebArea<Tree: AccessibilityTree> {
    struct Text {
        let element: Tree.Element
        let frame: CGRect
    }

    struct List {
        var root: Tree.Element
        var span: ClosedRange<CGFloat>
        var texts: [Text] = []
        var visited = 0
    }

    let tree: Tree
    let characters: Int, elements: Int
    private(set) var refusal: ConversationWebAreaRefusal?
    private(set) var cutShort = false
    private(set) var web: Tree.Element?
    private(set) var messageNodes = 0
    private(set) var listRoot: Tree.Element?

    init(tree: Tree, characters: Int, elements: Int) {
        (self.tree, self.characters, self.elements) = (tree, characters, elements)
    }

    mutating func source(composer: Tree.Element) -> FrontContext.Source? {
        guard !tree.timeUp else { return stop(.notWhole) }
        guard allows(composer), let chain = ancestors(of: composer), let page = chain.last else { return nil }
        web = page
        guard surveyed(page), let list = list(above: composer, chain: chain) else { return nil }
        guard let lines = newest(in: list.texts), holdsFocus(composer) else { return nil }
        guard !tree.timeUp else { return stop(.notWhole) }
        (messageNodes, listRoot) = (list.visited, list.root)
        let text = String(lines.joined(separator: "\n").suffix(characters))
        return .conversation(name: nil, messages: text.components(separatedBy: "\n"), rows: false)
    }

    mutating func stop<Value>(_ reason: ConversationWebAreaRefusal) -> Value? {
        refusal = tree.timeUp ? .notWhole : reason
        return nil
    }

    mutating func halt(_ reason: ConversationWebAreaRefusal) -> Bool {
        refusal = tree.timeUp ? .notWhole : reason
        return false
    }

    mutating func unanswered<Value>() -> Value? {
        cutShort = true
        return stop(.unanswered)
    }

    mutating func read(_ element: Tree.Element, _ name: String) -> String?? {
        switch tree.answer(element, name) {
        case let .told(value): return .some(value)
        case .unanswered: return unanswered()
        case .timeUp: return stop(.notWhole)
        }
    }

    mutating func children(of element: Tree.Element) -> [Tree.Element]? {
        switch tree.answer(childrenOf: element) {
        case let .told(children): return children
        case .unanswered: return unanswered()
        case .timeUp: return stop(.notWhole)
        }
    }

    mutating func framed(_ element: Tree.Element) -> CGRect? {
        guard let frame = tree.frame(of: element) else { return stop(.framesUnknown) }
        return frame
    }

    private mutating func allows(_ composer: Tree.Element) -> Bool {
        guard let role = read(composer, kAXRoleAttribute), let subrole = read(composer, kAXSubroleAttribute) else { return false }
        guard role == kAXTextAreaRole as String, subrole.map(webAreaLeftOutSubroles.contains) != true else { return halt(.leftOut) }
        return holdsFocus(composer)
    }

    private mutating func holdsFocus(_ composer: Tree.Element) -> Bool {
        switch tree.answer(focusOf: composer) {
        case .told(true): return true
        case .told(false): return halt(.noFocus)
        case .unanswered:
            cutShort = true
            return halt(.unanswered)
        case .timeUp: return halt(.notWhole)
        }
    }

    private mutating func ancestors(of composer: Tree.Element) -> [Tree.Element]? {
        var chain: [Tree.Element] = []
        var current = composer
        for _ in 0..<Self.levels {
            guard !tree.timeUp else { return stop(.notWhole) }
            guard let parent = tree.parent(of: current) else { break }
            chain.append(parent)
            guard let role = read(parent, kAXRoleAttribute) else { return nil }
            if role == webAreaRole { return chain }
            guard let subrole = read(parent, kAXSubroleAttribute) else { return nil }
            if subrole.map(webAreaLeftOutSubroles.contains) == true { return stop(.leftOut) }
            current = parent
        }
        return stop(.notInPage)
    }

    private mutating func surveyed(_ page: Tree.Element) -> Bool {
        var seen = 0
        return survey(page, depth: 0, seen: &seen)
    }

    private mutating func survey(_ element: Tree.Element, depth: Int, seen: inout Int) -> Bool {
        guard seen < elements, !tree.timeUp else { return halt(.notWhole) }
        seen += 1
        guard let role = read(element, kAXRoleAttribute) else { return false }
        guard let subrole = read(element, kAXSubroleAttribute) else { return false }
        if subrole.map(webAreaDialogSubroles.contains) == true { return halt(.dialog) }
        if role.map(webAreaInputRoles.contains) == true || role == kAXStaticTextRole as String { return true }
        guard let kids = children(of: element) else { return false }
        guard depth < Self.depthLimit || kids.isEmpty else { return halt(.notWhole) }
        for child in kids where !survey(child, depth: depth + 1, seen: &seen) { return false }
        return true
    }

    private mutating func newest(in texts: [Text]) -> [String]? {
        var lines: [String] = [], count = 0
        for text in Self.onScreen(texts).reversed() {
            guard count < characters else { break }
            switch tree.answer(text.element, kAXValueAttribute) {
            case let .told(value):
                guard let value else { return stop(.noText) }
                if value.isEmpty { continue }
                lines.append(value)
                count += value.count
            case .unanswered: return unanswered()
            case .timeUp: return stop(.notWhole)
            }
        }
        return lines.isEmpty ? stop(.noText) : lines.reversed()
    }

    private static func onScreen(_ texts: [Text]) -> [Text] {
        texts.enumerated().sorted { left, right in
            let (one, other) = (left.element.frame, right.element.frame)
            if one.minY != other.minY { return one.minY < other.minY }
            return one.minX != other.minX ? one.minX < other.minX : left.offset < right.offset
        }.map(\.element)
    }

    static var levels: Int { 48 }
    static var depthLimit: Int { 40 }
}
