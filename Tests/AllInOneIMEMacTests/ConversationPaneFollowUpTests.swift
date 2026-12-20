import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

struct ConversationPaneFollowUpTests {
    let en = InterfaceWords(language: "en")
    static let slack = "com.tinyspeck.slackmacgap"

    func walk(_ tree: FixtureTree, focused: Int? = nil) throws -> FrontContext.Source? {
        var walk = ConversationWalk(tree: tree, characters: ReplyContext.Limits.message, elements: 6000)
        return walk.source(above: try focused ?? #require(tree.focused))
    }

    func front(_ tree: FixtureTree) throws -> FrontContext? {
        let read = try walk(tree)
        return FrontContextWays.context(app: Self.slack, name: "Chat", read: read) {
            var window = FrontWindowWalk(tree: tree, elements: 6000)
            return window.read(0, title: tree.string(0, kAXTitleAttribute))
        }
    }

    func elements(_ source: FrontContext.Source?) -> [Int] {
        guard let source else { return [] }
        return FixtureTree.elements(in: FrontContext(app: "Chat", source: source).text(limit: ReplyContext.Limits.message)).sorted()
    }

    @Test(arguments: [true, false])
    func aThreadsComposerStopsAtTheThreadBefore(ids: Bool) throws {
        func id(_ seconds: Int) -> String { ids ? " id=threads-list_\(seconds).000100" : "" }
        let tree = FixtureTree("""
        AXWindow (0,0,800,600) title=T5|nl=0
          AXWebArea (0,0,800,600) title=T5|nl=0
            AXGroup/AXLandmarkMain (0,0,800,600)
              AXList (0,0,800,600)
                AXGroup (0,0,800,30)
                  AXStaticText (10,5,200,20) val=T12|nl=0
                AXGroup\(id(1_700_000_001)) (0,30,800,60)
                  AXButton (10,35,80,20) title=T8|nl=0
                  AXStaticText (10,60,300,20) val=T30|nl=0
                AXGroup\(id(1_700_000_002)) (0,90,800,60)
                  AXButton (10,95,80,20) title=T8|nl=0
                  AXStaticText (10,120,300,20) val=T32|nl=0
                AXGroup (0,150,800,60)
                  AXGroup (0,150,800,60)
                    AXTextArea (0,150,800,60) val=T1|nl=1
                AXGroup (0,210,800,30)
                  AXStaticText (10,215,200,20) val=T12|nl=0
                AXGroup\(id(1_700_000_003)) (0,240,800,60)
                  AXButton (10,245,80,20) title=T8|nl=0
                  AXStaticText (10,270,300,20) val=T34|nl=0
                AXGroup\(id(1_700_000_004)) (0,300,800,60)
                  AXButton (10,305,80,20) title=T8|nl=0
                  AXStaticText (10,330,300,20) val=T36|nl=0
                AXGroup (0,540,800,60)
                  AXGroup (0,540,800,60)
                    AXTextArea (0,540,800,60) val=T1|nl=1 <== FOCUSED
        """)
        let read = elements(try walk(tree))
        let otherThread = Set(tree.numbers(in: 4)).union(tree.numbers(in: 6)).union(tree.numbers(in: 9)).union(tree.numbers(in: 12))
        #expect(otherThread.isDisjoint(with: read), "the thread before's \(otherThread.intersection(read).sorted())")
        #expect(read == (ids ? [19, 20, 22, 23] : [17, 19, 20, 22, 23]))
    }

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

    @Test(arguments: ["AXLandmarkNavigation", "AXLandmarkComplementary", "AXApplicationDialog"])
    func anotherPaneInAPlainGroupIsNeverRead(subrole: String) throws {
        let tree = FixtureTree("""
        AXWindow (0,0,800,600) title=T5|nl=0
          AXWebArea (0,0,800,600) title=T5|nl=0
            AXGroup (0,0,200,600)
              AXGroup/\(subrole) (0,0,200,600)
                AXList (0,0,200,600)
                  AXGroup (0,0,200,50)
                    AXStaticText (10,10,150,20) val=T12|nl=0
                    AXStaticText (10,30,150,20) val=T40|nl=0
                  AXGroup (0,50,200,50)
                    AXStaticText (10,60,150,20) val=T12|nl=0
                    AXStaticText (10,80,150,20) val=T40|nl=0
            AXGroup (200,0,600,600)
              AXTextArea (200,540,600,60) val=T1|nl=1 <== FOCUSED
        """)
        let read = try walk(tree)
        #expect(read == nil, "the other pane's \(elements(read))")
        let context = try front(tree)
        #expect(context == nil, "the window: \(context.map { $0.chip(en) } ?? "")")
    }

    static func newChat(sidebar: String, pane: String) -> String {
        """
        AXWindow (0,0,800,600) title=T5|nl=0
          AXWebArea (0,0,800,600) title=T5|nl=0
            AXGroup (0,0,800,600)
              AXGroup\(sidebar) (0,0,200,600)
                AXList (0,0,200,600)
                  AXGroup (0,0,200,50)
                    AXStaticText (10,10,150,20) val=T12|nl=0
                    AXStaticText (10,30,150,20) val=T40|nl=0
                  AXGroup (0,50,200,50)
                    AXStaticText (10,60,150,20) val=T12|nl=0
                    AXStaticText (10,80,150,20) val=T40|nl=0
              AXGroup\(pane) (200,0,600,600)
                AXTextArea (200,540,600,60) val=T1|nl=1 <== FOCUSED
                AXList (200,0,600,500)
        """
    }

    @Test func aWayUpCutShortReadsNothing() throws {
        var tree = FixtureTree(Self.newChat(sidebar: "/AXLandmarkNavigation", pane: "/AXApplicationDialog"))
        tree.leaveUnanswered(kAXParentAttribute, of: 2)
        let read = try walk(tree)
        #expect(read == nil, "the sidebar's \(elements(read))")
        let context = try front(tree)
        #expect(context == nil, "the window: \(context.map { $0.chip(en) } ?? "")")
    }

    @Test(arguments: [3, 11])
    func aPanesSubroleNotToldReadsNothing(element: Int) throws {
        var tree = FixtureTree(element == 3 ? Self.newChat(sidebar: "/AXLandmarkNavigation", pane: "")
                                            : Self.newChat(sidebar: "", pane: "/AXApplicationDialog"))
        tree.leaveUnanswered(kAXSubroleAttribute, of: element)
        let read = try walk(tree)
        #expect(read == nil, "past the pane: \(elements(read))")
        let context = try front(tree)
        #expect(context == nil, "the window: \(context.map { $0.chip(en) } ?? "")")
    }
}
