import AllInOneIMECore
import AllInOneIMEMac
import Testing

struct LarkConversationWalkAcceptanceTests {
    static let characters = ReplyContext.Limits.message
    static let elements = 6000

    static func read(_ tree: LarkTree = LarkTree()) -> (lines: [String], source: FrontContext.Source?) {
        var walk = ConversationWalk(tree: tree, characters: characters, elements: elements)
        walk.tellsSides = ConversationRows.isBubbleChat(LarkConversation.larkID)
        let source = walk.source(above: tree.focused)
        guard case let .conversation(_, messages, _)? = source else { return ([], source) }
        let lines = messages.flatMap { $0.split(separator: "\n").map(String.init) }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return (lines, source)
    }

    @Test func premiseTheFixtureIsLarksMeasuredShape() {
        let tree = LarkTree()
        #expect(tree.nodes[tree.focused].role == "AXWebArea", "premise: the focus is not a web area")
        #expect(tree.nodes.filter { $0.role == "AXWebArea" }.count == 2, "premise: the window doesn't hold two web areas")
        var chain: [String] = []
        var current = tree.focused
        while let parent = tree.parent(of: current) {
            chain.append(tree.nodes[parent].role)
            current = parent
        }
        #expect(chain == ["AXScrollArea"] + Array(repeating: "AXGroup", count: 8) + ["AXWindow"], "premise: the ancestors are \(chain)")
    }

    @Test func aFocusedWebAreaGivesTheConversationInScreenOrder() {
        let (lines, source) = Self.read()
        #expect(source != nil, "the walk started at Lark's focused web area gave no conversation")
        #expect(lines == LarkConversation.messages,
                "the conversation is not every message, oldest first and newest last: \(lines)")
    }

    @Test func nothingFromOutsideTheFocusedWebAreaIsTaken() {
        let (lines, _) = Self.read()
        #expect(lines.contains(LarkConversation.messages[0]), "premise: no message was read at all: \(lines)")
        for outside in LarkConversation.sidebarTexts + [LarkConversation.otherWebAreaText] {
            #expect(!lines.contains { $0.contains(outside) }, "text from outside the focused web area was taken: \(outside)")
        }
    }

    @Test func theMessageBoxIsNotTakenAsAMessage() {
        let (lines, _) = Self.read()
        #expect(lines.contains(LarkConversation.messages[0]), "premise: no message was read at all: \(lines)")
        for typed in [LarkConversation.draft] {
            #expect(!lines.contains { $0.contains(typed) }, "the message box's text was taken as a message: \(typed)")
        }
    }

    @Test func aSecureFieldsValueNeverAppears() {
        let (lines, _) = Self.read()
        #expect(lines.contains(LarkConversation.messages[0]), "premise: no message was read at all: \(lines)")
        #expect(!lines.contains { $0.contains(LarkConversation.secret) }, "a secure text field's value was taken")
    }
}
