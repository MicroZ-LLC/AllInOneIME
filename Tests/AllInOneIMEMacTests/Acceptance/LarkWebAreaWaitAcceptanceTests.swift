import Foundation
import Testing

@Suite(.serialized)
struct LarkWebAreaWaitAcceptanceTests {
    typealias Report = LarkRun.Report

    static let pageA = LarkPages.pageA
    static let pageB = LarkConversation.messages
    static let stale = LarkPages.stale

    @Test func aPageThatGaveNothingYetDoesNotStopTheNextOnesRead() throws {
        let pages = LarkPages(LarkPages.noList(), LarkParts.bare())
        let report = try pages.run(["focus\t0.25\t\(pages.composer(0))", "focus\t2.0\t\(pages.composer(1))"])
        LarkRun.expectRead(report, Self.pageB, "composer A had no list, then composer B took the focus")
    }

    @Test func theNextComposersSettlingStartsWhenItGetsTheFocusNotWhenThePreviousOneDid() throws {
        let pages = LarkPages(LarkPages.noList(), LarkPages.staleThenComplete())
        let script = ["focus\t0.25\t\(pages.composer(0))", "focus\t0.9\t\(pages.composer(1))"] + pages.fill(1, Self.pageB, at: 1.45)
        let report = try pages.run(script)
        LarkRun.expectRead(report, Self.pageB, "B took the focus before A had settled")
        LarkRun.expectNone(report, of: [Self.stale], "B took the focus before A had settled")
    }

    @Test func aFocusThatWentAwayStartsTheSettlingAgain() throws {
        let pages = LarkPages(LarkPages.staleThenComplete(), LarkPages.answers(Self.pageA))
        let script = ["focus\t0.25\t\(pages.composer(0))", "blur\t0.55", "focus\t0.95\t\(pages.composer(0))"] + pages.fill(0, Self.pageB, at: 1.5)
        let report = try pages.run(script)
        LarkRun.expectRead(report, Self.pageB, "the focus went away and came back")
        LarkRun.expectNone(report, of: [Self.stale], "the focus went away and came back")
    }

    @Test func aPageWhoseTextWasCollectedWhileTheFocusLeftItIsNotUsed() throws {
        let pages = LarkPages(LarkPages.answers(Self.pageA), LarkPages.answers(Self.pageB))
        let focusing = ["focus\t0.25\t\(pages.composer(0))"]
        let control = try pages.run(focusing)
        LarkRun.expectRead(control, Self.pageA, without: Self.pageB, "control: the focus stays on A")
        let first = try #require(pages.messages(0).last)
        let moving = focusing + ["hook\t\(pages.name(first))\tAXValue\t\(pages.composer(1))"]
        let report = try pages.run(moving)
        LarkRun.expectNone(report, of: Self.pageA, "the focus left A while its values were read")
        LarkRun.expectRead(report, Self.pageB, without: Self.pageA, "the focus moved to B's composer")
    }
}
