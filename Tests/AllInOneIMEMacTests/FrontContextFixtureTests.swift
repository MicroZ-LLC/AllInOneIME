import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

/// The window in front read from the shapes of real apps' trees (`FrontContextFixtures`): the defects the on-screen check
/// found (0.7.7, revision 7), each reproduced from its app's tree, and what the reader gives for them now.
struct FrontContextFixtureTests {
    let en = InterfaceWords(language: "en")

    /// Slack's tree with the duplicated link texts made the same as the sentences they repeat (a shape can't tell).
    static func slack() throws -> (tree: FixtureTree, field: Int, list: Int, rows: [Int]) {
        var tree = FixtureTree(FrontContextFixtures.slack)
        let field = try #require(tree.focused)
        let list = try #require(tree.nodes.indices.last { tree.nodes[$0].role == "AXList" })
        let rows = tree.children(of: list).filter { tree.string($0, "AXDOMIdentifier")?.hasPrefix("message-list_17") == true }
            .filter { !(tree.string($0, "AXDOMIdentifier") ?? "").contains("D00") && !(tree.string($0, "AXDOMIdentifier") ?? "").hasSuffix("divider") }
        for section in tree.nodes.indices where tree.nodes[section].classes == "p-rich_text_section" {
            let parts = tree.children(of: section)
            let link = try #require(tree.children(of: parts[1]).first)
            tree.set(kAXValueAttribute, of: link, to: try #require(tree.nodes[parts[0]].strings[kAXValueAttribute]))
        }
        return (tree, field, list, rows)
    }

    // MARK: Slack: the conversation, a message a row

    /// The on-screen check: Slack's self-DM said "37 messages" for five. Every static text above the composer up to the
    /// page was a message: the tab rail, the sidebar's other conversations, the header, the tabs, the foreword, each
    /// message's separator, time, text and its link's copy of it. Now: the four rows of the list above the composer.
    @Test func slackCountsTheMessageRowsOfTheComposersPaneOnly() throws {
        let (tree, field, list, rows) = try Self.slack()
        #expect(rows.count == 4)
        var walk = ConversationWalk(tree: tree, characters: ReplyContext.Limits.message, elements: 6000)
        let walked = walk.source(above: field)
        let source = try #require(walked)
        let context = FrontContext(app: "Slack", source: source)
        #expect(context.chip(en) == "Slack: conversation, 4 messages")
        let read = FixtureTree.elements(in: context.text(limit: ReplyContext.Limits.message))
        let inList = tree.numbers(in: list)
        #expect(read.isSubset(of: inList), "read outside the message list: \(read.subtracting(inList).sorted())")
        let notMessages = tree.children(of: list).filter { !rows.contains($0) }.reduce(into: Set<Int>()) { $0.formUnion(tree.numbers(in: $1)) }
        #expect(read.isDisjoint(with: notMessages), "the foreword or a date: \(read.intersection(notMessages).sorted())")
    }

    /// A message is its row: its sender (a button's title) and its text once, though its link shows the text again.
    @Test func slackMessagesAreTheirSenderAndTheirTextOnce() throws {
        let (tree, field, _, rows) = try Self.slack()
        var walk = ConversationWalk(tree: tree, characters: ReplyContext.Limits.message, elements: 6000)
        let source = walk.source(above: field)
        guard case let .conversation(_, messages) = source else {
            Issue.record("not a conversation")
            return
        }
        try #require(messages.count == rows.count)
        for (message, row) in zip(messages, rows) {
            let sender = try #require(tree.nodes.indices.first { tree.numbers(in: row).contains($0 + 1) && tree.nodes[$0].role == "AXButton" })
            let section = try #require(tree.nodes.indices.first { tree.numbers(in: row).contains($0 + 1) && tree.nodes[$0].classes == "p-rich_text_section" })
            let sentence = try #require(tree.string(tree.children(of: section)[0], kAXValueAttribute))
            #expect(message.contains(try #require(tree.string(sender, kAXTitleAttribute))), "no sender: \(message)")
            #expect(message.components(separatedBy: sentence).count == 2, "the text not once: \(message)")
            #expect(!message.contains("\n"))
        }
    }

    /// Auto language reads the same walk (`ConversationReader`): the messages of the pane, not the other conversations.
    @Test func slacksMessagesForTheLanguageAreThePanesToo() throws {
        let (tree, field, list, _) = try Self.slack()
        var walk = ConversationWalk(tree: tree, characters: ReplyContext.Limits.message)
        let read = walk.messages(above: field)
        let messages = try #require(read)
        #expect(FixtureTree.elements(in: messages).isSubset(of: tree.numbers(in: list)), "\(messages)")
    }
}
