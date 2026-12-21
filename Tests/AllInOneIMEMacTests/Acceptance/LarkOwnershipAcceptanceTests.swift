import ApplicationServices
import CoreGraphics
import Testing

struct LarkOwnershipAcceptanceTests {
    static let quote = "Quote: you said the noodle shop"
    static let nestedText = "Nested page: not-this-chat"
    static let leftRail = CGRect(x: 20, y: 300, width: 200, height: 120)
    static let rightRail = CGRect(x: 1400, y: 300, width: 100, height: 120)
    static let edge = CGRect(x: 700, y: 620, width: 100, height: 20)

    static func rail(_ frame: CGRect) -> [LarkNode] {
        var nodes = [LarkConversation.group(at: 0, frame: frame)]
        for (name, last) in zip(LarkConversation.otherChats, ["Last: Gus sent the file", "Last: Hana says see you Monday"]) {
            nodes += [LarkConversation.text(name, at: 1, frame: frame), LarkConversation.text(last, at: 1, frame: frame)]
        }
        return nodes
    }

    static let railTexts = LarkConversation.otherChats + ["Last: Gus sent the file", "Last: Hana says see you Monday"]

    @Test func anEmptyListGroupNeverLetsTheHeaderBeTaken() {
        LarkPane.expectTranscript(LarkPane.outcome(LarkParts()), "control: the list has its messages", LarkConversation.transcript)
        var parts = LarkParts()
        parts.lines = []
        let outcome = LarkPane.outcome(parts)
        #expect(!outcome.lines.contains(LarkConversation.header), "the chat's title was taken as the conversation: \(outcome.lines)")
        LarkPane.expectNothing(outcome, "an empty list group with the header above", because: LarkReason.noList)
    }

    @Test func aMissingListGroupNeverLetsTheHeaderBeTaken() {
        var parts = LarkParts()
        parts.list = false
        let outcome = LarkPane.outcome(parts)
        #expect(!outcome.lines.contains(LarkConversation.header), "the chat's title was taken as the conversation: \(outcome.lines)")
        LarkPane.expectNothing(outcome, "no list group with the header above", because: LarkReason.noList)
    }

    @Test func aGroupWhollyLeftOrRightOfTheListInsideItIsNeverTakenAndTheMessagesAre() {
        LarkPane.expectTranscript(LarkPane.outcome(LarkParts()), "control: no rail in the list")
        var parts = LarkParts()
        parts.inList = Self.rail(Self.leftRail) + Self.rail(Self.rightRail)
        let outcome = LarkPane.outcome(parts)
        #expect(LarkPane.taken(outcome.lines, from: Self.railTexts).isEmpty, "other chats inside the list were taken: \(outcome.lines)")
        LarkPane.expectTranscript(outcome, "rails inside the list")
    }

    @Test func aTextThatOnlyOverlapsTheListsEdgeIsStillTaken() {
        var parts = LarkParts()
        parts.inList = [LarkConversation.text("Edge: overlaps the list", at: 0, frame: Self.edge)]
        let outcome = LarkPane.outcome(parts)
        #expect(outcome.lines == LarkConversation.transcript + ["Edge: overlaps the list"], "the read gave \(outcome.lines)")
    }

    @Test func aOneLineReplyQuoteInsideTheComposerAreaIsNeverTakenAndTheMessagesAre() {
        LarkPane.expectTranscript(LarkPane.outcome(LarkParts()), "control: no quote")
        let frame = CGRect(x: 750, y: 751, width: 340, height: 12)
        var parts = LarkParts()
        parts.besideBox = [LarkConversation.group(at: 0, frame: frame), LarkConversation.text(Self.quote, at: 1, frame: frame)]
        let outcome = LarkPane.outcome(parts)
        #expect(!outcome.lines.contains { $0.contains(Self.quote) }, "the reply quote was taken: \(outcome.lines)")
        LarkPane.expectTranscript(outcome, "a reply quote above the box")
    }

    @Test(arguments: ["AXApplicationAlertDialog", "AXApplicationDialog"])
    func aStaticTextThatIsADialogBesideTheListMeansNothingIsTaken(subrole: String) {
        LarkPane.expectTranscript(LarkPane.outcome(LarkParts()), "control: no dialog text")
        var parts = LarkParts()
        parts.besideList = [LarkConversation.text("Dialog text: Forward to Gus?", at: 0, subrole: subrole, frame: LarkReal.aboveBox)]
        LarkPane.expectNothing(LarkPane.outcome(parts), "a static text marked \(subrole)", because: LarkReason.dialog)
    }

    enum Skipped: String, CaseIterable, CustomTestStringConvertible {
        case toolbar, zeroSizeGroup, leftOutGroup
        var testDescription: String { rawValue }

        func container(web role: String) -> [LarkNode] {
            let frame = LarkReal.row(5)
            let nested = [LarkNode(depth: 1, role: role, frame: frame), LarkConversation.text(LarkOwnershipAcceptanceTests.nestedText, at: 2, frame: frame)]
            switch self {
            case .toolbar: return [LarkNode(depth: 0, role: kAXToolbarRole as String, frame: frame)] + nested
            case .zeroSizeGroup: return [LarkConversation.group(at: 0, frame: CGRect(x: 740, y: 560, width: 0, height: 0))] + nested
            case .leftOutGroup: return [LarkConversation.group(at: 0, subrole: "AXLandmarkNavigation", frame: frame)] + nested
            }
        }
    }

    @Test(arguments: Skipped.allCases)
    func aWebAreaUnderAPartTheListWalkSkipsStillMeansNothingIsTaken(kind: Skipped) {
        var control = LarkParts()
        control.inList = kind.container(web: "AXGroup")
        let plain = LarkPane.outcome(control)
        LarkPane.expectTranscript(plain, "control: a plain group under the \(kind.rawValue)")
        var parts = LarkParts()
        parts.inList = kind.container(web: "AXWebArea")
        LarkPane.expectNothing(LarkPane.outcome(parts), "a web area under a \(kind.rawValue)", because: LarkReason.pageInList)
    }

    @Test func aBlankTextAmongTheMessagesIsSkippedAndTheOthersAreTaken() {
        var parts = LarkParts.bare()
        parts.lines = LarkReal.lines(["First line", "   ", "Third line", "Fourth line"], from: 0)
        let outcome = LarkPane.outcome(parts)
        #expect(outcome.lines == ["First line", "Third line", "Fourth line"], "a whitespace-only text among the messages gave \(outcome.lines)")
        #expect(outcome.refusal == nil, "the refusal was \(outcome.refusal ?? "")")
    }

    @Test func aTextWithNoValueMeansNothingIsTakenForTheReasonItHasNoTextYet() {
        var parts = LarkParts.bare()
        parts.lines = LarkReal.lines(["First line", "", "Third line", "Fourth line"], from: 0)
        LarkPane.expectNothing(LarkPane.outcome(parts), "a text with no value", because: LarkReason.noText)
    }
}
