import CoreGraphics
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for SPEC-answer-gmail.md G2 (0.7.8/gmail-read), written from the spec by a separate agent (AGENTS.md
// rules 11 and 20): what the whole read of a message box's thread must leave as it was. See
// PageContextGmailWholeEmailAcceptanceTests.swift for the seam (`readWhole`) and the Gmail pages.
//
// (e) A chat pane (Slack in Chrome; a Discord-like run of plain groups): the box under a list of many messages, the older ones scrolled away (in the tree,
// pinned to the window's top edge, 1 point high). What goes is as before the change: the part nearest the box, the
// oldest cut first, no message's start kept apart from the rest with a "…" (a chat has no "message the box answers";
// G2's start-and-end rule is a mail's). Whether a long message lies further up must not change that.
// The earlier Gmail case (e) "the subject and the first message scrolled out of view" (PageContextGmailThreadAcceptance
// Tests) still means what it meant: on screen its pinned rows are out of view; read whole, the thread still keeps the
// two latest messages in full and cuts the oldest first.

/// A chat pane as Slack's web page shows one: a banner, the channels beside the open channel; in it its heading, an
/// AXList of messages (each a group: the sender and time, the text), the composer's box.
enum ChatWholeRig {
    typealias Rig = PageScopeRig
    typealias Gmail = GmailThreadRig

    static let title = "offsite-planning (Channel) - Example Workspace - Slack"
    static let url = "https://app.slack.example.com/client/T000/C000"

    /// Message `number`'s marker, found nowhere else.
    static func marker(_ number: Int) -> String { "Slackmsg\(two(number)) " }

    /// Message `number`: about `length` characters.
    static func text(_ number: Int, length: Int) -> String {
        about("\(marker(number))Bo Example 10:\(two(number % 60)) the lake house dates and the deposit look fine", length)
    }

    /// The messages' container: Slack's AXList of items; a run of plain groups (Discord-like divs, no list role).
    static let containers = ["AXList", "AXGroup"]

    /// `count` messages of about 90 characters (`long`: those numbers, about 420), the first `pinned` scrolled away, in
    /// a container of `container`'s role, inside `wrappers` single-child groups (a scroller's) under the channel's group.
    static func page(count: Int, pinned: Int, long: Set<Int> = [], container: String = "AXList",
                     wrappers: Int = 0) -> PageNode {
        let top = PageColumn(x: 0, y: 50), left = PageColumn(x: 0, y: 130)
        let away = PageColumn.pinned(x: 500), shown = PageColumn(x: 500, y: 60)
        let heading = shown.heading("Channelword # offsite-planning")
        let items = (1...count).map { number in
            Gmail.wrap(Gmail.row([text(number, length: long.contains(number) ? 420 : 90)], number <= pinned ? away : shown))
        }
        var list = Gmail.wrap(items, role: container, subrole: container == "AXList" ? "AXContentList" : nil)
        for _ in 0..<wrappers { list = Gmail.wrap([list]) }
        let composer = Gmail.wrap([shown.field("AXTextArea", "Message #offsite-planning", "Sounds good", focused: true)])
        let channels = PageNode(role: "AXList", children: ["general", "random", "offsite-planning", "design"].map {
            .group([left.link("\(Rig.navigation) \($0)")])
        })
        return PageNode(role: "AXWebArea", label: title, frame: Rig.window, children: [
            .landmark("AXLandmarkBanner", [top.text("\(Rig.banner) Example Workspace")]),
            .group([.landmark("AXLandmarkNavigation", [channels]), Gmail.wrap([heading, list, composer])]),
        ])
    }

    static func context(_ page: PageNode, whole: Bool = true) -> PageContext {
        whole ? PageContext.make(page: page, url: url, title: title, selection: nil, viewport: Rig.window,
                                 readWhole: WholeRead.reader(page))
            : PageContext.make(page: page, url: url, title: title, selection: nil, viewport: Rig.window)
    }
}

struct PageContextWholeReadChatAcceptanceTests {
    typealias Rig = PageScopeRig
    typealias Chat = ChatWholeRig

    /// The messages of `count` in `text`, by number.
    func kept(_ text: String, _ count: Int) -> [Int] { (1...count).filter { text.contains(Chat.marker($0)) } }

    /// The part nearest the box: a run of the latest messages up to the last, the box's line, no "…", at most `most`.
    func expectNearest(_ text: String, count: Int, most: Int, _ name: String,
                       sourceLocation: SourceLocation = #_sourceLocation) {
        let numbers = kept(text, count), found = GmailLines(text)
        let seen = "kept \(numbers); \(text.count) characters"
        #expect(text.count <= most, "\(name): over \(most) [\(seen)]", sourceLocation: sourceLocation)
        #expect(numbers.last == count, "\(name): the last message isn't in it [\(seen)]", sourceLocation: sourceLocation)
        #expect(numbers == Array((numbers.first ?? count)...count),
                "\(name): not a run of the latest messages: an older one kept before a later one [\(seen)]",
                sourceLocation: sourceLocation)
        #expect(found.cut == nil, "\(name): a \"…\" in a chat's text [\(seen)]:\n\(text)", sourceLocation: sourceLocation)
        #expect(found.has("[field: Message #offsite-planning]") && found.has(Rig.here),
                "\(name): no box line [\(seen)]", sourceLocation: sourceLocation)
    }

    // MARK: (e) a chat pane: the nearest part, as before

    /// Forty short messages, twenty-five scrolled away: the latest that fit, a run up to the box; whatever went before
    /// (what was on screen) still goes.
    @Test(arguments: ChatWholeRig.containers)
    func aChatWithItsOlderMessagesScrolledAwayKeepsTheNearest(_ container: String) throws {
        let page = Chat.page(count: 40, pinned: 25, container: container)
        let thread = try #require(Chat.context(page).thread, "no thread")
        expectNearest(thread, count: 40, most: 2000, "the thread")
        let before = try #require(Chat.context(page, whole: false).thread)
        let lost = kept(before, 40).filter { !thread.contains(Chat.marker($0)) }
        #expect(lost.isEmpty, "messages on screen no longer in it: \(lost)")
        #expect(!thread.contains(Chat.marker(1)), "the oldest message is in it, over the budget")
        for limit in Rig.limits {
            expectNearest(FrontContext(app: Rig.app, source: .page(Chat.context(page))).text(limit: limit), count: 40,
                          most: limit, "the text at \(limit)")
        }
    }

    /// More on screen than the budget: exactly as before.
    @Test func aChatWithMoreOnScreenThanTheBudgetGoesAsBefore() throws {
        let page = Chat.page(count: 60, pinned: 20)
        let now = Chat.context(page), before = Chat.context(page, whole: false)
        let thread = try #require(now.thread)
        #expect(thread == before.thread, "changed:\nnow:\n\(thread)\nbefore:\n\(before.thread ?? "nil")")
        #expect(now.threadBox == before.threadBox)
        for limit in Rig.limits {
            #expect(FrontContext(app: Rig.app, source: .page(now)).text(limit: limit)
                    == FrontContext(app: Rig.app, source: .page(before)).text(limit: limit), "limit \(limit) changed")
        }
    }

    /// A long message (about 420 characters) further up than the budget reaches, thirty-one short ones after it:
    /// still the nearest part, never that old message's start with a "…".
    @Test(arguments: [(4, 15), (4, 30), (10, 25)], ChatWholeRig.containers)
    func aLongOldMessageInAChatDoesNotDisplaceTheNearest(_ spot: (Int, Int), _ container: String) throws {
        let (long, pinned) = spot
        let page = Chat.page(count: 35, pinned: pinned, long: [long], container: container)
        let thread = try #require(Chat.context(page).thread, "no thread")
        expectNearest(thread, count: 35, most: 2000, "\(container): message \(long) long, \(pinned) away")
        #expect(!thread.contains(Chat.marker(long)), "the old long message \(long) is in it:\n\(thread)")
        for limit in Rig.limits {
            let text = FrontContext(app: Rig.app, source: .page(Chat.context(page))).text(limit: limit)
            expectNearest(text, count: 35, most: limit, "\(container): message \(long) long, \(pinned) away, at \(limit)")
        }
    }

    /// The Discord-like run of plain groups (no list role) inside one or two single-child wrappers (a scroller) under
    /// the channel's group, a long old message further up, the start scrolled away: still the nearest part.
    @Test(arguments: [(4, 15), (4, 30), (10, 25)], [1, 2])
    func aLongOldMessageInWrappedPlainGroupsDoesNotDisplaceTheNearest(_ spot: (Int, Int), _ wrappers: Int) throws {
        let (long, pinned) = spot
        let page = Chat.page(count: 35, pinned: pinned, long: [long], container: "AXGroup", wrappers: wrappers)
        let name = "\(wrappers) wrapper(s): message \(long) long, \(pinned) away"
        let thread = try #require(Chat.context(page).thread, "\(name): no thread")
        expectNearest(thread, count: 35, most: 2000, name)
        #expect(!thread.contains(Chat.marker(long)), "\(name): the old long message is in it:\n\(thread)")
        for limit in Rig.limits {
            let text = FrontContext(app: Rig.app, source: .page(Chat.context(page))).text(limit: limit)
            expectNearest(text, count: 35, most: limit, "\(name), at \(limit)")
        }
    }

    /// The same with no long message: the nearest part, no "…".
    @Test(arguments: [1, 2])
    func shortMessagesInWrappedPlainGroupsKeepTheNearest(_ wrappers: Int) throws {
        let page = Chat.page(count: 40, pinned: 25, container: "AXGroup", wrappers: wrappers)
        let thread = try #require(Chat.context(page).thread, "\(wrappers) wrapper(s): no thread")
        expectNearest(thread, count: 40, most: 2000, "\(wrappers) wrapper(s)")
    }

    // MARK: The earlier Gmail case (e), "scrolled", still means what it meant

    static let scrolledCases = GmailThreadRig.cases.filter { $0.name.contains("(e)") }

    /// On screen, the pinned subject and first message are out of view: a page with no box in it shows neither.
    @Test(arguments: PageContextWholeReadChatAcceptanceTests.scrolledCases)
    func theScrolledRowsAreOutOfViewOnScreen(_ shape: PageScopeCase) throws {
        func unfocused(_ node: PageNode) -> PageNode {
            var node = node
            node.focused = false
            node.children = node.children.map(unfocused)
            return node
        }
        let visible = try #require(PageContext.make(page: unfocused(shape.page()), url: Rig.url, title: Rig.title,
                                                    selection: nil, viewport: Rig.window).visible)
        #expect(!visible.contains(GmailThreadRig.subject), "\(shape.name): the subject is on screen")
        #expect(!visible.contains(GmailThreadRig.first.start), "\(shape.name): the first message is on screen")
        #expect(visible.contains(GmailThreadRig.second.start), "\(shape.name): the second message isn't on screen")
    }

    /// Read whole (the shell now), the case's thread still holds the two latest messages in full, at most 2000
    /// characters, the oldest cut first, no "…" (the latest message fits).
    @Test(arguments: GmailThreadRig.cases)
    func theEarlierGmailCasesHoldReadWhole(_ shape: PageScopeCase) throws {
        let page = shape.page()
        let context = PageContext.make(page: page, url: Rig.url, title: Rig.title, selection: nil, viewport: Rig.window,
                                       readWhole: WholeRead.reader(page))
        let thread = try #require(context.thread, "\(shape.name): no thread")
        let found = GmailLines(thread)
        #expect(thread.count <= GmailThreadRig.most, "\(shape.name): \(thread.count) characters")
        for message in [GmailThreadRig.fourth, GmailThreadRig.fifth] {
            let lacking = message.pieces.filter { !found.has($0) }.map { String($0.prefix(20)) }
            #expect(lacking.isEmpty, "\(shape.name): \(message.start) lacks \(lacking):\n\(thread)")
        }
        #expect(found.cut == nil, "\(shape.name): a \"…\" though the latest messages fit:\n\(thread)")
        for (index, message) in GmailThreadRig.messages.enumerated() where found.has(message.start) || found.has(message.end) {
            for later in GmailThreadRig.messages.dropFirst(index + 1) where !later.pieces.allSatisfy(found.has) {
                Issue.record("\(shape.name): holds \(message.start) but not all of \(later.start):\n\(thread)")
            }
        }
        #expect(found.has("[field: \(GmailThreadRig.boxLabel)]") && found.has(Rig.here), "\(shape.name): no box line")
    }
}
