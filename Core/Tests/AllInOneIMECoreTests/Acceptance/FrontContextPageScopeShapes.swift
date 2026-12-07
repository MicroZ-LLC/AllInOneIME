import CoreGraphics
import Foundation
import Testing
@testable import AllInOneIMECore

// MARK: - Every page shape of FrontContextPageScope*AcceptanceTests (see FrontContextPageScopeRig.swift)

/// A page shape, for FrontContextPageScopePropertiesAcceptanceTests: `last`, the text of the last message before the box
/// where the shape is a conversation with 200 or more characters of messages before it; `never`, the words of its
/// sidebars, inbox, navigation, banner, details panes and the page behind its dialog.
struct PageShape: Sendable, CustomTestStringConvertible {
    var name: String
    var last: String?
    var never: [String]
    var page: @Sendable () -> PageNode
    var testDescription: String { name }

    init(_ name: String, last: String? = nil, never: [String], page: @escaping @Sendable () -> PageNode) {
        (self.name, self.last, self.never, self.page) = (name, last, never, page)
    }
}

enum PageScopeShapes {
    typealias Rig = PageScopeRig
    typealias Front = FrontContextPageScopeAcceptanceTests
    typealias Panes = FrontContextPageScopePanesAcceptanceTests
    typealias Lists = FrontContextPageScopeListsAcceptanceTests
    typealias Main = FrontContextPageScopeMainAcceptanceTests
    typealias Dialogs = FrontContextPageScopeDialogFrameAcceptanceTests
    typealias Tables = FrontContextPageScopeTablesAcceptanceTests
    typealias Thread = FrontContextPageScopeThreadAcceptanceTests
    typealias Bars = FrontContextPageScopeBarsAcceptanceTests
    typealias Terms = FrontContextPageScopeTermsAcceptanceTests

    static let all: [PageShape] = mails + dialogs + chats + shortChats + composers + posts + panes

    static let mailBody4 = about(Rig.body(4), 135)
    static let chatLast = Rig.chatMessage(6)
    static let chatNever = [Rig.otherChat, Rig.banner]

    static let mails: [PageShape] = [
        PageShape("the mail page", last: mailBody4, never: Rig.notTheThread) { Rig.measuredMailPage() },
        PageShape("the mail page, five of eight messages out of view", last: about(Rig.body(8), 135), never: Rig.notTheThread) {
            Front.measuredMailPage()
        },
        PageShape("a short mail beside the inbox's tab panel and table", never: Rig.notTheThread) { Rig.shortMailPage() },
        PageShape("the mail page, help links in a form landmark", last: mailBody4, never: Rig.notTheThread + ["Formlinkword"]) {
            Rig.mailApp(conversation: {
                Rig.conversation($0, formSubrole: "AXLandmarkForm", form: { column in
                    Rig.replyForm(column, before: { [$0.links(Thread.helpLinks)] })
                })
            })
        },
        PageShape("a thread of 36 messages", last: about(Rig.body(36), 180), never: Rig.notTheThread) {
            FrontContextPageScopeTextAcceptanceTests.longThread(36)
        },
        PageShape("an HTML mail with landmarks of its own", last: about(Rig.body(2), 135), never: Rig.notTheThread) {
            Panes.htmlMailPage()
        },
        PageShape("a receipt in an earlier mail", last: "Shortword Paid, thanks!", never: Rig.notTheThread) { Lists.receiptPage() },
        PageShape("mails laid out in tables", last: about(Rig.body(4), 120), never: Rig.notTheThread) {
            Tables.mailsInTables(wrapped: false)
        },
        PageShape("mails laid out in tables in wrappers", last: about(Rig.body(4), 120), never: Rig.notTheThread) {
            Tables.mailsInTables(wrapped: true)
        },
        PageShape("a level adding 100 above the thread", last: mailBody4, never: Rig.notTheThread) { Thread.quarterPage() },
        PageShape("the mail page, attachments in a region inside a form landmark with help", last: mailBody4,
                  never: Rig.notTheThread) { Thread.attachmentsInAFormPage() },
        PageShape("a short mail beside a list table", never: ["Listword"]) { Tables.listTableBesideAShortThread() },
    ] + Rig.Bar.allCases.map { bar in
        PageShape("the mail page, \(bar.rawValue) in the reply form", last: mailBody4, never: Rig.notTheThread) {
            Rig.mailApp(conversation: { Rig.conversation($0, form: { Rig.replyForm($0, before: { [Rig.bar(bar, $0)] }) }) })
        }
    }

    static let dialogs: [PageShape] = [
        PageShape("a compose window over the mail", never: Rig.notTheThread + [Rig.subject] + (1...4).map(Rig.body)) {
            Dialogs.composeOverMail()
        },
        PageShape("a reply window quoting three messages", last: about(Rig.body(3), 140), never: ["Behindword"]) {
            Dialogs.replyWindowPage()
        },
        PageShape("a share dialog with a complementary pane", never: ["Behindword", "Dialogside"]) {
            Dialogs.shareDialogPage { .landmark("AXLandmarkComplementary", [$0.text(about("Dialogside recent people", 250))]) }
        },
        PageShape("a share dialog with a tab panel", never: ["Behindword", "Dialogside"]) {
            Dialogs.shareDialogPage { .landmark("AXTabPanel", [$0.text(about("Dialogside recent people", 250))]) }
        },
        PageShape("a share dialog with a navigation list", never: ["Behindword", "Dialogside"]) {
            Dialogs.shareDialogPage { column in column.links((1...8).map { "Dialogside\(two($0)) Person" }) }
        },
    ] + Dialogs.dialogsAroundAThread.map { item in
        PageShape("a thread in a dialog, \(item.name)", last: about(Rig.body(3), 140), never: item.not) {
            Dialogs.dialogAroundAThread(item)
        }
    }

    static let chats: [PageShape] = [
        PageShape("a chat beside a short navigation landmark", last: about("Line06 Bo:", 95), never: [Rig.navigation]) {
            Rig.chatPage { .landmark("AXLandmarkNavigation", [$0.text("\(Rig.navigation) Chats")]) }
        },
        PageShape("a conversation level with a details pane", last: about("Chatline06 Bo:", 160),
                  never: ["Detailword", Rig.banner]) { Panes.conversationLevelPage() },
        PageShape("a chat beside a navigation list of other chats", last: chatLast, never: chatNever) { Rig.chatApp() },
        PageShape("a chat beside an outline of folders", last: chatLast, never: chatNever) {
            Rig.chatApp(sidebar: { Rig.chatOutline($0) })
        },
        PageShape("a chat of rows, a reply bar before the box", last: chatLast, never: chatNever) {
            Rig.chatApp(messages: { [Rig.chatRows($0)] }, before: { Rig.line(.replyingTo, $0) })
        },
        PageShape("a room region beside a banner and a navigation", last: about("Chatline20 Bo:", 95),
                  never: [Rig.banner, Rig.navigation]) { Thread.roomPage(items: 20, main: false) },
        PageShape("a main around the room", last: about("Chatline16 Bo:", 95), never: [Rig.banner, Rig.navigation]) {
            Thread.roomPage(items: 16, main: true)
        },
        PageShape("messages beside a details pane, help links in the form", last: mailBody4,
                  never: [Rig.banner, "Detailword", "Formlinkword"]) { Thread.panesAtTwoLevelsPage() },
    ] + Rig.Bar.allCases.map { bar in
        PageShape("a chat, \(bar.rawValue) before the box", last: chatLast, never: chatNever) {
            Rig.chatApp(before: { [Rig.bar(bar, $0)] })
        }
    } + Rig.Line.allCases.map { line in
        PageShape("a chat, \(line.rawValue) before the box", last: chatLast, never: chatNever) {
            Rig.chatApp(before: { Rig.line(line, $0) })
        }
    } + Lists.chats.map { item in
        PageShape("a chat of short messages: \(item.name)", last: about("Shortmsg06 Bo:", 50), never: [Rig.banner, "Otherchat"]) {
            item.page()
        }
    }

    /// Chats with under 200 characters of messages: their sidebars and banner never go.
    static let shortChats: [PageShape] = Rig.Bar.allCases.map { bar in
        PageShape("a short chat, \(bar.rawValue) before the box", never: chatNever) {
            Rig.shortChatApp(before: { [Rig.bar(bar, $0)] })
        }
    } + Rig.Line.allCases.map { line in
        PageShape("a short chat, \(line.rawValue) before the box", never: chatNever) {
            Rig.shortChatApp(before: { Rig.line(line, $0) })
        }
    }

    /// Boxes with little or nothing before them: the box's own pane.
    static let composers: [PageShape] = Panes.ownPanes.map { item in
        PageShape("a pane of its own: \(item.name)", never: item.not) { item.page() }
    } + Lists.navigationLists.map { item in
        PageShape("a bare composer beside a navigation list: \(item.name)", never: [Rig.otherChat]) { item.page() }
    } + Bars.panes.map { item in
        PageShape("a new chat beside a list of other chats: \(item.name)", never: ["Titleword"]) { item.page() }
    } + Terms.noText.map { item in
        PageShape("a new chat beside a navigation, \(item.name)", never: [Rig.navigation]) { item.page() }
    } + [
        PageShape("a short mail beside rows of links", never: ["Folderword"]) {
            Lists.shortMailBesideRows { $0.link("Folderword\(two($1)) Projects") }
        },
        PageShape("a new chat beside a list table in wrappers", never: ["Listword"]) { Tables.newChatBesideATable() },
    ]

    static let posts: [PageShape] = Main.drawers.map { item in
        PageShape("a composer in a drawer after main: \(item.name)", last: Main.lastPost, never: Main.notMain) { item.page() }
    } + Main.noMainThread.map { item in
        PageShape("a composer in a drawer, main not taken: \(item.name)", never: Main.notMain) { item.page() }
    } + [
        PageShape("a composer in a drawer after main in a wrapper", never: Main.notMain) {
            Main.drawerPage(mains: { [.group([.group([Main.main($0, side: $1)])])] })
        },
        PageShape("a drawer with messages of its own", last: mailBody4, never: Main.notMain) {
            Main.drawerPage(drawer: { [.group(Rig.messages(4, $0))] })
        },
        PageShape("a forum's main beside a navigation", last: about("Post04 Cy:", 150), never: [Rig.navigation]) {
            Lists.forumPage(help: 100)
        },
        PageShape("a post and its comments", last: about("Para10", 140), never: [Rig.banner, Rig.navigation]) { Rig.postPage() },
        PageShape("a post straight in the page", last: about("Para01 We looked at three venues", 300),
                  never: [Rig.banner, Rig.navigation, Rig.footer]) { Panes.blogPage() },
        PageShape("a comment form with help, no posts", never: [Rig.banner, Rig.navigation, Rig.footer]) {
            Thread.emptyCommentsPage()
        },
        PageShape("a forum in a table", last: about("Post03 Cy:", 190), never: [Rig.banner, Rig.navigation]) {
            Tables.forumInATable()
        },
        PageShape("a post with comments after the box beside a sidebar", last: about("Para01 We looked at three venues", 300),
                  never: [Rig.sidebar]) { Lists.commentsAfterPage() },
    ]

    static let panes: [PageShape] = Panes.panes.map { item in
        PageShape("messages and a pane after the box: \(item.name)", last: mailBody4, never: ["Paneword", Rig.banner]) {
            Panes.besideTheBox(item.pane)
        }
    } + Terms.wrappers.filter(\.pane).map { item in
        PageShape("messages and a wrapper of landmarks: \(item.name)", last: mailBody4, never: ["Wrapinnerword", Rig.banner]) {
            Panes.besideTheBox { Terms.wrapper(item, $0) }
        }
    }
}
