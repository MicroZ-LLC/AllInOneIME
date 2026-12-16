import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// TagOnlyAnswerAcceptanceTests (see its file for the spec and how it is read), the input method's own session: Kiro CLI
// as `kiro-cli acp` answers (`ContinueAfterProviderAnswerTests.Rig`, `FakeClaude`).

extension TagOnlyAnswerAcceptanceTests {
    // MARK: - 5. The input method's own session (Kiro CLI)


    /// The prompts the session's agent was sent.
    static func prompts(_ rig: ContinueAfterProviderAnswerTests.Rig) -> Int {
        rig.fake.processes.flatMap(\.lines).filter { $0["method"] as? String == "session/prompt" }.count
    }

    /// The session answers tag-only: the same session is asked again once (two prompts, the provider never), its second
    /// answer shown; the tags never.
    @Test func session_tagOnlyThenAnAnswer_asksTheSessionAgainOnce() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ContinueAfterProviderAnswerTests.Rig(.kiro, folder: folder)
            defer { rig.session.stop() }
            rig.ask("summarize this")
            try #require(rig.kiro(answering: Self.ownersTags), "the premise: Kiro was asked")
            let again = rig.kiro(answering: "The thread is about lunch plans.")
            #expect(again, "the session wasn't asked again")
            let by = rig.answered("The thread is about lunch plans.", round: 1)
            #expect(by == .kiroSession, "who answered: \(String(describing: by))")
            rig.host.settle(timeout: Self.quiet) { false }
            #expect(Self.prompts(rig) == 2, "prompts to the session: \(Self.prompts(rig))")
            #expect(QHAcceptanceURLProtocol.requests(rig.stub).isEmpty, "the provider was asked: \(QHAcceptanceURLProtocol.requests(rig.stub).count)")
            let shown = rig.host.outputs.compactMap { output -> String? in
                if case let .panel(model?) = output { return FrontContextAcceptanceTests.text(of: model) }
                return nil
            }
            #expect(!shown.contains { $0.contains("reasoning_effort") }, "the tag-only answer was shown")
            #expect(!rig.host.document.contains("reasoning_effort"), "in the field: \(rig.host.document)")
            // The second prompt was round 1's retry, not a round of its own: the next round is one more prompt, round 2.
            rig.followUp("shorter")
            try #require(rig.kiro(answering: "Lunch plans."), "the premise: Kiro was asked round 2")
            let next = rig.answered("Lunch plans.", round: 2)
            #expect(next == .kiroSession, "round 2: \(String(describing: next)); rounds \(rig.host.composer.chatRounds)")
            rig.host.settle(timeout: Self.quiet) { false }
            #expect(Self.prompts(rig) == 3, "prompts to the session after round 2: \(Self.prompts(rig))")
            #expect(rig.host.composer.chatRounds.map(\.answer) == ["The thread is about lunch plans.", "Lunch plans."],
                    "the conversation: \(rig.host.composer.chatRounds)")
        }
    }

    /// The session answers tag-only twice: two prompts, then the failure; never the provider.
    @Test func session_tagOnlyTwice_failsAfterTwoPrompts() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ContinueAfterProviderAnswerTests.Rig(.kiro, folder: folder)
            defer { rig.session.stop() }
            rig.ask("summarize this")
            try #require(rig.kiro(answering: Self.ownersTags), "the premise: Kiro was asked")
            let again = rig.kiro(answering: Self.ownersTags)
            #expect(again, "the session wasn't asked again")
            let host = rig.host
            let failed = host.settle(timeout: Self.patience) {
                if case .translating = host.composer.phase { return false }
                if case .error? = host.panel?.status { return true }
                return false
            }
            host.settle(timeout: Self.quiet) { false }
            #expect(failed, "no failure shown: \(host.panel.map(FrontContextAcceptanceTests.text(of:)) ?? "no panel")")
            #expect(Self.prompts(rig) == 2, "prompts to the session: \(Self.prompts(rig))")
            #expect(QHAcceptanceURLProtocol.requests(rig.stub).isEmpty, "the provider was asked")
            let shown = host.outputs.compactMap { output -> String? in
                if case let .panel(model?) = output { return FrontContextAcceptanceTests.text(of: model) }
                return nil
            }
            #expect(!shown.contains { $0.contains("reasoning_effort") }, "the tag-only answer was shown")
            #expect(!host.document.contains("reasoning_effort"), "in the field: \(host.document)")
        }
    }
}
