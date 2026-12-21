import ApplicationServices
import CoreGraphics
import Testing

struct LarkListContentAcceptanceTests {
    static let extra = "Extra: not-a-message"
    static let chats = LarkConversation.otherChats
    static let nested = LarkCompetingListsAcceptanceTests.leftOutSubroles.filter { !$0.hasSuffix("Dialog") }

    static func inside(_ node: LarkNode, text: String = extra, frame: CGRect = LarkReal.row(5)) -> [LarkNode] {
        var holder = node
        holder.frame = frame
        return [holder, LarkConversation.text(text, at: node.depth + 1, frame: frame)]
    }

    static func withInList(_ nodes: [LarkNode]) -> LarkParts {
        var parts = LarkParts.bare()
        parts.inList = nodes
        return parts
    }

    @Test(arguments: ["a message text", "the composer", "the box around it", "the list", "a part beside the box"])
    func anyFrameTheWalkNeedsThatTheWebPageDoesNotTellMeansNothingYetAndNothingIsTaken(which: String) {
        LarkPane.expectTranscript(LarkPane.outcome(LarkParts.bare()), "control: everything framed")
        var parts = LarkParts.bare()
        switch which {
        case "a message text": parts.lines[3].frame = nil
        case "the composer": parts.composerFrame = nil
        case "the box around it": parts.boxFrame = nil
        case "the list": parts.listFrame = nil
        default: parts.besideBox = [LarkConversation.group(at: 0)]
        }
        LarkPane.expectNothing(LarkPane.outcome(parts), "\(which) without a frame", because: LarkReason.framesUnknown)
    }

    @Test(arguments: [CGRect(x: 744, y: 764, width: 0, height: 22), CGRect(x: 744, y: 764, width: 353, height: 0)])
    func aComposerWithZeroWidthOrZeroHeightHasNoFrameForTheWalk(frame: CGRect) {
        var parts = LarkParts.bare()
        parts.composerFrame = frame
        LarkPane.expectNothing(LarkPane.outcome(parts), "a composer framed \(frame)", because: LarkReason.framesUnknown)
    }

    @Test func aPageWhoseListHoldsNoTextYetHasNoMessageListYet() {
        var parts = LarkParts.bare()
        parts.lines = []
        parts.header = false
        LarkPane.expectNothing(LarkPane.outcome(parts), "a list with no message and no other part above the box", because: LarkReason.noList)
    }

    @Test(arguments: [CGRect(x: 740, y: 560, width: 0, height: 20), CGRect(x: 740, y: 560, width: 300, height: 0)])
    func aTextOrGroupWithZeroWidthOrZeroHeightIsSkippedAndTheMessagesAreTaken(frame: CGRect) {
        LarkPane.expectTranscript(LarkPane.outcome(LarkParts.bare()), "control: no zero-size part")
        let text = [LarkConversation.group(at: 0), LarkConversation.text(Self.extra, at: 1, frame: frame)]
        let outcome = LarkPane.outcome(Self.withInList(text))
        #expect(!outcome.lines.contains { $0.contains(Self.extra) }, "a text framed \(frame) was taken: \(outcome.lines)")
        LarkPane.expectTranscript(outcome, "a text framed \(frame)")
        let group = Self.inside(LarkConversation.group(at: 0), frame: frame)
        let grouped = LarkPane.outcome(Self.withInList(group))
        #expect(!grouped.lines.contains { $0.contains(Self.extra) }, "the text of a group framed \(frame) was taken: \(grouped.lines)")
        LarkPane.expectTranscript(grouped, "a group framed \(frame)")
    }

    @Test(arguments: nested)
    func aPartInsideTheListThatIsMarkedAsLeftOutIsNeverGoneIntoAndTheMessagesAreTaken(subrole: String) {
        let outcome = LarkPane.outcome(Self.withInList(Self.inside(LarkConversation.group(at: 0, subrole: subrole))))
        #expect(!outcome.lines.contains { $0.contains(Self.extra) }, "the text inside a \(subrole) part was taken: \(outcome.lines)")
        LarkPane.expectTranscript(outcome, "a \(subrole) part in the list")
    }

    @Test(arguments: [kAXTextFieldRole, kAXComboBoxRole, kAXTextAreaRole, kAXSecureTextFieldSubrole])
    func aTextInputInsideTheListIsNeverReadAndTheMessagesAreTaken(role: String) {
        let input = LarkNode(depth: 0, role: role == kAXSecureTextFieldSubrole ? kAXTextFieldRole : role,
                             subrole: role == kAXSecureTextFieldSubrole ? role : "", value: Self.extra, frame: LarkReal.row(5))
        let tree = LarkTree(LarkConversation.window(Self.withInList([input])))
        let watched = LarkWatchedTree(base: tree)
        let outcome = LarkPane.outcome(watched, focused: watched.focused)
        #expect(!outcome.lines.contains { $0.contains(Self.extra) }, "the value of a \(role) in the list was taken: \(outcome.lines)")
        LarkPane.expectTranscript(outcome, "a \(role) in the list")
        let field = tree.index(of: Self.extra) ?? -1
        #expect(!watched.calls.valueReads.contains(field), "the value of a \(role) in the list was read")
    }

    @Test(arguments: ["AXApplicationAlertDialog", "AXApplicationDialog"], ["beside the page", "beside the column", "beside the list", "in the list"])
    func aDialogAnywhereInThePageMeansNothingIsTaken(subrole: String, place: String) {
        LarkPane.expectTranscript(LarkPane.outcome(LarkParts.bare()), "control: no dialog")
        let dialog = Self.inside(LarkConversation.group(at: 0, subrole: subrole), text: "Dialog: Forward to Gus?", frame: LarkReal.aboveBox)
        var parts = LarkParts.bare()
        switch place {
        case "beside the page": parts.besidePage = dialog
        case "beside the column": parts.besideColumn = dialog
        case "beside the list": parts.besideList = dialog
        default: parts.inList = dialog
        }
        LarkPane.expectNothing(LarkPane.outcome(parts), "a \(subrole) \(place)", because: LarkReason.dialog)
    }

    @Test(arguments: ["AXLandmarkNavigation", "AXLandmarkComplementary", "AXTabPanel", "AXLandmarkBanner"], ["beside the page", "beside the column"])
    func aLandmarkElsewhereInThePageIsNotReadAndTheMessagesAreTaken(subrole: String, place: String) {
        let landmark = Self.inside(LarkConversation.group(at: 0, subrole: subrole), text: Self.chats[0], frame: LarkReal.sidebarOverlap)
        var parts = LarkParts.bare()
        if place == "beside the page" { parts.besidePage = landmark } else { parts.besideColumn = landmark }
        let outcome = LarkPane.outcome(parts)
        #expect(!outcome.lines.contains { $0.contains(Self.chats[0]) }, "the text of a \(subrole) \(place) was taken: \(outcome.lines)")
        LarkPane.expectTranscript(outcome, "a \(subrole) \(place)")
    }

    @Test func textsWithTheSameTopKeepLeftToRightThenTreeOrder() {
        let top = LarkLine(text: "Tie top: above both", frame: LarkReal.row(0))
        let bottom = LarkLine(text: "Tie bottom: below both", frame: LarkReal.row(3))
        let right = LarkLine(text: "Tie right: first in the tree", frame: CGRect(x: 960, y: 260, width: 200, height: 40))
        let left = LarkLine(text: "Tie left: second in the tree", frame: CGRect(x: 740, y: 260, width: 200, height: 20))
        let same = LarkLine(text: "Tie same: third in the tree", frame: CGRect(x: 740, y: 260, width: 200, height: 20))
        var parts = LarkParts.bare()
        parts.lines = [bottom, right, left, same, top]
        let expected = [top.text, left.text, same.text, right.text, bottom.text]
        #expect(LarkPane.outcome(parts).lines == expected, "equal tops left their tree order")
    }

    static let order = ["Order one: the oldest line on screen", "Order two: the second line on screen",
                        "Order three: the third line on screen", "Order four: the newest line on screen"]

    static func expectNewestTwo(_ lines: [String], _ reason: String) {
        let joined = lines.joined(separator: "\n")
        #expect(lines.last == Self.order[3], "\(reason): the newest text is not last: \(lines)")
        #expect(joined.contains("three") && joined.contains("newest"), "\(reason): the two bottom-most texts were not taken: \(lines)")
        #expect(!joined.contains("oldest") && !joined.contains("second"), "\(reason): an upper text was taken instead: \(lines)")
        #expect(lines.count == 2, "\(reason): expected the two bottom-most texts, got \(lines)")
    }

    @Test func theCharacterLimitKeepsTheNewestInScreenOrderWhateverTheTreeOrder() {
        var parts = LarkParts.bare()
        parts.lines = LarkReal.lines(Self.order, from: 0)
        Self.expectNewestTwo(LarkPane.outcome(parts, characters: 70).lines, "control: tree order = screen order")
        parts.lines = Array(parts.lines.reversed())
        Self.expectNewestTwo(LarkPane.outcome(parts, characters: 70).lines, "the tree in reverse order")
    }

    @Test func aListWithMoreElementsThanTheWalkMayVisitTakesNothing() {
        LarkPane.expectTranscript(LarkPane.outcome(LarkParts.bare(), elements: 6000), "control: within the element limit")
        LarkPane.expectNothing(LarkPane.outcome(LarkParts.bare(), elements: 20), "a page beyond the element limit", because: LarkReason.notWhole)
    }

    static func deep(_ levels: Int) -> LarkParts {
        let frame = LarkReal.row(5)
        var nodes = (0..<levels).map { LarkConversation.group(at: $0, frame: frame) }
        nodes.append(LarkConversation.text(extra, at: levels, frame: frame))
        return withInList(nodes)
    }

    @Test func aBranchDeeperThanFortyLevelsBelowTheListMeansTheListCannotBeCheckedAndTakesNothing() {
        let control = LarkPane.outcome(Self.deep(30))
        #expect(control.lines == LarkConversation.transcript + [Self.extra], "control: a branch 30 levels deep gave \(control.lines)")
        LarkPane.expectNothing(LarkPane.outcome(Self.deep(45)), "a branch 45 levels below the list", because: LarkReason.notWhole)
    }
}
