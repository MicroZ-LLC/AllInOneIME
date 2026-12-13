import Foundation
import Testing
import AllInOneIMETestSupport
@testable import AllInOneIMECore

/// `@reportissue`'s auto-drafted report (0.7.8, `IssueDraft`): the template, the AI's draft, the body and its cuts, the
/// input scheme's line, and the flow in the composer and a field's session: what is collected, what goes to the AI and
/// into the page, never what was typed.
struct IssueDraftTests {
    var diagnostics: IssueReport.Diagnostics {
        IssueReport.Diagnostics(appVersion: "0.7.8", macOS: "27.2", architecture: "arm64", interfaceLanguage: "en",
                                inputLanguages: ["zh", "en"], languagePacks: ["zh-pinyin 1.0.0"], provider: "apple", model: nil,
                                actionKey: "enter", customCommands: 1, plugins: 0, extensions: 0)
    }

    var context: IssueDraft.Context {
        IssueDraft.Context(trace: ["-9.0s trigger typed", "-8.0s letter ×4", "-5.0s ⇧⏎", "-4.0s panel hidden"],
                           frontApp: "com.example.editor", problems: ["Recent problems (24 h): 1 hang", "hang 5 min ago: $s3Foo3baryyF"])
    }

    /// The query's values as GitHub reads them.
    func query(_ url: URL) -> [String: String] {
        Dictionary(uniqueKeysWithValues: (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
    }

    static let answer = """
        Title: Candidate panel stays open after ⇧⏎ in a text editor

        ### What happened

        After typing pinyin and pressing ⇧⏎, the panel stayed on screen.

        ### Steps to reproduce

        1. Type four letters of pinyin.
        2. Press ⇧⏎.

        ### What you expected

        The panel closes.
        """

    // MARK: - The input scheme

    @Test func theDiagnosticsSayTheSchemeAndTheCharacters() {
        func scheme(_ pinyin: PinyinScheme, _ characters: ChineseCharacters, shapeCode: String? = nil) -> String {
            var config = Config.default
            config.pinyinScheme = pinyin.setting
            config.chineseCharacters = characters
            config.shapeCode = shapeCode
            return IssueReport.Diagnostics.inputScheme(config)
        }
        #expect(scheme(.full, .simplified) == "pinyin, simplified")
        #expect(scheme(.microsoft, .simplified) == "shuangpin (Microsoft), simplified")
        #expect(scheme(.xiaohe, .taiwan) == "shuangpin (Xiaohe), traditional (Taiwan)")
        #expect(scheme(.zhuyin, .taiwan) == "zhuyin, traditional (Taiwan)")
        #expect(scheme(.wubi, .simplified) == "wubi 86, simplified")
        #expect(scheme(.quick, .hongkong) == "quick (sucheng), traditional (Hong Kong)")
        #expect(scheme(.full, .simplified, shapeCode: "moqi") == "pinyin, simplified, shape codes moqi")
        // The line, after the language packs; none for diagnostics made without the settings.
        var config = Config.default
        config.pinyinScheme = PinyinScheme.sogou.setting
        config.chineseCharacters = .simplified
        let lines = IssueReport(title: "", diagnostics: IssueReport.Diagnostics(
            config: config, macOS: "27.2", architecture: "arm64", interfaceLanguage: "en", languagePacks: ["zh-pinyin 1.0.0"],
            plugins: 0, extensions: 0)).lines
        let packs = try? #require(lines.firstIndex { $0.hasPrefix("Language packs:") })
        #expect(packs.map { lines[$0 + 1] } == "Input scheme: shuangpin (Sogou), simplified")
        #expect(!IssueReport(title: "", diagnostics: diagnostics).lines.contains { $0.hasPrefix("Input scheme") })
    }

    // MARK: - The template and the AI's draft

    @Test func theTemplateHasTheSentenceAndTheTraceAsSteps() {
        let report = IssueDraft.template(sentence: "  panel stuck after shift enter ", context: context, diagnostics: diagnostics)
        #expect(report.title == "panel stuck after shift enter" && report.written == nil)
        let body = query(report.url)["body"] ?? ""
        #expect(body.contains("### What happened\n\npanel stuck after shift enter\n\n### Steps to reproduce\n\n1. -9.0s trigger typed\n2. -8.0s letter ×4"))
        #expect(body.contains("### What you expected") && body.contains("### Diagnostics"))
        #expect(body.contains("- Front app: com.example.editor") && body.contains("- Recent problems (24 h): 1 hang"))
        #expect(body.contains("- AllInOneIME: 0.7.8") && !body.contains("Reporter's words"))
        // Nothing written, nothing recorded: the hints stay.
        let empty = IssueDraft.template(sentence: "", context: IssueDraft.Context(), diagnostics: diagnostics)
        #expect(empty.title.isEmpty && query(empty.url)["title"] == "" && (query(empty.url)["body"] ?? "").contains("<!-- What to do to see it again. -->"))
        #expect((query(empty.url)["body"] ?? "").contains("- Front app: -"))
    }

    @Test func theAIsDraftTakesTheTitleAndKeepsTheFactsBelow() throws {
        let template = IssueDraft.template(sentence: "shift enter 后面板不关", context: context, diagnostics: diagnostics)
        let written = try #require(IssueDraft.written(Self.answer, onto: template))
        #expect(written.title == "Candidate panel stays open after ⇧⏎ in a text editor")
        let body = query(written.url)["body"] ?? ""
        #expect(body.hasPrefix("### What happened\n\nAfter typing pinyin"))
        #expect(body.contains("### Steps to reproduce\n\n1. Type four letters of pinyin.") && body.contains("### What you expected"))
        // Not English: the user's words kept, as they were.
        #expect(body.contains("### Reporter's words\n\n> shift enter 后面板不关"))
        // The facts under the AI's text: the diagnostics, the app, the problems, the trace.
        let diagnosticsAt = try #require(body.range(of: "### Diagnostics"))
        #expect(body.range(of: "### What you expected")!.lowerBound < diagnosticsAt.lowerBound)
        let below = body[diagnosticsAt.upperBound...]
        #expect(below.contains("- Front app: com.example.editor") && below.contains("- Event trace (oldest first")
                && below.contains("  - -5.0s ⇧⏎") && below.contains("- AllInOneIME: 0.7.8"))
        // English words aren't repeated.
        let english = try #require(IssueDraft.written(Self.answer, onto: IssueDraft.template(sentence: "panel stuck", context: context,
                                                                                               diagnostics: diagnostics)))
        #expect(!(query(english.url)["body"] ?? "").contains("Reporter's words"))
        // Nothing to show yet: the template stays.
        #expect(IssueDraft.written("Title: half", onto: template) == nil && IssueDraft.written("", onto: template) == nil)
    }

    @Test func anAIsTitleIsOneLineOfEightyAtMost() {
        let template = IssueDraft.template(sentence: "x", context: IssueDraft.Context(), diagnostics: diagnostics)
        let long = "Title: **" + String(repeating: "word ", count: 40) + "**\n\n### What happened\n\nIt broke."
        #expect(IssueDraft.written(long, onto: template)?.title.count == IssueDraft.maxTitleLength)
        #expect(IssueDraft.parse("# Title: Crash on start\n### What happened\nx").title == "Crash on start")
        #expect(IssueDraft.parse("Crash on start\n\n### What happened\nx") == ("Crash on start", "### What happened\nx"))
        #expect(IssueDraft.parse("### What happened\nx") == ("", "### What happened\nx"))
        // No title from the AI: the template's (the sentence).
        #expect(IssueDraft.written("### What happened\n\nIt broke.", onto: template)?.title == "x")
        #expect(IssueDraft.preview(Self.answer).title == "Candidate panel stays open after ⇧⏎ in a text editor")
        #expect(IssueDraft.preview(Self.answer).lines == ["What happened", "After typing pinyin and pressing ⇧⏎, the panel stayed on screen.",
                                                          "Steps to reproduce"])
    }

    @Test func englishIsLatinASCIILetters() {
        #expect(IssueDraft.isEnglish("The panel is stuck (again) at 3pm!") && IssueDraft.isEnglish(""))
        #expect(!IssueDraft.isEnglish("面板卡住了") && !IssueDraft.isEnglish("le panneau est bloqué") && !IssueDraft.isEnglish("パネル"))
    }

    // MARK: - The cuts

    @Test func theTraceIsCutFirstThenTheDiagnosticsThenTheBody() throws {
        let trace = (0..<50).map { "-\($0).0s letter ×\($0 + 1) " + String(repeating: "x", count: 60) }
        let report = IssueDraft.template(sentence: "slow", context: IssueDraft.Context(trace: trace, frontApp: "com.example.editor"),
                                         diagnostics: diagnostics)
        // Too long only with the trace: its oldest go, the latest stay, "…" says so; the diagnostics are whole.
        var big = report
        big.diagnostics.languagePacks = (1...30).map { "pack-\($0) 1.0.0" }
        let url = big.url
        #expect(url.absoluteString.count <= IssueReport.maxURLLength)
        var body = query(url)["body"] ?? ""
        #expect(body.contains("1. …") && !body.contains("-0.0s letter") && body.contains(trace[49]) && body.contains("pack-30"))
        #expect(!body.hasSuffix("- …"))
        // Longer: the whole trace goes, then the diagnostics from the end.
        big.diagnostics.languagePacks = (1...400).map { "pack-\($0) 1.0.0" }
        body = query(big.url)["body"] ?? ""
        #expect(big.url.absoluteString.count <= IssueReport.maxURLLength)
        #expect(!body.contains("letter ×") && body.hasSuffix("- …") && body.contains("- AllInOneIME: 0.7.8") && body.contains("What happened\n\nslow"))
        // An AI's draft too long on its own: cut from its end after the rest, the title whole.
        var written = try #require(IssueDraft.written("Title: Long\n\n### What happened\n\n" + String(repeating: "word ", count: 3000),
                                                     onto: report))
        written.facts = []
        let writtenBody = query(written.url)["body"] ?? ""
        #expect(written.url.absoluteString.count <= IssueReport.maxURLLength && query(written.url)["title"] == "Long")
        #expect(writtenBody.contains("…\n\n### Diagnostics") && writtenBody.hasSuffix("- …") && !writtenBody.contains("letter ×"))
        #expect(!writtenBody.contains("- AllInOneIME: 0.7.8"))  // the diagnostics went before the body was cut
        // The user's own words under the AI's draft go last of the body.
        let wordy = try #require(IssueDraft.written("Title: Long\n\n### What happened\n\nIt broke.", onto: IssueDraft.template(
            sentence: String(repeating: "面板卡住了", count: 600), context: IssueDraft.Context(), diagnostics: diagnostics)))
        #expect(wordy.url.absoluteString.count <= IssueReport.maxURLLength && query(wordy.url)["title"] == "Long")
        let wordyBody = query(wordy.url)["body"] ?? ""
        #expect(wordyBody.contains("### What happened\n\nIt broke.\n\n### Reporter's words\n\n> 面板卡住了")
                && wordyBody.contains("…\n\n### Diagnostics") && wordyBody.hasSuffix("- …"))  // the diagnostics went before
    }

    // MARK: - The request

    @Test func theRequestHasTheSentenceAndTheFactsOnly() {
        let report = IssueDraft.template(sentence: "面板卡住", context: context, diagnostics: diagnostics)
        let prompt = IssueDraft.prompt(for: report)
        #expect(prompt.hasPrefix("The user's words: 面板卡住"))
        #expect(prompt.contains("- Front app: com.example.editor") && prompt.contains("- -5.0s ⇧⏎") && prompt.contains("- AllInOneIME: 0.7.8"))
        #expect(IssueDraft.prompt(for: IssueDraft.template(sentence: "", context: IssueDraft.Context(), diagnostics: diagnostics))
            .contains("The user's words: (none)"))
        // `@reportissue`'s request is told to write an issue in English, not text to insert.
        #expect(Prompt.commandSystem(.reportIssue) == IssueDraft.system && IssueDraft.system.contains("English")
                && IssueDraft.system.contains("Title:") && IssueDraft.system.contains("### Steps to reproduce"))
    }

    /// "Hide sensitive info" goes over the report's request as over any AI command's: the sentence's values never sent.
    @Test func theRequestIsRedactedAsAnyCommandsIs() async throws {
        let host = "redact-report.test"
        StubURLProtocol.register(host: host, .init(status: 200, headers: ["Content-Type": "text/event-stream"], chunks: [
            RedactionTests.claudeAnswer("Title: Mail to [EMAIL_1] fails\n\n### What happened\n\nIt fails.")]))
        var config = Config.default
        config.provider = .anthropic
        config.anthropic.baseURL = "https://\(host)"
        config.redaction = RedactionSettings(enabled: true)
        let fixed = config
        let converter = Converter(client: BedrockClient(session: StubURLProtocol.session()), loadConfig: { fixed },
                                  loadKey: { _, _ in "sk-test" }, loadJargon: { _ in [] })
        let report = IssueDraft.template(sentence: "mail to bob@acme.com fails", context: context, diagnostics: diagnostics)
        var final: ConversionUpdate?
        for try await update in converter.generate(.reportIssue, input: IssueDraft.prompt(for: report)) where update.isFinal { final = update }
        let body = RedactionTests.body(StubURLProtocol.lastRequest(host: host))
        #expect(!body.contains("bob@acme.com") && body.contains("[EMAIL_1]") && body.contains("Steps to reproduce"))
        let written = try #require(IssueDraft.written(final?.result.versions.first?.text ?? "", onto: report))
        #expect(written.title == "Mail to bob@acme.com fails")  // put back in what the user sees
        // Never from an app with No AI.
        var noAIConfig = config
        noAIConfig.appProfiles = ["com.example.bank": AppProfile(noAI: true)]
        let noAI = noAIConfig
        let refusing = Converter(loadConfig: { noAI }, loadKey: { _, _ in "sk-test" })
        await #expect(throws: AppProfile.Refusal.noAI) {
            for try await _ in refusing.generate(.reportIssue, input: "x", app: "com.example.bank") {}
        }
    }

    // MARK: - The composer

    func composer(ai: Bool, screenshot: ReportScreenshot = .none) -> Composer {
        let c = Composer(engine: FakeEngine())
        c.setInputMode(.english)
        c.issueDiagnostics = { diagnostics }
        let context = self.context
        c.report.context = { _ in context }
        c.report.usesAI = { ai }
        c.report.screenshot = { _ in screenshot }
        return c
    }

    func type(_ text: String, _ c: Composer) {
        for ch in text { _ = c.handleKeyDown(ch == "@" ? FakeHost.at : ch == " " ? spaceKey : k(String(ch))) }
    }

    @Test func withTheAIItsDraftStreamsThenOpens() throws {
        let c = composer(ai: true)
        type("@reportissue 面板卡住", c)
        let started = c.handleKeyDown(enterKey).effects
        let id = try #require(started.lazy.compactMap { effect -> Int? in
            if case let .startCommand(command, _, id) = effect, command == .reportIssue { return id } else { return nil }
        }.first)
        #expect(started.contains(.report(.deadline(id: id, seconds: IssueDraft.timeout))) && IssueDraft.timeout == 20)
        let prompt = started.lazy.compactMap { effect -> String? in if case let .startCommand(_, input, _) = effect { return input } else { return nil } }.first
        #expect(prompt == IssueDraft.prompt(for: IssueDraft.template(sentence: "面板卡住", context: context, diagnostics: diagnostics)))
        // The template meanwhile, not to be picked; the AI's title as it comes.
        #expect(c.phase == .translating(id: id) && c.pendingIssue?.title == "面板卡住" && c.choices.first?.isComplete == false)
        _ = c.receive(ConversionResult(versions: [CandidateLine("Title: Candidate panel", isComplete: false)]), isFinal: false, id: id)
        #expect(c.choices.first?.text == "Candidate panel" && c.handleKeyDown(enterKey).effects.isEmpty)
        _ = c.receive(ConversionResult(versions: [CandidateLine(Self.answer)]), isFinal: true, id: id)
        let issue = try #require(c.pendingIssue)
        #expect(c.phase == .choosing && issue.title == "Candidate panel stays open after ⇧⏎ in a text editor" && issue.written != nil)
        #expect(c.choices == [Composer.Choice(label: "⏎", kind: .issue(issue.url), text: issue.title, isComplete: true)])
        // The deadline after it's in: nothing.
        #expect(c.reportTimedOut(id: id).isEmpty)
        // ⏎: the screenshot (the panel's: typed), then the page; nothing inserted.
        let opened = c.handleKeyDown(enterKey).effects
        let copy = try #require(opened.firstIndex(of: .report(.copyScreenshot(panel: true))))
        let open = try #require(opened.firstIndex(of: .openLink(issue.url)))
        #expect(copy < open && opened.contains(.commandUsed("reportissue")) && commits(opened).isEmpty && c.phase == .idle)
    }

    @Test func aFailureOrTheDeadlineLeavesTheTemplate() throws {
        for timesOut in [false, true] {
            let c = composer(ai: true)
            type("@reportissue panel stuck", c)
            _ = c.handleKeyDown(enterKey)
            guard case let .translating(id) = c.phase else { Issue.record("not asked"); continue }
            _ = c.receive(ConversionResult(versions: [CandidateLine("Title: Half", isComplete: false)]), isFinal: false, id: id)
            let effects = timesOut ? c.reportTimedOut(id: id) : c.fail("no key", id: id)
            #expect(c.phase == .choosing && effects.contains(.showPanel) && effects.contains(.cancelConversion) == timesOut)
            #expect(c.pendingIssue?.title == "panel stuck" && c.pendingIssue?.written == nil && c.choices.first?.isComplete == true)
            #expect(!effects.contains { if case .notice = $0 { return true } else { return false } })  // no error stops it
            // An answer after it: nothing.
            #expect(c.receive(ConversionResult(versions: [CandidateLine(Self.answer)]), isFinal: true, id: id).isEmpty)
            #expect(c.handleKeyDown(enterKey).effects.contains { if case .openLink = $0 { return true } else { return false } })
        }
    }

    @Test func escWhileWritingCancelsAndOpensNothing() {
        let c = composer(ai: true)
        type("@reportissue x", c)
        _ = c.handleKeyDown(enterKey)
        let back = c.handleKeyDown(escKey).effects
        #expect(back.contains(.cancelConversion) && c.phase == .drafting && c.draft == "@reportissue x" && c.pendingIssue == nil)
        #expect(!back.contains { if case .openLink = $0 { return true } else { return false } })
    }

    @Test func withoutTheAITheTemplateAtOnce() {
        let c = composer(ai: false)
        type("@reportissue x", c)
        let effects = c.handleKeyDown(enterKey).effects
        #expect(c.phase == .choosing && c.pendingIssue?.trace == context.trace && c.pendingIssue?.facts == context.facts)
        #expect(!effects.contains { if case .startCommand = $0 { return true } else { return false } })
        #expect(!effects.contains { if case .report = $0 { return true } else { return false } })
    }

    @Test func theMenuStartsTheSameWithNothingWritten() throws {
        let c = composer(ai: false)
        let effects = c.reportIssue()
        #expect(effects.contains(.showPanel) && c.phase == .choosing && c.pendingIssue?.title == "" && c.activeCommand == .reportIssue)
        let opened = c.handleKeyDown(enterKey).effects
        #expect(opened.contains(.report(.copyScreenshot(panel: false))) && c.phase == .idle)
        // Esc instead: nothing opened, nothing left.
        _ = c.reportIssue()
        let back = c.handleKeyDown(escKey).effects
        #expect(c.phase == .idle && !back.contains { if case .openLink = $0 { return true } else { return false } })
        // Secure input: not started.
        c.secureInputActive = { true }
        #expect(c.reportIssue().contains(.notice(c.messages.secureInputCommand)) && c.pendingIssue == nil)
    }

    // MARK: - The panel

    @Test func thePanelShowsTheDraftAndSaysNothingIsSent() throws {
        let presenter = PanelPresenter(config: .default, language: "en", terms: .mac)
        let c = composer(ai: true, screenshot: .panel)
        type("@reportissue x", c)
        _ = c.handleKeyDown(enterKey)
        guard case let .translating(id) = c.phase else { throw ReportTestFailure.notAsked }
        _ = c.receive(ConversionResult(versions: [CandidateLine(String(Self.answer.prefix(120)), isComplete: false)]), isFinal: false, id: id)
        var model = presenter.model(for: c)
        #expect(model.rows.first?.text == "Candidate panel stays open after ⇧⏎ in a text editor" && model.rows.first?.isComplete == false)
        #expect(model.rows.first?.secondLine?.contains("What happened") == true)
        #expect(model.note == "Nothing is sent until you click Submit on GitHub")
        if case .loading = model.status {} else { Issue.record("\(model.status)") }
        _ = c.receive(ConversionResult(versions: [CandidateLine(Self.answer)]), isFinal: true, id: id)
        model = presenter.model(for: c)
        #expect(model.rows.first?.isComplete == true && model.rows.first?.label == "⏎")
        guard case let .list(title, items) = model.status else { throw ReportTestFailure.noList }
        #expect(title.hasPrefix("Nothing is sent until you click Submit on GitHub") && items.contains("AllInOneIME: 0.7.8")
                && items.contains("Front app: com.example.editor") && items.contains { $0.hasPrefix("Event trace: 4 lines") })
        // The last line: the screenshot.
        #expect(model.note == "Screenshot copied: press ⌘V on the GitHub page (it replaces the clipboard)")
        #expect(model.footer.hasSuffix("Screenshot copied: press ⌘V on the GitHub page (it replaces the clipboard)"))
        let denied = composer(ai: false, screenshot: .notAllowed)
        _ = denied.reportIssue()
        #expect(presenter.model(for: denied).note == "No screenshot: screen recording isn't allowed")
        let none = composer(ai: false)
        _ = none.reportIssue()
        #expect(presenter.model(for: none).note == nil && presenter.model(for: none).rows.first?.text == "(write the title on GitHub)")
    }

    enum ReportTestFailure: Error { case notAsked, noList }
}

/// `@reportissue` in a field's session (0.7.8): the trace every key adds to, what the report's request and page hold, and
/// what never gets in (S6).
struct IssueDraftSessionTests {
    static let app = "com.example.editor"

    func host(_ model: StubAppleModel, noAI: Bool = false, _ trace: ReportTraceRecorder = ReportTraceRecorder()) -> FakeHost {
        var config = Config.default
        config.provider = .apple
        config.uiLanguage = "en"
        config.setOrder([Language.english])
        if noAI { config.appProfiles = [Self.app: AppProfile(noAI: true)] }
        let fixed = config
        var services = SessionServices(converter: Converter(loadConfig: { fixed }, appleModel: model), loadSettings: { fixed })
        services.reportTrace = trace
        services.recentProblems = { ["Recent problems (24 h): 1 hang"] }
        services.reportScreenshot = { typed in typed ? .panel : .window }
        let host = FakeHost(services: services)
        host.app = Self.app
        host.focus()
        return host
    }

    func requestID(_ host: FakeHost) -> Int? {
        if case let .translating(id) = host.composer.phase { return id }
        return nil
    }

    @Test func nothingTypedGoesInTheTraceTheRequestOrThePage() throws {
        let model = StubAppleModel(answer: [IssueDraftTests.answer])
        let trace = ReportTraceRecorder()
        let host = host(model, trace)
        host.type("hunter2 Secret")
        host.press(KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .shift))
        host.type("@reportissue it broke")
        host.press(enterKey)
        #expect(host.settle { host.composer.phase == .choosing })
        let request = try #require(model.requests.first)
        #expect(request.instructions.contains(IssueDraft.system.prefix(60)))
        #expect(request.prompt.contains("The user's words: it broke") && request.prompt.contains("- Front app: \(Self.app)"))
        #expect(request.prompt.contains("letter ×6") && request.prompt.contains("⇧⏎") && request.prompt.contains("Recent problems"))
        let issue = try #require(host.composer.pendingIssue)
        #expect(issue.title == "Candidate panel stays open after ⇧⏎ in a text editor")
        host.press(enterKey)
        let page = try #require(host.opened.last)
        #expect(page.hasPrefix(IssueReport.newIssueAddress))
        let everything = [request.prompt, page, page.removingPercentEncoding ?? "", trace.trace.lines(at: 0).joined()].joined(separator: "\n")
        for typed in ["hunter2", "Secret", "hunter", "ecret"] { #expect(!everything.contains(typed), "\(typed) got out") }
        // The trace stops before the command's trigger: the command's own typing isn't in what was sent.
        #expect(!request.prompt.contains("trigger typed") && !request.prompt.contains("command picked"))
        // No panel when the trigger was typed: none kept, the front window's on ⏎, put on the clipboard before the page opened.
        #expect(!host.platformActions.contains(.reportPicture(.keepPanel)) && host.platformActions.last == .reportPicture(.copy(panel: false)))
        let copyAt = try #require(host.outputs.firstIndex(of: .platform(.reportPicture(.copy(panel: false)))))
        let openAt = try #require(host.outputs.firstIndex(of: .open(page)))
        #expect(copyAt < openAt)
        // Its AI request in the trace, by kind.
        let events = trace.trace.entries.map(\.event)
        #expect(events.contains(.aiStarted) && events.contains(.aiFinished) && events.contains(.commandPicked("report")))
    }

    /// The panel up as the trigger is typed: its picture kept first (before the command list takes its place), said in the
    /// panel, and put on the clipboard on ⏎; started from the menu, the front window's instead.
    @Test func thePanelAsItWasBeforeTheCommand() throws {
        let trace = ReportTraceRecorder()
        let host = host(StubAppleModel(hangs: true), trace)
        trace.panel(shown: true, at: 0, paused: false)  // a panel of ours up (a list, candidates)
        let start = host.outputs.count
        host.type("@")
        let typed = Array(host.outputs[start...])
        // Kept first: before anything shows the command list in the panel's place.
        let kept = try #require(typed.firstIndex(of: .platform(.reportPicture(.keepPanel))), "\(typed)")
        #expect(kept < (typed.firstIndex { if case .panel = $0 { return true } else { return false } } ?? typed.endIndex), "\(typed)")
        host.type("reportissue x")
        host.press(enterKey)
        let id = try #require(requestID(host))
        host.fireTimers { $0 == .reportDraft(id) }
        #expect(host.panel?.note == "Screenshot copied: press ⌘V on the GitHub page (it replaces the clipboard)")
        host.press(enterKey)
        #expect(host.platformActions.last == .reportPicture(.copy(panel: true)))
        // The menu's: no command typed, the front window's.
        host.send(.focus(FieldInfo(app: Self.app)))
        host.composer.setInputMode(.english)
        let started = host.session.apply(host.composer.reportIssue())
        let menuID = try #require(requestID(host))
        #expect(started.contains(.startTimer(.reportDraft(menuID), after: IssueDraft.timeout)))
        host.send(.timer(.reportDraft(menuID)))
        host.press(enterKey)
        #expect(host.platformActions.last == .reportPicture(.copy(panel: false)))
    }

    @Test func secureInputAndNoAIKeepOnlyPaused() throws {
        let trace = ReportTraceRecorder()
        let secure = host(StubAppleModel(), trace)
        secure.secure = true
        secure.type("p4ssw0rd")
        secure.press(enterKey)
        #expect(trace.trace.entries.map(\.event) == [.paused])
        // In an app with No AI: paused too, and the report is the template, nothing asked.
        let model = StubAppleModel(answer: [IssueDraftTests.answer])
        let quiet = ReportTraceRecorder()
        let noAI = host(model, noAI: true, quiet)
        noAI.type("abc")
        noAI.type("@reportissue it broke")
        noAI.press(enterKey)
        #expect(quiet.trace.entries.map(\.event) == [.paused])
        #expect(noAI.composer.phase == .choosing && model.requests.isEmpty && noAI.composer.pendingIssue?.title == "it broke")
        let kept = try #require(noAI.composer.pendingIssue?.trace)
        #expect(kept.count == 1 && kept[0].hasSuffix(" paused"))
    }

    @Test func pastTwentySecondsTheTemplate() throws {
        let model = StubAppleModel(hangs: true)
        let host = host(model)
        host.type("@reportissue slow")
        host.press(enterKey)
        let id = try #require(requestID(host))
        #expect(host.timers.contains(.reportDraft(id)) && host.timerDelays[.reportDraft(id)] == 20)
        host.fireTimers { $0 == .reportDraft(id) }
        #expect(host.composer.phase == .choosing && host.composer.pendingIssue?.title == "slow" && host.composer.pendingIssue?.written == nil)
        #expect(host.panel?.rows.first?.text == "slow" && host.panel?.rows.first?.isComplete == true)
    }
}
