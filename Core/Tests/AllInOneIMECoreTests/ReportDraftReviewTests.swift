import Foundation
import Testing
import AllInOneIMETestSupport
@testable import AllInOneIMECore

/// What the review of `@reportissue`'s draft (PR #307) found in a field's session, each test one finding: a key for an
/// app with No AI told before its focus, the trace a long sentence pushes out, Translate as You Type's draft taken for
/// the trigger, and Settings' sheet's list (the panel's).
struct ReportDraftReviewTests {
    static let app = "com.example.editor"
    static let noAIApp = "com.example.bank"

    func host(_ model: StubAppleModel, _ trace: ReportTraceRecorder) -> FakeHost {
        var config = Config.default
        config.provider = .apple
        config.uiLanguage = "en"
        config.setOrder([Language.english])
        config.appProfiles = [Self.noAIApp: AppProfile(noAI: true)]
        let fixed = config
        var services = SessionServices(converter: Converter(loadConfig: { fixed }, appleModel: model), loadSettings: { fixed })
        services.reportTrace = trace
        services.recentProblems = { [] }
        services.reportScreenshot = { typed in typed ? .panel : .window }
        let host = FakeHost(services: services)
        host.app = Self.app
        host.focus()
        return host
    }

    static let shiftEnter = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .shift)

    /// Keys for an app with No AI that come before its focus is told (the Mac: a key before activate) are that app's:
    /// only "paused" is kept, as after its focus.
    @Test func keysForAnAppWithNoAIBeforeItsFocusKeepOnlyPaused() {
        let trace = ReportTraceRecorder()
        let host = host(StubAppleModel(), trace)
        var context = host.context
        context.field = FieldInfo(app: Self.noAIApp)
        for letter in "abc" { host.press(KeyEvent(keyCode: 0, characters: String(letter)), with: context) }
        let events = trace.trace.entries.map(\.event)
        #expect(!events.contains { if case .key = $0 { true } else { false } }, "\(events)")
        #expect(events == [.paused], "\(events)")
    }

    /// A sentence after the command longer than the trace holds: what led to the command is still what goes with it, not
    /// the typing of the command.
    @Test func aLongSentenceKeepsWhatLedToTheCommand() throws {
        let model = StubAppleModel(answer: [IssueDraftTests.answer])
        let trace = ReportTraceRecorder()
        let host = host(model, trace)
        host.type("ab")
        host.press(Self.shiftEnter)
        host.type("@reportissue Candidate panel stays open after pressing Shift Enter")
        host.press(enterKey)
        #expect(host.settle { host.composer.phase == .choosing })
        let request = try #require(model.requests.first)
        let issue = try #require(host.composer.pendingIssue)
        #expect(issue.trace.contains { $0.hasSuffix(" ⇧⏎") } && request.prompt.contains("⇧⏎"), "\(issue.trace)")
        #expect(!issue.trace.contains { $0.contains("trigger typed") || $0.contains("command picked") }, "\(issue.trace)")
        #expect(issue.trace.count <= 3, "the command's typing is in it: \(issue.trace)")
    }

    /// The trace stops before the trigger's own key: its last line is what came before "@".
    @Test func theTraceStopsBeforeTheTriggersKey() throws {
        let model = StubAppleModel(answer: [IssueDraftTests.answer])
        let trace = ReportTraceRecorder()
        let host = host(model, trace)
        host.type("ab")
        host.type("@reportissue x")
        host.press(enterKey)
        #expect(host.settle { host.composer.phase == .choosing })
        let issue = try #require(host.composer.pendingIssue)
        #expect(issue.trace.last?.hasSuffix(" letter ×2") == true && !issue.trace.contains { $0.hasSuffix(" punctuation") },
                "\(issue.trace)")
    }

    /// Translate as You Type's draft started by a letter is no command trigger: nothing said of one, no picture kept.
    @Test func translateAsYouTypesDraftIsNoTrigger() {
        let trace = ReportTraceRecorder()
        let host = host(StubAppleModel(), trace)
        _ = host.composer.setTranslateMode(TranslateMode.Session(target: OutputLanguage("fr")))
        trace.panel(shown: true, at: 0, paused: false)
        let start = host.outputs.count
        host.type("h")
        #expect(host.composer.draft == "h", "Translate as You Type collected nothing: \(host.composer.draft)")
        #expect(!trace.trace.entries.contains { $0.event == .triggerTyped }, "\(trace.trace.entries)")
        #expect(!host.outputs[start...].contains(.platform(.reportPicture(.keepPanel))))
    }

    /// What led to the trigger outlasts the ring: the command's typing, however long, pushes none of it out; a trigger
    /// typed where nothing is kept ("paused") marks it too, so an older trigger's isn't what a report gets.
    @Test func whatLedToTheTriggerIsKeptApartFromTheRing() {
        var trace = ReportTrace()
        trace.record(.key(.enter), at: 1)
        trace.record(.triggerTyped, at: 2)
        for second in 0..<ReportTrace.capacity { trace.record(.key(.letter), at: 3 + Double(second) / 100) }
        #expect(trace.lines(at: 10, beforeTrigger: true) == ["-9.0s ⏎"] && trace.lines(at: 10).count == 1)
        trace.record(.paused, at: 4)
        trace.markTrigger()
        #expect(trace.lines(at: 10, beforeTrigger: true) == ["-7.0s letter ×49", "-6.0s paused"])
        trace.clear()
        #expect(trace.lines(at: 10, beforeTrigger: true).isEmpty)
    }

    /// Settings' sheet lists what goes with the issue as the panel does: the diagnostics, the facts, the trace's count.
    @Test func thePanelAndSettingsSheetListTheSame() {
        let draft = IssueDraftTests()
        let report = IssueDraft.template(sentence: "x", context: draft.context, diagnostics: draft.diagnostics)
        #expect(report.filledIn(InterfaceWords(language: "en")) == report.lines + report.facts + ["Event trace: 4 lines (kinds only, no text)"])
        let none = IssueDraft.template(sentence: "x", context: IssueDraft.Context(), diagnostics: draft.diagnostics)
        #expect(none.filledIn(InterfaceWords(language: "en")) == none.lines + none.facts)
    }
}
