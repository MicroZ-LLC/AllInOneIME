import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for the auto-drafted issue report (0.7.8, PR #307), written from its spec, not from the code.
//
// S4 Preview and opening:
// - The panel shows the draft (its title and the first lines of the body) while it is written, streaming like other AI
//   answers.
// - ⏎ opens GitHub's new-issue page with the title and the body (`IssueReport.url`, with its length limit: the trace is
//   cut first, then the diagnostics, then the body).
// - Esc cancels: nothing is opened.
// - The panel says, in one line, that nothing is sent until the user clicks Submit on GitHub.
@Suite(.serialized)
struct ReportDraftPreviewAcceptanceTests {
    /// The one line that says nothing is sent before Submit on GitHub, among `texts`.
    static func saysNothingSent(_ texts: [String]) -> Bool {
        texts.contains { line in
            !line.contains("\n") && ["nothing", "sent", "submit", "github"].allSatisfy { line.localizedCaseInsensitiveContains($0) }
        }
    }

    @Test func s4_thePanelShowsTheDraftAsItIsWritten() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig()
            rig.report("the panel flickers")
            let writing = try #require(rig.host.panel, "no panel while the draft is written")
            if case .loading = writing.status {} else { Issue.record("the panel doesn't say the draft is being written: \(writing.status)") }
            let before = rig.panels.count
            rig.settle()
            // Between the request and the draft being in: panels still writing, with the title and the body's first lines.
            let streamed = rig.panels.dropFirst(before).filter { if case .loading = $0.status { true } else { false } }
            let texts = streamed.map { ReportDraftRig.texts($0).joined(separator: "\n") }
            #expect(texts.contains { $0.contains("Candidates disappear after picking one") },
                    "no panel showed the title as it was written: \(texts)")
            #expect(texts.contains { $0.contains("The candidate panel closed") },
                    "no panel showed the body's first lines as it was written: \(texts)")
            // Written: the title and the first lines stay shown, to confirm.
            let done = ReportDraftRig.texts(rig.host.panel).joined(separator: "\n")
            #expect(done.contains("Candidates disappear after picking one") && done.contains("The candidate panel closed"), "\(done)")
        }
    }

    @Test func s4_returnOpensTheNewIssuePageWithTheTitleAndBody() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig()
            rig.report("the panel flickers")
            rig.settle()
            let document = rig.host.document
            rig.open()
            #expect(rig.issuePages.count == 1 && rig.host.opened.count == 1, "\(rig.host.opened)")
            let page = try #require(rig.issuePages.first)
            #expect(page.hasPrefix("https://github.com/MicroZ-LLC/AllInOneIME/issues/new?"))
            #expect(page.count <= IssueReport.maxURLLength)
            let (title, body) = try #require(rig.openedIssue)
            #expect(title == "Candidates disappear after picking one")
            #expect(body.contains("The candidate panel closed after a candidate was picked."))
            #expect(rig.host.document == document, "something was typed into the field: \(rig.host.document)")
            #expect(rig.requests.count == 1, "something more was sent: the page is only opened")
        }
    }

    /// A report whose page is too long: `trace` lines of the trace, `facts` lines under the diagnostics, `written` the AI's
    /// draft.
    private func report(trace: Int, facts: Int, written: String) -> IssueReport {
        let diagnostics = IssueReport.Diagnostics(
            appVersion: "0.7.8", macOS: "26.1", architecture: "arm64", interfaceLanguage: "en", inputLanguages: ["zh", "en"],
            languagePacks: ["zh-pinyin 1.0.0"], provider: "anthropic", model: nil, actionKey: "enter", customCommands: 0,
            plugins: 0, extensions: 0)
        return IssueReport(title: "The panel flickers", sentence: "the panel flickers", diagnostics: diagnostics,
                           written: written, facts: (0..<facts).map { "Fact line number \($0) " + String(repeating: "f", count: 60) },
                           trace: (0..<trace).map { "-\($0).0s trace event number \($0)" })
    }

    private func decoded(_ report: IssueReport) throws -> (url: String, title: String, body: String) {
        let url = report.url.absoluteString
        let items = try #require(URLComponents(string: url)?.queryItems)
        return (url, items.first { $0.name == "title" }?.value ?? "", items.first { $0.name == "body" }?.value ?? "")
    }

    @Test func s4_aLongPageIsCutTheTraceFirst() throws {
        let written = "### What happened\n\nIt flickers.\n\n### Steps to reproduce\n\n1. Type\n\n### What you expected\n\nNo flicker."
        let issue = report(trace: 400, facts: 2, written: written)
        let (url, title, body) = try decoded(issue)
        #expect(url.count <= IssueReport.maxURLLength, "\(url.count) characters")
        #expect(title == "The panel flickers")
        #expect(body.contains(written), "the body was cut before the trace")
        #expect((issue.lines + issue.facts).allSatisfy { body.contains($0) }, "the diagnostics were cut before the trace")
        #expect(issue.trace.contains { !body.contains($0) } && issue.trace.contains { body.contains($0) },
                "the trace wasn't cut as far as needed: \(body)")
    }

    @Test func s4_aLongPageIsCutTheDiagnosticsSecond() throws {
        let written = "### What happened\n\nIt flickers.\n\n### Steps to reproduce\n\n1. Type\n\n### What you expected\n\nNo flicker."
        let issue = report(trace: 400, facts: 120, written: written)
        let (url, _, body) = try decoded(issue)
        #expect(url.count <= IssueReport.maxURLLength, "\(url.count) characters")
        #expect(body.contains(written), "the body was cut before the diagnostics")
        #expect(!issue.trace.contains { body.contains($0) }, "a trace line kept while the diagnostics are cut")
        #expect(issue.facts.contains { !body.contains($0) } && issue.lines.contains { body.contains($0) },
                "the diagnostics weren't cut as far as needed: \(body)")
    }

    @Test func s4_aLongPageIsCutTheBodyLast() throws {
        let written = "### What happened\n\n" + String(repeating: "It flickers again and again. ", count: 600)
        let issue = report(trace: 50, facts: 20, written: written)
        let (url, title, body) = try decoded(issue)
        #expect(url.count <= IssueReport.maxURLLength, "\(url.count) characters")
        #expect(title == "The panel flickers", "the title was cut before the body")
        #expect(!issue.trace.contains { body.contains($0) }, "a trace line kept while the body is cut")
        #expect(!(issue.lines + issue.facts).contains { body.contains($0) }, "a diagnostics line kept while the body is cut")
        #expect(body.contains("### What happened\n\nIt flickers again and again.") && !body.contains(written), "\(body.prefix(200))")
    }

    @Test func s4_escCancelsAndNothingIsOpened() async throws {
        try await withInterfaceLanguage("en") {
            // Once written.
            let written = ReportDraftRig()
            written.report("the panel flickers")
            written.settle()
            written.press(FakeHost.escape)
            #expect(written.issuePages.isEmpty && written.host.opened.isEmpty, "\(written.host.opened)")
            #expect(!written.pictureSteps.contains { if case .copy = $0 { true } else { false } }, "a screenshot after Esc")
            // While it is written.
            let writing = ReportDraftRig()
            writing.report("the panel flickers")
            writing.press(FakeHost.escape)
            writing.host.settle(timeout: 1) { false }
            #expect(writing.issuePages.isEmpty && writing.host.opened.isEmpty, "\(writing.host.opened)")
            #expect(!writing.pictureSteps.contains { if case .copy = $0 { true } else { false } }, "a screenshot after Esc")
        }
    }

    @Test func s4_thePanelSaysNothingIsSentUntilSubmitOnGitHub() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig()
            rig.report("the panel flickers")
            #expect(Self.saysNothingSent(ReportDraftRig.texts(rig.host.panel)), "while written: \(ReportDraftRig.texts(rig.host.panel))")
            rig.settle()
            #expect(Self.saysNothingSent(ReportDraftRig.texts(rig.host.panel)), "written: \(ReportDraftRig.texts(rig.host.panel))")
            // The template too.
            let template = ReportDraftRig(answer: .httpError(500))
            template.report("the panel flickers")
            template.settle()
            #expect(Self.saysNothingSent(ReportDraftRig.texts(template.host.panel)), "\(ReportDraftRig.texts(template.host.panel))")
        }
    }
}
