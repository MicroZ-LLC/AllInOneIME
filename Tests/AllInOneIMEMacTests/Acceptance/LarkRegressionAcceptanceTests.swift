import ApplicationServices
import Foundation
import Testing

@Suite(.serialized)
struct LarkRegressionAcceptanceTests {
    typealias Report = LarkRun.Report
    typealias Single = LarkSecondReadAcceptanceTests.Single

    static let chatB = LarkSecondReadAcceptanceTests.chatB
    static let dialog = [LarkConversation.group(at: 0, subrole: "AXApplicationDialog", frame: LarkReal.aboveBox)]

    static func event(_ element: String, _ attribute: String, times: Int, sets: [(String, String, String)]) -> String {
        (["nth", element, attribute, String(times)] + sets.flatMap { [$0.0, $0.1, $0.2] }).joined(separator: "\t")
    }

    static func expectNoConversation(_ report: Report, _ reason: String) {
        LarkRun.expectNone(report, of: LarkConversation.transcript, reason)
        #expect(report["front"] != "read", "\(reason): a conversation was given: \(report["frontText"] ?? "")")
    }

    @Test func aTemporaryFocusedElementWithAnEmptyRoleDoesNotEndATeamsRead() throws {
        var nodes = LarkConversation.webViewHost()
        let field = LarkRun.name(nodes.count - 1)
        nodes.append(LarkNode(depth: 3, role: ""))
        let temporary = LarkRun.name(nodes.count - 1)
        let script = ["focus\t0.3\t\(temporary)", "put\t0.0\t\(temporary)\tAXEditableAncestor\t\(field)", "focus\t4.5\t\(field)"]
        let report = try LarkRun.run(kind: "teams", nodes, script: script)
        LarkRun.expectRead(report, LarkConversation.messages, without: LarkConversation.otherChats, "the field takes the focus at 4.5 s")
        #expect(LarkRun.seconds(report) > 4.4, "the read ended after \(LarkRun.seconds(report)) s, before the field had the focus")
    }

    @Test(arguments: ["~", ""])
    func aComposersRoleThatIsMissingOrEmptyForOnePollKeepsAPrivacyRefusal(blip: String) throws {
        var parts = LarkParts.bare()
        parts.besideColumn = Self.dialog
        let page = Single(parts)
        let dialog = try #require(page.nodes.indices.first { page.nodes[$0].subrole == "AXApplicationDialog" })
        let column = try #require(page.tree.parents[dialog])
        let kept = page.tree.kids[column].filter { $0 != dialog }.map { LarkRun.name($0) }.joined(separator: ",")
        let first = Self.event(LarkRun.name(column), "AXChildren", times: 1,
                               sets: [(LarkRun.name(column), "AXChildren", "@" + kept), (page.composer, "AXRole", blip), ("hook", "arm", "1")])
        let restore = ["hooktext", page.composer, "AXRole", page.composer, "AXRole", "AXTextArea"].joined(separator: "\t")
        let report = try page.run([page.focusing, first, restore])
        Self.expectNoConversation(report, "the dialog refused the page, then the composer's role blinked and the dialog went")
    }

    @Test func aComposerThatTurnsPasswordLateInTheBudgetIsToldAsAPasswordField() throws {
        let page = Single()
        let list = try #require(page.nodes.indices.first { page.nodes[$0].frame == LarkReal.list && page.nodes[$0].role == "AXGroup" })
        let column = try #require(page.tree.parents[list])
        let all = page.tree.kids[column].map { LarkRun.name($0) }
        let hide = "children\t0.0\t\(LarkRun.name(column))\t\(all.filter { $0 != LarkRun.name(list) }.joined(separator: ","))"
        let show = "children\t4.6\t\(LarkRun.name(column))\t\(all.joined(separator: ","))"
        let control = try page.run([page.focusing, hide, show])
        LarkRun.expectRead(control, LarkConversation.transcript, "control: the list comes at 4.6 s")
        let change = page.nth(LarkConversation.messages[3], times: 2, sets: [(page.composer, "AXSubrole", "AXSecureTextField")])
        let report = try page.run([page.focusing, hide, show, change])
        Self.expectNoConversation(report, "the composer turned secure during the second read, late")
        #expect(report["front"] == "refused: passwordField", "the read ended as \(report["front"] ?? "?")")
    }

    @Test(arguments: [("AXRole", "AXComboBox"), ("AXSubrole", "AXApplicationDialog")])
    func anAncestorThatBecomesAnInputOrADialogAfterTheNewestValueOfTheSecondReadGivesNothing(attribute: String, value: String) throws {
        let page = Single()
        let column = try #require(page.tree.ancestors(of: page.tree.focused).dropFirst(2).first)
        let change = page.nth(LarkConversation.messages[3], times: 2, sets: [(LarkRun.name(column), attribute, value)])
        Self.expectNoConversation(try page.run([page.focusing, change]), "an ancestor got \(attribute) \(value)")
    }

    @Test func aListPositionThatFailsOnceInTheFinalRecheckDropsOnlyThatRead() throws {
        let page = Single()
        let list = try #require(page.nodes.indices.first { page.nodes[$0].frame == LarkReal.list && page.nodes[$0].role == "AXGroup" })
        let newest = page.index(LarkConversation.messages[3])
        let control = try page.run([page.focusing])
        let change = page.nth(LarkConversation.messages[3], times: 2, sets: [(LarkRun.name(list), "AXPosition", "#1")])
        let report = try page.run([page.focusing, change])
        LarkRun.expectRead(report, LarkConversation.transcript, "the list's position failed once")
        let (reads, steady) = (LarkRun.reads(report, of: newest, "AXValue"), LarkRun.reads(control, of: newest, "AXValue"))
        #expect(reads <= steady + 1, "the settle was restarted: \(reads) value reads of the newest message against \(steady)")
    }

    @Test func aFocusReadThatKeepsFailingAfterAPrivacyRefusalStillEndsTheReadAfterTheGrace() throws {
        var parts = LarkParts.bare()
        parts.besideColumn = Self.dialog
        let page = Single(parts)
        let web = try #require(page.tree.ancestors(of: page.tree.focused).first { page.nodes[$0].role == "AXWebArea" })
        let failing = Self.event(LarkRun.name(web), "AXChildren", times: 1, sets: [("APP", "AXFocusedUIElement", "#-1")])
        let report = try page.run([page.focusing, failing])
        Self.expectNoConversation(report, "a dialog refused the page")
        let seconds = LarkRun.seconds(report)
        #expect(seconds < 4.8 && seconds > 2.3, "the read ended after \(seconds) s, not about 2 s after the refusal")
    }

    @Test func aFrameworkFolderThatCannotBeListedGivesNoConversationFromTheOldPath() throws {
        let page = Single()
        let control = try LarkRun.run(kind: "lark", page.nodes, script: [page.focusing])
        LarkRun.expectRead(control, LarkConversation.transcript, "control: the folder can be listed")
        let report = try LarkRun.run(kind: "lark-unlisted", page.nodes, script: [page.focusing])
        Self.expectNoConversation(report, "the framework folder of the app cannot be listed")
    }

    @Test func aWrapperThatKeepsItsPlaceWhileItsRowsAreReplacedNeverGivesTheOldChat() throws {
        var parts = LarkParts.bare()
        parts.lines = []
        let rowsA = LarkReal.lines(LarkConversation.transcript, from: -2), rowsB = LarkReal.lines(Self.chatB, from: 0)
        func rows(_ lines: [LarkLine]) -> [LarkNode] {
            lines.flatMap { [LarkConversation.group(at: 1, frame: $0.frame), LarkConversation.text($0.text, at: 2, frame: $0.frame)] }
        }
        parts.inList = [LarkConversation.group(at: 0, frame: LarkReal.list)] + rows(rowsA) + rows(rowsB)
        let page = Single(parts)
        let list = try #require(page.nodes.indices.first { page.nodes[$0].frame == LarkReal.list && page.nodes[$0].role == "AXGroup" })
        let wrapper = try #require(page.tree.kids[list].first)
        let kids = page.tree.kids[wrapper].map { LarkRun.name($0) }
        let hide = "children\t0.0\t\(LarkRun.name(wrapper))\t\(kids.prefix(rowsA.count).joined(separator: ","))"
        LarkRun.expectRead(try page.run([page.focusing, hide]), LarkConversation.transcript, "control: the rows stay")
        let swap = page.nth(LarkConversation.earlier[0], times: 2,
                            sets: [(LarkRun.name(wrapper), "AXChildren", "@" + kids.suffix(rowsB.count).joined(separator: ","))])
        let report = try page.run([page.focusing, hide, swap])
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the wrapper's rows were replaced during the second read")
        #expect(report["front"] != "read" || (report["frontText"] ?? "").contains(Self.chatB[5]), "the read gave \(report["frontText"] ?? "")")
    }
}
