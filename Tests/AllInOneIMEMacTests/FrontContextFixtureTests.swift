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
        guard case let .conversation(_, messages, _) = source else {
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

    // MARK: TextEdit: the document's lines

    /// The on-screen check: TextEdit with two lines of text and an empty one said "5 lines": the window's title, the title
    /// bar's text, the format bar's font size and the two lines. Now the title once (the title bar's copy of it is no
    /// content line) and the document's two lines, as the core's acceptance tests count a window (review 5).
    @Test func textEditCountsItsTitleOnceAndTheDocumentsLines() throws {
        var tree = FixtureTree(FrontContextFixtures.textEdit)
        let area = try #require(tree.focused)
        let titleText = try #require(tree.nodes.indices.last { tree.nodes[$0].role == kAXStaticTextRole })
        tree.set(kAXTitleAttribute, of: 0, to: "Untitled")
        tree.set(kAXValueAttribute, of: titleText, to: "Untitled")
        tree.set(kAXValueAttribute, of: area, to: "First line\nSecond line\n")
        var walk = FrontWindowWalk(tree: tree, elements: 6000)
        let context = FrontContext(app: "TextEdit", source: walk.read(0, title: tree.string(0, kAXTitleAttribute)))
        #expect(context.chip(en) == "TextEdit: window text, 3 lines")
        #expect(context.text(limit: ReplyContext.Limits.message) == "Untitled\nFirst line\nSecond line")
    }

    // MARK: Safari: the page's name

    /// The on-screen check: Safari's chip named the page's address: its web area tells no title. Now its window's title.
    @Test func aPageIsNamedByItsWebAreaElseItsWindowElseItsAddress() {
        let address = "https://example.com/news"
        func chip(web: String?, window: String?) -> String {
            let title = FrontWindowNodes.pageTitle(web: web, window: window)
            return FrontContext(app: "Safari", source: .page(PageContext(url: address, title: title, visible: "Hello"))).chip(en)
        }
        #expect(chip(web: nil, window: "Example news") == "Page: Example news")
        #expect(chip(web: " ", window: "Example news") == "Page: Example news")
        #expect(chip(web: "Example page", window: "Example window") == "Page: Example page")
        #expect(chip(web: nil, window: nil) == "Page: \(address)")
    }
}

/// What of a window is its content (`FrontWindowNodes.window`).
struct FrontWindowContentTests {
    let window = CGRect(x: 0, y: 0, width: 800, height: 600)

    func node(_ role: String, _ value: String? = nil, y: CGFloat, _ children: [PageNode] = []) -> PageNode {
        PageNode(role: role, value: value, frame: CGRect(x: 10, y: y, width: 300, height: 20), children: children)
    }

    func lines(_ source: FrontContext.Source) -> [String] {
        guard case let .window(_, lines) = source else { return [] }
        return lines
    }

    /// A find bar (a field among buttons) is a bar: no content. A form (labels and fields) is content.
    @Test func aBarsFieldIsNoContentButAFormsIs() {
        let root = PageNode(role: kAXWindowRole, frame: window, children: [
            node(kAXStaticTextRole, "Notes", y: 4),
            node(kAXGroupRole, y: 40, [node(kAXTextFieldRole, "searched", y: 40), node(kAXButtonRole, y: 40),
                                       node(kAXButtonRole, y: 40), node(kAXButtonRole, y: 40)]),
            node(kAXGroupRole, y: 80, [node(kAXStaticTextRole, "To:", y: 80), node(kAXTextFieldRole, "Ann", y: 80),
                                       node(kAXStaticTextRole, "Subject:", y: 110), node(kAXTextFieldRole, "Lunch", y: 110)]),
            node(kAXStaticTextRole, "Saved", y: 300),
        ])
        let source = FrontWindowNodes.window(root, title: "Notes", viewport: window)
        #expect(lines(source) == ["To:", "Ann", "Subject:", "Lunch", "Saved"])
        #expect(source == .window(title: "Notes", lines: lines(source)), "the title goes once")
    }

    /// Review 4: a group of controls with a text in the content is no bar: a to-do's row (check box, text, info button),
    /// a track's (play, title, like, more), a message's (its text, a link's button, a reaction), a mail's header (the
    /// sender, reply, forward). Only the window's own groups of controls are bars.
    @Test func aRowOfControlsAndTextInTheContentIsNoBar() {
        let rows = [
            node(kAXGroupRole, y: 100, [node(kAXCheckBoxRole, y: 100), node(kAXStaticTextRole, "Buy milk", y: 100),
                                        node(kAXButtonRole, y: 100)]),
            node(kAXGroupRole, y: 140, [node(kAXButtonRole, y: 140), node(kAXStaticTextRole, "Song title", y: 140),
                                        node(kAXButtonRole, y: 140), node(kAXButtonRole, y: 140)]),
            node(kAXGroupRole, y: 180, [node(kAXStaticTextRole, "See you at noon", y: 180), node(kAXButtonRole, y: 180),
                                        node(kAXButtonRole, y: 180)]),
            node(kAXGroupRole, y: 220, [node(kAXStaticTextRole, "Ann Example", y: 220), node(kAXButtonRole, y: 220),
                                        node(kAXButtonRole, y: 220)]),
        ]
        let root = PageNode(role: kAXWindowRole, frame: window, children: [
            node(kAXScrollAreaRole, y: 100, [node(kAXListRole, y: 100, rows)]),
        ])
        #expect(lines(FrontWindowNodes.window(root, title: nil, viewport: window))
                == ["Buy milk", "Song title", "See you at noon", "Ann Example"])
    }
}
