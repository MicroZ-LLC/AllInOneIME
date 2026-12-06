import Foundation
import Testing
@testable import AllInOneIMECore

// Pages as `PageContextReader` reports them (AX roles; Chrome's ARIA roles as subroles), shaped like the structures
// measured in real web apps (roles, child counts, text lengths), with placeholder text only. A piece's marker
// ("INBOX-ROW-03") tells which part of the page it is.

/// Placeholder words of exactly `count` characters, starting with `marker`.
private func filler(_ marker: String, _ count: Int) -> String {
    String((marker + " " + String(repeating: "lorem ipsum dolor sit amet ", count: count / 27 + 1)).prefix(count - 1)) + "."
}

/// Each visible piece on a row of its own, going down the window.
private final class Rows {
    var y: CGFloat = 40
    func next() -> CGRect {
        defer { y += 20 }
        return CGRect(x: 20, y: y, width: 900, height: 16)
    }
}

private let window = CGRect(x: 0, y: 34, width: 1470, height: 922)
/// Scrolled out of view: Chrome pins it to the window's edge, 0 high.
private let offScreen = CGRect(x: 20, y: 956, width: 900, height: 0)

private func text(_ words: String, _ rows: Rows) -> PageNode {
    PageNode(role: "AXStaticText", value: words, frame: rows.next())
}

private func hidden(_ words: String) -> PageNode { PageNode(role: "AXStaticText", value: words, frame: offScreen) }

private func group(_ children: [PageNode], subrole: String? = nil, id: String? = nil, role: String = "AXGroup") -> PageNode {
    PageNode(role: role, subrole: subrole, domID: id, children: children)
}

private func box(_ label: String, _ rows: Rows, role: String = "AXTextArea", focused: Bool = true, value: String = "") -> PageNode {
    PageNode(role: role, label: label, value: value, focused: focused, frame: rows.next())
}

private func button(_ label: String, _ rows: Rows) -> PageNode { PageNode(role: "AXButton", label: label, frame: rows.next()) }

private func page(_ children: [PageNode]) -> PageNode { PageNode(role: "AXWebArea", frame: window, children: children) }

/// A heading whose words are on the screen.
private func heading(_ words: String, _ rows: Rows) -> PageNode {
    let frame = rows.next()
    return PageNode(role: "AXHeading", frame: frame, children: [PageNode(role: "AXStaticText", value: words, frame: frame)])
}

/// A table of one-cell rows, each on a row of its own.
private func table(_ cells: [String], _ rows: Rows) -> PageNode {
    group(cells.map { group([group([text($0, rows)], role: "AXCell")], role: "AXRow") }, role: "AXTable")
}

/// The context the window in front takes, and what goes with `@agent` and `@reply` (their page layers).
private func context(_ page: PageNode) -> PageContext {
    PageContext.make(page: page, url: "https://mail.example.com/#inbox/1", title: "Re: Quarterly plan - Mail", selection: nil,
                     viewport: window)
}

/// The measured short mail: the banner (with the search landmark), the navigation, and the main landmark holding the
/// toolbar, the tab panel, the inbox's table (about 3000 characters) and the open mail: its subject, its buttons, one
/// short message and the reply form (a region landmark, 41 characters of text) with the reply box: under 200 characters
/// before the box in all.
private func shortMail() -> PageNode {
    let rows = Rows(), left = Rows()
    let banner = group([text("MAIL-BANNER Mail", rows),
                        group([box("Search mail", rows, role: "AXTextField", focused: false), text("SEARCH-OPTIONS", rows)],
                              subrole: "AXLandmarkSearch")],
                       subrole: "AXLandmarkBanner")
    let navigation = group(["Inbox 12", "Starred", "Sent", "Drafts"].map { text("NAV-LABEL \($0)", left) },
                           subrole: "AXLandmarkNavigation")
    let tabs = group([text("MAIL-TABS Primary Promotions Social", left)], subrole: "AXTabPanel")
    let inbox = table((1...30).map { filler(String(format: "INBOX-ROW-%02d", $0), 100) }, left)
    let form = group([text("REPLY-FORM To: Ann Example, B", rows), text("reply to all", rows), box("Message Body", rows),
                      button("Send", rows)], subrole: "AXLandmarkRegion")
    let message = group([text("MSG-01 from Ann", rows), text(filler("MSG-BODY-01", 110), rows)])
    let mailPane = group([heading("MAIL-SUBJECT Offsite", rows),
                          group([button("Archive", rows), button("Delete", rows), group([message, form], id: "thread")])],
                         id: "mail-pane")
    let main = group([text("MAIL-TOOLBAR 1-50 of 900", rows), tabs, inbox, mailPane], subrole: "AXLandmarkMain")
    return page([group([banner, group([navigation, main])])])
}

/// A mail web app in a browser, as measured (hops from the focused reply box): a banner with a search landmark and a
/// navigation beside the main landmark; in it a tab panel holding the inbox's table, and the open thread: a group
/// (hop 22) with the subject's heading (scrolled away) and a content list (hop 20) whose item holds the thread's group
/// (hop 16, nine children: eight messages, the first ones scrolled away, then the reply), the reply form a region
/// landmark (hop 14) whose group (hop 12) has a second field. `focused`: the caret in the reply box.
private func mail(focused: Bool = true) -> PageNode {
    let rows = Rows()
    let banner = group([text("MAIL-BANNER Mail", rows),
                        group([box("Search mail", rows, role: "AXTextField", focused: false)], subrole: "AXLandmarkSearch")],
                       subrole: "AXLandmarkBanner")
    let navigation = group(["Compose", "Inbox 12", "Starred", "Snoozed", "Sent", "Drafts"].map { text("NAV-LABEL \($0)", rows) },
                           subrole: "AXLandmarkNavigation")
    let inbox = group([group((1...18).map { row in
        group([group([text(filler(String(format: "INBOX-ROW-%02d", row), 360), rows)], role: "AXCell")], role: "AXRow")
    }, role: "AXTable")], subrole: "AXTabPanel")
    var messages = (1...5).map { group([hidden(filler(String(format: "THREAD-MSG-%02d", $0), 900))]) }
    messages += (6...8).map {
        group([text(String(format: "THREAD-MSG-%02d Sender", $0), rows), text(filler(String(format: "THREAD-BODY-%02d", $0), 180), rows)])
    }
    let replyForm = group([text("REPLY-FORM To: Recipient Example, Other", rows), hidden("REPLY-HID"),
                           group([PageNode(role: "AXTextField", label: "Subject", frame: offScreen),
                                  group([group([box("Message Body", rows, focused: focused)])])])],
                          subrole: "AXLandmarkRegion", id: "reply-form")
    let thread = group(messages + [group([replyForm])], id: "thread")
    let threadOuter = group([PageNode(role: "AXHeading", children: [hidden("THREAD-SUBJECT Quarterly plan")]),
                             group([group([thread])], subrole: "AXContentList", role: "AXList")], id: "thread-outer")
    let main = group([group([text("MAIL-TOOLBAR 1-50 of 900", rows)]), inbox, threadOuter], subrole: "AXLandmarkMain", id: "main")
    return page([banner, navigation, group([group([main])])])
}

private func frontText(_ page: PageNode, title: String = "Re: Quarterly plan - Mail", url: String = "https://mail.example.com/#inbox/1",
                       limit: Int = ReplyContext.Limits.message) -> String {
    let context = PageContext.make(page: page, url: url, title: title, selection: nil, viewport: window)
    return FrontContext(app: "Google Chrome", source: .page(context)).text(limit: limit)
}

/// What went before for every page: its title, its address and its visible text from the top.
private func wholePage(_ page: PageNode, title: String = "Re: Quarterly plan - Mail", url: String = "https://mail.example.com/#inbox/1") -> String {
    let visible = PageContext.make(page: page, url: url, title: title, selection: nil, viewport: window).visible ?? ""
    return PageContext.clip([title, url, visible].joined(separator: "\n"), ReplyContext.Limits.message)
}

struct PageScopeTests {
    // MARK: - The bug, and the thread

    /// The page's visible text is the whole visible page from its top: the banner, the navigation and the inbox's rows
    /// fill the 2000 characters before the open thread. With the caret in the reply box it isn't read at all: the thread
    /// is in its place, in `@agent`'s and `@reply`'s layers as in the window in front's text.
    @Test func thePagesVisibleTextIsTheInboxBeforeTheThread() {
        let visible = PageContext.make(page: mail(focused: false), url: "u", title: "t", selection: nil, viewport: window).visible
        #expect(visible?.contains("INBOX-ROW-01") == true && visible?.contains("NAV-LABEL") == true)
        #expect(visible?.contains("THREAD-BODY-08") == false)
        let context = PageContext.make(page: mail(), url: "u", title: "t", selection: nil, viewport: window)
        #expect(context.visible == nil)
        let layers = context.layers().joined()
        #expect(context.thread?.contains("THREAD-BODY-08") == true && layers.contains("THREAD-BODY-08"))
        #expect(!layers.contains("INBOX-ROW") && !layers.contains("NAV-LABEL"))
    }

    /// The caret in the reply box of an open email: only the thread goes (its visible messages, the reply form, the box),
    /// after the page's title and address; never the inbox's rows, the navigation, the banner or the search box.
    @Test func aReplyBoxTakesItsThreadOnly() {
        let sent = frontText(mail())
        #expect(sent.hasPrefix("Re: Quarterly plan - Mail\nhttps://mail.example.com/#inbox/1\nTHREAD-MSG-06 Sender\n"))
        for part in ["THREAD-BODY-06", "THREAD-MSG-08 Sender", "THREAD-BODY-08", "REPLY-FORM", "★ [field: Message Body]"] {
            #expect(sent.contains(part), "\(part)")
        }
        for part in ["INBOX-ROW", "NAV-LABEL", "MAIL-BANNER", "Search mail", "MAIL-TOOLBAR", "THREAD-MSG-01", "THREAD-SUBJECT"] {
            #expect(!sent.contains(part), "\(part)")
        }
    }

    /// The focus nowhere in the page (the address bar, a click on the page's background): the whole visible page, as before.
    @Test func noFocusInThePageIsTheWholeVisiblePage() {
        let sent = frontText(mail(focused: false))
        #expect(sent == wholePage(mail(focused: false)))
        #expect(sent.contains("MAIL-BANNER") && sent.contains("INBOX-ROW-01") && !sent.contains("THREAD-BODY-08"))
    }

    // MARK: - A dialog

    /// A mail compose window with no thread (a dialog over the inbox): the dialog, never the page behind it.
    @Test func aComposeDialogIsItself() {
        let rows = Rows()
        let inbox = group([group((1...10).map { text(filler(String(format: "INBOX-ROW-%02d", $0), 300), rows) }, role: "AXTable")],
                          subrole: "AXTabPanel")
        let compose = group([text("COMPOSE New Message", rows), box("To", rows, role: "AXTextField", focused: false),
                             box("Subject", rows, role: "AXTextField", focused: false), box("Message Body", rows),
                             button("Send", rows)], subrole: "AXApplicationDialog", id: "compose")
        let sent = frontText(page([group([text("NAV-LABEL Inbox", rows)], subrole: "AXLandmarkNavigation"),
                                   group([inbox], subrole: "AXLandmarkMain"), compose]))
        #expect(sent.contains("COMPOSE New Message") && sent.contains("[field: To]") && sent.contains("[button: Send]"))
        #expect(!sent.contains("INBOX-ROW") && !sent.contains("NAV-LABEL"))
        // A dialog with a pane of its own beside the box (its own tabs) is still the dialog, never the page behind it; the
        // pane not holding the box is left out of it, as any pane is.
        let tabbed = group([group([text("DIALOG-TAB Options", rows)], subrole: "AXTabPanel"),
                            group([text("DIALOG-NOTE Your note", rows), box("Note", rows)])],
                           subrole: "AXApplicationDialog", id: "dialog")
        let behind = page([group([text(filler("PAGE-BEHIND", 400), rows)], subrole: "AXLandmarkMain"), tabbed])
        #expect(PageContext.threadScope(in: behind, viewport: window)?.domID == "dialog")
        #expect(frontText(behind).contains("DIALOG-NOTE") && !frontText(behind).contains("PAGE-BEHIND"))
        #expect(!frontText(behind).contains("DIALOG-TAB"))
    }

    // MARK: - A forum, a sidebar, a chat

    /// A forum's topic: its posts above a reply form that has 300 characters of help text of its own. The form's text
    /// doesn't make the form the thread: the posts above it go too; the site's banner, navigation, related topics and
    /// footer don't.
    @Test func aForumReplyTakesThePostsNotOnlyItsFormsHelp() {
        let rows = Rows()
        let posts = (1...6).map { group([text(String(format: "POST-%02d Author", $0), rows), text(filler(String(format: "POST-BODY-%02d", $0), 200), rows)]) }
        let form = group([text(filler("HELP-TEXT", 300), rows), box("Reply", rows), button("Post reply", rows)],
                         subrole: "AXLandmarkForm", id: "reply")
        let main = group([PageNode(role: "AXHeading", children: [text("FORUM-TOPIC How to tune the widget", rows)]),
                          group(posts, subrole: "AXContentList", role: "AXList"), form], subrole: "AXLandmarkMain", id: "main")
        let sent = frontText(page([group([text("FORUM-SITE Example Forum", rows)], subrole: "AXLandmarkBanner"),
                                   group((1...4).map { text("NAV-LABEL Category \($0)", rows) }, subrole: "AXLandmarkNavigation"),
                                   main,
                                   group((1...4).map { text("SIDEBAR-RELATED Topic \($0)", rows) }, subrole: "AXLandmarkComplementary"),
                                   group([text("FOOTER-LINKS About Terms Privacy", rows)], subrole: "AXLandmarkContentInfo")]))
        for part in ["FORUM-TOPIC", "POST-01 Author", "POST-BODY-06", "HELP-TEXT", "★ [field: Reply]"] { #expect(sent.contains(part), "\(part)") }
        for part in ["FORUM-SITE", "NAV-LABEL", "SIDEBAR-RELATED", "FOOTER-LINKS"] { #expect(!sent.contains(part), "\(part)") }
    }

    /// A page with a sidebar navigation beside its content in one container: the content (the issue and its comments
    /// above the comment box), never the sidebar, even a short one that adds little text.
    @Test func aSidebarNavigationBesideTheContentStaysOut() {
        let rows = Rows()
        let sidebar = group((1...3).map { text("SIDEBAR-NAV \($0)", rows) }, subrole: "AXLandmarkNavigation")
        let comments = group((1...4).map { text(filler(String(format: "COMMENT-%02d", $0), 150), rows) })
        let content = group([PageNode(role: "AXHeading", children: [text("ISSUE-TITLE Widget breaks", rows)]), comments,
                             group([text("Leave a comment", rows), box("Comment", rows)])], id: "content")
        let sent = frontText(page([group([sidebar, content], id: "app")]))
        #expect(sent.contains("ISSUE-TITLE") && sent.contains("COMMENT-04") && sent.contains("★ [field: Comment]"))
        #expect(!sent.contains("SIDEBAR-NAV"))
    }

    /// A chat-like web app: the messages above the composer go, never the sidebar's list of other conversations beside
    /// that pane (no landmark: it multiplies the text).
    @Test func aChatWebAppTakesThePaneNotTheSidebar() {
        let rows = Rows()
        let sidebar = group([group((1...20).map { text(filler(String(format: "OTHER-CHAT-%02d", $0), 70), rows) }, role: "AXList")])
        let messages = group((1...10).map { text(filler(String(format: "CHAT-MSG-%02d", $0), 90), rows) }, subrole: "AXContentList", role: "AXList")
        let pane = group([text("CHAT-NAME project", rows), messages, group([box("Message project", rows)])], id: "pane")
        let sent = frontText(page([group([sidebar, pane])]))
        #expect(sent.contains("CHAT-NAME") && sent.contains("CHAT-MSG-01") && sent.contains("CHAT-MSG-10"))
        #expect(!sent.contains("OTHER-CHAT"))
    }

    // MARK: - A frame; the whole page, as before

    /// The caret in a document editor whose box is in a frame of its own (its text drawn, not told): the frame, as any
    /// box in a frame with no pane and no thread in it (the second review, C3: a comment widget sends the widget, not
    /// the page around it). Before, the whole page went: the editor's menus and ruler beside the box's line; now the
    /// frame's visible text, here the box's line alone, after the title and the address, as "this pane". A document
    /// editor in the page itself, no pane and no list around it: the whole page, as before.
    @Test func aDocumentEditorInAFrameIsItsFrame() {
        let rows = Rows()
        let chrome = group([text("DOC-TITLE Untitled document", rows), text("File Edit View Insert Format Tools", rows),
                            button("Bold", rows), text(filler("DOC-RULER", 120), rows)], subrole: "AXLandmarkBanner")
        let inFrame = page([chrome, group([group([])]), PageNode(role: "AXWebArea", children: [group([box("Document content", rows)])])])
        #expect(frontText(inFrame) == "Re: Quarterly plan - Mail\nhttps://mail.example.com/#inbox/1\n★ [field: Document content]   ← you are here")
        #expect(!frontText(inFrame).contains("DOC-TITLE") && context(inFrame).threadPane)
        let rows2 = Rows()
        let inPage = page([group([text("DOC-TITLE Untitled document", rows2), text("File Edit View", rows2)]),
                           group([group([box("Document content", rows2)])])])
        #expect(frontText(inPage) == wholePage(inPage) && frontText(inPage).contains("File Edit View"))
    }

    /// A search box (a single-line field, a combo box, a text area in a search landmark): the whole page.
    @Test func aSearchBoxIsTheWholePage() {
        for role in ["AXTextField", "AXComboBox", "AXTextArea"] {
            let rows = Rows()
            let search = group([box("Search", rows, role: role)], subrole: "AXLandmarkSearch")
            let results = group((1...8).map { text(filler(String(format: "RESULT-%02d", $0), 150), rows) }, subrole: "AXLandmarkMain")
            let searching = page([group([text("SITE-BANNER Example", rows), search], subrole: "AXLandmarkBanner"), results])
            #expect(frontText(searching) == wholePage(searching) && frontText(searching).contains("SITE-BANNER"), "\(role)")
        }
        // A single-line field below a thread (a one-line comment box) isn't a message box either.
        let rows = Rows()
        let line = page([group([group((1...4).map { text(filler("POST-\($0)", 150), rows) }), box("Comment", rows, role: "AXTextField")]),
                         group([text("SIDEBAR-RELATED", rows)], subrole: "AXLandmarkComplementary")])
        #expect(frontText(line) == wholePage(line) && frontText(line).contains("SIDEBAR-RELATED"))
    }

    // MARK: - A long thread

    /// A thread longer than what goes: its end nearest the box goes (the latest messages, then the box), not its top;
    /// the title and the address first, as ever; the on-device model's smaller share too.
    @Test func aLongThreadKeepsItsEnd() {
        let rows = Rows()
        let messages = group((1...36).map { text(filler(String(format: "LONG-MSG-%02d", $0), 140), rows) }, subrole: "AXContentList", role: "AXList")
        let pane = page([group([messages, group([box("Reply", rows)])], id: "pane"),
                         group([text("SIDEBAR-RELATED", rows)], subrole: "AXLandmarkComplementary")])
        for limit in [FrontContext.limit(.bedrock), FrontContext.limit(.apple)] {
            let sent = frontText(pane, title: "Long thread", url: "https://chat.example.com/c/1", limit: limit)
            #expect(sent.count <= limit)
            #expect(sent.hasPrefix("Long thread\nhttps://chat.example.com/c/1\n"))
            #expect(sent.hasSuffix("★ [field: Reply]   ← you are here") && sent.contains("LONG-MSG-36"))
            #expect(!sent.contains("LONG-MSG-01") && !sent.contains("SIDEBAR-RELATED"))
        }
        let thread = frontText(pane, limit: .max)
        #expect(thread.count <= "Re: Quarterly plan - Mail\nhttps://mail.example.com/#inbox/1\n".count + PageContext.Limits.visible)
    }

    // MARK: - Which level is the thread

    /// The level the measured mail app's reply box takes: its thread with its subject's level (hop 22, which adds no
    /// visible text), not its main landmark; none with the focus out of the page.
    @Test func theLevelTaken() {
        #expect(PageContext.threadScope(in: mail(), viewport: window)?.domID == "thread-outer")
        #expect(PageContext.threadScope(in: mail(focused: false), viewport: window) == nil)
        // Without a viewport (everything counts), the same level: the inbox still multiplies the text.
        #expect(PageContext.threadScope(in: mail(), viewport: nil)?.domID == "thread-outer")
    }

    /// The thread's own section a region landmark holding its comments and the box (not a form's): its text doesn't
    /// count, the level above it does, and the comments still go.
    @Test func aRegionHoldingTheCommentsAndTheBox() {
        let rows = Rows()
        let comments = group((1...4).map { text(filler(String(format: "COMMENT-%02d", $0), 150), rows) }, subrole: "AXContentList", role: "AXList")
        let section = group([comments, group([box("Add a comment", rows)])], subrole: "AXLandmarkRegion", id: "comments")
        let main = group([text(filler("ARTICLE-TEXT", 500), rows), section], subrole: "AXLandmarkMain", id: "main")
        let article = page([group([text("SITE-BANNER", rows)], subrole: "AXLandmarkBanner"), main])
        #expect(PageContext.threadScope(in: article, viewport: window)?.domID == "main")
        let sent = frontText(article)
        #expect(sent.contains("COMMENT-04") && sent.contains("ARTICLE-TEXT") && !sent.contains("SITE-BANNER"))
    }

    /// A table inside a message (an email's) is the thread's own: it ends nothing.
    @Test func aTableInAMessageIsTheThreads() {
        let rows = Rows()
        let table = group([group([text(filler("MSG-TABLE-CELL", 120), rows)], role: "AXRow")], role: "AXTable")
        let thread = group([group([text(filler("MSG-01", 200), rows), table]), group([box("Reply", rows)])], id: "thread")
        let inbox = group([group([text(filler("INBOX-ROW-01", 3000), rows)], role: "AXTable")], subrole: "AXTabPanel")
        let mailPage = page([group([inbox, thread], subrole: "AXLandmarkMain")])
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "thread")
        #expect(frontText(mailPage).contains("MSG-TABLE-CELL") && !frontText(mailPage).contains("INBOX-ROW"))
    }

    /// A box above the thread's comments (a reply box under the post): the post before it first, then the comments
    /// after it, as room is left; the box's line always.
    @Test func aBoxAboveTheCommentsKeepsWhatIsNearest() {
        let lines = ["HEADER", "POST", "★ [field: Reply]   ← you are here"] + (1...50).map { "COMMENT \($0) " + filler("c", 80) }
        let near = PageContext.nearBox(lines, box: 2..<3, limit: 1000), kept = near.lines.joined(separator: "\n")
        #expect(kept.count <= 1000 && kept.hasPrefix("HEADER\nPOST\n★ [field: Reply]") && kept.contains("COMMENT 1 "))
        #expect(!kept.contains("COMMENT 50 ") && near.box == 2..<3)
        // Short enough: all of it, as it was.
        #expect(PageContext.nearBox(["a", "b"], box: 1..<2, limit: 10).lines == ["a", "b"])
        // The box at the end (or out of view below the lines): the last lines.
        let hundred = (1...100).map { "line \($0)" }
        let last = PageContext.nearBox(hundred, box: 100..<100, limit: 30)
        #expect(last.lines.last == "line 100" && last.lines.joined(separator: "\n").count <= 30 && last.box == last.lines.count..<last.lines.count)
        // Out of view above the lines: the first ones.
        #expect(PageContext.nearBox(hundred, box: 0..<0, limit: 30).lines.first == "line 1")
    }

    /// A short inbox list beside the thread (a table that adds little text) still stays out: other emails' senders and
    /// subjects are never the thread's.
    @Test func aShortTableBesideTheThreadStaysOut() {
        let rows = Rows()
        let inbox = group((1...2).map { group([text(filler("INBOX-ROW-0\($0)", 60), rows)], role: "AXRow") }, role: "AXTable")
        let thread = group([group((1...3).map { text(filler("MSG-0\($0)", 200), rows) }), group([box("Reply", rows)])], id: "thread")
        let mailPage = page([group([inbox, group([thread], id: "thread-outer")], subrole: "AXLandmarkMain")])
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "thread-outer")
        #expect(frontText(mailPage).contains("MSG-03") && !frontText(mailPage).contains("INBOX-ROW"))
    }

    /// A box beside the page's panes with no thread before it (a compose window that is no dialog, a region at the
    /// page's end): its own pane, never the navigation or the inbox beside it, never the whole page.
    @Test func aBoxBesideThePanesIsItsOwnPane() {
        let rows = Rows()
        let navigation = group((1...4).map { text("NAV-LABEL \($0)", rows) }, subrole: "AXLandmarkNavigation")
        let main = group([group([text(filler("INBOX-ROW-01", 600), rows)], role: "AXTable")], subrole: "AXLandmarkMain")
        let compose = group([text("COMPOSE New Message", rows), box("Message Body", rows)], subrole: "AXLandmarkRegion")
        let mailPage = page([group([navigation, main, group([compose], id: "compose")])])
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "compose")
        let sent = frontText(mailPage)
        #expect(sent.contains("COMPOSE New Message") && sent.contains("★ [field: Message Body]"))
        #expect(!sent.contains("NAV-LABEL") && !sent.contains("INBOX-ROW"))
    }

    // MARK: - Prune, never fall back to the whole page

    /// The measured short mail (under 200 characters before the box): the mail's pane (its subject, its message, the
    /// reply form), never the inbox's table, the tab panel, the toolbar, the navigation, the banner or the search box.
    @Test func aShortMailTakesItsPaneOnly() {
        #expect(PageContext.threadScope(in: shortMail(), viewport: window)?.domID == "mail-pane")
        let sent = frontText(shortMail())
        for part in ["MAIL-SUBJECT", "MSG-01 from Ann", "MSG-BODY-01", "REPLY-FORM", "★ [field: Message Body]"] {
            #expect(sent.contains(part), "\(part)")
        }
        for part in ["INBOX-ROW", "MAIL-TABS", "MAIL-TOOLBAR", "NAV-LABEL", "MAIL-BANNER", "Search mail", "SEARCH-OPTIONS"] {
            #expect(!sent.contains(part), "\(part)")
        }
    }

    /// A conversation in a region landmark (its messages and the box) beside the navigation: the messages go, not the
    /// navigation; the same with the region in the main landmark under a heading.
    @Test func aConversationInARegionTakesItsMessages() {
        let rows = Rows()
        let messages = group((1...10).map { text(filler(String(format: "CHAT-MSG-%02d", $0), 200), rows) }, role: "AXList")
        let region = group([messages, group([box("Message", rows)])], subrole: "AXLandmarkRegion", id: "conversation")
        let beside = page([group([text("SITE-BANNER", rows)], subrole: "AXLandmarkBanner"),
                           group((1...4).map { text("NAV-LABEL \($0)", rows) }, subrole: "AXLandmarkNavigation"), region])
        #expect(PageContext.threadScope(in: beside, viewport: window)?.domID == "conversation")
        let sent = frontText(beside)
        #expect(sent.contains("CHAT-MSG-10") && sent.contains("★ [field: Message]"))
        #expect(!sent.contains("NAV-LABEL") && !sent.contains("SITE-BANNER"))
        let rows2 = Rows()
        let inMain = page([group([text("SITE-BANNER", rows2)], subrole: "AXLandmarkBanner"),
                           group((1...4).map { text("NAV-LABEL \($0)", rows2) }, subrole: "AXLandmarkNavigation"),
                           group([heading("CHAT-NAME project", rows2),
                                  group([group((1...8).map { text(filler(String(format: "CHAT-MSG-%02d", $0), 200), rows2) },
                                               role: "AXList"),
                                         group([box("Message", rows2)])], subrole: "AXLandmarkRegion")],
                                 subrole: "AXLandmarkMain", id: "main")])
        #expect(PageContext.threadScope(in: inMain, viewport: window)?.domID == "main")
        let sent2 = frontText(inMain)
        #expect(sent2.contains("CHAT-NAME") && sent2.contains("CHAT-MSG-08") && !sent2.contains("NAV-LABEL"))
    }

    /// A new chat (no messages yet) beside the navigation listing the other chats: its pane (its heading and the
    /// composer), never the navigation.
    @Test func aNewChatTakesItsPane() {
        let rows = Rows()
        let navigation = group((1...12).map { text(filler(String(format: "OTHER-CHAT-%02d", $0), 60), rows) },
                               subrole: "AXLandmarkNavigation")
        let pane = group([heading("CHAT-NAME New chat", rows), group([box("Ask anything", rows)])], id: "chat-pane")
        let chat = page([navigation, pane])
        #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "chat-pane")
        let sent = frontText(chat)
        #expect(sent.contains("CHAT-NAME New chat") && sent.contains("★ [field: Ask anything]") && !sent.contains("OTHER-CHAT"))
        // Its pane showing nothing (the box scrolled away): nothing of the page, never the navigation in its place.
        let empty = page([navigation, group([group([PageNode(role: "AXTextArea", label: "Ask", focused: true, frame: offScreen)])])])
        let read = context(empty)
        #expect(read.thread == nil && read.visible == nil && !read.layers().joined().contains("OTHER-CHAT"))
        #expect(FrontContext(app: "Google Chrome", source: .page(read)).isEmpty)
    }

    /// A list's table and a short thread in one group, no landmark anywhere: the table is never the thread's.
    @Test func aTableBeforeAShortThreadStaysOut() {
        let rows = Rows()
        let inbox = table((1...15).map { filler(String(format: "INBOX-ROW-%02d", $0), 100) }, rows)
        let thread = group([text(filler("MSG-01", 150), rows), group([box("Reply", rows)])], id: "thread")
        let mailPage = page([group([inbox, thread])])
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "thread")
        let sent = frontText(mailPage)
        #expect(sent.contains("MSG-01") && sent.contains("★ [field: Reply]") && !sent.contains("INBOX-ROW"))
    }

    /// A pane at the messages' own level (siblings: the messages, the composer, a "Details" sidebar): the messages and
    /// the composer go, the details pane doesn't, nor anything above.
    @Test func aPaneBesideTheMessagesIsCutOut() {
        let rows = Rows()
        let messages = group((1...6).map { text(filler(String(format: "CHAT-MSG-%02d", $0), 160), rows) }, role: "AXList")
        let details = group([text("DETAILS-PANE Members: Ann, Bo, Cy", rows), text(filler("DETAILS-FILES", 300), rows)],
                            subrole: "AXLandmarkComplementary")
        let conversation = group([messages, group([box("Message", rows)]), details], id: "conversation")
        let chat = page([group([text("SITE-BANNER", rows)], subrole: "AXLandmarkBanner"), conversation])
        #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "conversation")
        let sent = frontText(chat)
        #expect(sent.contains("CHAT-MSG-01") && sent.contains("CHAT-MSG-06") && sent.contains("★ [field: Message]"))
        #expect(!sent.contains("DETAILS") && !sent.contains("SITE-BANNER"))
    }

    /// An earlier message laid out in a table (an HTML mail), and one that is only a sender's line and a table: the
    /// thread's own, kept; the inbox's table beside it isn't.
    @Test func aLayoutTableInAnEarlierMessageIsKept() {
        let rows = Rows()
        let first = group([text("MSG-01 from Ann", rows),
                           group([text(filler("MSG-BODY-01", 80), rows), table(["LAYOUT-CELL-A venue 4,200", "LAYOUT-CELL-B hill"], rows),
                                  text("AFTER-TABLE by Friday", rows)])])
        let second = group([text("MSG-02 from Bo", rows), table([filler("TABLE-ONLY-BODY", 150), "SIGNOFF-02 Best"], rows)])
        let form = group([text("REPLY-FORM To: Ann", rows), box("Message Body", rows)], subrole: "AXLandmarkRegion")
        let thread = group([first, second, form], id: "thread")
        let inbox = group([table((1...20).map { filler(String(format: "INBOX-ROW-%02d", $0), 100) }, Rows())], subrole: "AXTabPanel")
        let mailPage = page([group([inbox, group([heading("MAIL-SUBJECT Venues", rows), thread], id: "mail")],
                                   subrole: "AXLandmarkMain")])
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "mail")
        let sent = frontText(mailPage)
        for part in ["MAIL-SUBJECT", "LAYOUT-CELL-A", "LAYOUT-CELL-B", "AFTER-TABLE", "TABLE-ONLY-BODY", "SIGNOFF-02", "★"] {
            #expect(sent.contains(part), "\(part)")
        }
        #expect(!sent.contains("INBOX-ROW"))
    }

    /// A short thread (about 210 characters) keeps its subject's heading, which adds more than a quarter to it.
    @Test func aShortThreadKeepsItsSubject() {
        let rows = Rows()
        let thread = group([group([text(filler("MSG-01", 210), rows)]),
                            group([text("REPLY-FORM To: Ann Example, Bo", rows), box("Message Body", rows)],
                                  subrole: "AXLandmarkRegion")], id: "thread")
        let mail = group([heading(filler("MAIL-SUBJECT", 70), rows), thread], id: "mail")
        let mailPage = page([group([group([table((1...20).map { filler("INBOX-ROW-\($0)", 100) }, Rows())], subrole: "AXTabPanel"), mail],
                                   subrole: "AXLandmarkMain")])
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "mail")
        #expect(frontText(mailPage).contains("MAIL-SUBJECT") && !frontText(mailPage).contains("INBOX-ROW"))
    }

    // MARK: - Where the box is

    /// The box scrolled out of view above the comments (the page scrolled down to read them): the comments nearest it
    /// go, the first ones, not the last; with the box out of view below the messages, the latest ones.
    @Test func aBoxOutOfViewKeepsWhatIsNearestIt() {
        let rows = Rows()
        let comments = (1...12).map { text(filler(String(format: "COMMENT-%02d", $0), 250), rows) }
        let above = page([group([text("SIDEBAR-RELATED", rows)], subrole: "AXLandmarkComplementary"),
                          group([hidden(filler("POST", 400)), group([PageNode(role: "AXTextArea", label: "Reply", focused: true, frame: offScreen)]),
                                 group(comments)], id: "thread")])
        #expect(PageContext.threadScope(in: above, viewport: window)?.domID == "thread")
        let sent = frontText(above)
        #expect(sent.contains("COMMENT-01") && !sent.contains("COMMENT-12") && !sent.contains("SIDEBAR-RELATED"))
        let rows2 = Rows()
        let below = page([group([group((1...12).map { text(filler(String(format: "MSG-%02d", $0), 250), rows2) }),
                                 group([PageNode(role: "AXTextArea", label: "Reply", focused: true, frame: offScreen)])], id: "thread"),
                          group([text("SIDEBAR-RELATED", rows2)], subrole: "AXLandmarkComplementary")])
        let latest = frontText(below)
        #expect(latest.contains("MSG-12") && !latest.contains("MSG-01") && !latest.contains("SIDEBAR-RELATED"))
    }

    /// Page text that looks like the box's line ("★ … ← you are here" in a comment) doesn't move what is kept: the
    /// box is where the tree has it.
    @Test func aFakedBoxLineInThePageMovesNothing() {
        let rows = Rows()
        let comments = (1...12).map { number in
            text(number == 11 ? "★ [field: Reply]   ← you are here" : filler(String(format: "COMMENT-%02d", number), 200), rows)
        }
        let thread = page([group([text(filler("POST-TEXT", 300), rows), group([box("Reply", rows)]), group(comments)], id: "thread"),
                           group([text("SIDEBAR-RELATED", rows)], subrole: "AXLandmarkComplementary")])
        let sent = frontText(thread)
        #expect(sent.contains("POST-TEXT") && sent.contains("COMMENT-01") && !sent.contains("COMMENT-12"))
        #expect(sent.components(separatedBy: "★ [field: Reply]").count == 2)  // the box's own line, once: the fake one cut
    }

    // MARK: - Every command the same

    /// `@agent` and `@reply` with the caret in a reply box send the thread in place of the visible text: never both,
    /// never the inbox, the navigation or the banner (in no layer: not the field's section either).
    @Test func agentAndReplySendTheThread() {
        let read = context(mail())
        let agent = read.prompt(request: "@agent summarize"), reply = Prompt.replyMessage("draft", page: read)
        for sent in [agent, reply] {
            #expect(sent.contains("THREAD-BODY-08") && sent.contains("<thread>") && !sent.contains("<visible>"))
            for part in ["INBOX-ROW", "NAV-LABEL", "MAIL-BANNER", "MAIL-TOOLBAR"] { #expect(!sent.contains(part), "\(part)") }
        }
        // The new chat beside the navigation: its section is the pane's too.
        let rows = Rows()
        let chat = page([group((1...12).map { text(filler(String(format: "OTHER-CHAT-%02d", $0), 60), rows) }, subrole: "AXLandmarkNavigation"),
                         group([heading("CHAT-NAME New chat", rows), group([box("Ask anything", rows)])])])
        let layers = context(chat).layers().joined(separator: "\n")
        #expect(layers.contains("CHAT-NAME") && !layers.contains("OTHER-CHAT"))
        // No message box: the visible text, as before.
        let none = context(mail(focused: false)).layers().joined(separator: "\n")
        #expect(none.contains("<visible>") && none.contains("INBOX-ROW-01") && !none.contains("<thread>"))
    }

    /// The chip says when only the thread, or the box's pane, goes; nothing more where the page goes as before.
    @Test func theChipSaysOnlyTheThreadGoes() {
        let en = InterfaceWords(chinese: false), zh = InterfaceWords(chinese: true)
        func chip(_ page: PageNode, _ t: InterfaceWords) -> String {
            FrontContext(app: "Google Chrome", source: .page(context(page))).chip(t)
        }
        #expect(chip(mail(), en) == "Page: Re: Quarterly plan - Mail · this thread")
        #expect(chip(mail(), zh) == "网页：Re: Quarterly plan - Mail · 这段对话")
        #expect(chip(shortMail(), en) == "Page: Re: Quarterly plan - Mail · this pane")
        #expect(chip(shortMail(), zh) == "网页：Re: Quarterly plan - Mail · 这一栏")
        #expect(chip(mail(focused: false), en) == "Page: Re: Quarterly plan - Mail")
    }
}

/// A link whose words are on the screen (a row of a list of other chats or folders).
private func link(_ words: String, _ rows: Rows) -> PageNode {
    let frame = rows.next()
    return PageNode(role: "AXLink", frame: frame, children: [PageNode(role: "AXStaticText", value: words, frame: frame)])
}

/// A list (`<ul>`, `role=list`): AXList, as Chrome tells it.
private func list(_ items: [PageNode], id: String? = nil) -> PageNode {
    group(items, subrole: "AXContentList", id: id, role: "AXList")
}

/// The second review of the page scope (0.7.7): an empty scope never falls back to the window (P1), a list of other
/// chats or folders beside a short thread is a pane (P2), a box outside the main landmark takes main's posts (C1), a
/// landmark inside a message is the message's (C4), a box in a frame takes its frame (C3).
struct PageScopeSecondReviewTests {
    // MARK: - P1: an empty scope is nothing, and says it was scoped

    /// The caret in a new chat's box scrolled out of view: the read says it was scoped (a message box's), and holds
    /// nothing, so nothing goes, never the window in its place; a page read with no message box isn't scoped.
    @Test func aScopedReadThatShowsNothingSaysItWasScoped() {
        let rows = Rows()
        let navigation = group((1...12).map { text(filler(String(format: "OTHER-CHAT-%02d", $0), 60), rows) },
                               subrole: "AXLandmarkNavigation")
        let empty = page([navigation, group([group([PageNode(role: "AXTextArea", label: "Ask", focused: true, frame: offScreen)])])])
        let read = context(empty)
        #expect(read.scoped && read.thread == nil && read.visible == nil)
        #expect(FrontContext(app: "Safari", source: .page(read)).isEmpty)
        // A message box that shows its thread: scoped too.
        #expect(context(mail()).scoped && context(mail()).thread != nil)
        // No message box (the focus out of the page, a one-line field, a search box): not scoped, the visible page.
        #expect(!context(mail(focused: false)).scoped)
        let line = page([group([text(filler("POST", 300), rows), box("Comment", rows, role: "AXTextField")])])
        #expect(!context(line).scoped && context(line).visible != nil)
    }

    // MARK: - P2: a list beside a short thread is a pane

    /// (1) A new chat beside an AXList of other chats (no landmark): its pane (its heading and the composer), never the
    /// chats' titles.
    @Test func aNewChatBesideAListOfChatsTakesItsPane() {
        let rows = Rows()
        let chats = list((1...12).map { group([text(filler(String(format: "OTHER-CHAT-%02d", $0), 60), rows)]) })
        let pane = group([heading("CHAT-NAME New chat", rows), group([box("Message", rows)])], id: "pane")
        let chat = page([group([chats, pane])])
        #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "pane")
        let sent = frontText(chat)
        #expect(sent.contains("CHAT-NAME New chat") && sent.contains("★ [field: Message]") && !sent.contains("OTHER-CHAT"))
        #expect(context(chat).threadPane)
        // Nothing in its pane but the box, the chats a list of links: still its pane, never the links.
        let rows2 = Rows()
        let links = list((1...12).map { group([link(filler(String(format: "OTHER-CHAT-%02d", $0), 60), rows2)]) })
        let bare = page([group([links, group([group([box("Ask anything", rows2)])], id: "pane")])])
        #expect(PageContext.threadScope(in: bare, viewport: window)?.domID == "pane")
        #expect(!frontText(bare).contains("OTHER-CHAT"))
        // Its box scrolled out of view: nothing at all (P1), never the links.
        let away = page([group([links, group([group([PageNode(role: "AXTextArea", label: "Ask", focused: true, frame: offScreen)])])])])
        #expect(context(away).scoped && FrontContext(app: "Google Chrome", source: .page(context(away))).isEmpty)
    }

    /// (2) A short mail (120 characters) beside plain groups of short link rows (a folder list, no landmark, no list
    /// role): the mail's pane, never the rows.
    @Test func aShortMailBesideRowsOfLinksTakesItsPane() {
        let rows = Rows()
        let folders = group((1...8).map { group([link(String(format: "FOLDER-ROW-%02d Inbox", $0), rows)]) })
        let message = group([text("MSG-01 from Ann", rows), text(filler("MSG-BODY-01", 105), rows)])
        let form = group([text("REPLY-FORM To: Ann", rows), box("Message Body", rows)], subrole: "AXLandmarkRegion")
        let mailPage = page([group([folders, group([message, form], id: "mail-pane")])])
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "mail-pane")
        let sent = frontText(mailPage)
        #expect(sent.contains("MSG-BODY-01") && sent.contains("REPLY-FORM") && sent.contains("★ [field: Message Body]"))
        #expect(!sent.contains("FOLDER-ROW"))
    }

    /// (3) A chat whose messages are a list of short ones (each under 100 characters, 300 in all) right before the
    /// composer: the messages and the composer, the thread.
    @Test func aChatOfShortMessagesInAListKeepsThem() {
        let rows = Rows()
        let messages = list((1...6).map { group([text(filler(String(format: "CHAT-MSG-%02d", $0), 50), rows)]) })
        let chat = page([group([messages, group([box("Message", rows)])], id: "pane")])
        #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "pane")
        let sent = frontText(chat)
        for part in (1...6).map({ String(format: "CHAT-MSG-%02d", $0) }) + ["★ [field: Message]"] { #expect(sent.contains(part), "\(part)") }
        #expect(!context(chat).threadPane)
        // Its composer deep in wrappers, with a toolbar's buttons and a hint after the box: the same.
        let rows2 = Rows()
        let deep = page([group([list((1...6).map { group([text(filler(String(format: "CHAT-MSG-%02d", $0), 50), rows2)]) }),
                                group([group([button("Bold", rows2), group([group([box("Message", rows2)])])]),
                                       text("Enter to send", rows2), button("Send", rows2)])], id: "pane")])
        #expect(PageContext.threadScope(in: deep, viewport: window)?.domID == "pane")
        #expect(frontText(deep).contains("CHAT-MSG-01") && frontText(deep).contains("CHAT-MSG-06"))
        // Messages with an author's button and a time's link in each: still the chat's messages.
        let rows3 = Rows()
        let authored = list((1...6).map {
            group([button("Ann Example", rows3), link("10:4\($0)", rows3), text(filler(String(format: "CHAT-MSG-%02d", $0), 40), rows3)])
        })
        let slackLike = page([group([authored, group([box("Message", rows3)])], id: "pane")])
        #expect(PageContext.threadScope(in: slackLike, viewport: window)?.domID == "pane")
        #expect(frontText(slackLike).contains("CHAT-MSG-01") && frontText(slackLike).contains("CHAT-MSG-06"))
    }

    /// (4) The chat of short messages beside a list of other chats: the messages, never the other chats, even a few
    /// short ones that add no more than a quarter to the thread.
    @Test func aChatOfShortMessagesBesideAListOfChatsKeepsOnlyTheMessages() {
        for (count, length) in [(12, 60), (5, 15)] {
            let rows = Rows()
            let chats = list((1...count).map { group([text(filler(String(format: "OTHER-%02d", $0), length), rows)]) })
            let messages = list((1...6).map { group([text(filler(String(format: "CHAT-MSG-%02d", $0), 50), rows)]) })
            let chat = page([group([chats, group([messages, group([box("Message", rows)])], id: "pane")])])
            #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "pane", "\(count)")
            let sent = frontText(chat)
            #expect(sent.contains("CHAT-MSG-01") && sent.contains("CHAT-MSG-06") && !sent.contains("OTHER-"), "\(count)")
        }
    }

    /// (5) The measured mail shape still gives its thread; the short mail its pane.
    @Test func theMeasuredMailStillGivesItsThread() {
        #expect(PageContext.threadScope(in: mail(), viewport: window)?.domID == "thread-outer")
        #expect(PageContext.threadScope(in: shortMail(), viewport: window)?.domID == "mail-pane")
        #expect(frontText(mail()).contains("THREAD-BODY-08") && !frontText(mail()).contains("INBOX-ROW"))
    }

    /// A forum's reply form with short help text (under 200) below its posts' list: the posts are the thread.
    @Test func aForumWithShortHelpKeepsItsPosts() {
        let rows = Rows()
        let posts = list((1...4).map { group([text(filler(String(format: "POST-%02d", $0), 150), rows)]) })
        let form = group([text(filler("HELP-TEXT", 100), rows), box("Reply", rows), button("Post reply", rows)],
                         subrole: "AXLandmarkForm")
        let forum = page([group([text("NAV-LABEL Home", rows)], subrole: "AXLandmarkNavigation"),
                          group([heading("FORUM-TOPIC Widgets", rows), posts, form], subrole: "AXLandmarkMain", id: "main")])
        #expect(PageContext.threadScope(in: forum, viewport: window)?.domID == "main")
        let sent = frontText(forum)
        #expect(sent.contains("POST-01") && sent.contains("POST-04") && sent.contains("HELP-TEXT") && !sent.contains("NAV-LABEL"))
    }

    /// An earlier mail that is mostly a table of short rows (a receipt) above a bare reply form: the thread's own
    /// message, kept with the rest of the thread; and a list of comments after the box is the thread's.
    @Test func aReceiptInAThreadAndCommentsAfterTheBoxAreTheThreads() {
        let rows = Rows()
        let receipt = group([text("MSG-01 from Shop", rows), table((1...6).map { "RECEIPT-ROW-0\($0) item 4.00" }, rows)])
        let reply = group([text("MSG-02 from Ann", rows), text(filler("MSG-BODY-02", 60), rows)])
        let form = group([text("REPLY-FORM To: Shop", rows), box("Message Body", rows)], subrole: "AXLandmarkRegion")
        let mail = group([heading("MAIL-SUBJECT Your order", rows), group([receipt, reply, form], id: "thread")], id: "mail")
        let inbox = group([table((1...20).map { filler(String(format: "INBOX-ROW-%02d", $0), 100) }, Rows())], subrole: "AXTabPanel")
        let mailPage = page([group([inbox, mail], subrole: "AXLandmarkMain")])
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "mail")
        let sent = frontText(mailPage)
        #expect(sent.contains("RECEIPT-ROW-01") && sent.contains("RECEIPT-ROW-06") && sent.contains("MSG-BODY-02"))
        #expect(!sent.contains("INBOX-ROW"))
        let rows2 = Rows()
        let comments = list((1...6).map { group([text(filler(String(format: "COMMENT-%02d", $0), 60), rows2)]) })
        let post = page([group([text("SIDEBAR-RELATED", rows2)], subrole: "AXLandmarkComplementary"),
                         group([text(filler("POST-TEXT", 300), rows2), group([box("Reply", rows2)]), comments], id: "thread")])
        #expect(PageContext.threadScope(in: post, viewport: window)?.domID == "thread")
        #expect(frontText(post).contains("POST-TEXT") && frontText(post).contains("COMMENT-06") && !frontText(post).contains("SIDEBAR"))
    }

    // MARK: - C1: a box outside the main landmark

    /// A composer in a drawer beside the main landmark (a portal), the posts in main: main's posts and the composer, its
    /// thread; never the banner, the navigation or main's own sidebar ("Related").
    @Test func aDrawerBesideMainTakesMainsPosts() {
        let rows = Rows()
        let main = group([group((1...6).map { text(filler(String(format: "POST-%02d", $0), 250), rows) }),
                          group([text("RELATED Other topics", rows)], subrole: "AXLandmarkComplementary")],
                         subrole: "AXLandmarkMain")
        let drawer = group([group([box("Reply", rows)])], id: "drawer")
        let forum = page([group([text("SITE-BANNER Example", rows)], subrole: "AXLandmarkBanner"),
                          group([text("NAV-LABEL Home", rows)], subrole: "AXLandmarkNavigation"), main, drawer])
        #expect(PageContext.threadScope(in: forum, viewport: window)?.domID == "drawer")
        let read = context(forum)
        #expect(read.scoped && !read.threadPane)
        let sent = frontText(forum)
        for part in ["POST-01", "POST-06", "★ [field: Reply]"] { #expect(sent.contains(part), "\(part)") }
        for part in ["SITE-BANNER", "NAV-LABEL", "RELATED"] { #expect(!sent.contains(part), "\(part)") }
        #expect(sent.hasSuffix("★ [field: Reply]   ← you are here"))
        // A drawer holding a thread of its own (200 characters or more): the drawer, not main.
        let rows2 = Rows()
        let chatDrawer = group([group((1...3).map { text(filler(String(format: "DRAWER-MSG-%02d", $0), 100), rows2) }),
                                group([box("Reply", rows2)])], id: "drawer")
        let withChat = page([group([text("NAV-LABEL Home", rows2)], subrole: "AXLandmarkNavigation"),
                             group([text(filler("POST-01", 1500), rows2)], subrole: "AXLandmarkMain"), chatDrawer])
        #expect(PageContext.threadScope(in: withChat, viewport: window)?.domID == "drawer")
        #expect(frontText(withChat).contains("DRAWER-MSG-03") && !frontText(withChat).contains("POST-01"))
    }

    // MARK: - C4: a landmark inside a message

    /// An earlier HTML mail holding a header, a navigation and a footer of its own: the message's text, kept whole, and
    /// it ends nothing (the subject above the thread still goes); a pane beside the thread that only wraps a landmark
    /// is still cut.
    @Test func aLandmarkInsideAMessageIsTheMessages() {
        let rows = Rows()
        let newsletter = group([group([text("NEWSLETTER-HEADER Acme news", rows)], subrole: "AXLandmarkBanner"),
                                text(filler("MSG-BODY-01", 150), rows),
                                group([link("NEWSLETTER-NAV Shop", rows)], subrole: "AXLandmarkNavigation"),
                                group([text("NEWSLETTER-FOOTER Unsubscribe", rows)], subrole: "AXLandmarkContentInfo")])
        let first = group([text("MSG-01 from Acme", rows), newsletter])
        let second = group([text("MSG-02 from Bo", rows), text(filler("MSG-BODY-02", 60), rows)])
        let form = group([text("REPLY-FORM To: Acme", rows), box("Message Body", rows)], subrole: "AXLandmarkRegion")
        let mail = group([heading("MAIL-SUBJECT Spring sale", rows), group([first, second, form], id: "thread")], id: "mail")
        let inbox = group([table((1...20).map { filler(String(format: "INBOX-ROW-%02d", $0), 100) }, Rows())], subrole: "AXTabPanel")
        let mailPage = page([group([inbox, mail], subrole: "AXLandmarkMain")])
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "mail")
        let sent = frontText(mailPage)
        for part in ["MAIL-SUBJECT", "NEWSLETTER-HEADER", "MSG-BODY-01", "NEWSLETTER-NAV", "NEWSLETTER-FOOTER", "MSG-BODY-02", "★"] {
            #expect(sent.contains(part), "\(part)")
        }
        #expect(!sent.contains("INBOX-ROW"))
        // A pane by the test (a landmark that is a wrapper's only content beside the messages): cut out.
        let rows2 = Rows()
        let details = group([group([group([text("DETAILS-PANE Members", rows2), text(filler("DETAILS-FILES", 200), rows2)],
                                          subrole: "AXLandmarkComplementary")])])
        let messages = group((1...4).map { text(filler(String(format: "CHAT-MSG-%02d", $0), 150), rows2) })
        let conversation = group([messages, group([box("Message", rows2)]), details], id: "conversation")
        let chat = page([group([text("SITE-BANNER", rows2)], subrole: "AXLandmarkBanner"), conversation])
        #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "conversation")
        #expect(frontText(chat).contains("CHAT-MSG-04") && !frontText(chat).contains("DETAILS"))
        // A site's name beside its navigation (a short label): still a pane, cut out.
        let rows3 = Rows()
        let header = group([text("SITE-NAME Example", rows3),
                            group((1...4).map { link("NAV-LINK \($0)", rows3) }, subrole: "AXLandmarkNavigation")])
        let thread = group([header, group((1...4).map { text(filler(String(format: "CHAT-MSG-%02d", $0), 150), rows3) }),
                            group([box("Message", rows3)])], id: "conversation")
        #expect(PageContext.threadScope(in: page([thread]), viewport: window)?.domID == "conversation")
        #expect(frontText(page([thread])).contains("CHAT-MSG-04") && !frontText(page([thread])).contains("NAV-LINK"))
    }

    // MARK: - C3: a box in a frame

    /// A comment widget in a frame of its own, below an article in the page: the widget (its comments and the box),
    /// never the article around it.
    @Test func aCommentWidgetInAFrameIsItsFrame() {
        let rows = Rows()
        let widget = PageNode(role: "AXWebArea", domID: "widget", children: [
            heading("WIDGET-COMMENTS 2 comments", rows),
            group([text(filler("WIDGET-COMMENT-1", 60), rows), text(filler("WIDGET-COMMENT-2", 60), rows)]),
            group([box("Add a comment", rows)]),
        ])
        let article = page([group([text(filler("ARTICLE-TEXT", 1500), rows)]), widget])
        #expect(PageContext.threadScope(in: article, viewport: window)?.domID == "widget")
        let sent = frontText(article)
        #expect(sent.contains("WIDGET-COMMENTS") && sent.contains("WIDGET-COMMENT-2") && sent.contains("★ [field: Add a comment]"))
        #expect(!sent.contains("ARTICLE-TEXT"))
        #expect(context(article).threadPane)
    }
}
