import ApplicationServices
import Foundation

public struct ChosenTabs<Tree: AccessibilityTree> {
    private static var levels: Int { 60 }
    private static var depth: Int { 7 }
    private static var tab: String { "AXTabButton" }

    private let tree: Tree
    private let isChosen: (Tree.Element) -> Bool
    private var elementsLeft: Int

    public init(in tree: Tree, elements: Int = 1200, isChosen: @escaping (Tree.Element) -> Bool) {
        self.tree = tree
        self.isChosen = isChosen
        elementsLeft = elements
    }

    public mutating func outermostFirst(around field: Tree.Element) -> [Tree.Element] {
        var found: [Tree.Element] = [], inside = field, foundInPage = false
        for _ in 0..<Self.levels {
            guard !tree.timeUp, elementsLeft > 0, let parent = tree.parent(of: inside) else { break }
            let role = tree.string(parent, kAXRoleAttribute)
            if !foundInPage {
                let tabs = chosen(beside: inside, in: parent)
                found = tabs + found
                foundInPage = !tabs.isEmpty
            }
            if role == webAreaRole { foundInPage = false }
            if role == kAXWindowRole { break }
            inside = parent
        }
        return found
    }

    private mutating func chosen(beside element: Tree.Element, in parent: Tree.Element) -> [Tree.Element] {
        var tabs: [Tree.Element] = []
        for child in tree.children(of: parent) where !tree.same(child, element) { tabs += chosen(under: child, depth: 0) }
        return tabs
    }

    private mutating func chosen(under element: Tree.Element, depth: Int) -> [Tree.Element] {
        guard depth < Self.depth, elementsLeft > 0, !tree.timeUp else { return [] }
        elementsLeft -= 1
        let told = tree.strings(element, [kAXRoleAttribute, kAXSubroleAttribute])
        if told[kAXSubroleAttribute] == Self.tab { return isChosen(element) ? [element] : [] }
        if told[kAXRoleAttribute] == webAreaRole { return [] }
        var tabs: [Tree.Element] = []
        for child in tree.children(of: element) { tabs += chosen(under: child, depth: depth + 1) }
        return tabs
    }
}
