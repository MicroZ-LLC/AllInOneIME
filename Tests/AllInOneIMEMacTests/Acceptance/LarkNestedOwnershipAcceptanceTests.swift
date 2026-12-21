import ApplicationServices
import CoreGraphics
import Testing

struct LarkNestedOwnershipAcceptanceTests {
    typealias Lists = LarkCompetingListsAcceptanceTests

    static let draftLike = "Typed here: a draft-like text"
    static let preview = "Preview inside the list: Gus sent the file"

    @Test(arguments: Lists.competitors.map(\.0))
    func anEmptyListNextToAnotherCandidateIsNotALoneListAndNothingIsTaken(name: String) throws {
        let (_, extra, text) = try #require(Lists.competitors.first { $0.0 == name })
        var parts = LarkParts()
        parts.besideList = extra
        LarkPane.expectNothing(LarkPane.outcome(parts), "control: the list holds messages and \(name) is beside it", because: LarkReason.moreThanOneList)
        parts.lines = []
        let outcome = LarkPane.outcome(parts)
        #expect(!outcome.lines.contains { $0.contains(text) }, "\(name) became the conversation: \(outcome.lines)")
        LarkPane.expectNothing(outcome, "an empty list beside \(name)", because: LarkReason.noList)
    }

    @Test func anElementThatIsNotInItsParentsChildrenMeansThePageChangedAndNothingIsTaken() throws {
        let dialog = [LarkConversation.group(at: 0, subrole: "AXApplicationDialog", frame: LarkReal.header),
                      LarkConversation.text("Dialog: Forward to Gus?", at: 1, frame: LarkReal.header)]
        var parts = LarkParts()
        parts.besidePage = dialog
        var body = LarkConversation.page(at: 11, parts)
        body.append(LarkNode(depth: 11, role: "AXWebArea", frame: LarkReal.web))
        let tree = LarkTree(LarkConversation.window(around: body))
        let inner = try #require(tree.nodes.indices.last { tree.nodes[$0].role == "AXWebArea" && tree.nodes[$0].depth == 11 })
        let page = try #require(tree.ancestors(of: tree.focused).dropFirst(4).first)
        let control = LarkPane.outcome(LarkWatchedTree(base: tree), focused: tree.focused)
        LarkPane.expectNothing(control, "control: a consistent tree with a dialog under the page", because: LarkReason.dialog)
        let watched = LarkWatchedTree(base: tree, reparent: [page: inner])
        LarkPane.expectNothing(LarkPane.outcome(watched, focused: tree.focused), "the chain goes through an inner page that doesn't list it",
                               because: LarkReason.changed)
    }

    static func inside(_ role: String) -> LarkParts {
        let frame = LarkReal.row(5)
        var parts = LarkParts.bare()
        parts.inList = [LarkNode(depth: 0, role: role, frame: frame), LarkConversation.text(draftLike, at: 1, frame: frame)]
        return parts
    }

    @Test func anElementWhoseRoleIsNotToldIsNeverWalkedThrough() {
        let control = LarkPane.outcome(Self.inside("AXGroup"))
        #expect(control.lines == LarkConversation.transcript + [Self.draftLike], "control: a group holding a text gave \(control.lines)")
        let outcome = LarkPane.outcome(Self.inside(""))
        #expect(!outcome.lines.contains(Self.draftLike), "the text under an element with no role was taken: \(outcome.lines)")
        LarkPane.expectNothing(outcome, "an element with no role in the list", because: LarkReason.unanswered)
    }

    @Test func anAncestorOfTheComposerWhoseRoleIsNotToldTakesNothing() {
        var nodes = LarkConversation.window(.bare())
        let tree = LarkTree(nodes)
        LarkPane.expectTranscript(LarkPane.outcome(tree, focused: tree.focused), "control: every ancestor has its role")
        let box = tree.parents[tree.focused] ?? 0
        nodes[tree.parents[box] ?? 0].role = ""
        let broken = LarkTree(nodes)
        LarkPane.expectNothing(LarkPane.outcome(broken, focused: broken.focused), "the composer's toolbar has no role", because: LarkReason.unanswered)
    }

    @Test func aMessageWhoseValueIsPresentButEmptyMeansNoTextYetAndWhitespaceIsSkipped() {
        var parts = LarkParts.bare()
        parts.lines = LarkReal.lines(["First line", LarkConversation.presentEmpty, "Third line", "Fourth line"], from: 0)
        LarkPane.expectNothing(LarkPane.outcome(parts), "a zero-length value", because: LarkReason.noText)
        parts.lines = LarkReal.lines(["First line", "   ", "Third line", "Fourth line"], from: 0)
        #expect(LarkPane.outcome(parts).lines == ["First line", "Third line", "Fourth line"], "whitespace is no longer skipped")
    }

    @Test func aMainLandmarkInsideTheListIsNotPartOfItAndTheMessagesAreTaken() {
        let frame = LarkReal.row(5)
        func parts(_ subrole: String) -> LarkParts {
            var parts = LarkParts.bare()
            parts.inList = [LarkConversation.group(at: 0, subrole: subrole, frame: frame), LarkConversation.text(Self.preview, at: 1, frame: frame)]
            return parts
        }
        #expect(LarkPane.outcome(parts("")).lines == LarkConversation.transcript + [Self.preview], "control: a plain group in the list")
        let outcome = LarkPane.outcome(parts("AXLandmarkMain"))
        #expect(!outcome.lines.contains(Self.preview), "the preview inside a main landmark in the list was taken: \(outcome.lines)")
        LarkPane.expectTranscript(outcome, "a main landmark in the list")
    }

    @Test func aToolbarButtonWithoutAFrameInsideTheComposerAreaDoesNotStopTheRead() {
        var parts = LarkParts()
        parts.besideBox = [LarkNode(depth: 0, role: kAXButtonRole as String)]
        LarkPane.expectTranscript(LarkPane.outcome(parts), "an unframed button in L2")
    }
}
