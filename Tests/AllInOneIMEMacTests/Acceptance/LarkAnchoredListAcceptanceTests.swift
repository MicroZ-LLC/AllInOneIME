import ApplicationServices
import CoreGraphics
import Foundation
import Testing

@Suite(.serialized)
struct LarkAnchoredListAcceptanceTests {
    typealias Lists = LarkCompetingListsAcceptanceTests

    static let anchored = CGRect(x: 800, y: 351, width: 300, height: 400)
    static let only = "Only: the one message of this chat"

    static func competitor(_ name: String, at frame: CGRect) -> ([LarkNode], String) {
        switch name {
        case "a profile card": return (Lists.profileCard(frame), Lists.card)
        case "a list of search results": return (Lists.searchResults(frame), Lists.result)
        default: return (Lists.secondMain(frame), Lists.preview)
        }
    }

    static func rows(_ texts: [String], from first: Int) -> [LarkNode] {
        LarkReal.lines(texts, from: first).flatMap { [LarkConversation.group(at: 1, frame: $0.frame), LarkConversation.text($0.text, at: 2, frame: $0.frame)] }
    }

    @Test(arguments: Lists.competitors.map(\.0))
    func aLargeContainerFloatingAboveTheBoxIsNeverTheListWhenTheRealListIsAbsent(name: String) throws {
        var control = LarkParts.bare()
        control.besideList = Self.competitor(name, at: LarkReal.competitor).0
        LarkPane.expectNothing(LarkPane.outcome(control), "control: \(name) beside the real list", because: LarkReason.moreThanOneList)
        let (extra, text) = Self.competitor(name, at: LarkReal.competitor)
        var parts = LarkParts.bare()
        parts.list = false
        parts.besideList = extra
        let outcome = LarkPane.outcome(parts)
        #expect(!outcome.lines.contains { $0.contains(text) }, "\(name) floating above the box became the conversation: \(outcome.lines)")
        LarkPane.expectNothing(outcome, "\(name) floating with the list absent", because: LarkReason.noList)
    }

    @Test(arguments: Lists.competitors.map(\.0))
    func aLargeContainerAfterTheBoxInChildOrderIsNeverTheListWhenTheRealListIsAbsent(name: String) throws {
        let (extra, text) = Self.competitor(name, at: Self.anchored)
        var parts = LarkParts.bare()
        parts.list = false
        parts.afterBranch = extra
        let outcome = LarkPane.outcome(parts)
        #expect(!outcome.lines.contains { $0.contains(text) }, "\(name) placed after the box became the conversation: \(outcome.lines)")
        LarkPane.expectNothing(outcome, "\(name) after the box with the list absent", because: LarkReason.noList)
    }

    @Test(arguments: Lists.competitors.map(\.0))
    func aLargeFloatingContainerWithTheListAbsentGivesNothingInTheSubprocessWithinTheBudget(name: String) throws {
        let (extra, text) = Self.competitor(name, at: LarkReal.competitor)
        var parts = LarkParts.bare()
        parts.list = false
        parts.besideList = extra
        let page = LarkSecondReadAcceptanceTests.Single(parts)
        let report = try page.run([page.focusing])
        LarkRun.expectNone(report, of: [text], "\(name) floating above the box, no list")
        #expect(report["front"] != "read", "\(name) floating above the box was read as the conversation: \(report["frontText"] ?? "")")
        #expect(LarkRun.seconds(report) > 4.5, "the read ended after \(LarkRun.seconds(report)) s: it did not wait for the list within the budget")
    }

    @Test func aChatWithOneMessageIsStillRead() {
        var parts = LarkParts.bare()
        parts.lines = LarkReal.lines([Self.only], from: 0)
        LarkPane.expectTranscript(LarkPane.outcome(parts), "a chat of one message", [Self.only])
    }

    @Test func rowsUnderOneWrapperGroupInsideTheListAreStillRead() {
        var parts = LarkParts.bare()
        parts.lines = []
        parts.inList = [LarkConversation.group(at: 0, frame: LarkReal.list)] + Self.rows(LarkConversation.transcript, from: -2)
        LarkPane.expectTranscript(LarkPane.outcome(parts), "rows under a wrapper group")
    }

    @Test func aListWhoseBottomEdgeIsMoreThan48PointsAboveTheBoxIsNotTheListOfTheBox() {
        var near = LarkParts.bare()
        near.listFrame = CGRect(x: 711, y: 151, width: 676, height: 572)
        LarkPane.expectTranscript(LarkPane.outcome(near), "control: the list ends 28 pt above the box")
        var far = LarkParts.bare()
        far.listFrame = CGRect(x: 711, y: 151, width: 676, height: 532)
        let outcome = LarkPane.outcome(far)
        #expect(outcome.lines.isEmpty, "a list ending 68 pt above the box was taken: \(outcome.lines)")
        LarkPane.expectNothing(outcome, "a list ending 68 pt above the box", because: LarkReason.noList)
    }
}
