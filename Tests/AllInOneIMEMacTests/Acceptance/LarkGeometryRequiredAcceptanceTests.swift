import AllInOneIMECore
import ApplicationServices
import CoreGraphics
import Testing

struct LarkGeometryRequiredAcceptanceTests {
    static let messages = LarkConversation.messages
    static let chatTexts = LarkConversation.chatListTexts

    enum Rail: String, CaseIterable, CustomTestStringConvertible {
        case left, right
        var frame: CGRect { self == .left ? LarkGeometry.leftRail : LarkGeometry.rightRail }
        var testDescription: String { rawValue }
    }

    struct Case: CustomTestStringConvertible {
        let shape: LarkChatListShape
        let rail: Rail
        var testDescription: String { "\(shape.rawValue) in the \(rail.rawValue) rail" }
    }

    static let cases = LarkChatListShape.allCases.flatMap { shape in Rail.allCases.map { Case(shape: shape, rail: $0) } }

    static func wrapped(_ shape: LarkChatListShape, sidebar: CGRect?, messages: CGRect?, box: CGRect?) -> [LarkNode] {
        [LarkConversation.group(at: 11)] + LarkConversation.chatList(shape, at: 12, frame: sidebar)
            + LarkConversation.messageList(at: 12, frame: messages) + LarkConversation.composer(at: 11, frame: box)
    }

    static func expectNothing(_ result: (lines: [String], source: FrontContext.Source?), _ reason: String) {
        #expect(result.lines.isEmpty && result.source == nil, "\(reason): \(result.lines)")
        #expect(LarkPane.taken(result.lines, from: chatTexts + messages).isEmpty, "\(reason): text was taken: \(result.lines)")
    }

    @Test(arguments: LarkChatListShape.allCases)
    func oneUnframedWrapperHoldingASidebarOfOtherChatsAndTheMessagesTakesNothing(shape: LarkChatListShape) {
        let body = Self.wrapped(shape, sidebar: nil, messages: nil, box: nil)
        let tree = LarkTree(LarkConversation.window(around: body))
        let inWeb = tree.nodes.filter { $0.role == kAXStaticTextRole as String && $0.depth > 10 }.map(\.value)
        #expect(Self.chatTexts.allSatisfy(inWeb.contains) && Self.messages.allSatisfy(inWeb.contains), "premise: the web area lacks the chats or the messages")
        #expect(tree.nodes.filter { $0.role == kAXTextAreaRole as String }.count == 1, "premise: not exactly one message box")
        Self.expectNothing(LarkPane.read(tree, focused: tree.focused), "an unframed wrapper with a sidebar (\(shape.rawValue)) and the messages")
    }

    @Test(arguments: cases)
    func theSameWrapperWithFramesGivesTheMessagesAndNoChatText(shape: Case) {
        let body = Self.wrapped(shape.shape, sidebar: shape.rail.frame, messages: LarkGeometry.messages, box: LarkGeometry.box)
        let (lines, source) = LarkPane.read(body)
        #expect(LarkPane.taken(lines, from: Self.chatTexts).isEmpty, "a sidebar (\(shape.testDescription)) was taken: \(lines)")
        #expect(source != nil && lines == Self.messages, "the wrapper with a framed sidebar (\(shape.testDescription)) gave \(lines)")
    }

    @Test func theUnframedTwinOfThePlainConversationTakesNothing() {
        let framed = LarkPane.read(LarkConversation.conversation(at: 11))
        #expect(framed.lines == Self.messages, "control: the framed conversation gave \(framed.lines)")
        let tree = LarkTree(LarkConversation.window(framed: false))
        Self.expectNothing(LarkPane.read(tree, focused: tree.focused), "the plain conversation with no frame at all")
    }

    @Test(arguments: [0, 3])
    func aFramedBoxWithOneMessageTextWithoutAFrameTakesNothing(unframed: Int) {
        #expect(LarkPane.read(LarkConversation.conversation(at: 11)).lines == Self.messages, "control: the framed conversation was not read")
        var body = LarkConversation.conversation(at: 11)
        let texts = body.indices.filter { body[$0].role == kAXStaticTextRole as String && Self.messages.contains(body[$0].value) }
        body[texts[unframed]].frame = nil
        Self.expectNothing(LarkPane.read(body), "a framed box and message text \(unframed) without a frame")
    }

    @Test func anUnframedBoxWithEveryMessageTextFramedTakesNothing() {
        #expect(LarkPane.read(LarkConversation.conversation(at: 11)).lines == Self.messages, "control: the framed conversation was not read")
        let body = LarkConversation.messageList(at: 11) + LarkConversation.composer(at: 11, frame: nil)
        Self.expectNothing(LarkPane.read(body), "framed messages and a box without a frame")
    }

    @Test(arguments: LarkChatListShape.allCases)
    func aChatListBelowTheBoxInItsColumnIsNotTakenAndTheMessagesAboveAre(shape: LarkChatListShape) {
        let body = LarkConversation.conversation(at: 11) + LarkConversation.chatList(shape, at: 11, frame: LarkGeometry.belowBox)
        let (lines, _) = LarkPane.read(body)
        #expect(LarkPane.taken(lines, from: Self.chatTexts).isEmpty, "a chat list (\(shape.rawValue)) below the box was taken: \(lines)")
        #expect(lines == Self.messages, "the messages above a chat list below the box gave \(lines)")
    }

    @Test func aHintBelowTheBoxInItsColumnIsNotTakenAndTheMessagesAboveAre() {
        let hint = "Hint: press Enter to send"
        let body = LarkConversation.conversation(at: 11) + [LarkConversation.group(at: 11), LarkConversation.text(hint, at: 12, frame: LarkGeometry.belowBox)]
        let (lines, _) = LarkPane.read(body)
        #expect(!lines.contains { $0.contains(hint) }, "a hint below the box was taken: \(lines)")
        #expect(lines == Self.messages, "the messages above a hint below the box gave \(lines)")
    }

    @Test func aHintAfterTheBoxButFramedAboveItIsTakenAsTheGeometryDecides() {
        let note = "Note: pinned message"
        let body = LarkConversation.conversation(at: 11) + [LarkConversation.group(at: 11), LarkConversation.text(note, at: 12, frame: LarkGeometry.header)]
        let (lines, _) = LarkPane.read(body)
        #expect(lines.contains(note), "text after the box in the tree but framed above it in its column was left out: \(lines)")
    }

    @Test func twoFramedMessageBoxesTakeNothing() {
        #expect(LarkPane.read(LarkConversation.conversation(at: 11)).lines == Self.messages, "control: one framed box was not read")
        let other = CGRect(x: 300, y: 560, width: 500, height: 40)
        let second = [LarkConversation.group(at: 11, frame: other), LarkNode(depth: 12, role: kAXTextAreaRole as String, value: "Second box", frame: other)]
        Self.expectNothing(LarkPane.read(LarkConversation.conversation(at: 11) + second), "two framed message boxes")
    }
}
