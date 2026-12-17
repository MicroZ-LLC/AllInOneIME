import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

// Follow-up of the front context review, 0.7.8 (owner decisions, 2026-12-15), item F2 (b), the Mac's part, written from
// the finding's text by a separate agent (AGENTS.md rule 11). The Mac's read of a chat's conversation
// (`ConversationWalk(tree:).source(above:)`) labels its messages "me: …" (on the right: the user's) and "them: …" (on the
// left: the other side's), as a screenshot's transcript does (`ChatTranscript`), and only where both sides are there; a
// latest message beginning "me: " is then the user's own (the core's part: FollowUpFront078FollowUpAcceptanceTests).
// Played on fixture trees (`FixtureTree`, the dump's shape): a chat whose messages are a table's rows, as
// ConversationWalkTests' "aNativeTablesRowsAreMessages", its list at (0,0,1000,800), a text in each row spanning the x
// range given; the composer below. Read narrowly:
//  S1. A bubble chat: the other side's texts spanning x 40…400, the user's x 500…960: "them: " and "me: " before each
//      message's text, which is otherwise as it was (the same element's text, a row a message).
//  S2. No labels at all ("them: " nor "me: " before any message): a Slack-like layout (every text starting at the left,
//      x 60…300, long ones x 60…960); only one side there (all left, all right); frames not told.

struct FollowUpFront078ConversationSidesTests {
    let en = InterfaceWords(language: "en")

    /// A chat window 1000 wide whose messages are a table's rows (the list at (0,0,1000,800)), one text in each, spanning
    /// `spans` (x from, x to); `frames` false: no element tells its frame. The texts are elements 7, 10, 13, … (one-based).
    static func chat(_ spans: [(Int, Int)], frames: Bool = true) -> String {
        var lines = ["AXWindow (0,0,1000,900) title=T8|nl=0", "  AXGroup (0,0,1000,900)", "    AXScrollArea (0,0,1000,800)",
                     "      AXTable (0,0,1000,800)"]
        for (index, span) in spans.enumerated() {
            let y = index * 60
            lines.append("        AXRow (0,\(y),1000,60)")
            lines.append("          AXCell (0,\(y),1000,60)")
            lines.append("            AXStaticText (\(span.0),\(y + 10),\(span.1 - span.0),40) val=T\(24 + index * 2)|nl=0")
        }
        lines.append("    AXTextArea (0,820,1000,60) val=T1|nl=1 <== FOCUSED")
        guard !frames else { return lines.joined(separator: "\n") }
        return lines.map { $0.replacingOccurrences(of: #" \([0-9,]+\)"#, with: "", options: .regularExpression) }
            .joined(separator: "\n")
    }

    /// The messages the walk reads above the composer of `dump`, a row a message.
    func messages(_ dump: String) throws -> [String] {
        let tree = FixtureTree(dump)
        var walk = ConversationWalk(tree: tree, characters: ReplyContext.Limits.message, elements: 6000)
        let focused = try #require(tree.focused)
        let read = walk.source(above: focused)
        let refusal = walk.refusal
        let source = try #require(read, "nothing read: \(String(describing: refusal))")
        guard case let .conversation(_, messages, rows) = source else {
            Issue.record("not a conversation: \(source)")
            return []
        }
        #expect(rows, "not read as a list's rows: \(messages)")
        #expect(FrontContext(app: "Chat", source: source).chip(en) == "Chat: conversation, \(messages.count) messages")
        return messages
    }

    /// The side a message is labelled with: "them", "me", or "none".
    static func side(_ message: String) -> String {
        message.hasPrefix("them: ") ? "them" : message.hasPrefix("me: ") ? "me" : "none"
    }

    static let theirs = (40, 400), mine = (500, 960)

    @Test func aBubbleChatLabelsEachSide() throws {
        let messages = try messages(Self.chat([Self.theirs, Self.mine, Self.theirs, Self.mine]))
        #expect(messages.map(Self.side) == ["them", "me", "them", "me"], "\(messages)")
        #expect(messages.map { FixtureTree.elements(in: $0).sorted() } == [[7], [10], [13], [16]], "\(messages)")
        #expect(messages.last.map(Self.side) == "me", "the latest isn't the user's: \(messages)")
    }

    @Test func theLatestOnTheOtherSideIsTheirs() throws {
        let messages = try messages(Self.chat([Self.mine, Self.theirs, Self.mine, Self.theirs]))
        #expect(messages.map(Self.side) == ["me", "them", "me", "them"], "\(messages)")
    }

    struct Unlabelled: Sendable, CustomTestStringConvertible {
        var name: String
        var spans: [(Int, Int)]
        var frames = true
        var testDescription: String { name }
    }

    static let unlabelled: [Unlabelled] = [
        Unlabelled(name: "a Slack-like layout, every text from the left", spans: [(60, 300), (60, 960), (60, 300), (60, 960)]),
        Unlabelled(name: "only the other side", spans: [theirs, theirs, theirs, theirs]),
        Unlabelled(name: "only the user's side", spans: [mine, mine, mine, mine]),
        Unlabelled(name: "frames not told", spans: [theirs, mine, theirs, mine], frames: false),
    ]

    @Test(arguments: unlabelled)
    func noLabelsWhereTheSidesCantBeTold(chat: Unlabelled) throws {
        let messages = try messages(Self.chat(chat.spans, frames: chat.frames))
        #expect(messages.count == chat.spans.count, "\(chat.name): \(messages)")
        #expect(messages.allSatisfy { Self.side($0) == "none" }, "\(chat.name): labelled: \(messages)")
    }
}
