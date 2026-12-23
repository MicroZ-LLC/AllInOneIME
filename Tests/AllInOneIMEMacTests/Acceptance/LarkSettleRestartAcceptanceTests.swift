import Foundation
import Testing

@Suite(.serialized)
struct LarkSettleRestartAcceptanceTests {
    typealias Single = LarkSecondReadAcceptanceTests.Single

    static let acknowledgment = "OK"
    static let older = Array(LarkConversation.transcript.prefix(5))
    static let replacements = 4

    @Test func anOlderRowReplacedByANewElementInEachFinalCheckOfASecondReadNeverRestartsTheSettle() throws {
        var parts = LarkParts.bare()
        parts.lines = []
        let last = LarkReal.lines([Self.acknowledgment], from: 3)[0]
        let newest = [LarkConversation.group(at: 1, frame: last.frame), LarkConversation.text(last.text, at: 2, frame: last.frame)]
        let rows = LarkAnchoredListAcceptanceTests.rows
        parts.inList = [LarkConversation.group(at: 0, frame: LarkReal.list)] + rows(Self.older, -2) + newest + rows([Self.older[0]], -2)
        let page = Single(parts)
        let list = try #require(page.nodes.indices.first { page.nodes[$0].frame == LarkReal.list && page.nodes[$0].role == "AXGroup" })
        let wrapper = try #require(page.tree.kids[list].first)
        let kids = page.tree.kids[wrapper].map { LarkRun.name($0) }
        let original = kids.prefix(6).joined(separator: ",")
        let replaced = ([kids[6]] + kids[1..<6]).joined(separator: ",")
        let newestValue = LarkRun.name(page.index(Self.acknowledgment))
        let toggle = ["toggle", newestValue, LarkRun.name(wrapper), original, replaced, "3", String(Self.replacements)].joined(separator: "\t")
        let control = try page.run([page.focusing])
        LarkRun.expectRead(control, Self.older + [Self.acknowledgment], "control: the rows stay")
        let report = try page.run([page.focusing, toggle])
        LarkRun.expectRead(report, Self.older + [Self.acknowledgment], "an older row was replaced by a new element with the same text in \(Self.replacements) final checks")
    }

    @Test func aReadOfAnAppWhoseFrameworkFolderCannotBeListedEndsAtOnceWithNothing() throws {
        let page = Single()
        let report = try LarkRun.run(kind: "lark-unlisted", page.nodes, script: [page.focusing])
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the framework folder of the app cannot be listed")
        #expect(report["front"] != "read", "a conversation was given: \(report["frontText"] ?? "")")
        let seconds = LarkRun.seconds(report)
        #expect(seconds < 1.5, "the read took \(seconds) s: it waited for a kind that cannot be settled")
    }
}
