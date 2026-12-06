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

    /// Today's page layer is the whole visible page from its top: the banner, the navigation and the inbox's rows fill the
    /// 2000 characters before the open thread; `@agent` keeps it so.
    @Test func thePagesVisibleTextIsTheInboxBeforeTheThread() {
        let context = PageContext.make(page: mail(), url: "u", title: "t", selection: nil, viewport: window)
        #expect(context.visible?.contains("INBOX-ROW-01") == true && context.visible?.contains("NAV-LABEL") == true)
        #expect(context.visible?.contains("THREAD-BODY-08") == false)
        // `@agent`'s layers are as they were: the thread is the window in front's only.
        #expect(context.thread?.contains("THREAD-BODY-08") == true && !context.layers().joined().contains("THREAD-BODY-08"))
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
        // A dialog with a pane of its own beside the box (its own tabs) is still the dialog, never the page behind it.
        let tabbed = group([group([text("DIALOG-TAB Options", rows)], subrole: "AXTabPanel"), group([box("Note", rows)])],
                           subrole: "AXApplicationDialog", id: "dialog")
        let behind = page([group([text(filler("PAGE-BEHIND", 400), rows)], subrole: "AXLandmarkMain"), tabbed])
        #expect(PageContext.threadScope(in: behind, viewport: window)?.domID == "dialog")
        #expect(frontText(behind).contains("DIALOG-TAB") && !frontText(behind).contains("PAGE-BEHIND"))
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

    // MARK: - The whole page, as before

    /// The caret in a document editor (its text drawn, not told; the caret's box in a frame of its own): the whole page.
    @Test func aDocumentEditorIsTheWholePage() {
        let rows = Rows()
        let chrome = group([text("DOC-TITLE Untitled document", rows), text("File Edit View Insert Format Tools", rows),
                            button("Bold", rows), text(filler("DOC-RULER", 120), rows)], subrole: "AXLandmarkBanner")
        let inFrame = page([chrome, group([group([])]), PageNode(role: "AXWebArea", children: [group([box("Document content", rows)])])])
        #expect(frontText(inFrame) == wholePage(inFrame) && frontText(inFrame).contains("DOC-TITLE"))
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
        let kept = PageContext.nearBox(lines.joined(separator: "\n"), limit: 1000)
        #expect(kept.count <= 1000 && kept.hasPrefix("HEADER\nPOST\n★ [field: Reply]") && kept.contains("COMMENT 1 "))
        #expect(!kept.contains("COMMENT 50 "))
        // Short enough: all of it, as it was.
        #expect(PageContext.nearBox("a\nb", limit: 10) == "a\nb")
        // No box's line: the last lines.
        #expect(PageContext.nearBox((1...100).map { "line \($0)" }.joined(separator: "\n"), limit: 30).hasSuffix("line 100"))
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
    /// page's end): no thread, the whole visible page as before, never a level holding the navigation or the inbox.
    @Test func aBoxBesideThePanesIsTheWholePage() {
        let rows = Rows()
        let navigation = group((1...4).map { text("NAV-LABEL \($0)", rows) }, subrole: "AXLandmarkNavigation")
        let main = group([group([text(filler("INBOX-ROW-01", 600), rows)], role: "AXTable")], subrole: "AXLandmarkMain")
        let compose = group([text("COMPOSE New Message", rows), box("Message Body", rows)], subrole: "AXLandmarkRegion")
        let mailPage = page([group([navigation, main, group([compose])])])
        #expect(PageContext.threadScope(in: mailPage, viewport: window) == nil)
        #expect(frontText(mailPage) == wholePage(mailPage))
    }
}
