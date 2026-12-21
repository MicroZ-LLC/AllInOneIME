import ApplicationServices
import Foundation
import Testing

@Suite(.serialized)
struct LarkReadAgreementAcceptanceTests {
    typealias Report = LarkRun.Report

    static let chatB = ["B: one", "B: two", "B: three", "B: four", "B: five", "B: six"]

    static func pages(_ first: LarkParts = LarkParts.bare()) -> LarkPages { LarkPages(first, LarkPages.answers(["Other: not this chat"])) }

    static func nth(_ pages: LarkPages, read element: Int, times: Int, sets: [(Int, String, String)]) -> String {
        (["nth", pages.name(element), "AXValue", String(times)] + sets.flatMap { [pages.name($0.0), $0.1, $0.2] }).joined(separator: "\t")
    }

    @Test func valuesThatChangeToAnotherChatDuringTheSecondCompleteReadNeverGiveAMixOfBoth() throws {
        let pages = Self.pages()
        let focusing = "focus\t0.25\t\(pages.composer(0))"
        let control = try pages.run([focusing])
        LarkRun.expectRead(control, LarkConversation.transcript, "control: no change")
        let texts = pages.messages(0)
        let newest = try #require(texts.last)
        let change = Self.nth(pages, read: newest, times: 2, sets: zip(texts, Self.chatB).map { ($0, "AXValue", $1) })
        let report = try pages.run([focusing, change])
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the chat changed while the second read took its values")
        #expect(report["front"] != "read" || (report["frontText"] ?? "").contains(Self.chatB[5]), "a mixed conversation was given: \(report["frontText"] ?? "")")
    }

    @Test func aComposerThatWasFocusedWithoutItsFocusAttributeStartsTheSettleOnlyWhenItGetsTheAttribute() throws {
        var parts = LarkParts.bare()
        parts.focus = .appOnly
        let pages = Self.pages(parts)
        let focusing = "focus\t0.25\t\(pages.composer(0))"
        let turning = "axfocus\t1.8\t\(pages.composer(0))\t1"
        let filling = pages.fill(0, Self.chatB, at: 2.5)
        let control = try pages.run([focusing, turning])
        LarkRun.expectRead(control, LarkConversation.transcript, "control: the attribute turns true and the chat stays")
        let report = try pages.run([focusing, turning] + filling)
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the old chat while AXFocused was false for 1.5 s")
        #expect(report["front"] != "read" || (report["frontText"] ?? "").contains(Self.chatB[5]), "the read gave \(report["frontText"] ?? "")")
    }

    @Test func aComposerReparentedUnderAnInnerPageWhoseRoleReadFailsOnceIsNeverGivenAConversation() throws {
        var body = LarkConversation.page(at: 11, LarkParts.bare())
        body.append(LarkNode(depth: 11, role: "AXWebArea", frame: LarkReal.web))
        let nodes = LarkConversation.window(around: body)
        let tree = LarkTree(nodes)
        let inner = try #require(nodes.indices.last { nodes[$0].role == "AXWebArea" && nodes[$0].depth == 11 })
        let column = try #require(tree.ancestors(of: tree.focused).dropFirst(4).first)
        let newest = try #require(tree.index(of: LarkConversation.messages[3]))
        let focusing = "focus\t0.25\t\(LarkRun.name(tree.focused))"
        let change = ["nth", LarkRun.name(newest), "AXValue", "2", LarkRun.name(column), "AXParent", LarkRun.name(inner),
                      LarkRun.name(inner), "AXRole", "#1"].joined(separator: "\t")
        let control = try LarkRun.run(nodes, script: [focusing])
        LarkRun.expectRead(control, LarkConversation.transcript, without: LarkConversation.outside, "control: nothing is reparented")
        let report = try LarkRun.run(nodes, script: [focusing, change])
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the page changed under the second read")
        #expect(report["front"] != "read", "a conversation was given though the page changed under the second read: \(report["frontText"] ?? "")")
    }

    @Test func aPageThatStaysWithoutTextIsNotReadMoreOftenThanEveryThirdOfASecond() throws {
        let pages = Self.pages(LarkPages.answers(["", "", "", ""]))
        let report = try pages.run(["focus\t0.25\t\(pages.composer(0))"])
        let reads = LarkRun.reads(report, of: pages.webs[0], "AXChildren")
        #expect(reads >= 3, "premise: the page was read only \(reads) times")
        #expect(reads <= 24, "the page was read \(reads) times in about 6 s: more often than every 0.3 s")
    }

    @Test func aComposersSubroleReadThatFailsOnceAtThePasswordCheckDoesNotEndTheRead() throws {
        let pages = Self.pages()
        let focusing = "focus\t0.25\t\(pages.composer(0))"
        let newest = try #require(pages.messages(0).last)
        let composer = try #require(pages.nodes.firstIndex { $0.role == "AXTextArea" })
        let control = try pages.run([focusing])
        LarkRun.expectRead(control, LarkConversation.transcript, "control: no read fails")
        let failing = Self.nth(pages, read: newest, times: 2, sets: [(composer, "AXSubrole", "#1")])
        let report = try pages.run([focusing, failing])
        LarkRun.expectRead(report, LarkConversation.transcript, "the composer's subrole failed once at the password check")
    }
}
