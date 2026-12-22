import ApplicationServices
import Foundation
import Testing

@Suite(.serialized)
struct LarkSecondReadAcceptanceTests {
    typealias Report = LarkRun.Report

    static let chatB = ["B: one", "B: two", "B: three", "B: four", "B: five", "B: six"]

    struct Single {
        let nodes: [LarkNode]
        let tree: LarkTree
        var composer: String { LarkRun.name(tree.focused) }
        var focusing: String { "focus\t0.25\t\(composer)" }

        init(_ parts: LarkParts = LarkParts.bare()) {
            nodes = LarkConversation.window(parts)
            tree = LarkTree(nodes)
        }

        func index(_ text: String) -> Int { tree.index(of: text) ?? 0 }

        func nth(_ text: String, times: Int, sets: [(String, String, String)]) -> String {
            (["nth", LarkRun.name(index(text)), "AXValue", String(times)] + sets.flatMap { [$0.0, $0.1, $0.2] }).joined(separator: "\t")
        }

        func run(_ script: [String]) throws -> Report { try LarkRun.run(nodes, script: script) }
    }

    @Test func aListReplacedByAnotherChatsRightAfterTheLastValueOfTheSecondReadIsNeverGivenAsTheOldChat() throws {
        var parts = LarkParts.bare()
        let rows = LarkReal.lines(Self.chatB, from: 0)
        parts.besideList = [LarkConversation.group(at: 0, frame: LarkReal.list)]
            + rows.flatMap { [LarkConversation.group(at: 1, frame: $0.frame), LarkConversation.text($0.text, at: 2, frame: $0.frame)] }
        let page = Single(parts)
        let lists = page.nodes.indices.filter { page.nodes[$0].frame == LarkReal.list && page.nodes[$0].role == "AXGroup" }
        let (listB, listA) = (lists[0], lists[1])
        let column = try #require(page.tree.parents[listA])
        let others = page.tree.kids[column].filter { $0 != listB && $0 != listA }.map { LarkRun.name($0) }
        func children(_ list: Int) -> String { ([LarkRun.name(list)] + others).joined(separator: ",") }
        let hide = "children\t0.0\t\(LarkRun.name(column))\t\(children(listA))"
        let control = try page.run([page.focusing, hide])
        LarkRun.expectRead(control, LarkConversation.transcript, "control: the list stays")
        let swap = page.nth(LarkConversation.earlier[0], times: 2, sets: [(LarkRun.name(column), "AXChildren", "@" + children(listB))])
        let report = try page.run([page.focusing, hide, swap])
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the list was replaced during the second read")
        #expect(report["front"] != "read" || (report["frontText"] ?? "").contains(Self.chatB[5]), "the read gave \(report["frontText"] ?? "")")
    }

    @Test func aFocusLostAndRegainedInsideOneReadRestartsTheSettleSoTheOldChatIsNeverGiven() throws {
        let page = Single()
        let newest = LarkConversation.messages[3]
        let composer = page.composer
        let lose = page.nth(newest, times: 1, sets: [(composer, "AXFocused", "!0"), ("hook", "arm", "1")])
        let regain = ["hookbool", composer, "AXFocused", composer, "AXFocused", "1"].joined(separator: "\t")
        let filling = zip(LarkReal.lines(LarkConversation.transcript, from: 0).indices, Self.chatB).map { index, text in
            "value\t2.25\t\(LarkRun.name(page.index(LarkConversation.transcript[index])))\t\(text)"
        }
        let control = try page.run([page.focusing, regain])
        LarkRun.expectRead(control, LarkConversation.transcript, "control: the focus is never lost")
        let report = try page.run([page.focusing, lose, regain] + filling)
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the focus was lost inside the first read")
        #expect(report["front"] != "read" || (report["frontText"] ?? "").contains(Self.chatB[5]), "the read gave \(report["frontText"] ?? "")")
    }

    @Test func aComposerThatBecomesASecureFieldDuringTheSecondReadGivesNothing() throws {
        let page = Single()
        let control = try page.run([page.focusing])
        LarkRun.expectRead(control, LarkConversation.transcript, "control: no change")
        let change = page.nth(LarkConversation.messages[3], times: 2, sets: [(page.composer, "AXSubrole", "AXSecureTextField")])
        let report = try page.run([page.focusing, change])
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the composer became secure while the second read took its values")
    }

    @Test func zeroLengthValuesThatArePresentNeverLetTheStaleLineBeGiven() throws {
        let pages = LarkPages(LarkPages.staleThenPresentEmpty(), LarkPages.answers(LarkPages.pageA))
        let script = ["focus\t0.25\t\(pages.composer(0))"] + pages.fill(0, LarkConversation.messages, at: 2.25)
        let report = try pages.run(script)
        LarkRun.expectNone(report, of: [LarkPages.stale], "the three empty messages have a present empty value")
        #expect(report["front"] != "read" || (report["frontText"] ?? "").contains(LarkConversation.messages[3]),
                "the read gave \(report["frontText"] ?? "")")
    }

    @Test func aFocusReadThatFailsNowAndThenInTheFirstSecondsDoesNotRestartTheSettleEachTime() throws {
        let page = Single()
        let failing = [0.4, 0.6, 0.8, 1.0, 1.2, 2.0, 2.4, 2.8, 3.2].map { "failattr\t\($0)\t\(page.composer)\tAXFocused\t1" }
        let report = try page.run([page.focusing] + failing)
        LarkRun.expectRead(report, LarkConversation.transcript, "the focus read failed on some polls")
        #expect(LarkRun.seconds(report) < 2.7, "the read took \(LarkRun.seconds(report)) s: every failed focus read restarted the settle")
    }

    @Test func aPasswordCheckThatFailsAroundTheTimeOfTheReadIsRetriedAndTheConversationIsGiven() throws {
        let page = Single()
        let control = try page.run([page.focusing])
        LarkRun.expectRead(control, LarkConversation.transcript, "control: no read fails")
        let failing = ["failattr\t1.22\t\(page.composer)\tAXSubrole\t2"]
        let report = try page.run([page.focusing] + failing)
        LarkRun.expectRead(report, LarkConversation.transcript, "the composer's subrole failed twice just before the first read")
    }
}
