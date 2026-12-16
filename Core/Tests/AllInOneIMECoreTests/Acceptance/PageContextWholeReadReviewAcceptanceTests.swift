import CoreGraphics
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for SPEC-answer-gmail.md G2 (0.7.8/gmail-read), the cases the fix's review named, written by a
// separate agent (AGENTS.md rules 11 and 20). See PageContextGmailWholeEmailAcceptanceTests.swift for the seam
// (`readWhole`) and the Gmail pages; the chat pane with a long old message is in PageContextWholeReadChatAcceptanceTests.
//
// (2) A Gmail HTML email built from layout tables (a bank's or a shop's): the sender's header a table, the body a
//     wrapper holding nothing but nested tables, then Gmail's "[Message clipped]  View entire message" line. Scrolled
//     to its bottom, what goes starts with the message's start (sender, the body's first lines), the "…", then its end
//     nearest the box; never only the clipped line and the footer.
// (3) With nothing scrolled away in the box's thread, there is nothing to read again: no whole read is asked for (the
//     `readWhole` callback isn't called).
// (4) A whole read holding less before the box than what is on screen (the tree changed, a part came back empty): what
//     was on screen goes, as before.

enum TableMailRig {
    typealias Rig = PageScopeRig
    typealias Gmail = GmailThreadRig
    typealias Whole = GmailWholeRig

    static let clipped = ["[Message clipped]", "View entire message"]

    static func wrap(_ children: [PageNode], role: String = "AXGroup") -> PageNode { Gmail.wrap(children, role: role) }

    /// A layout table's row: one cell per piece, side by side.
    static func tableRow(_ pieces: [String], _ column: PageColumn) -> PageNode {
        wrap(Gmail.row(pieces, column).map { wrap([$0], role: "AXCell") }, role: "AXRow")
    }

    /// Where "to me" is: a line of its own under the header's table; the header table's second row (Gmail's header
    /// laid out as one table, the body then the message's only other child).
    enum Recipients: String, CaseIterable, Sendable, CustomTestStringConvertible {
        case ownLine = "\"to me\" a line of its own", inHeaderTable = "\"to me\" in the header's table"
        var testDescription: String { rawValue }
    }

    /// The notice as an HTML email: its header a table (sender, address, date; "to me" as `recipients` says), the body a
    /// wrapper holding nothing but an outer table holding an inner table of its paragraphs (a row each), then the
    /// clipped line.
    static func message(_ scroll: GmailScroll, recipients: Recipients, mail: GmailMail = Whole.notice) -> PageNode {
        let toMe = mail.recipients ?? ""
        let header: PageNode, rest: [PageNode]
        switch recipients {
        case .ownLine:
            header = wrap([tableRow(mail.head, scroll.next())], role: "AXTable")
            rest = [wrap(Gmail.row([toMe], scroll.next()))]
        case .inHeaderTable:
            header = wrap([tableRow(mail.head, scroll.next()), tableRow([toMe], scroll.next())], role: "AXTable")
            rest = []
        }
        let inner = wrap(mail.paragraphs.map { tableRow([$0], scroll.next()) }, role: "AXTable")
        let outer = wrap([wrap([wrap([inner], role: "AXCell")], role: "AXRow")], role: "AXTable")
        let body = wrap([wrap([outer]), wrap(Gmail.row(clipped, scroll.next()))])
        return wrap([header] + rest + [body])
    }

    /// Gmail's page: the subject, a list of the one message, the reply form after it; scrolled to the bottom (its last
    /// four paragraphs, the clipped line and the form on screen).
    static func page(_ recipients: Recipients = .ownLine, mail: GmailMail = Whole.notice) -> PageNode {
        let rows = 1 + 2 + mail.paragraphs.count + 1
        let scroll = GmailScroll(pinned: rows - 5)
        let heading = scroll.next().heading(Whole.subject)
        let list = Gmail.wrap([message(scroll, recipients: recipients, mail: mail)], role: "AXList",
                              subrole: "AXContentList")
        return Gmail.chrome([heading, wrap([list] + Gmail.replyForm(scroll.shown))])
    }
}

struct PageContextWholeReadReviewAcceptanceTests {
    typealias Rig = PageScopeRig
    typealias Whole = GmailWholeRig
    typealias Chat = ChatWholeRig

    // MARK: (2) an HTML email of layout tables

    @Test(arguments: TableMailRig.Recipients.allCases)
    func anEmailOfLayoutTablesGoesFromItsStart(_ recipients: TableMailRig.Recipients) throws {
        let page = TableMailRig.page(recipients)
        let before = try #require(Whole.onScreen(page).thread, "the fixture shows nothing on screen")
        #expect(!before.contains("Mailpara01 ") && before.contains("[Message clipped]"),
                "the fixture: its start on screen, or the clipped line not:\n\(before)")
        let context = Whole.context(page)
        let thread = try #require(context.thread, "no thread")
        #expect(thread.count <= Whole.most, "\(thread.count) characters")
        PageContextGmailWholeEmailAcceptanceTests().expectStartAndEnd(thread, endWhole: 2, "layout tables, \(recipients), the thread")
        let found = GmailLines(thread)
        let first = found.lines.first ?? ""
        #expect(first.contains(Whole.subject) || first.contains(Whole.notice.head[0]),
                "it starts with neither the subject nor the sender: \(first.prefix(60))")
        if let clip = found.line("[Message clipped]"), let start = found.line("Mailpara01 ") {
            #expect(start < clip, "the clipped line comes before the body's start")
        }
        let text = Whole.front(context, limit: Whole.onDevice)
        #expect(text.count <= Whole.onDevice, "\(text.count) characters at \(Whole.onDevice)")
        PageContextGmailWholeEmailAcceptanceTests().expectStartAndEnd(text, endWhole: 1, "layout tables, \(recipients), at 1500")
    }

    // MARK: (2b) a long email of short paragraphs (none of 200 characters)

    /// Fourteen paragraphs of about 150 characters (about 2100 in all with no paragraph of 200): the message's start is
    /// its header, not a paragraph long enough to look like a message of its own.
    static let shortParagraphs = GmailWholeRig.expanded(
        "Senderword Example Bank", address: "<alerts@bank.example.com>", date: "Dec 15, 2026, 7:02 AM (1 day ago)",
        GmailWholeRig.paragraphs("Mailpara", 14, length: 150))

    /// The email of short paragraphs scrolled to its bottom: its last four paragraphs and the form on screen.
    static func shortParagraphPage(_ holder: GmailThreadRig.Holder, nested: Bool) -> PageNode {
        let mail = PageContextWholeReadReviewAcceptanceTests.shortParagraphs
        return GmailWholeRig.page([mail], pinned: GmailWholeRig.scrolledToBottom([mail], shown: 4), holder: holder,
                                  nested: nested)
    }

    static let shortParagraphCases: [PageScopeCase] = [
        PageScopeCase("a list of one message, the form after it") { shortParagraphPage(.list, nested: false) },
        PageScopeCase("a list of one message, its paragraphs in two more groups") { shortParagraphPage(.list, nested: true) },
        PageScopeCase("the form inside the message's container") { shortParagraphPage(.lastMessage, nested: false) },
        PageScopeCase("the form inside the message's container, the paragraphs in two more groups") {
            shortParagraphPage(.lastMessage, nested: true)
        },
        PageScopeCase("the message beside the form, the paragraphs in two more groups") {
            shortParagraphPage(.siblings, nested: true)
        },
        PageScopeCase("layout-table rows, \"to me\" a line of its own") {
            TableMailRig.page(.ownLine, mail: PageContextWholeReadReviewAcceptanceTests.shortParagraphs)
        },
        PageScopeCase("layout-table rows, \"to me\" in the header's table") {
            TableMailRig.page(.inHeaderTable, mail: PageContextWholeReadReviewAcceptanceTests.shortParagraphs)
        },
    ]

    @Test(arguments: PageContextWholeReadReviewAcceptanceTests.shortParagraphCases)
    func aLongEmailOfShortParagraphsGoesFromItsStart(_ shape: PageScopeCase) throws {
        let mail = Self.shortParagraphs
        #expect(mail.paragraphs.allSatisfy { $0.count < 200 }, "the fixture has a paragraph of 200")
        #expect(mail.pieces.reduce(0) { $0 + $1.count + 1 } > Whole.most, "the fixture fits the budget")
        let page = shape.page()
        let before = try #require(Whole.onScreen(page).thread, "\(shape.name): nothing on screen")
        #expect(!before.contains("Mailpara01 ") && !before.contains(mail.head[0]),
                "\(shape.name): the fixture has its start on screen:\n\(before)")
        let context = Whole.context(page)
        let thread = try #require(context.thread, "\(shape.name): no thread")
        #expect(thread.count <= Whole.most, "\(shape.name): \(thread.count) characters")
        let check = PageContextGmailWholeEmailAcceptanceTests()
        check.expectStartAndEnd(thread, endWhole: 2, "\(shape.name), the thread", mail: mail)
        let first = GmailLines(thread).lines.first ?? ""
        #expect(first.contains(Whole.subject) || first.contains(mail.head[0]),
                "\(shape.name): it starts with neither the subject nor the sender: \(first.prefix(60))")
        #expect(thread.contains(mail.paragraphs[1]), "\(shape.name): the second paragraph isn't in it in full")
        let text = Whole.front(context, limit: Whole.onDevice)
        #expect(text.count <= Whole.onDevice, "\(shape.name): \(text.count) characters at \(Whole.onDevice)")
        check.expectStartAndEnd(text, endWhole: 1, "\(shape.name), at \(Whole.onDevice)", mail: mail)
    }

    // MARK: (3) nothing scrolled away: no whole read

    /// Whether every element with a frame in `node` is on screen (in the window, more than 1 point high).
    func allOnScreen(_ node: PageNode) -> Bool {
        let shown = node.frame.map { $0.height > 1 && $0.intersects(Rig.window) } ?? true
        return shown && node.children.allSatisfy(allOnScreen)
    }

    static let onScreenPages: [PageScopeCase] = [
        PageScopeCase("a short email, a list of one message") { GmailWholeRig.page([GmailWholeRig.short], pinned: 0) },
        PageScopeCase("a short email beside the form") {
            GmailWholeRig.page([GmailWholeRig.short], pinned: 0, holder: .siblings)
        },
        PageScopeCase("a chat of six messages") { ChatWholeRig.page(count: 6, pinned: 0) },
    ]

    @Test(arguments: PageContextWholeReadReviewAcceptanceTests.onScreenPages)
    func nothingScrolledAwayAsksForNoWholeRead(_ shape: PageScopeCase) throws {
        let page = shape.page()
        #expect(allOnScreen(page), "\(shape.name): the fixture has something off screen")
        let full = WholeRead.reader(page)
        var asked: [Int] = []
        let context = PageContext.make(page: page, url: Rig.url, title: Whole.title, selection: nil, viewport: Rig.window) {
            asked.append($0)
            return full($0)
        }
        #expect(context.scoped && context.thread != nil, "\(shape.name): no thread")
        #expect(asked.isEmpty, "\(shape.name): a whole read was asked for (hops \(asked)) with nothing off screen")
    }

    /// The other side: with the email's start scrolled away, the whole read is asked for.
    @Test func somethingScrolledAwayAsksForTheWholeRead() {
        let page = Whole.longNotice()
        var asked = 0
        _ = PageContext.make(page: page, url: Rig.url, title: Whole.title, selection: nil, viewport: Rig.window) { _ in
            asked += 1
            return nil
        }
        #expect(asked > 0, "no whole read asked for with the email's start scrolled away")
    }

    // MARK: (4) a whole read with less before the box than on screen

    /// `node` with every static text whose words hold `words` left out (the way to the box kept).
    static func without(_ words: String, in node: PageNode) -> PageNode {
        var node = node
        node.children = node.children.filter { !($0.role == "AXStaticText" && ($0.value ?? "").contains(words)) }
            .map { without(words, in: $0) }
        return node
    }

    /// `node` with only the way to the box.
    static func wayOnly(_ node: PageNode) -> PageNode {
        var node = node
        node.children = node.children.filter { WholeRead.wayToBox(in: $0) != nil }.map(wayOnly)
        return node
    }

    static let smallerReads: [(String, @Sendable (PageNode) -> PageNode)] = [
        ("the message's paragraphs came back empty", { without("Mailpara", in: $0) }),
        ("only the way to the box came back", { wayOnly($0) }),
    ]

    @Test(arguments: [0, 1])
    func aWholeReadWithLessBeforeTheBoxGivesWhatWasOnScreen(_ which: Int) throws {
        let (what, change) = Self.smallerReads[which]
        let page = Whole.longNotice()
        let full = WholeRead.reader(page)
        let before = Whole.onScreen(page)
        let old = try #require(before.thread)
        let now = Whole.context(page) { hops in full(hops).map(change) }
        #expect(now.thread == old, "\(what): not what was on screen:\n\(now.thread ?? "nil")")
        #expect(now.threadBox == before.threadBox, "\(what): the box's place changed")
        for limit in Rig.limits {
            #expect(Whole.front(now, limit: limit) == Whole.front(before, limit: limit), "\(what): limit \(limit) changed")
        }
        #expect(old.contains(Whole.notice.paragraphs[13]), "the fixture: the footer isn't on screen")
    }
}
