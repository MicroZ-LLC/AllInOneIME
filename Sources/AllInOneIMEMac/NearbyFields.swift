import ApplicationServices
import Foundation

public struct NearbyFields<Tree: AccessibilityTree> {
    private static var levels: Int { 60 }

    private let tree: Tree
    private var elementsLeft: Int

    public init(in tree: Tree, elements: Int = 3000) {
        self.tree = tree
        elementsLeft = elements
    }

    public mutating func first(near start: Tree.Element, where isTheOne: (Tree.Element) -> Bool) -> Tree.Element? {
        if let found = first(under: start, isTheOne) { return found }
        var inside = start
        for _ in 0..<Self.levels {
            guard !tree.timeUp, elementsLeft > 0, let parent = tree.parent(of: inside) else { return nil }
            for child in tree.children(of: parent).reversed() where !tree.same(child, inside) {
                if let found = first(under: child, isTheOne) { return found }
            }
            inside = parent
        }
        return nil
    }

    private mutating func first(under element: Tree.Element, _ isTheOne: (Tree.Element) -> Bool) -> Tree.Element? {
        var waiting = [element]
        while let next = waiting.popLast(), !tree.timeUp, elementsLeft > 0 {
            elementsLeft -= 1
            if tree.string(next, kAXRoleAttribute) == kAXTextAreaRole {
                if isTheOne(next) { return next }
            } else {
                waiting += tree.children(of: next)
            }
        }
        return nil
    }
}
