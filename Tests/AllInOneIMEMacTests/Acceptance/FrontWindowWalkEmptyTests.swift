import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

struct FrontWindowWalkEmptyTests {
    static func window(_ children: String) -> FixtureTree {
        FixtureTree("AXWindow (0,0,800,600)\n" + children)
    }

    static func holdsNoText(_ tree: FixtureTree, elements: Int = 6000) -> Bool {
        var walk = FrontWindowWalk(tree: tree, elements: elements)
        _ = walk.read(0, title: "Untitled")
        return walk.holdsNoText
    }

    static func emptied(_ tree: FixtureTree, role: String) throws -> FixtureTree {
        var tree = tree
        tree.set(kAXValueAttribute, of: try #require(tree.first(role: role)), to: "")
        return tree
    }

    @Test(arguments: [kAXTextAreaRole, kAXTextFieldRole])
    func aTextFieldThatToldAnEmptyValueHoldsNoText(role: String) throws {
        let tree = Self.window("""
          AXScrollArea (0,0,800,600)
            \(role) (0,0,800,100)
        """)
        #expect(Self.holdsNoText(try Self.emptied(tree, role: role)))
    }

    @Test(arguments: ["", "  AXGroup (0,0,800,600)\n    AXGroup (0,0,800,100)"])
    func noElementsOrOnlyGroupsIsNotKnownToBeEmpty(children: String) {
        #expect(!Self.holdsNoText(Self.window(children)))
    }

    @Test func textFoundIsNotEmpty() throws {
        let tree = Self.window("""
          AXTextArea (0,0,800,100)
          AXStaticText (0,200,800,20) val=T12|nl=0
        """)
        #expect(!Self.holdsNoText(try Self.emptied(tree, role: kAXTextAreaRole)))
    }

    @Test func aPasswordFieldIsLeftUnread() throws {
        let tree = Self.window("""
          AXTextArea (0,0,800,100)
          AXTextField/AXSecureTextField (0,200,800,20)
        """)
        #expect(!Self.holdsNoText(try Self.emptied(tree, role: kAXTextAreaRole)))
    }

    @Test func aFieldWhoseValueWasNotToldIsLeftUnread() throws {
        var tree = Self.window("""
          AXTextArea (0,0,800,100)
          AXTextField (0,200,800,20)
        """)
        tree = try Self.emptied(tree, role: kAXTextAreaRole)
        tree.leaveUnanswered(kAXValueAttribute, of: try #require(tree.first(role: kAXTextFieldRole)))
        #expect(!Self.holdsNoText(tree))
    }

    @Test func theElementLimitLeavesTextUnread() throws {
        let tree = Self.window("""
          AXTextArea (0,0,800,100)
          AXGroup (0,200,800,20)
        """)
        #expect(!Self.holdsNoText(try Self.emptied(tree, role: kAXTextAreaRole), elements: 2))
    }

    @Test func timeUpLeavesTextUnread() throws {
        let tree = Self.window("""
          AXTextArea (0,0,800,100)
          AXGroup (0,200,800,20)
        """)
        var walk = FrontWindowWalk(tree: ExpiringTree(tree: try Self.emptied(tree, role: kAXTextAreaRole)), elements: 6000)
        _ = walk.read(0, title: nil)
        #expect(!walk.holdsNoText)
    }
}

private struct ExpiringTree: AccessibilityTree {
    final class Clock { var up = false }

    let tree: FixtureTree
    let clock = Clock()

    var timeUp: Bool { clock.up }
    func string(_ element: Int, _ name: String) -> String? { tree.string(element, name) }
    func answer(_ element: Int, _ name: String) -> AccessibilityAnswer<String?> { tree.answer(element, name) }
    func answer(childrenOf element: Int) -> AccessibilityAnswer<[Int]> { tree.answer(childrenOf: element) }
    func answer(focusOf element: Int) -> AccessibilityAnswer<Bool> { tree.answer(focusOf: element) }
    func strings(_ element: Int, _ names: [String]) -> [String: String] {
        if names.contains(kAXValueAttribute) { clock.up = true }
        return tree.strings(element, names)
    }
    func parent(of element: Int) -> Int? { tree.parent(of: element) }
    func children(of element: Int) -> [Int] { tree.children(of: element) }
    func frame(of element: Int) -> CGRect? { tree.frame(of: element) }
    func visibleText(of element: Int) -> String? {
        clock.up = true
        return tree.visibleText(of: element)
    }
    func selectsText(_ element: Int) -> Bool { tree.selectsText(element) }
    func same(_ element: Int, _ other: Int) -> Bool { tree.same(element, other) }
}
