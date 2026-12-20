import AllInOneIMECore
import ApplicationServices
import CoreGraphics
import Testing

struct LarkPaneAcceptanceTests {
    static let messages = LarkConversation.messages
    static let chatTexts = LarkConversation.chatListTexts

    static func control(_ body: [LarkNode], sourceLine: Int = #line) {
        let lines = LarkPane.read(body).lines
        #expect(lines == messages, "control: the twin tree without the extra part didn't give the messages (line \(sourceLine)): \(lines)")
    }

    static func noChatText(_ lines: [String], _ reason: String) {
        #expect(LarkPane.taken(lines, from: chatTexts).isEmpty, "\(reason): \(LarkPane.taken(lines, from: chatTexts))")
    }

    @Test(arguments: LarkChatListShape.allCases)
    func aChatListBesideTheMessagesInTheSameWebAreaIsNeverTaken(shape: LarkChatListShape) {
        Self.control(LarkConversation.conversation(at: 11))
        let body = LarkConversation.chatList(shape, at: 11) + LarkConversation.conversation(at: 11)
        let (lines, _) = LarkPane.read(body)
        Self.noChatText(lines, "an unmarked chat list (\(shape.rawValue)) beside the messages was taken with them")
    }

    @Test func aChatListAfterTheMessageBoxIsNotTaken() {
        Self.control(LarkConversation.conversation(at: 11))
        let body = LarkConversation.conversation(at: 11) + LarkConversation.chatList(.list, at: 11)
        let (lines, _) = LarkPane.read(body)
        Self.noChatText(lines, "a chat list after the message box's branch was taken")
    }

    @Test func aChatListAboveTheGroupThatHoldsTheMessagesAndTheBoxIsNotTaken() {
        Self.control(LarkConversation.conversation(at: 11))
        let body = LarkConversation.chatList(.wrappedGroups, at: 11) + [LarkConversation.group(at: 11)]
            + LarkConversation.conversation(at: 12)
        let (lines, _) = LarkPane.read(body)
        Self.noChatText(lines, "a chat list above the nearest group holding messages and the box was taken")
        #expect(lines == Self.messages, "the messages of the group around the box were not read as they are: \(lines)")
    }

    @Test(arguments: [kAXListRole, kAXTableRole, kAXOutlineRole, kAXGridRole])
    func twoListsHoldingTextInOnePartTakeNothing(role: String) {
        let pane = [LarkConversation.group(at: 11)]
        Self.control(pane + LarkConversation.listOf(Self.messages, role: role, at: 12) + LarkConversation.composer(at: 11))
        let both = pane + LarkConversation.listOf(LarkConversation.chatListTexts, role: role, at: 12)
            + LarkConversation.listOf(Self.messages, role: role, at: 12) + LarkConversation.composer(at: 11)
        let (lines, _) = LarkPane.read(both)
        Self.noChatText(lines, "a chat list and the message list (both \(role)) in one part were taken together")
        #expect(lines.isEmpty, "two lists holding text in one part gave \(lines)")
    }

    @Test func aWebAreaWithoutAnAXTextAreaTakesNothing() {
        Self.control(LarkConversation.conversation(at: 11))
        let (lines, source) = LarkPane.read(LarkConversation.chatList(.list, at: 11) + LarkConversation.messageList(at: 11))
        #expect(lines.isEmpty && source == nil, "a web area with no message box gave \(lines)")
    }

    @Test func twoAXTextAreasTakeNothing() {
        Self.control(LarkConversation.conversation(at: 11))
        let second = [LarkConversation.group(at: 11), LarkNode(depth: 12, role: kAXTextAreaRole as String, value: "Second box")]
        let (lines, source) = LarkPane.read(LarkConversation.conversation(at: 11) + second)
        #expect(lines.isEmpty && source == nil, "a web area with two message boxes gave \(lines)")
    }

    @Test(arguments: [kAXTextFieldRole, kAXComboBoxRole])
    func aTextFieldOrComboBoxIsNeverTheMessageBoxAndItsValueIsNeverTaken(role: String) {
        Self.control(LarkConversation.conversation(at: 11))
        let box = [LarkConversation.group(at: 11), LarkNode(depth: 12, role: role, value: "Typed in a field: not-a-message")]
        let (lines, source) = LarkPane.read(LarkConversation.messageList(at: 11) + box)
        #expect(lines.isEmpty && source == nil, "a web area whose only input is an \(role) gave \(lines)")
    }

    @Test func aHeaderAboveTheMessagesIsTakenOnlyWhereTheFramesShowItInTheBoxsColumn() {
        let header = "Header: Dana Example"
        func body(frames: Bool) -> [LarkNode] {
            let (top, list, box) = frames ? (LarkGeometry.header, LarkGeometry.messages, LarkGeometry.box) : (nil, nil, nil)
            return [LarkConversation.group(at: 11, frame: top), LarkConversation.text(header, at: 12, frame: top)]
                + LarkConversation.messageList(at: 11, frame: list) + LarkConversation.composer(at: 11, frame: box)
        }
        let framed = LarkPane.read(body(frames: true)).lines
        #expect(framed == [header] + Self.messages, "control: the header and the messages, both over the box, were not taken in order: \(framed)")
        let unframed = LarkPane.read(body(frames: false))
        #expect(unframed.lines.isEmpty && unframed.source == nil, "two parts with no frames known were taken: \(unframed.lines)")
    }

    @Test func aSidebarOfPlainGroupsLeftOfTheBoxIsAPartThatDoesNotStandInItsColumn() {
        let list = LarkConversation.messageList(at: 11, frame: LarkGeometry.messages)
        let composer = LarkConversation.composer(at: 11, frame: LarkGeometry.box)
        #expect(LarkPane.read(list + composer).lines == Self.messages, "control: framed messages and box were not read")
        let sidebar = LarkConversation.chatList(.wrappedGroups, at: 11, frame: LarkGeometry.leftRail)
        let (lines, source) = LarkPane.read(sidebar + list + composer)
        Self.noChatText(lines, "a sidebar wholly left of the box was taken")
        #expect(source == nil, "two parts, one not over the box, gave \(lines)")
    }

    @Test(arguments: [LarkGeometry.leftRail, LarkGeometry.rightRail])
    func textWhollyLeftOrRightOfTheBoxInsideThePaneTakesNothing(rail: CGRect) {
        let pane = [LarkConversation.group(at: 11, frame: LarkGeometry.messages)]
        let list = LarkConversation.messageList(at: 12, frame: LarkGeometry.messages)
        let composer = LarkConversation.composer(at: 11, frame: LarkGeometry.box)
        #expect(LarkPane.read(pane + list + composer).lines == Self.messages, "control: framed messages in one pane were not read")
        let (lines, source) = LarkPane.read(pane + LarkConversation.chatItems(at: 12, frame: rail) + list + composer)
        Self.noChatText(lines, "text beside the box's column (x \(rail.minX)) was taken")
        #expect(source == nil, "a pane with text wholly beside the box gave \(lines)")
    }
}
