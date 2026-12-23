import Foundation
import Testing

@Suite(.serialized)
struct LarkRowIdentityAcceptanceTests {
    typealias Single = LarkSecondReadAcceptanceTests.Single

    static let acknowledgment = "OK"
    static let older = Array(LarkConversation.transcript.prefix(5))
    static let otherOlder = Array(LarkSecondReadAcceptanceTests.chatB.prefix(5))

    struct Page {
        let single: Single
        let wrapper: Int
        let shown: [String]
        let replacement: [String]
        let acknowledgment: String

        func hide() -> String { "children\t0.0\t\(LarkRun.name(wrapper))\t\((shown + [acknowledgment]).joined(separator: ","))" }

        func swap(times: Int) -> String {
            single.nth(LarkConversation.transcript[0], times: times, sets: [(LarkRun.name(wrapper), "AXChildren", "@" + (replacement + [acknowledgment]).joined(separator: ","))])
        }
    }

    static func page(replacing texts: [String]) throws -> Page {
        func rows(_ list: [String]) -> [LarkNode] { LarkAnchoredListAcceptanceTests.rows(list, from: -2) }
        var parts = LarkParts.bare()
        parts.lines = []
        let last = LarkReal.lines([acknowledgment], from: 3)[0]
        let newest = [LarkConversation.group(at: 1, frame: last.frame), LarkConversation.text(last.text, at: 2, frame: last.frame)]
        parts.inList = [LarkConversation.group(at: 0, frame: LarkReal.list)] + rows(older) + newest + rows(texts)
        let single = Single(parts)
        let list = try #require(single.nodes.indices.first { single.nodes[$0].frame == LarkReal.list && single.nodes[$0].role == "AXGroup" })
        let wrapper = try #require(single.tree.kids[list].first)
        let kids = single.tree.kids[wrapper].map { LarkRun.name($0) }
        return Page(single: single, wrapper: wrapper, shown: Array(kids.prefix(5)), replacement: Array(kids.suffix(5)), acknowledgment: kids[5])
    }

    @Test func olderRowsReplacedByAnotherChatsDuringTheSecondReadWhileTheNewestRowStaysAreNeverGiven() throws {
        let page = try Self.page(replacing: Self.otherOlder)
        let single = page.single
        let control = try single.run([single.focusing, page.hide()])
        LarkRun.expectRead(control, Self.older + [Self.acknowledgment], "control: the rows stay")
        let report = try single.run([single.focusing, page.hide(), page.swap(times: 2)])
        LarkRun.expectNone(report, of: Self.older, "the older rows were replaced by another chat's during the second read")
        #expect(report["front"] != "read" || (report["frontText"] ?? "").contains(Self.otherOlder[4]), "the read gave \(report["frontText"] ?? "")")
    }

    @Test func rowsReplacedByNewElementsWithTheSameTextsNeedAThirdReadBeforeTheyAreGiven() throws {
        let page = try Self.page(replacing: Self.older)
        let single = page.single
        let control = try single.run([single.focusing, page.hide()])
        LarkRun.expectRead(control, Self.older + [Self.acknowledgment], "control: the rows stay")
        let report = try single.run([single.focusing, page.hide(), page.swap(times: 1)])
        LarkRun.expectRead(report, Self.older + [Self.acknowledgment], "the rows were replaced by new elements with the same texts")
        let copies = single.nodes.indices.filter { single.nodes[$0].value == LarkConversation.transcript[0] }
        let reads = LarkRun.reads(report, of: copies[1], "AXValue")
        #expect(reads >= 2, "the new rows were accepted after \(reads) read(s) of their oldest message: texts alone agreed")
    }
}
