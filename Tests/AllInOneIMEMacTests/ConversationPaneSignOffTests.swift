import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

/// The sign-off review of the conversation walk (0.7.7, revision 9): a busy app's read that gets no answer, the reader's
/// deadline, a bar's pieces, and what a walk asks.
struct ConversationPaneSignOffTests {
    let en = InterfaceWords(language: "en")

    func walk(_ tree: FixtureTree) throws -> FrontContext.Source? {
        var walk = ConversationWalk(tree: tree, characters: ReplyContext.Limits.message, elements: 6000)
        return walk.source(above: try #require(tree.focused))
    }

    /// The elements (by number) whose text `source` holds.
    func elements(_ source: FrontContext.Source?) -> [Int] {
        guard let source else { return [] }
        return FixtureTree.elements(in: FrontContext(app: "Chat", source: source).text(limit: ReplyContext.Limits.message)).sorted()
    }

    /// A channel of `rows` messages in a page's dialog (Slack's: each row a message's DOM id, its sender's button and its
    /// text), the composer under it. Row `n` is element `row(n)`, its text `row(n) + 2`.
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

    /// The texts (by number) of `rows` of `channel()`.
    static func texts(ofRows rows: [Int]) -> [Int] { rows.flatMap { [row($0) + 2, row($0) + 3] }.sorted() }

    // MARK: Finding 2: the deadline's own timeout

    /// The read the reader's deadline ends (its timeout what was left, Accessibility's timer a little early, the clock not
    /// past it yet) is the deadline's, not a busy app's: what was read stays, and nothing more is asked.
    @Test func aReadTheDeadlineEndsKeepsWhatWasRead() throws {
        var tree = FixtureTree(Self.channel())
        tree.runOutOfTime(at: kAXRoleAttribute, of: Self.row(9) + 2)
        let source = try walk(tree)
        #expect(elements(source) == Self.texts(ofRows: [10, 11]), "\(elements(source))")
    }
}
