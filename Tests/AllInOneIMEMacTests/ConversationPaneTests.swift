import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

/// The review of revision 7 (0.7.7, its last bullet): in a chat app only the conversation of the field's pane, else
/// nothing readable; a pane ends at another pane beside it and at a list reached after other text; a chat whose messages
/// are no rows stays a conversation (its latest text kept); a thread's composer in a list's item has the items before it
/// for its messages.
struct ConversationPaneTests {
    let en = InterfaceWords(language: "en")
    static let slack = "com.tinyspeck.slackmacgap", messages = "com.apple.MobileSMS"
    /// The chat apps (`AppClass.chat`) review 1's windows are read in: Slack and Messages, and WhatsApp, Signal, LINE and
    /// Lark/Feishu, whose whole window (its list of chats, their previews too) was read until they were made chat apps.
    static let chatApps = [slack, messages, "net.whatsapp.WhatsApp", "desktop.WhatsApp", "org.whispersystems.signal-desktop",
                           "jp.naver.line.mac", "com.electron.lark", "com.bytedance.lark", "com.bytedance.macos.feishu",
                           "com.larksuite.larkApp"]

    /// What the reader gives `app` whose focused element is `focused` (`FrontContextWays`): its way's read, the
    /// conversation, and the window's text where the way may fall back to it.
    func front(_ tree: FixtureTree, focused: Int, app: String) -> FrontContext? {
        var walk = ConversationWalk(tree: tree, characters: ReplyContext.Limits.message, elements: 6000)
        let read = walk.source(above: focused)
        return FrontContextWays.context(app: app, name: "Chat", read: read) {
            var window = FrontWindowWalk(tree: tree, elements: 6000)
            return window.read(0, title: tree.string(0, kAXTitleAttribute))
        }
    }

    func walk(_ tree: FixtureTree, elements: Int = 6000) throws -> FrontContext.Source? {
        var walk = ConversationWalk(tree: tree, characters: ReplyContext.Limits.message, elements: elements)
        return walk.source(above: try #require(tree.focused))
    }

    /// The elements (by number) whose text `context` holds.
    func elements(_ context: FrontContext?) -> [Int] {
        context.map { FixtureTree.elements(in: $0.text(limit: ReplyContext.Limits.message)).sorted() } ?? []
    }

    func elements(_ source: FrontContext.Source?) -> [Int] { elements(source.map { FrontContext(app: "Chat", source: $0) }) }

    // MARK: Review 1: a chat app never falls back to its whole window

    /// 1(a): the field refused (the focus on Slack's page itself, as while its tree wakes; its sidebar's search):
    /// nothing, not the window with its sidebar's other conversations.
    @Test(arguments: chatApps) func aRefusedFieldInAChatAppGivesNothingNotTheWindow(app: String) throws {
        var (tree, _, _, _) = try FrontContextFixtureTests.slack()
        let sidebar = tree.numbers(in: try #require(tree.first(class: "p-view_contents--sidebar")))
        let page = front(tree, focused: try #require(tree.first(role: "AXWebArea")), app: app)
        #expect(page == nil, "the window, its sidebar's \(Set(elements(page)).intersection(sidebar).sorted()) too")
        let search = try #require(tree.first(role: kAXComboBoxRole))
        tree.set(kAXSubroleAttribute, of: search, to: ConversationShape.searchSubrole)
        let searched = front(tree, focused: search, app: app)
        #expect(searched == nil, "the window, its sidebar's \(Set(elements(searched)).intersection(sidebar).sorted()) too")
    }

    /// 1(b): nothing above the field in its pane (the composer first in its dialog; its list not built yet): nothing,
    /// not the window with the navigation's other conversations.
    @Test(arguments: chatApps) func aPaneWithNothingAboveTheFieldGivesNothingNotTheWindow(app: String) throws {
        let tree = FixtureTree("""
        AXWindow (0,0,800,600) title=T5|nl=0
          AXWebArea (0,0,800,600) title=T5|nl=0
            AXGroup/AXLandmarkNavigation (0,0,200,600)
              AXList (0,0,200,600)
                AXGroup (0,0,200,50)
                  AXStaticText (10,10,150,20) val=T12|nl=0
                  AXStaticText (10,30,150,20) val=T40|nl=0
                AXGroup (0,50,200,50)
                  AXStaticText (10,60,150,20) val=T12|nl=0
                  AXStaticText (10,80,150,20) val=T40|nl=0
            AXGroup/AXApplicationDialog (200,0,600,600)
              AXTextArea (200,540,600,60) val=T1|nl=1 <== FOCUSED
              AXList (200,0,600,500)
        """)
        let context = front(tree, focused: try #require(tree.focused), app: app)
        #expect(context == nil, "the window, the navigation's \(elements(context)) too")
    }

    /// 1(c): a native chat with two short messages (no conversation's shape): nothing, not the window with its list of
    /// conversations, which an app that is no chat app gets.
    @Test(arguments: chatApps) func aNativeChatWithTooLittleGivesNothingNotTheWindow(app: String) throws {
        let tree = FixtureTree("""
        AXWindow (0,0,800,600) title=T8|nl=0
          AXSplitGroup (0,0,800,600)
            AXScrollArea (0,0,250,600)
              AXTable (0,0,250,600)
                AXRow (0,0,250,50)
                  AXCell (0,0,250,50)
                    AXStaticText (10,10,200,20) val=T12|nl=0
                    AXStaticText (10,30,200,20) val=T30|nl=0
                AXRow (0,50,250,50)
                  AXCell (0,50,250,50)
                    AXStaticText (10,60,200,20) val=T12|nl=0
                    AXStaticText (10,80,200,20) val=T30|nl=0
            AXSplitter (250,0,1,600)
            AXGroup (251,0,549,600)
              AXScrollArea (251,0,549,500)
                AXStaticText (260,10,300,20) val=T2|nl=0
                AXStaticText (260,40,300,20) val=T3|nl=0
              AXTextField (251,520,549,40) val=T1|nl=1 <== FOCUSED
        """)
        let context = front(tree, focused: try #require(tree.focused), app: app)
        #expect(context == nil, "the window, the list of conversations \(elements(context)) too")
        let list = tree.numbers(in: try #require(tree.first(role: kAXTableRole)))
        let other = front(tree, focused: try #require(tree.focused), app: "com.apple.TextEdit")
        #expect(!list.isDisjoint(with: elements(other)), "another app: the window, its list's previews too")
    }

    // MARK: Review 2: what ends the field's pane

    /// The navigation beside the field's pane (no main landmark around the pane) ends it: its one conversation in a list
    /// never replaces the pane's messages.
    @Test func aNavigationBesideThePaneEndsIt() throws {
        let tree = FixtureTree("""
        AXWindow (0,0,800,600) title=T5|nl=0
          AXWebArea (0,0,800,600) title=T5|nl=0
            AXGroup/AXLandmarkNavigation (0,0,200,600)
              AXList (0,0,200,600)
                AXGroup (0,0,200,50)
                  AXStaticText (10,10,100,20) val=T12|nl=0
            AXGroup (200,0,600,600)
              AXToolbar (200,0,600,40)
                AXStaticText (210,10,100,20) val=T10|nl=0
              AXGroup (200,40,600,500)
                AXStaticText (210,50,300,20) val=T20|nl=0
                AXStaticText (210,80,300,20) val=T25|nl=0
                AXStaticText (210,110,300,20) val=T30|nl=0
              AXTextArea (200,540,600,60) val=T1|nl=1 <== FOCUSED
        """)
        let read = elements(try walk(tree))
        #expect(read == [11, 12, 13])
    }

    /// A list reached after the pane's text was read (a list of channels beside the messages, no landmark) ends the pane
    /// instead of replacing what was read.
    @Test func aListAfterOtherTextEndsThePane() throws {
        let tree = FixtureTree("""
        AXWindow (0,0,800,600) title=T5|nl=0
          AXWebArea (0,0,800,600) title=T5|nl=0
            AXGroup (0,0,800,600)
              AXList (0,0,200,600)
                AXGroup (0,0,200,50)
                  AXStaticText (10,10,100,20) val=T12|nl=0
                AXGroup (0,50,200,50)
                  AXStaticText (10,60,100,20) val=T14|nl=0
              AXGroup (200,40,600,500)
                AXStaticText (210,50,300,20) val=T20|nl=0
                AXStaticText (210,80,300,20) val=T25|nl=0
                AXStaticText (210,110,300,20) val=T30|nl=0
              AXTextArea (200,540,600,60) val=T1|nl=1 <== FOCUSED
        """)
        let read = elements(try walk(tree))
        #expect(read == [10, 11, 12])
    }

    /// A short line between the composer and the list ("Ann is typing…") is no message: the list's rows are read.
    @Test func aTypingLineBeforeTheListIsNoMessage() throws {
        let tree = FixtureTree("""
        AXWindow (0,0,800,600) title=T5|nl=0
          AXWebArea (0,0,800,600) title=T5|nl=0
            AXGroup/AXApplicationDialog (0,0,800,600)
              AXList (0,0,800,400)
                AXGroup (0,0,800,50)
                  AXStaticText (10,10,300,20) val=T20|nl=0
                AXGroup (0,50,800,50)
                  AXStaticText (10,60,300,20) val=T22|nl=0
              AXGroup (0,500,800,20)
                AXStaticText (10,500,300,20) val=T18|nl=0
              AXTextArea (0,520,800,60) val=T1|nl=1 <== FOCUSED
        """)
        let source = try #require(try walk(tree))
        #expect(FrontContext(app: "Chat", source: source).chip(en) == "Chat: conversation, 2 messages")
        #expect(elements(source) == [6, 8])
    }

    /// The NIT: a player's slider just above the composer (a voice note) is no resizer: the pane goes on. A resizer (a
    /// thin one, or one not shown, as Slack's) ends it.
    @Test func onlyAResizersSliderEndsThePane() throws {
        let player = FixtureTree("""
        AXWindow (0,0,800,600) title=T5|nl=0
          AXWebArea (0,0,800,600) title=T5|nl=0
            AXGroup/AXLandmarkMain (0,0,800,600)
              AXGroup (0,40,800,400)
                AXStaticText (10,50,300,20) val=T20|nl=0
                AXStaticText (10,80,300,20) val=T25|nl=0
                AXStaticText (10,110,300,20) val=T30|nl=0
              AXSlider (10,480,300,8)
              AXTextArea (0,520,800,60) val=T1|nl=1 <== FOCUSED
        """)
        let read = elements(try walk(player))
        #expect(read == [5, 6, 7])
        let resizer = FixtureTree("""
        AXWindow (0,0,800,600) title=T5|nl=0
          AXWebArea (0,0,800,600) title=T5|nl=0
            AXGroup (0,0,200,600)
              AXStaticText (10,10,150,20) val=T12|nl=0
              AXStaticText (10,40,150,20) val=T40|nl=0
              AXStaticText (10,70,150,20) val=T40|nl=0
            AXSlider (200,0,1,1)
            AXGroup (201,0,599,600)
              AXTextArea (201,520,599,60) val=T1|nl=1 <== FOCUSED
        """)
        let past = try walk(resizer)
        #expect(past == nil)
    }

    // MARK: Review 3: a chat with no rows is a conversation

    /// Where nothing tells where a message ends, what was read is a conversation's all the same: its latest text goes
    /// where little goes (the on-device model's), it goes as a conversation, and only the chip says lines.
    @Test func aChatWithNoRowsKeepsItsLatestTextAsAConversation() throws {
        let tree = FixtureTree("""
        AXWindow (0,0,800,600) title=T8|nl=0
          AXSplitGroup (0,0,800,600)
            AXScrollArea (0,0,250,600)
            AXSplitter (250,0,1,600)
            AXGroup (251,0,549,600)
              AXScrollArea (251,0,549,500)
                AXStaticText (260,10,300,20) val=T400|nl=0
                AXStaticText (260,40,300,20) val=T400|nl=0
                AXStaticText (260,70,300,20) val=T400|nl=0
                AXStaticText (260,100,300,20) val=T400|nl=0
                AXStaticText (260,130,300,20) val=T400|nl=0
              AXTextField (251,520,549,40) val=T1|nl=1 <== FOCUSED
        """)
        let context = FrontContext(app: "Messages", source: try #require(try walk(tree)))
        #expect(context.chip(en) == "Messages: conversation, 5 lines")
        let onDevice = FixtureTree.elements(in: context.text(limit: FrontContext.limit(.apple)))
        #expect(onDevice.contains(11), "the latest line left out: \(onDevice.sorted())")
        #expect(Prompt.withFrontContext("", context, limit: FrontContext.limit(.apple)).contains("kind=\"conversation\""))
    }

    // MARK: Review 6: a composer in a list's item

    /// A thread's composer in the last item of its list: the items before it are its messages, a row each.
    @Test func aComposerInAListsItemHasTheItemsBeforeItForMessages() throws {
        let tree = FixtureTree("""
        AXWindow (0,0,800,600) title=T5|nl=0
          AXWebArea (0,0,800,600) title=T5|nl=0
            AXGroup/AXLandmarkMain (0,0,400,600)
              AXStaticText (10,10,300,20) val=T30|nl=0
            AXGroup/AXLandmarkComplementary (400,0,400,600)
              AXList (400,0,400,600)
                AXGroup (400,0,400,100)
                  AXButton (410,5,80,20) title=T8|nl=0
                  AXLink (500,5,50,20)
                    AXStaticText (500,5,50,20) val=T5|nl=0
                  AXStaticText (410,30,300,20) val=T30|nl=0
                AXGroup (400,100,400,100)
                  AXButton (410,105,80,20) title=T8|nl=0
                  AXLink (500,105,50,20)
                    AXStaticText (500,105,50,20) val=T5|nl=0
                  AXStaticText (410,130,300,20) val=T32|nl=0
                AXGroup (400,200,400,100)
                  AXButton (410,205,80,20) title=T8|nl=0
                  AXLink (500,205,50,20)
                    AXStaticText (500,205,50,20) val=T5|nl=0
                  AXStaticText (410,230,300,20) val=T34|nl=0
                AXGroup (400,500,400,100)
                  AXGroup (400,500,400,100)
                    AXTextArea (400,520,400,60) val=T1|nl=1 <== FOCUSED
        """)
        let source = try #require(try walk(tree))
        #expect(FrontContext(app: "Chat", source: source).chip(en) == "Chat: conversation, 3 messages")
        let text = FrontContext(app: "Chat", source: source).text(limit: ReplyContext.Limits.message)
        #expect(text.split(separator: "\n").map { FixtureTree.elements(in: String($0)).sorted() } == [[8, 10, 11], [13, 15, 16], [18, 20, 21]])
    }

    /// A composer in an item that holds its own conversation before it (a thread among threads): that conversation,
    /// never the items before it (other threads).
    @Test func aComposerInAnItemWithItsOwnTextNeverReadsTheOtherItems() throws {
        let tree = FixtureTree("""
        AXWindow (0,0,800,600) title=T5|nl=0
          AXWebArea (0,0,800,600) title=T5|nl=0
            AXGroup/AXLandmarkMain (0,0,800,600)
              AXList (0,0,800,600)
                AXGroup (0,0,800,250)
                  AXStaticText (10,10,300,20) val=T40|nl=0
                  AXStaticText (10,40,300,20) val=T40|nl=0
                  AXGroup (0,200,800,50)
                    AXTextArea (0,200,800,50) val=T1|nl=1
                AXGroup (0,250,800,350)
                  AXStaticText (10,260,300,20) val=T40|nl=0
                  AXStaticText (10,290,300,20) val=T40|nl=0
                  AXGroup (0,540,800,60)
                    AXTextArea (0,540,800,60) val=T1|nl=1 <== FOCUSED
        """)
        let read = elements(try walk(tree))
        #expect(read == [11, 12])
    }

    // MARK: The NIT: a list's DOM ids

    /// A list's DOM ids are asked from its end, a few to tell whether its items tell a message's, and counted with the
    /// elements visited: not every item's first.
    @Test func aListsIDsAreAskedFromItsEndAndCounted() throws {
        func list(timed: Bool) -> FixtureTree {
            var lines = ["AXWindow (0,0,800,600)", "  AXWebArea (0,0,800,600)", "    AXList (0,0,800,500)"]
            for index in 0..<400 {
                let id = timed ? " id=message-list_\(1_700_000_000 + index).000100" : ""
                lines += ["      AXGroup\(id) (0,0,800,20)", "        AXStaticText (10,0,300,20) val=T20|nl=0"]
            }
            lines.append("    AXTextArea (0,520,800,60) val=T1|nl=1 <== FOCUSED")
            return FixtureTree(lines.joined(separator: "\n"))
        }
        let plain = list(timed: false)
        let plainRead = try walk(plain)
        #expect(plainRead != nil)
        #expect(plain.reads.domIDs <= 10, "\(plain.reads.domIDs) ids asked")
        let timed = list(timed: true)
        let timedRead = try walk(timed, elements: 300)
        #expect(timedRead != nil)
        #expect(timed.reads.domIDs <= 300 - conversationNameElements, "\(timed.reads.domIDs) ids asked")
    }
}
