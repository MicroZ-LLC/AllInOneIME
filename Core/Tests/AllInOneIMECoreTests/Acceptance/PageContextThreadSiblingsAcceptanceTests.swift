import CoreGraphics
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for the review of PR #317 (0.7.8/gmail-thread), written from the review and README's design only by
// a separate agent (AGENTS.md rules 11 and 20), without reading the implementation or its own tests.
//
// With the caret in a message or reply box, `@reply`, `@agent` and "with what's in front" send the box's thread (at
// most 2000 characters, the part nearest the box kept), never the panes or other things beside it. The thread is found
// by climbing from the box: the first level with at least 200 characters of visible text before the box; a level above
// it goes only while it adds at most a quarter more visible text, or only headings and short labels, with no pane or
// list of other things beside. PR #317 let a level above the thread go whatever it adds when its other children are two
// or more of the branch's role, all before it, nothing showing text after it (Gmail's inline reply: the earlier
// messages siblings of the last message's container). The review: in Chromium almost every div is an AXGroup, so that
// alone also takes what a page with no landmarks draws as plain divs before its content: (a) a header and a prose card
// ("About this community", a profile), (b) a strip of people's names, (c) another, unrelated conversation; at one level,
// past a wrapper, or compounding over two levels. None of it may go. (The Gmail shapes still take their whole
// conversation: PageContextGmailThreadAcceptanceTests.)
//
// The pages are trees as Chrome's Accessibility API reports plain divs (see FrontContextPageScopeRig.swift): AXGroups
// with no landmark around them (the web area is the page's root), a container's frame around its children, frames on
// the screen (top-left origin), everything in view. The box's branch (a post, or the conversation the box replies in)
// starts with "Firstword" and ends with "Lastword"; each piece before it starts with a word of its own ("Headword",
// "Proseword", "Nameword01", "Othermsg01", …), found nowhere else. All names and text are invented.

/// Pages of plain divs: a post or a conversation with its reply box, other things before it as sibling groups.
enum ThreadSiblingsRig {
    typealias Rig = PageScopeRig

    static let boxLabel = "Write a reply"
    static let draft = "Agreed, the lake house it is"
    /// The first and the last words of the box's branch.
    static let first = "Firstword", last = "Lastword"

    /// `words`, filler, `end` last: about `count` characters.
    static func ending(_ words: String, _ count: Int, _ end: String) -> String {
        about(words, count - end.count - 1) + " " + end
    }

    // MARK: The branch

    /// The post: its title (a heading), its by-line and three paragraphs, about 590 characters.
    static let post = [
        "\(first) Which venue suits a spring offsite for twenty people?",
        "Postby Posted by Sasha Example · 3 hours ago",
        about("Postone We are choosing between a lake house two hours north and a converted barn closer to town.", 170),
        about("Posttwo The lake house has rooms for everyone and a hall; the barn is cheaper and has a terrace.", 170),
        ending("Postthree Has anyone booked either of them, and how were the catering and the travel?", 150, last),
    ]
    /// This conversation's messages, a sender's line and a body each, about 440 characters.
    static let chat: [(sender: String, body: String)] = [
        ("Rowan Example · Dec 1", about("\(first) Can we hold the offsite at the lake house on the second weekend of May?", 125)),
        ("Sasha Example · Dec 2", about("Bodytwo The second weekend works for me, and the hall is free on both days.", 125)),
        ("Rowan Example · Dec 3", ending("Bodythree Then let us book it this week and pay the deposit together.", 125, last)),
    ]
    static let thisSubject = "Thisword Lake house dates for the offsite"
    static let formHint = "Replyhint Replying as Ann Example"

    // MARK: What lies before the branch

    static let siteBar = ["Headword Example Circles", "Headlink Log in"]
    static let tabBar = ["Headtabs Popular · All · Newest", "Headsort Sort by best"]
    /// A sidebar card: a heading, a paragraph of prose, a line of stats; about 440 characters.
    static let aboutCard = [
        "Aboutword About this community",
        about("Proseword A friendly place for people who plan team offsites, retreats and small conferences: share the "
              + "venues you liked and ask about catering, rooms and travel.", 380),
        "Statword 12.4k members · 210 online",
    ]
    static let rulesCard = [
        "Rulesword Community rules",
        about("Ruleprose Be kind, stay on topic and do not advertise; venue owners say who they are in every post.", 220),
    ]
    /// A profile card with no heading: a name, a bio, a line of stats; about 390 characters.
    static let profileCard = [
        "Profileword Wren Example",
        about("Bioword Event planner at a small design studio, organising two offsites a year and writing up what "
              + "worked and what did not for whoever plans the next one.", 330),
        "Followword 1,204 followers · 87 posts",
    ]
    /// People's names, about 190 characters.
    static let names = ["Ines Example-Hartley", "Jon Example-Lundgren", "Kai Example-Marshall", "Lena Example-Novak",
                        "Milo Example-Okafor", "Nora Example-Prescott"]
        .enumerated().map { "Nameword\(two($0.offset + 1)) \($0.element)" }

    /// Another conversation: its subject, then its messages (a sender's line and a body each), each piece starting with
    /// a word of its own (`prefix` and "word", "msg01", "body01", …); about 520 characters.
    static func other(_ prefix: String, _ subject: String, _ messages: [(String, String)]) -> [String] {
        ["\(prefix)word \(subject)"] + messages.enumerated().flatMap { index, message in
            ["\(prefix)msg\(two(index + 1)) \(message.0)", about("\(prefix)body\(two(index + 1)) \(message.1)", 130)]
        }
    }

    static let otherA = other("Other", "Budget for the autumn fair", [
        ("Pat Example · Nov 3", "Here is the first draft of the budget for the autumn fair stands and the printing."),
        ("Quinn Example · Nov 4", "The printing costs look high to me; could we ask the second shop for a quote?"),
        ("Pat Example · Nov 5", "The second quote is on its way and should come in about a third lower."),
    ])
    static let otherB = other("Else", "Parking passes for the winter market", [
        ("Uma Example · Oct 28", "The council sends the parking passes for the winter market next Monday."),
        ("Vic Example · Oct 29", "Can we get two more passes for the vans that bring the tables and the lights?"),
        ("Uma Example · Oct 30", "Two more are fine; I will pick all of them up at the town hall on Tuesday."),
    ])

    /// The word each piece before a branch starts with: none of them may go with the thread.
    static let extras: [String] = (siteBar + tabBar + aboutCard + rulesCard + profileCard + names + otherA + otherB)
        .compactMap { $0.split(separator: " ").first.map(String.init) }

    // MARK: Building the pages

    /// The frame around `nodes` (a container's, as Chrome reports it).
    static func extent(_ nodes: [PageNode]) -> CGRect? {
        nodes.compactMap { $0.frame ?? extent($0.children) }
            .reduce(CGRect?.none) { total, frame in total.map { $0.union(frame) } ?? frame }
    }

    /// A plain div: an AXGroup with no subrole, its frame around its children.
    static func div(_ children: [PageNode], id: String? = nil) -> PageNode {
        PageNode(role: "AXGroup", domID: id, frame: extent(children), children: children)
    }

    /// Pieces side by side on one row at `y` (a strip), each in a div of its own.
    static func strip(_ pieces: [String], y: CGFloat) -> [PageNode] {
        pieces.enumerated().map { index, words in
            let frame = CGRect(x: 400 + CGFloat(index) * 190, y: y, width: 180, height: 14)
            return div([PageNode(role: "AXStaticText", value: words, frame: frame)])
        }
    }

    /// A card: its pieces down the column, the first a heading when `heading`.
    static func card(_ texts: [String], _ column: PageColumn, heading: Bool = true) -> PageNode {
        div(texts.enumerated().map { index, words in index == 0 && heading ? column.heading(words) : column.text(words) })
    }

    static func siteBarNode(_ column: PageColumn) -> [PageNode] {
        [column.text(siteBar[0]), column.link(siteBar[1])]
    }

    /// The header in one div: the site's name, a link, two short labels.
    static func header(_ column: PageColumn) -> PageNode {
        div(siteBarNode(column) + tabBar.map { column.text($0) })
    }

    enum Form { case region, plain }

    /// The reply form, a region landmark or a plain div: a hint, the focused box with a draft, a button.
    static func form(_ column: PageColumn, _ kind: Form) -> PageNode {
        let children = [column.text(formHint), column.field("AXTextArea", boxLabel, draft, focused: true),
                        column.button("Reply")]
        switch kind {
        case .region:
            return PageNode(role: "AXGroup", subrole: "AXLandmarkRegion", label: "Reply", frame: extent(children),
                            children: children)
        case .plain:
            return div(children)
        }
    }

    /// The branch: the post in a div of its own, then the reply form.
    static func postBranch(_ column: PageColumn, form kind: Form) -> PageNode {
        let body = div([column.heading(post[0])] + post.dropFirst().map { column.text($0) })
        return div([body, form(column, kind)], id: "branch")
    }

    /// The branch: the conversation's subject (if any), its messages in a div, then the reply form.
    static func conversationBranch(_ column: PageColumn, subject: String? = nil, form kind: Form) -> PageNode {
        let heading = subject.map { [column.heading($0)] } ?? []
        let messages = div(chat.map { div([column.text($0.sender), column.text($0.body)]) })
        return div(heading + [messages, form(column, kind)], id: "branch")
    }

    /// Another conversation: its subject's heading and its messages in one div, or (`split`) each in a div of its own.
    static func otherConversation(_ texts: [String], _ column: PageColumn, split: Bool) -> [PageNode] {
        let heading = column.heading(texts.first ?? "")
        let lines = Array(texts.dropFirst())
        let messages = div(stride(from: 0, to: lines.count - 1, by: 2).map { index in
            div([column.text(lines[index]), column.text(lines[index + 1])])
        })
        return split ? [div([heading]), messages] : [div([heading, messages])]
    }

    // MARK: The pages

    /// (a) A header and an About card before the post, the card in a column to the right (`wrapped` false) or on the
    /// left with the post in one more plain div.
    static func aboutPage(wrapped: Bool) -> PageNode {
        let top = PageColumn(x: 0, y: 50), side = PageColumn(x: wrapped ? 0 : 1100), main = PageColumn(x: 400)
        let branch = postBranch(main, form: .region)
        return Rig.web([div([header(top), card(aboutCard, side), wrapped ? div([branch], id: "wrapper") : branch],
                            id: "level")])
    }

    /// (a) One column: a header, a profile card with no heading, then the post; the form a plain div.
    static func profilePage() -> PageNode {
        let top = PageColumn(x: 0, y: 50), main = PageColumn(x: 400)
        return Rig.web([div([header(top), card(profileCard, main, heading: false), postBranch(main, form: .plain)],
                            id: "level")])
    }

    /// (a) Two levels of plain divs: a site bar and a tab bar above; an About card and a rules card beside the post.
    static func twoLevelPage() -> PageNode {
        let top = PageColumn(x: 0, y: 50), side = PageColumn(x: 0), main = PageColumn(x: 400)
        return Rig.web([div([
            div(siteBarNode(top)),
            div(tabBar.map { top.text($0) }),
            div([card(aboutCard, side), card(rulesCard, side), postBranch(main, form: .region)], id: "inner"),
        ], id: "level")])
    }

    /// (b) Six names before the conversation: a strip above it, or (`wrapped`) down the left side with the conversation
    /// in one more plain div and the form a plain div.
    static func namesPage(wrapped: Bool) -> PageNode {
        let side = PageColumn(x: 0), main = PageColumn(x: 400)
        let people = wrapped ? names.map { div([side.text($0)]) } : strip(names, y: 108)
        let branch = conversationBranch(main, form: wrapped ? .plain : .region)
        return Rig.web([div(people + [wrapped ? div([branch], id: "wrapper") : branch], id: "level")])
    }

    /// (a, b) A header and a strip of five names before the post.
    static func headerAndNamesPage() -> PageNode {
        let top = PageColumn(x: 0, y: 50), main = PageColumn(x: 400)
        return Rig.web([div([header(top)] + strip(Array(names.prefix(5)), y: 114) + [postBranch(main, form: .region)],
                            id: "level")])
    }

    enum Others { case one, split, two }

    /// (c) Another conversation above this one in the column: one div; its subject's div and its messages' div; or two
    /// other conversations.
    static func otherPage(_ others: Others) -> PageNode {
        let main = PageColumn(x: 400)
        let before: [PageNode]
        switch others {
        case .one: before = otherConversation(otherA, main, split: false)
        case .split: before = otherConversation(otherA, main, split: true)
        case .two: before = otherConversation(otherB, main, split: false) + otherConversation(otherA, main, split: false)
        }
        return Rig.web([div(before + [conversationBranch(main, subject: thisSubject, form: .region)], id: "level")])
    }

    static let cases: [PageScopeCase] = [
        PageScopeCase("(a) a header and an About card before the post, the card in a column to its right") {
            aboutPage(wrapped: false)
        },
        PageScopeCase("(a) a header and an About card on the left, the post wrapped in one more div") {
            aboutPage(wrapped: true)
        },
        PageScopeCase("(a) one column: a header, a profile card with no heading, the post; the form a plain div") {
            profilePage()
        },
        PageScopeCase("(a) two levels: a site bar and a tab bar above, an About card and a rules card beside the post") {
            twoLevelPage()
        },
        PageScopeCase("(b) a strip of six names above the conversation") { namesPage(wrapped: false) },
        PageScopeCase("(b) six names down the side, the conversation wrapped in one more div, the form a plain div") {
            namesPage(wrapped: true)
        },
        PageScopeCase("(a, b) a header and a strip of five names before the post") { headerAndNamesPage() },
        PageScopeCase("(c) another conversation before this one") { otherPage(.one) },
        PageScopeCase("(c) another conversation as two divs, its subject's and its messages'") { otherPage(.split) },
        PageScopeCase("(c) two other conversations before this one") { otherPage(.two) },
    ]
}

struct PageContextThreadSiblingsAcceptanceTests {
    typealias Rig = PageScopeRig
    typealias Siblings = ThreadSiblingsRig

    /// With the caret in the reply box, the thread sent is the box's branch: its first and last words and the box's
    /// line, and nothing of what lies before it as sibling divs; no command sends any of that either.
    @Test(arguments: ThreadSiblingsRig.cases)
    func nothingBeforeTheBranchGoesWithTheThread(_ shape: PageScopeCase) throws {
        let page = shape.page()
        let context = PageContext.make(page: page, url: Rig.url, title: Rig.title, selection: nil, viewport: Rig.window)
        #expect(context.scoped, "\(shape.name): not scoped; the visible page goes: \(context.visible ?? "nothing")")
        let thread = try #require(context.thread, "\(shape.name): no thread taken")
        let seen = "threadScope takes \(Rig.taken(page)); the thread \(thread.count) characters"
        var failed = false
        func check(_ ok: Bool, _ what: String) {
            failed = failed || !ok
            #expect(ok, "\(shape.name): \(what) [\(seen)]")
        }

        check(!context.threadPane, "taken as the box's pane, not its thread")
        check(thread.count <= Rig.scopeMost, "the thread is over \(Rig.scopeMost) characters")
        check(thread.contains("[field: \(Siblings.boxLabel)]") && thread.contains(Rig.here), "the box's line isn't in it")
        let lacking = [Siblings.first, Siblings.last].filter { !thread.contains($0) }
        check(lacking.isEmpty, "the branch's own words aren't in it: \(lacking)")
        let leaked = Siblings.extras.filter { thread.contains($0) }
        check(leaked.isEmpty, "what lies before the branch is in it: \(leaked)")
        let sentBy = Rig.commands(page).filter { command in Siblings.extras.contains { command.text.contains($0) } }
        check(sentBy.isEmpty, "what lies before the branch is sent by \(sentBy.map { $0.name })")
        if failed {
            Issue.record("\(shape.name): the thread taken, \(thread.count) characters:\n\(thread)")
        }
    }

    /// The pages are the shapes the review describes: the branch alone has well over 200 characters before the box;
    /// what lies before it adds clearly more than a quarter of it (so the size rule alone keeps it out); each marker is
    /// said by one piece alone, never by the branch; and the largest page fits in what goes, so a marker missing from
    /// the thread is left out by the scope, not cut by the size limit.
    @Test func thePagesAreTheReviewedShapes() {
        typealias S = ThreadSiblingsRig
        func size(_ texts: [String]) -> Int { texts.reduce(0) { $0 + $1.count + 1 } }
        let chatTexts = S.chat.flatMap { [$0.sender, $0.body] }
        let post = size(S.post), chat = size(chatTexts)
        #expect(post >= 400 && chat >= 400, "the post is \(post) characters, the conversation \(chat)")
        let beside: [(name: String, texts: [String], branch: Int)] = [
            ("the header and the About card", S.siteBar + S.tabBar + S.aboutCard, post),
            ("the About card alone", S.aboutCard, post),
            ("the header and the profile card", S.siteBar + S.tabBar + S.profileCard, post),
            ("the About and the rules cards", S.aboutCard + S.rulesCard, post),
            ("six names", S.names, chat),
            ("the header and five names", S.siteBar + S.tabBar + Array(S.names.prefix(5)), post),
            ("another conversation", S.otherA, chat),
        ]
        for item in beside {
            #expect(Double(size(item.texts)) >= 0.33 * Double(item.branch),
                    "\(item.name): \(size(item.texts)) characters beside a branch of \(item.branch)")
        }
        let branch = (S.post + chatTexts + [S.thisSubject, S.formHint, S.draft, S.boxLabel]).joined(separator: "\n")
        for marker in S.extras {
            #expect(S.extras.filter { $0.contains(marker) }.count == 1, "\(marker) is said by more than one piece")
            #expect(!branch.contains(marker), "\(marker) is in the branch")
        }
        let largest = max(size(S.siteBar + S.tabBar + S.aboutCard + S.rulesCard + S.post),
                          size(S.otherA + S.otherB + [S.thisSubject] + chatTexts))
        #expect(largest + 150 <= Rig.scopeMost, "the largest page is \(largest) characters")
    }
}
