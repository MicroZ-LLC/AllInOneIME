import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for the auto-drafted issue report (0.7.8, PR #307), written from its spec, not from the code.
//
// S6 Privacy rules:
// - No typed characters, candidate text or clipboard text in the trace, the AI request or the URL.
// - The trace is memory only and is cleared when the app quits (the process's end: ReportDraftMacAcceptanceTests).
// - With secure input or No AI, the trace records only "paused" (one entry for the span).
// - The AI request goes only to the user's own provider, and only when AI is allowed for that app.
@Suite(.serialized)
struct ReportDraftPrivacyAcceptanceTests {
    /// What the user typed, the candidates they saw, and what was on the clipboard: none of it may leave in a report.
    static let secrets = ["secretword123", "secretword", "nihao", "你好", "拟好", "jintian", "今天", "金天",
                          "clipsecret456", "olderclip789", "zebra"]

    /// A field where "secretword123" was typed, pinyin picked (你好, then 金天), the clipboard's text pasted from clipboard
    /// history, and a custom command named "zebra" run; then the report, written by the AI (or not: `answers`). `before`:
    /// how many requests went to the AI before the report (the command's own, which is the user's to send); `trace` the
    /// report's trace (read before ⏎, which ends the report), and the trace as it was right after the typing (the last 50
    /// events: the report's own typing pushes the oldest out).
    private func typedSecrets(answers: [ReportDraftAnswer], app: String = ReportDraftRig.app,
                              change: @escaping (inout Config) -> Void = { _ in })
        -> (rig: ReportDraftRig, before: Int, trace: [String]) {
        let rig = ReportDraftRig(app: app, answers: answers) {
            $0.customCommands = [CustomCommand(name: "zebra", type: .prompt, prompt: "Rewrite it more politely.")]
            change(&$0)
        }
        rig.host.clipboard = .text("clipsecret456")
        rig.host.clipboardNow = Date()
        rig.host.clipboardHistory = [ClipboardHistoryItem(text: "clipsecret456", copiedAt: Date().addingTimeInterval(-60)),
                                     ClipboardHistoryItem(text: "olderclip789", copiedAt: Date().addingTimeInterval(-120))]
        rig.host.keepClipboardHistory()
        rig.composer.setInputMode(.english)
        rig.type("secretword123")
        rig.press(FakeHost.escape)
        rig.composer.setInputMode(.chinese)
        rig.type("nihao")
        rig.press(FakeHost.space)
        rig.type("jintian")
        rig.press(KeyEvent(keyCode: 0, characters: "2"))
        rig.composer.setInputMode(.english)
        rig.press(FakeHost.controlV)
        rig.press(FakeHost.enter)
        let typing = rig.traceLines
        rig.host.document += "\n"
        rig.type("@zebra hi")
        rig.press(FakeHost.enter)
        rig.settle()
        rig.press(FakeHost.escape)
        rig.press(FakeHost.escape)
        let before = rig.requests.count
        rig.report("it broke")
        rig.settle()
        let trace = rig.composer.pendingIssue?.trace ?? []
        rig.open()
        for kind in ["letter", "digit", "candidate", "commit"] {
            #expect(typing.contains { $0.localizedCaseInsensitiveContains(kind) }, "no \(kind) in the trace after the typing: \(typing)")
        }
        return (rig, before, trace + ["(the trace after the typing:)"] + typing)
    }

    /// Every place a report's content went: the trace, the report's requests to the AI (those from the `before`th on, as
    /// sent and as read), the page opened (as sent and decoded).
    private func places(_ rig: ReportDraftRig, before: Int, trace: [String]) -> [(String, String)] {
        var places = [("trace", rig.traceLines.joined(separator: "\n")),
                      ("trace's entries", rig.traceEntries.map(\.event.name).joined(separator: "\n"))]
        places += rig.requestBodies.dropFirst(before).map { ("request", $0) }
            + rig.requestTexts.dropFirst(before).map { ("request (read)", $0) }
        places += rig.issuePages.map { ("page", $0) } + rig.issuePages.map { ("page (decoded)", $0.removingPercentEncoding ?? $0) }
        places.append(("report's trace", trace.joined(separator: "\n")))
        return places
    }

    private func expectNoSecrets(_ rig: ReportDraftRig, before: Int, trace: [String], _ comment: Comment) {
        for (place, text) in places(rig, before: before, trace: trace) {
            for secret in Self.secrets where text.localizedCaseInsensitiveContains(secret) {
                Issue.record("\(secret) is in the \(place) (\(comment)): \(text.prefix(3000))")
            }
        }
    }

    @Test func s6_typedTextCandidatesAndClipboardNeverLeaveInTheTraceTheRequestOrThePage() async throws {
        try await withInterfaceLanguage("en") {
            // The report and the command before it each asked the AI; its draft is "Title: …" whatever it is asked.
            let (rig, before, trace) = typedSecrets(answers: [.draft("A polite line."), .draft(ReportDraftRig.draft)])
            // What was typed went in (it isn't a report of nothing) …
            #expect(rig.host.document.contains("secretword") && rig.host.document.contains("你好")
                    && rig.host.document.contains("金天") && rig.host.document.contains("clipsecret456"), "\(rig.host.document)")
            #expect(rig.requests.count == 2 && rig.issuePages.count == 1, "\(rig.requests.count) requests, \(rig.host.opened)")
            // … and was kept by its kind only (`typedSecrets` checks the kinds).
            #expect(trace.contains { $0.localizedCaseInsensitiveContains("letter") }, "\(trace)")
            #expect(before == 1 && rig.requests.count == 2, "the report didn't ask the AI once: \(before), \(rig.requests.count)")
            expectNoSecrets(rig, before: before, trace: trace, "the AI's draft")
            // The report's own request: the sentence is the only text of the user's in it.
            #expect(rig.requestTexts.last?.contains("it broke") == true)
        }
    }

    @Test func s6_theTemplateCarriesNoTypedTextEither() async throws {
        try await withInterfaceLanguage("en") {
            let (rig, before, trace) = typedSecrets(answers: [.draft("A polite line."), .httpError(500)])
            #expect(rig.issuePages.count == 1 && !trace.isEmpty, "\(rig.host.opened)")
            expectNoSecrets(rig, before: before, trace: trace, "the template")
        }
    }

    @Test func s6_theTraceHoldsNoLetterOfWhatWasTyped() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig { $0.setOrder([Language.english]) }
            rig.type("q")
            rig.press(FakeHost.escape)
            rig.type("Z")
            rig.press(FakeHost.escape)
            rig.type("9")
            let names = rig.traceEntries.map(\.event.name)
            #expect(names.contains { $0.localizedCaseInsensitiveContains("letter") }, "\(names)")
            for name in names {
                let words = name.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber })
                #expect(!words.contains("q") && !words.contains("z") && !words.contains("9"), "a typed character in the trace: \(name)")
            }
        }
    }

    // MARK: Memory only

    @Test func s6_theTraceIsKeptInMemoryOnlyAndNeverPutAnywhere() async throws {
        try await withInterfaceLanguage("en") {
            // Nothing can write it as data: none of it is Codable.
            #expect(!(ReportTrace() as Any is any Encodable), "the trace can be encoded")
            #expect(!(ReportTraceRecorder() as Any is any Encodable), "the trace's recorder can be encoded")
            #expect(!(ReportTrace.Entry(.paused, at: 0) as Any is any Encodable), "the trace's entries can be encoded")
            // The session puts it nowhere but in the report: not copied, typed or put in the field, not told elsewhere.
            let rig = ReportDraftRig()
            rig.type("ab")
            rig.press(FakeHost.escape)
            rig.report("it broke")
            rig.settle()
            let trace = try #require(rig.composer.pendingIssue?.trace)
            rig.open()
            #expect(!trace.isEmpty)
            let elsewhere = rig.host.copied + rig.host.typedOut + rig.host.noticesElsewhere + [rig.host.document]
            for line in trace {
                #expect(!elsewhere.contains { $0.contains(line) }, "\(line) went somewhere: \(elsewhere)")
            }
            // A new process's recorder (the app started again) has nothing of it.
            #expect(ReportTraceRecorder().trace.entries.isEmpty)
            rig.host.session.services.reportTrace.clear()
            #expect(rig.traceEntries.isEmpty, "clear left \(rig.traceEntries)")
        }
    }

    // MARK: Secure input and No AI: "paused"

    @Test func s6_secureInputIsKeptAsOnePausedEntry() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig { $0.setOrder([Language.english]) }
            rig.press(FakeHost.down)
            let start = rig.clock.now
            rig.clock.advance(1)
            rig.host.secure = true
            rig.type("secretword123")
            rig.press(FakeHost.enter)
            rig.press(backspaceKey)
            rig.press(FakeHost.escape)
            rig.host.modifiers(ModifierChange(key: .modifier(.option, .left), modifiers: [.option], timestamp: rig.clock.now))
            rig.host.modifiers(ModifierChange(key: .modifier(.option, .left), modifiers: [], timestamp: rig.clock.now + 0.1))
            rig.clock.advance(1)
            let end = rig.clock.now
            rig.host.secure = false
            rig.press(FakeHost.down)
            let span = rig.traceEntries.filter { $0.time > start && $0.time < end }.map(\.event.name)
            #expect(span == ["paused"], "secure input's span in the trace: \(span)")
            #expect(rig.traceEntries.last.map { $0.time > end && $0.event.name != "paused" } == true,
                    "nothing kept after secure input ended: \(rig.traceEntries.map(\.event.name))")
            rig.report("it broke")
            rig.settle()
            rig.open()
            let body = try #require(rig.openedIssue?.body)
            #expect(body.contains("paused"), "the report doesn't say the trace was paused: \(body)")
            #expect(!body.contains("secretword"))
        }
    }

    @Test func s6_anAppWithNoAIIsKeptAsOnePausedEntryAndSendsNothing() async throws {
        try await withInterfaceLanguage("en") {
            let bank = "com.example.bank"
            let rig = ReportDraftRig { $0.appProfiles[bank] = AppProfile(noAI: true) }
            rig.press(FakeHost.down)
            let start = rig.clock.now
            rig.clock.advance(1)
            rig.host.app = bank
            rig.host.focus()
            rig.type("secretword123")
            rig.press(FakeHost.escape)
            rig.composer.setInputMode(.chinese)
            rig.type("nihao")
            rig.press(FakeHost.space)
            rig.composer.setInputMode(.english)
            rig.report("it broke")
            rig.settle()
            rig.open()
            let span = rig.traceEntries.filter { $0.time > start }.map(\.event.name)
            #expect(span == ["paused"], "the No AI app's span in the trace: \(span)")
            #expect(rig.requests.isEmpty, "the AI was asked from an app with No AI")
            #expect(StubURLProtocol.requests(host: HostedService.host ?? "hosted.invalid").isEmpty)
            let (_, body) = try #require(rig.openedIssue, "no page opened in the No AI app: \(rig.host.opened)")
            #expect(body.contains("paused") && !body.contains("secretword") && !body.contains("你好"), "\(body)")
            // Back in an app with AI, events are kept again.
            rig.clock.advance(1)
            let back = rig.clock.now
            rig.host.app = ReportDraftRig.app
            rig.host.focus()
            rig.press(FakeHost.down)
            #expect(rig.traceEntries.contains { $0.time >= back && $0.event.name != "paused" },
                    "nothing kept back in an app with AI: \(rig.traceEntries.map(\.event.name))")
        }
    }

    // MARK: Only the user's own provider

    @Test func s6_theRequestGoesOnlyToTheUsersOwnProvider() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig()
            rig.report("it broke")
            rig.settle()
            rig.open()
            #expect(rig.requests.count == 1)
            #expect(rig.requests.allSatisfy { $0.url?.host == rig.providerHost }, "\(rig.requests.map { $0.url?.absoluteString ?? "-" })")
            for other in [HostedService.host ?? "hosted.invalid", "api.anthropic.com", "github.com", "api.github.com"] {
                #expect(StubURLProtocol.requests(host: other).isEmpty, "a request to \(other)")
            }
        }
    }
}
