import Foundation
import Testing

@Suite(.serialized)
struct LarkBlankValueAcceptanceTests {
    @Test func aListOfOneStaleLineAndThreeBlankMessagesMeansNoTextYetAndNothingIsTaken() {
        var parts = LarkParts.bare()
        parts.lines = LarkReal.lines([LarkPages.stale, "   ", " \n ", "\n"], from: 0)
        let outcome = LarkPane.outcome(parts)
        #expect(!outcome.lines.contains(LarkPages.stale), "the stale line was given alone: \(outcome.lines)")
        LarkPane.expectNothing(outcome, "one stale line and three blank messages", because: LarkReason.noText)
    }

    @Test func blankMessagesThatAreFilledInLateNeverLetTheStaleLineBeGiven() throws {
        let pages = LarkPages(LarkPages.staleThenBlank(), LarkPages.answers(LarkPages.pageA))
        let script = ["focus\t0.25\t\(pages.composer(0))"] + pages.fill(0, LarkConversation.messages, at: 2.25)
        let report = try pages.run(script)
        LarkRun.expectNone(report, of: [LarkPages.stale], "the three messages hold only spaces until 2.25 s")
        #expect(report["front"] != "read" || (report["frontText"] ?? "").contains(LarkConversation.messages[3]),
                "the read gave \(report["frontText"] ?? "")")
    }
}
