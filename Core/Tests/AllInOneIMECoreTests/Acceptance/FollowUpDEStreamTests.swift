import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import AllInOneIMECore

// The 0.7.8 follow-up review's D4: an OpenAI-compatible stream answers (its text, then a finish_reason), and then sends
// a complete JSON error object on a line of its own, with no line break after it; the connection stays open (or closes
// only later). The object waits for the end of its line, which never comes; `SSEStream.afterStop` after the
// finish_reason the request is ended, and the stream ended as if all was well: the error the service sent was lost.
// Required: the stream ends with that error (what it says shown, the answer's text still read before it), and soon:
// not at the request's timeout. The stub (`AuditOpenStreamProtocol`) sends its steps and never finishes the response.

struct FollowUpDEStreamTests {
    /// Obviously fake: the request needs one, nothing checks it.
    static let key = "sk-test-followup-d4-NOT-A-REAL-KEY-0000"
    static let message = "The server had an error while processing your request (follow-up D4)"
    static let text = #"data: {"id":"chatcmpl-d4","object":"chat.completion.chunk","choices":[{"index":0,"delta":{"role":"assistant","content":"Hello"},"finish_reason":null}]}"#
        + "\n\n"
    static let stop = #"data: {"id":"chatcmpl-d4","object":"chat.completion.chunk","choices":[{"index":0,"delta":{},"finish_reason":"stop"}]}"#
        + "\n\n"

    struct Shape: Sendable, CustomTestStringConvertible {
        var name: String
        /// The object, as the service sends it: no line break after it.
        var object: String
        /// What the error shown says (each).
        var says: [String]
        var testDescription: String { name }
    }

    static let shapes: [Shape] = [
        // OpenAI's own error object.
        Shape(name: "error-object",
              object: #"{"error":{"message":"\#(message)","type":"server_error","param":null,"code":null}}"#,
              says: [message]),
        // #248's problem object.
        Shape(name: "problem-object", object: #"{"title":"Bad Gateway","detail":"\#(message)","status":502}"#,
              says: ["502", message]),
    ]

    /// What came of a stream read with a deadline: its events, and how it ended (nil: it hadn't).
    struct Outcome {
        var events: [BedrockStreamEvent] = []
        var ended: Result<Void, any Error>?
        var text: String { events.reduce(into: "") { text, event in _ = event.apply(to: &text) } }
    }

    /// Reads `stream` for 10 s at most (then it is cancelled).
    static func read(_ stream: AsyncThrowingStream<BedrockStreamEvent, Error>) async throws -> Outcome {
        let state = Locked(initialState: Outcome())
        let reader = Task {
            do {
                for try await event in stream { state.withLock { $0.events.append(event) } }
                state.withLock { $0.ended = .success(()) }
            } catch {
                state.withLock { $0.ended = .failure(error) }
            }
        }
        let end = Date().addingTimeInterval(10)
        while state.withLock({ $0.ended == nil }), Date() < end { try await Task.sleep(nanoseconds: 20_000_000) }
        if state.withLock({ $0.ended == nil }) { reader.cancel() }
        return state.withLock { $0 }
    }

    /// The outcome ended with an error that says each of `says`, naming the OpenAI-compatible API.
    static func expectError(_ outcome: Outcome, says: [String], _ what: String) {
        guard let ended = outcome.ended else {
            Issue.record("\(what): the stream was still open 10 s after the service's last bytes: \(outcome.events)")
            return
        }
        guard case let .failure(error) = ended else {
            Issue.record("\(what): the stream ended normally; the error object sent after the answer was lost: \(outcome.events)")
            return
        }
        let shown = OpenAIStreamErrorsAcceptanceTests.shown(error)
        for part in says { #expect(shown.contains(part), "\(what): the error shown is \(shown) (\(error))") }
        #expect(shown.contains("OpenAI-compatible") && !shown.contains("Bedrock"), "\(what): \(shown)")
    }

    let body = ConverseRequest(system: [.init("Rewrite what the user typed.")],
                               messages: [.init(role: "user", text: "followup-d4 typed text")],
                               inferenceConfig: .init(maxTokens: 300, temperature: nil))

    /// `SSEStream` itself: the answer's text, then the error.
    @Test(.timeLimit(.minutes(1)), arguments: shapes)
    func anErrorObjectWithoutALineBreakAfterTheFinishReasonEndsTheStream(_ shape: Shape) async throws {
        let host = AuditStreamEndAcceptanceTests.host("d4-\(shape.name)")
        AuditOpenStreamProtocol.serve(host, .init(steps: [.send(Self.text), .send(Self.stop), .send(shape.object)]))
        // A long timeout, as an answer's request has: the stream must end well before it.
        let request = try HTTPProviders.makeRequest(body, provider: .openai,
                                                    settings: ProviderSettings(model: "d4-model", baseURL: "https://\(host)/v1"),
                                                    key: Self.key, maxTokens: 300, timeout: 60)
        let outcome = try await Self.read(SSEStream.events(request, provider: .openai, session: AuditOpenStreamProtocol.session()))
        #expect(outcome.text == "Hello", "\(outcome.events)")
        Self.expectError(outcome, says: shape.says, shape.name)
    }

    /// The control: the same object with a line break after it is that error already (the rig, and what is wanted).
    @Test(.timeLimit(.minutes(1)), arguments: shapes)
    func theSameObjectWithALineBreakIsAnError(_ shape: Shape) async throws {
        let host = AuditStreamEndAcceptanceTests.host("d4-line-\(shape.name)")
        AuditOpenStreamProtocol.serve(host, .init(steps: [.send(Self.text), .send(Self.stop), .send(shape.object + "\n")]))
        let request = try HTTPProviders.makeRequest(body, provider: .openai,
                                                    settings: ProviderSettings(model: "d4-model", baseURL: "https://\(host)/v1"),
                                                    key: Self.key, maxTokens: 300, timeout: 60)
        let outcome = try await Self.read(SSEStream.events(request, provider: .openai, session: AuditOpenStreamProtocol.session()))
        #expect(outcome.text == "Hello", "\(outcome.events)")
        Self.expectError(outcome, says: shape.says, "\(shape.name) with a line break")
    }

    /// What every caller gets (the converter, autocomplete, the Assistant): `ChatClient.stream`, as the app sends an
    /// OpenAI-compatible request (streamed, ready to ask again without streaming).
    @Test(.timeLimit(.minutes(1)))
    func theErrorReachesTheCaller() async throws {
        let host = AuditStreamEndAcceptanceTests.host("d4-client")
        let shape = Self.shapes[0]
        AuditOpenStreamProtocol.serve(host, .init(steps: [.send(Self.text), .send(Self.stop), .send(shape.object)]))
        var config = Config.default
        config.uiLanguage = "en"
        config.provider = .openai
        config.timeoutSeconds = 60
        config.openai = ProviderSettings(model: "d4-model", baseURL: "https://\(host)/v1", effort: "")
        let client = ChatClient(bedrock: BedrockClient(session: AuditOpenStreamProtocol.session()))
        let stream = client.stream(body, config: config,
                                   loadCredentials: { _ in throw BedrockError.invalidResponse("no AWS here") },
                                   loadKey: { _, _ in Self.key })
        let outcome = try await Self.read(stream)
        #expect(outcome.text == "Hello", "\(outcome.events)")
        Self.expectError(outcome, says: shape.says, "ChatClient")
    }
}
