import CoreGraphics
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for the owner's report of 2026-12-16 (0.7.8/gmail-read, SPEC-answer-gmail.md G2), written from the
// spec by a separate agent (AGENTS.md rules 11 and 20).
//
// Gmail in Chrome, a long single email open, scrolled to its bottom, the caret in the reply box ("Message Body") under
// it: "@ 总结这个" sent only the email's footer, what was on screen. Required: the window-in-front text holds the
// message's body from its start, scrolled out of view or not, within the existing budget (the thread at most 2000
// characters; the request's own limit, 1500 for the on-device model); where the budget cuts, the message's start and
// the part nearest the reply box are kept (a line "…" between them), not only its end. In a thread, the latest message
// in full; the older ones are cut first.
//
// How the shell hands the page over (the seam these tests drive): `PageContext.make` gets the page as read on screen
// and a `readWhole` callback, the node `hops` levels above the box on its way read again whole (Chrome keeps what is
// scrolled away in its tree, pinned to the window's top edge, 1 point high). Here the page is the whole tree (the
// on-screen read leaves out the pinned elements by their frames, as the earlier Gmail tests do), and `readWhole` hands
// back the same tree's node `hops` levels above the box (`WholeRead.reader`), or, for a read that failed or stopped
// before the box, nil or a tree cut short. The pages are built as PageContextGmailThreadAcceptanceTests' are
// (FrontContextPageScopeRig.swift): AX roles, `role=list` an AXList of subrole AXContentList, a container's frame
// around its children. Every paragraph starts with a word of its own ("Mailpara01", …), so a check can tell what of
// the message was kept. All names and text are invented.

/// How the shell reads a message box's thread again whole, as a test stands in for it.
enum WholeRead {
    /// The indices from `node` down to the focused field.
    static func wayToBox(in node: PageNode) -> [Int]? {
        if node.focused && PageNode.fieldRoles.contains(node.role) { return [] }
        for (index, child) in node.children.enumerated() {
            if let below = wayToBox(in: child) { return [index] + below }
        }
        return nil
    }

    /// The node `hops` levels above the box, read whole: everything below it, scrolled away or not.
    static func reader(_ page: PageNode) -> @Sendable (Int) -> PageNode? {
        let way = wayToBox(in: page) ?? []
        return { hops in
            guard hops >= 0, hops <= way.count else { return nil }
            return way.prefix(way.count - hops).reduce(page) { $0.children[$1] }
        }
    }

    /// A whole read that stops after `count` elements (in the tree's order), as one out of time or elements does.
    static func cutShort(_ node: PageNode, after count: Int) -> PageNode? {
        var left = count
        func take(_ node: PageNode) -> PageNode? {
            guard left > 0 else { return nil }
            left -= 1
            var kept = node
            kept.children = []
            for child in node.children {
                guard let read = take(child) else { break }
                kept.children.append(read)
            }
            return kept
        }
        return take(node)
    }

    /// The number of elements before the box in the tree's order.
    static func elementsBeforeBox(_ node: PageNode) -> Int? {
        var count = 0
        func walk(_ node: PageNode) -> Bool {
            if node.focused && PageNode.fieldRoles.contains(node.role) { return true }
            count += 1
            return node.children.contains { walk($0) }
        }
        return walk(node) ? count : nil
    }
}

/// A row counter for a page scrolled down: the first `pinned` rows are scrolled away above the window (pinned to its
/// top edge, 1 point high, as Chrome reports them), the rest on screen from the top down.
final class GmailScroll {
    let pinned: Int
    private(set) var rows = 0
    let away = PageColumn.pinned(x: 400)
    let shown = PageColumn(x: 400, y: 60)

    init(pinned: Int) { self.pinned = pinned }

    /// The column of the next row.
    func next() -> PageColumn {
        defer { rows += 1 }
        return rows < pinned ? away : shown
    }
}

/// One Gmail message: collapsed (one row: sender, snippet, date) or expanded (its header's row, "to me", its paragraphs).
struct GmailMail: Sendable {
    var head: [String]
    var recipients: String?
    var paragraphs: [String]

    var pieces: [String] { head + (recipients.map { [$0] } ?? []) + paragraphs }
    var collapsed: Bool { recipients == nil }
    /// The rows it takes on the page.
    var rows: Int { collapsed ? 1 : 2 + paragraphs.count }
}

enum GmailWholeRig {
    typealias Rig = PageScopeRig
    typealias Gmail = GmailThreadRig

    static let subject = "Subjectword Your December statement is ready"
    /// The tab's title as Gmail sets it: the subject first.
    static let title = "\(subject) - ann@example.com - Example Mail"
    static let boxLine = "[field: \(Gmail.boxLabel)]"
    /// The most of the thread that goes.
    static let most = 2000
    /// The on-device model's request limit.
    static let onDevice = 1500

    /// `count` paragraphs of about `length` characters, "<word>01" … first; the first says "Start<word>", the last ends
    /// "End<word>".
    static func paragraphs(_ word: String, _ count: Int, length: Int) -> [String] {
        (1...count).map { number in
            let start = number == 1 ? "\(word)\(two(number)) Start\(word) Hi Ann, here is what changed on your account"
                : "\(word)\(two(number)) The details of this part of the notice follow in plain words"
            return number == count ? Gmail.spanning(start, "Thanks for banking with us", "End\(word)", length)
                : about(start, length)
        }
    }

    static func expanded(_ sender: String, address: String, date: String, _ paragraphs: [String]) -> GmailMail {
        GmailMail(head: [sender, address, date], recipients: "to me", paragraphs: paragraphs)
    }

    static func collapsed(_ word: String, sender: String, date: String) -> GmailMail {
        GmailMail(head: [sender, Gmail.spanning("Start\(word)", "Thanks, all noted on my side for the plan", "End\(word)", 90),
                         date], recipients: nil, paragraphs: [])
    }

    /// The long single email (a bank's notice): its header, "to me", fourteen paragraphs of about 240 characters (about
    /// 3400 in all), the last its footer.
    static let notice = expanded("Senderword Example Bank", address: "<alerts@bank.example.com>",
                                 date: "Dec 15, 2026, 7:02 AM (1 day ago)", paragraphs("Mailpara", 14, length: 240))
    /// A short email: three paragraphs of about 150 characters.
    static let short = expanded("Senderword Example Bank", address: "<alerts@bank.example.com>",
                                date: "Dec 15, 2026, 7:02 AM (1 day ago)", paragraphs("Shortpara", 3, length: 150))

    /// What holds the messages and the reply form, as GmailThreadRig's `Holder`: a list of the messages (Gmail's, even
    /// for one mail), the form after it; the messages side by side, the form after them; the form inside the last
    /// message's container.
    typealias Holder = GmailThreadRig.Holder

    static func row(_ pieces: [String], _ column: PageColumn) -> [PageNode] { Gmail.row(pieces, column) }

    static func wrap(_ children: [PageNode], role: String = "AXGroup", subrole: String? = nil) -> PageNode {
        Gmail.wrap(children, role: role, subrole: subrole)
    }

    /// A message's node, its rows on `scroll`'s columns; `nested`: its paragraphs inside two more groups; `after`: the
    /// reply form inside its container.
    static func node(_ mail: GmailMail, _ scroll: GmailScroll, nested: Bool,
                     after: (PageColumn) -> [PageNode] = { _ in [] }) -> PageNode {
        if mail.collapsed { return wrap(row(mail.head, scroll.next())) }
        let head = row(mail.head, scroll.next())
        let line = head.first?.frame ?? .zero
        let buttons = ["Reply", "More message options"].enumerated().map { index, label in
            PageNode(role: "AXButton", label: label,
                     frame: CGRect(x: 1300 + CGFloat(index) * 40, y: line.minY, width: 32, height: line.height))
        }
        let recipients = wrap(row([mail.recipients ?? ""], scroll.next()))
        let paragraphs = mail.paragraphs.map { wrap(row([$0], scroll.next())) }
        let body = nested ? wrap([wrap([wrap(paragraphs)])]) : wrap(paragraphs)
        return wrap([wrap(head + buttons), recipients, body] + after(scroll.shown))
    }

    /// The Gmail page with `mails` open (oldest first), the caret in the reply box under the last; the subject's
    /// heading and the first `pinned` rows (the heading is the first, then each message's) scrolled away.
    static func page(_ mails: [GmailMail], pinned: Int, holder: Holder = .list, nested: Bool = false) -> PageNode {
        let scroll = GmailScroll(pinned: pinned)
        let heading = scroll.next().heading(subject)
        let older = mails.dropLast().map { node($0, scroll, nested: nested) }
        guard let last = mails.last else { return Gmail.chrome([heading]) }
        let thread: [PageNode]
        switch holder {
        case .list:
            let list = wrap(older + [node(last, scroll, nested: nested)], role: "AXList", subrole: "AXContentList")
            thread = [list] + Gmail.replyForm(scroll.shown)
        case .siblings:
            thread = older + [node(last, scroll, nested: nested)] + Gmail.replyForm(scroll.shown)
        case .lastMessage:
            let open = node(last, scroll, nested: nested, after: { Gmail.replyForm($0) })
            thread = older + [open]
        }
        return Gmail.chrome([heading, wrap(thread)])
    }

    /// Every row of `mails` but the last `shown` paragraphs of the last one scrolled away (the heading's row first).
    static func scrolledToBottom(_ mails: [GmailMail], shown: Int) -> Int {
        1 + mails.reduce(0) { $0 + $1.rows } - shown
    }

    /// The long notice scrolled to its bottom: its last four paragraphs and the reply form on screen.
    static func longNotice(_ holder: Holder = .list, nested: Bool = false) -> PageNode {
        page([notice], pinned: scrolledToBottom([notice], shown: 4), holder: holder, nested: nested)
    }

    static let longCases: [PageScopeCase] = [
        PageScopeCase("a list of one message, the form after it (Gmail's)") { longNotice() },
        PageScopeCase("a list of one message, its paragraphs inside two more groups") { longNotice(nested: true) },
        PageScopeCase("the message beside the form") { longNotice(.siblings) },
        PageScopeCase("the form inside the message's container") { longNotice(.lastMessage) },
    ]

    // MARK: Reading it

    /// The page's context as the shell makes it now: the box's thread read whole through `readWhole`.
    static func context(_ page: PageNode, readWhole: ((Int) -> PageNode?)? = nil) -> PageContext {
        PageContext.make(page: page, url: Rig.url, title: title, selection: nil, viewport: Rig.window,
                         readWhole: readWhole ?? WholeRead.reader(page))
    }

    /// The page's context from what is on screen alone: as before the whole read.
    static func onScreen(_ page: PageNode) -> PageContext {
        PageContext.make(page: page, url: Rig.url, title: title, selection: nil, viewport: Rig.window)
    }

    static func front(_ context: PageContext, limit: Int) -> String {
        FrontContext(app: Rig.app, source: .page(context)).text(limit: limit)
    }
}

/// Where pieces are in a text's lines.
struct GmailLines {
    let text: String
    let lines: [String]

    init(_ text: String) { (self.text, lines) = (text, text.components(separatedBy: "\n")) }

    func has(_ words: String) -> Bool { text.contains(words) }
    /// The first line holding `words`.
    func line(_ words: String) -> Int? { lines.firstIndex { $0.contains(words) } }
    /// The line that is "…" alone (the cut between a message's start and its end).
    var cut: Int? { lines.firstIndex { $0.trimmingCharacters(in: .whitespaces) == "…" } }
    func count(_ words: String) -> Int { text.components(separatedBy: words).count - 1 }
}

struct PageContextGmailWholeEmailAcceptanceTests {
    typealias Rig = PageScopeRig
    typealias Whole = GmailWholeRig

    /// Checks that `text` holds the long notice's start (its sender, "to me", its first paragraph in full) and its end
    /// nearest the box (its last paragraphs in full, `endWhole` of them), a line "…" between, then the box, in that
    /// order, each paragraph at most once.
    func expectStartAndEnd(_ text: String, endWhole: Int, _ name: String, mail: GmailMail = GmailWholeRig.notice,
                           sourceLocation: SourceLocation = #_sourceLocation) {
        let found = GmailLines(text)
        let markers = (1...mail.paragraphs.count).map { "Mailpara\(two($0)) " }
        let seen = "in it: \(markers.filter(found.has)); \(text.count) characters"
        var failed = false
        func check(_ ok: Bool, _ what: String) {
            failed = failed || !ok
            #expect(ok, "\(name): \(what) [\(seen)]", sourceLocation: sourceLocation)
        }
        check(found.has(mail.head[0]), "the sender's line isn't in it")
        check(found.has(mail.paragraphs[0]), "the first paragraph isn't in it in full")
        for paragraph in mail.paragraphs.suffix(endWhole) {
            check(found.has(paragraph), "\(paragraph.prefix(10)) (the end, nearest the box) isn't in it in full")
        }
        check(found.has(Whole.boxLine) && found.has(Rig.here), "the box's line isn't in it")
        check(found.cut != nil, "no line \"…\" between the start and the end")
        for marker in markers { check(found.count(marker) <= 1, "\(marker)is in it more than once") }
        let order = [found.line(mail.head[0]), found.line("Mailpara01 "), found.cut,
                     found.line(String(mail.paragraphs[mail.paragraphs.count - 1].prefix(10))), found.line(Rig.here)]
        if order.allSatisfy({ $0 != nil }) {
            let lines = order.compactMap { $0 }
            check(lines == lines.sorted() && Set(lines).count == lines.count,
                  "not in the order sender, first paragraph, \"…\", footer, box (lines \(lines))")
        }
        if failed { Issue.record("\(name): what went:\n\(text)", sourceLocation: sourceLocation) }
    }

    // MARK: (a) a long single email scrolled to its bottom

    /// The thread holds the notice from its start (sender, first paragraph) and its end nearest the box, "…" between,
    /// at most 2000 characters; the window-in-front text (a cloud model's limit) holds all of it.
    @Test(arguments: GmailWholeRig.longCases)
    func aLongEmailScrolledToItsBottomGoesFromItsStart(_ shape: PageScopeCase) throws {
        let context = Whole.context(shape.page())
        #expect(context.scoped, "\(shape.name): not scoped")
        let thread = try #require(context.thread, "\(shape.name): no thread taken")
        #expect(thread.count <= Whole.most, "\(shape.name): the thread is \(thread.count) characters")
        expectStartAndEnd(thread, endWhole: 2, "\(shape.name), the thread")
        let front = Whole.front(context, limit: 4000)
        #expect(front.contains(thread), "\(shape.name): the window-in-front text doesn't hold the whole thread")
        #expect(front.contains(Whole.subject), "\(shape.name): the subject isn't in the window-in-front text")
    }

    /// A long email that fits the budget once read whole (about 1100 characters, its top scrolled away): all of it, no
    /// "…".
    @Test func anEmailThatFitsGoesWholeWithNoCut() throws {
        let mail = Whole.expanded("Senderword Example Bank", address: "<alerts@bank.example.com>", date: "Dec 15",
                                  Whole.paragraphs("Mailpara", 6, length: 170))
        let page = Whole.page([mail], pinned: Whole.scrolledToBottom([mail], shown: 2))
        let thread = try #require(Whole.context(page).thread)
        let found = GmailLines(thread)
        let lacking = mail.pieces.filter { !found.has($0) }.map { String($0.prefix(12)) }
        #expect(lacking.isEmpty, "lacking \(lacking):\n\(thread)")
        #expect(found.cut == nil, "a \"…\" in an email that fits:\n\(thread)")
        // Before: only what was on screen (its last two paragraphs).
        let before = try #require(Whole.onScreen(page).thread)
        #expect(!before.contains("Mailpara01 "), "the fixture: its start was on screen")
    }

    // MARK: (b) a short email on screen: as before

    @Test(arguments: [GmailThreadRig.Holder.list, .siblings, .lastMessage])
    func aShortEmailOnScreenGoesAsBefore(_ holder: GmailThreadRig.Holder) throws {
        let page = Whole.page([Whole.short], pinned: 0, holder: holder)
        let now = Whole.context(page), before = Whole.onScreen(page)
        let thread = try #require(now.thread, "\(holder): no thread")
        #expect(thread == before.thread, "\(holder): the thread changed:\nnow:\n\(thread)\nbefore:\n\(before.thread ?? "nil")")
        #expect(now.threadBox == before.threadBox, "\(holder): the box's place changed")
        #expect(now.threadPane == before.threadPane && now.scoped == before.scoped, "\(holder): scope changed")
        for limit in Rig.limits {
            #expect(Whole.front(now, limit: limit) == Whole.front(before, limit: limit), "\(holder): limit \(limit) changed")
        }
        let found = GmailLines(thread)
        #expect(Whole.short.pieces.allSatisfy(found.has), "\(holder): not all of the email:\n\(thread)")
        #expect(found.cut == nil, "\(holder): a \"…\" in a short email")
    }

    // MARK: (c) a thread: the latest message in full, the older ones cut first

    static let olderMails = [Whole.collapsed("one", sender: "Mira Example", date: "Dec 2"),
                             Whole.collapsed("two", sender: "me", date: "Dec 5"),
                             Whole.collapsed("three", sender: "Tobin Example", date: "Dec 8"),
                             Whole.expanded("Tobin Example", address: "<tobin@example.com>", date: "Dec 12",
                                            Whole.paragraphs("Fourpara", 5, length: 140))]
    static let olderMarkers = ["Startone", "Endone", "Starttwo", "Endtwo", "Startthree", "Endthree", "Fourpara01 ",
                               "Fourpara05 "]

    /// The latest message (about 1500 characters) fits: every piece of it, no "…", the oldest gone first.
    @Test(arguments: [GmailThreadRig.Holder.list, .siblings])
    func inAThreadTheLatestMessageGoesInFull(_ holder: GmailThreadRig.Holder) throws {
        let latest = Whole.expanded("Senderword Example Bank", address: "<alerts@bank.example.com>", date: "Dec 15",
                                    Whole.paragraphs("Mailpara", 6, length: 230))
        let mails = Self.olderMails + [latest]
        // Scrolled to the bottom: the latest's header, "to me" and first two paragraphs away with all before them.
        let page = Whole.page(mails, pinned: Whole.scrolledToBottom(mails, shown: 4), holder: holder)
        let thread = try #require(Whole.context(page).thread, "\(holder): no thread")
        let found = GmailLines(thread)
        #expect(thread.count <= Whole.most, "\(holder): \(thread.count) characters")
        let lacking = latest.pieces.filter { !found.has($0) }.map { String($0.prefix(12)) }
        #expect(lacking.isEmpty, "\(holder): the latest message lacks \(lacking):\n\(thread)")
        #expect(found.cut == nil, "\(holder): a \"…\" though the latest message fits:\n\(thread)")
        #expect(!found.has("Startone") && !found.has("Fourpara01 "),
                "\(holder): an older message's start is in it, not cut first:\n\(thread)")
        #expect(found.has(Whole.boxLine), "\(holder): no box line")
        // The oldest go first: an older message's marker only with every later one's.
        let present = Self.olderMarkers.map(found.has)
        if let first = present.firstIndex(of: true) {
            #expect(present[first...].allSatisfy { $0 }, "\(holder): older parts kept out of order: \(present)")
        }
    }

    /// The latest message over the budget (about 3400 characters): its start and its end nearest the box, "…" between;
    /// nothing of the older messages (they go first).
    @Test(arguments: [GmailThreadRig.Holder.list, .siblings])
    func inAThreadALatestMessageTooLongKeepsItsStartAndEnd(_ holder: GmailThreadRig.Holder) throws {
        let mails = Self.olderMails + [Whole.notice]
        let page = Whole.page(mails, pinned: Whole.scrolledToBottom(mails, shown: 4), holder: holder)
        let thread = try #require(Whole.context(page).thread, "\(holder): no thread")
        #expect(thread.count <= Whole.most, "\(holder): \(thread.count) characters")
        expectStartAndEnd(thread, endWhole: 2, "\(holder)")
        let older = Self.olderMarkers.filter { thread.contains($0) }
        #expect(older.isEmpty, "\(holder): older messages kept before the latest's middle: \(older)")
    }

    // MARK: (d) the whole read fails or stops before the box: what was on screen

    @Test(arguments: GmailWholeRig.longCases)
    func aWholeReadThatFailsGivesWhatWasOnScreen(_ shape: PageScopeCase) throws {
        let page = shape.page()
        let before = Whole.onScreen(page)
        let old = try #require(before.thread, "\(shape.name): the fixture shows nothing on screen")
        #expect(!old.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        let full = WholeRead.reader(page)
        var reads: [(String, (Int) -> PageNode?)] = [("no read at all", { _ in nil })]
        // Stopped after the first element, a few, half of those before the box, all of those before it.
        for (what, share) in [("1 element", 0.0), ("3 elements", -3.0), ("half the way", 0.5), ("just before the box", 1.0)] {
            reads.append(("a read stopped after \(what)", { hops in
                guard let node = full(hops), let before = WholeRead.elementsBeforeBox(node) else { return nil }
                let count = share < 0 ? Int(-share) : max(1, Int(Double(before) * share))
                return WholeRead.cutShort(node, after: min(count, before))
            }))
        }
        // The tree changed meanwhile: the box no longer focused.
        reads.append(("a read with the box no longer focused", { hops in
            guard var node = full(hops) else { return nil }
            func unfocus(_ node: inout PageNode) {
                node.focused = false
                for index in node.children.indices { unfocus(&node.children[index]) }
            }
            unfocus(&node)
            return node
        }))
        for (what, read) in reads {
            let now = Whole.context(page, readWhole: read)
            if let node = (0...12).lazy.compactMap({ read($0) }).first {
                #expect(WholeRead.wayToBox(in: node) == nil, "\(shape.name), \(what): the fixture reached the box")
            }
            #expect(now.scoped, "\(shape.name), \(what): not scoped")
            #expect(now.thread == old, "\(shape.name), \(what): not what was on screen:\n\(now.thread ?? "nil")")
            #expect(now.threadBox == before.threadBox, "\(shape.name), \(what): the box's place changed")
            for limit in Rig.limits {
                let text = Whole.front(now, limit: limit)
                #expect(text == Whole.front(before, limit: limit), "\(shape.name), \(what): limit \(limit) changed")
                #expect(text.contains(Whole.notice.paragraphs[13]), "\(shape.name), \(what): the footer isn't in it")
            }
        }
    }

    // MARK: (f) the on-device cut keeps the start too

    @Test(arguments: GmailWholeRig.longCases)
    func theOnDeviceCutKeepsTheStartToo(_ shape: PageScopeCase) throws {
        let context = Whole.context(shape.page())
        let text = Whole.front(context, limit: Whole.onDevice)
        #expect(text.count <= Whole.onDevice, "\(shape.name): \(text.count) characters")
        #expect(text.hasPrefix(Whole.title), "\(shape.name): it doesn't start with the title")
        expectStartAndEnd(text, endWhole: 1, "\(shape.name), at \(Whole.onDevice)")
    }

    /// The fixture is the reported one: the notice is over the budget; what is on screen is its end alone, under 1500
    /// characters, without its sender or first paragraph; read whole, its start would fit in half the budget.
    @Test func theNoticeIsOverTheBudgetAndItsStartIsScrolledAway() throws {
        let size = Whole.notice.pieces.reduce(0) { $0 + $1.count + 1 }
        #expect(size > Whole.most + 1000, "\(size) characters")
        for shape in Whole.longCases {
            let old = try #require(Whole.onScreen(shape.page()).thread, "\(shape.name)")
            #expect(old.count < Whole.onDevice, "\(shape.name): \(old.count) characters on screen")
            #expect(!old.contains(Whole.notice.head[0]) && !old.contains("Mailpara01 ") && !old.contains("Mailpara10 "),
                    "\(shape.name): the start is on screen:\n\(old)")
            #expect(old.contains(Whole.notice.paragraphs[13]), "\(shape.name): the footer isn't on screen")
        }
        let head = Whole.notice.head.joined(separator: " ").count + 6 + Whole.notice.paragraphs[0].count
        #expect(head < Whole.onDevice / 2 - 200, "the start is \(head) characters")
    }
}
