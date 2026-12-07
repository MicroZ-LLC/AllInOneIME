import CoreGraphics
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for the page scope (0.7.7/page-scope), see FrontContextPageScopeRig.swift: what never narrows a
// thread to the draft (the third review's finding): a bar of formatting buttons before the box (B10), a "Replying to …",
// recipient or hint line before it (C17, C18); and what a list of other things before a short branch does (B7, C18).

struct FrontContextPageScopeBarsAcceptanceTests {
    typealias Rig = PageScopeRig
    typealias Suite = FrontContextPageScopeBarsAcceptanceTests

    static let chat = Rig.chatMessages(6) + [Rig.draft]
    static let notChat = [Rig.otherChat, Rig.banner]

    // MARK: - B10: a bar of buttons is never a list and never a pane

    /// A chat (six messages, 360 characters) beside a navigation list of other chats, a formatting bar before the box:
    /// the chat, a thread (C16), its last message in it.
    @Test(arguments: Rig.Bar.allCases)
    func b10_aFormattingBarBeforeTheBoxKeepsTheChatsThread(_ bar: Rig.Bar) {
        Rig.expectScoped(Rig.chatApp(before: { [Rig.bar(bar, $0)] }), holds: Self.chat + [Rig.chatMessage(6)],
                         not: Self.notChat, chip: .thread, node: "chat", "a chat, \(bar.rawValue) before the box")
    }

    /// The bar in the mail's reply form (a region: a bar of buttons is no list, so the region is still the box's own
    /// form, B12): the thread up to its subject.
    @Test(arguments: Rig.Bar.allCases)
    func b10_b12_aFormattingBarInTheReplyFormKeepsTheMailsThread(_ bar: Rig.Bar) {
        let page = Rig.mailApp(conversation: {
            Rig.conversation($0, form: { Rig.replyForm($0, before: { [Rig.bar(bar, $0)] }) })
        })
        Rig.expectScoped(page, holds: [Rig.subject, "Replyword", Rig.draft] + (1...4).map(Rig.body), chip: .thread,
                         node: "conversation", "the mail, \(bar.rawValue) in its reply form")
    }

    /// The bar beside the composer's branch, at the chat's level (between the messages and the composer).
    @Test(arguments: Rig.Bar.allCases)
    func b10_aFormattingBarBesideTheComposerKeepsTheChatsThread(_ bar: Rig.Bar) {
        let page = Rig.chatApp(messages: { [Rig.chatList($0), Rig.bar(bar, $0)] })
        Rig.expectScoped(page, holds: Self.chat, not: Self.notChat, chip: .thread, node: "chat",
                         "a chat, \(bar.rawValue) after its messages")
    }

    /// A short chat (150 characters) with the bar before the box: no thread; the bar shows no text (B4), so it makes
    /// the messages no pane (C18); the navigation list beside the chat is the boundary (C14), the chat the box's own
    /// pane (C14c), its messages in it: never the draft alone.
    @Test(arguments: Rig.Bar.allCases)
    func b10_c18_aShortChatWithAFormattingBarKeepsItsMessages(_ bar: Rig.Bar) {
        Rig.expectScoped(Rig.shortChatApp(before: { [Rig.bar(bar, $0)] }), holds: Rig.chatMessages(3) + [Rig.draft],
                         not: Self.notChat, chip: .pane, node: "chat", "a short chat, \(bar.rawValue) before the box")
    }

    /// A bar of buttons beside a bare composer, nothing else on the page: no pane and no list anywhere (B10), the page's
    /// own web area is reached with no thread (C15): the visible page, as before.
    @Test(arguments: Rig.Bar.allCases)
    func b10_c15_aBarOfButtonsBesideABareComposerIsNoPane(_ bar: Rig.Bar) {
        let left = PageColumn(x: 0), right = PageColumn(x: 500)
        let page = Rig.web([.group([
            Rig.bar(bar, left),
            .group([.group([right.field("AXTextArea", "Message", "Hello", focused: true)])], id: "pane"),
        ])])
        Rig.expectAsBefore(page, first: ["Bold", "[field: Message] Hello"], "\(bar.rawValue) beside a bare composer")
    }

    /// Rows of buttons (8 plain groups, a button each) beside a short mail: no list (B10; a button's label is no text,
    /// B4), no pane: the visible page, as before.
    @Test func b10_c15_rowsOfButtonsBesideAShortMailAreNoPane() {
        let page = FrontContextPageScopeListsAcceptanceTests.shortMailBesideRows { $0.button("Folderword\(two($1)) Projects") }
        Rig.expectAsBefore(page, first: ["Folderword01", "Message01"], "rows of buttons beside a short mail")
    }

    // MARK: - C17, C18: a short line before the box

    /// A list of messages beside a reply bar, a recipient line or a hint is the thread (C17).
    @Test(arguments: Rig.Line.allCases)
    func c17_aShortLineBeforeTheBoxKeepsTheChatsThread(_ line: Rig.Line) {
        Rig.expectScoped(Rig.chatApp(before: { Rig.line(line, $0) }), holds: Self.chat + [Rig.chatMessage(6)],
                         not: Self.notChat, chip: .thread, node: "chat", "a chat, \(line.rawValue) before the box")
    }

    /// The messages as a run of rows, no list role (B7: a list of other things all the same): the thread first (C17).
    @Test(arguments: Rig.Line.allCases)
    func c17_aShortLineBeforeTheBoxKeepsAChatOfRows(_ line: Rig.Line) {
        let page = Rig.chatApp(messages: { [Rig.chatRows($0)] }, before: { Rig.line(line, $0) })
        Rig.expectScoped(page, holds: Self.chat, not: Self.notChat, chip: .thread, node: "chat",
                         "a chat of rows, \(line.rawValue) before the box")
    }

    /// The messages beside a short line and nothing else on the page but a banner: the thread found before anything
    /// else, the level around it adding nothing (C19), never the banner.
    @Test(arguments: Rig.Line.allCases)
    func c17_c19_aShortLineBeforeTheBoxWithNoSidebarKeepsTheThread(_ line: Rig.Line) {
        Rig.expectScoped(Rig.chatApp(sidebar: nil, before: { Rig.line(line, $0) }), holds: Self.chat, not: [Rig.banner],
                         chip: .thread, node: "app", "a chat with no sidebar, \(line.rawValue) before the box")
    }

    /// A short chat (150 characters) with the line before the box: the line makes the messages no pane (C18); the chat
    /// is the box's own pane (C14c), its messages in it: never the draft alone.
    @Test(arguments: Rig.Line.allCases)
    func c18_aShortLineBeforeTheBoxOfAShortChatKeepsItsMessages(_ line: Rig.Line) {
        Rig.expectScoped(Rig.shortChatApp(before: { Rig.line(line, $0) }), holds: Rig.chatMessages(3) + [Rig.draft],
                         not: Self.notChat, chip: .pane, node: "chat", "a short chat, \(line.rawValue) before the box")
    }

    // MARK: - C18, B7: a list of other things before a short branch

    /// A new chat's pane ("pane": `branch`, then the box holding "Hello"; both in a form landmark of their own when
    /// `form`) beside `list` (before it, or `after`), no other landmark anywhere.
    static func newChat(after: Bool = false, form: Bool = false, list: (PageColumn) -> PageNode = { Suite.titles($0) },
                        branch: (PageColumn) -> [PageNode]) -> PageNode {
        let left = PageColumn(x: 0), right = PageColumn(x: 500)
        let content = branch(right) + [.group([right.field("AXTextArea", "Message", "Hello", focused: true)])]
        let pane = PageNode.group(form ? [.landmark("AXLandmarkForm", label: "New chat", content)] : content, id: "pane")
        return Rig.web([.group(after ? [pane, list(left)] : [list(left), pane], id: "app")])
    }

    /// Eight chat titles of 15 characters (120 in all): an AXList, no links (B7, not navigation: B9).
    static func titles(_ column: PageColumn) -> PageNode { column.list((1...8).map { "Titleword\(two($0)) Ann" }) }

    /// A run of `count` rows of 11 characters ("Titleword01"), and `rest` characters of other text in the same node.
    static func titleRows(_ column: PageColumn, count: Int = 5, rest: Int = 0) -> PageNode {
        .group((1...count).map { PageNode(role: "AXRow", children: [column.text("Titleword\(two($0))")]) }
               + (rest > 0 ? [column.text(exactly("Titlenote", rest))] : []))
    }

    static func heading(_ column: PageColumn) -> [PageNode] { [column.heading("Chatword New chat")] }
    static let longLabel = "Chatword Start a conversation with Ann here"  // 43 characters

    static let panes: [PageScopeCase] = [
        PageScopeCase("a heading, beside an AXList of titles") { Suite.newChat(branch: { Suite.heading($0) }) },
        PageScopeCase("more than 40 characters of text, beside an AXList of titles") {
            Suite.newChat { [$0.text(Suite.longLabel)] }
        },
        PageScopeCase("a heading, beside an AXList of titles in wrappers") {
            Suite.newChat(list: { .group([.group([Suite.titles($0)])]) }, branch: { Suite.heading($0) })
        },
        PageScopeCase("a heading, beside a run of 5 rows") { Suite.newChat(list: { Suite.titleRows($0) }, branch: { Suite.heading($0) }) },
        PageScopeCase("a heading, beside a run of 5 rows holding half the node's text") {
            Suite.newChat(list: { Suite.titleRows($0, rest: 55) }, branch: { Suite.heading($0) })
        },
        PageScopeCase("45 characters of text in two lines at two levels of the branch, beside an AXList of titles") {
            let left = PageColumn(x: 0), right = PageColumn(x: 500)
            return Rig.web([.group([Suite.titles(left), .group([
                right.text("Chatword To Ann Example"),
                .group([right.text("Chatword Say hi to Ann"),
                        .group([right.field("AXTextArea", "Message", "Hello", focused: true)])]),
            ], id: "pane")], id: "app")])
        },
    ]

    /// The branch shows a heading or more than 40 characters before the box, a list of other things before it (under
    /// 200 in all, no thread): the branch, the box's own pane, the list never in it.
    @Test(arguments: panes)
    func c18_aListBeforeABranchWithAHeadingMakesTheBranchThePane(_ item: PageScopeCase) {
        Rig.expectScoped(item.page(), holds: ["Chatword", "[field: Message] Hello"], not: ["Titleword", "Titlenote"],
                         chip: .pane, node: "pane", item.name)
    }

    static let notPanes: [PageScopeCase] = [
        PageScopeCase("a short label (\"To: Ann Example\"), beside an AXList of titles") {
            Suite.newChat { [$0.text("To: Ann Example")] }
        },
        PageScopeCase("a \"Replying to\" bar, beside an AXList of titles") { Suite.newChat { Rig.line(.replyingTo, $0) } },
        PageScopeCase("a 40-character label, beside an AXList of titles") {
            Suite.newChat { [$0.text(exactly("Chatword To Ann", 40))] }
        },
        PageScopeCase("nothing, beside an AXList of titles") { Suite.newChat { _ in [] } },
        PageScopeCase("a heading, the list after the branch") { Suite.newChat(after: true, branch: { Suite.heading($0) }) },
        PageScopeCase("more than 40 characters, all inside the box's own form landmark") {
            Suite.newChat(form: true) { [$0.text(Suite.longLabel)] }
        },
        PageScopeCase("a heading, beside a run of only 4 rows (no list)") {
            Suite.newChat(list: { Suite.titleRows($0, count: 4) }, branch: { Suite.heading($0) })
        },
        PageScopeCase("a heading, beside 5 rows holding less than half the node's text (no list)") {
            Suite.newChat(list: { Suite.titleRows($0, rest: 100) }, branch: { Suite.heading($0) })
        },
        PageScopeCase("a heading, beside 5 plain items, no links, rows or cells (no list)") {
            Suite.newChat(list: { column in .group((1...5).map { .group([column.text("Titleword\(two($0))")]) }) },
                          branch: { Suite.heading($0) })
        },
    ]

    /// Otherwise the list makes no pane, and with no pane, no thread and no frame up to the page's own web area, the
    /// visible page goes, as before (C15).
    @Test(arguments: notPanes)
    func c18_c15_noListBeforeABranchWithAHeadingLeavesThePageAsBefore(_ item: PageScopeCase) {
        Rig.expectAsBefore(item.page(), first: ["Titleword01", "[field: Message] Hello"], item.name)
    }
}
