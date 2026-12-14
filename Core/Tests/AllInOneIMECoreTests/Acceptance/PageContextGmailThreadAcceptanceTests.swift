import CoreGraphics
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for the owner's report of 2026-12-14 (0.7.8/gmail-thread), written from the report and README's
// design only by a separate agent (AGENTS.md rules 11 and 20), without reading the implementation or its own tests.
//
// Gmail in Chrome, a conversation of five messages open, the caret in the reply box at the bottom: the three older
// messages collapsed by Gmail (a row each: sender, a one-line snippet, date), the fourth expanded (a long letter, about
// 1300 characters with its signature and a footer), the fifth (the user's own reply) expanded, about 300 characters,
// then the reply box. `@reply` answered the first message: the thread sent held the top of the conversation (the
// collapsed snippets) and not the latest messages. README: with the caret in a message or reply box, "only that box's
// thread, its latest part"; the thread is at most 2000 characters, so what is cut is the oldest end, never the part
// nearest the box.
//
// The pages are trees as Chrome's Accessibility API reports Gmail (see FrontContextPageScopeRig.swift): AX roles, ARIA
// landmarks as an AXGroup's subrole, `role=list` as an AXList of subrole AXContentList, frames on the screen (top-left
// origin), a container's frame around its children, an element scrolled above the window pinned to its top edge 1
// point high. Each message's text starts and ends with words of its own ("Startfour" … "Endfour"), so a check can tell
// what of it was kept. All names and text are invented.

/// One message of the conversation as Gmail shows it.
struct GmailThreadMessage: Sendable {
    var start: String
    var end: String
    /// Collapsed: its one row (sender, snippet, date side by side). Expanded: its header's first row (sender, address,
    /// date).
    var head: [String]
    /// Expanded: the line under the header ("to me"), then the body's paragraphs, top down. Collapsed: none.
    var lines: [String] = []

    var pieces: [String] { head + lines }
}

/// The Gmail page with the conversation open and the caret in the reply box.
enum GmailThreadRig {
    typealias Rig = PageScopeRig

    /// What holds the messages and the reply form: one group, the messages side by side and the form after them; a list
    /// of the messages, the form after it; one group, the form inside the last message's container.
    enum Holder: Sendable { case siblings, list, lastMessage }
    /// What holds an expanded message's paragraphs: its body's group alone; two more groups around it; a frame (an
    /// AXGroup holding an AXWebArea with its own frame).
    enum Body: Sendable { case plain, nestedGroups, frameArea }

    static let subject = "Signed venue contract for the spring offsite"
    static let to = "To: Tobin Example"
    static let draft = "Sounds good,"
    static let boxLabel = "Message Body"
    /// The most of the thread that goes (README, D21).
    static let most = 2000

    /// `start` and `words`, filler, `end` last: about `count` characters.
    static func spanning(_ start: String, _ words: String, _ end: String, _ count: Int) -> String {
        about("\(start) \(words)", count - end.count - 1) + " " + end
    }

    static func collapsed(_ start: String, _ end: String, sender: String, words: String, date: String) -> GmailThreadMessage {
        GmailThreadMessage(start: start, end: end, head: [sender, spanning(start, words, end, 90), date])
    }

    static let first = collapsed("Startone", "Endone", sender: "Mira Example",
                                 words: "Hi all, here is the shortlist of three venues for the offsite.", date: "Dec 2")
    static let second = collapsed("Starttwo", "Endtwo", sender: "me",
                                  words: "Thanks Mira, the lake house looks best, can we ask for dates?", date: "Dec 5")
    static let third = collapsed("Startthree", "Endthree", sender: "Tobin Example",
                                 words: "Hello Ann, both days are free; a draft contract follows.", date: "Dec 8")
    /// The long letter: about 1300 characters with its signature and footer.
    static let fourth = GmailThreadMessage(
        start: "Startfour", end: "Endfour",
        head: ["Tobin Example", "<tobin@example.com>", "Dec 12, 2026, 4:05 PM (2 days ago)"],
        lines: [
            "to me",
            about("Startfour Hi Ann, thanks for your patience while we sorted out the last details of the booking.", 200),
            about("Fourtwo The hall is reserved for both days, and the terrace is yours for the evening reception.", 200),
            about("Fourthree Catering sends the final menu next week; dietary needs go to them directly.", 200),
            about("Fourfour Parking is free for guests, and a shuttle from the station runs every half hour.", 200),
            about("Fourfive The deposit is due by the end of the month; the invoice follows in a separate email.", 200),
            about("Foursix Let me know if anything in the contract needs another look before you sign it.", 160),
            "Best regards,",
            "Tobin Example",
            "Venue coordinator, Example Events",
            "Example Events, 1 Example Way, Exampletown. You received this email because you booked with us. Endfour",
        ])
    /// The user's own reply: about 300 characters.
    static let fifth = GmailThreadMessage(
        start: "Startfive", end: "Endfive",
        head: ["Ann Example", "<ann@example.com>", "Dec 13, 2026, 9:30 AM (1 day ago)"],
        lines: [
            "to Tobin",
            about("Startfive Hi Tobin, thank you, this all looks right to me and to the team.", 150),
            about("Fivetwo I will sign the contract tomorrow and send it back together with the deposit.", 140) + " Endfive",
        ])
    /// Oldest first.
    static let messages = [first, second, third, fourth, fifth]

    // MARK: The page

    /// Text pieces side by side on the column's next row.
    static func row(_ pieces: [String], _ column: PageColumn) -> [PageNode] {
        let frame = column.next(), width = frame.width / CGFloat(max(pieces.count, 1))
        return pieces.enumerated().map { index, words in
            PageNode(role: "AXStaticText", value: words,
                     frame: CGRect(x: frame.minX + CGFloat(index) * width, y: frame.minY, width: width, height: frame.height))
        }
    }

    /// The frame around `nodes` (a container's, as Chrome reports it).
    static func extent(_ nodes: [PageNode]) -> CGRect? {
        nodes.compactMap { $0.frame ?? extent($0.children) }
            .reduce(CGRect?.none) { total, frame in total.map { $0.union(frame) } ?? frame }
    }

    /// A container, its frame around its children.
    static func wrap(_ children: [PageNode], role: String = "AXGroup", subrole: String? = nil,
                     label: String? = nil) -> PageNode {
        PageNode(role: role, subrole: subrole, label: label, frame: extent(children), children: children)
    }

    /// A message collapsed by Gmail: one row.
    static func collapsedNode(_ message: GmailThreadMessage, _ column: PageColumn) -> PageNode {
        wrap(row(message.head, column))
    }

    /// An expanded message: its header (sender, address and date on a row with its buttons; "to me" below it), its body
    /// (a paragraph a group, inside `body`'s wrappers), then `after` (the inline reply form).
    static func expandedNode(_ message: GmailThreadMessage, _ column: PageColumn, body: Body,
                             after: (PageColumn) -> [PageNode] = { _ in [] }) -> PageNode {
        let head = row(message.head, column)
        let line = head.first?.frame ?? .zero
        let buttons = ["Reply", "More message options"].enumerated().map { index, label in
            PageNode(role: "AXButton", label: label,
                     frame: CGRect(x: 1300 + CGFloat(index) * 40, y: line.minY, width: 32, height: line.height))
        }
        let header = wrap(head + buttons)
        let recipients = wrap(row(Array(message.lines.prefix(1)), column))
        let paragraphs = message.lines.dropFirst().map { wrap(row([$0], column)) }
        let content: PageNode
        switch body {
        case .plain: content = wrap(paragraphs)
        case .nestedGroups: content = wrap([wrap([wrap(paragraphs)])])
        case .frameArea: content = wrap([PageNode(role: "AXWebArea", frame: extent(paragraphs), children: paragraphs)])
        }
        return wrap([header, recipients, content] + after(column))
    }

    /// The reply form: a region labelled "Reply" holding the "To" line, the focused box with a little draft, Send.
    static func replyForm(_ column: PageColumn) -> [PageNode] {
        [wrap([
            wrap(row([to], column)),
            PageNode(role: "AXTextArea", label: boxLabel, value: draft, focused: true, frame: column.next()),
            PageNode(role: "AXButton", label: "Send", frame: column.next()),
        ], subrole: "AXLandmarkRegion", label: "Reply")]
    }

    /// The page: a banner and a navigation beside main; in main a (sticky) toolbar, the subject's heading and the
    /// conversation. `scrolled`: the subject and the first (collapsed) message above the window, pinned to its top edge.
    static func page(_ holder: Holder, body: Body = .plain, scrolled: Bool = false) -> PageNode {
        let column = PageColumn(x: 400, y: scrolled ? 60 : 130)
        let top = scrolled ? PageColumn.pinned(x: 400) : column
        let heading = top.heading(subject)
        let older = [collapsedNode(first, top), collapsedNode(second, column), collapsedNode(third, column),
                     expandedNode(fourth, column, body: body)]
        let thread: [PageNode]
        switch holder {
        case .siblings:
            thread = older + [expandedNode(fifth, column, body: body)] + replyForm(column)
        case .list:
            let items = older + [expandedNode(fifth, column, body: body)]
            thread = [wrap(items, role: "AXList", subrole: "AXContentList")] + replyForm(column)
        case .lastMessage:
            thread = older + [expandedNode(fifth, column, body: body, after: replyForm)]
        }
        return chrome([heading, wrap(thread)])
    }

    static func chrome(_ conversation: [PageNode]) -> PageNode {
        let top = PageColumn(x: 0, y: 44), left = PageColumn(x: 0, y: 130)
        let tools = PageNode(role: "AXToolbar", children: ["Back to Inbox", "Archive", "Delete", "Mark as unread"]
            .enumerated().map { index, label in
                PageNode(role: "AXButton", label: label, frame: CGRect(x: 400 + CGFloat(index) * 40, y: 44, width: 32, height: 14))
            })
        return Rig.web([.group([
            .landmark("AXLandmarkBanner", [top.text("\(Rig.banner) Example Mail"), top.button("Main menu"),
                                           top.field("AXTextField", "Search mail", "")]),
            .group([
                .landmark("AXLandmarkNavigation", [left.button("Compose")]
                    + ["Inbox 4", "Starred", "Sent", "Drafts 1"].map { left.link("\(Rig.navigation) \($0)") }),
                .landmark("AXLandmarkMain", [tools] + conversation),
            ]),
        ])])
    }

    static let cases: [PageScopeCase] = [
        PageScopeCase("(a) the messages as sibling groups, the reply form after them") { page(.siblings) },
        PageScopeCase("(b) the messages as a list's items, the reply form after the list") { page(.list) },
        PageScopeCase("(c) the reply form inside the last message's container") { page(.lastMessage) },
        PageScopeCase("(d) the expanded bodies inside two more groups") { page(.siblings, body: .nestedGroups) },
        PageScopeCase("(d) the expanded bodies inside a frame's web area") { page(.siblings, body: .frameArea) },
        PageScopeCase("(e) the subject and the first message scrolled out of view") { page(.siblings, scrolled: true) },
        PageScopeCase("(b, d, e) a list, nested bodies, the top scrolled out of view") {
            page(.list, body: .nestedGroups, scrolled: true)
        },
    ]
}

struct PageContextGmailThreadAcceptanceTests {
    typealias Rig = PageScopeRig
    typealias Gmail = GmailThreadRig

    /// With the caret in the reply box, the thread sent holds the box's line and the two latest messages in full; what
    /// a size limit cuts is the oldest first, so it never holds the first message's snippet without the end of the
    /// fourth and of the fifth.
    @Test(arguments: GmailThreadRig.cases)
    func theThreadSentKeepsTheBoxAndTheLatestMessages(_ shape: PageScopeCase) throws {
        let context = PageContext.make(page: shape.page(), url: Rig.url, title: Rig.title, selection: nil,
                                       viewport: Rig.window)
        #expect(context.scoped, "\(shape.name): not scoped; the visible page goes: \(context.visible ?? "nothing")")
        let thread = try #require(context.thread, "\(shape.name): no thread taken")
        func has(_ words: String) -> Bool { thread.contains(words) }
        let markers = Gmail.messages.flatMap { [$0.start, $0.end] }
        let seen = "thread \(thread.count) characters; in it: \(markers.filter(has)); "
            + "not in it: \(markers.filter { !has($0) })"
        var failed = false
        func check(_ ok: Bool, _ what: String) {
            failed = failed || !ok
            #expect(ok, "\(shape.name): \(what) [\(seen)]")
        }

        check(thread.count <= Gmail.most, "the thread is over \(Gmail.most) characters")
        check(has("[field: \(Gmail.boxLabel)]") && has(Rig.here), "the box's line isn't in it")
        for message in [Gmail.fourth, Gmail.fifth] {
            let lacking = message.pieces.filter { !has($0) }.map { String($0.prefix(30)) }
            check(lacking.isEmpty, "the message \(message.start)…\(message.end) isn't in it in full; lacking \(lacking)")
        }
        // The oldest goes first: a message, or any part of it, only with every later one in full.
        for (index, message) in Gmail.messages.enumerated() where has(message.start) || has(message.end) {
            for later in Gmail.messages.dropFirst(index + 1) where !later.pieces.allSatisfy(has) {
                check(false, "it holds \(message.start)…\(message.end) but not all of the later \(later.start)…\(later.end)")
            }
        }
        check(!(has(Gmail.first.start) || has(Gmail.first.end)) || (has(Gmail.fourth.end) && has(Gmail.fifth.end)),
              "it holds the first message's snippet without the end of the fourth and of the fifth")
        // In reading order: the fourth, the fifth, the box.
        let order = [Gmail.fourth.start, Gmail.fourth.end, Gmail.fifth.start, Gmail.fifth.end, Rig.here]
            .compactMap { thread.range(of: $0)?.lowerBound }
        if order.count == 5 {
            check(order == order.sorted(), "the fourth, the fifth and the box aren't in reading order")
        }
        if failed {
            Issue.record("\(shape.name): the thread sent, \(thread.count) characters:\n\(thread)")
        }
    }

    /// The page is the reported one: more than the most that goes in all, the two latest messages and the box well
    /// within it; the letter about 1300 characters, the reply about 300, each snippet about 90.
    @Test func theConversationIsOverTheLimitAndItsLatestPartFitsInIt() {
        func size(_ pieces: [String]) -> Int { pieces.reduce(0) { $0 + $1.count + 1 } }
        let form = [Gmail.to, "★ [field: \(Gmail.boxLabel)] \(Gmail.draft)   \(Rig.here)"]
        let all = size([Gmail.subject] + Gmail.messages.flatMap(\.pieces) + form)
        let inViewScrolled = size(Gmail.messages.dropFirst().flatMap(\.pieces) + form)
        let latest = size(Gmail.fourth.pieces + Gmail.fifth.pieces + form)
        #expect(all > Gmail.most + 100, "\(all) characters in all")
        #expect(inViewScrolled > Gmail.most, "\(inViewScrolled) characters in view with the top scrolled away")
        #expect(latest < Gmail.most - 100, "\(latest) characters in the two latest messages and the form")
        let letter = size(Array(Gmail.fourth.lines.dropFirst())), reply = size(Array(Gmail.fifth.lines.dropFirst()))
        #expect((1250...1450).contains(letter), "the letter is \(letter) characters")
        #expect((250...350).contains(reply), "the reply is \(reply) characters")
        for message in Gmail.messages.prefix(3) {
            #expect((85...100).contains(message.head[1].count), "\(message.start): \(message.head[1].count)")
        }
    }
}
