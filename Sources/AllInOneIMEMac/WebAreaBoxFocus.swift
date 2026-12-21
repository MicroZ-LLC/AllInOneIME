enum WebAreaBoxFocusResult {
    case held, notHeld, unanswered, notWhole
}

struct WebAreaBoxFocus<Tree: AccessibilityTree> {
    let tree: Tree
    let elements: Int
    private var visited = 0

    init(tree: Tree, elements: Int) {
        (self.tree, self.elements) = (tree, elements)
    }

    mutating func check(_ box: Tree.Element) -> WebAreaBoxFocusResult { walk(box, depth: 0) }

    private mutating func walk(_ element: Tree.Element, depth: Int) -> WebAreaBoxFocusResult {
        guard visited < elements, !tree.timeUp else { return .notWhole }
        visited += 1
        switch tree.answer(focusOf: element) {
        case .told(true): return .held
        case .told(false): break
        case .unanswered: return .unanswered
        case .timeUp: return .notWhole
        }
        let children: [Tree.Element]
        switch tree.answer(childrenOf: element) {
        case let .told(told): children = told
        case .unanswered: return .unanswered
        case .timeUp: return .notWhole
        }
        guard depth < Self.depthLimit || children.isEmpty else { return .notWhole }
        for child in children {
            let result = walk(child, depth: depth + 1)
            if result != .notHeld { return result }
        }
        return .notHeld
    }

    private static var depthLimit: Int { 40 }
}
