import AllInOneIMECore
import ApplicationServices
import CoreGraphics
import Foundation

public protocol FocusTellingTree: AccessibilityTree {
    func answer(focusOf element: Element) -> AccessibilityAnswer<Bool>
}

public struct ConversationWebArea<Tree: FocusTellingTree> {
    struct Text {
        let element: Tree.Element
        let frame: CGRect
    }

    struct Link {
        let element: Tree.Element
        let children: [Tree.Element]
    }

    struct List {
        var root: Tree.Element
        var frame: CGRect
        var parent: Tree.Element?
        var parentChildren: [Tree.Element] = []
        var rootChildren: [Tree.Element] = []
        var siblings: [(element: Tree.Element, frame: CGRect)] = []
        var span: ClosedRange<CGFloat>
        var texts: [Text] = []
        var visited = 0
    }

    let tree: Tree
    let characters: Int, elements: Int
    public private(set) var refusal: ConversationWebAreaRefusal?
    public private(set) var cutShort = false
    public private(set) var web: Tree.Element?
    public private(set) var messageNodes = 0
    public private(set) var snapshot: ConversationListSnapshot<Tree.Element>?
    private var newestRead: (element: Tree.Element, value: String)?
    private var contributors: [Tree.Element] = []

    public init(tree: Tree, characters: Int, elements: Int) {
        (self.tree, self.characters, self.elements) = (tree, characters, elements)
    }

    public mutating func source(composer: Tree.Element) -> FrontContext.Source? {
        guard !tree.timeUp else { return stop(.notWhole) }
        guard allows(composer), let chain = ancestors(of: composer), let page = chain.last?.element else { return nil }
        web = page
        guard standsFree(page), surveyed(page, chain: chain), let list = list(above: composer, chain: chain) else { return nil }
        guard let lines = newest(in: list.texts), holdsFocus(composer) else { return nil }
        guard !tree.timeUp else { return stop(.notWhole) }
        messageNodes = list.visited
        if let parent = list.parent, let newest = newestRead {
            snapshot = ConversationListSnapshot(list: list.root, parent: parent, parentChildren: list.parentChildren,
                                                listChildren: list.rootChildren, frame: list.frame,
                                                newest: newest.element, newestValue: newest.value,
                                                texts: Self.onScreen(list.texts).map(\.element), contributors: contributors.reversed(), siblings: list.siblings)
        }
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
        guard let role = roleOf(composer), let subrole = read(composer, kAXSubroleAttribute) else { return false }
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

    mutating func roleOf(_ element: Tree.Element) -> String? {
        guard let role = read(element, kAXRoleAttribute) else { return nil }
        guard let role, !role.isEmpty else { return unanswered() }
        return role
    }

    private mutating func ancestors(of composer: Tree.Element) -> [Link]? {
        var chain: [Link] = []
        var current = composer
        for _ in 0..<Self.levels {
            guard !tree.timeUp else { return stop(.notWhole) }
            guard let parent = tree.parent(of: current), let role = roleOf(parent) else { break }
            if role != webAreaRole {
                if ConversationComposerRules.refuses(role: role, subrole: nil) { return stop(.leftOut) }
                guard let subrole = read(parent, kAXSubroleAttribute) else { return nil }
                if ConversationComposerRules.refuses(role: role, subrole: subrole) { return stop(.leftOut) }
            }
            guard let kids = children(of: parent) else { return nil }
            guard kids.contains(where: { tree.same($0, current) }) else { return stop(.changed) }
            chain.append(Link(element: parent, children: kids))
            if role == webAreaRole { return chain }
            current = parent
        }
        return refusal == nil ? stop(.notInPage) : nil
    }

    public mutating func covered(_ page: Tree.Element) -> Bool? {
        if standsFree(page) { return false }
        return refusal == .leftOut || refusal == .dialog ? true : nil
    }

    private mutating func standsFree(_ page: Tree.Element) -> Bool {
        guard let own = read(page, kAXSubroleAttribute) else { return false }
        if ConversationComposerRules.refusesPage(role: webAreaRole, subrole: own) { return halt(.leftOut) }
        var current = page
        for _ in 0..<Self.levels {
            guard !tree.timeUp else { return halt(.notWhole) }
            guard let parent = tree.parent(of: current) else {
                cutShort = true
                return halt(.unanswered)
            }
            guard let role = roleOf(parent) else { return false }
            if role == kAXWindowRole as String { return true }
            guard let subrole = read(parent, kAXSubroleAttribute) else { return false }
            if ConversationComposerRules.refusesPage(role: role, subrole: subrole) { return halt(.leftOut) }
            if role == webAreaRole, !surveyed(parent, chain: []) { return false }
            current = parent
        }
        return halt(.notWhole)
    }

    public mutating func dialog(in page: Tree.Element) -> Bool? {
        if surveyed(page, chain: []) { return false }
        return refusal == .dialog ? true : nil
    }

    private mutating func surveyed(_ page: Tree.Element, chain: [Link]) -> Bool {
        var seen = 0
        return survey(page, depth: 0, seen: &seen, chain: chain)
    }

    private mutating func survey(_ element: Tree.Element, depth: Int, seen: inout Int, chain: [Link]) -> Bool {
        guard seen < elements, !tree.timeUp else { return halt(.notWhole) }
        seen += 1
        guard let role = roleOf(element), let subrole = read(element, kAXSubroleAttribute) else { return false }
        if [role, subrole ?? ""].contains(where: ConversationComposerRules.marksDialog) { return halt(.dialog) }
        if role == kAXStaticTextRole as String { return true }
        guard let kids = chain.first(where: { tree.same($0.element, element) })?.children ?? children(of: element) else { return false }
        guard depth < Self.depthLimit || kids.isEmpty else { return halt(.notWhole) }
        for child in kids where !survey(child, depth: depth + 1, seen: &seen, chain: chain) { return false }
        return true
    }

    private mutating func newest(in texts: [Text]) -> [String]? {
        var lines: [String] = [], count = 0
        for text in Self.onScreen(texts).reversed() {
            guard count < characters else { break }
            switch tree.answer(text.element, kAXValueAttribute) {
            case let .told(value):
                guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return stop(.noText) }
                if newestRead == nil { newestRead = (text.element, value) }
                lines.append(value)
                contributors.append(text.element)
                count += value.count
            case .unanswered: return unanswered()
            case .timeUp: return stop(.notWhole)
            }
        }
        return lines.isEmpty ? stop(.noText) : lines.reversed()
    }

    static func onScreen(_ texts: [Text]) -> [Text] {
        texts.enumerated().sorted { left, right in
            let (one, other) = (left.element.frame, right.element.frame)
            if one.minY != other.minY { return one.minY < other.minY }
            return one.minX != other.minX ? one.minX < other.minX : left.offset < right.offset
        }.map(\.element)
    }

    static var levels: Int { 48 }
    static var depthLimit: Int { 40 }
}
