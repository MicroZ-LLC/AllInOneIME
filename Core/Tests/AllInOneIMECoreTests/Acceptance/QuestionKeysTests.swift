import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// The owner's 0.7.3 key rule, driven through the same InputSession boundary as the macOS host.
@Suite("QuestionKeys", .serialized)
struct QuestionKeysTests {
    private func host() -> (FakeHost, String) {
        let endpoint = "question-keys-\(UUID().uuidString.lowercased()).test"
        var config = Config.default
        config.provider = .anthropic
        config.anthropic = ProviderSettings(baseURL: "https://\(endpoint)")
        config.rememberQuestions = false
        config.outputLanguages = [.english]
        let fixed = config
        let converter = Converter(client: BedrockClient(session: QCStubProtocol.session()),
                                  loadConfig: { fixed }, loadKey: { _, _ in "sk-test" }, loadJargon: { _ in [] })
        var services = SessionServices(converter: converter, loadSettings: { fixed })
        services.loadQuestionHistory = { QuestionHistory() }
        services.recordQuestion = { _ in }
        let host = FakeHost(services: services)
        host.focus()
        host.composer.setInputMode(.english)
        return (host, endpoint)
    }

    private func answered(_ host: FakeHost, command: String = "q", input: String = "q1") {
        host.press(FakeHost.at)
        host.type(command)
        host.press(FakeHost.tab)
        host.type(input)
        host.press(FakeHost.enter)
        #expect(host.settle { host.composer.phase == .choosing }, "\(host.composer.phase)")
        // 0.7.8: `@improve` is an AI command, in the conversation as `@question` is.
        #expect(host.composer.isQuestionChat, "draft=\(host.composer.draft), command=\(String(describing: host.composer.activeCommand)), rows=\(String(describing: host.panel?.rows.map(\.text)))")
    }

    private func requests(_ endpoint: String) -> Int { QCStubProtocol.bodies(endpoint).count }

    @Test func returnWithFollowUpStartsRoundTwoWithoutInserting() {
        let (host, endpoint) = host()
        answered(host)
        host.type("q2")
        #expect(host.composer.refineLine == "q2")
        host.press(FakeHost.enter)
        #expect(host.settle { host.composer.chatRound == 2 && host.composer.phase == .choosing })
        #expect(requests(endpoint) == 2)
        #expect(host.composer.chatRounds.map(\.question) == ["q1", "q2"])
        #expect(host.document.isEmpty && host.panel != nil)
    }

    @Test func returnWithNothingTypedKeepsAnswerPanelAndInsertsNothing() {
        let (host, endpoint) = host()
        answered(host)
        host.press(FakeHost.enter)
        #expect(requests(endpoint) == 1)
        #expect(host.document.isEmpty && host.panel != nil)
        #expect(host.composer.isQuestionChat && host.composer.chatRound == 1)
    }

    @Test func shiftReturnInsertsHighlightedAnswer() {
        let (host, endpoint) = host()
        answered(host)
        host.press(acceptanceShiftReturn)
        #expect(requests(endpoint) == 1)
        #expect(host.document == "Answer: q1" && host.panel == nil)
    }

    @Test func shiftReturnDropsHalfTypedFollowUpAndInsertsHighlightedAnswer() {
        let (host, endpoint) = host()
        answered(host)
        host.type("half typed")
        host.press(acceptanceShiftReturn)
        #expect(requests(endpoint) == 1)
        #expect(host.document == "Answer: q1" && host.panel == nil)
        #expect(!host.document.contains("half typed"))
    }

    @Test func clickingAnAnswerRowInsertsThatAnswer() throws {
        let (host, endpoint) = host()
        answered(host)
        #expect(host.composer.chatRounds.first?.answer == "Answer: q1")
        let rows = try #require(host.panel?.rows)
        let row = try #require(rows.firstIndex { $0.choice != nil }, "rows=\(rows.map(\.text))")
        host.send(.pick(row))
        #expect(requests(endpoint) == 1)
        #expect(host.document == "Answer: q1" && host.panel == nil)
    }

    /// 0.7.8 (AI commands, spec rule 7): `@improve` runs in the conversation with `@question`'s keys: ⇧⏎ inserts
    /// version 1, a digit picks its version, ⏎ on a typed line sends the next round and inserts nothing, Esc closes and
    /// leaves nothing (the old ⏎ inserts / ⇧⏎ refines are gone).
    @Test func improveRunsInTheConversationWithTheQuestionsKeys() {
        let versions = AIDrafts.block(["Improved sentence.", "Better sentence."])
        let (insert, insertEndpoint) = host()
        QCStubProtocol.enqueue(insertEndpoint, .answer(versions))
        answered(insert, command: "i", input: "bad sentence")
        insert.press(acceptanceShiftReturn)
        #expect(requests(insertEndpoint) == 1 && insert.document == "Improved sentence." && insert.panel == nil)

        let (pick, pickEndpoint) = host()
        QCStubProtocol.enqueue(pickEndpoint, .answer(versions))
        answered(pick, command: "i", input: "bad sentence")
        pick.type("2")
        #expect(requests(pickEndpoint) == 1 && pick.document == "Better sentence." && pick.panel == nil)

        let (refine, refineEndpoint) = host()
        QCStubProtocol.enqueue(refineEndpoint, .answer(versions), .answer(AIDrafts.block(["Short."])))
        answered(refine, command: "i", input: "bad sentence")
        refine.type("shorter")
        refine.press(FakeHost.enter)
        #expect(refine.settle { requests(refineEndpoint) == 2 && refine.composer.chatRound == 2 && refine.composer.phase == .choosing })
        #expect(refine.document.isEmpty && refine.composer.chatRounds.last?.question == "shorter")
        refine.press(acceptanceShiftReturn)
        #expect(refine.document == "Short." && refine.panel == nil)

        let (close, closeEndpoint) = host()
        QCStubProtocol.enqueue(closeEndpoint, .answer(versions))
        answered(close, command: "i", input: "bad sentence")
        close.press(FakeHost.escape)
        #expect(requests(closeEndpoint) == 1 && close.document.isEmpty && close.panel == nil && !close.composer.isComposing)
    }
}
