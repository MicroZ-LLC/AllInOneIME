import Foundation
import Testing
@testable import AllInOneIMECore

/// The edges of `StreamingSupport` (an OpenAI-compatible request asked again without streaming) and of what a stream's
/// errors say, beyond #248's acceptance tests.
struct StreamingSupportTests {
    static let key = "sk-test-streaming-NOT-A-REAL-KEY-0000"

    func config(_ host: String) -> Config {
        var config = Config.default
        config.provider = .openai
        config.openai = ProviderSettings(model: "streaming-test-model", baseURL: "https://\(host)/v1", effort: "")
        return config
    }

    let body = ConverseRequest(system: [.init("Rewrite.")], messages: [.init(role: "user", text: "hi")],
                               inferenceConfig: .init(maxTokens: 50, temperature: nil))

    func send(_ host: String) async -> (events: [BedrockStreamEvent], error: Error?) {
        var events: [BedrockStreamEvent] = []
        do {
            let client = ChatClient(bedrock: BedrockClient(session: StubURLProtocol.session()))
            for try await event in client.stream(body, config: config(host), loadCredentials: { _ in throw BedrockError.invalidResponse("none") },
                                                 loadKey: { _, _ in Self.key }) {
                events.append(event)
            }
        } catch {
            return (events, error)
        }
        return (events, nil)
    }

    static func sse(_ body: String, status: Int = 200) -> StubURLProtocol.Response {
        .init(status: status, headers: ["Content-Type": "text/event-stream"], chunks: [Data(body.utf8)])
    }

    static let whole = StubURLProtocol.Response(status: 200, headers: ["Content-Type": "application/json"], chunks: [Data(
        #"{"choices":[{"index":0,"message":{"role":"assistant","content":[{"type":"text","text":"EN: "},{"type":"text","text":"Hi."}]},"finish_reason":"stop"}]}"#.utf8)])

    /// A stream cut off before any text (a reasoning model that spent its tokens thinking) is the answer as it is: one
    /// request, the stop said.
    @Test func aCutOffStreamIsNotSentAgain() async {
        let host = "streaming-cut-off.test"
        StubURLProtocol.register(host: host, [Self.sse(#"data: {"choices":[{"index":0,"delta":{"reasoning_content":"Hmm"},"finish_reason":null}]}"#
            + "\n\n" + #"data: {"choices":[{"index":0,"delta":{},"finish_reason":"length"}]}"# + "\n\ndata: [DONE]\n\n"), Self.whole])
        let sent = await send(host)
        #expect(sent.error == nil && sent.events == [.messageStop(reason: "max_tokens")], "\(sent)")
        #expect(StubURLProtocol.requests(host: host).count == 1)
    }

    /// A stream with no Chat Completions chunk in it (only `[DONE]`) is as before: nothing, one request.
    @Test func aStreamWithNoChunkIsNotSentAgain() async {
        let host = "streaming-no-chunk.test"
        StubURLProtocol.register(host: host, [Self.sse("data: [DONE]\n\n"), Self.whole])
        let sent = await send(host)
        #expect(sent.error == nil && sent.events.isEmpty, "\(sent)")
        #expect(StubURLProtocol.requests(host: host).count == 1)
    }

    /// The answer without streaming may be a list of parts: their text, in order.
    @Test func anAnswerInPartsIsReadWhole() async {
        let host = "streaming-parts.test"
        StubURLProtocol.register(host: host, [Self.sse(#"data: {"choices":[{"index":0,"delta":{"role":"assistant","content":""},"finish_reason":null}]}"#
            + "\n\ndata: [DONE]\n\n"), Self.whole])
        let sent = await send(host)
        #expect(sent.error == nil && sent.events == [.textDelta("EN: Hi."), .messageStop(reason: "stop")], "\(sent)")
        let streams = StubURLProtocol.requests(host: host).map { request in
            (request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any])?["stream"] as? Bool
        }
        #expect(streams == [true, false])
        #expect(StubURLProtocol.requests(host: host).last?.value(forHTTPHeaderField: "Accept") == "application/json")
    }

    /// The request without streaming waits at least a minute (nothing comes until the whole answer is written); the
    /// streamed one keeps the configured 15 s.
    @Test func theWholeAnswerWaitsLonger() async {
        let host = "streaming-timeout.test"
        #expect(config(host).timeoutSeconds == 15)
        StubURLProtocol.register(host: host, [Self.sse(#"data: {"choices":[{"index":0,"delta":{"role":"assistant","content":""},"finish_reason":null}]}"#
            + "\n\ndata: [DONE]\n\n"), Self.whole])
        let sent = await send(host)
        #expect(sent.error == nil, "\(sent)")
        let timeouts = StubURLProtocol.requests(host: host).map(\.timeoutInterval)
        #expect(timeouts.count == 2 && timeouts.first == 15 && (timeouts.last ?? 0) >= 60, "\(timeouts)")
    }

    /// An HTTP error whose body echoes the key: the error has the rest, never the key; for every provider.
    @Test func theKeyInAnHTTPErrorIsMasked() async {
        let host = "streaming-http-key.test"
        let refusal = #"{"error":{"message":"Incorrect API key provided: \#(Self.key)","type":"invalid_request_error"}}"#
        StubURLProtocol.register(host: host, Self.sse(refusal, status: 401))
        let sent = await send(host)
        let text = UIText.$scopedLanguage.withValue("en") { sent.error.map { UIText.describe($0) } ?? "" }
        #expect(text.contains("Incorrect API key provided") && !text.contains(Self.key), "\(text)")
        #expect(!"\(String(describing: sent.error))".contains(Self.key))
        #expect(StubURLProtocol.requests(host: host).count == 1)
    }

    /// A short key (a local server's "ollama") isn't masked: it would cut words apart.
    @Test func aShortKeyIsNotASecret() throws {
        var request = URLRequest(url: try #require(URL(string: "http://localhost:11434/v1/chat/completions")))
        request.setValue("Bearer ollama", forHTTPHeaderField: "Authorization")
        #expect(HTTPProviders.secret(of: request) == nil)
        request.setValue("Bearer \(Self.key)", forHTTPHeaderField: "Authorization")
        #expect(HTTPProviders.secret(of: request) == Self.key)
    }
}
