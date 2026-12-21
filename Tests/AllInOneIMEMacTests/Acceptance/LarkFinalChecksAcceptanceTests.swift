import ApplicationServices
import Foundation
import Testing

@Suite(.serialized)
struct LarkFinalChecksAcceptanceTests {
    typealias Report = LarkRun.Report
    typealias Single = LarkSecondReadAcceptanceTests.Single

    static let chatB = LarkSecondReadAcceptanceTests.chatB

    static func expectNotA(_ report: Report, _ reason: String) {
        LarkRun.expectNone(report, of: LarkConversation.transcript, reason)
        #expect(report["front"] != "read" || (report["frontText"] ?? "").contains(chatB[5]), "\(reason): the read gave \(report["frontText"] ?? "")")
    }

    @Test func aComposerThatBecomesAPasswordFieldDuringTheSecondReadIsToldAsAPasswordField() throws {
        let page = Single()
        let control = try page.run([page.focusing])
        LarkRun.expectRead(control, LarkConversation.transcript, "control: no change")
        let change = page.nth(LarkConversation.messages[3], times: 2, sets: [(page.composer, "AXSubrole", "AXSecureTextField")])
        let report = try page.run([page.focusing, change])
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the composer became secure")
        #expect(report["front"] == "refused: passwordField", "the read ended as \(report["front"] ?? "?")")
    }

    @Test func theListsOwnChildrenReplacedInPlaceAfterTheLastValueOfTheSecondReadAreNeverGivenAsTheOldChat() throws {
        var parts = LarkParts.bare()
        parts.inList = LarkReal.lines(Self.chatB, from: 0).flatMap { [LarkConversation.group(at: 0, frame: $0.frame), LarkConversation.text($0.text, at: 1, frame: $0.frame)] }
        let page = Single(parts)
        let list = try #require(page.nodes.indices.first { page.nodes[$0].frame == LarkReal.list && page.nodes[$0].role == "AXGroup" })
        let kids = page.tree.kids[list].map { LarkRun.name($0) }
        let hide = "children\t0.0\t\(LarkRun.name(list))\t\(kids.prefix(6).joined(separator: ","))"
        let control = try page.run([page.focusing, hide])
        LarkRun.expectRead(control, LarkConversation.transcript, "control: the children stay")
        let swap = page.nth(LarkConversation.earlier[0], times: 2, sets: [(LarkRun.name(list), "AXChildren", "@" + kids.suffix(6).joined(separator: ","))])
        let report = try page.run([page.focusing, hide, swap])
        Self.expectNotA(report, "the list's children were replaced during the second read")
    }

    @Test func aSecondListMountedBesideTheListDuringTheSecondReadMeansNoConversationFromThenOn() throws {
        var parts = LarkParts.bare()
        let rows = LarkReal.lines(["C: one", "C: two", "C: three", "C: four", "C: five", "C: six"], from: 0)
        parts.besideList = [LarkConversation.group(at: 0, frame: LarkReal.list)]
            + rows.flatMap { [LarkConversation.group(at: 1, frame: $0.frame), LarkConversation.text($0.text, at: 2, frame: $0.frame)] }
        let page = Single(parts)
        let lists = page.nodes.indices.filter { page.nodes[$0].frame == LarkReal.list && page.nodes[$0].role == "AXGroup" }
        let column = try #require(page.tree.parents[lists[1]])
        let all = page.tree.kids[column].map { LarkRun.name($0) }
        let hide = "children\t0.0\t\(LarkRun.name(column))\t\(all.filter { $0 != LarkRun.name(lists[0]) }.joined(separator: ","))"
        let control = try page.run([page.focusing, hide])
        LarkRun.expectRead(control, LarkConversation.transcript, "control: one list")
        let mount = page.nth(LarkConversation.earlier[0], times: 2, sets: [(LarkRun.name(column), "AXChildren", "@" + all.joined(separator: ","))])
        let report = try page.run([page.focusing, hide, mount])
        LarkRun.expectNone(report, of: LarkConversation.transcript + ["C: one"], "a second list was mounted during the read")
        #expect(report["front"] != "read", "a conversation was given: \(report["frontText"] ?? "")")
    }

    @Test(arguments: [("", ""), ("AXTextField", "AXSearchField")])
    func aComposerWhoseRoleChangesAfterTheNewestValueOfTheSecondReadGivesNothing(role: String, subrole: String) throws {
        let page = Single()
        var sets = [(page.composer, "AXRole", role)]
        if !subrole.isEmpty { sets.append((page.composer, "AXSubrole", subrole)) }
        let report = try page.run([page.focusing, page.nth(LarkConversation.messages[3], times: 2, sets: sets)])
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the composer became \(role.isEmpty ? "role-less" : role)")
        #expect(report["front"] != "read", "a conversation was given: \(report["frontText"] ?? "")")
    }

    @Test func aFailedFocusReadAfterADialogRefusalDoesNotEndTheRefusal() throws {
        var parts = LarkParts.bare()
        parts.besideColumn = [LarkConversation.group(at: 0, subrole: "AXApplicationDialog", frame: LarkReal.aboveBox)]
        let page = Single(parts)
        let dialog = try #require(page.nodes.indices.first { page.nodes[$0].subrole == "AXApplicationDialog" })
        let column = try #require(page.tree.parents[dialog])
        let kept = page.tree.kids[column].filter { $0 != dialog }.map { LarkRun.name($0) }.joined(separator: ",")
        let failing = ["nth", LarkRun.name(page.tree.parents[page.tree.parents[column] ?? 0] ?? 0), "AXChildren", "1", "APP", "AXFocusedUIElement", "#1"].joined(separator: "\t")
        let removing = "children\t1.9\t\(LarkRun.name(column))\t\(kept)"
        let clean = Single()
        LarkRun.expectRead(try clean.run([clean.focusing]), LarkConversation.transcript, "control: a page without a dialog")
        let report = try page.run([page.focusing, failing, removing])
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the dialog refused the page, then one focus read failed")
        #expect(report["front"] != "read", "a conversation was given: \(report["frontText"] ?? "")")
    }
}
