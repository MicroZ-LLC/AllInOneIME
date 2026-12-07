import CoreGraphics
import Foundation
import Testing
@testable import AllInOneIMECore

// The pages and the checks of the acceptance tests for "front context on a web page: the box's thread or pane"
// (0.7.7/page-scope), written from the spec's behaviour list only by a separate agent (AGENTS.md rule 11), without
// reading the implementation's own tests. With the caret in a message box in a web page, what goes (the window in
// front, `@agent`, `@reply`) is the box's thread or its own pane: never the panes beside it, never the whole page as a
// fallback. The suites are FrontContextPageScope*AcceptanceTests; each test names the item of the final behaviour list
// it checks: A1-A3 (when it applies), B4-B12 (the terms), C13-C19 (the scope), D20-D22 (what is read); "edge": a case
// the list implies. FrontContextPageScopePropertiesAcceptanceTests checks the two properties that matter most over
// every page shape here (FrontContextPageScopeShapes.swift): a conversation's last message always goes; a sidebar's,
// an inbox's, a navigation's, a banner's, a details pane's or the page behind a dialog's text never does.
//
// The shell reads the page with the Accessibility API (PageContextReader, in the app target, which these tests can't
// load) and hands the core a tree of `PageNode`s; the core makes the page's layers (`PageContext.make`) and a request
// takes its text (`FrontContext.text(limit:)`). So the pages here are trees built by hand as a reader reports them: AX
// roles ("AXGroup", "AXStaticText", "AXTextArea", "AXTable", …), ARIA landmarks, a tab panel and a dialog as an AXGroup's
// subrole, every piece of text on a row of its own (frames on the screen, top-left origin; a column scrolled above or
// below the window, or pinned to its edge 1 point high, is out of view). All the text is invented.
//
// What the list leaves open, read as narrowly as it allows:
//  A. "What goes" is `FrontContext.text(limit:)` of the page as `PageContext.make` makes it, at the two request limits
//     (4000, a model in the cloud's; 1500, the on-device model's; D22), what "@ this" sends with it
//     (`Prompt.withFrontContext`), plus `PageContext.layers()` / `.prompt(request:)` (`@agent`) and
//     `Prompt.replyMessage(_:page:)` (`@reply`). The node taken is `PageContext.threadScope(in:viewport:)`'s, told by its
//     `domID`.
//  B. Each pane says a word of its own ("Bannerword", "Navword", "Inboxword07", …) and its controls have labels found
//     nowhere else; a scope "holds" a part when that part's word is in what goes, and "never" a pane when its word is
//     nowhere in it.
//  C. "As before" (A1, C15): not scoped, no thread, the visible page in `visible` from its start (every pane's first
//     words in it), the text the title, the URL and that visible text, `<visible>` in the layers, chip "Page: <title>".
//  D. "At most 2000 characters" (D21): `PageContext.thread`, and what follows the title and URL in the window-in-front
//     text, are each at most 2000 characters, whatever the request's limit.
//  E. The box's line (D20) is the one with "← you are here"; with the box in view it is in what goes exactly once.
//  F. B4's "count as no text" (a toolbar, a tab group, a menu bar) and "controls' labels are not text" are checked only
//     where they count toward a threshold (200 before the box, a list's or a wrapper's text): the list doesn't say
//     whether such a bar's own static text, or a control's line ("[button: Send]"), is read into the scope's text.

// MARK: Building pages as a reader reports them

/// A column of the page on the screen: each piece of text or control goes on the next row down.
final class PageColumn {
    let x: CGFloat
    private(set) var y: CGFloat
    let height: CGFloat
    let step: CGFloat

    init(x: CGFloat, y: CGFloat = 130, height: CGFloat = 14, step: CGFloat = 16) {
        (self.x, self.y, self.height, self.step) = (x, y, height, step)
    }

    /// A column scrolled out of view, above the window.
    static func above(x: CGFloat) -> PageColumn { PageColumn(x: x, y: -3000) }
    /// A column scrolled out of view, below the window.
    static func below(x: CGFloat) -> PageColumn { PageColumn(x: x, y: 5000) }
    /// A column out of view the way Chrome reports one: pinned to the window's top edge, 1 point high.
    static func pinned(x: CGFloat) -> PageColumn { PageColumn(x: x, y: 40, height: 1, step: 0) }

    func next() -> CGRect {
        defer { y += step }
        return CGRect(x: x, y: y, width: 380, height: height)
    }

    func text(_ words: String) -> PageNode { PageNode(role: "AXStaticText", value: words, frame: next()) }

    func heading(_ words: String) -> PageNode {
        let frame = next()
        return PageNode(role: "AXHeading", frame: frame, children: [PageNode(role: "AXStaticText", value: words, frame: frame)])
    }

    /// A link: its words are static text inside it.
    func link(_ words: String) -> PageNode {
        let frame = next()
        return PageNode(role: "AXLink", frame: frame, children: [PageNode(role: "AXStaticText", value: words, frame: frame)])
    }

    func button(_ label: String) -> PageNode { PageNode(role: "AXButton", label: label, frame: next()) }

    func field(_ role: String, _ label: String, _ value: String, subrole: String? = nil, focused: Bool = false) -> PageNode {
        PageNode(role: role, subrole: subrole, label: label, value: value, focused: focused, frame: next())
    }

    /// A table: rows of cells, a row's cells side by side on one row of the screen.
    func table(_ rows: [[String]], role: String = "AXTable") -> PageNode {
        PageNode(role: role, children: rows.map { cells in
            let row = next()
            return PageNode(role: "AXRow", frame: row, children: cells.enumerated().map { index, words in
                let cell = CGRect(x: row.minX + CGFloat(index) * 130, y: row.minY, width: 120, height: row.height)
                return PageNode(role: "AXCell", frame: cell, children: [PageNode(role: "AXStaticText", value: words, frame: cell)])
            })
        })
    }

    /// An AXList, an item a row, each item a group holding its text.
    func list(_ items: [String]) -> PageNode {
        PageNode(role: "AXList", children: items.map { .group([text($0)]) })
    }

    /// An AXList of links, each item a group holding one link.
    func links(_ items: [String]) -> PageNode {
        PageNode(role: "AXList", children: items.map { .group([link($0)]) })
    }
}

extension PageNode {
    static func group(_ children: [PageNode], id: String? = nil) -> PageNode {
        PageNode(role: "AXGroup", domID: id, children: children)
    }

    /// A group with a subrole: a landmark, a tab panel, a dialog.
    static func landmark(_ subrole: String, label: String? = nil, id: String? = nil, _ children: [PageNode]) -> PageNode {
        PageNode(role: "AXGroup", subrole: subrole, label: label, domID: id, children: children)
    }

    /// A frame's web area (an iframe's document) inside the page.
    static func frameArea(_ children: [PageNode], id: String? = nil,
                          frame: CGRect = CGRect(x: 300, y: 300, width: 900, height: 1000)) -> PageNode {
        PageNode(role: "AXWebArea", domID: id, frame: frame, children: children)
    }
}

/// About `count` characters (a few more at most) of invented words, `marker` first.
func about(_ marker: String, _ count: Int) -> String {
    let filler = ["lorem", "ipsum", "dolor", "sit", "amet", "consectetur", "adipiscing", "elit", "sed", "do", "tempor"]
    var text = marker, index = 0
    while text.count < count {
        text += " " + filler[index % filler.count]
        index += 1
    }
    return text
}

func two(_ number: Int) -> String { number < 10 ? "0\(number)" : "\(number)" }

/// Exactly `count` characters, `marker` first (letters after it: no space to trim at either end).
func exactly(_ marker: String, _ count: Int) -> String {
    marker.count >= count ? String(marker.prefix(count)) : marker + String(repeating: "x", count: count - marker.count)
}

enum PageScopeChip { case thread, pane }

/// A page, named, for a parametrized test.
struct PageScopeCase: Sendable, CustomTestStringConvertible {
    var name: String
    var page: @Sendable () -> PageNode
    var testDescription: String { name }
    init(_ name: String, page: @escaping @Sendable () -> PageNode) { (self.name, self.page) = (name, page) }
}

// MARK: - The pages

enum PageScopeRig {
    static let app = "Google Chrome"
    static let title = "Spring offsite venue - Example Mail"
    static let url = "https://mail.example.com/mail/u/0/#inbox/thread-0042"
    /// The window (the browser's page area) on the screen.
    static let window = CGRect(x: 0, y: 40, width: 1600, height: 1400)
    /// The request limits: a model in the cloud's, the on-device model's.
    static let limits = [4000, 1500]
    /// The most of the scope's text that goes (D21).
    static let scopeMost = 2000

    /// A word of each pane beside the thread, said by that pane alone, and the labels of the controls in them.
    static let banner = "Bannerword", search = "Searchword", navigation = "Navword", tabs = "Tabword", inbox = "Inboxword",
               toolbar = "Toolbarword", sidebar = "Sideword", footer = "Footword"
    static let notTheThread = [banner, search, navigation, tabs, inbox, toolbar, "Main menu", "Search mail"]
    static let subject = "Subjectword Spring offsite venue"
    /// What is typed in the box so far.
    static let draft = "Thanks, see you there"
    /// The end of the box's line.
    static let here = "← you are here"
    static let senders = ["Ann Example", "Bo Example", "Cy Example", "Di Example"]
    /// Page text that reads exactly as the line of a box labelled "Reply" with nothing in it.
    static let fakeBoxLine = "★ [field: Reply]   ← you are here"

    static func body(_ number: Int) -> String { "Body\(two(number))" }

    static func web(_ children: [PageNode], id: String? = nil) -> PageNode {
        PageNode(role: "AXWebArea", label: title, domID: id, frame: window, children: children)
    }

    /// The mail page the earlier spec measured, from the web area down: a group holding the banner (a search landmark in
    /// it) and a group holding the navigation and main. Main holds a toolbar (its buttons add no text), a tab panel with
    /// the inbox's table in it (40 rows, several thousand characters; `tableInTabPanel` false: the tab panel, the toolbar
    /// and the table side by side), then `conversation`. `overlay` goes on top, at the web area (a dialog's layer).
    static func mailApp(searchFocused: Bool = false, tableInTabPanel: Bool = true,
                        conversation: (PageColumn) -> [PageNode] = { _ in [] },
                        overlay: (PageColumn) -> [PageNode] = { _ in [] }) -> PageNode {
        let top = PageColumn(x: 0, y: 50), left = PageColumn(x: 0), middle = PageColumn(x: 200), right = PageColumn(x: 900),
            front = PageColumn(x: 500, y: 300)
        let rows = (1...40).map { number in
            ["\(inbox)\(two(number)) \(senders[number % senders.count])", about("Weekly update", 70), "Nov \(number)"]
        }
        let tabText = middle.text("\(tabs) Primary · Promotions · Social")
        let tools = PageNode(role: "AXToolbar", children: [middle.button("\(toolbar) Archive"),
                                                           middle.button("\(toolbar) Report spam")])
        let table = middle.table(rows)
        let inboxPart: [PageNode] = tableInTabPanel ? [tools, .landmark("AXTabPanel", [tabText, table])]
            : [.landmark("AXTabPanel", [tabText]), tools, table]
        return web([
            .group([
                .landmark("AXLandmarkBanner", [
                    top.text("\(banner) Example Mail"), top.button("Main menu"),
                    .landmark("AXLandmarkSearch", [
                        top.field("AXTextField", "Search mail", searchFocused ? "offsite" : "", focused: searchFocused),
                        top.text("\(search) advanced options"),
                    ]),
                ]),
                .group([
                    .landmark("AXLandmarkNavigation", ["Inbox 12", "Starred", "Sent", "Drafts 3", "Spam"].map {
                        left.text("\(navigation) \($0)")
                    }),
                    .landmark("AXLandmarkMain", id: "main", inboxPart + conversation(right)),
                ]),
            ]),
        ] + overlay(front))
    }

    /// The open conversation, the measured levels from the top down: a group adding the subject's heading
    /// ("conversation"); a group adding nothing; the thread group ("thread"): its messages, then the reply form (a region
    /// landmark, or one of `formSubrole`, "form") holding the box.
    static func conversation(_ column: PageColumn,
                             messages: (PageColumn) -> [PageNode] = { PageScopeRig.messages(4, $0) },
                             formSubrole: String = "AXLandmarkRegion",
                             form: (PageColumn) -> [PageNode] = { PageScopeRig.replyForm($0) }) -> [PageNode] {
        [.group([
            column.heading(subject),
            .group([
                .group(messages(column) + [.landmark(formSubrole, label: "Reply", id: "form", form(column))], id: "thread"),
            ]),
        ], id: "conversation")]
    }

    /// A message: its sender's line (about 25 characters) and its body (`body(n)` first).
    static func message(_ number: Int, _ column: PageColumn, body length: Int = 135) -> PageNode {
        .group([column.text("Message\(two(number)) from \(senders[number % senders.count])"),
                column.text(about(body(number), length))])
    }

    /// `count` messages; four of them about 650 characters.
    static func messages(_ count: Int, _ column: PageColumn, body length: Int = 135) -> [PageNode] {
        (1...count).map { message($0, column, body: length) }
    }

    /// The reply form's text (about 40 characters), `help` after it, what goes `before` the box (a formatting bar), then
    /// the box and its button.
    static func replyForm(_ column: PageColumn, help: String? = nil, before: (PageColumn) -> [PageNode] = { _ in [] },
                          box: (PageColumn) -> PageNode = { PageScopeRig.box($0) }) -> [PageNode] {
        [column.text("To: Ann Example"), column.text("Replyword, reply to all")]
            + (help.map { [column.text($0)] } ?? [])
            + before(column) + [box(column), column.button("Send")]
    }

    /// The message box, a multi-line field.
    static func box(_ column: PageColumn, focused: Bool = true) -> PageNode {
        column.field("AXTextArea", "Message Body", draft, focused: focused)
    }

    /// A thread of four messages (about 650 characters before the box) in the measured mail page.
    static func measuredMailPage() -> PageNode {
        mailApp(conversation: { conversation($0) })
    }

    /// A short mail (the subject, one message of about 90 characters and the form, under 200 in all) beside a tab
    /// panel and the inbox's table.
    static func shortMailPage() -> PageNode {
        mailApp(tableInTabPanel: false, conversation: { conversation($0, messages: { PageScopeRig.messages(1, $0, body: 60) }) })
    }

    /// The thread mail page with `box` in the reply form in place of the focused reply box.
    static func mailWith(_ box: @escaping (PageColumn) -> PageNode) -> PageNode {
        mailApp(conversation: { conversation($0, form: { PageScopeRig.replyForm($0, box: box) }) })
    }

    /// A compose window ("dialog"): its heading, two one-line fields, `thread`, the body (the caret in it), a button.
    static func compose(_ column: PageColumn, thread: (PageColumn) -> [PageNode] = { _ in [] }) -> PageNode {
        .landmark("AXApplicationDialog", label: "New message", id: "dialog", [
            column.heading("Dialogword New message"),
            column.field("AXTextField", "To", "team@example.com"),
            column.field("AXTextField", "Subject", "Offsite"),
        ] + thread(column) + [
            column.field("AXTextArea", "Message Body", "Hi all,", focused: true),
            column.button("Send"),
        ])
    }

    /// A chat page: `list` beside the open conversation ("chat"): its heading, its lines (about 600 characters), the box.
    static func chatPage(list: (PageColumn) -> PageNode) -> PageNode {
        let left = PageColumn(x: 0), right = PageColumn(x: 500)
        return web([.group([
            list(left),
            .group([
                right.heading("Chatword Bo Example"),
                .group((1...6).map { right.text(about("Line\(two($0)) Bo:", 95)) }),
                .group([right.field("AXTextArea", "Message Bo Example", "", focused: true)]),
            ], id: "chat"),
        ])])
    }

    /// A post with its comments: a banner and a short navigation; the main landmark ("main") holding the post's heading,
    /// ten paragraphs (about 1450 characters), the comment form (a region) holding the box, then twenty comments (about
    /// 2900 characters). `shown` false: everything down to the box scrolled above the window, the comments in view.
    /// `fake`: that comment carries a line of page text that reads exactly as the box's line.
    static func postPage(shown: Bool = true, fake: Int? = nil) -> PageNode {
        let top = PageColumn(x: 0, y: 50), left = PageColumn(x: 0), column = PageColumn(x: 400)
        let upper = shown ? column : PageColumn.above(x: 400)
        return web([
            .landmark("AXLandmarkBanner", [top.text("\(banner) Example Blog")]),
            .landmark("AXLandmarkNavigation", ["Home", "Archive"].map { left.text("\(navigation) \($0)") }),
            .landmark("AXLandmarkMain", id: "main", [
                upper.heading("Postword Choosing a venue"),
                .group((1...10).map { upper.text(about("Para\(two($0))", 140)) }),
                .landmark("AXLandmarkRegion", label: "Comment", [
                    upper.text("Commentform Add a comment"),
                    upper.field("AXTextArea", "Reply", "", focused: true),
                    upper.button("Post"),
                ]),
                .group((1...20).map { number in
                    .group([column.text(about("Comment\(two(number)) Di:", 140))]
                           + (number == fake ? [column.text(fakeBoxLine)] : []))
                }),
            ]),
        ])
    }
}
