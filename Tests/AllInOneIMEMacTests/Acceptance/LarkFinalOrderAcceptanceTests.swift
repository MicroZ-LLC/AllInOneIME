import CoreGraphics
import Foundation
import Testing

@Suite(.serialized)
struct LarkFinalOrderAcceptanceTests {
    typealias Report = LarkRun.Report
    typealias Single = LarkSecondReadAcceptanceTests.Single

    static let chatB = LarkSecondReadAcceptanceTests.chatB
    static let elsewhere = LarkLateDialogAcceptanceTests.elsewhere
    static let searchFrame = CGRect(x: 20, y: 600, width: 300, height: 30)

    static func parts() -> LarkParts {
        var parts = LarkParts.bare()
        parts.besidePage = [LarkConversation.group(at: 0, frame: elsewhere),
                            LarkNode(depth: 0, role: "AXTextField", subrole: "AXSearchField", frame: searchFrame)]
        return parts
    }

    static func readsBeforeTheSecondLastValue(_ report: Report, _ page: Single, holder: String) throws -> Int {
        let oldest = "copy|\(LarkRun.name(page.index(LarkConversation.earlier[0])))|AXValue|"
        let pieces = (report["axCallList"] ?? "").components(separatedBy: oldest)
        try #require(pieces.count > 2, "premise: the oldest message was not read twice: \(pieces.count - 1)")
        return (pieces[0] + pieces[1]).components(separatedBy: "copy|\(holder)|AXRole|").count - 1
    }

    static func duringTheLastLook(_ page: Single, hiding: [String], sets: [(String, String, String)]) throws -> (control: Report, report: Report) {
        let outside = try #require(page.nodes.indices.first { page.nodes[$0].frame == elsewhere })
        let holder = LarkRun.name(outside)
        let control = try page.run([page.focusing] + hiding)
        LarkRun.expectRead(control, LarkConversation.transcript, "control: nothing changes")
        let before = try readsBeforeTheSecondLastValue(control, page, holder: holder)
        try #require(LarkRun.reads(control, of: outside, "AXRole") > before,
                     "premise: no part outside the chat column is read after the last value of the second read")
        let change = (["nth", holder, "AXRole", String(before + 1)] + sets.flatMap { [$0.0, $0.1, $0.2] }).joined(separator: "\t")
        let report = try page.run([page.focusing] + hiding + [change])
        let same = try readsBeforeTheSecondLastValue(report, page, holder: holder)
        try #require(same == before && LarkRun.reads(report, of: outside, "AXRole") > before,
                     "premise: the change was not made during the last look: \(same) against \(before)")
        return (control, report)
    }

    @Test func aFocusThatMovesToASearchFieldDuringTheLastLookForADialogNeverGivesTheOldChat() throws {
        let page = Single(Self.parts())
        let search = LarkRun.name(try #require(page.nodes.indices.first { page.nodes[$0].frame == Self.searchFrame }))
        let (_, report) = try Self.duringTheLastLook(page, hiding: [], sets: [
            ("APP", "AXFocusedUIElement", search), (page.composer, "AXFocused", "!0"), (search, "AXFocused", "!1"),
        ])
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the focus moved to a search field during the last look")
    }

    @Test func aListReplacedByAnotherChatsDuringTheLastLookForADialogNeverGivesTheOldChat() throws {
        var parts = Self.parts()
        let rows = LarkReal.lines(Self.chatB, from: 0)
        parts.besideList = [LarkConversation.group(at: 0, frame: LarkReal.list)]
            + rows.flatMap { [LarkConversation.group(at: 1, frame: $0.frame), LarkConversation.text($0.text, at: 2, frame: $0.frame)] }
        let page = Single(parts)
        let lists = page.nodes.indices.filter { page.nodes[$0].frame == LarkReal.list && page.nodes[$0].role == "AXGroup" }
        try #require(lists.count == 2, "premise: two lists")
        let (listB, listA) = (lists[0], lists[1])
        let column = try #require(page.tree.parents[listA])
        let others = page.tree.kids[column].filter { $0 != listB && $0 != listA }.map { LarkRun.name($0) }
        func children(_ list: Int) -> String { ([LarkRun.name(list)] + others).joined(separator: ",") }
        let hide = "children\t0.0\t\(LarkRun.name(column))\t\(children(listA))"
        let (_, report) = try Self.duringTheLastLook(page, hiding: [hide], sets: [
            (LarkRun.name(column), "AXChildren", "@" + children(listB)),
        ])
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the list was replaced during the last look")
        #expect(report["front"] != "read" || (report["frontText"] ?? "").contains(Self.chatB[5]), "the read gave \(report["frontText"] ?? "")")
    }
}
