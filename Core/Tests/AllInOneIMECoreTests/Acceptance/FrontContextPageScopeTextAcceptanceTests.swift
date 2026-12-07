import CoreGraphics
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for the page scope (0.7.7/page-scope), see FrontContextPageScopeRig.swift: what of the scope goes
// (D20, D21, D22) and a scope that shows nothing (A3).

struct FrontContextPageScopeTextAcceptanceTests {
    typealias Rig = PageScopeRig

    // MARK: - D20, D21, D22: the title, the URL, the selection, then the scope's text nearest the box

    /// A thread under 2000 characters goes whole, from its own start in reading order, at both limits.
    @Test(arguments: [4000, 1500])
    func d20_d22_aShortThreadGoesWholeTopDown(limit: Int) {
        let sent = Rig.front(Rig.measuredMailPage()).text(limit: limit)
        let lines = sent.components(separatedBy: "\n")
        #expect(lines.first == Rig.title && lines.dropFirst().first == Rig.url, "\(lines.prefix(2))")
        let order = [Rig.subject] + (1...4).map(Rig.body) + ["Replyword", Rig.draft]
        let places = order.map { word in sent.range(of: word)?.lowerBound }
        #expect(!places.contains(nil), "not all of the thread: \(sent)")
        let found = places.compactMap { $0 }
        #expect(found == found.sorted(), "not top-down: \(sent)")
    }

    /// The selection goes third, after the title and the URL, then the thread.
    @Test(arguments: [4000, 1500])
    func d22_theSelectionGoesAfterTheTitleAndURL(limit: Int) {
        let selection = "Selword the venue shortlist"
        let sent = Rig.front(Rig.measuredMailPage(), selection: selection).text(limit: limit)
        #expect(sent.hasPrefix(Rig.head(selection: selection)), "\(sent)")
        let rest = Rig.scopePart(sent, selection: selection)
        for word in [Rig.subject, Rig.body(4), Rig.draft] {
            #expect(rest.contains(word), "\"\(word)\" isn't sent: \(sent)")
        }
        for word in Rig.notTheThread {
            #expect(!sent.contains(word), "\"\(word)\" is sent: \(sent)")
        }
    }

    static func longThread(_ count: Int) -> PageNode {
        Rig.mailApp(conversation: { Rig.conversation($0, messages: { Rig.messages(count, $0, body: 180) }) })
    }

    /// A long thread (36 messages, about 7000 characters): its end nearest the box, within the limit, at the default
    /// and the on-device model's limits, an unbroken run up to the box; never its first message.
    @Test(arguments: [4000, 1500])
    func d21_aLongThreadKeepsItsEndNearestTheBox(limit: Int) {
        let page = Self.longThread(36)
        Rig.expectScoped(page, holds: [Rig.body(36), Rig.body(35), Rig.draft], cut: [Rig.body(1)], chip: .thread,
                         limits: [limit], "a thread of 36 messages")
        let kept = Rig.kept(Rig.front(page).text(limit: limit), of: 36)
        #expect(kept == Array((kept.first ?? 36)...36), "not an unbroken run up to the latest: \(kept)")
    }

    /// The thread is cut to 2000 characters even where the request's limit would take more: a thread of about 2800
    /// characters at 4000 loses its oldest messages.
    @Test(arguments: [4000, 1500])
    func d21_aThreadOver2000CharactersIsCutEvenUnderTheRequestsLimit(limit: Int) {
        let page = Self.longThread(13)
        Rig.expectScoped(page, holds: [Rig.body(13), Rig.draft], cut: [Rig.body(1)], chip: .thread, limits: [limit],
                         "a thread of about 2800 characters")
        let kept = Rig.kept(Rig.front(page).text(limit: limit), of: 13)
        #expect(kept == Array((kept.first ?? 13)...13), "not an unbroken run up to the latest: \(kept)")
    }

    /// The bigger limit keeps more of a long thread (2000 characters of it, against what 1500 leaves after the title).
    @Test func d22_theBiggerLimitKeepsMoreOfALongThread() {
        let front = Rig.front(Self.longThread(36))
        let cloud = Rig.kept(front.text(limit: 4000), of: 36), onDevice = Rig.kept(front.text(limit: 1500), of: 36)
        #expect(cloud.count > onDevice.count, "4000: \(cloud); 1500: \(onDevice)")
    }

    /// Cut to a small request limit the same way: the title and the URL, the box's line, the lines just before it.
    @Test func d22_aSmallLimitKeepsTheTitleURLAndTheBoxsLineFirst() {
        let sent = Rig.front(Rig.measuredMailPage()).text(limit: 300)
        #expect(sent.count <= 300, "\(sent.count)")
        #expect(sent.hasPrefix(Rig.head()), "\(sent)")
        #expect(sent.contains(Rig.draft) && sent.contains(Rig.here), "the box's line isn't kept: \(sent)")
        #expect(sent.contains("Replyword"), "the line before the box isn't kept: \(sent)")
        #expect(!sent.contains(Rig.body(1)) && !sent.contains(Rig.subject), "the oldest lines are kept: \(sent)")
    }

    /// The box with text after it (a post above, comments below), the whole too long: the box's line, every line
    /// before it, then the first comments after it.
    @Test func d21_afterTheLinesBeforeTheBoxComeTheFirstAfterIt() {
        let page = Rig.postPage()
        Rig.expectScoped(page, holds: ["Postword", "Para01", "Para10", "Commentform", "[field: Reply]", "Comment01"],
                         not: [Rig.banner, Rig.navigation], cut: ["Comment20"], chip: .thread, node: "main", limits: [4000],
                         "a post and its comments")
        let sent = Rig.front(page).text(limit: 4000)
        let comments = Rig.kept(sent, of: 20) { "Comment\(two($0))" }
        #expect(comments == Array(1...(comments.last ?? 1)), "not the first comments: \(comments)")
        // On the device the box's line and the paragraphs nearest it, none of the comments after it.
        let small = Rig.front(page).text(limit: 1500)
        #expect(small.contains("Para10") && small.contains("[field: Reply]"), "\(small)")
        #expect(!small.contains("Postword") && !small.contains("Comment20"), "\(small)")
    }

    /// Page text reading exactly as the box's line, in an old message: the box is found by its place, so the latest
    /// messages are kept, and the line is in what goes once.
    @Test(arguments: [4000, 1500])
    func d21_pageTextLikeTheBoxsLineMovesNothing(limit: Int) {
        let page = Rig.mailApp(conversation: { column in
            Rig.conversation(column, messages: { column in
                (1...25).map { number in
                    .group([column.text("Message\(two(number)) from \(Rig.senders[number % Rig.senders.count])")]
                           + (number == 2 ? [column.text(Rig.fakeBoxLine)] : [])
                           + [column.text(about(Rig.body(number), 180))])
                }
            }, form: { Rig.replyForm($0, box: { $0.field("AXTextArea", "Reply", "", focused: true) }) })
        })
        Rig.expectScoped(page, holds: [Rig.body(25), Rig.fakeBoxLine], cut: [Rig.body(2)], chip: .thread,
                         limits: [limit], "a long thread quoting the box's line")
        let sent = Rig.front(page).text(limit: limit)
        if let latest = sent.range(of: Rig.body(25)), let box = sent.range(of: Rig.fakeBoxLine) {
            #expect(latest.lowerBound < box.lowerBound, "the box's line isn't after the latest message: \(sent)")
        }
    }

    /// The same text in a comment far after the box: what goes is still around the box.
    @Test func d21_pageTextLikeTheBoxsLineAfterTheBoxMovesNothing() {
        let page = Rig.postPage(fake: 18)
        Rig.expectScoped(page, holds: ["Para01", "Comment01", Rig.fakeBoxLine], not: [Rig.banner, Rig.navigation],
                         cut: ["Comment18", "Comment20"], chip: .thread, limits: [4000],
                         "a post whose 18th comment reads as the box's line")
    }

    /// The box scrolled out of view above the comments: the place it would be, so the first comments. Main is the
    /// branch of the web area (the first level with a pane, C14c) with nothing before the box in view: its own pane.
    @Test(arguments: [4000, 1500])
    func d21_theBoxOutOfViewAboveTheCommentsKeepsTheFirstComments(limit: Int) {
        let page = Rig.postPage(shown: false, fake: 18)
        Rig.expectScoped(page, holds: ["Comment01", "Comment02"],
                         not: [Rig.banner, Rig.navigation], cut: ["Postword", "Comment18", "Comment20", Rig.here],
                         chip: .pane, node: "main", limits: [limit], boxShown: false, "a post scrolled down to its comments")
        let comments = Rig.kept(Rig.front(page).text(limit: limit), of: 20) { "Comment\(two($0))" }
        #expect(comments == Array(1...(comments.last ?? 1)), "not the first comments: \(comments)")
    }

    /// The box scrolled out of view below the messages: the latest messages.
    @Test(arguments: [4000, 1500])
    func d21_theBoxOutOfViewBelowTheMessagesKeepsTheLatest(limit: Int) {
        let page = Rig.mailApp(conversation: {
            Rig.conversation($0, messages: { Rig.messages(25, $0, body: 180) },
                             form: { _ in Rig.replyForm(PageColumn.below(x: 900)) })
        })
        Rig.expectScoped(page, holds: [Rig.body(25), Rig.body(24)], cut: [Rig.body(1)], chip: .thread, node: "conversation",
                         limits: [limit], boxShown: false, "a long thread scrolled up from its reply box")
        let kept = Rig.kept(Rig.front(page).text(limit: limit), of: 25)
        #expect(kept == Array((kept.first ?? 25)...25), "not an unbroken run up to the latest: \(kept)")
    }

    /// The box's line is "★ [field: <label>] <value>   ← you are here": the value as typed, or the start of it (whether
    /// and where a long value is clipped the list doesn't say).
    @Test func d20_theBoxsLineIsItsLabelAndItsValue() {
        let typed = about("Typedword a long reply", 500)
        let sent = Rig.front(Rig.mailWith { $0.field("AXTextArea", "Message Body", typed, focused: true) }).text(limit: 4000)
        let line = sent.components(separatedBy: "\n").first { $0.contains(Rig.here) } ?? ""
        let prefix = "★ [field: Message Body] ", suffix = "   " + Rig.here
        #expect(line.hasPrefix(prefix) && line.hasSuffix(suffix), "\(line)")
        let value = String(line.dropFirst(prefix.count).dropLast(suffix.count))
        #expect(value.count > 1, "the value is \(value.count) characters: \(value)")
        #expect(typed.hasPrefix(value.hasSuffix("…") ? String(value.dropLast()) : value), "\(value)")
    }

    // MARK: - A3: nothing readable

    /// A new chat beside a navigation, the chat's pane (its heading and its box) out of view: scrolled above the window
    /// or pinned to its edge 1 point high.
    static func hiddenChatPage(pinned: Bool = false) -> PageNode {
        let left = PageColumn(x: 0), hidden = pinned ? PageColumn.pinned(x: 500) : PageColumn.above(x: 500)
        return Rig.web([.group([
            .landmark("AXLandmarkNavigation", (1...8).map { left.text(about("\(Rig.navigation)\(two($0)) Earlier chat", 35)) }),
            .group([hidden.heading("Chatword New chat"), .group([hidden.field("AXTextArea", "Message", "Hello", focused: true)])]),
        ])])
    }

    @Test(arguments: [false, true])
    func a3_aScopeShowingNothingSendsNothingOfThePage(pinned: Bool) {
        Rig.expectNothing(Self.hiddenChatPage(pinned: pinned), not: [Rig.navigation, "Chatword"],
                          pinned ? "a new chat's pane pinned out of view" : "a new chat's pane scrolled away")
    }

    @Test func a3_withASelectionOnlyTheSelectionGoes() {
        let selection = "Selword a sentence the user selected"
        let context = Rig.context(Self.hiddenChatPage(), selection: selection)
        let front = FrontContext(app: Rig.app, source: .page(context))
        #expect(context.scoped && context.thread == nil && context.visible == nil, "\(context)")
        #expect(!front.isEmpty)
        for limit in Rig.limits {
            let sent = front.text(limit: limit)
            #expect(sent.hasPrefix(String(Rig.head(selection: selection).dropLast())), "\(sent)")
            #expect(!sent.contains(Rig.navigation) && !sent.contains("Chatword"), "\(sent)")
        }
    }
}
