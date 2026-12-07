import CoreGraphics
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for the page scope (0.7.7/page-scope), see FrontContextPageScopeRig.swift: a dialog around the box
// (C13), taken whole, never the page behind it; web areas (C15): the page's own with nothing found, a frame's.

struct FrontContextPageScopeDialogFrameAcceptanceTests {
    typealias Rig = PageScopeRig
    typealias Suite = FrontContextPageScopeDialogFrameAcceptanceTests

    // MARK: - C13: a dialog

    /// A compose window over the inbox and a thread.
    static func composeOverMail() -> PageNode {
        Rig.mailApp(conversation: {
            Rig.conversation($0, form: { Rig.replyForm($0, box: { Rig.box($0, focused: false) }) })
        }, overlay: { [.group([Rig.compose($0)])] })
    }

    /// The dialog only, the box's own pane (under 200 before the box in it).
    @Test func c13_aComposeWindowSendsTheDialogNotTheMailBehindIt() {
        Rig.expectScoped(Self.composeOverMail(), holds: ["Dialogword", "team@example.com", "Hi all,"],
                         not: Rig.notTheThread + [Rig.subject] + (1...4).map(Rig.body), chip: .pane, node: "dialog",
                         "a compose window over the inbox and a thread")
    }

    /// The page behind adds only a line of plain text (no landmark, no table): still never sent.
    @Test func c13_neverThePageBehindEvenWhenItAddsLittle() {
        let behind = PageColumn(x: 0), front = PageColumn(x: 500, y: 300)
        let page = Rig.web([.group([behind.text("Behindword Inbox (3 unread)"), .group([Rig.compose(front)])])])
        Rig.expectScoped(page, holds: ["Dialogword", "Hi all,"], not: ["Behindword"], chip: .pane, node: "dialog",
                         "a dialog over a plain page")
    }

    /// A reply window quoting three messages before its box, over a page adding a line.
    static func replyWindowPage() -> PageNode {
        let behind = PageColumn(x: 0), front = PageColumn(x: 500, y: 300)
        let dialog = Rig.compose(front, thread: { [.group(Rig.messages(3, $0, body: 140))] })
        return Rig.web([.group([behind.text("Behindword Inbox (3 unread)"), .group([dialog])])])
    }

    /// 200 or more before the box, a thread; never the page behind.
    @Test func c13_aDialogWithAThreadNeverSendsThePageBehind() {
        Rig.expectScoped(Self.replyWindowPage(), holds: ["Dialogword", "Hi all,"] + (1...3).map(Rig.body), not: ["Behindword"], chip: .thread,
                         node: "dialog", "a dialog with a thread")
    }

    /// A share dialog over a page: its heading, `beside` (a pane, a list), then the message box under a label.
    static func shareDialogPage(_ beside: (PageColumn) -> PageNode) -> PageNode {
        let behind = PageColumn(x: 0), front = PageColumn(x: 500, y: 300), side = PageColumn(x: 1000, y: 300)
        let dialog = PageNode.landmark("AXApplicationDialog", label: "Share", id: "dialog", [
            front.heading("Dialogword Share this document"),
            beside(side),
            .group([front.text("Add a message"), front.field("AXTextArea", "Message", "Have a look", focused: true)]),
        ])
        return Rig.web([.group([behind.text("Behindword Project notes"), .group([dialog])])])
    }

    /// A pane inside the dialog, beside the box's branch, is left out; its text doesn't count toward the 200 (250 in it):
    /// the box's own pane.
    @Test(arguments: ["AXLandmarkComplementary", "AXTabPanel"])
    func c13_aPaneInsideTheDialogIsLeftOut(subrole: String) {
        let page = Self.shareDialogPage { .landmark(subrole, label: "Recent", [$0.text(about("Dialogside recent people", 250))]) }
        Rig.expectScoped(page, holds: ["Dialogword", "Add a message", "Have a look"], not: ["Behindword", "Dialogside"],
                         chip: .pane, node: "dialog", "a dialog with a \(subrole) beside the box")
    }

    /// A navigation list inside the dialog (people as links) is cut, and narrows nothing: the dialog.
    @Test func c13_aNavigationListInsideTheDialogIsCutAndNarrowsNothing() {
        let page = Self.shareDialogPage { column in column.links((1...8).map { "Dialogside\(two($0)) Person" }) }
        Rig.expectScoped(page, holds: ["Dialogword", "Add a message", "Have a look"], not: ["Behindword", "Dialogside"],
                         chip: .pane, node: "dialog", "a dialog with a navigation list beside the box")
    }

    /// A list of other things before a branch with a heading of its own, inside the dialog: anywhere else the branch
    /// would be the scope (C18); in a dialog no list narrows it: the dialog, the list in it (no pane: not navigation).
    @Test func c13_aListInsideTheDialogNarrowsNothing() {
        let behind = PageColumn(x: 0), front = PageColumn(x: 500, y: 300)
        let dialog = PageNode.landmark("AXApplicationDialog", label: "New chat", id: "dialog", [
            front.heading("Dialogword Start a chat"),
            .group([
                front.list((1...6).map { "Pickword\(two($0)) Ann" }),
                .group([front.heading("Pickedword Ann Example"), front.field("AXTextArea", "Message", "Hi", focused: true)]),
            ]),
        ])
        let page = Rig.web([.group([behind.text("Behindword Project notes"), .group([dialog])])])
        Rig.expectScoped(page, holds: ["Dialogword", "Pickword01", "Pickedword", "[field: Message] Hi"], not: ["Behindword"],
                         chip: .pane, node: "dialog", "a dialog with a list before a branch with a heading")
    }

    /// A dialog inside a dialog: the nearest.
    @Test func c13_theNearestDialogIsTaken() {
        let behind = PageColumn(x: 0), front = PageColumn(x: 500, y: 300)
        let page = Rig.web([.group([behind.text("Behindword Project notes"), .landmark("AXApplicationDialog", [
            front.text(about("Outerword Settings: notifications, privacy, members", 120)),
            .group([Rig.compose(front)]),
        ])])])
        Rig.expectScoped(page, holds: ["Dialogword", "Hi all,"], not: ["Behindword", "Outerword"], chip: .pane, node: "dialog",
                         "a compose dialog inside a settings dialog")
    }

    /// A frame between the dialog and the box: the dialog's rule doesn't apply; the frame is reached with no pane and no
    /// thread (C15): the frame, never the dialog's text around it.
    @Test func c13_c15_aFrameBetweenTheDialogAndTheBoxSendsTheFrame() {
        let behind = PageColumn(x: 0), front = PageColumn(x: 500, y: 300), inner = PageColumn(x: 500, y: 600)
        let page = Rig.web([.group([behind.text("Behindword Project notes"), .landmark("AXApplicationDialog", [
            front.heading("Dialogword Embedded comments"),
            .group([.frameArea([inner.heading("Widgetword Comments"),
                                .group([inner.field("AXTextArea", "Add a comment", Rig.draft, focused: true)])],
                               id: "frame", frame: CGRect(x: 500, y: 580, width: 600, height: 300))]),
        ])])])
        Rig.expectScoped(page, holds: ["Widgetword", Rig.draft], not: ["Behindword", "Dialogword"], chip: .pane, node: "frame",
                         "a frame in a dialog")
    }

    /// A thread inside a dialog, the dialog adding only its heading, the page behind it only a label: the dialog.
    @Test func c13_aThreadInADialogTakesTheDialog() {
        let behind = PageColumn(x: 0), front = PageColumn(x: 500, y: 300)
        let dialog = PageNode.landmark("AXApplicationDialog", label: "Reply", id: "dialog", [
            front.heading("Dialogword Reply to all"),
            .group(Rig.messages(3, front, body: 140) + [.landmark("AXLandmarkRegion", label: "Reply", [
                front.text("Replyword, reply to all"), Rig.box(front),
            ])]),
        ])
        let page = Rig.web([.group([behind.text("Behindword (3)"), .group([dialog])])])
        Rig.expectScoped(page, holds: ["Dialogword", Rig.draft] + (1...3).map(Rig.body), not: ["Behindword"],
                         chip: .thread, node: "dialog", "a thread in a dialog over a page adding a label")
    }

    struct DialogCase: Sendable, CustomTestStringConvertible {
        var name: String
        /// Sent: the dialog's own text beside the thread (C13: the dialog whole; D20: a wrapper's own heading).
        var holds: [String]
        /// Never sent: the page behind, a pane in the dialog.
        var not: [String]
        var beside: @Sendable (PageColumn) -> PageNode
        var testDescription: String { name }
    }

    static let dialogsAroundAThread: [DialogCase] = [
        DialogCase(name: "the dialog adding far more than a quarter (the original post it answers)", holds: ["Quoteword"],
                   not: ["Behindword"]) {
            $0.text(about("Quoteword Original post: we are choosing between three venues", 500))
        },
        DialogCase(name: "the dialog holding a pane beside the thread (a heading and a complementary landmark, B5)",
                   holds: ["Dialogword"], not: ["Behindword", "Dialogside"]) { column in
            .group([column.heading("Dialogword Reply to all"),
                    .landmark("AXLandmarkComplementary", label: "People", [column.text(about("Dialogside recent people", 250))])])
        },
    ]

    static func dialogAroundAThread(_ item: DialogCase) -> PageNode {
        let behind = PageColumn(x: 0), front = PageColumn(x: 500, y: 300)
        let dialog = PageNode.landmark("AXApplicationDialog", label: "Reply", id: "dialog", [
            item.beside(front),
            .group(Rig.messages(3, front, body: 140) + [.landmark("AXLandmarkRegion", label: "Reply", [
                front.text("Replyword, reply to all"), Rig.box(front),
            ])]),
        ])
        return Rig.web([.group([behind.text("Behindword Inbox (3 unread)"), .group([dialog])])])
    }

    /// A thread inside a dialog whose other content would stop the climb below the dialog anywhere else: the dialog
    /// whole, its panes cut, never the page behind (C13).
    @Test(arguments: dialogsAroundAThread)
    func c13_aThreadInADialogTakesTheDialogWhole(_ item: DialogCase) {
        Rig.expectScoped(Self.dialogAroundAThread(item), holds: [Rig.draft, "Replyword"] + (1...3).map(Rig.body) + item.holds,
                         not: item.not, chip: .thread, node: "dialog", item.name)
    }

    // MARK: - C15: web areas

    /// The page's own web area with no pane beside the branch, no list and no thread: nothing is scoped.
    static let wholePages: [PageScopeCase] = [
        PageScopeCase("a page with no panes and too little text") {
            let column = PageColumn(x: 400)
            return Rig.web([.group([
                column.heading("Formword Contact us"),
                column.text("Formintro We usually answer within a day."),
                .group([column.text("Your message"), column.field("AXTextArea", "Message", "", focused: true)]),
            ])])
        },
        PageScopeCase("a document editor in the page itself") {
            let top = PageColumn(x: 0, y: 50), sheet = PageColumn(x: 300, y: 300)
            return Rig.web([
                .group([top.text("Docword Project notes draft"), top.text("File Edit View Insert Format Tools Help"),
                        top.text("Last edit was seconds ago")]),
                PageNode(role: "AXToolbar", children: ["Undo", "Redo", "Bold", "Italic"].map { top.button($0) }),
                .group([.group([sheet.field("AXTextArea", "Document content", Suite.document, focused: true)])]),
            ])
        },
    ]

    static let document = (1...12).map { about("Docline\(two($0))", 150) }.joined(separator: "\n")

    @Test(arguments: wholePages)
    func c15_noPaneNoListAndNoThreadUpToThePageSendsTheVisiblePage(_ item: PageScopeCase) {
        let first = item.name.hasPrefix("a document") ? ["Docword", "Docline01"] : ["Formword", "Formintro"]
        Rig.expectAsBefore(item.page(), first: first, item.name)
    }

    /// A frame 1 px wide around the box is treated as absent: the page's own web area is reached with no pane and no
    /// thread, the visible page as before.
    @Test func c15_aFrameOnePixelWideIsNoFrame() {
        let column = PageColumn(x: 400), sheet = PageColumn(x: 400, y: 400)
        let page = Rig.web([.group([
            column.heading("Formword Contact us"),
            column.text("Formintro We usually answer within a day."),
            .group([.frameArea([.group([sheet.field("AXTextArea", "Message", "Hello", focused: true)])], id: "frame",
                               frame: CGRect(x: 400, y: 400, width: 1, height: 300))]),
        ])])
        Rig.expectAsBefore(page, first: ["Formword", "Formintro"], "a frame 1 px wide")
    }

    /// A frame holding 200 or more before the box, with no level inside it adding text of its own: the frame, a thread.
    @Test func c15_aFrameWithTwoHundredBeforeTheBoxIsAThread() {
        let column = PageColumn(x: 300), widget = PageColumn(x: 300, y: 900)
        let page = Rig.web([
            column.heading("Articleword Choosing a venue"),
            .group([.frameArea([
                widget.heading("Widgetword Comments"),
                widget.text(about("Comment01 Di:", 120)),
                widget.text(about("Comment02 Ed:", 120)),
                .group([widget.field("AXTextArea", "Add a comment", Rig.draft, focused: true)]),
            ], id: "frame", frame: CGRect(x: 300, y: 880, width: 800, height: 400))]),
        ])
        Rig.expectScoped(page, holds: ["Widgetword", "Comment01", "Comment02", Rig.draft], not: ["Articleword"], chip: .thread,
                         node: "frame", "a frame with 260 characters before its box")
    }

    /// A comment widget in a frame ("frame": a heading, two comments of 60 characters, the box) below an article in the
    /// page: the widget, never the article, "this pane".
    @Test func c15_aCommentWidgetInAFrameSendsTheFrame() {
        let column = PageColumn(x: 300), widget = PageColumn(x: 300, y: 900)
        let page = Rig.web([
            column.heading("Articleword Choosing a venue"),
            .group((1...4).map { column.text(about("Para\(two($0))", 160)) }),
            .group([.frameArea([
                widget.heading("Widgetword Comments"),
                .group([widget.text(about("Comment01 Di:", 60))]),
                .group([widget.text(about("Comment02 Ed:", 60))]),
                .group([widget.field("AXTextArea", "Add a comment", Rig.draft, focused: true)]),
            ], id: "frame", frame: CGRect(x: 300, y: 880, width: 800, height: 400))]),
        ])
        Rig.expectScoped(page, holds: ["Widgetword", "Comment01", "Comment02", Rig.draft], not: ["Articleword", "Para01"],
                         chip: .pane, node: "frame", "a comment widget in a frame")
    }

    /// A document editor whose box is alone in a frame of its own: the box's line alone after the title and the URL,
    /// "this pane"; the editor's menus, toolbar and ruler outside the frame are not sent. The line (D20): the box's label
    /// and its value (or the start of it: whether and where the value is clipped the list doesn't say).
    @Test func c15_aDocumentEditorInAFrameOfItsOwnSendsTheBoxsLineAlone() {
        let top = PageColumn(x: 0, y: 50), sheet = PageColumn(x: 300, y: 300)
        let page = Rig.web([
            .group([top.text("Docword Project notes draft"), top.text("Menuword File Edit View Insert Format Tools Help")]),
            PageNode(role: "AXToolbar", children: ["Undo", "Redo", "Bold", "Italic"].map { top.button($0) }),
            top.text("Rulerword 1 2 3 4 5 6 7"),
            .group([.frameArea([.group([sheet.field("AXTextArea", "Document content", Self.document, focused: true)])],
                               id: "frame")]),
        ])
        Rig.expectScoped(page, holds: ["[field: Document content] Docline01"],
                         not: ["Docword", "Menuword", "Rulerword", "Undo"], chip: .pane, node: "frame", "an editor in a frame")
        for limit in Rig.limits {
            let part = Rig.scopePart(Rig.front(page).text(limit: limit))
            #expect(!part.contains("\n"), "\(limit): more than the box's line: \(part)")
            let prefix = "★ [field: Document content] ", suffix = "   " + Rig.here
            #expect(part.hasPrefix(prefix) && part.hasSuffix(suffix), "\(limit): \(part)")
            let value = String(part.dropFirst(prefix.count).dropLast(suffix.count))
            let flat = Self.document.replacingOccurrences(of: "\n", with: " ")
            #expect(flat.hasPrefix(value.hasSuffix("…") ? String(value.dropLast()) : value), "\(limit): \(value)")
        }
    }

    /// A thread found inside a frame never grows past it: neither the page around the frame (a label) nor the frame's
    /// own level (a web area: C19) is added.
    @Test func c19_aThreadInAFrameNeverGrowsPastTheFrame() {
        let outside = PageColumn(x: 0, y: 50), column = PageColumn(x: 300, y: 300)
        let page = Rig.web([
            outside.text("Outsideword Example Forum"),
            .group([.frameArea([
                column.heading("Frameheadword Venue shortlist"),
                .group(Rig.messages(4, column) + [.landmark("AXLandmarkRegion", label: "Reply", [
                    column.text("Replyword, reply to all"), Rig.box(column),
                ])], id: "thread"),
            ], id: "frame")]),
        ])
        Rig.expectScoped(page, holds: (1...4).map(Rig.body) + [Rig.draft], not: ["Outsideword"], chip: .thread, node: "thread",
                         "a thread in a frame")
    }
}
