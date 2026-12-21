import Foundation
import Testing

@Suite(.serialized)
struct LarkWebAreaRetryAcceptanceTests {
    typealias Pages = LarkPages
    typealias Report = LarkRun.Report

    static let pageA = LarkPages.pageA
    static let pageB = LarkConversation.messages
    static let populatedAt = 2.25
    static let privacyCeiling = 4.8
    static let privacyFloor = 2.3

    static func other() -> LarkParts { LarkPages.answers(["Other: not this chat", "Other: nor this one"]) }

    @Test func aPageWhoseMessagesAreFilledInTwoSecondsAfterTheFocusIsReadWhenTheyAre() throws {
        let pages = Pages(LarkPages.answers(["", "", "", ""]), Self.other())
        let focusing = "focus\t0.25\t\(pages.composer(0))"
        let report = try pages.run([focusing] + pages.fill(0, Self.pageB, at: Self.populatedAt))
        LarkRun.expectRead(report, Self.pageB, "the empty messages were filled in 2 s after the focus")
    }

    @Test func aPageWhoseMessageListJoinsTwoSecondsAfterTheFocusIsReadWhenItDoes() throws {
        let pages = Pages(LarkParts(), Self.other())
        let tree = LarkTree(pages.nodes)
        let list = pages.list(0), column = tree.parents[list] ?? 0
        let all = tree.kids[column].map { pages.name($0) }
        let hidden = all.filter { $0 != pages.name(list) }.joined(separator: ",")
        let script = ["focus\t0.25\t\(pages.composer(0))", "children\t0.0\t\(pages.name(column))\t\(hidden)",
                      "children\t\(Self.populatedAt)\t\(pages.name(column))\t\(all.joined(separator: ","))"]
        let report = try pages.run(script)
        LarkRun.expectRead(report, LarkConversation.transcript, "the message list joined the column 2 s after the focus")
    }

    @Test func aPageThatWasIncompleteAtItsFirstReadIsNeverUsedOnceTheFocusMovedToAnotherPage() throws {
        let pages = Pages(LarkPages.answers(["", "", "", ""]), LarkPages.answers(Self.pageB))
        let moving = ["focus\t0.25\t\(pages.composer(0))", "focus\t1.6\t\(pages.composer(1))"]
        let report = try pages.run(moving + pages.fill(0, Self.pageA, at: 1.9))
        LarkRun.expectRead(report, Self.pageB, without: Self.pageA, "A was incomplete at its first read, then B took the focus")
    }

    @Test func aListThatGrowsAfterTheFirstCompleteReadIsGivenGrown() throws {
        let pages = Pages(LarkParts.bare(), Self.other())
        let tree = LarkTree(pages.nodes)
        let texts = pages.messages(0)
        let holders = texts.map { $0 - 1 }
        let list = pages.list(0)
        let shown = tree.kids[list].map { pages.name($0) }.filter { $0 != pages.name(holders[holders.count - 1]) }
        let focusing = "focus\t0.25\t\(pages.composer(0))"
        let control = try pages.run([focusing])
        LarkRun.expectRead(control, LarkConversation.transcript, "control: the list is whole from the start")
        let newest = LarkConversation.messages[3]
        let hide = "children\t0.0\t\(pages.name(list))\t\(shown.joined(separator: ","))"
        let hook = "hooklist\t\(pages.name(texts[texts.count - 2]))\tAXValue\t\(pages.name(list))\t\(tree.kids[list].map { pages.name($0) }.joined(separator: ","))"
        let hidden = try pages.run([focusing, hide])
        LarkRun.expectRead(hidden, Array(LarkConversation.transcript.dropLast()), without: [newest], "premise: the newest message is hidden")
        let report = try pages.run([focusing, hide, hook])
        LarkRun.expectRead(report, LarkConversation.transcript, "the list grew while the first read was taking its values")
        let probe = texts[texts.count - 2]
        let grown = LarkRun.reads(report, of: probe, "AXValue"), steady = LarkRun.reads(hidden, of: probe, "AXValue")
        #expect(grown > steady, "the grown list needed no third complete read: \(grown) value reads against \(steady)")
        #expect(grown >= 3, "the grown list was given after \(grown) value reads of one message")
    }

    enum Refused: String, CaseIterable, CustomTestStringConvertible {
        case twoLists, pageInTheList, dialog
        var testDescription: String { rawValue }

        var parts: LarkParts {
            var parts = LarkParts.bare()
            switch self {
            case .twoLists: parts.besideList = LarkCompetingListsAcceptanceTests.profileCard()
            case .pageInTheList: parts.inList = LarkCompetingListsAcceptanceTests.embeddedPage("AXWebArea")
            case .dialog:
                parts.besideColumn = [LarkConversation.group(at: 0, subrole: "AXApplicationDialog", frame: LarkReal.aboveBox)]
            }
            return parts
        }
    }

    @Test(arguments: Refused.allCases)
    func aPageRefusedForPrivacyEndsTheReadAfterTheGraceAndWellBeforeTheWholeBudget(kind: Refused) throws {
        let clean = Pages(LarkParts.bare(), Self.other())
        let control = try clean.run(["focus\t0.25\t\(clean.composer(0))"])
        LarkRun.expectRead(control, Self.pageB, "control: the clean page")
        let pages = Pages(kind.parts, Self.other())
        let report = try pages.run(["focus\t0.25\t\(pages.composer(0))"])
        #expect(report["front"] != "read", "a page refused for privacy (\(kind.rawValue)) gave a conversation: \(report["frontText"] ?? "")")
        LarkRun.expectNone(report, of: LarkConversation.transcript, kind.rawValue)
        let seconds = LarkRun.seconds(report)
        #expect(seconds < Self.privacyCeiling, "the read of a page refused for privacy (\(kind.rawValue)) took \(seconds) s, not under \(Self.privacyCeiling) s")
        #expect(seconds > Self.privacyFloor, "the read of a page refused for privacy (\(kind.rawValue)) took \(seconds) s, not over \(Self.privacyFloor) s")
    }
}
