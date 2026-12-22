import Foundation
import Testing

@Suite(.serialized)
struct LarkLastValueAcceptanceTests {
    typealias Single = LarkSecondReadAcceptanceTests.Single

    static let chatB = LarkSecondReadAcceptanceTests.chatB
    static let searchField = LarkNode(depth: 0, role: "AXTextField", subrole: "AXSearchField", frame: LarkReal.headerText)

    static func newestReads(_ report: LarkRun.Report, _ page: Single) -> Int {
        LarkRun.reads(report, of: page.index(LarkConversation.messages[3]), "AXValue")
    }

    @Test func anApplicationFocusThatMovesToASearchFieldAfterTheLastValueReadGivesNothing() throws {
        var parts = LarkParts.bare()
        parts.besidePage = [Self.searchField]
        let page = Single(parts)
        let search = try #require(page.nodes.indices.first { page.nodes[$0].subrole == "AXSearchField" })
        let control = try page.run([page.focusing])
        LarkRun.expectRead(control, LarkConversation.transcript, "control: the focus stays")
        let move = page.nth(LarkConversation.messages[3], times: 3, sets: [("APP", "AXFocusedUIElement", LarkRun.name(search))])
        let report = try page.run([page.focusing, move])
        guard Self.newestReads(report, page) >= 3 else { return }
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the focus moved to a search field after the third value read of the newest message")
        #expect(report["front"] != "read", "a conversation was given: \(report["frontText"] ?? "")")
    }

    @Test func aListReplacedByAnotherChatsAfterTheLastValueReadIsNeverGivenAsTheOldChat() throws {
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
        let swap = page.nth(LarkConversation.messages[3], times: 3, sets: [(LarkRun.name(column), "AXChildren", "@" + children(listB))])
        let report = try page.run([page.focusing, hide, swap])
        guard Self.newestReads(report, page) >= 3 else { return }
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the list was replaced after the third value read of the newest message")
        #expect(report["front"] != "read" || (report["frontText"] ?? "").contains(Self.chatB[5]), "the read gave \(report["frontText"] ?? "")")
    }

    @Test func theFinalChecksOfACompleteReadAllComeAfterItsLastValueRead() throws {
        let page = Single()
        let report = try page.run([page.focusing])
        LarkRun.expectRead(report, LarkConversation.transcript, "premise: the plain page is read")
        let calls = (report["axCallList"] ?? "").components(separatedBy: " ; ").map { $0.components(separatedBy: "|") }
        let lastValue = try #require(calls.lastIndex { $0.count > 2 && $0[0] == "copy" && $0[1].hasPrefix("lark-") && $0[2] == "AXValue" },
                                     "premise: no value of the page was read")
        let list = try #require(page.nodes.indices.first { page.nodes[$0].frame == LarkReal.list && page.nodes[$0].role == "AXGroup" })
        let parent = try #require(page.tree.parents[list])
        let after = calls[(lastValue + 1)...]
        func copied(_ element: String, _ attribute: String) -> Bool {
            after.contains { $0.count > 2 && $0[0] == "copy" && $0[1] == element && $0[2] == attribute }
        }
        #expect(after.contains { $0.count > 2 && $0[0] == "copy" && $0[1].hasPrefix("app:") && $0[2] == "AXFocusedUIElement" },
                "the application's focused element was not checked after the last value read")
        #expect(copied(page.composer, "AXFocused"), "the composer's AXFocused was not checked after the last value read")
        #expect(copied(LarkRun.name(parent), "AXChildren"), "the list's parent's children were not checked after the last value read")
    }
}
