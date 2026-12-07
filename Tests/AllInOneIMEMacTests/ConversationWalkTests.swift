import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

/// What the walk above a chat's composer takes (`ConversationWalk`) and what the reader makes of it (0.7.7, revision 7):
/// only the field's pane; a list's rows are messages, a row each; where nothing tells rows, lines.
struct ConversationWalkTests {
    let en = InterfaceWords(language: "en")

    func read(_ dump: String, characters: Int = ReplyContext.Limits.message) throws -> (tree: FixtureTree, source: FrontContext.Source) {
        let tree = FixtureTree(dump)
        var walk = ConversationWalk(tree: tree, characters: characters, elements: 6000)
        let source = walk.source(above: try #require(tree.focused))
        return (tree, try #require(source))
    }

    /// The elements (by number) whose text `source` holds.
    func elements(_ source: FrontContext.Source) -> Set<Int> {
        FixtureTree.elements(in: FrontContext(app: "Chat", source: source).text(limit: ReplyContext.Limits.message))
    }

    /// A web chat with no list: its pane's static texts above the composer as lines (nothing tells where a message ends),
    /// never the navigation beside the pane nor the pane's header bar.
    @Test func aPageWithNoListGivesThePanesLines() throws {
        let (tree, source) = try read("""
        AXWindow (0,0,800,600) title=T5|nl=0
          AXWebArea (0,0,800,600) title=T5|nl=0
            AXGroup/AXLandmarkNavigation (0,0,200,600)
              AXStaticText (10,10,100,20) val=T12|nl=0
            AXGroup/AXLandmarkMain (200,0,600,600)
              AXToolbar (200,0,600,40)
                AXStaticText (210,10,100,20) val=T10|nl=0
              AXGroup (200,40,600,500)
                AXStaticText (210,50,300,20) val=T20|nl=0
                AXStaticText (210,80,300,20) val=T25|nl=0
                AXStaticText (210,110,300,20) val=T30|nl=0
              AXTextArea (200,540,600,60) val=T1|nl=1 <== FOCUSED
        """)
        #expect(FrontContext(app: "Chat", source: source).chip(en) == "Chat: conversation, 3 lines")
        #expect(elements(source) == [9, 10, 11])
        #expect(elements(source).isSubset(of: tree.numbers(in: 7)))
    }

    /// A native chat (Messages' shape) whose messages are no list's rows: the transcript's texts as lines, nothing of the
    /// list of conversations past the splitter.
    @Test func aNativeTranscriptWithNoRowsGivesLines() throws {
        let (tree, source) = try read("""
        AXWindow (0,0,800,600) title=T8|nl=0
          AXSplitGroup (0,0,800,600)
            AXScrollArea (0,0,250,600)
              AXTable (0,0,250,600)
                AXRow (0,0,250,50)
                  AXCell (0,0,250,50)
                    AXStaticText (10,10,200,20) val=T12|nl=0
            AXSplitter (250,0,1,600)
            AXGroup (251,0,549,600)
              AXScrollArea (251,0,549,500)
                AXStaticText (260,10,300,20) val=T20|nl=0
                AXStaticText (260,40,300,20) val=T25|nl=0
                AXStaticText (260,70,300,20) val=T30|nl=0
              AXTextField (251,520,549,40) val=T1|nl=1 <== FOCUSED
        """)
        #expect(FrontContext(app: "Messages", source: source).chip(en) == "Messages: conversation, 3 lines")
        #expect(elements(source).isSubset(of: tree.numbers(in: 9)))
        #expect(elements(source).count == 3)
    }

    /// A native chat whose messages are a table's rows: a message a row, its sender and its text on one line; never the
    /// table's column.
    @Test func aNativeTablesRowsAreMessages() throws {
        let (_, source) = try read("""
        AXWindow (0,0,800,600) title=T8|nl=0
          AXGroup (0,0,800,600)
            AXScrollArea (0,0,800,500)
              AXTable (0,0,800,500)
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
                AXColumn (0,0,800,500) title=T6|nl=0
            AXTextArea (0,520,800,60) val=T1|nl=1 <== FOCUSED
        """)
        #expect(FrontContext(app: "Telegram", source: source).chip(en) == "Telegram: conversation, 3 messages")
        guard case let .conversation(_, messages, _) = source else { return }
        #expect(messages.map { FixtureTree.elements(in: $0).sorted() } == [[7, 8], [11, 12], [15, 16]])
    }

    /// What the reader read before the rule stays: a page's texts above the composer as far as the characters allow, the
    /// nearest kept.
    @Test func thePageIsReadNearestFirstAsFarAsTheCharactersGo() throws {
        let (_, source) = try read("""
        AXWindow (0,0,800,600)
          AXWebArea (0,0,800,600)
            AXGroup (0,0,800,500)
              AXStaticText (10,10,300,20) val=T40|nl=0
              AXStaticText (10,40,300,20) val=T40|nl=0
              AXStaticText (10,70,300,20) val=T40|nl=0
            AXTextArea (0,520,800,60) val=T1|nl=1 <== FOCUSED
        """, characters: 80)
        #expect(elements(source).contains(6) && !elements(source).contains(4))
    }
}

/// How a list's rows become messages (`ConversationRows`).
struct ConversationRowsTests {
    typealias Piece = ConversationRows.Piece

    @Test func aMessageIsItsRowItsSenderAndItsTextOnce() {
        // As the walk reads them: the last row first, each from its end.
        let pieces = [
            Piece(text: "👍 1", row: 1, label: true),
            Piece(text: "see https://example.com", row: 1),
            Piece(text: "https://example.com", row: 1, link: true),
            Piece(text: "10:31", row: 1, link: true),
            Piece(text: "Ann", row: 1, label: true),
            Piece(text: "typing…"),
            Piece(text: "two\nlines", row: 2),
            Piece(text: "10:30", row: 2, link: true),
            Piece(text: "Bob", row: 2, label: true),
        ]
        #expect(ConversationRows.messages(pieces) == ["Bob 10:30 two lines", "Ann 10:31 see https://example.com"])
    }

    @Test func aMessagesIDEndsInItsTime() {
        #expect(ConversationRows.isMessageID("message-list_1700000100.000100"))
        #expect(ConversationRows.isMessageID("1700000100.000100"))
        #expect(!ConversationRows.isMessageID("message-list_0000000000.000001"))  // the foreword
        #expect(!ConversationRows.isMessageID("message-list_1700000000000.D00EXAMPLE0"))  // a day's pinned date
        #expect(!ConversationRows.isMessageID("message-list_1700000000000divider"))
        #expect(!ConversationRows.isMessageID("message-list_bottomSpacer"))
        #expect(!ConversationRows.isMessageID("message-list_12.5"))
        #expect(!ConversationRows.isMessageID(nil))
    }
}
