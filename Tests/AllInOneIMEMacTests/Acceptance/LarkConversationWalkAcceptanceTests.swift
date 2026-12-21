import AllInOneIMEMac
import Testing

struct LarkConversationWalkAcceptanceTests {
    static func shuffled() -> LarkParts {
        var parts = LarkParts()
        parts.lines = [4, 0, 5, 2, 1, 3].map { parts.lines[$0] }
        return parts
    }

    static func nodeIndexes(_ tree: LarkTree, of texts: [String]) -> Set<Int> {
        Set(texts.compactMap { tree.index(of: $0) })
    }

    @Test func premiseTheFixtureIsLarksMeasuredShape() {
        let tree = LarkTree()
        let composer = tree.focused
        #expect(tree.nodes[composer].role == "AXTextArea" && tree.nodes[composer].axFocused, "premise: the focus is not the focused composer")
        #expect(tree.nodes.filter { $0.role == "AXTextArea" }.count == 1, "premise: not exactly one text area")
        #expect(tree.nodes.filter { $0.role == "AXWebArea" }.count == 2, "premise: the window doesn't hold two web areas")
        let roles = tree.ancestors(of: composer).map { tree.nodes[$0].role }
        #expect(Array(roles.prefix(6)) == Array(repeating: "AXGroup", count: 5) + ["AXWebArea"], "premise: the ancestors are \(roles)")
        #expect(tree.nodes[tree.parents[tree.parents[composer] ?? 0] ?? 0].frame == LarkReal.toolbar, "premise: L2 is not the composer toolbar")
    }

    @Test func theMessagesComeInScreenOrderAllOfThemScrolledOutOnesIncluded() {
        let control = LarkPane.outcome(LarkParts())
        LarkPane.expectTranscript(control, "control: the tree in screen order")
        let outcome = LarkPane.outcome(Self.shuffled())
        #expect(outcome.lines == LarkConversation.transcript, "the tree in another order gave \(outcome.lines), not screen order with every message")
        #expect(outcome.refusal == nil, "the refusal was \(outcome.refusal ?? "")")
    }

    @Test func theHeaderTheHintTheSidebarTheOtherWebAreaTheDraftAndTheSecureValueAreNeverTaken() {
        let outcome = LarkPane.outcome(LarkParts())
        #expect(outcome.lines.first == LarkConversation.earlier[0], "premise: no message was read at all: \(outcome.lines)")
        for outside in LarkConversation.outside {
            #expect(!outcome.lines.contains { $0.contains(outside) }, "text outside the message list was taken: \(outside)")
        }
        #expect(outcome.lines == LarkConversation.transcript, "the read gave \(outcome.lines)")
    }

    @Test func nothingOutsideTheMessageListIsEvenRead() {
        let tree = LarkTree()
        let watched = LarkWatchedTree(base: tree)
        let outcome = LarkPane.outcome(watched, focused: watched.focused)
        #expect(outcome.lines == LarkConversation.transcript, "premise: the read gave \(outcome.lines)")
        let allowed = Self.nodeIndexes(tree, of: LarkConversation.transcript)
        let stray = Set(watched.calls.valueReads).subtracting(allowed).map { tree.nodes[$0].value }
        #expect(stray.isEmpty, "values outside the message list were read: \(stray)")
    }

    @Test func aMainLandmarkAroundTheChatColumnIsNotAnotherPane() {
        var parts = LarkParts()
        parts.columnSubrole = "AXLandmarkMain"
        let outcome = LarkPane.outcome(parts)
        LarkPane.expectTranscript(outcome, "the chat column marked as the main landmark")
    }

    @Test func theMessageListMarkedAsALogIsStillTheList() {
        var parts = LarkParts()
        parts.listSubrole = "AXApplicationLog"
        LarkPane.expectTranscript(LarkPane.outcome(parts), "the list itself marked as a log")
    }
}
