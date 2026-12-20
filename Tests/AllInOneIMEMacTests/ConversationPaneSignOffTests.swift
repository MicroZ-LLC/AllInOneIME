import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

struct ConversationPaneSignOffTests {
    let en = InterfaceWords(language: "en")

    func walk(_ tree: FixtureTree) throws -> FrontContext.Source? { try walkCutShort(tree).source }

    func walkCutShort(_ tree: FixtureTree) throws -> (source: FrontContext.Source?, cutShort: Bool) {
        var walk = ConversationWalk(tree: tree, characters: ReplyContext.Limits.message, elements: 6000)
        let source = walk.source(above: try #require(tree.focused))
        return (source, walk.cutShort)
    }

    func elements(_ source: FrontContext.Source?) -> [Int] {
        guard let source else { return [] }
        return FixtureTree.elements(in: FrontContext(app: "Chat", source: source).text(limit: ReplyContext.Limits.message)).sorted()
    }

    static func channel(rows: Int = 12) -> String {
        var lines = ["AXWindow (0,0,800,600) title=T5|nl=0", "  AXWebArea (0,0,800,600) title=T5|nl=0",
                     "    AXGroup/AXApplicationDialog (0,0,800,600)", "      AXList (0,0,800,500)"]
        for row in 0..<rows {
            lines += ["        AXGroup id=message-list_\(1_700_000_010 + row).000100 (0,\(row * 40),800,40)",
                      "          AXButton (10,\(row * 40),80,20) title=T8|nl=0",
                      "          AXStaticText (10,\(row * 40 + 20),300,20) val=T\(20 + row)|nl=0"]
        }
        lines.append("      AXTextArea (0,520,800,60) val=T1|nl=1 <== FOCUSED")
        return lines.joined(separator: "\n")
    }

    static func row(_ number: Int) -> Int { 4 + 3 * number }

    static func texts(ofRows rows: [Int]) -> [Int] { rows.flatMap { [row($0) + 2, row($0) + 3] }.sorted() }

    @Test func aRoleNotToldInARowKeepsTheNearerRows() throws {
        var tree = FixtureTree(Self.channel())
        tree.leaveUnanswered(kAXRoleAttribute, of: Self.row(9) + 2)
        let (source, cutShort) = try walkCutShort(tree)
        #expect(elements(source) == Self.texts(ofRows: [10, 11]), "\(elements(source))")
        #expect(source.map { FrontContext(app: "Chat", source: $0).chip(en) } == "Chat: conversation, 2 messages")
        #expect(cutShort)
    }

    @Test func aRoleNotToldInAThreadsItemDropsThatItem() throws {
        var tree = FixtureTree("""
        AXWindow (0,0,800,600) title=T5|nl=0
          AXWebArea (0,0,800,600) title=T5|nl=0
            AXGroup/AXLandmarkMain (0,0,800,600)
              AXList (0,0,800,600)
                AXGroup (0,0,800,60)
                  AXButton (10,5,80,20) title=T8|nl=0
                  AXStaticText (10,30,300,20) val=T30|nl=0
                AXGroup (0,60,800,60)
                  AXButton (10,65,80,20) title=T8|nl=0
                  AXStaticText (10,90,300,20) val=T32|nl=0
                AXGroup (0,120,800,60)
                  AXButton (10,125,80,20) title=T8|nl=0
                  AXStaticText (10,150,300,20) val=T34|nl=0
                AXGroup (0,540,800,60)
                  AXGroup (0,540,800,60)
                    AXTextArea (0,540,800,60) val=T1|nl=1 <== FOCUSED
        """)
        tree.leaveUnanswered(kAXRoleAttribute, of: 8)
        let read = elements(try walk(tree))
        #expect(read == [12, 13], "\(read)")
    }

    @Test func aReadTheDeadlineEndsKeepsWhatWasRead() throws {
        var tree = FixtureTree(Self.channel())
        tree.runOutOfTime(at: kAXRoleAttribute, of: Self.row(9) + 2)
        let (source, cutShort) = try walkCutShort(tree)
        #expect(elements(source) == Self.texts(ofRows: [10, 11]), "\(elements(source))")
        #expect(!cutShort)
    }

    @Test func eachSubroleIsAskedOnce() throws {
        let tree = FixtureTree(Self.channel())
        _ = try walk(tree)
        let twice = tree.reads.asked.filter { $0.key.hasSuffix(" \(kAXSubroleAttribute)") && $0.value > 1 }
        #expect(twice.isEmpty, "asked again: \(twice.keys.sorted())")
    }

    @Test func aPasswordFieldAmongTheMessagesIsNeverRead() throws {
        let tree = FixtureTree("""
        AXWindow (0,0,800,600) title=T5|nl=0
          AXWebArea (0,0,800,600) title=T5|nl=0
            AXGroup/AXApplicationDialog (0,0,800,600)
              AXGroup (0,0,800,400)
                AXStaticText (10,10,300,20) val=T20|nl=0
                AXTextField/AXSecureTextField (10,40,300,20)
                  AXStaticText (10,40,300,20) val=T12|nl=0
                AXStaticText (10,70,300,20) val=T22|nl=0
                AXStaticText (10,100,300,20) val=T24|nl=0
              AXTextArea (0,520,800,60) val=T1|nl=1 <== FOCUSED
        """)
        let read = elements(try walk(tree))
        #expect(read == [5, 8, 9], "\(read)")
    }

    @Test func threeShortPiecesBeforeAListEndThePane() throws {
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
                AXStaticText (210,50,300,20) val=T15|nl=0
                AXStaticText (210,80,300,20) val=T15|nl=0
                AXStaticText (210,110,300,20) val=T15|nl=0
              AXTextArea (200,540,600,60) val=T1|nl=1 <== FOCUSED
        """)
        let read = elements(try walk(tree))
        #expect(read == [10, 11, 12], "\(read)")
    }

    @Test(arguments: [nil, 8, 9] as [Int?])
    func childrenNotToldNeverReadTheSidebar(element: Int?) throws {
        var tree = FixtureTree("""
        AXWindow (0,0,800,600) title=T5|nl=0
          AXWebArea (0,0,800,600) title=T5|nl=0
            AXGroup (0,0,800,600)
              AXList (0,0,200,600)
                AXGroup (0,0,200,50)
                  AXStaticText (10,10,150,20) val=T12|nl=0
                AXGroup (0,50,200,50)
                  AXStaticText (10,30,150,20) val=T14|nl=0
              AXGroup (200,0,600,600)
                AXList (200,0,600,500)
                  AXGroup (200,0,600,50)
                    AXStaticText (210,10,300,20) val=T20|nl=0
                  AXGroup (200,50,600,50)
                    AXStaticText (210,60,300,20) val=T22|nl=0
                AXTextArea (200,540,600,60) val=T1|nl=1 <== FOCUSED
        """)
        if let element { tree.leaveUnanswered(kAXChildrenAttribute, of: element) }
        let read = elements(try walk(tree))
        #expect(read == (element == nil ? [12, 14] : []), "\(read)")
    }

    @Test func aStoppedReadAsksNoMoreItems() throws {
        var tree = FixtureTree(Self.channel())
        tree.leaveUnanswered(kAXRoleAttribute, of: Self.row(9) + 2)
        _ = try walk(tree)
        #expect(tree.reads.domIDs == 3, "\(tree.reads.domIDs) DOM ids asked")
    }
}
