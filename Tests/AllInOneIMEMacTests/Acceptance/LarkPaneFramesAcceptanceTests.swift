import AllInOneIMECore
import CoreGraphics
import Testing

struct LarkPaneFramesAcceptanceTests {
    static let messages = LarkConversation.messages
    static let chatTexts = LarkConversation.chatListTexts

    static func pane(_ column: CGRect?, _ list: CGRect?, _ box: CGRect?, chat: [LarkNode] = []) -> [LarkNode] {
        [LarkConversation.group(at: 11, frame: column)] + chat + LarkConversation.messageList(at: 12, frame: list)
            + LarkConversation.composer(at: 11, frame: box)
    }

    static func controls() {
        let framed = LarkPane.read(pane(LarkGeometry.messages, LarkGeometry.messages, LarkGeometry.box)).lines
        #expect(framed == messages, "control: everything framed, no rail, gave \(framed)")
        let unframed = LarkPane.read(pane(nil, nil, nil))
        #expect(unframed.lines.isEmpty && unframed.source == nil, "everything unframed, no rail, gave \(unframed.lines)")
    }

    @Test(arguments: [LarkGeometry.leftRail, LarkGeometry.rightRail])
    func aBoxWhoseFrameIsUnknownDoesNotSwitchOffTheCheckForTextWithAKnownFrame(rail: CGRect) {
        Self.controls()
        let chat = LarkConversation.chatItems(at: 12, frame: rail)
        let (lines, source) = LarkPane.read(Self.pane(LarkGeometry.messages, LarkGeometry.messages, nil, chat: chat))
        #expect(LarkPane.taken(lines, from: Self.chatTexts).isEmpty, "framed chat text beside an unframed box was taken: \(lines)")
        #expect(source == nil, "a box with no frame and text with frames gave \(lines)")
    }

    @Test func textWithNoFrameInsideAPaneWhoseBoxAndMessagesAreFramedIsNotTaken() {
        Self.controls()
        let chat = LarkConversation.chatItems(at: 12)
        let (lines, source) = LarkPane.read(Self.pane(LarkGeometry.messages, LarkGeometry.messages, LarkGeometry.box, chat: chat))
        #expect(LarkPane.taken(lines, from: Self.chatTexts).isEmpty, "unframed chat text beside a framed box was taken: \(lines)")
        #expect(source == nil, "a framed box with unframed text gave \(lines)")
    }
}

@Suite(.serialized)
struct LarkElectronConversationGuardTests {
    @Test func anElectronChatAppsFocusedWebAreaWithAProperConversationStillGivesNothing() throws {
        let body = LarkConversation.conversation(at: 3)
        let nodes = [LarkNode(depth: 0, role: "AXWindow"), LarkConversation.group(at: 1),
                     LarkNode(depth: 2, role: "AXWebArea", focused: true)] + body
        let report = try ChatWebAreaReadAcceptanceTests.read("electron", nodes)
        #expect(report["kind"] == ChatWebAreaReadAcceptanceTests.electronKind, "premise: not told as an Electron app: \(report["kind"] ?? "?")")
        #expect(report["front"]?.hasPrefix("not done") == false, "premise: the read didn't end: \(report)")
        let text = report["frontText"] ?? ""
        for message in LarkConversation.messages { #expect(!text.contains(message), "an Electron web area's message was taken: \(message)") }
        #expect(report["front"] != "read", "an Electron chat app's web area gave a conversation: \(text)")
    }
}
