import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

struct FrontWindowWalkUnansweredPartTests {
    static func tree(_ children: String) throws -> FixtureTree {
        var tree = FixtureTree("AXWindow (0,0,800,600)\n" + children)
        tree.set(kAXValueAttribute, of: try #require(tree.first(role: kAXTextAreaRole)), to: "")
        return tree
    }

    static let fieldFirst = """
      AXTextArea (0,0,800,100)
      AXGroup (0,200,800,100)
        AXStaticText (0,200,800,20) val=T12|nl=0
    """

    static let fieldLast = """
      AXGroup (0,200,800,100)
        AXStaticText (0,200,800,20) val=T12|nl=0
      AXTextArea (0,0,800,100)
    """

    @Test(arguments: [fieldFirst, fieldLast])
    func aChildrenRequestLeftUnansweredIsNotKnownToBeEmpty(children: String) throws {
        var tree = try Self.tree(children)
        tree.leaveUnanswered(kAXChildrenAttribute, of: try #require(tree.first(role: kAXGroupRole)))
        var walk = FrontWindowWalk(tree: tree, elements: 6000)
        _ = walk.read(0, title: "Untitled")
        #expect(!walk.holdsNoText)
    }

    @Test(arguments: [fieldFirst, fieldLast])
    func aChildrenRequestThatRanOutOfTimeIsNotKnownToBeEmpty(children: String) throws {
        let tree = try Self.tree(children)
        let group = try #require(tree.first(role: kAXGroupRole))
        var walk = FrontWindowWalk(tree: LateChildrenTree(tree: tree, late: group), elements: 6000)
        _ = walk.read(0, title: "Untitled")
        #expect(!walk.holdsNoText)
    }

    @Test func everyRequestAnsweredWithElementsWithoutChildrenHoldsNoText() throws {
        let tree = try Self.tree("""
          AXTextArea (0,0,800,100)
          AXGroup (0,200,800,100)
            AXGroup (0,200,800,20)
        """)
        var walk = FrontWindowWalk(tree: tree, elements: 6000)
        _ = walk.read(0, title: "Untitled")
        #expect(walk.holdsNoText)
    }

    @Test(arguments: [false, true])
    func textReadElsewhereStaysWhenAPartDidNotAnswer(timeUp: Bool) throws {
        var tree = FixtureTree("""
        AXWindow (0,0,800,600)
          AXStaticText (0,60,800,20) val=T12|nl=0
          AXGroup (0,200,800,100)
          AXStaticText (0,400,800,20) val=T12|nl=0
        """)
        let group = try #require(tree.first(role: kAXGroupRole))
        if !timeUp { tree.leaveUnanswered(kAXChildrenAttribute, of: group) }
        var walk = FrontWindowWalk(tree: LateChildrenTree(tree: tree, late: timeUp ? group : -1), elements: 6000)
        let source = walk.read(0, title: "Untitled")
        guard case let .window(_, lines) = source else {
            Issue.record("\(source)")
            return
        }
        let read = lines.map { "\($0)" }.joined(separator: "\n")
        #expect(read.contains("v2") && read.contains("v4"), "\(read)")
        #expect(!walk.holdsNoText)
    }
}

private struct LateChildrenTree: AccessibilityTree {
    let tree: FixtureTree
    let late: Int

    var timeUp: Bool { false }
    func string(_ element: Int, _ name: String) -> String? { tree.string(element, name) }
    func answer(_ element: Int, _ name: String) -> AccessibilityAnswer<String?> { tree.answer(element, name) }
    func answer(childrenOf element: Int) -> AccessibilityAnswer<[Int]> {
        element == late ? .timeUp : tree.answer(childrenOf: element)
    }
    func answer(focusOf element: Int) -> AccessibilityAnswer<Bool> { tree.answer(focusOf: element) }
    func strings(_ element: Int, _ names: [String]) -> [String: String] { tree.strings(element, names) }
    func parent(of element: Int) -> Int? { tree.parent(of: element) }
    func children(of element: Int) -> [Int] { element == late ? [] : tree.children(of: element) }
    func frame(of element: Int) -> CGRect? { tree.frame(of: element) }
    func visibleText(of element: Int) -> String? { tree.visibleText(of: element) }
    func selectsText(_ element: Int) -> Bool { tree.selectsText(element) }
    func same(_ element: Int, _ other: Int) -> Bool { tree.same(element, other) }
}
