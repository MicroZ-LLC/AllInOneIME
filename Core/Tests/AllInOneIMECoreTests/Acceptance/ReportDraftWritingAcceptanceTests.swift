import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for the auto-drafted issue report (0.7.8, PR #307), written from its spec, not from the code.
//
// S3 The draft:
// - With an AI provider set and the front app not No AI: the AI is sent the user's sentence and S2 (trace, scheme, app,
//   problems, diagnostics), and asked for an English title of at most 80 characters and the sections "What happened",
//   "Steps to reproduce" (from the trace) and "What you expected".
// - A sentence not in English is kept in the body under "Reporter's words".
// - The sentence goes through "Hide sensitive info" when it is on, as other AI requests do.
// - No AI (no provider, a No AI app, a request that fails or takes more than 20 s): the fixed template; the sentence is
//   the title and "What happened", the trace the steps. No error stops the report.
// - The trace, scheme, app and problems also go in the body as a "Diagnostics" block below the AI's text.
@Suite(.serialized)
struct ReportDraftWritingAcceptanceTests {
    static let problem = "hang 5 min ago: $s11AllInOneIME15InputControllerC6handleyyF"

    /// A field where pinyin was typed and a candidate picked, then the report started with `sentence`.
    private func typedThenReported(_ rig: ReportDraftRig, _ sentence: String) {
        rig.composer.setInputMode(.chinese)
        rig.type("nihao")
        rig.press(FakeHost.space)
        rig.composer.setInputMode(.english)
        rig.report(sentence)
    }

    /// The template's sections, as the spec has them: the sentence as the title and what happened, the trace as the steps.
    private func expectTemplate(_ rig: ReportDraftRig, sentence: String, _ comment: Comment) throws {
        let issue = try #require(rig.composer.pendingIssue, "no report: \(comment)")
        #expect(issue.title == sentence, "the title isn't the sentence: \(issue.title) (\(comment))")
        rig.open()
        let (title, body) = try #require(rig.openedIssue, "⏎ opened no page (\(comment)): \(rig.host.opened)")
        #expect(title == sentence, "\(comment)")
        let happened = try #require(body.range(of: "What happened"), "no What happened: \(body)")
        let steps = try #require(body.range(of: "Steps to reproduce"), "no Steps to reproduce: \(body)")
        #expect(body[happened.upperBound..<steps.lowerBound].contains(sentence), "What happened isn't the sentence: \(body)")
        #expect(body[steps.upperBound...].localizedCaseInsensitiveContains("candidate picked"), "the steps aren't the trace: \(body)")
        #expect(issue.trace.allSatisfy { body.contains($0) }, "the trace isn't all in the body: \(issue.trace)")
    }

    @Test func s3_theAIIsSentTheSentenceAndEverythingCollected() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig(problems: [Self.problem])
            typedThenReported(rig, "the panel flickers")
            rig.settle()
            let request = try #require(rig.requestTexts.first, "the AI wasn't asked")
            let issue = try #require(rig.composer.pendingIssue)
            #expect(request.contains("the panel flickers"), "the sentence")
            #expect(!issue.trace.isEmpty && issue.trace.allSatisfy { request.contains($0) }, "the trace: \(issue.trace)")
            #expect(request.localizedCaseInsensitiveContains("scheme") && request.contains("pinyin"), "the input scheme")
            #expect(request.contains(ReportDraftRig.app), "the app")
            #expect(request.contains(Self.problem), "the recent problems")
            #expect(issue.lines.allSatisfy { request.contains($0) }, "the diagnostics: \(issue.lines)")
        }
    }

    @Test func s3_theAIIsAskedForAnEnglishTitleOfAtMost80AndTheThreeSections() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig()
            rig.report("候选框一直在闪")
            rig.settle()
            let request = try #require(rig.requestTexts.first, "the AI wasn't asked")
            for asked in ["English", "title", "80", "What happened", "Steps to reproduce", "What you expected", "trace"] {
                #expect(request.localizedCaseInsensitiveContains(asked), "the request doesn't ask for \(asked)")
            }
        }
    }

    @Test func s3_theTitleIsNeverLongerThan80Characters() async throws {
        try await withInterfaceLanguage("en") {
            let long = String(repeating: "The candidate panel flickers and ", count: 5)
            let rig = ReportDraftRig(answer: .draft("Title: \(long)\n\n### What happened\n\nIt flickers.\n\n### Steps to reproduce\n\n1. Type\n\n### What you expected\n\nNo flicker."))
            rig.report("flicker")
            rig.settle()
            rig.open()
            let (title, _) = try #require(rig.openedIssue)
            #expect(!title.isEmpty && title.count <= 80, "\(title.count) characters: \(title)")
        }
    }

    @Test func s3_theBodyIsTheAIsSectionsWithTheDiagnosticsBlockBelowThem() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig(problems: [Self.problem])
            typedThenReported(rig, "the panel flickers")
            rig.settle()
            let issue = try #require(rig.composer.pendingIssue)
            rig.open()
            let (title, body) = try #require(rig.openedIssue)
            #expect(title == "Candidates disappear after picking one")
            let expected = try #require(body.range(of: "The panel should stay usable."), "the AI's text isn't the body: \(body)")
            for section in ["What happened", "Steps to reproduce", "What you expected"] {
                #expect((body.range(of: section)?.lowerBound).map { $0 < expected.lowerBound } == true, "\(section): \(body)")
            }
            let diagnostics = try #require(body.range(of: "Diagnostics", range: expected.upperBound..<body.endIndex),
                                           "no Diagnostics block below the AI's text: \(body)")
            let block = String(body[diagnostics.upperBound...])
            #expect(!issue.trace.isEmpty && issue.trace.allSatisfy { block.contains($0) }, "the trace isn't in the block: \(block)")
            #expect(block.localizedCaseInsensitiveContains("scheme") && block.contains("pinyin"), "the scheme: \(block)")
            #expect(block.contains(ReportDraftRig.app), "the app: \(block)")
            #expect(block.contains(Self.problem), "the problems: \(block)")
            #expect(!body.contains("Reporter's words"), "an English sentence kept as the reporter's words: \(body)")
        }
    }

    @Test func s3_aSentenceNotInEnglishIsKeptAsTheReportersWords() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig()
            rig.report("候选框一直在闪")
            rig.settle()
            rig.open()
            let (_, body) = try #require(rig.openedIssue)
            let words = try #require(body.range(of: "Reporter's words"), "no Reporter's words: \(body)")
            #expect(body[words.upperBound...].contains("候选框一直在闪"), "the sentence isn't under Reporter's words: \(body)")
            #expect(body.contains("The panel should stay usable."), "the AI's draft is gone: \(body)")
        }
    }

    @Test func s3_hideSensitiveInfoHidesTheSentenceFromTheAI() async throws {
        try await withInterfaceLanguage("en") {
            let sentence = "mail to bob@example.com fails, key AKIAIOSFODNN7EXAMPLE"
            let hidden = ReportDraftRig { $0.redaction = RedactionSettings(enabled: true) }
            hidden.report(sentence)
            hidden.settle()
            let request = try #require(hidden.requestBodies.first, "the AI wasn't asked")
            #expect(!request.contains("bob@example.com"), "the address went to the AI with Hide sensitive info on")
            #expect(!request.contains("AKIAIOSFODNN7EXAMPLE"), "the key went to the AI with Hide sensitive info on")
            // Off, it goes as typed (what the AI is sent is the sentence).
            let shown = ReportDraftRig { $0.redaction = RedactionSettings(enabled: false) }
            shown.report(sentence)
            shown.settle()
            #expect(shown.requestTexts.first?.contains("bob@example.com") == true)
        }
    }

    // MARK: No AI: the template

    @Test func s3_inAnAppWithNoAITheTemplateIsTheDraft() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig(app: "com.example.bank") { $0.appProfiles["com.example.bank"] = AppProfile(noAI: true) }
            rig.report("the panel flickers")
            rig.settle()
            #expect(rig.requests.isEmpty, "the AI was asked from an app with No AI")
            #expect(rig.host.noticeAlone == nil, "an error instead of the report: \(rig.host.noticeAlone ?? "")")
            let issue = try #require(rig.composer.pendingIssue)
            #expect(issue.title == "the panel flickers")
            rig.open()
            let (title, body) = try #require(rig.openedIssue, "⏎ opened no page: \(rig.host.opened)")
            #expect(title == "the panel flickers")
            let happened = try #require(body.range(of: "What happened"))
            let steps = try #require(body.range(of: "Steps to reproduce"))
            #expect(body[happened.upperBound..<steps.lowerBound].contains("the panel flickers"), "\(body)")
        }
    }

    @Test func s3_aFailedRequestFallsBackToTheTemplate() async throws {
        try await withInterfaceLanguage("en") {
            for answer in [ReportDraftAnswer.httpError(500), .httpError(401), .unanswered] {
                let rig = ReportDraftRig(answer: answer)
                typedThenReported(rig, "the panel flickers")
                #expect(rig.settle(), "the report never left the writing: \(answer)")
                try expectTemplate(rig, sentence: "the panel flickers", "\(answer)")
            }
        }
    }

    @Test func s3_noProviderSetUpFallsBackToTheTemplate() async throws {
        try await withInterfaceLanguage("en") {
            // Bedrock with no AWS profile or credentials: nothing can answer.
            let rig = ReportDraftRig { $0.provider = .bedrock }
            typedThenReported(rig, "the panel flickers")
            #expect(rig.settle(), "the report never left the writing")
            try expectTemplate(rig, sentence: "the panel flickers", "no provider")
        }
    }

    @Test func s3_noAnswerIn20SecondsFallsBackToTheTemplate() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig()
            typedThenReported(rig, "the panel flickers")
            let deadlines = rig.host.timerDelays.filter { abs($0.value - 20) < 0.001 }.map(\.key)
            #expect(deadlines.count == 1, "no 20 s deadline for the AI's draft: \(rig.host.timerDelays)")
            // The 20 s are up before the answer is handed over: the template; the answer that comes later changes nothing.
            rig.host.fireTimers { deadlines.contains($0) }
            #expect(rig.composer.pendingIssue?.title == "the panel flickers", "not the template after 20 s")
            rig.host.settle(timeout: 1) { false }
            try expectTemplate(rig, sentence: "the panel flickers", "after 20 s")
        }
    }
}
