import ApplicationServices
import CoreGraphics
import Testing

struct LarkCandidateShapeAcceptanceTests {
    typealias Lists = LarkCompetingListsAcceptanceTests

    static let pinned = "Pinned: the lunch menu"

    static let smallParts: [(String, [LarkNode], String)] = [
        ("a profile card", Lists.profileCard(LarkReal.aboveBox), Lists.card),
        ("a list of search results", Lists.searchResults(LarkReal.aboveBox), Lists.result),
        ("a second main landmark", Lists.secondMain(LarkReal.aboveBox), Lists.preview),
    ]

    @Test(arguments: smallParts.map(\.0))
    func aSmallPartAboveTheBoxWithNoListGroupAtAllIsNeverTaken(name: String) throws {
        let (_, extra, text) = try #require(Self.smallParts.first { $0.0 == name })
        var parts = LarkParts()
        parts.list = false
        parts.besideList = extra
        let outcome = LarkPane.outcome(parts)
        #expect(!outcome.lines.contains { $0.contains(text) }, "\(name) became the conversation: \(outcome.lines)")
        LarkPane.expectNothing(outcome, "\(name) and no list group", because: LarkReason.noList)
    }

    @Test func aButtonHoldingOnlyAnImageAboveTheBoxIsNeitherTheListNorACompetitor() {
        var parts = LarkParts()
        let frame = CGRect(x: 890, y: 705, width: 60, height: 30)
        parts.besideList = [LarkNode(depth: 0, role: kAXButtonRole as String, frame: frame), LarkNode(depth: 1, role: "AXImage", frame: frame)]
        LarkPane.expectTranscript(LarkPane.outcome(parts), "a jump-to-latest button above the box")
    }

    @Test func aPinnedBarAboveAListThatFillsMostOfTheRoomIsNotReadAndTheMessagesAre() {
        var parts = LarkParts()
        parts.listFrame = CGRect(x: 711, y: 200, width: 676, height: 551)
        let bar = CGRect(x: 711, y: 151, width: 676, height: 48)
        parts.besideList = [LarkConversation.group(at: 0, frame: bar), LarkConversation.text(Self.pinned, at: 1, frame: bar)]
        let outcome = LarkPane.outcome(parts)
        #expect(!outcome.lines.contains(Self.pinned), "the pinned bar's text was taken: \(outcome.lines)")
        LarkPane.expectTranscript(outcome, "a pinned bar above the list")
    }

    @Test func aTextInputThatIsAnAncestorOfTheComposerMeansTheBoxIsInALeftOutPart() {
        let tree = LarkTree.bare()
        LarkPane.expectTranscript(LarkPane.outcome(tree, focused: tree.focused), "control: every ancestor is a group")
        var nodes = tree.nodes
        let column = tree.ancestors(of: tree.focused)[2]
        nodes[column].role = kAXComboBoxRole as String
        let broken = LarkTree(nodes)
        let outcome = LarkPane.outcome(broken, focused: broken.focused)
        #expect(outcome.lines.isEmpty, "text under an input that is an ancestor of the composer was taken: \(outcome.lines)")
        LarkPane.expectNothing(outcome, "an AXComboBox holding the list and the composer", because: LarkReason.leftOut)
    }

    @Test func anElementInsideTheListWhoseFrameIsNotToldIsNeverGoneIntoAndNothingIsTaken() {
        let frame = LarkReal.row(5)
        func parts(_ group: CGRect?) -> LarkParts {
            var parts = LarkParts.bare()
            parts.inList = [LarkConversation.group(at: 0, frame: group), LarkConversation.text("Inside a group: not told", at: 1, frame: frame)]
            return parts
        }
        #expect(LarkPane.outcome(parts(frame)).lines == LarkConversation.transcript + ["Inside a group: not told"], "control: a framed group")
        let outcome = LarkPane.outcome(parts(nil))
        #expect(!outcome.lines.contains("Inside a group: not told"), "the text under an unframed group was taken: \(outcome.lines)")
        LarkPane.expectNothing(outcome, "a group inside the list without a frame", because: LarkReason.framesUnknown)
    }

    @Test func anAncestorOfTheComposerThatIsAStaticTextMeansTheBoxIsInALeftOutPart() {
        let tree = LarkTree.bare()
        var nodes = tree.nodes
        nodes[tree.ancestors(of: tree.focused)[2]].role = kAXStaticTextRole as String
        let broken = LarkTree(nodes)
        LarkPane.expectNothing(LarkPane.outcome(broken, focused: broken.focused), "a static text holding the list and the composer", because: LarkReason.leftOut)
    }
}
