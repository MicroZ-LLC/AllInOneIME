import CoreGraphics
import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for "the window in front is out of 0.7.7" (owner, 2026-12-07), written from the task's text by a
// separate agent (AGENTS.md rule 11), not from FrontContextOffTests. The feature stays in the code behind
// `Features.frontContext`, shipped false: these tests run with the switch as shipped (no `FrontContextOn`). What 0.7.6
// did is read back from the same keys in a field where the privacy switch (`agentPageContext`) is off and the shell has
// nothing: there neither the feature nor the Chrome page can act, which is what a request typed after @ did in 0.7.6
// outside Chrome. Stand-ins are those of FrontContextAcceptanceTests.

struct FrontContextOffAcceptanceTests {
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell
    typealias Request = FrontContextRevision5AcceptanceTests.Request
    typealias Follows = FrontContextFollowsTextAcceptanceTests

    static let chrome = "com.google.Chrome"
    static let finder = "com.apple.finder"
    static let apps = [Suite.slackApp, chrome, finder]

    static let requests: [Request] = [
        Request("", "总结这个", pinyin: "zongjiezhege"),
        Request("", "summarize this"),
        Request("", "这个怎么回", pinyin: "zhegezenmehui"),
        Request("translate", "this page"),
        Request("reply", "这个怎么回", pinyin: "zhegezenmehui"),
    ]

    struct Case: Sendable, CustomTestStringConvertible {
        var app: String
        var request: Request
        var testDescription: String { "\(request.draft) in \(app)" }
    }

    static let cases: [Case] = apps.flatMap { app in requests.map { Case(app: app, request: $0) } }

    /// The field as 0.7.6 had it: the window's reader unasked for (the privacy switch off: nothing the feature or the page
    /// could add).
    static func zeroSevenSix(_ request: Request, app: String, selected: String? = nil,
                             recognizer: (any TextRecognizer)? = nil) -> Field {
        Field(Shell(nil), config: Suite.config(switchOn: false), app: app, english: request.english, selected: selected,
              recognizer: recognizer)
    }

    /// Everything the field shows: the panel's header, notices and rows.
    static func shown(_ field: Field) -> [String] {
        field.headersShown + field.noticesSaid + [field.host.panel.map { Suite.text(of: $0) } ?? ""]
    }

    // MARK: - (a) No read, no chip, no "Reading…", no hint; one action key sends what was typed

    @Test(arguments: cases)
    func a_noReadNoChipNoHintAndTheKeySendsWhatWasTyped(item: Case) async {
        let today = Self.zeroSevenSix(item.request, app: item.app)
        item.request.write(today)
        await today.wait(0.8)
        let todaySent = await today.returnSends()?.prompt

        let field = Field(Shell(Suite.window), app: item.app, english: item.request.english)
        item.request.write(field)
        #expect(field.host.composer.draft == item.request.draft, "\(field.host.composer.draft)")
        await field.wait(0.8)  // longer than the typing pause the feature used
        #expect(field.shell.asks == 0, "the shell was asked \(field.shell.asks) times for the window")
        #expect(!field.headersShown.contains(Suite.reading), "\(field.headersShown)")
        #expect(!field.headersShown.contains { $0.hasPrefix("Notes:") }, "a chip: \(field.headersShown)")
        let sent = await field.returnSends()?.prompt
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "asked \(field.shell.asks), read \(field.shell.reads)")
        #expect(!field.headersShown.contains(Suite.reading), "\(field.headersShown)")
        #expect(!field.headersShown.contains { $0.hasPrefix("Notes:") }, "a chip: \(field.headersShown)")
        #expect(sent != nil, "the request wasn't sent")
        #expect(sent?.contains(Suite.marker) != true, "the window went: \(sent ?? "")")
        #expect(sent == todaySent, "now: \(sent ?? "nil"); in 0.7.6: \(todaySent ?? "nil")")
        // No hint of its own (about a screenshot or anything else): what is said is what 0.7.6 said.
        #expect(field.noticesSaid == today.noticesSaid, "notices now: \(field.noticesSaid); in 0.7.6: \(today.noticesSaid)")
        #expect(field.headersShown == today.headersShown, "headers now: \(field.headersShown); in 0.7.6: \(today.headersShown)")
    }

    /// A selection is what the request is about, as in 0.7.6, and the window isn't asked for.
    @Test(arguments: apps)
    func a_aSelectionIsWhatItIsAboutAsIn076(app: String) async {
        let selected = "The board meets on Thursday."
        let request = Request("", "总结这个", pinyin: "zongjiezhege")
        let today = Self.zeroSevenSix(request, app: app, selected: selected)
        request.write(today)
        await today.wait(0.8)
        let todaySent = await today.returnSends()?.prompt

        let field = Field(Shell(Suite.window), app: app, selected: selected)
        request.write(field)
        await field.wait(0.8)
        let sent = await field.returnSends()?.prompt
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "asked \(field.shell.asks), read \(field.shell.reads)")
        #expect(sent?.contains(selected) == true, "the selection isn't what it is about: \(sent ?? "nil")")
        #expect(sent == todaySent, "now: \(sent ?? "nil"); in 0.7.6: \(todaySent ?? "nil")")
    }

    /// A pasted screenshot (on @question, where the existing tests paste one) goes as in 0.7.6: its text is sent, and the window isn't asked for.
    @Test(arguments: apps)
    func a_aPastedScreenshotGoesAsIn076(app: String) async {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let today = Self.zeroSevenSix(Request("question", "这个是什么意思", pinyin: "zhegeshishenmeyisi"), app: app, recognizer: Suite.Recognizer())
        today.host.clipboard = .image(png)
        today.pick("question")
        today.press(FakeHost.controlV)
        #expect(await today.settle { !today.host.composer.readingScreenshot && !today.header.isEmpty }, "0.7.6: \(today.header)")
        today.write(pinyin: "zhegeshishenmeyisi")
        await today.wait(0.8)
        let todaySent = await today.returnSends()?.prompt

        let field = Field(Shell(Suite.window), app: app, recognizer: Suite.Recognizer())
        field.host.clipboard = .image(png)
        field.pick("question")
        field.press(FakeHost.controlV)
        #expect(await field.settle { !field.host.composer.readingScreenshot && !field.header.isEmpty }, "\(field.header)")
        field.write(pinyin: "zhegeshishenmeyisi")
        await field.wait(0.8)
        let sent = await field.returnSends()?.prompt
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "asked \(field.shell.asks), read \(field.shell.reads)")
        #expect(sent?.contains("Invoice 2291") == true, "the screenshot's text doesn't go: \(sent ?? "nil")")
        #expect(sent?.contains(Suite.marker) != true, "the window went: \(sent ?? "")")
        #expect(sent == todaySent, "now: \(sent ?? "nil"); in 0.7.6: \(todaySent ?? "nil")")
        #expect(!field.headersShown.contains { $0.hasPrefix("Notes:") }, "a window chip beside the screenshot: \(field.headersShown)")
    }

    // MARK: - (b) One @'s rows keep the order of 0.7.6

    /// The rows and the row chosen are those of a field where the feature can't act. 0.7.8 ("pickable drafts", point 0,
    /// the owner's) puts Ask AI first for any free text such as "总结这个", in both: what this checked before ("Ask AI was
    /// moved first" by the window) is now the general rule, so the check is that the window adds nothing to it.
    @Test(arguments: apps)
    func b_oneAtsRowsForSummarizeThisAreTheOnesOf076(app: String) async {
        let request = Request("", "总结这个", pinyin: "zongjiezhege")
        let today = Self.zeroSevenSix(request, app: app)
        request.write(today)
        await today.wait(0.8)
        let todayRows = Follows.rows(today)
        #expect(!todayRows.isEmpty, "the premise: 0.7.6 listed rows")

        let field = Field(Shell(Suite.window), app: app)
        request.write(field)
        await field.wait(0.8)
        #expect(Follows.rows(field) == todayRows, "now: \(Follows.rows(field)); in 0.7.6: \(todayRows)")
        #expect(field.host.panel?.highlighted == today.host.panel?.highlighted,
                "chosen now: \(String(describing: field.host.panel?.highlighted)); in 0.7.6: \(String(describing: today.host.panel?.highlighted))")
        #expect(Follows.rows(field).first?.contains("Ask AI") == true, "0.7.8: free text has Ask AI first: \(Follows.rows(field))")
        #expect(Follows.rows(field).filter { $0.contains("Ask AI") }.count == 1, "\(Follows.rows(field))")
        #expect(field.shell.asks == 0, "asked \(field.shell.asks) times")
    }

    // MARK: - (c) @agent and @reply in Chrome take the page; with the caret in a reply box, only its thread

    typealias Rig = PageScopeRig

    /// A Chrome field whose page the shell reads (`SessionServices.page`): @agent's prompt and the model's requests kept.
    final class ChromeField {
        let host: FakeHost
        let model = Suite.Model()
        let agent = Locked<[String]>(initialState: [])
        let pageReads = Locked<Int>(initialState: 0)

        init(page: PageContext, config: Config = Suite.config()) {
            let engine = FakeEngine()
            engine.dictionary.merge(Suite.pinyin) { $1 }
            let (model, agent, pageReads) = (model, agent, pageReads)
            var services = SessionServices(converter: Converter(loadConfig: { config }, loadJargon: { _ in [] }, appleModel: model),
                                           loadSettings: { config })
            services.levelOne = { .engine(engine) }
            services.page = { _ in
                PageSource(wake: {}, release: {}, reader: {
                    { @Sendable () -> PageContext? in
                        pageReads.withLock { $0 += 1 }
                        return page
                    }
                })
            }
            // Config.claudeInBackground is off: @agent runs in Terminal.
            services.runInTerminal = { _, prompt in agent.withLock { $0.append(prompt) } }
            services.frontContext = { _ in nil }
            host = FakeHost(services: services)
            host.app = FrontContextOffAcceptanceTests.chrome
            host.focus()
            host.composer.setInputMode(.english)
        }

        func settle(until condition: () -> Bool) async -> Bool {
            let deadline = Date().addingTimeInterval(Suite.patience)
            while true {
                if host.settle(timeout: 0, until: condition) { return true }
                if Date() >= deadline { return false }
                try? await Task.sleep(nanoseconds: 10_000_000)
            }
        }

        /// "@agent summarize this" and the action key: the prompt the agent got.
        func agentPrompt() async -> String? {
            host.type("@agent")
            host.press(FakeHost.tab)
            host.type("summarize this")
            host.press(FakeHost.enter)
            _ = await settle { !agent.withLock { $0 }.isEmpty }
            return agent.withLock { $0 }.first
        }

        /// "@reply agree" and the action key: the request the model got.
        func replyRequest() async -> String? {
            host.type("@reply")
            host.press(FakeHost.tab)
            host.type("agree")
            host.press(FakeHost.enter)
            _ = await settle { !model.requests.isEmpty }
            return model.requests.first?.prompt
        }
    }

    static let article = PageContext(url: "https://example.com/news/1", title: "Quarterly results",
                                     visible: "Quarterly results\nRevenue rose 4% (\(Suite.marker)).")

    @Test func c_agentInChromeTakesThePageAsIn076() async {
        let field = ChromeField(page: Self.article)
        let prompt = await field.agentPrompt()
        #expect(prompt?.contains(Suite.marker) == true, "the page isn't in @agent's prompt: \(prompt ?? "nil")")
        #expect(prompt?.contains("summarize this") == true, "\(prompt ?? "nil")")
        #expect(field.pageReads.withLock { $0 } == 1, "the page was read \(field.pageReads.withLock { $0 }) times")
    }

    @Test func c_replyInChromeTakesThePageAsIn076() async {
        let field = ChromeField(page: Self.article)
        let sent = await field.replyRequest()
        #expect(sent?.contains(Suite.marker) == true, "the page isn't in @reply's request: \(sent ?? "nil")")
        #expect(field.pageReads.withLock { $0 } == 1, "the page was read \(field.pageReads.withLock { $0 }) times")
    }

    /// The caret in a reply box of an open email: the thread, in one shape (`<thread>`, no `<visible>` page beside it),
    /// and nothing of the inbox around it.
    @Test func c_withTheCaretInAReplyBoxOnlyItsThreadGoes() async throws {
        let page = Rig.context(Rig.measuredMailPage())
        let agent = await ChromeField(page: page).agentPrompt()
        let reply = await ChromeField(page: page).replyRequest()
        for (name, sent) in [("@agent", agent), ("@reply", reply)] {
            let text = try #require(sent, "\(name) sent nothing")
            #expect(text.contains(Rig.subject), "\(name): the subject isn't in it: \(text)")
            #expect(text.contains(Rig.body(4)), "\(name): the thread's message isn't in it: \(text)")
            #expect(text.contains("<thread>"), "\(name): no <thread>: \(text)")
            #expect(!text.contains("<visible>"), "\(name): the page's visible text goes beside the thread: \(text)")
            for word in Rig.notTheThread {
                #expect(!text.contains(word), "\(name): \"\(word)\" (outside the thread) is sent: \(text)")
            }
        }
    }

    // MARK: - (d) The Settings document's privacy switch

    @Test(arguments: [("en", "@agent and @reply take the Chrome page along"), ("zh", "@agent 和 @reply 带上 Chrome 里的网页")])
    func d_thePrivacySwitchReadsAsIn076(language: String, label: String) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("front-off-settings-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("config.json")
        try Data(#"{"inputLanguages":["zh","en"],"uiLanguage":"\#(language)"}"#.utf8).write(to: url)
        let library = PluginLibrary(directory: folder.appendingPathComponent("plugins"))
        let service = SettingsService(store: SettingsStore(configURL: url), platform: .mac, library: library, secrets: .inMemory())
        let field = try #require(service.document().field("agentPageContext"))
        #expect(field.label == label, "\(field.label)")
    }
}
