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

/// A link whose words are on the screen (a row of a list of other chats or folders).
private func link(_ words: String, _ rows: Rows) -> PageNode {
    let frame = rows.next()
    return PageNode(role: "AXLink", frame: frame, children: [PageNode(role: "AXStaticText", value: words, frame: frame)])
}

/// A list (`<ul>`, `role=list`): AXList, as Chrome tells it.
private func list(_ items: [PageNode], id: String? = nil) -> PageNode {
    group(items, subrole: "AXContentList", id: id, role: "AXList")
}

// MARK: - The pages

/// The pages the tests read, each built anew with its own rows on the screen, named so that the guards
/// (`PageScopeGuardTests`) run over every one of them with a message box.
private enum Pages {
    // MARK: The first tests'

    /// A mail compose window (a dialog) over the inbox and the navigation, no thread.
    static func composeOverInbox() -> PageNode {
        let rows = Rows()
        let inbox = group([group((1...10).map { text(filler(String(format: "INBOX-ROW-%02d", $0), 300), rows) }, role: "AXTable")],
                          subrole: "AXTabPanel")
        let compose = group([text("COMPOSE New Message", rows), box("To", rows, role: "AXTextField", focused: false),
                             box("Subject", rows, role: "AXTextField", focused: false), box("Message Body", rows),
                             button("Send", rows)], subrole: "AXApplicationDialog", id: "compose")
        return page([group([text("NAV-LABEL Inbox", rows)], subrole: "AXLandmarkNavigation"),
                     group([inbox], subrole: "AXLandmarkMain"), compose])
    }

    /// A dialog with a tab panel of its own beside the box, over a page.
    static func tabbedDialog() -> PageNode {
        let rows = Rows()
        let tabbed = group([group([text("DIALOG-TAB Options", rows)], subrole: "AXTabPanel"),
                            group([text("DIALOG-NOTE Your note", rows), box("Note", rows)])],
                           subrole: "AXApplicationDialog", id: "dialog")
        return page([group([text(filler("PAGE-BEHIND", 400), rows)], subrole: "AXLandmarkMain"), tabbed])
    }

    /// A forum's topic: six posts above a reply form with 300 characters of help; a banner, a navigation, related topics
    /// and a footer beside.
    static func forumWithHelp() -> PageNode {
        let rows = Rows()
        let posts = (1...6).map { group([text(String(format: "POST-%02d Author", $0), rows), text(filler(String(format: "POST-BODY-%02d", $0), 200), rows)]) }
        let form = group([text(filler("HELP-TEXT", 300), rows), box("Reply", rows), button("Post reply", rows)],
                         subrole: "AXLandmarkForm", id: "reply")
        let main = group([PageNode(role: "AXHeading", children: [text("FORUM-TOPIC How to tune the widget", rows)]),
                          group(posts, subrole: "AXContentList", role: "AXList"), form], subrole: "AXLandmarkMain", id: "main")
        return page([group([text("FORUM-SITE Example Forum", rows)], subrole: "AXLandmarkBanner"),
                     group((1...4).map { text("NAV-LABEL Category \($0)", rows) }, subrole: "AXLandmarkNavigation"),
                     main,
                     group((1...4).map { text("SIDEBAR-RELATED Topic \($0)", rows) }, subrole: "AXLandmarkComplementary"),
                     group([text("FOOTER-LINKS About Terms Privacy", rows)], subrole: "AXLandmarkContentInfo")])
    }

    /// An issue and its comments above the comment box, a short sidebar navigation beside them in one container.
    static func issueBesideSidebar() -> PageNode {
        let rows = Rows()
        let sidebar = group((1...3).map { text("SIDEBAR-NAV \($0)", rows) }, subrole: "AXLandmarkNavigation")
        let comments = group((1...4).map { text(filler(String(format: "COMMENT-%02d", $0), 150), rows) })
        let content = group([PageNode(role: "AXHeading", children: [text("ISSUE-TITLE Widget breaks", rows)]), comments,
                             group([text("Leave a comment", rows), box("Comment", rows)])], id: "content")
        return page([group([sidebar, content], id: "app")])
    }

    /// A chat's messages above its composer, a list of other conversations beside the pane (no landmark).
    static func chatBesideSidebar() -> PageNode {
        let rows = Rows()
        let sidebar = group([group((1...20).map { text(filler(String(format: "OTHER-CHAT-%02d", $0), 70), rows) }, role: "AXList")])
        let messages = group((1...10).map { text(filler(String(format: "CHAT-MSG-%02d", $0), 90), rows) }, subrole: "AXContentList", role: "AXList")
        let pane = group([text("CHAT-NAME project", rows), messages, group([box("Message project", rows)])], id: "pane")
        return page([group([sidebar, pane])])
    }

    /// A document editor whose box is in a frame of its own, the editor's menus and ruler in a banner beside it.
    static func editorInFrame() -> PageNode {
        let rows = Rows()
        let chrome = group([text("DOC-TITLE Untitled document", rows), text("File Edit View Insert Format Tools", rows),
                            button("Bold", rows), text(filler("DOC-RULER", 120), rows)], subrole: "AXLandmarkBanner")
        return page([chrome, group([group([])]), PageNode(role: "AXWebArea", children: [group([box("Document content", rows)])])])
    }

    /// A thread of 36 messages above the reply box, a sidebar beside.
    static func longThread() -> PageNode {
        let rows = Rows()
        let messages = group((1...36).map { text(filler(String(format: "LONG-MSG-%02d", $0), 140), rows) }, subrole: "AXContentList", role: "AXList")
        return page([group([messages, group([box("Reply", rows)])], id: "pane"),
                     group([text("SIDEBAR-RELATED", rows)], subrole: "AXLandmarkComplementary")])
    }

    /// An article in main above a region landmark holding its comments (a list) and the comment box; a banner beside.
    static func commentsRegion() -> PageNode {
        let rows = Rows()
        let comments = group((1...4).map { text(filler(String(format: "COMMENT-%02d", $0), 150), rows) }, subrole: "AXContentList", role: "AXList")
        let section = group([comments, group([box("Add a comment", rows)])], subrole: "AXLandmarkRegion", id: "comments")
        let main = group([text(filler("ARTICLE-TEXT", 500), rows), section], subrole: "AXLandmarkMain", id: "main")
        return page([group([text("SITE-BANNER", rows)], subrole: "AXLandmarkBanner"), main])
    }

    /// Posts in main above a reply form that is a region landmark with 300 characters of help; a banner beside.
    static func helpRegion() -> PageNode {
        let rows = Rows()
        let form = group([text(filler("HELP-TEXT", 300), rows), box("Reply", rows)], subrole: "AXLandmarkRegion", id: "form")
        return page([group([text("SITE-BANNER", rows)], subrole: "AXLandmarkBanner"),
                     group([group((1...4).map { text(filler(String(format: "POST-%02d", $0), 150), rows) }), form],
                           subrole: "AXLandmarkMain", id: "main")])
    }

    /// A message holding a table above the reply box, the inbox's table in a tab panel beside, in main.
    static func tableInAMessage() -> PageNode {
        let rows = Rows()
        let table = group([group([text(filler("MSG-TABLE-CELL", 120), rows)], role: "AXRow")], role: "AXTable")
        let thread = group([group([text(filler("MSG-01", 200), rows), table]), group([box("Reply", rows)])], id: "thread")
        let inbox = group([group([text(filler("INBOX-ROW-01", 3000), rows)], role: "AXTable")], subrole: "AXTabPanel")
        return page([group([inbox, thread], subrole: "AXLandmarkMain")])
    }

    /// A short inbox table (two rows) beside a thread of three messages, in main.
    static func shortTableBeside() -> PageNode {
        let rows = Rows()
        let inbox = group((1...2).map { group([text(filler("INBOX-ROW-0\($0)", 60), rows)], role: "AXRow") }, role: "AXTable")
        let thread = group([group((1...3).map { text(filler("MSG-0\($0)", 200), rows) }), group([box("Reply", rows)])], id: "thread")
        return page([group([inbox, group([thread], id: "thread-outer")], subrole: "AXLandmarkMain")])
    }

    /// A compose region (no dialog) beside the navigation and the inbox in main.
    static func composeRegionBesidePanes() -> PageNode {
        let rows = Rows()
        let navigation = group((1...4).map { text("NAV-LABEL \($0)", rows) }, subrole: "AXLandmarkNavigation")
        let main = group([group([text(filler("INBOX-ROW-01", 600), rows)], role: "AXTable")], subrole: "AXLandmarkMain")
        let compose = group([text("COMPOSE New Message", rows), box("Message Body", rows)], subrole: "AXLandmarkRegion")
        return page([group([navigation, main, group([compose], id: "compose")])])
    }

    /// A conversation in a region landmark (its messages and the box) beside a banner and a navigation.
    static func conversationRegion() -> PageNode {
        let rows = Rows()
        let messages = group((1...10).map { text(filler(String(format: "CHAT-MSG-%02d", $0), 200), rows) }, role: "AXList")
        let region = group([messages, group([box("Message", rows)])], subrole: "AXLandmarkRegion", id: "conversation")
        return page([group([text("SITE-BANNER", rows)], subrole: "AXLandmarkBanner"),
                     group((1...4).map { text("NAV-LABEL \($0)", rows) }, subrole: "AXLandmarkNavigation"), region])
    }

    /// The same region in the main landmark under a heading.
    static func conversationRegionInMain() -> PageNode {
        let rows = Rows()
        return page([group([text("SITE-BANNER", rows)], subrole: "AXLandmarkBanner"),
                     group((1...4).map { text("NAV-LABEL \($0)", rows) }, subrole: "AXLandmarkNavigation"),
                     group([heading("CHAT-NAME project", rows),
                            group([group((1...8).map { text(filler(String(format: "CHAT-MSG-%02d", $0), 200), rows) },
                                         role: "AXList"),
                                   group([box("Message", rows)])], subrole: "AXLandmarkRegion")],
                           subrole: "AXLandmarkMain", id: "main")])
    }

    /// The navigation listing 12 other chats.
    static func chatsNavigation(_ rows: Rows) -> PageNode {
        group((1...12).map { text(filler(String(format: "OTHER-CHAT-%02d", $0), 60), rows) }, subrole: "AXLandmarkNavigation")
    }

    /// A new chat (no messages yet) beside the navigation listing the other chats.
    static func newChatBesideNavigation() -> PageNode {
        let rows = Rows()
        let navigation = chatsNavigation(rows)
        return page([navigation, group([heading("CHAT-NAME New chat", rows), group([box("Ask anything", rows)])], id: "chat-pane")])
    }

    /// The same, the new chat's box scrolled out of view.
    static func newChatScrolledAway() -> PageNode {
        page([chatsNavigation(Rows()), group([group([PageNode(role: "AXTextArea", label: "Ask", focused: true, frame: offScreen)])])])
    }

    /// A list's table and a short thread (150 characters) in one group, no landmark anywhere.
    static func tableBeforeShortThread() -> PageNode {
        let rows = Rows()
        let inbox = table((1...15).map { filler(String(format: "INBOX-ROW-%02d", $0), 100) }, rows)
        let thread = group([text(filler("MSG-01", 150), rows), group([box("Reply", rows)])], id: "thread")
        return page([group([inbox, thread])])
    }

    /// The messages, the composer and a "Details" pane as siblings; a banner above.
    static func detailsBesideMessages() -> PageNode {
        let rows = Rows()
        let messages = group((1...6).map { text(filler(String(format: "CHAT-MSG-%02d", $0), 160), rows) }, role: "AXList")
        let details = group([text("DETAILS-PANE Members: Ann, Bo, Cy", rows), text(filler("DETAILS-FILES", 300), rows)],
                            subrole: "AXLandmarkComplementary")
        let conversation = group([messages, group([box("Message", rows)]), details], id: "conversation")
        return page([group([text("SITE-BANNER", rows)], subrole: "AXLandmarkBanner"), conversation])
    }

    /// An earlier message laid out in a table, one that is a sender's line and a table, the inbox's table beside.
    static func layoutTableMail() -> PageNode {
        let rows = Rows()
        let first = group([text("MSG-01 from Ann", rows),
                           group([text(filler("MSG-BODY-01", 80), rows), table(["LAYOUT-CELL-A venue 4,200", "LAYOUT-CELL-B hill"], rows),
                                  text("AFTER-TABLE by Friday", rows)])])
        let second = group([text("MSG-02 from Bo", rows), table([filler("TABLE-ONLY-BODY", 150), "SIGNOFF-02 Best"], rows)])
        let form = group([text("REPLY-FORM To: Ann", rows), box("Message Body", rows)], subrole: "AXLandmarkRegion")
        let thread = group([first, second, form], id: "thread")
        let inbox = group([table((1...20).map { filler(String(format: "INBOX-ROW-%02d", $0), 100) }, Rows())], subrole: "AXTabPanel")
        return page([group([inbox, group([heading("MAIL-SUBJECT Venues", rows), thread], id: "mail")],
                           subrole: "AXLandmarkMain")])
    }

    /// A short thread (about 210 characters) under its subject's heading, the inbox's table beside.
    static func shortThreadWithSubject() -> PageNode {
        let rows = Rows()
        let thread = group([group([text(filler("MSG-01", 210), rows)]),
                            group([text("REPLY-FORM To: Ann Example, Bo", rows), box("Message Body", rows)],
                                  subrole: "AXLandmarkRegion")], id: "thread")
        let mail = group([heading(filler("MAIL-SUBJECT", 70), rows), thread], id: "mail")
        return page([group([group([table((1...20).map { filler("INBOX-ROW-\($0)", 100) }, Rows())], subrole: "AXTabPanel"), mail],
                           subrole: "AXLandmarkMain")])
    }

    /// The box scrolled out of view above the comments (the post above it out of view too), a sidebar beside.
    static func boxAboveComments() -> PageNode {
        let rows = Rows()
        let comments = (1...12).map { text(filler(String(format: "COMMENT-%02d", $0), 250), rows) }
        return page([group([text("SIDEBAR-RELATED", rows)], subrole: "AXLandmarkComplementary"),
                     group([hidden(filler("POST", 400)), group([PageNode(role: "AXTextArea", label: "Reply", focused: true, frame: offScreen)]),
                            group(comments)], id: "thread")])
    }

    /// The box scrolled out of view below 12 messages, a sidebar beside.
    static func boxBelowMessages() -> PageNode {
        let rows = Rows()
        return page([group([group((1...12).map { text(filler(String(format: "MSG-%02d", $0), 250), rows) }),
                            group([PageNode(role: "AXTextArea", label: "Reply", focused: true, frame: offScreen)])], id: "thread"),
                     group([text("SIDEBAR-RELATED", rows)], subrole: "AXLandmarkComplementary")])
    }

    /// A post above the box, 12 comments after it, one of them reading as the box's line; a sidebar beside.
    static func fakedBoxLine() -> PageNode {
        let rows = Rows()
        let comments = (1...12).map { number in
            text(number == 11 ? "★ [field: Reply]   ← you are here" : filler(String(format: "COMMENT-%02d", number), 200), rows)
        }
        return page([group([text(filler("POST-TEXT", 300), rows), group([box("Reply", rows)]), group(comments)], id: "thread"),
                     group([text("SIDEBAR-RELATED", rows)], subrole: "AXLandmarkComplementary")])
    }

    // MARK: The second review's

    /// 12 other chats, each a link, in a list.
    static func chatLinks(_ rows: Rows) -> PageNode {
        list((1...12).map { group([link(filler(String(format: "OTHER-CHAT-%02d", $0), 60), rows)]) })
    }

    /// A new chat (its heading and the composer) beside a list of other chats' links, no landmark.
    static func newChatBesideListOfChats() -> PageNode {
        let rows = Rows()
        let chats = chatLinks(rows)
        return page([group([chats, group([heading("CHAT-NAME New chat", rows), group([box("Message", rows)])], id: "pane")])])
    }

    /// A bare composer beside a list of other chats' links.
    static func bareComposerBesideLinks() -> PageNode {
        let rows = Rows()
        let links = chatLinks(rows)
        return page([group([links, group([group([box("Ask anything", rows)])], id: "pane")])])
    }

    /// The same, the box scrolled out of view.
    static func bareComposerScrolledAway() -> PageNode {
        page([group([chatLinks(Rows()), group([group([PageNode(role: "AXTextArea", label: "Ask", focused: true, frame: offScreen)])])])])
    }

    /// A short mail (120 characters) beside plain groups of short link rows (a folder list, no landmark, no list role).
    static func shortMailBesideFolders() -> PageNode {
        let rows = Rows()
        let folders = group((1...8).map { group([link(String(format: "FOLDER-ROW-%02d Inbox", $0), rows)]) })
        let message = group([text("MSG-01 from Ann", rows), text(filler("MSG-BODY-01", 105), rows)])
        let form = group([text("REPLY-FORM To: Ann", rows), box("Message Body", rows)], subrole: "AXLandmarkRegion")
        return page([group([folders, group([message, form], id: "mail-pane")])])
    }

    /// A chat whose messages are a list of six short ones (300 characters in all) right before the composer.
    static func shortMessagesInList() -> PageNode {
        let rows = Rows()
        let messages = list((1...6).map { group([text(filler(String(format: "CHAT-MSG-%02d", $0), 50), rows)]) })
        return page([group([messages, group([box("Message", rows)])], id: "pane")])
    }

    /// The same, its composer deep in wrappers with a toolbar's button and a hint after the box.
    static func shortMessagesDeepComposer() -> PageNode {
        let rows = Rows()
        return page([group([list((1...6).map { group([text(filler(String(format: "CHAT-MSG-%02d", $0), 50), rows)]) }),
                            group([group([button("Bold", rows), group([group([box("Message", rows)])])]),
                                   text("Enter to send", rows), button("Send", rows)])], id: "pane")])
    }

    /// The same, an author's button and a time's link in each message.
    static func shortMessagesWithAuthors() -> PageNode {
        let rows = Rows()
        let authored = list((1...6).map {
            group([button("Ann Example", rows), link("10:4\($0)", rows), text(filler(String(format: "CHAT-MSG-%02d", $0), 40), rows)])
        })
        return page([group([authored, group([box("Message", rows)])], id: "pane")])
    }

    /// The chat of short messages beside a list of `count` other chats of `length` characters each (plain text).
    static func shortMessagesBesideChats(_ count: Int, _ length: Int) -> PageNode {
        let rows = Rows()
        let chats = list((1...count).map { group([text(filler(String(format: "OTHER-%02d", $0), length), rows)]) })
        let messages = list((1...6).map { group([text(filler(String(format: "CHAT-MSG-%02d", $0), 50), rows)]) })
        return page([group([chats, group([messages, group([box("Message", rows)])], id: "pane")])])
    }

    /// A forum's reply form with short help text (under 200) below its posts' list; a navigation beside.
    static func forumWithShortHelp() -> PageNode {
        let rows = Rows()
        let posts = list((1...4).map { group([text(filler(String(format: "POST-%02d", $0), 150), rows)]) })
        let form = group([text(filler("HELP-TEXT", 100), rows), box("Reply", rows), button("Post reply", rows)],
                         subrole: "AXLandmarkForm")
        return page([group([text("NAV-LABEL Home", rows)], subrole: "AXLandmarkNavigation"),
                     group([heading("FORUM-TOPIC Widgets", rows), posts, form], subrole: "AXLandmarkMain", id: "main")])
    }

    /// An earlier mail that is mostly a table of short rows (a receipt) above a reply, the inbox's table beside.
    static func receiptMail() -> PageNode {
        let rows = Rows()
        let receipt = group([text("MSG-01 from Shop", rows), table((1...6).map { "RECEIPT-ROW-0\($0) item 4.00" }, rows)])
        let reply = group([text("MSG-02 from Ann", rows), text(filler("MSG-BODY-02", 60), rows)])
        let form = group([text("REPLY-FORM To: Shop", rows), box("Message Body", rows)], subrole: "AXLandmarkRegion")
        let mail = group([heading("MAIL-SUBJECT Your order", rows), group([receipt, reply, form], id: "thread")], id: "mail")
        let inbox = group([table((1...20).map { filler(String(format: "INBOX-ROW-%02d", $0), 100) }, Rows())], subrole: "AXTabPanel")
        return page([group([inbox, mail], subrole: "AXLandmarkMain")])
    }

    /// A post above the box and a list of comments after it; a sidebar beside.
    static func postWithCommentsAfter() -> PageNode {
        let rows = Rows()
        let comments = list((1...6).map { group([text(filler(String(format: "COMMENT-%02d", $0), 60), rows)]) })
        return page([group([text("SIDEBAR-RELATED", rows)], subrole: "AXLandmarkComplementary"),
                     group([text(filler("POST-TEXT", 300), rows), group([box("Reply", rows)]), comments], id: "thread")])
    }

    /// A composer in a drawer after the main landmark (a portal), the posts and a "Related" sidebar in main.
    static func drawerBesideMain() -> PageNode {
        let rows = Rows()
        let main = group([group((1...6).map { text(filler(String(format: "POST-%02d", $0), 250), rows) }),
                          group([text("RELATED Other topics", rows)], subrole: "AXLandmarkComplementary")],
                         subrole: "AXLandmarkMain")
        let drawer = group([group([box("Reply", rows)])], id: "drawer")
        return page([group([text("SITE-BANNER Example", rows)], subrole: "AXLandmarkBanner"),
                     group([text("NAV-LABEL Home", rows)], subrole: "AXLandmarkNavigation"), main, drawer])
    }

    /// A drawer holding a thread of its own (300 characters) beside main.
    static func drawerWithItsOwnChat() -> PageNode {
        let rows = Rows()
        let chatDrawer = group([group((1...3).map { text(filler(String(format: "DRAWER-MSG-%02d", $0), 100), rows) }),
                                group([box("Reply", rows)])], id: "drawer")
        return page([group([text("NAV-LABEL Home", rows)], subrole: "AXLandmarkNavigation"),
                     group([text(filler("POST-01", 1500), rows)], subrole: "AXLandmarkMain"), chatDrawer])
    }

    /// An earlier HTML mail holding a header, a navigation and a footer of its own; the inbox's table beside.
    static func newsletterMail() -> PageNode {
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
        return page([group([inbox, mail], subrole: "AXLandmarkMain")])
    }

    /// Messages, the composer and a details pane that only wraps a landmark; a banner above.
    static func detailsWrapperBesideMessages() -> PageNode {
        let rows = Rows()
        let details = group([group([group([text("DETAILS-PANE Members", rows), text(filler("DETAILS-FILES", 200), rows)],
                                          subrole: "AXLandmarkComplementary")])])
        let messages = group((1...4).map { text(filler(String(format: "CHAT-MSG-%02d", $0), 150), rows) })
        let conversation = group([messages, group([box("Message", rows)]), details], id: "conversation")
        return page([group([text("SITE-BANNER", rows)], subrole: "AXLandmarkBanner"), conversation])
    }

    /// A conversation under a header of a site's name and its navigation.
    static func siteHeaderInConversation() -> PageNode {
        let rows = Rows()
        let header = group([text("SITE-NAME Example", rows),
                            group((1...4).map { link("NAV-LINK \($0)", rows) }, subrole: "AXLandmarkNavigation")])
        return page([group([header, group((1...4).map { text(filler(String(format: "CHAT-MSG-%02d", $0), 150), rows) }),
                            group([box("Message", rows)])], id: "conversation")])
    }

    /// A comment widget in a frame of its own (two short comments), below an article in the page.
    static func commentWidgetInFrame() -> PageNode {
        let rows = Rows()
        let widget = PageNode(role: "AXWebArea", domID: "widget", children: [
            heading("WIDGET-COMMENTS 2 comments", rows),
            group([text(filler("WIDGET-COMMENT-1", 60), rows), text(filler("WIDGET-COMMENT-2", 60), rows)]),
            group([box("Add a comment", rows)]),
        ])
        return page([group([text(filler("ARTICLE-TEXT", 1500), rows)]), widget])
    }

    // MARK: The third review's

    /// A bar of 8 buttons of `role` (a toolbar, a plain group, a list of buttons).
    static func bar(_ role: String, _ rows: Rows) -> PageNode {
        group(["Bold", "Italic", "Strike", "Link", "Code", "Quote", "Bulleted list", "Numbered list"].map { button($0, rows) },
              role: role)
    }

    /// [messages (800 characters), composer[a bar of buttons, box]].
    static func barBeforeTheBox(_ role: String) -> PageNode {
        let rows = Rows()
        let messages = list((1...5).map { group([text(filler(String(format: "CHAT-MSG-%02d", $0), 160), rows)]) })
        return page([group([messages, group([bar(role, rows), box("Message", rows)])], id: "chat")])
    }

    /// A composer with a bar of buttons in a drawer after main (six posts); a banner and a navigation beside.
    static func drawerWithBar(_ role: String) -> PageNode {
        let rows = Rows()
        let main = group([group((1...6).map { text(filler(String(format: "POST-%02d", $0), 250), rows) })], subrole: "AXLandmarkMain")
        let drawer = group([group([bar(role, rows), box("Reply", rows)])], id: "drawer")
        return page([group([text("SITE-BANNER Example", rows)], subrole: "AXLandmarkBanner"),
                     group([text("NAV-LABEL Home", rows)], subrole: "AXLandmarkNavigation"), main, drawer])
    }

    /// A compose dialog whose box has a bar of buttons above it, over a page.
    static func dialogWithBar(_ role: String) -> PageNode {
        let rows = Rows()
        let dialog = group([heading("COMPOSE New message", rows), box("To", rows, role: "AXTextField", focused: false),
                            group([bar(role, rows), box("Message Body", rows)])],
                           subrole: "AXApplicationDialog", id: "dialog")
        return page([group([text(filler("PAGE-BEHIND", 400), rows)], subrole: "AXLandmarkMain"), dialog])
    }

    /// chat[a list of six messages of `length` characters, composer[`line`, box]], no form landmark.
    static func lineBeforeTheBox(_ line: String, _ length: Int) -> PageNode {
        let rows = Rows()
        let messages = list((1...6).map { group([text(filler(String(format: "CHAT-MSG-%02d", $0), length), rows)]) })
        return page([group([messages, group([text(line, rows), box("Message", rows)])], id: "chat")])
    }

    /// A sidebar: a list of 12 links to other chats.
    static func sidebarOfChats(_ rows: Rows) -> PageNode {
        list((1...12).map { group([link(String(format: "OTHER-CHAT-%02d Earlier chat", $0), rows)]) })
    }

    /// A list of three messages of `length` characters.
    static func threeMessages(_ length: Int, _ rows: Rows) -> PageNode {
        list((1...3).map { group([text(filler(String(format: "CHAT-MSG-%02d", $0), length), rows)]) })
    }

    /// The sidebar beside chat[three messages, composer[`line`, box]].
    static func lineBesideSidebarAround(_ line: String, _ length: Int) -> PageNode {
        let rows = Rows()
        return page([group([sidebarOfChats(rows),
                            group([threeMessages(length, rows), group([text(line, rows), box("Message", rows)])], id: "chat")])])
    }

    /// chat[the sidebar, three messages (300 characters), composer[`line`, box]].
    static func lineBesideSidebarWithin(_ line: String) -> PageNode {
        let rows = Rows()
        return page([group([sidebarOfChats(rows), threeMessages(100, rows), group([text(line, rows), box("Message", rows)])],
                           id: "chat")])
    }

    /// A short list of plain items (150 characters) beside a new chat's pane (its heading and its box).
    static func shortListBesidePane() -> PageNode {
        let rows = Rows()
        let chats = list((1...5).map { group([text(filler(String(format: "OTHER-CHAT-%02d", $0), 30), rows)]) })
        return page([group([chats, group([heading("CHAT-NAME New chat", rows), group([box("Message", rows)])], id: "pane")])])
    }

    /// A new chat, then a sidebar of links after it in reading order.
    static func newChatBeforeSidebar() -> PageNode {
        let rows = Rows()
        let chats = sidebarOfChats(rows)
        return page([group([group([heading("CHAT-NAME New chat", rows), group([box("Ask anything", rows)])], id: "pane"), chats])])
    }

    /// A short mail, then folder links after it in reading order.
    static func shortMailBeforeFolders() -> PageNode {
        let rows = Rows()
        let folders = group((1...8).map { group([link(String(format: "FOLDER-ROW-%02d Inbox", $0), rows)]) })
        let message = group([text("MSG-01 from Ann", rows), text(filler("MSG-BODY-01", 105), rows)])
        let form = group([text("REPLY-FORM To: Ann", rows), box("Message Body", rows)], subrole: "AXLandmarkRegion")
        return page([group([group([message, form], id: "mail-pane"), folders])])
    }

    /// A region landmark holding the mail list (rows of a link and a time) and the open mail (`count` messages), a
    /// navigation beside.
    static func mailListInRegion(_ count: Int) -> PageNode {
        let rows = Rows()
        let inbox = list((1...12).map {
            group([link(String(format: "INBOX-ROW-%02d Ann Example: Lunch on Friday?", $0), rows), text("10:4\($0 % 10)", rows)])
        })
        let messages = (1...count).map { group([text("MSG-0\($0) from Ann", rows), text(filler("MSG-BODY-0\($0)", 120), rows)]) }
        let mail = group([heading("MAIL-SUBJECT Lunch", rows)] + messages + [group([text("To: Ann", rows), box("Message Body", rows)])],
                         id: "mail")
        return page([group([text("NAV-LABEL Inbox", rows)], subrole: "AXLandmarkNavigation"),
                     group([inbox, mail], subrole: "AXLandmarkRegion")])
    }

    /// A composer drawer after main, main holding six posts and the inbox's table in a wrapper with a label.
    static func tableNestedInMain() -> PageNode {
        let rows = Rows()
        let inbox = group([text("MAIL-TOOLBAR 1–50 of 900", rows), table((1...10).map { filler(String(format: "INBOX-ROW-%02d", $0), 100) }, rows)])
        let posts = group((1...6).map { text(filler(String(format: "POST-%02d", $0), 250), rows) })
        return page([group([text("NAV-LABEL Home", rows)], subrole: "AXLandmarkNavigation"),
                     group([group([inbox]), posts], subrole: "AXLandmarkMain"), group([group([box("Reply", rows)])], id: "drawer")])
    }

    /// A post (`length` characters) and its comment form straight in the page, a banner, a navigation and a footer beside.
    static func postStraightInPage(_ length: Int) -> PageNode {
        let rows = Rows()
        let form = group([text("COMMENT-FORM Add a comment", rows), box("Comment", rows)], subrole: "AXLandmarkForm", id: "form")
        return page([group([text("SITE-BANNER Example Blog", rows)], subrole: "AXLandmarkBanner"),
                     group([link("NAV-LINK Home", rows), link("NAV-LINK Archive", rows)], subrole: "AXLandmarkNavigation"),
                     heading("POST-TITLE Choosing a venue", rows), text(filler("POST-BODY", length), rows), form,
                     group([text("FOOTER-LINKS About", rows)], subrole: "AXLandmarkContentInfo")])
    }

    /// Three messages (450 characters) and the reply form, a thread in a dialog.
    static func dialogThread(_ rows: Rows) -> PageNode {
        group((1...3).map { text(filler(String(format: "DIALOG-MSG-%02d", $0), 150), rows) }
              + [group([text("REPLY-FORM To: Ann", rows), box("Message Body", rows)], subrole: "AXLandmarkRegion")])
    }

    /// The page behind a dialog: its main landmark.
    static func behindDialog() -> PageNode { group([text(filler("PAGE-BEHIND", 300), Rows())], subrole: "AXLandmarkMain") }

    /// A dialog holding the original it quotes (500 characters) beside the thread.
    static func dialogQuoting() -> PageNode {
        let rows = Rows()
        let dialog = group([text(filler("QUOTED-ORIGINAL", 500), rows), dialogThread(rows)], subrole: "AXApplicationDialog", id: "dialog")
        return page([behindDialog(), dialog])
    }

    /// A dialog with its title, a complementary pane beside the thread below it.
    static func dialogWithPane() -> PageNode {
        let rows = Rows()
        let dialog = group([heading("DIALOG-TITLE Reply to all", rows),
                            group([group([text(filler("DIALOG-SIDE people", 250), rows)], subrole: "AXLandmarkComplementary"),
                                   dialogThread(rows)])],
                           subrole: "AXApplicationDialog", id: "dialog")
        return page([behindDialog(), dialog])
    }

    /// A share dialog: its title, a list of 12 people's links beside a short message's box.
    static func dialogWithLinks() -> PageNode {
        let rows = Rows()
        let dialog = group([heading("DIALOG-TITLE Share", rows),
                            group([list((1...12).map { group([link(String(format: "PEOPLE-LINK-%02d Ann", $0), rows)]) }),
                                   group([text("Add a message", rows), box("Message", rows)])])],
                           subrole: "AXApplicationDialog", id: "dialog")
        return page([behindDialog(), dialog])
    }

    /// The main landmark holding six posts.
    static func mainOfPosts(_ rows: Rows) -> PageNode {
        group([group((1...6).map { text(filler(String(format: "POST-%02d", $0), 250), rows) })], subrole: "AXLandmarkMain")
    }

    /// A support chat widget (its heading, a new chat's box) after main, no frame; a navigation beside.
    static func widgetBesideMain() -> PageNode {
        let rows = Rows()
        let widget = group([heading("SUPPORT-CHAT Chat with us", rows), group([box("Type your message", rows)])], id: "widget")
        return page([group([text("NAV-LABEL Home", rows)], subrole: "AXLandmarkNavigation"), mainOfPosts(rows), widget])
    }

    /// A bare composer before main in reading order; a navigation beside.
    static func composerBeforeMain() -> PageNode {
        let rows = Rows()
        return page([group([group([box("Reply", rows)])], id: "drawer"),
                     group([text("NAV-LABEL Home", rows)], subrole: "AXLandmarkNavigation"), mainOfPosts(rows)])
    }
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

    /// A mail compose window with no thread (a dialog over the inbox): the dialog, never the page behind it; its fields,
    /// never its buttons' labels (F7).
    @Test func aComposeDialogIsItself() {
        let sent = frontText(Pages.composeOverInbox())
        #expect(sent.contains("COMPOSE New Message") && sent.contains("[field: To]") && !sent.contains("[button: Send]"))
        #expect(!sent.contains("INBOX-ROW") && !sent.contains("NAV-LABEL"))
        // A dialog with a pane of its own beside the box (its own tabs) is still the dialog, never the page behind it; the
        // pane not holding the box is left out of it, as any pane is.
        let behind = Pages.tabbedDialog()
        #expect(PageContext.threadScope(in: behind, viewport: window)?.domID == "dialog")
        #expect(frontText(behind).contains("DIALOG-NOTE") && !frontText(behind).contains("PAGE-BEHIND"))
        #expect(!frontText(behind).contains("DIALOG-TAB"))
    }

    // MARK: - A forum, a sidebar, a chat

    /// A forum's topic: its posts above a reply form that has 300 characters of help text of its own. The form's text
    /// doesn't make the form the thread: the posts above it go too; the site's banner, navigation, related topics and
    /// footer don't.
    @Test func aForumReplyTakesThePostsNotOnlyItsFormsHelp() {
        let sent = frontText(Pages.forumWithHelp())
        for part in ["FORUM-TOPIC", "POST-01 Author", "POST-BODY-06", "HELP-TEXT", "★ [field: Reply]"] { #expect(sent.contains(part), "\(part)") }
        for part in ["FORUM-SITE", "NAV-LABEL", "SIDEBAR-RELATED", "FOOTER-LINKS"] { #expect(!sent.contains(part), "\(part)") }
    }

    /// A page with a sidebar navigation beside its content in one container: the content (the issue and its comments
    /// above the comment box), never the sidebar, even a short one that adds little text.
    @Test func aSidebarNavigationBesideTheContentStaysOut() {
        let sent = frontText(Pages.issueBesideSidebar())
        #expect(sent.contains("ISSUE-TITLE") && sent.contains("COMMENT-04") && sent.contains("★ [field: Comment]"))
        #expect(!sent.contains("SIDEBAR-NAV"))
    }

    /// A chat-like web app: the messages above the composer go, never the sidebar's list of other conversations beside
    /// that pane (no landmark: it multiplies the text).
    @Test func aChatWebAppTakesThePaneNotTheSidebar() {
        let sent = frontText(Pages.chatBesideSidebar())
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
        let inFrame = Pages.editorInFrame()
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
        let pane = Pages.longThread()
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

    /// The thread's own section a region landmark holding its comments (a list) and the box: more than the box's form,
    /// so its text counts (the third review's A2): the region is the thread; the article above it adds more than a
    /// quarter, so it stays out, as it would with no region.
    @Test func aRegionHoldingTheCommentsAndTheBox() {
        let article = Pages.commentsRegion()
        #expect(PageContext.threadScope(in: article, viewport: window)?.domID == "comments")
        let sent = frontText(article)
        #expect(sent.contains("COMMENT-01") && sent.contains("COMMENT-04") && !sent.contains("ARTICLE-TEXT") && !sent.contains("SITE-BANNER"))
        // A region holding no list beside the box (a reply form with its help): the box's own form, its text no thread.
        let topic = Pages.helpRegion()
        #expect(PageContext.threadScope(in: topic, viewport: window)?.domID == "main")
        #expect(frontText(topic).contains("POST-01") && frontText(topic).contains("HELP-TEXT"))
    }

    /// A table inside a message (an email's) is the thread's own: it ends nothing.
    @Test func aTableInAMessageIsTheThreads() {
        let mailPage = Pages.tableInAMessage()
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
        let mailPage = Pages.shortTableBeside()
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "thread-outer")
        #expect(frontText(mailPage).contains("MSG-03") && !frontText(mailPage).contains("INBOX-ROW"))
    }

    /// A box beside the page's panes with no thread before it (a compose window that is no dialog, a region at the
    /// page's end): its own pane, never the navigation or the inbox beside it, never the whole page.
    @Test func aBoxBesideThePanesIsItsOwnPane() {
        let mailPage = Pages.composeRegionBesidePanes()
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
        let beside = Pages.conversationRegion()
        #expect(PageContext.threadScope(in: beside, viewport: window)?.domID == "conversation")
        let sent = frontText(beside)
        #expect(sent.contains("CHAT-MSG-10") && sent.contains("★ [field: Message]"))
        #expect(!sent.contains("NAV-LABEL") && !sent.contains("SITE-BANNER"))
        let inMain = Pages.conversationRegionInMain()
        #expect(PageContext.threadScope(in: inMain, viewport: window)?.domID == "main")
        let sent2 = frontText(inMain)
        #expect(sent2.contains("CHAT-NAME") && sent2.contains("CHAT-MSG-08") && !sent2.contains("NAV-LABEL"))
    }

    /// A new chat (no messages yet) beside the navigation listing the other chats: its pane (its heading and the
    /// composer), never the navigation.
    @Test func aNewChatTakesItsPane() {
        let chat = Pages.newChatBesideNavigation()
        #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "chat-pane")
        let sent = frontText(chat)
        #expect(sent.contains("CHAT-NAME New chat") && sent.contains("★ [field: Ask anything]") && !sent.contains("OTHER-CHAT"))
        // Its pane showing nothing (the box scrolled away): nothing of the page, never the navigation in its place.
        let read = context(Pages.newChatScrolledAway())
        #expect(read.thread == nil && read.visible == nil && !read.layers().joined().contains("OTHER-CHAT"))
        #expect(FrontContext(app: "Google Chrome", source: .page(read)).isEmpty)
    }

    /// A list's table and a short thread in one group, no landmark anywhere: the table is never the thread's.
    @Test func aTableBeforeAShortThreadStaysOut() {
        let mailPage = Pages.tableBeforeShortThread()
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "thread")
        let sent = frontText(mailPage)
        #expect(sent.contains("MSG-01") && sent.contains("★ [field: Reply]") && !sent.contains("INBOX-ROW"))
    }

    /// A pane at the messages' own level (siblings: the messages, the composer, a "Details" sidebar): the messages and
    /// the composer go, the details pane doesn't, nor anything above.
    @Test func aPaneBesideTheMessagesIsCutOut() {
        let chat = Pages.detailsBesideMessages()
        #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "conversation")
        let sent = frontText(chat)
        #expect(sent.contains("CHAT-MSG-01") && sent.contains("CHAT-MSG-06") && sent.contains("★ [field: Message]"))
        #expect(!sent.contains("DETAILS") && !sent.contains("SITE-BANNER"))
    }

    /// An earlier message laid out in a table (an HTML mail), and one that is only a sender's line and a table: the
    /// thread's own, kept; the inbox's table beside it isn't.
    @Test func aLayoutTableInAnEarlierMessageIsKept() {
        let mailPage = Pages.layoutTableMail()
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "mail")
        let sent = frontText(mailPage)
        for part in ["MAIL-SUBJECT", "LAYOUT-CELL-A", "LAYOUT-CELL-B", "AFTER-TABLE", "TABLE-ONLY-BODY", "SIGNOFF-02", "★"] {
            #expect(sent.contains(part), "\(part)")
        }
        #expect(!sent.contains("INBOX-ROW"))
    }

    /// A short thread (about 210 characters) keeps its subject's heading, which adds more than a quarter to it.
    @Test func aShortThreadKeepsItsSubject() {
        let mailPage = Pages.shortThreadWithSubject()
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "mail")
        #expect(frontText(mailPage).contains("MAIL-SUBJECT") && !frontText(mailPage).contains("INBOX-ROW"))
    }

    // MARK: - Where the box is

    /// The box scrolled out of view above the comments (the page scrolled down to read them): the comments nearest it
    /// go, the first ones, not the last; with the box out of view below the messages, the latest ones.
    @Test func aBoxOutOfViewKeepsWhatIsNearestIt() {
        let above = Pages.boxAboveComments()
        #expect(PageContext.threadScope(in: above, viewport: window)?.domID == "thread")
        let sent = frontText(above)
        #expect(sent.contains("COMMENT-01") && !sent.contains("COMMENT-12") && !sent.contains("SIDEBAR-RELATED"))
        let latest = frontText(Pages.boxBelowMessages())
        #expect(latest.contains("MSG-12") && !latest.contains("MSG-01") && !latest.contains("SIDEBAR-RELATED"))
    }

    /// Page text that looks like the box's line ("★ … ← you are here" in a comment) doesn't move what is kept: the
    /// box is where the tree has it.
    @Test func aFakedBoxLineInThePageMovesNothing() {
        let sent = frontText(Pages.fakedBoxLine())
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
        let layers = context(Pages.newChatBesideNavigation()).layers().joined(separator: "\n")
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

/// The second review of the page scope (0.7.7): an empty scope never falls back to the window (P1), a list of other
/// chats or folders beside a short thread is a pane (P2), a box outside the main landmark takes main's posts (C1), a
/// landmark inside a message is the message's (C4), a box in a frame takes its frame (C3).
struct PageScopeSecondReviewTests {
    // MARK: - P1: an empty scope is nothing, and says it was scoped

    /// The caret in a new chat's box scrolled out of view: the read says it was scoped (a message box's), and holds
    /// nothing, so nothing goes, never the window in its place; a page read with no message box isn't scoped.
    @Test func aScopedReadThatShowsNothingSaysItWasScoped() {
        let read = context(Pages.newChatScrolledAway())
        #expect(read.scoped && read.thread == nil && read.visible == nil)
        #expect(FrontContext(app: "Safari", source: .page(read)).isEmpty)
        // A message box that shows its thread: scoped too.
        #expect(context(mail()).scoped && context(mail()).thread != nil)
        // No message box (the focus out of the page, a one-line field, a search box): not scoped, the visible page.
        #expect(!context(mail(focused: false)).scoped)
        let rows = Rows()
        let line = page([group([text(filler("POST", 300), rows), box("Comment", rows, role: "AXTextField")])])
        #expect(!context(line).scoped && context(line).visible != nil)
    }

    // MARK: - P2: a list beside a short thread is a pane

    /// (1) A new chat beside an AXList of other chats, each a link (no landmark): its pane (its heading and the
    /// composer), never the chats' titles. (A list of plain text holding 200 characters or more is a thread's messages,
    /// the third review's R2: other chats are told by their links.)
    @Test func aNewChatBesideAListOfChatsTakesItsPane() {
        let chat = Pages.newChatBesideListOfChats()
        #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "pane")
        let sent = frontText(chat)
        #expect(sent.contains("CHAT-NAME New chat") && sent.contains("★ [field: Message]") && !sent.contains("OTHER-CHAT"))
        #expect(context(chat).threadPane)
        // Nothing in its pane but the box, the chats a list of links: still its pane, never the links.
        let bare = Pages.bareComposerBesideLinks()
        #expect(PageContext.threadScope(in: bare, viewport: window)?.domID == "pane")
        #expect(!frontText(bare).contains("OTHER-CHAT"))
        // Its box scrolled out of view: nothing at all (P1), never the links.
        let away = Pages.bareComposerScrolledAway()
        #expect(context(away).scoped && FrontContext(app: "Google Chrome", source: .page(context(away))).isEmpty)
    }

    /// (2) A short mail (120 characters) beside plain groups of short link rows (a folder list, no landmark, no list
    /// role): the mail's pane, never the rows.
    @Test func aShortMailBesideRowsOfLinksTakesItsPane() {
        let mailPage = Pages.shortMailBesideFolders()
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "mail-pane")
        let sent = frontText(mailPage)
        #expect(sent.contains("MSG-BODY-01") && sent.contains("REPLY-FORM") && sent.contains("★ [field: Message Body]"))
        #expect(!sent.contains("FOLDER-ROW"))
    }

    /// (3) A chat whose messages are a list of short ones (each under 100 characters, 300 in all) right before the
    /// composer: the messages and the composer, the thread.
    @Test func aChatOfShortMessagesInAListKeepsThem() {
        let chat = Pages.shortMessagesInList()
        #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "pane")
        let sent = frontText(chat)
        for part in (1...6).map({ String(format: "CHAT-MSG-%02d", $0) }) + ["★ [field: Message]"] { #expect(sent.contains(part), "\(part)") }
        #expect(!context(chat).threadPane)
        // Its composer deep in wrappers, with a toolbar's buttons and a hint after the box: the same.
        let deep = Pages.shortMessagesDeepComposer()
        #expect(PageContext.threadScope(in: deep, viewport: window)?.domID == "pane")
        #expect(frontText(deep).contains("CHAT-MSG-01") && frontText(deep).contains("CHAT-MSG-06"))
        // Messages with an author's button and a time's link in each: still the chat's messages.
        let slackLike = Pages.shortMessagesWithAuthors()
        #expect(PageContext.threadScope(in: slackLike, viewport: window)?.domID == "pane")
        #expect(frontText(slackLike).contains("CHAT-MSG-01") && frontText(slackLike).contains("CHAT-MSG-06"))
    }

    /// (4) The chat of short messages beside a list of other chats: the messages, never the other chats, even a few
    /// short ones that add no more than a quarter to the thread.
    @Test func aChatOfShortMessagesBesideAListOfChatsKeepsOnlyTheMessages() {
        for (count, length) in [(12, 60), (5, 15)] {
            let chat = Pages.shortMessagesBesideChats(count, length)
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
        let forum = Pages.forumWithShortHelp()
        #expect(PageContext.threadScope(in: forum, viewport: window)?.domID == "main")
        let sent = frontText(forum)
        #expect(sent.contains("POST-01") && sent.contains("POST-04") && sent.contains("HELP-TEXT") && !sent.contains("NAV-LABEL"))
    }

    /// An earlier mail that is mostly a table of short rows (a receipt) above a bare reply form: the thread's own
    /// message, kept with the rest of the thread; and a list of comments after the box is the thread's.
    @Test func aReceiptInAThreadAndCommentsAfterTheBoxAreTheThreads() {
        let mailPage = Pages.receiptMail()
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "mail")
        let sent = frontText(mailPage)
        #expect(sent.contains("RECEIPT-ROW-01") && sent.contains("RECEIPT-ROW-06") && sent.contains("MSG-BODY-02"))
        #expect(!sent.contains("INBOX-ROW"))
        let post = Pages.postWithCommentsAfter()
        #expect(PageContext.threadScope(in: post, viewport: window)?.domID == "thread")
        #expect(frontText(post).contains("POST-TEXT") && frontText(post).contains("COMMENT-06") && !frontText(post).contains("SIDEBAR"))
    }

    // MARK: - C1: a box outside the main landmark

    /// A composer in a drawer beside the main landmark (a portal), the posts in main: main's posts and the composer, its
    /// thread; never the banner, the navigation or main's own sidebar ("Related").
    @Test func aDrawerBesideMainTakesMainsPosts() {
        let forum = Pages.drawerBesideMain()
        #expect(PageContext.threadScope(in: forum, viewport: window)?.domID == "drawer")
        let read = context(forum)
        #expect(read.scoped && !read.threadPane)
        let sent = frontText(forum)
        for part in ["POST-01", "POST-06", "★ [field: Reply]"] { #expect(sent.contains(part), "\(part)") }
        for part in ["SITE-BANNER", "NAV-LABEL", "RELATED"] { #expect(!sent.contains(part), "\(part)") }
        #expect(sent.hasSuffix("★ [field: Reply]   ← you are here"))
        // A drawer holding a thread of its own (200 characters or more): the drawer, not main.
        let withChat = Pages.drawerWithItsOwnChat()
        #expect(PageContext.threadScope(in: withChat, viewport: window)?.domID == "drawer")
        #expect(frontText(withChat).contains("DRAWER-MSG-03") && !frontText(withChat).contains("POST-01"))
    }

    // MARK: - C4: a landmark inside a message

    /// An earlier HTML mail holding a header, a navigation and a footer of its own: the message's text, kept whole, and
    /// it ends nothing (the subject above the thread still goes); a pane beside the thread that only wraps a landmark
    /// is still cut.
    @Test func aLandmarkInsideAMessageIsTheMessages() {
        let mailPage = Pages.newsletterMail()
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "mail")
        let sent = frontText(mailPage)
        for part in ["MAIL-SUBJECT", "NEWSLETTER-HEADER", "MSG-BODY-01", "NEWSLETTER-NAV", "NEWSLETTER-FOOTER", "MSG-BODY-02", "★"] {
            #expect(sent.contains(part), "\(part)")
        }
        #expect(!sent.contains("INBOX-ROW"))
        // A pane by the test (a landmark that is a wrapper's only content beside the messages): cut out.
        let chat = Pages.detailsWrapperBesideMessages()
        #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "conversation")
        #expect(frontText(chat).contains("CHAT-MSG-04") && !frontText(chat).contains("DETAILS"))
        // A site's name beside its navigation (a short label): still a pane, its navigation cut out, its own label kept
        // (as a dialog's title beside the dialog's sidebar).
        let thread = Pages.siteHeaderInConversation()
        #expect(PageContext.threadScope(in: thread, viewport: window)?.domID == "conversation")
        #expect(frontText(thread).contains("CHAT-MSG-04") && !frontText(thread).contains("NAV-LINK"))
        #expect(frontText(thread).contains("SITE-NAME"))
    }

    // MARK: - C3: a box in a frame

    /// A comment widget in a frame of its own, below an article in the page: the widget (its comments and the box),
    /// never the article around it.
    @Test func aCommentWidgetInAFrameIsItsFrame() {
        let article = Pages.commentWidgetInFrame()
        #expect(PageContext.threadScope(in: article, viewport: window)?.domID == "widget")
        let sent = frontText(article)
        #expect(sent.contains("WIDGET-COMMENTS") && sent.contains("WIDGET-COMMENT-2") && sent.contains("★ [field: Add a comment]"))
        #expect(!sent.contains("ARTICLE-TEXT"))
        #expect(context(article).threadPane)
    }
}

/// The third review of the page scope (0.7.7): a bar of buttons before the box never empties the scope (R1), a line of
/// text before the box never throws away the messages (R2), lists and panes on both sides of the branch (A1), a mail
/// list in a region with the open mail (A2), main's tables at every depth (A3), the web area as the first boundary (A4),
/// a dialog taken whole (A5), a widget beside main (A6), a frame of 1 pixel (A7).
struct PageScopeThirdReviewTests {
    // MARK: - R1: a bar of buttons before the box

    /// The bars of buttons a composer has above its box: a toolbar, a plain group of buttons, a list of buttons.
    static let bars = ["AXToolbar", "AXGroup", "AXList"]

    /// [messages (800 characters), composer[a bar of 8 buttons, box]] (a chat's formatting bar above its editor): the
    /// messages and the composer, the thread, never the box alone.
    @Test(arguments: bars)
    func aBarOfButtonsBeforeTheBoxKeepsTheMessages(_ role: String) {
        let chat = Pages.barBeforeTheBox(role)
        #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "chat", "\(role)")
        let sent = frontText(chat)
        #expect(sent.contains("CHAT-MSG-01") && sent.contains("CHAT-MSG-05") && sent.contains("★ [field: Message]"), "\(role)")
        #expect(!context(chat).threadPane, "\(role)")
    }

    /// A composer in a drawer beside the main landmark, a bar of buttons above its box: main's posts and the composer.
    @Test(arguments: bars)
    func aDrawerWithABarOfButtonsTakesMainsPosts(_ role: String) {
        let forum = Pages.drawerWithBar(role)
        #expect(PageContext.threadScope(in: forum, viewport: window)?.domID == "drawer", "\(role)")
        let sent = frontText(forum)
        #expect(sent.contains("POST-01") && sent.contains("POST-06") && sent.hasSuffix("★ [field: Reply]   ← you are here"), "\(role)")
        #expect(!sent.contains("SITE-BANNER") && !sent.contains("NAV-LABEL"), "\(role)")
    }

    /// A compose dialog whose box has a bar of buttons above it: the dialog, never the box alone, never the page behind.
    @Test(arguments: bars)
    func aDialogWithABarOfButtonsIsTheDialog(_ role: String) {
        let mailPage = Pages.dialogWithBar(role)
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "dialog", "\(role)")
        let sent = frontText(mailPage)
        #expect(sent.contains("COMPOSE New message") && sent.contains("[field: To]") && !sent.contains("PAGE-BEHIND"), "\(role)")
    }

    // MARK: - R2: a line of text before the box

    /// What a composer shows before its box, no form landmark around it: a reply bar, a recipient, a hint.
    static let composerLines = ["Replying to Ann", "To: Ann", "Shift+Enter for a new line"]

    /// chat[a list of messages, composer[a line, box]]: the messages and the composer, long messages (960 characters) or
    /// short ones (300 in all).
    @Test(arguments: composerLines)
    func aLineBeforeTheBoxKeepsTheMessages(_ line: String) {
        for length in [160, 50] {
            let chat = Pages.lineBeforeTheBox(line, length)
            #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "chat", "\(line), \(length)")
            let sent = frontText(chat)
            for part in ["CHAT-MSG-01", "CHAT-MSG-06", line, "★ [field: Message]"] { #expect(sent.contains(part), "\(line), \(length): \(part)") }
        }
    }

    /// The same beside a sidebar list of 12 links to other chats, the sidebar around the chat or beside its messages:
    /// the messages (300 characters), never the sidebar; short messages (150 characters) in a chat beside the sidebar:
    /// the chat's pane, its messages kept.
    @Test(arguments: composerLines)
    func aLineBeforeTheBoxBesideASidebarKeepsOnlyTheMessages(_ line: String) {
        let chats = [("around", Pages.lineBesideSidebarAround(line, 100), false), ("within", Pages.lineBesideSidebarWithin(line), false),
                     ("short, around", Pages.lineBesideSidebarAround(line, 50), true)]
        for (name, chat, pane) in chats {
            #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "chat", "\(line), \(name)")
            let sent = frontText(chat)
            #expect(sent.contains("CHAT-MSG-01") && sent.contains("CHAT-MSG-03") && sent.contains("★ [field: Message]"), "\(line), \(name)")
            #expect(!sent.contains("OTHER-CHAT"), "\(line), \(name)")
            #expect(context(chat).threadPane == pane, "\(line), \(name)")
        }
    }

    /// A short list of plain items (150 characters) beside a pane of its own (a new chat's heading and its box): still
    /// a list of other things, left out.
    @Test func aShortListBesideAPaneOfItsOwnStaysOut() {
        let chat = Pages.shortListBesidePane()
        #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "pane")
        #expect(!frontText(chat).contains("OTHER-CHAT") && frontText(chat).contains("CHAT-NAME"))
    }

    // MARK: - A1: a sidebar after the content

    /// A list of links after the content in reading order (a sidebar on the right): with a new chat or a short mail, the
    /// pane, never the list.
    @Test func aSidebarAfterTheContentStaysOut() {
        let newChat = Pages.newChatBeforeSidebar()
        #expect(PageContext.threadScope(in: newChat, viewport: window)?.domID == "pane")
        #expect(frontText(newChat).contains("CHAT-NAME") && !frontText(newChat).contains("OTHER-CHAT") && context(newChat).threadPane)
        let mailPage = Pages.shortMailBeforeFolders()
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "mail-pane")
        #expect(frontText(mailPage).contains("MSG-BODY-01") && !frontText(mailPage).contains("FOLDER-ROW"))
    }

    // MARK: - A2: a mail list in a region with the open mail

    /// A mail app's list of mails (rows of a link and a short time) and the open mail in one region landmark: the open
    /// mail, never the list; a short mail its pane, a long one its thread.
    @Test func aMailListInARegionWithTheOpenMailStaysOut() {
        for count in [1, 3] {
            let app = Pages.mailListInRegion(count)
            #expect(PageContext.threadScope(in: app, viewport: window)?.domID == "mail", "\(count)")
            let sent = frontText(app)
            #expect(sent.contains("MAIL-SUBJECT") && sent.contains("MSG-BODY-0\(count)") && sent.contains("★ [field: Message Body]"), "\(count)")
            #expect(!sent.contains("INBOX-ROW") && !sent.contains("NAV-LABEL"), "\(count)")
            #expect(context(app).threadPane == (count == 1), "\(count)")
        }
    }

    // MARK: - A3: main's tables at every depth

    /// A composer drawer beside main whose inbox table sits in a wrapper with a label ("1–50 of 900"): main's posts,
    /// never the inbox's rows.
    @Test func aTableNestedInMainStaysOutOfMainsThread() {
        let forum = Pages.tableNestedInMain()
        #expect(PageContext.threadScope(in: forum, viewport: window)?.domID == "drawer")
        let sent = frontText(forum)
        #expect(sent.contains("POST-01") && sent.contains("POST-06") && sent.hasSuffix("★ [field: Reply]   ← you are here"))
        #expect(!sent.contains("INBOX-ROW") && !sent.contains("NAV-LABEL"))
    }

    // MARK: - A4: the web area as the first boundary

    /// A post straight in the page (no main landmark) beside a banner, a navigation and a footer, its comment form the
    /// box's: the page with its panes cut, as a thread, never the form alone; a short post (under 200): the form.
    @Test func aPostStraightInThePageIsTheThread() {
        for length in [300, 100] {
            let blog = Pages.postStraightInPage(length)
            let taken = PageContext.threadScope(in: blog, viewport: window)
            #expect(length == 300 ? taken?.role == "AXWebArea" : taken?.domID == "form", "\(length)")
            let sent = frontText(blog)
            #expect(sent.contains("COMMENT-FORM") && sent.contains("★ [field: Comment]"), "\(length)")
            #expect(sent.contains("POST-TITLE") == (length == 300) && sent.contains("POST-BODY") == (length == 300), "\(length)")
            #expect(!sent.contains("SITE-BANNER") && !sent.contains("NAV-LINK") && !sent.contains("FOOTER-LINKS"), "\(length)")
            #expect(context(blog).threadPane == (length == 100), "\(length)")
        }
    }

    // MARK: - A5: a dialog taken whole

    /// A dialog around a thread that holds more than the thread: the whole dialog, never the page behind; the original
    /// it quotes (500 characters) stays; a pane inside it, beside the thread's branch, is cut; a list of links inside it
    /// never narrows it.
    @Test func aDialogAroundAThreadIsTakenWhole() {
        for (name, mailPage) in [("quoting", Pages.dialogQuoting()), ("with a pane", Pages.dialogWithPane())] {
            #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "dialog", "\(name)")
            let sent = frontText(mailPage)
            #expect(sent.contains("DIALOG-MSG-01") && sent.contains("DIALOG-MSG-03") && sent.contains("★ [field: Message Body]"), "\(name)")
            #expect(!sent.contains("PAGE-BEHIND") && !sent.contains("DIALOG-SIDE") && !context(mailPage).threadPane, "\(name)")
        }
        #expect(frontText(Pages.dialogQuoting()).contains("QUOTED-ORIGINAL"))
        #expect(frontText(Pages.dialogWithPane()).contains("DIALOG-TITLE"))
        let shared = Pages.dialogWithLinks()
        #expect(PageContext.threadScope(in: shared, viewport: window)?.domID == "dialog")
        #expect(frontText(shared).contains("DIALOG-TITLE") && !frontText(shared).contains("PEOPLE-LINK"))
    }

    // MARK: - A6: a widget beside main

    /// A support chat widget beside main (no frame), a new chat with a heading of its own: the widget's pane, never main's
    /// posts; a composer before main in reading order: its own pane too.
    @Test func aChatWidgetBesideMainIsItsOwnPane() {
        let support = Pages.widgetBesideMain()
        #expect(PageContext.threadScope(in: support, viewport: window)?.domID == "widget")
        #expect(frontText(support).contains("SUPPORT-CHAT") && !frontText(support).contains("POST-") && context(support).threadPane)
        let first = Pages.composerBeforeMain()
        #expect(PageContext.threadScope(in: first, viewport: window)?.domID == "drawer")
        #expect(!frontText(first).contains("POST-") && context(first).threadPane)
    }

    // MARK: - A7: a frame of 1 pixel

    /// A document editor whose box sits in a frame 1 pixel (or less) high or wide (its text-event frame): as though there
    /// were no frame; no pane and no thread around it: the whole visible page, as before.
    @Test(arguments: [CGRect(x: 300, y: 300, width: 1, height: 1), CGRect(x: 300, y: 300, width: 900, height: 1),
                      CGRect(x: 300, y: 300, width: 0, height: 600)])
    func aBoxInATinyFrameIsTheWholePage(_ frame: CGRect) {
        let rows = Rows()
        let editor = page([group([text("DOC-TITLE Untitled document", rows), text("File Edit View Insert Format Tools", rows)]),
                           group([PageNode(role: "AXWebArea", frame: frame, children: [group([box("Document content", rows)])])])])
        #expect(PageContext.threadScope(in: editor, viewport: window) == nil, "\(frame)")
        #expect(frontText(editor) == wholePage(editor) && frontText(editor).contains("DOC-TITLE"), "\(frame)")
        #expect(!context(editor).scoped, "\(frame)")
    }
}

/// Two guards over every page above with a message box that the scope applies to (`Pages`, `mail()`, `shortMail()`):
/// a conversation with 200 characters or more of messages before the box never loses its last one, and a page with a
/// sidebar, an inbox, a navigation or another pane never sends any of it, in any layer. The pages that go whole by
/// design are not here: a search box, a one-line field, an editor with no pane around it, a box in a frame of 1 pixel.
struct PageScopeGuardTests {
    struct Case: Sendable, CustomTestStringConvertible {
        var name: String
        /// The marker of the last message before the box, for a conversation with 200 characters or more of them.
        var last: String?
        /// The markers of what lies beside the scope: a sidebar, an inbox, a navigation, a banner, the page behind.
        var others: [String]
        var page: @Sendable () -> PageNode
        var testDescription: String { name }
    }

    static let firstCases: [Case] = [
        Case(name: "the measured mail", last: "THREAD-BODY-08",
             others: ["INBOX-ROW", "NAV-LABEL", "MAIL-BANNER", "Search mail", "MAIL-TOOLBAR"]) { mail() },
        Case(name: "the measured short mail", last: nil,
             others: ["INBOX-ROW", "MAIL-TABS", "MAIL-TOOLBAR", "NAV-LABEL", "MAIL-BANNER", "Search mail", "SEARCH-OPTIONS"]) { shortMail() },
        Case(name: "a compose dialog over the inbox", last: nil, others: ["INBOX-ROW", "NAV-LABEL"]) { Pages.composeOverInbox() },
        Case(name: "a dialog with a tab panel", last: nil, others: ["PAGE-BEHIND", "DIALOG-TAB"]) { Pages.tabbedDialog() },
        Case(name: "a forum's reply form with help", last: "POST-BODY-06",
             others: ["FORUM-SITE", "NAV-LABEL", "SIDEBAR-RELATED", "FOOTER-LINKS"]) { Pages.forumWithHelp() },
        Case(name: "an issue beside a sidebar navigation", last: "COMMENT-04", others: ["SIDEBAR-NAV"]) { Pages.issueBesideSidebar() },
        Case(name: "a chat beside a list of other chats", last: "CHAT-MSG-10", others: ["OTHER-CHAT"]) { Pages.chatBesideSidebar() },
        Case(name: "a document editor in a frame", last: nil, others: ["DOC-TITLE", "DOC-RULER"]) { Pages.editorInFrame() },
        Case(name: "a long thread", last: "LONG-MSG-36", others: ["SIDEBAR-RELATED"]) { Pages.longThread() },
        Case(name: "comments in a region", last: "COMMENT-04", others: ["SITE-BANNER"]) { Pages.commentsRegion() },
        Case(name: "posts above a reply region with help", last: "POST-04", others: ["SITE-BANNER"]) { Pages.helpRegion() },
        Case(name: "a table in a message", last: "MSG-TABLE-CELL", others: ["INBOX-ROW"]) { Pages.tableInAMessage() },
        Case(name: "a short table beside the thread", last: "MSG-03", others: ["INBOX-ROW"]) { Pages.shortTableBeside() },
        Case(name: "a compose region beside the panes", last: nil, others: ["NAV-LABEL", "INBOX-ROW"]) { Pages.composeRegionBesidePanes() },
        Case(name: "a conversation in a region", last: "CHAT-MSG-10", others: ["NAV-LABEL", "SITE-BANNER"]) { Pages.conversationRegion() },
        Case(name: "a conversation region in main", last: "CHAT-MSG-08",
             others: ["NAV-LABEL", "SITE-BANNER"]) { Pages.conversationRegionInMain() },
        Case(name: "a new chat beside a navigation", last: nil, others: ["OTHER-CHAT"]) { Pages.newChatBesideNavigation() },
        Case(name: "a new chat scrolled away", last: nil, others: ["OTHER-CHAT"]) { Pages.newChatScrolledAway() },
        Case(name: "a list table before a short thread", last: nil, others: ["INBOX-ROW"]) { Pages.tableBeforeShortThread() },
        Case(name: "messages beside a details pane", last: "CHAT-MSG-06", others: ["DETAILS", "SITE-BANNER"]) { Pages.detailsBesideMessages() },
        Case(name: "a layout table in an earlier message", last: "SIGNOFF-02", others: ["INBOX-ROW"]) { Pages.layoutTableMail() },
        Case(name: "a short thread under its subject", last: "MSG-01", others: ["INBOX-ROW"]) { Pages.shortThreadWithSubject() },
        Case(name: "the box out of view above the comments", last: nil, others: ["SIDEBAR-RELATED"]) { Pages.boxAboveComments() },
        Case(name: "the box out of view below the messages", last: "MSG-12", others: ["SIDEBAR-RELATED"]) { Pages.boxBelowMessages() },
        Case(name: "a post with a comment faking the box's line", last: "POST-TEXT", others: ["SIDEBAR-RELATED"]) { Pages.fakedBoxLine() },
    ]

    static let secondCases: [Case] = [
        Case(name: "a new chat beside a list of chats' links", last: nil, others: ["OTHER-CHAT"]) { Pages.newChatBesideListOfChats() },
        Case(name: "a bare composer beside links", last: nil, others: ["OTHER-CHAT"]) { Pages.bareComposerBesideLinks() },
        Case(name: "a bare composer scrolled away beside links", last: nil, others: ["OTHER-CHAT"]) { Pages.bareComposerScrolledAway() },
        Case(name: "a short mail beside folder links", last: nil, others: ["FOLDER-ROW"]) { Pages.shortMailBesideFolders() },
        Case(name: "short messages in a list", last: "CHAT-MSG-06", others: []) { Pages.shortMessagesInList() },
        Case(name: "short messages, a deep composer", last: "CHAT-MSG-06", others: []) { Pages.shortMessagesDeepComposer() },
        Case(name: "short messages with authors and times", last: "CHAT-MSG-06", others: []) { Pages.shortMessagesWithAuthors() },
        Case(name: "short messages beside 12 chats", last: "CHAT-MSG-06", others: ["OTHER-"]) { Pages.shortMessagesBesideChats(12, 60) },
        Case(name: "short messages beside 5 short chats", last: "CHAT-MSG-06", others: ["OTHER-"]) { Pages.shortMessagesBesideChats(5, 15) },
        Case(name: "a forum with short help", last: "POST-04", others: ["NAV-LABEL"]) { Pages.forumWithShortHelp() },
        Case(name: "a receipt in a thread", last: "MSG-BODY-02", others: ["INBOX-ROW"]) { Pages.receiptMail() },
        Case(name: "a post with comments after the box", last: "POST-TEXT", others: ["SIDEBAR-RELATED"]) { Pages.postWithCommentsAfter() },
        Case(name: "a drawer beside main", last: "POST-06", others: ["SITE-BANNER", "NAV-LABEL", "RELATED"]) { Pages.drawerBesideMain() },
        Case(name: "a drawer with its own chat", last: "DRAWER-MSG-03", others: ["NAV-LABEL", "POST-01"]) { Pages.drawerWithItsOwnChat() },
        Case(name: "a newsletter in a thread", last: "MSG-BODY-02", others: ["INBOX-ROW"]) { Pages.newsletterMail() },
        Case(name: "messages beside a wrapped details pane", last: "CHAT-MSG-04",
             others: ["DETAILS", "SITE-BANNER"]) { Pages.detailsWrapperBesideMessages() },
        Case(name: "a conversation under a site header", last: "CHAT-MSG-04", others: ["NAV-LINK"]) { Pages.siteHeaderInConversation() },
        Case(name: "a comment widget in a frame", last: nil, others: ["ARTICLE-TEXT"]) { Pages.commentWidgetInFrame() },
    ]

    static let thirdCases: [Case] = PageScopeThirdReviewTests.bars.flatMap { role -> [Case] in [
        Case(name: "a bar of buttons (\(role)) before the box", last: "CHAT-MSG-05", others: []) { Pages.barBeforeTheBox(role) },
        Case(name: "a drawer with a bar of buttons (\(role)) after main", last: "POST-06",
             others: ["SITE-BANNER", "NAV-LABEL"]) { Pages.drawerWithBar(role) },
        Case(name: "a dialog with a bar of buttons (\(role))", last: nil, others: ["PAGE-BEHIND"]) { Pages.dialogWithBar(role) },
    ] } + PageScopeThirdReviewTests.composerLines.flatMap { line -> [Case] in [
        Case(name: "\"\(line)\" before the box, long messages", last: "CHAT-MSG-06", others: []) { Pages.lineBeforeTheBox(line, 160) },
        Case(name: "\"\(line)\" before the box, short messages", last: "CHAT-MSG-06", others: []) { Pages.lineBeforeTheBox(line, 50) },
        Case(name: "\"\(line)\", a sidebar around the chat", last: "CHAT-MSG-03",
             others: ["OTHER-CHAT"]) { Pages.lineBesideSidebarAround(line, 100) },
        Case(name: "\"\(line)\", a sidebar beside the messages", last: "CHAT-MSG-03",
             others: ["OTHER-CHAT"]) { Pages.lineBesideSidebarWithin(line) },
        Case(name: "\"\(line)\", short messages, a sidebar around the chat", last: nil,
             others: ["OTHER-CHAT"]) { Pages.lineBesideSidebarAround(line, 50) },
    ] } + [
        Case(name: "a short list of plain items beside a pane", last: nil, others: ["OTHER-CHAT"]) { Pages.shortListBesidePane() },
        Case(name: "a new chat before a sidebar", last: nil, others: ["OTHER-CHAT"]) { Pages.newChatBeforeSidebar() },
        Case(name: "a short mail before folder links", last: nil, others: ["FOLDER-ROW"]) { Pages.shortMailBeforeFolders() },
        Case(name: "a short mail in a region with the mail list", last: nil, others: ["INBOX-ROW", "NAV-LABEL"]) { Pages.mailListInRegion(1) },
        Case(name: "a long mail in a region with the mail list", last: "MSG-BODY-03",
             others: ["INBOX-ROW", "NAV-LABEL"]) { Pages.mailListInRegion(3) },
        Case(name: "a table nested in main beside a drawer", last: "POST-06", others: ["INBOX-ROW", "NAV-LABEL"]) { Pages.tableNestedInMain() },
        Case(name: "a post straight in the page", last: "POST-BODY",
             others: ["SITE-BANNER", "NAV-LINK", "FOOTER-LINKS"]) { Pages.postStraightInPage(300) },
        Case(name: "a short post straight in the page", last: nil,
             others: ["SITE-BANNER", "NAV-LINK", "FOOTER-LINKS"]) { Pages.postStraightInPage(100) },
        Case(name: "a dialog quoting the original", last: "DIALOG-MSG-03", others: ["PAGE-BEHIND"]) { Pages.dialogQuoting() },
        Case(name: "a dialog with a pane", last: "DIALOG-MSG-03", others: ["PAGE-BEHIND", "DIALOG-SIDE"]) { Pages.dialogWithPane() },
        Case(name: "a dialog with a list of links", last: nil, others: ["PAGE-BEHIND", "PEOPLE-LINK"]) { Pages.dialogWithLinks() },
        Case(name: "a chat widget after main", last: nil, others: ["POST-", "NAV-LABEL"]) { Pages.widgetBesideMain() },
        Case(name: "a composer before main", last: nil, others: ["POST-", "NAV-LABEL"]) { Pages.composerBeforeMain() },
    ]

    static let cases = firstCases + secondCases + thirdCases + fourthCases

    /// A conversation with 200 characters or more of messages before the box: the scope's text holds the last of them.
    @Test(arguments: cases.filter { $0.last != nil })
    func theThreadIsNeverLost(_ item: Case) throws {
        let thread = try #require(context(item.page()).thread, "\(item.name): no thread")
        #expect(thread.contains(item.last ?? ""), "\(item.name): \(thread)")
    }

    /// A page with a sidebar, an inbox, a navigation or another pane: none of it goes, in the window in front's text or
    /// in any layer `@agent` and `@reply` send.
    @Test(arguments: cases.filter { !$0.others.isEmpty })
    func noOtherPaneGoes(_ item: Case) {
        let page = item.page(), read = context(page)
        let sent = frontText(page) + "\n" + read.layers().joined(separator: "\n")
        for marker in item.others { #expect(!sent.contains(marker), "\(item.name): \(marker)") }
    }
}

// MARK: - The fourth review's pages

extension Pages {
    /// The open mail in main beside the inbox's table: its subject, four messages (about 620 characters), then the reply
    /// form, a form landmark holding 300 characters of help and a region that wraps a list of attachments and the box.
    static func attachmentsInForm() -> PageNode {
        let rows = Rows()
        let messages = (1...4).map {
            group([text(String(format: "MSG-%02d from Ann", $0), rows), text(filler(String(format: "MSG-BODY-%02d", $0), 140), rows)])
        }
        let attachments = list((1...3).map { group([text(String(format: "ATTACHMENT-%02d agenda.pdf", $0), rows)]) })
        let region = group([attachments, box("Message Body", rows)], subrole: "AXLandmarkRegion")
        let form = group([text(filler("HELP-TEXT", 300), rows), region, button("Send", rows)], subrole: "AXLandmarkForm")
        let mail = group([heading("MAIL-SUBJECT Offsite", rows), group(messages + [form], id: "thread")], id: "mail")
        let inbox = group([table((1...20).map { filler(String(format: "INBOX-ROW-%02d", $0), 100) }, Rows())], subrole: "AXTabPanel")
        return page([group([inbox, mail], subrole: "AXLandmarkMain")])
    }

    /// A new chat beside an AXList of eight chats' titles (136 characters): its branch shows a line of 22 characters and,
    /// a level down, one of 23 (45 in all, no heading) before the box.
    static func newChatWithTwoLines() -> PageNode {
        let rows = Rows()
        let titles = list((1...8).map { group([text(String(format: "OTHER-CHAT-%02d Ann", $0), rows)]) })
        let pane = group([text("CHAT-TO To Ann Example", rows),
                          group([text("CHAT-HINT Say hi to Ann", rows), group([box("Message", rows)])])], id: "pane")
        return page([group([titles, pane])])
    }

    /// A pane out of view: a navigation collapsed (pinned to the window's edge, 0 high), or a navigation or a table
    /// scrolled above the window.
    static func paneOutOfView(_ kind: String) -> PageNode {
        func above(_ row: Int) -> CGRect { CGRect(x: 20, y: -3000 + CGFloat(row) * 20, width: 900, height: 16) }
        let block = CGRect(x: 20, y: -3000, width: 900, height: 140)
        let labels = (1...6).map {
            PageNode(role: "AXStaticText", value: "NAV-LABEL \($0)", frame: kind == "collapsed navigation" ? offScreen : above($0))
        }
        switch kind {
        case "collapsed navigation":
            return PageNode(role: "AXGroup", subrole: "AXLandmarkNavigation", frame: offScreen, children: labels)
        case "navigation above":
            return PageNode(role: "AXGroup", subrole: "AXLandmarkNavigation", frame: block, children: labels)
        default:
            return PageNode(role: "AXTable", frame: block, children: (1...6).map { row in
                PageNode(role: "AXRow", frame: above(row), children: [PageNode(role: "AXCell", frame: above(row), children: [
                    PageNode(role: "AXStaticText", value: "INBOX-ROW-0\(row) Re: venue", frame: above(row)),
                ])])
            })
        }
    }

    /// A new chat's pane (its heading and the box) beside a pane out of view (`paneOutOfView`).
    static func newChatBesidePaneOutOfView(_ kind: String) -> PageNode {
        let rows = Rows()
        return page([group([paneOutOfView(kind), group([heading("CHAT-NAME New chat", rows), group([box("Message", rows)])], id: "pane")])])
    }

    /// chat[`messages`, composer["Replying to Ann" and its close button, the box]], a sidebar of 12 chats' links beside.
    static func messagesBeforeReplyBar(_ messages: (Rows) -> PageNode) -> PageNode {
        let rows = Rows()
        let sidebar = sidebarOfChats(rows)
        let composer = group([group([text("Replying to Ann", rows), button("Cancel reply", rows)]), box("Message", rows)], id: "composer")
        return page([group([sidebar, group([messages(rows), composer], id: "chat")])])
    }

    /// Six messages of 60 characters as an AXOutline's rows.
    static func outlineMessages(_ rows: Rows) -> PageNode {
        PageNode(role: "AXOutline", children: (1...6).map {
            group([text(filler(String(format: "CHAT-MSG-%02d", $0), 60), rows)], role: "AXRow")
        })
    }

    /// Six messages in a list, each a shared link (45 characters) and a few words of its own.
    static func linkMessages(_ rows: Rows) -> PageNode {
        list((1...6).map {
            group([link(filler(String(format: "CHAT-MSG-%02d https://example.com/venue", $0), 45), rows), text("see this", rows)])
        })
    }

    /// Six rows, no list role, each a shared link (45 characters) and its time.
    static func linkRowMessages(_ rows: Rows) -> PageNode {
        group((1...6).map {
            group([link(filler(String(format: "CHAT-MSG-%02d https://example.com/venue", $0), 45), rows), text("10:4\($0)", rows)])
        })
    }

    /// A list of eight bare links (240 characters): other chats.
    static func bareLinks(_ rows: Rows) -> PageNode {
        list((1...8).map { group([link(filler(String(format: "OTHER-CHAT-%02d", $0), 30), rows)]) })
    }

    /// A composer in a drawer after the page's main landmark (six posts), main inside a wrapper with no text of its own; a
    /// banner beside.
    static func drawerBesideWrappedMain() -> PageNode {
        let rows = Rows()
        return page([group([text("SITE-BANNER Example", rows)], subrole: "AXLandmarkBanner"), group([mainOfPosts(rows)]),
                     group([group([box("Reply", rows)])], id: "drawer")])
    }

    /// A short mail (120 characters) beside rows of a mail's link and its time (no list role, no landmark).
    static func shortMailBesideLinkRows() -> PageNode {
        let rows = Rows()
        let mails = group((1...8).map {
            group([link(String(format: "INBOX-ROW-%02d Ann: Lunch on Friday?", $0), rows), text("10:4\($0 % 10)", rows)])
        })
        let message = group([text("MSG-01 from Ann", rows), text(filler("MSG-BODY-01", 105), rows)])
        let form = group([text("REPLY-FORM To: Ann", rows), box("Message Body", rows)], subrole: "AXLandmarkRegion")
        return page([group([mails, group([message, form], id: "mail-pane")])])
    }

    /// chat[six messages (960 characters), composer[a toolbar holding a status text and two buttons, the box, a button]],
    /// and beside them a wrapper of a toolbar holding 60 characters of status text and a details pane.
    static func barsWithText() -> PageNode {
        let rows = Rows()
        let messages = list((1...6).map { group([text(filler(String(format: "CHAT-MSG-%02d", $0), 160), rows)]) })
        let toolbar = group([text("TOOLBAR-TEXT 3 drafts saved", rows), button("Bold", rows), button("Italic", rows)], role: "AXToolbar")
        let details = group([group([text(filler("BAR-STATUS Synced with the server", 60), rows)], role: "AXToolbar"),
                             group([text(filler("DETAILS-FILES", 200), rows)], subrole: "AXLandmarkComplementary")])
        return page([group([messages, group([toolbar, box("Message", rows), button("Send", rows)]), details], id: "chat")])
    }
}

/// The fourth review of the page scope (0.7.7): the box's own form is the outermost form landmark (F1), a branch's short
/// lines are summed over its levels (F2), a pane out of view is still a pane (F3), a list right before the composer is
/// its thread unless it is nothing but links (F4), main in a wrapper (F5), rows of a link and a time are a list (F6), a
/// bar of controls' text and buttons' labels are no text of the scope (F7).
struct PageScopeFourthReviewTests {
    // MARK: - F1: the outermost form landmark

    /// The reply form a form landmark with 300 characters of help, a region inside it wrapping a list of attachments and
    /// the box: the form landmark is the box's own form (its help never makes it the thread), the thread goes up to its
    /// subject, its last message in it.
    @Test func aRegionWithAListInsideAFormLandmarkLeavesTheFormLandmarkTheForm() {
        let mailPage = Pages.attachmentsInForm()
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "mail")
        let sent = frontText(mailPage)
        for part in ["MAIL-SUBJECT", "MSG-BODY-01", "MSG-BODY-04", "HELP-TEXT", "ATTACHMENT-01", "★ [field: Message Body]"] {
            #expect(sent.contains(part), "\(part)")
        }
        #expect(!sent.contains("INBOX-ROW") && !context(mailPage).threadPane)
    }

    // MARK: - F2: more than 40 characters, summed over the branch

    /// A new chat whose branch shows 22 and 23 characters on two levels (45 in all, more than a label) beside a list of
    /// other chats' titles: the branch is the box's own pane, never the titles.
    @Test func twoShortLinesOnTwoLevelsMakeTheBranchThePane() {
        let chat = Pages.newChatWithTwoLines()
        #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "pane")
        let sent = frontText(chat)
        #expect(sent.contains("CHAT-TO") && sent.contains("CHAT-HINT") && sent.contains("★ [field: Message]"))
        #expect(!sent.contains("OTHER-CHAT") && context(chat).threadPane)
    }

    // MARK: - F3: a pane out of view

    /// A navigation collapsed to 0 high at the window's edge, or a navigation or a table scrolled above the window, beside
    /// a new chat: still a pane, so the chat is the box's own pane, never the visible page as before. A frame 1 pixel high
    /// is still no frame and no pane (A7).
    @Test(arguments: ["collapsed navigation", "navigation above", "table above"])
    func aPaneOutOfViewIsStillAPane(_ kind: String) {
        let chat = Pages.newChatBesidePaneOutOfView(kind)
        #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "pane", "\(kind)")
        let read = context(chat)
        #expect(read.scoped && read.visible == nil && read.threadPane, "\(kind)")
        #expect(read.thread?.contains("CHAT-NAME") == true && read.thread?.contains("★ [field: Message]") == true, "\(kind)")
        #expect(PageContext.isPane(Pages.paneOutOfView(kind), window), "\(kind)")
        let tiny = PageNode(role: "AXWebArea", frame: CGRect(x: 300, y: 300, width: 900, height: 1))
        #expect(!PageContext.isPane(tiny, window))
    }

    // MARK: - F4: the list right before the composer

    /// A chat's messages right before its composer (a "Replying to Ann" bar before the box), 200 characters or more, are
    /// its thread whatever their role: an AXOutline's rows, a list whose items each hold a link, rows of a link and a time;
    /// never the sidebar of other chats beside.
    @Test(arguments: ["an outline", "a list of links with words", "rows of a link and a time"])
    func aListRightBeforeTheComposerIsTheThread(_ kind: String) {
        let chat = Pages.messagesBeforeReplyBar { rows in
            switch kind {
            case "an outline": Pages.outlineMessages(rows)
            case "a list of links with words": Pages.linkMessages(rows)
            default: Pages.linkRowMessages(rows)
            }
        }
        #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "chat", "\(kind)")
        let sent = frontText(chat)
        for part in ["CHAT-MSG-01", "CHAT-MSG-06", "Replying to Ann", "★ [field: Message]"] { #expect(sent.contains(part), "\(kind): \(part)") }
        #expect(!sent.contains("OTHER-CHAT") && !context(chat).threadPane, "\(kind)")
    }

    /// A column of bare links (each item nothing but a link) right before the composer is navigation: the composer is the
    /// box's own pane, never the links.
    @Test func aColumnOfBareLinksRightBeforeTheComposerIsNoThread() {
        let chat = Pages.messagesBeforeReplyBar(Pages.bareLinks)
        #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "composer")
        let sent = frontText(chat)
        #expect(sent.contains("Replying to Ann") && !sent.contains("OTHER-CHAT") && context(chat).threadPane)
    }

    // MARK: - F5: main in a wrapper

    /// A composer in a drawer after main, main inside a wrapper with no text of its own: the drawer rule looks into the
    /// wrapper, main's posts go before the box.
    @Test func aDrawerBesideAWrappedMainTakesMainsPosts() {
        let forum = Pages.drawerBesideWrappedMain()
        #expect(PageContext.threadScope(in: forum, viewport: window)?.domID == "drawer")
        let sent = frontText(forum)
        #expect(sent.contains("POST-01") && sent.contains("POST-06") && sent.hasSuffix("★ [field: Reply]   ← you are here"))
        #expect(!sent.contains("SITE-BANNER"))
    }

    // MARK: - F6: rows of a link and a time

    /// Rows of a mail's link and its time (no list role, 8 of them, each under 100 characters) beside a short mail: a list
    /// of other things, navigation, a pane: the mail's own pane, never the rows.
    @Test func rowsOfALinkAndATimeBesideAShortMailAreAPane() {
        let mailPage = Pages.shortMailBesideLinkRows()
        #expect(PageContext.threadScope(in: mailPage, viewport: window)?.domID == "mail-pane")
        let sent = frontText(mailPage)
        #expect(sent.contains("MSG-BODY-01") && sent.contains("★ [field: Message Body]") && !sent.contains("INBOX-ROW"))
        #expect(context(mailPage).threadPane)
    }

    // MARK: - F7: bars of controls and buttons

    /// A toolbar's static text and buttons' labels are never the scope's text, and never counted: a wrapper of a details
    /// pane and a toolbar with 60 characters of status text is a pane (its toolbar's text no label), left out.
    @Test func aBarsTextAndButtonsAreNoTextOfTheScope() {
        let chat = Pages.barsWithText()
        #expect(PageContext.threadScope(in: chat, viewport: window)?.domID == "chat")
        let sent = frontText(chat)
        #expect(sent.contains("CHAT-MSG-01") && sent.contains("CHAT-MSG-06") && sent.contains("★ [field: Message]"))
        for part in ["TOOLBAR-TEXT", "BAR-STATUS", "[button:", "Bold", "Send", "DETAILS-FILES"] { #expect(!sent.contains(part), "\(part)") }
        // The visible page, with no message box, still reads every control.
        let rows = Rows()
        let plain = page([group([text(filler("POST", 300), rows), button("Go", rows)])])
        #expect(frontText(plain).contains("[button: Go]") && !context(plain).scoped)
    }
}

extension PageScopeGuardTests {
    static let fourthCases: [Case] = [
        Case(name: "attachments in a region inside a form landmark", last: "MSG-BODY-04", others: ["INBOX-ROW"]) { Pages.attachmentsInForm() },
        Case(name: "a new chat with two short lines", last: nil, others: ["OTHER-CHAT"]) { Pages.newChatWithTwoLines() },
        Case(name: "a new chat beside a collapsed navigation", last: nil,
             others: ["NAV-LABEL"]) { Pages.newChatBesidePaneOutOfView("collapsed navigation") },
        Case(name: "an outline of messages before a reply bar", last: "CHAT-MSG-06",
             others: ["OTHER-CHAT"]) { Pages.messagesBeforeReplyBar(Pages.outlineMessages) },
        Case(name: "messages with links before a reply bar", last: "CHAT-MSG-06",
             others: ["OTHER-CHAT"]) { Pages.messagesBeforeReplyBar(Pages.linkMessages) },
        Case(name: "rows of links and times before a reply bar", last: "CHAT-MSG-06",
             others: ["OTHER-CHAT"]) { Pages.messagesBeforeReplyBar(Pages.linkRowMessages) },
        Case(name: "bare links before a reply bar", last: nil, others: ["OTHER-CHAT"]) { Pages.messagesBeforeReplyBar(Pages.bareLinks) },
        Case(name: "a drawer beside a wrapped main", last: "POST-06", others: ["SITE-BANNER"]) { Pages.drawerBesideWrappedMain() },
        Case(name: "a short mail beside rows of links and times", last: nil, others: ["INBOX-ROW"]) { Pages.shortMailBesideLinkRows() },
        Case(name: "bars with text", last: "CHAT-MSG-06", others: ["DETAILS-FILES", "BAR-STATUS"]) { Pages.barsWithText() },
    ]
}
