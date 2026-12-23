import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

struct AutocompleteChatMessagesAcceptanceTests {
    typealias Trees = ChatTrees

    @Test func p25_slacksRecordedWindowGivesThePanesMessagesOldestFirstEachOnceWithItsSender() throws {
        let (tree, field, list, rows) = try FrontContextFixtureTests.slack()
        let read = Trees.read(tree, app: Trees.slack, focused: field)
        try #require(read.count == rows.count, "\(read.map(\.text))")
        for (message, row) in zip(read, rows) {
            let inRow = tree.numbers(in: row)
            let sender = try #require(tree.nodes.indices.first { inRow.contains($0 + 1) && tree.nodes[$0].role == "AXButton" })
            let section = try #require(tree.nodes.indices.first { inRow.contains($0 + 1) && tree.nodes[$0].classes == "p-rich_text_section" })
            let words = try #require(tree.string(tree.children(of: section)[0], kAXValueAttribute))
            let name = try #require(tree.string(sender, kAXTitleAttribute))
            #expect(message.text.hasPrefix(name), "no sender first: \(message.text)")
            #expect(message.text.components(separatedBy: words).count == 2, "its text not once: \(message.text)")
            #expect(FixtureTree.elements(in: message.text).isSubset(of: inRow), "another row's text: \(message.text)")
            #expect(message.speaker == .unknown, "Slack doesn't tell the sides")
        }
        let elsewhere = FixtureTree.elements(in: read.map(\.text).joined(separator: "\n")).subtracting(tree.numbers(in: list))
        #expect(elsewhere.isEmpty, "read outside the list: \(elsewhere.sorted())")
    }

    @Test func p25_aChannelsMessagesComeOldestFirstWithoutTheSidebarOrTheTypingLine() throws {
        let read = try Trees.texts(Trees.channel(Trees.threeSaid, typing: "Bob Sample is typing"))
        #expect(read == Trees.threeSaid.map(\.line))
    }

    @Test func p25_aBubbleChatWithBothSidesTellsWhoWroteEachMessage() throws {
        let read = try Trees.read(Trees.bubbles(Trees.bothSides), app: Trees.messages)
        #expect(read.map(\.text) == Trees.bothSides.map(\.text), "the text itself, with no speaker written into it")
        #expect(read.map(\.speaker) == Trees.bothSides.map { $0.mine ? .me : .them })
    }

    @Test(arguments: [true, false])
    func p25_aBubbleChatWithOneSideSaysNobodyWroteIt(mine: Bool) throws {
        let side = Trees.bothSides.filter { $0.mine == mine }
        let read = try Trees.read(Trees.bubbles(side), app: Trees.messages)
        #expect(read.map(\.text) == side.map(\.text))
        #expect(read.allSatisfy { $0.speaker == .unknown }, "\(read.map(\.speaker))")
    }

    @Test func p25_anAppThatIsNoBubbleChatNeverTellsASide() throws {
        let read = try Trees.read(Trees.bubbles(Trees.bothSides), app: Trees.line)
        #expect(read.map(\.text) == Trees.bothSides.map(\.text))
        #expect(read.allSatisfy { $0.speaker == .unknown }, "\(read.map(\.speaker))")
    }

    static let dialog = """
    AXWindow (0,0,800,600) title=T5|nl=0
      AXWebArea (0,0,800,600) title=T5|nl=0
        AXGroup/AXApplicationDialog (200,100,400,400)
          AXStaticText (210,110,300,20) val=T20|nl=0
          AXStaticText (210,140,300,20) val=T40|nl=0
          AXStaticText (210,170,300,20) val=T30|nl=0
          AXTextArea (210,300,300,60) val=T1|nl=1 <== FOCUSED
    """

    @Test func p25_aDialogWithTextsButNoListGivesNothing() throws {
        let tree = FixtureTree(Self.dialog)
        try #require(try Trees.reply(tree) != nil, "premise: @reply takes the dialog's lines")
        for app in [Trees.slack, Trees.discord, Trees.whatsApp, Trees.line] {
            let read = try Trees.texts(tree, app: app)
            #expect(read.isEmpty, "\(app): \(read)")
        }
    }

    static func nativeWithoutSplitter(paneRows: Int) -> FixtureTree {
        var built = Trees.Built()
        built.add(0, "AXWindow/AXStandardWindow (0,0,800,800)", title: "Example window")
        built.add(1, "AXGroup (0,0,800,800)")
        built.add(2, "AXScrollArea (0,0,199,800)")
        built.add(3, "AXTable (0,0,199,800)")
        for index in 0..<4 {
            Trees.nativeRow("Elsewhere chat \(index)", x: 0, y: index * 40, width: 199, depth: 4, to: &built)
        }
        built.add(2, "AXGroup (200,0,600,800)")
        built.add(3, "AXScrollArea (200,40,600,640)")
        built.add(4, "AXTable (200,40,600,640)")
        for index in 0..<paneRows {
            Trees.nativeRow("Pane words \(index)", x: 200, y: 60 + index * 40, width: 600, depth: 5, to: &built)
        }
        Trees.field(&built, 3)
        return built.tree
    }

    @Test(arguments: [ChatTrees.messages, ChatTrees.whatsApp, ChatTrees.telegram, ChatTrees.line])
    func p25_anEmptyChatBesideTheListOfChatsGivesNothing(app: String) throws {
        let read = try Trees.texts(Self.nativeWithoutSplitter(paneRows: 0), app: app)
        #expect(read.isEmpty, "the list of chats: \(read)")
        let filled = try Trees.texts(Self.nativeWithoutSplitter(paneRows: 3), app: app)
        #expect(filled == ["Pane words 0", "Pane words 1", "Pane words 2"], "the same window with a chat in it")
    }

    @Test func p25_theTimeEndsAfterTheTypingLineAndBeforeTheListGivesNothing() throws {
        let tree = Trees.channel(Trees.threeSaid, typing: "Bob Sample is typing")
        let whole = SpentTree(tree: tree)
        let field = try #require(tree.focused)
        _ = Trees.read(whole, app: Trees.slack, focused: field)
        let typing = try #require(tree.nodes.indices.first { tree.nodes[$0].strings[kAXValueAttribute] == "Bob Sample is typing" })
        let list = try #require(tree.nodes.indices.last { tree.nodes[$0].role == "AXList" })
        let typed = try #require(whole.calls.log.lastIndex(of: "\(typing) \(kAXValueAttribute)"), "premise: the typing line isn't read")
        let listed = try #require(whole.calls.log.lastIndex(of: "\(list) children"), "premise: the list isn't read")
        try #require(typed < listed)
        for stop in (typed + 2)...(listed + 1) {
            for end in SpentTree.End.allCases {
                let read = Trees.read(SpentTree(tree: tree, stopsAt: stop, end: end), app: Trees.slack, focused: field)
                #expect(read.isEmpty, "\(end) at call \(stop): \(read.map(\.text))")
            }
        }
    }

    @Test(arguments: ChatTrees.recorded)
    func p25_theChatsNameIsNeverAskedFor(recorded: ChatTrees.Recorded) throws {
        let tree = SpentTree(tree: try recorded.tree())
        let read = Trees.read(tree, app: recorded.app, focused: try #require(tree.tree.focused))
        #expect(!read.isEmpty)
        let asked = tree.calls.log.filter { $0.hasSuffix(" \(kAXIdentifierAttribute)") }
        #expect(asked.isEmpty, "asked for a name: \(asked)")
    }

    @Test func p25_replyStillAsksForTheChatsName() throws {
        let tree = Trees.bubbles(Trees.bothSides)
        var walk = ConversationWalk(tree: tree, characters: ReplyContext.Limits.message, elements: 6000)
        _ = walk.source(above: try #require(tree.focused))
        #expect(walk.name == "Example person", "premise: the tree has a name to ask for")
    }

    @Test func r6_theNewestWholeMessagesThatFitIn700CharactersCome() throws {
        let said = (0..<5).map { Trees.Said(Trees.slackID($0), "Ann Example", "10:0\($0) AM", String(repeating: "\($0)", count: 280)) }
        let read = try Trees.texts(Trees.channel(said))
        #expect(read == said.suffix(2).map(\.line), "\(read.map(\.count))")
    }
}
