import ApplicationServices
import CoreGraphics
import Testing

struct LarkContainedContentAcceptanceTests {
    static let sidebarText = "Sidebar in the list: Gus Example"
    static let nested = "Nested in the list: not-this-chat"
    static let bullets = ["Bullet: first item", "Bullet: second item"]
    static let sidebarGroup = CGRect(x: 520, y: 600, width: 193, height: 120)
    static let insideList = CGRect(x: 760, y: 600, width: 100, height: 20)
    static let newSubroles = ["AXLandmarkRegion", "AXLandmarkContentInfo", "AXLandmarkForm", "AXSearchField"]
    static let dialogSubroles = ["AXDialog", "AXSystemDialog"]
    static let namingRoles = ["AXSearchField", "AXLandmarkSearch"]

    static func sidebar(group: CGRect, text: CGRect) -> LarkParts {
        var parts = LarkParts.bare()
        parts.inList = [LarkConversation.group(at: 0, frame: group), LarkConversation.text(sidebarText, at: 1, frame: text)]
        return parts
    }

    @Test(arguments: [insideList, sidebarGroup])
    func aNestedGroupThatReachesTwoPointsIntoTheListIsNeverTakenWithAnythingBelowIt(textFrame: CGRect) {
        let control = LarkPane.outcome(Self.sidebar(group: CGRect(x: 710, y: 600, width: 300, height: 120), text: Self.insideList))
        #expect(control.lines == LarkConversation.transcript + [Self.sidebarText], "control: a group inside the list gave \(control.lines)")
        let outcome = LarkPane.outcome(Self.sidebar(group: Self.sidebarGroup, text: textFrame))
        #expect(!outcome.lines.contains(Self.sidebarText), "the text under a group that reaches out of the list was taken: \(outcome.lines)")
        LarkPane.expectTranscript(outcome, "a sidebar group reaching two points into the list")
    }

    @Test(arguments: newSubroles)
    func aGroupWhoseSubroleNamesALandmarkOrASearchIsSkippedAndTheMessagesAreTaken(subrole: String) {
        let frame = LarkReal.row(5)
        func parts(_ subrole: String) -> LarkParts {
            var parts = LarkParts.bare()
            parts.inList = [LarkConversation.group(at: 0, subrole: subrole, frame: frame), LarkConversation.text(Self.nested, at: 1, frame: frame)]
            return parts
        }
        #expect(LarkPane.outcome(parts("")).lines == LarkConversation.transcript + [Self.nested], "control: a plain group in the list")
        let outcome = LarkPane.outcome(parts(subrole))
        #expect(!outcome.lines.contains(Self.nested), "the text under a group marked \(subrole) was taken: \(outcome.lines)")
        LarkPane.expectTranscript(outcome, "a group marked \(subrole) in the list")
    }

    @Test(arguments: dialogSubroles)
    func aGroupWhoseSubroleNamesADialogInTheListGivesNoConversation(subrole: String) {
        let frame = LarkReal.row(5)
        var parts = LarkParts.bare()
        parts.inList = [LarkConversation.group(at: 0, subrole: subrole, frame: frame), LarkConversation.text(Self.nested, at: 1, frame: frame)]
        LarkPane.expectNothing(LarkPane.outcome(parts), "a group marked \(subrole) in the list", because: LarkReason.dialog)
    }

    @Test(arguments: namingRoles)
    func anElementWhoseRoleNamesASearchIsSkippedAndTheMessagesAreTaken(role: String) {
        let frame = LarkReal.row(5)
        func parts(_ role: String) -> LarkParts {
            var parts = LarkParts.bare()
            parts.inList = [LarkNode(depth: 0, role: role, frame: frame), LarkConversation.text(Self.nested, at: 1, frame: frame)]
            return parts
        }
        #expect(LarkPane.outcome(parts("AXGroup")).lines == LarkConversation.transcript + [Self.nested], "control: a group in the list")
        let outcome = LarkPane.outcome(parts(role))
        #expect(!outcome.lines.contains(Self.nested), "the text under an element whose role is \(role) was taken: \(outcome.lines)")
        LarkPane.expectTranscript(outcome, "an element with the role \(role) in the list")
    }

    @Test func aMessageThatHoldsABulletedListIsStillReadWithTheMessages() {
        var parts = LarkParts.bare()
        let items = [CGRect(x: 760, y: 610, width: 300, height: 20), CGRect(x: 760, y: 640, width: 300, height: 20)]
        parts.inList = [LarkConversation.group(at: 0, frame: LarkReal.row(5)), LarkNode(depth: 1, role: kAXListRole as String, frame: LarkReal.row(5))]
            + zip(Self.bullets, items).map { LarkConversation.text($0, at: 2, frame: $1) }
        let outcome = LarkPane.outcome(parts)
        #expect(outcome.lines == LarkConversation.transcript + Self.bullets, "a bulleted list inside a message gave \(outcome.lines)")
    }
}
