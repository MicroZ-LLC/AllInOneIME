import ApplicationServices
import CoreGraphics
import Foundation
import Testing

@Suite(.serialized)
struct LarkLateDialogAcceptanceTests {
    typealias Single = LarkSecondReadAcceptanceTests.Single

    static let elsewhere = CGRect(x: 20, y: 300, width: 300, height: 200)

    struct Elsewhere {
        let page: Single
        let holder: String
        let child: String

        init(subrole: String) throws {
            var parts = LarkParts.bare()
            parts.besidePage = [LarkConversation.group(at: 0, frame: LarkLateDialogAcceptanceTests.elsewhere),
                                LarkConversation.group(at: 1, subrole: subrole, frame: LarkLateDialogAcceptanceTests.elsewhere)]
            let page = Single(parts)
            let index = try #require(page.nodes.indices.first { page.nodes[$0].frame == LarkLateDialogAcceptanceTests.elsewhere })
            let inside = try #require(page.tree.kids[index].first)
            self.page = page
            (holder, child) = (LarkRun.name(index), LarkRun.name(inside))
        }

        var unmounted: String { "children\t0.0\t\(holder)\t" }

        func afterTheSecondRead(_ element: String, _ attribute: String, _ value: String) -> String {
            page.nth(LarkConversation.earlier[0], times: 2, sets: [(element, attribute, value)])
        }

        func oldestReads(_ report: LarkRun.Report) -> Int {
            LarkRun.reads(report, of: page.index(LarkConversation.earlier[0]), "AXValue")
        }
    }

    @Test(arguments: ["AXApplicationDialog", "AXApplicationAlertDialog"])
    func aDialogMountedOutsideTheChatColumnAfterTheLastValueOfTheSecondReadGivesNoConversation(subrole: String) throws {
        let part = try Elsewhere(subrole: subrole)
        let control = try part.page.run([part.page.focusing, part.unmounted])
        LarkRun.expectRead(control, LarkConversation.transcript, "control: the page without the dialog")
        let mount = part.afterTheSecondRead(part.holder, "AXChildren", "@" + part.child)
        let report = try part.page.run([part.page.focusing, part.unmounted, mount])
        LarkRun.expectNone(report, of: LarkConversation.transcript, "a \(subrole) was mounted after the last value of the second read")
        #expect(report["front"] != "read", "a conversation was given: \(report["frontText"] ?? "")")
    }

    @Test(arguments: ["AXRole", "AXSubrole", "AXChildren"])
    func aPartNotAnsweredAtTheLastLookGivesNothingThenAndTheConversationOnceItAnswers(attribute: String) throws {
        let part = try Elsewhere(subrole: "")
        let control = try part.page.run([part.page.focusing])
        LarkRun.expectRead(control, LarkConversation.transcript, "control: every part answers")
        let silent = part.afterTheSecondRead(part.holder, attribute, "#3")
        let report = try part.page.run([part.page.focusing, silent])
        LarkRun.expectRead(report, LarkConversation.transcript, "\(attribute) of a part elsewhere answers again")
        #expect(part.oldestReads(report) > part.oldestReads(control),
                "the second read was given though \(attribute) of a part was not answered at its last look")
    }

    @Test(arguments: ["AXRole", "AXSubrole", "AXChildren"])
    func aPartThatStaysUnansweredFromTheLastLookOnNeverGivesAConversation(attribute: String) throws {
        let part = try Elsewhere(subrole: "")
        let silent = part.afterTheSecondRead(part.holder, attribute, "#-1")
        let report = try part.page.run([part.page.focusing, silent])
        LarkRun.expectNone(report, of: LarkConversation.transcript, "\(attribute) of a part elsewhere was never answered again")
        #expect(report["front"] != "read", "a conversation was given: \(report["frontText"] ?? "")")
    }
}
