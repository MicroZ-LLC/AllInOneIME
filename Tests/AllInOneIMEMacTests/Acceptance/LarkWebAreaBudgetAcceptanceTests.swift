import AllInOneIMECore
import ApplicationServices
import Testing

struct LarkWebAreaBudgetAcceptanceTests {
    static let characters = LarkPane.characters
    static let messages = LarkConversation.messages

    enum Unanswered: String, CaseIterable, CustomTestStringConvertible {
        case children, role
        var testDescription: String { rawValue }
    }

    @Test func aNavigationPaneFirstRefusesTheWebAreaWhateverTheCharacterLimitLeavesRoomFor() {
        let long = LarkConversation.longMessages(characters: Self.characters)
        let plain = LarkPane.read(LarkConversation.messageList(at: 11, long) + LarkConversation.composer(at: 11))
        #expect(plain.lines.last == long.last, "control: the long conversation without a pane gave \(plain.lines.count) lines")
        #expect(plain.lines.joined(separator: "\n").count <= Self.characters, "control: the newest weren't kept within the limit")
        let short = LarkPane.read(LarkConversation.navigation(at: 11) + LarkConversation.conversation(at: 11))
        let enough = LarkPane.read(LarkConversation.navigation(at: 11) + LarkConversation.messageList(at: 11, long)
            + LarkConversation.composer(at: 11))
        #expect(short.source == nil, "the short conversation beside a navigation pane gave \(short.lines)")
        #expect(enough.source == nil, "the long conversation beside a navigation pane gave \(enough.lines.count) lines")
        #expect(LarkPane.taken(enough.lines, from: LarkConversation.otherChats).isEmpty, "the navigation pane's chats were taken")
    }

    @Test func aWebAreaWithMoreElementsThanTheWalkMayVisitTakesNothing() {
        let body = LarkConversation.conversation(at: 11)
        let whole = LarkPane.read(body, elements: 6000)
        #expect(whole.lines == Self.messages, "control: the conversation within the element limit gave \(whole.lines)")
        let cut = LarkPane.read(body, elements: 20)
        #expect(cut.lines.isEmpty && cut.source == nil, "a web area beyond the element limit gave \(cut.lines)")
    }

    @Test func aBranchDeeperThanFortyLevelsMeansTheWebAreaCannotBeCheckedAndTakesNothing() {
        func deep(_ levels: Int) -> [LarkNode] {
            (0..<levels).map { LarkConversation.group(at: 11 + $0) } + LarkConversation.conversation(at: 11)
        }
        #expect(LarkPane.read(deep(30)).lines == Self.messages, "control: a branch 30 levels deep spoiled the read")
        let (lines, source) = LarkPane.read(deep(45))
        #expect(lines.isEmpty && source == nil, "a branch 45 levels under the web area gave \(lines)")
    }

    @Test(arguments: Unanswered.allCases)
    func aReadNotAnsweredInAnEarlyBranchMeansNothingIsTakenFromALaterOne(kind: Unanswered) {
        let body = [LarkConversation.group(at: 11), LarkConversation.group(at: 12)] + LarkConversation.conversation(at: 11)
        let tree = LarkTree(LarkConversation.window(around: body))
        let early = tree.focused + 1
        let controlRead = LarkPane.read(LarkWatchedTree(base: tree), focused: tree.focused)
        #expect(controlRead.lines == Self.messages, "control: the tree with every read answered gave \(controlRead.lines)")
        let watched = LarkWatchedTree(base: tree, unansweredChildren: kind == .children ? [early] : [],
                                      unansweredRoles: kind == .role ? [early] : [])
        let (lines, source) = LarkPane.read(watched, focused: tree.focused)
        #expect(lines.isEmpty && source == nil, "a branch whose \(kind.rawValue) read wasn't answered let a later branch's text through: \(lines)")
    }

    @Test func aTreeWhoseTimeIsUpBeforeTheWholeWebAreaWasCheckedTakesNothing() {
        let tree = LarkTree(LarkConversation.window(around: LarkConversation.conversation(at: 11)))
        let control = LarkPane.read(LarkWatchedTree(base: tree), focused: tree.focused)
        #expect(control.lines == Self.messages, "control: the tree within its time gave \(control.lines)")
        let (lines, source) = LarkPane.read(LarkWatchedTree(base: tree, timeUpAfter: 50), focused: tree.focused)
        #expect(lines.isEmpty && source == nil, "a tree whose time was up after 50 reads gave \(lines)")
    }
}
