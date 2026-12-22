import ApplicationServices
import Foundation
import Testing

@Suite(.serialized)
struct LarkComposerFocusAcceptanceTests {
    typealias Report = LarkRun.Report

    static let search = LarkNode(depth: 0, role: kAXTextFieldRole as String, subrole: "AXSearchField", axFocused: true, frame: LarkReal.sidebarOverlap)

    @Test func aComposerWithoutTheFocusAttributeIsNotReadWhateverFocusedElementItHoldsInside() throws {
        let control = try LarkRun.run(LarkConversation.window(.bare()))
        LarkRun.expectRead(control, LarkConversation.transcript, "control: the composer holds the focus")
        var parts = LarkParts.bare()
        parts.focus = .appOnly
        parts.inComposer = [Self.search]
        let report = try LarkRun.run(LarkConversation.window(parts))
        #expect(report["front"] != "read", "the composer without AXFocused gave a conversation: \(report["frontText"] ?? "")")
        LarkRun.expectNone(report, of: LarkConversation.transcript, "a focused search control inside a composer that has no focus")
        #expect(LarkRun.seconds(report) > 4.5, "the read ended after \(LarkRun.seconds(report)) s: it didn't wait for the focus the whole budget")
    }

    @Test func aMessageValueReadAsTheFocusMovesToSearchInTheSamePageGivesNoConversation() throws {
        var parts = LarkParts.bare()
        parts.besideColumn = [Self.search]
        let nodes = LarkConversation.window(parts)
        let tree = LarkTree(nodes)
        let field = try #require(nodes.firstIndex { $0.subrole == "AXSearchField" })
        let reads = try #require(tree.index(of: LarkConversation.messages[3]))
        let composer = LarkRun.name(tree.focused)
        let focusing = "focus\t0.25\t\(composer)"
        let control = try LarkRun.run(nodes, script: [focusing])
        LarkRun.expectRead(control, LarkConversation.transcript, "control: the focus stays")
        let report = try LarkRun.run(nodes, script: [focusing, "hook\t\(LarkRun.name(reads))\tAXValue\t\(LarkRun.name(field))"])
        #expect(report["front"] != "read", "the page's messages were given though the focus moved to search: \(report["frontText"] ?? "")")
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the focus moved to a search field in the page")
    }

    @Test func aPageStillFillingInIsNeverGivenAsOneStaleLine() throws {
        let pages = LarkPages(LarkPages.staleThenComplete(), LarkPages.answers(LarkPages.pageA))
        let control = try pages.run(["focus\t0.25\t\(pages.composer(0))"] + pages.fill(0, LarkConversation.messages, at: 0.0))
        LarkRun.expectRead(control, LarkConversation.messages, "control: every message has its text")
        let script = ["focus\t0.25\t\(pages.composer(0))"] + pages.fill(0, LarkConversation.messages, at: 2.25)
        let report = try pages.run(script)
        LarkRun.expectNone(report, of: [LarkPages.stale], "the chat's messages were filled in at 2.25 s")
        #expect(report["front"] != "read" || (report["frontText"] ?? "").contains(LarkConversation.messages[3]),
                "a partial conversation was given: \(report["frontText"] ?? "")")
    }
}
