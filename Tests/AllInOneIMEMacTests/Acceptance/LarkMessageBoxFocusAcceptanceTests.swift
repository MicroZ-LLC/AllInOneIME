import AllInOneIMEMac
import Testing

struct LarkMessageBoxFocusAcceptanceTests {
    static let messages = LarkConversation.messages
    static let leftOutSubroles = ["AXApplicationAlert", "AXApplicationStatus", "AXUserInterfaceTooltip", "AXLandmarkBanner", "AXLandmarkSearch"]
    static let searchText = "Search results: unrelated line"

    static func box(inside subrole: String = "", textSubrole: String = "", focus: LarkConversation.ComposerFocus = .box,
                    at depth: Int = 11) -> [LarkNode] {
        let inner = LarkNode(depth: depth + 1, role: "AXTextArea", subrole: textSubrole, value: "typed here", axFocused: focus == .box,
                             frame: LarkGeometry.box)
        let focused = LarkNode(depth: depth + 2, role: "AXGroup", axFocused: focus == .inside, frame: LarkGeometry.box)
        return [LarkNode(depth: depth, role: "AXGroup", subrole: subrole, frame: LarkGeometry.box), inner, focused]
    }

    static let noBox = "no message box yet"
    static let noFocus = "the message box does not have the focus"
    static let unanswered = "a read in the page was not answered yet"

    static func read(_ body: [LarkNode]) -> LarkWebAreaTimeAcceptanceTests.Outcome {
        LarkWebAreaTimeAcceptanceTests.read(LarkWatchedTree(base: LarkTree(LarkConversation.window(around: body))))
    }

    static func expectNothing(_ body: [LarkNode], _ what: String, reason: String) {
        let outcome = read(body)
        let lines = outcome.lines
        #expect(lines.isEmpty && outcome.source == nil, "\(what): the read gave \(lines)")
        #expect(outcome.refusal == reason, "\(what): the reason was \(outcome.refusal ?? "none"), not \(reason)")
        #expect(LarkPane.taken(lines, from: messages + LarkConversation.sidebarTexts).isEmpty, "\(what): text of the page was taken: \(lines)")
    }

    static func expectMessages(_ body: [LarkNode], _ what: String) {
        let outcome = read(body)
        let lines = outcome.lines
        #expect(outcome.source != nil && lines == messages, "\(what): the read gave \(lines)")
        #expect(!lines.contains { $0.contains("typed here") || $0.contains(LarkConversation.draft) }, "\(what): the draft was taken: \(lines)")
    }

    @Test(arguments: leftOutSubroles)
    func aTextAreaInsideAnAlertStatusTooltipBannerOrSearchIsNotTheMessageBoxSoThePageGivesNothing(subrole: String) {
        let page = LarkConversation.messageList(at: 11)
        Self.expectMessages(page + Self.box(), "control: the same text area outside a \(subrole) group")
        Self.expectNothing(page + Self.box(inside: subrole), "the only text area is inside a \(subrole) group", reason: Self.noBox)
    }

    @Test func aSearchFieldTextAreaIsNeverTheMessageBox() {
        let page = LarkConversation.messageList(at: 11)
        Self.expectMessages(page + Self.box(), "control: a plain text area")
        Self.expectNothing(page + Self.box(textSubrole: "AXSearchField"), "the only text area is an AXSearchField", reason: Self.noBox)
    }

    @Test func aMessageBoxThatDoesNotHoldTheFocusTakesNothing() {
        Self.expectMessages(LarkConversation.messageList(at: 11) + LarkConversation.composer(at: 11), "control: the composer holds the focus")
        Self.expectNothing(LarkConversation.messageList(at: 11) + LarkConversation.composer(at: 11, focus: .none), "the composer holds no focus", reason: Self.noFocus)
    }

    @Test func aFocusOnAnElementInsideTheMessageBoxIsEnoughAndNoValueInsideTheBoxIsRead() throws {
        let page = LarkConversation.messageList(at: 11) + LarkConversation.composer(at: 11, focus: .inside)
        Self.expectMessages(page, "the focus is on an element inside the box")
        let tree = LarkTree(LarkConversation.window(around: page))
        let watched = LarkWatchedTree(base: tree)
        let outcome = LarkWebAreaTimeAcceptanceTests.read(watched)
        #expect(outcome.lines == Self.messages, "the watched read gave \(outcome.lines)")
        let area = try #require(tree.nodes.firstIndex { $0.role == "AXTextArea" })
        let inside = (area..<tree.nodes.count).prefix { $0 == area || tree.nodes[$0].depth > tree.nodes[area].depth }
        let reads = watched.calls.valueReads.filter { inside.contains($0) }
        #expect(reads.isEmpty, "a value inside the message box was read: \(reads.map { tree.nodes[$0].value })")
    }

    @Test(arguments: leftOutSubroles)
    func aMultilineTextAreaInsideALeftOutGroupIsNotASecondBox(subrole: String) {
        let extra = [LarkNode(depth: 11, role: "AXGroup", subrole: subrole, frame: LarkGeometry.header),
                     LarkConversation.text(Self.searchText, at: 12, frame: LarkGeometry.header),
                     LarkNode(depth: 12, role: "AXTextArea", value: "query", frame: LarkGeometry.header)]
        let page = LarkConversation.messageList(at: 11) + LarkConversation.composer(at: 11) + extra
        let outcome = Self.read(page)
        let lines = outcome.lines
        #expect(outcome.source != nil && lines == Self.messages, "a \(subrole) group holding a text area beside the focused composer gave \(lines)")
        #expect(!lines.contains { $0.contains(Self.searchText) }, "text of the \(subrole) group was taken: \(lines)")
    }

    @Test func aFocusInsideALeftOutTextAreaDoesNotMakeTheUnfocusedComposerTheBox() {
        let search = [LarkNode(depth: 11, role: "AXGroup", subrole: "AXLandmarkSearch", frame: LarkGeometry.header),
                      LarkNode(depth: 12, role: "AXTextArea", value: "query", axFocused: true, frame: LarkGeometry.header)]
        Self.expectMessages(LarkConversation.messageList(at: 11) + LarkConversation.composer(at: 11), "control: the composer holds the focus")
        Self.expectNothing(LarkConversation.messageList(at: 11) + LarkConversation.composer(at: 11, focus: .none) + search,
                           "the focus is in a search text area and the composer holds none", reason: Self.noFocus)
    }

    @Test func aMessageBoxWhoseFocusReadIsNotAnsweredWithTimeLeftTakesNothingForTheReasonARead() throws {
        let tree = LarkTree(LarkConversation.window(around: LarkConversation.messageList(at: 11) + LarkConversation.composer(at: 11)))
        let control = LarkWebAreaTimeAcceptanceTests.read(LarkWatchedTree(base: tree))
        #expect(control.lines == Self.messages, "control: the tree answering gave \(control.lines)")
        let box = try #require(tree.nodes.firstIndex { $0.axFocused })
        let outcome = LarkWebAreaTimeAcceptanceTests.read(LarkWatchedTree(base: tree, unansweredFocus: [box]))
        #expect(outcome.lines.isEmpty && outcome.source == nil, "the focus read of the box was not answered, yet the read gave \(outcome.lines)")
        #expect(outcome.refusal == Self.unanswered, "the reason was \(outcome.refusal ?? "none"), not \(Self.unanswered)")
    }

    @Test func aMessageBoxWhoseChildrenReadIsNotAnsweredWithTimeLeftTakesNothingForTheReasonARead() throws {
        let tree = LarkTree(LarkConversation.window(around: LarkConversation.messageList(at: 11) + LarkConversation.composer(at: 11, focus: .inside)))
        let control = LarkWebAreaTimeAcceptanceTests.read(LarkWatchedTree(base: tree))
        #expect(control.lines == Self.messages, "control: the tree answering gave \(control.lines)")
        let area = try #require(tree.nodes.firstIndex { $0.role == "AXTextArea" })
        let outcome = LarkWebAreaTimeAcceptanceTests.read(LarkWatchedTree(base: tree, unansweredChildren: [area]))
        #expect(outcome.lines.isEmpty && outcome.source == nil, "the children of the box were not answered, yet the read gave \(outcome.lines)")
        #expect(outcome.refusal == Self.unanswered, "the reason was \(outcome.refusal ?? "none"), not \(Self.unanswered)")
    }
}
