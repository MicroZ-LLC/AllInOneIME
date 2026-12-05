import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

/// The follow-up review of the conversation walk (0.7.7, revision 8): where the field's pane ends, and what the walk does
/// with what it can't tell in time.
struct ConversationPaneFollowUpTests {
    let en = InterfaceWords(language: "en")
    static let slack = "com.tinyspeck.slackmacgap"

    func walk(_ tree: FixtureTree, focused: Int? = nil) throws -> FrontContext.Source? {
        var walk = ConversationWalk(tree: tree, characters: ReplyContext.Limits.message, elements: 6000)
        return walk.source(above: try focused ?? #require(tree.focused))
    }

    /// What the reader gives a chat app (`FrontContextWays`): the conversation, never its window's text.
    func front(_ tree: FixtureTree) throws -> FrontContext? {
        let read = try walk(tree)
        return FrontContextWays.context(app: Self.slack, name: "Chat", read: read) {
            var window = FrontWindowWalk(tree: tree, elements: 6000)
            return window.read(0, title: tree.string(0, kAXTitleAttribute))
        }
    }

    /// The elements (by number) whose text `source` holds.
    func elements(_ source: FrontContext.Source?) -> [Int] {
        guard let source else { return [] }
        return FixtureTree.elements(in: FrontContext(app: "Chat", source: source).text(limit: ReplyContext.Limits.message)).sorted()
    }

    // MARK: Finding 2: a short bar between the composer and its list

    /// A reply bar of two short pieces ("Replying to", "Ann") between a page's composer and its list: the list's rows
    /// are the conversation, the bar none of it.
    @Test func aTwoPieceReplyBarInAPageKeepsTheList() throws {
        let tree = FixtureTree("""
        AXWindow (0,0,800,600) title=T5|nl=0
          AXWebArea (0,0,800,600) title=T5|nl=0
            AXGroup/AXApplicationDialog (0,0,800,600)
              AXList (0,0,800,400)
                AXGroup (0,0,800,50)
                  AXStaticText (10,10,300,20) val=T20|nl=0
                AXGroup (0,50,800,50)
                  AXStaticText (10,60,300,20) val=T22|nl=0
                AXGroup (0,100,800,50)
                  AXStaticText (10,110,300,20) val=T24|nl=0
              AXGroup (0,480,800,40)
                AXStaticText (10,485,100,20) val=T11|nl=0
                AXStaticText (110,485,50,20) val=T3|nl=0
              AXTextArea (0,520,800,60) val=T1|nl=1 <== FOCUSED
        """)
        let source = try walk(tree)
        let chip = source.map { FrontContext(app: "Chat", source: $0).chip(en) }
        #expect(chip == "Chat: conversation, 3 messages", "\(chip ?? "nothing")")
        #expect(elements(source) == [6, 8, 10], "\(elements(source))")
    }

    /// The same in a native chat (Telegram's reply panel over its table of messages): the table's rows, not nothing.
    @Test func aTwoPieceReplyBarInANativeChatKeepsTheList() throws {
        let tree = FixtureTree("""
        AXWindow (0,0,800,600) title=T8|nl=0
          AXGroup (0,0,800,600)
            AXScrollArea (0,0,800,440)
              AXTable (0,0,800,440)
                AXRow (0,0,800,60)
                  AXCell (0,0,800,60)
                    AXStaticText (10,10,100,20) val=T5|nl=0
                    AXStaticText (10,30,500,20) val=T20|nl=0
                AXRow (0,60,800,60)
                  AXCell (0,60,800,60)
                    AXStaticText (10,70,100,20) val=T5|nl=0
                    AXStaticText (10,90,500,20) val=T22|nl=0
                AXRow (0,120,800,60)
                  AXCell (0,120,800,60)
                    AXStaticText (10,130,100,20) val=T5|nl=0
                    AXStaticText (10,150,500,20) val=T24|nl=0
            AXGroup (0,460,800,40)
              AXStaticText (10,465,100,20) val=T11|nl=0
              AXStaticText (110,465,50,20) val=T3|nl=0
            AXTextArea (0,520,800,60) val=T1|nl=1 <== FOCUSED
        """)
        let source = try walk(tree)
        let chip = source.map { FrontContext(app: "Telegram", source: $0).chip(en) }
        #expect(chip == "Telegram: conversation, 3 messages", "\(chip ?? "nothing")")
        #expect(elements(source) == [7, 8, 11, 12, 15, 16], "\(elements(source))")
    }
}
