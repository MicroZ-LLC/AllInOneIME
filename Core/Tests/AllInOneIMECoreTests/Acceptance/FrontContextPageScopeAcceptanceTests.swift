import CoreGraphics
import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for "front context on a web page: the box's thread or pane" (0.7.7/page-scope): when it applies
// (A1), the mail page with its thread, what `@agent` and `@reply` carry and the chip (A2). The pages and the checks are
// in FrontContextPageScopeRig.swift, which says how the list is read; the other parts of the list are in the
// FrontContextPageScope*AcceptanceTests suites beside this one.

@Suite(FrontContextOn())
struct FrontContextPageScopeAcceptanceTests {
    typealias Rig = PageScopeRig
    typealias Suite = FrontContextPageScopeAcceptanceTests

    // MARK: - A2: a message box takes its thread

    /// Eight messages, the first five scrolled above the window (B4: off screen, no text): the thread level that also
    /// holds the subject's heading (C19), its visible messages, the reply form and the box.
    static func measuredMailPage() -> PageNode {
        Rig.mailApp(conversation: { column in
            Rig.conversation(column, messages: { column in
                let hidden = PageColumn.above(x: 900)
                return (1...8).map { Rig.message($0, $0 <= 5 ? hidden : column) }
            })
        })
    }

    /// The messages out of view are no visible text: not in the window-in-front text nor in `<thread>`. (`@agent`'s
    /// `<surrounding>`, the box's section read whole as before, may hold them: A2 only keeps it inside the scope.)
    @Test func a2_b4_theMailSendsTheThreadLevelWithItsSubjectNotTheMessagesOutOfView() {
        let page = Self.measuredMailPage(), hidden = (1...5).map(Rig.body)
        Rig.expectScoped(page, holds: [Rig.subject, "Replyword", Rig.draft] + (6...8).map(Rig.body), cut: hidden,
                         chip: .thread, node: "conversation", "the mail page, five messages out of view")
        let thread = Rig.context(page).thread ?? ""
        #expect(!hidden.contains { thread.contains($0) }, "a message out of view is in the thread: \(thread)")
    }

    @Test func a2_theCaretInAReplyBoxTakesItsThread() {
        Rig.expectScoped(Rig.measuredMailPage(), holds: [Rig.subject, "Replyword", Rig.draft] + (1...4).map(Rig.body),
                         chip: .thread, node: "conversation", "a thread of four messages in the mail page")
    }

    // MARK: - A1: no message box, the visible page as before

    struct AsBeforeCase: Sendable, CustomTestStringConvertible {
        var name: String
        var first: [String]
        var page: @Sendable () -> PageNode
        var testDescription: String { name }
    }

    static let mailFirst = [Rig.banner, Rig.search, Rig.navigation, Rig.tabs, "\(Rig.inbox)01"]

    /// A help article with a search landmark after it holding `box`, the caret in it.
    static func helpCenter(_ box: @escaping (PageColumn) -> PageNode) -> PageNode {
        let top = PageColumn(x: 0, y: 50), left = PageColumn(x: 0), right = PageColumn(x: 400)
        return Rig.web([
            .landmark("AXLandmarkBanner", [top.text("\(Rig.banner) Example Help Center")]),
            .landmark("AXLandmarkNavigation", ["Getting started", "Billing"].map { left.text("\(Rig.navigation) \($0)") }),
            .landmark("AXLandmarkMain", [
                right.heading("Articleword Resetting your password"),
                .group((1...4).map { right.text(about("Paragraph\(two($0))", 160)) }),
                .landmark("AXLandmarkSearch", label: "Ask a question", [box(right)]),
            ]),
        ])
    }

    static let notApplying: [AsBeforeCase] = [
        AsBeforeCase(name: "A1: a one-line field below a thread", first: mailFirst) {
            Rig.mailWith { $0.field("AXTextField", "Quick reply", Rig.draft, focused: true) }
        },
        AsBeforeCase(name: "A1: a combo box below a thread", first: mailFirst) {
            Rig.mailWith { $0.field("AXComboBox", "To", "Ann", focused: true) }
        },
        AsBeforeCase(name: "A1: a field of role AXSearchField below a thread", first: mailFirst) {
            Rig.mailWith { $0.field("AXSearchField", "Search messages", "venue", focused: true) }
        },
        AsBeforeCase(name: "A1: a password field below a thread", first: mailFirst) {
            Rig.mailWith { $0.field("AXTextField", "App password", "", subrole: "AXSecureTextField", focused: true) }
        },
        AsBeforeCase(name: "A1: a text area that is a password field", first: mailFirst) {
            Rig.mailWith { $0.field("AXTextArea", "Recovery codes", "", subrole: "AXSecureTextField", focused: true) }
        },
        AsBeforeCase(name: "A1: a text area of subrole AXSearchField", first: mailFirst) {
            Rig.mailWith { $0.field("AXTextArea", "Search messages", "venue", subrole: "AXSearchField", focused: true) }
        },
        AsBeforeCase(name: "A1: the page's search box (a text field in a search landmark)", first: mailFirst) {
            Rig.mailApp(searchFocused: true, conversation: {
                Rig.conversation($0, form: { Rig.replyForm($0, box: { Rig.box($0, focused: false) }) })
            })
        },
        AsBeforeCase(name: "A1: the focus not in the page", first: mailFirst) {
            Rig.mailWith { Rig.box($0, focused: false) }
        },
        AsBeforeCase(name: "A1: a text area in a search landmark, after an article",
                     first: [Rig.banner, Rig.navigation, "Articleword"]) {
            Suite.helpCenter { $0.field("AXTextArea", "Ask a question", "how do I", focused: true) }
        },
        AsBeforeCase(name: "A1: a combo box in a search landmark, after an article",
                     first: [Rig.banner, Rig.navigation, "Articleword"]) {
            Suite.helpCenter { $0.field("AXComboBox", "Search help", "reset", focused: true) }
        },
        AsBeforeCase(name: "A1: a search field after a topic's posts", first: ["Message01", Rig.body(1)]) {
            let column = PageColumn(x: 400)
            return Rig.web([.landmark("AXLandmarkMain", [.group(Rig.messages(4, column) + [
                column.field("AXTextField", "Search this topic", "venue", subrole: "AXSearchField", focused: true),
            ])])])
        },
    ]

    @Test(arguments: notApplying)
    func a1_noMessageBoxSendsTheWholeVisiblePageAsBefore(_ item: AsBeforeCase) {
        Rig.expectAsBefore(item.page(), first: item.first, item.name)
    }

    // MARK: - A2: @agent and @reply carry <thread> in place of <visible>, <surrounding> within the scope

    @Test func a2_agentAndReplyCarryTheThreadNotTheVisiblePage() {
        let context = Rig.context(Rig.measuredMailPage())
        #expect(context.visible == nil, "\(context.visible ?? "")")
        let prompt = context.prompt(request: "@agent summarize this thread")
        let thread = PageContextAcceptanceTests.tagBody("thread", in: prompt) ?? ""
        for word in [Rig.subject, Rig.draft] + (1...4).map(Rig.body) {
            #expect(thread.contains(word), "\"\(word)\" isn't in <thread>: \(prompt)")
        }
        #expect(PageContextAcceptanceTests.tagBody("visible", in: prompt) == nil, "\(prompt)")
        #expect(prompt.contains("<you_are_here>") && prompt.contains(Rig.draft), "\(prompt)")
        let surrounding = PageContextAcceptanceTests.tagBody("surrounding", in: prompt) ?? ""
        for word in Rig.notTheThread {
            #expect(!prompt.contains(word), "\"\(word)\" is in @agent's prompt: \(prompt)")
            #expect(!surrounding.contains(word), "\"\(word)\" is in <surrounding>: \(surrounding)")
        }
        let reply = Prompt.replyMessage("<intent>agree</intent>", page: context)
        #expect(reply.contains("<thread>") && !reply.contains("<visible>"), "\(reply)")
        for word in [Rig.subject, Rig.body(4)] {
            #expect(reply.contains(word), "\"\(word)\" isn't in @reply's message: \(reply)")
        }
    }

    /// A new chat beside a long navigation: the box's section is looked for within its pane only, never the navigation.
    @Test func a2_theSurroundingIsChosenWithinTheScope() {
        let left = PageColumn(x: 0), right = PageColumn(x: 500)
        let page = Rig.web([.group([
            .landmark("AXLandmarkNavigation", (1...10).map { left.text(about("\(Rig.navigation)\(two($0)) Earlier chat", 40)) }),
            .group([right.heading("Chatword New chat"), .group([right.field("AXTextArea", "Message", "", focused: true)])]),
        ])])
        let prompt = Rig.context(page).prompt(request: "@agent draft an opening")
        #expect(!prompt.contains(Rig.navigation), "\(prompt)")
        #expect(prompt.contains("<thread>") && prompt.contains("Chatword"), "\(prompt)")
        let reply = Prompt.replyMessage("<intent>hello</intent>", page: Rig.context(page))
        #expect(!reply.contains(Rig.navigation), "\(reply)")
    }

    /// No scope: <visible> as before, the panes in it.
    @Test func a1_noScopeCarriesTheVisiblePageAsBefore() {
        let context = Rig.context(Rig.mailWith { $0.field("AXTextField", "Quick reply", Rig.draft, focused: true) })
        let prompt = context.prompt(request: "@agent summarize this")
        let visible = PageContextAcceptanceTests.tagBody("visible", in: prompt) ?? ""
        for word in [Rig.banner, Rig.navigation, "\(Rig.inbox)01"] {
            #expect(visible.contains(word), "\"\(word)\" isn't in @agent's visible page: \(visible)")
        }
        #expect(!prompt.contains("<thread>"), "\(prompt)")
        let reply = Prompt.replyMessage("<intent>agree</intent>", page: context)
        #expect(reply.contains("<visible>") && !reply.contains("<thread>"), "\(reply)")
    }

    // MARK: - A2: the chip

    @Test func a2_theChipNamesTheThreadThePaneOrJustThePage() {
        let thread = Rig.front(Rig.measuredMailPage()), pane = Rig.front(Rig.shortMailPage())
        let page = Rig.front(Rig.mailWith { $0.field("AXTextField", "Quick reply", Rig.draft, focused: true) })
        #expect(thread.chip(Rig.english) == "Page: \(Rig.title) · this thread", "\(thread.chip(Rig.english))")
        #expect(thread.chip(Rig.chinese) == "网页：\(Rig.title) · 这段对话", "\(thread.chip(Rig.chinese))")
        #expect(pane.chip(Rig.english) == "Page: \(Rig.title) · this pane", "\(pane.chip(Rig.english))")
        #expect(pane.chip(Rig.chinese) == "网页：\(Rig.title) · 这一栏", "\(pane.chip(Rig.chinese))")
        #expect(page.chip(Rig.english) == "Page: \(Rig.title)", "\(page.chip(Rig.english))")
        #expect(page.chip(Rig.chinese) == "网页：\(Rig.title)", "\(page.chip(Rig.chinese))")
    }

    /// A long title is previewed as before, the same in all three chips.
    @Test func a2_aLongTitleIsPreviewedAsBefore() {
        let long = "Re: Re: Fwd: Spring offsite venue shortlist, catering options and the bus timetable - Example Mail"
        let thread = Rig.front(Rig.measuredMailPage(), title: long), pane = Rig.front(Rig.shortMailPage(), title: long)
        let page = Rig.front(Rig.mailWith { $0.field("AXTextField", "Quick reply", Rig.draft, focused: true) }, title: long)
        let suffixes = [(Rig.english, (" · this thread", " · this pane")), (Rig.chinese, (" · 这段对话", " · 这一栏"))]
        for (language, suffixes) in suffixes {
            let plain = page.chip(language)
            #expect(!plain.contains(long) && plain.count < long.count, "not previewed: \(plain)")
            #expect(thread.chip(language) == plain + suffixes.0, "\(thread.chip(language))")
            #expect(pane.chip(language) == plain + suffixes.1, "\(pane.chip(language))")
        }
    }

    /// Every interface language the catalogs list has the two new strings.
    @Test func a2_everyInterfaceLanguageHasTheTwoStrings() throws {
        let core = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: core.appendingPathComponent("Resources/Localizable.xcstrings"))
        let catalog = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try #require(catalog["strings"] as? [String: [String: Any]])
        func value(_ key: String, _ language: String) -> String {
            let localizations = strings[key]?["localizations"] as? [String: Any]
            let unit = (localizations?[language] as? [String: Any])?["stringUnit"] as? [String: Any]
            return unit?["value"] as? String ?? ""
        }
        for language in StringCatalogCheck.languages {
            let page = value("Page: %@", language), thread = value("Page: %@ · this thread", language),
                pane = value("Page: %@ · this pane", language)
            #expect(thread.contains("%@") && thread != page, "\(language): \"\(thread)\"")
            #expect(pane.contains("%@") && pane != page, "\(language): \"\(pane)\"")
            #expect(thread != pane, "\(language): the same for a thread and a pane: \"\(thread)\"")
        }
    }

    /// Rewritten (revision 10; was: the chip in the header naming the thread, then Return). Through a field's session:
    /// "@" and 总结这个: the second row first, its comment naming the thread; Return. The AI gets the thread only.
    @Test func a2_oneAtSummarizeThisShowsTheThreadsChipAndSendsTheThread() async {
        typealias Ask = AskRowsRig
        let chip = "Page: \(Rig.title) · this thread"
        guard let sent = await Ask.expectSecondFirstAndSent(Ask.Request("", "总结这个", pinyin: "zongjiezhege"),
                                                            context: Rig.front(Rig.measuredMailPage()), chip: chip, line: Rig.body(4))
        else { return }
        #expect(sent.contains("总结这个"), "the request isn't in it: \(sent)")
        for word in [Rig.title, Rig.url, Rig.subject, Rig.draft] + (1...4).map(Rig.body) {
            #expect(sent.contains(word), "\"\(word)\" didn't reach the AI: \(sent)")
        }
        for word in Rig.notTheThread {
            #expect(!sent.contains(word), "\"\(word)\" reached the AI: \(sent)")
        }
    }
}
