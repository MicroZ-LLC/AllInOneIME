import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(Darwin)
import Darwin
#endif
import Testing
@testable import AllInOneIMECore

/// #248: an OpenAI-compatible backend that answers `"stream": true` with HTTP 200, an empty assistant event and then a
/// problem object (`{"title", "detail", "status"}`) that isn't a `data:` line, and answers `"stream": false` properly.
/// The error names the provider in use, never Bedrock (1); an error after the stream started is read and shown with its
/// status and detail, never the key (2); a streamed request that ends with no answer text (not an HTTP error) goes again
/// once with `"stream": false`, and the backend is then asked without streaming for the process, in memory only (3);
/// Test Connection passes for it and says it didn't stream (4). Point 5 (README lines, a changes/ fragment) is docs,
/// checked by the review, not here. Since #252's follow-ups the backend is remembered only for the issue's pattern (an
/// empty stream, a problem object outside the `data:` lines), not after a `data:` error event, and a whole JSON answer
/// to a streamed request is read as it is: `OpenAIStreamErrorsAcceptanceTests+FollowUps.swift`.
///
/// The fake backend is `StubURLProtocol` (each host answers its responses in turn): every test has a host of its own
/// and a `BedrockClient(session:)` of its own, whose memory is its own, so no test sees another's. Each request's body is
/// read back for its `"stream"` value. Test Connection builds its own client (`SettingsStore.testConnection`), so its
/// tests run against a service on this Mac (127.0.0.1, `LoopbackService`) that answers by the request's `"stream"`.
struct OpenAIStreamErrorsAcceptanceTests {
    /// Obviously fake: never in an error, a log line or anything shown.
    static let key = "sk-test-oai248-NOT-A-REAL-KEY-0000"
    static let detail = "The upstream model did not answer in time"
    /// The issue's problem object, on a line of its own (not `data:`).
    static let problem = #"{"title":"Bad Gateway","detail":"The upstream model did not answer in time","status":502}"#
    /// The empty assistant event the issue's backend sends first.
    static let emptyAssistant = #"data: {"id":"chatcmpl-oai248","object":"chat.completion.chunk","created":1764800000,"model":"oai248-model","choices":[{"index":0,"delta":{"role":"assistant","content":""},"finish_reason":null}]}"#
    /// What the issue's backend streams.
    static let issueStream = emptyAssistant + "\n\n" + problem + "\n"
    /// The answer the backend gives without streaming: three versions, as the candidate panel reads them.
    static let answer = "EN: Thanks for waiting.\nEN: Sorry for the wait.\nEN: Appreciate your patience.\n"
    static let versions = ["Thanks for waiting.", "Sorry for the wait.", "Appreciate your patience."]
    /// The same versions as an AI command's answer gives them (0.7.8: the `drafts` block, `AIDrafts`), for the tests that
    /// go through the converter.
    static let drafts = AIDrafts.block(versions)
    /// What the user typed: never in a log line.
    static let typed = "oai248-typed-text 辛苦了"

    // MARK: - The fake backend

    /// An ordinary (non-streamed) Chat Completions body.
    static func completion(_ content: String, finish: String = "stop", promptTokens: Int = 21,
                           completionTokens: Int = 9) -> String {
        let object: [String: Any] = [
            "id": "chatcmpl-oai248-whole", "object": "chat.completion", "created": 1_764_800_000, "model": "oai248-model",
            "choices": [["index": 0, "message": ["role": "assistant", "content": content], "finish_reason": finish]],
            "usage": ["prompt_tokens": promptTokens, "completion_tokens": completionTokens,
                      "total_tokens": promptTokens + completionTokens],
        ]
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    /// A streamed OpenAI-compatible answer of `text`, in one delta, then `[DONE]`.
    static func streamed(_ text: String) -> String {
        let delta = (try? JSONSerialization.data(withJSONObject: [
            "id": "chatcmpl-oai248", "object": "chat.completion.chunk",
            "choices": [["index": 0, "delta": ["role": "assistant", "content": text], "finish_reason": NSNull()]],
        ], options: [.sortedKeys])) ?? Data()
        return emptyAssistant + "\n\n" + "data: " + String(decoding: delta, as: UTF8.self) + "\n\n"
            + #"data: {"id":"chatcmpl-oai248","object":"chat.completion.chunk","choices":[{"index":0,"delta":{},"finish_reason":"stop"}]}"#
            + "\n\n" + "data: [DONE]\n\n"
    }

    static func sse(_ body: String, status: Int = 200) -> StubURLProtocol.Response {
        .init(status: status, headers: ["Content-Type": "text/event-stream"], chunks: [Data(body.utf8)])
    }

    static func json(_ body: String, status: Int = 200, type: String = "application/json") -> StubURLProtocol.Response {
        .init(status: status, headers: ["Content-Type": type], chunks: [Data(body.utf8)])
    }

    /// The OpenAI-compatible provider at `https://host/v1`, model `model`.
    func openAI(_ host: String, model: String = "oai248-model", temperature: Double? = nil) -> Config {
        var config = Config.default
        config.uiLanguage = "en"
        config.provider = .openai
        config.openai = ProviderSettings(model: model, baseURL: "https://\(host)/v1", effort: "", temperature: temperature)
        return config
    }

    let body = ConverseRequest(system: [.init("Rewrite what the user typed.")],
                               messages: [.init(role: "user", text: OpenAIStreamErrorsAcceptanceTests.typed)],
                               inferenceConfig: .init(maxTokens: 300, temperature: nil))

    /// A client of its own (a fresh `BedrockClient(session:)`: nothing remembered).
    func client() -> ChatClient { ChatClient(bedrock: BedrockClient(session: StubURLProtocol.session())) }

    struct Outcome {
        var events: [BedrockStreamEvent] = []
        var error: Error?

        var text: String {
            events.compactMap { event -> String? in
                guard case let .textDelta(text) = event else { return nil }
                return text
            }.joined()
        }

        /// The text and stop events in order (usage left out).
        var answerEvents: [BedrockStreamEvent] {
            events.filter { event in
                guard case .metadata = event else { return true }
                return false
            }
        }
    }

    /// One request through `client` (as every caller sends one: the converter, autocomplete, the Assistant).
    func send(_ client: ChatClient, _ config: Config) async -> Outcome {
        var outcome = Outcome()
        do {
            for try await event in client.stream(body, config: config,
                                                 loadCredentials: { _ in throw BedrockError.invalidResponse("no AWS here") },
                                                 loadKey: { _, _ in Self.key }) {
                outcome.events.append(event)
            }
        } catch {
            outcome.error = error
        }
        return outcome
    }

    /// The bodies of the requests `host` got, in order.
    static func bodies(_ host: String) -> [[String: Any]] {
        StubURLProtocol.requests(host: host).map { request in
            request.httpBody.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] } ?? [:]
        }
    }

    /// Each request's `"stream"` (nil: not sent).
    static func streamValues(_ host: String) -> [Bool?] { bodies(host).map { $0["stream"] as? Bool } }

    /// What the user is shown for `error`, in English.
    static func shown(_ error: Error?) -> String {
        guard let error else { return "(no error)" }
        return UIText.$scopedLanguage.withValue("en") { UIText.describe(error) }
    }

    // MARK: - 1. The provider's name, never Bedrock's

    /// Every error a non-Bedrock provider has says that provider (or nothing), never Bedrock, in both interface languages:
    /// the one place that names a provider (`UIText.describe` of `ProviderError`).
    @Test func providerErrorsNeverNameBedrockForAnotherProvider() {
        for provider in Provider.allCases where provider != .bedrock {
            let errors: [ProviderError] = [
                .missingKey(provider), .missingModel(provider), .keyForAnotherHost(provider, saved: "api.example.com"),
                .shellKeyForAnotherHost(provider, variable: "OPENAI_API_KEY"),
                .http(provider: provider, status: 502, type: nil, message: Self.detail),
                .stream(provider: provider, type: "502", message: Self.detail), .refused(provider),
                .invalidResponse(provider, "no result"),
            ]
            for error in errors {
                for language in ["en", "zh-Hans"] {
                    let text = UIText.$scopedLanguage.withValue(language) { UIText.describe(error) }
                    #expect(!text.contains("Bedrock"), "\(provider) \(language): \(text)")
                }
                #expect(!(error.errorDescription ?? "").contains("Bedrock"), "\(provider): \(error)")
            }
        }
    }

    // MARK: - 2. An error after the stream started

    /// The streamed answer to one request, read as `SSEStream` reads it.
    func read(_ streamed: StubURLProtocol.Response, host: String) async throws -> Outcome {
        StubURLProtocol.register(host: host, streamed)
        let request = try HTTPProviders.makeRequest(body, provider: .openai,
                                                    settings: ProviderSettings(model: "oai248-model", baseURL: "https://\(host)/v1"),
                                                    key: Self.key, maxTokens: 300, timeout: 10)
        var outcome = Outcome()
        do {
            for try await event in SSEStream.events(request, provider: .openai, session: StubURLProtocol.session()) {
                outcome.events.append(event)
            }
        } catch {
            outcome.error = error
        }
        return outcome
    }

    /// The issue's stream: an empty assistant event, then the problem object on a line of its own. An error, short, with
    /// the status and the detail, naming the OpenAI-compatible API; no key, no Bedrock.
    @Test func aProblemObjectAfterAnEmptyAssistantEventIsAnError() async throws {
        let outcome = try await read(Self.sse(Self.issueStream), host: "oai248-sse-problem-line.test")
        let error = try #require(outcome.error, "the problem object was skipped: \(outcome.events)")
        #expect(error is ProviderError, "\(error)")
        let text = Self.shown(error)
        #expect(text.contains("OpenAI-compatible"), "\(text)")
        #expect(text.contains("502"), "\(text)")
        #expect(text.contains(Self.detail), "\(text)")
        #expect(!text.contains("Bedrock"), "\(text)")
        #expect(!text.contains(Self.key) && !error.localizedDescription.contains(Self.key), "\(text)")
        #expect(outcome.text.isEmpty)
    }

    /// A service that echoes the key in its detail: the error still says the status and the rest of the detail, never
    /// the key.
    @Test func theKeyIsNeverInTheErrorEvenWhereTheDetailEchoesIt() async throws {
        let line = #"{"title":"Unauthorized","detail":"Upstream refused the token \#(Self.key) for this model","status":401}"#
        let outcome = try await read(Self.sse(Self.emptyAssistant + "\n\n" + line + "\n"), host: "oai248-sse-key-echo.test")
        let error = try #require(outcome.error, "the problem object was skipped: \(outcome.events)")
        let text = Self.shown(error)
        #expect(!text.contains(Self.key), "\(text)")
        #expect(!error.localizedDescription.contains(Self.key), "\(error.localizedDescription)")
        #expect(!"\(error)".contains(Self.key), "\(error)")
        #expect(text.contains("401") && text.contains("Upstream refused the token"), "\(text)")
    }

    /// A problem object that is the whole body, over several lines (a service that doesn't stream at all): an error with
    /// its status and detail.
    @Test func aWholeBodyProblemObjectIsAnError() async throws {
        let body = """
        {
          "title": "Service Unavailable",
          "detail": "Streaming is not available for this deployment",
          "status": 503
        }
        """
        let outcome = try await read(Self.json(body, type: "application/problem+json"), host: "oai248-sse-whole-body.test")
        let error = try #require(outcome.error, "the problem body was skipped: \(outcome.events)")
        let text = Self.shown(error)
        #expect(text.contains("OpenAI-compatible") && !text.contains("Bedrock"), "\(text)")
        #expect(text.contains("503") && text.contains("Streaming is not available for this deployment"), "\(text)")
        #expect(!text.contains(Self.key), "\(text)")
    }

    struct DataProblem: Sendable, CustomTestStringConvertible {
        var name: String
        var line: String
        /// What the error shown says (each).
        var says: [String]
        var testDescription: String { name }
    }

    static let dataProblems: [DataProblem] = [
        DataProblem(name: "error-string", line: #"data: {"error":"Upstream connection reset"}"#,
                    says: ["Upstream connection reset"]),
        DataProblem(name: "error-object", line: #"data: {"error":{"message":"Model overloaded","code":503}}"#,
                    says: ["Model overloaded"]),
        DataProblem(name: "problem-fields",
                    line: #"data: {"title":"Service Unavailable","detail":"Model is loading","status":503}"#,
                    says: ["503", "Model is loading"]),
        DataProblem(name: "status-message", line: #"data: {"status":429,"message":"Too many requests upstream"}"#,
                    says: ["429", "Too many requests upstream"]),
    ]

    /// A `data:` event that is an error (an `error` object or string) or a problem (title / detail / status / message
    /// and no `choices`) after the empty assistant event: an error that says what it said.
    @Test(arguments: dataProblems) func aDataEventThatIsAnErrorIsAnError(_ problem: DataProblem) async throws {
        let stream = Self.emptyAssistant + "\n\n" + problem.line + "\n\n"
        let outcome = try await read(Self.sse(stream), host: "oai248-sse-data-\(problem.name).test")
        let error = try #require(outcome.error, "the error event was skipped: \(outcome.events)")
        let text = Self.shown(error)
        for part in problem.says { #expect(text.contains(part), "\(problem.name): \(text)") }
        #expect(text.contains("OpenAI-compatible") && !text.contains("Bedrock"), "\(text)")
        #expect(!text.contains(Self.key), "\(text)")
    }

    /// A long detail is capped like the other errors' messages.
    @Test func aLongProblemDetailIsCapped() async throws {
        let long = String(repeating: "upstream timeout ", count: 200)
        let line = #"{"title":"Bad Gateway","detail":"\#(long)","status":502}"#
        let outcome = try await read(Self.sse(Self.emptyAssistant + "\n\n" + line + "\n"), host: "oai248-sse-long.test")
        let error = try #require(outcome.error, "the problem object was skipped: \(outcome.events)")
        let text = Self.shown(error)
        #expect(text.count <= 400, "\(text.count) characters")
        #expect(text.contains("502") && text.contains("upstream timeout upstream timeout"), "\(text)")
    }

    /// A service that tells its usage in a chunk of its own (no `choices`, no problem fields): not an error.
    @Test func aUsageChunkIsNotAnError() async throws {
        let stream = Self.streamed("EN: Hi there.\n").replacingOccurrences(
            of: "data: [DONE]", with: #"data: {"usage":{"prompt_tokens":5,"completion_tokens":4}}"# + "\n\ndata: [DONE]")
        let outcome = try await read(Self.sse(stream), host: "oai248-sse-usage.test")
        #expect(outcome.error == nil, "\(Self.shown(outcome.error))")
        #expect(outcome.text == "EN: Hi there.\n")
    }

    /// The Claude API's and Gemini's error events work as before.
    @Test func anthropicAndGeminiErrorEventsAreAsBefore() throws {
        #expect(throws: ProviderError.stream(provider: .anthropic, type: "overloaded_error", message: "Overloaded")) {
            try HTTPProviders.events(fromData: #"{"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#,
                                     provider: .anthropic)
        }
        #expect(throws: ProviderError.stream(provider: .gemini, type: "UNAVAILABLE", message: "The model is overloaded.")) {
            try HTTPProviders.events(fromData: #"{"error":{"code":503,"message":"The model is overloaded.","status":"UNAVAILABLE"}}"#,
                                     provider: .gemini)
        }
    }

    // MARK: - 3. Sent again once without streaming

    struct NoAnswer: Sendable, CustomTestStringConvertible {
        var name: String
        var response: StubURLProtocol.Response
        var testDescription: String { name }
    }

    static let noAnswers: [NoAnswer] = [
        NoAnswer(name: "issue", response: sse(issueStream)),
        NoAnswer(name: "empty", response: sse(emptyAssistant + "\n\ndata: [DONE]\n\n")),
        NoAnswer(name: "stop-without-text", response: sse(emptyAssistant + "\n\n"
            + #"data: {"id":"chatcmpl-oai248","object":"chat.completion.chunk","choices":[{"index":0,"delta":{},"finish_reason":"stop"}]}"#
            + "\n\ndata: [DONE]\n\n")),
        NoAnswer(name: "data-problem", response: sse(emptyAssistant + "\n\n"
            + #"data: {"title":"Bad Gateway","detail":"The upstream model did not answer in time","status":502}"# + "\n\n")),
        NoAnswer(name: "data-error-string", response: sse(emptyAssistant + "\n\n" + #"data: {"error":"stream broke"}"# + "\n\n")),
        NoAnswer(name: "whole-body-problem", response: json(problem, type: "application/problem+json")),
    ]

    /// A streamed request that ends with no answer text (and no HTTP error) goes again once, to the same address with
    /// the same key, with `"stream": false`; its answer comes as a streamed one's: the text, then the stop reason (and
    /// the usage).
    @Test(arguments: noAnswers) func aStreamWithNoAnswerIsSentAgainOnceWithoutStreaming(_ shape: NoAnswer) async throws {
        let host = "oai248-retry-\(shape.name).test"
        StubURLProtocol.register(host: host, [shape.response, Self.json(Self.completion(Self.answer))])
        let outcome = await send(client(), openAI(host))

        #expect(outcome.error == nil, "\(Self.shown(outcome.error))")
        #expect(outcome.answerEvents == [.textDelta(Self.answer), .messageStop(reason: "stop")], "\(outcome.events)")
        #expect(outcome.events.contains { event in
            guard case let .metadata(_, input, output) = event else { return false }
            return input == 21 && output == 9
        }, "\(outcome.events)")
        #expect(Self.streamValues(host) == [true, false])
        let requests = StubURLProtocol.requests(host: host)
        #expect(requests.map(\.url) == [requests.first?.url, requests.first?.url])
        #expect(requests.last?.value(forHTTPHeaderField: "Authorization") == "Bearer \(Self.key)")
    }

    /// The non-streamed answer's finish reason reads as a streamed one's: "length" is cut off ("max_tokens").
    @Test func aCutOffNonStreamedAnswerSaysMaxTokens() async throws {
        let host = "oai248-retry-length.test"
        StubURLProtocol.register(host: host, [Self.sse(Self.issueStream),
                                              Self.json(Self.completion("EN: Thanks for", finish: "length"))])
        let outcome = await send(client(), openAI(host))
        #expect(outcome.error == nil, "\(Self.shown(outcome.error))")
        #expect(outcome.answerEvents == [.textDelta("EN: Thanks for"), .messageStop(reason: "max_tokens")], "\(outcome.events)")
        #expect(Self.streamValues(host) == [true, false])
    }

    /// Once it fell back, the same client asks the same backend (base URL and model) without streaming from the start:
    /// one request, `"stream": false`.
    @Test func aBackendThatFellBackIsAskedWithoutStreamingFromTheStart() async throws {
        let host = "oai248-remembered.test"
        StubURLProtocol.register(host: host, [Self.sse(Self.issueStream), Self.json(Self.completion(Self.answer))])
        let client = client(), config = openAI(host)
        let first = await send(client, config)
        #expect(first.error == nil && first.text == Self.answer, "\(Self.shown(first.error))")
        #expect(Self.streamValues(host) == [true, false])

        let second = await send(client, config)
        #expect(second.error == nil, "\(Self.shown(second.error))")
        #expect(second.answerEvents == [.textDelta(Self.answer), .messageStop(reason: "stop")], "\(second.events)")
        #expect(Self.streamValues(host) == [true, false, false], "the second call streamed first")
    }

    /// Remembered in memory only: a new client (as the app is after a restart) streams to the backend first again.
    @Test func aFreshClientDoesNotRemember() async throws {
        let host = "oai248-fresh-client.test"
        let config = openAI(host)
        StubURLProtocol.register(host: host, [Self.sse(Self.issueStream), Self.json(Self.completion(Self.answer))])
        let first = await send(client(), config)
        #expect(first.error == nil && first.text == Self.answer, "\(Self.shown(first.error))")
        #expect(Self.streamValues(host) == [true, false])

        StubURLProtocol.register(host: host, [Self.sse(Self.issueStream), Self.json(Self.completion(Self.answer))])
        let again = await send(client(), config)
        #expect(again.error == nil && again.text == Self.answer, "\(Self.shown(again.error))")
        #expect(Self.streamValues(host) == [true, false], "a new client remembered the backend")
    }

    /// The backend is its base URL and its model: another model at the same base URL still streams first.
    @Test func anotherModelAtTheSameBaseURLStreamsFirst() async throws {
        let host = "oai248-per-model.test"
        let client = client()
        StubURLProtocol.register(host: host, [Self.sse(Self.issueStream), Self.json(Self.completion(Self.answer))])
        let first = await send(client, openAI(host, model: "oai248-model-a"))
        #expect(first.error == nil && first.text == Self.answer, "\(Self.shown(first.error))")
        #expect(Self.streamValues(host) == [true, false])

        StubURLProtocol.register(host: host, Self.sse(Self.streamed(Self.answer)))
        let other = await send(client, openAI(host, model: "oai248-model-b"))
        #expect(other.error == nil && other.text == Self.answer, "\(Self.shown(other.error))")
        #expect(Self.streamValues(host) == [true], "another model was asked without streaming")
    }

    /// A backend that streams fine gets exactly one request, streamed, each time: no extra request, nothing remembered.
    @Test func aBackendThatStreamsFineGetsOneRequest() async throws {
        let host = "oai248-streams-fine.test"
        StubURLProtocol.register(host: host, [Self.sse(Self.streamed(Self.answer)), Self.json(Self.completion("EN: Wrong."))])
        let client = client(), config = openAI(host)
        let first = await send(client, config)
        #expect(first.error == nil && first.text == Self.answer, "\(Self.shown(first.error))")
        #expect(Self.streamValues(host) == [true])

        StubURLProtocol.register(host: host, [Self.sse(Self.streamed(Self.answer)), Self.json(Self.completion("EN: Wrong."))])
        let second = await send(client, config)
        #expect(second.error == nil && second.text == Self.answer, "\(Self.shown(second.error))")
        #expect(Self.streamValues(host) == [true])
    }

    struct HTTPFailure: Sendable, CustomTestStringConvertible {
        var status: Int
        var body: String
        var testDescription: String { "HTTP \(status)" }
    }

    static let httpFailures: [HTTPFailure] = [
        HTTPFailure(status: 401, body: #"{"error":{"message":"Incorrect API key provided","type":"invalid_request_error"}}"#),
        HTTPFailure(status: 429, body: #"{"error":{"message":"Rate limit reached","type":"rate_limit_error"}}"#),
        HTTPFailure(status: 500, body: #"{"error":{"message":"The server had an error","type":"server_error"}}"#),
        HTTPFailure(status: 502, body: problem),
    ]

    /// An HTTP error status on the streamed request: today's error, and no request without streaming.
    @Test(arguments: httpFailures) func anHTTPErrorOnTheStreamIsNotRetried(_ failure: HTTPFailure) async throws {
        let host = "oai248-http-\(failure.status).test"
        StubURLProtocol.register(host: host, [Self.json(failure.body, status: failure.status),
                                              Self.json(Self.completion(Self.answer))])
        let outcome = await send(client(), openAI(host))
        let error = try #require(outcome.error)
        #expect(error as? ProviderError
            == HTTPProviders.httpError(provider: .openai, status: failure.status, body: Array(failure.body.utf8)), "\(error)")
        #expect(Self.streamValues(host) == [true])
        #expect(outcome.text.isEmpty)
    }

    /// An answer that had begun, then failed: not sent again (the text already shown would be doubled), the error says
    /// what failed.
    @Test func anAnswerThatStartedIsNotRetried() async throws {
        let host = "oai248-started.test"
        let stream = Self.emptyAssistant + "\n\n"
            + #"data: {"id":"chatcmpl-oai248","object":"chat.completion.chunk","choices":[{"index":0,"delta":{"content":"EN: Thanks for"},"finish_reason":null}]}"#
            + "\n\n" + #"{"title":"Bad Gateway","detail":"The upstream connection was cut","status":502}"# + "\n"
        StubURLProtocol.register(host: host, [Self.sse(stream), Self.json(Self.completion(Self.answer))])
        let outcome = await send(client(), openAI(host))
        #expect(outcome.text == "EN: Thanks for")
        let error = try #require(outcome.error, "the problem after the text was skipped: \(outcome.events)")
        let text = Self.shown(error)
        #expect(text.contains("The upstream connection was cut") && text.contains("502"), "\(text)")
        #expect(!text.contains("Bedrock"), "\(text)")
        #expect(Self.streamValues(host) == [true])
    }

    /// The request without streaming fails too: the error shown is the streamed attempt's problem detail (the better of
    /// the two), naming the OpenAI-compatible API; never "no result".
    @Test func aRetryThatFailsShowsTheProblemDetail() async throws {
        let host = "oai248-retry-fails.test"
        StubURLProtocol.register(host: host, [
            Self.sse(Self.issueStream),
            Self.json(#"{"error":{"message":"Bad gateway from the proxy","type":"server_error"}}"#, status: 502),
        ])
        let outcome = await send(client(), openAI(host))
        let error = try #require(outcome.error)
        let text = Self.shown(error)
        #expect(text.contains(Self.detail), "\(text)")
        #expect(text.contains("OpenAI-compatible") && !text.contains("Bedrock"), "\(text)")
        #expect(!text.contains("no result") && !text.contains(Self.key), "\(text)")
        #expect(Self.streamValues(host) == [true, false])
    }

    /// The stream ended with nothing and no problem object, and the request without streaming fails: its error is shown.
    @Test func aRetryThatFailsAfterAnEmptyStreamShowsItsOwnError() async throws {
        let host = "oai248-empty-retry-fails.test"
        let refusal = #"{"error":{"message":"No capacity right now","type":"server_error"}}"#
        StubURLProtocol.register(host: host, [Self.sse(Self.emptyAssistant + "\n\ndata: [DONE]\n\n"),
                                              Self.json(refusal, status: 503)])
        let outcome = await send(client(), openAI(host))
        let error = try #require(outcome.error, "no error: \(outcome.events)")
        #expect(error as? ProviderError == HTTPProviders.httpError(provider: .openai, status: 503, body: Array(refusal.utf8)),
                "\(error)")
        #expect(Self.streamValues(host) == [true, false])
    }

    /// With the temperature retry (`TemperatureSupport.adapting`): a model that refuses the temperature is asked again
    /// without it, streamed; that stream has no answer, so it's asked once more without streaming and without the
    /// temperature. Then both are remembered: one request, neither.
    @Test func theFallbackComposesWithTheTemperatureRetry() async throws {
        let host = "oai248-temperature.test"
        let refused = #"{"error":{"message":"Unsupported value: 'temperature' does not support 0.4 with this model.","type":"invalid_request_error"}}"#
        StubURLProtocol.register(host: host, [Self.json(refused, status: 400), Self.sse(Self.issueStream),
                                              Self.json(Self.completion(Self.answer))])
        let client = client(), config = openAI(host, temperature: 0.4)
        let first = await send(client, config)
        #expect(first.error == nil && first.text == Self.answer, "\(Self.shown(first.error))")
        let bodies = Self.bodies(host)
        #expect(bodies.map { $0["stream"] as? Bool } == [true, true, false])
        #expect(bodies.map { $0["temperature"] != nil } == [true, false, false])

        let second = await send(client, config)
        #expect(second.error == nil && second.text == Self.answer, "\(Self.shown(second.error))")
        let again = Self.bodies(host).dropFirst(3)
        #expect(again.map { $0["stream"] as? Bool } == [false] && again.allSatisfy { $0["temperature"] == nil }, "\(again)")
    }

    /// The switch is logged once for the backend, with its host and model, never the key or any text.
    @Test func theSwitchIsLoggedOnceWithTheHostAndModel() async throws {
        let host = "oai248-logged.test", model = "oai248-logged-model"
        let heard = Locked<[String]>(initialState: [])
        let stop = CoreLog.listen { message in heard.withLock { $0.append(message) } }
        defer { stop() }
        StubURLProtocol.register(host: host, [Self.sse(Self.issueStream), Self.json(Self.completion(Self.answer))])
        let client = client(), config = openAI(host, model: model)

        let first = await send(client, config)
        #expect(first.error == nil, "\(Self.shown(first.error))")
        let afterFirst = heard.withLock { $0 }.filter { $0.contains(host) }
        #expect(afterFirst.contains { $0.contains(model) }, "no line with the host and model: \(afterFirst)")

        let second = await send(client, config)
        #expect(second.error == nil, "\(Self.shown(second.error))")
        let afterSecond = heard.withLock { $0 }.filter { $0.contains(host) }
        #expect(afterSecond.count == afterFirst.count, "logged again: \(afterSecond)")

        let everything = heard.withLock { $0 }
        for secret in [Self.key, "Thanks for waiting", "oai248-typed-text"] {
            #expect(!everything.contains { $0.contains(secret) }, "\(secret) logged")
        }
    }

    /// The other providers are as before: a Claude API or Gemini stream with no answer is one request.
    @Test func theOtherProvidersAreNotSentAgain() async throws {
        let claude = "oai248-claude.test"
        StubURLProtocol.register(host: claude, Self.sse(#"data: {"type":"message_start","message":{"id":"msg_1"}}"# + "\n\n"
            + #"data: {"type":"message_delta","delta":{"stop_reason":"end_turn"}}"# + "\n\n" + #"data: {"type":"message_stop"}"# + "\n\n"))
        var config = Config.default
        config.provider = .anthropic
        config.anthropic = ProviderSettings(model: "claude-test", baseURL: "https://\(claude)")
        let fromClaude = await send(client(), config)
        #expect(fromClaude.error == nil && fromClaude.text.isEmpty, "\(Self.shown(fromClaude.error))")
        #expect(StubURLProtocol.requests(host: claude).count == 1)

        let gemini = "oai248-gemini.test"
        StubURLProtocol.register(host: gemini, Self.sse(#"data: {"candidates":[{"content":{"role":"model","parts":[]},"finishReason":"STOP"}]}"# + "\n\n"))
        config.provider = .gemini
        config.gemini = ProviderSettings(model: "gemini-test", baseURL: "https://\(gemini)")
        let fromGemini = await send(client(), config)
        #expect(fromGemini.error == nil && fromGemini.text.isEmpty, "\(Self.shown(fromGemini.error))")
        #expect(StubURLProtocol.requests(host: gemini).count == 1)
    }

    /// The whole way through the converter (a command's request): the versions come from the answer without streaming.
    @Test func aConversionGetsTheAnswerWithoutStreaming() async throws {
        let host = "oai248-converter.test"
        StubURLProtocol.register(host: host, [Self.sse(Self.issueStream), Self.json(Self.completion(Self.drafts))])
        let config = openAI(host)
        let converter = Converter(client: BedrockClient(session: StubURLProtocol.session()), loadConfig: { config },
                                  loadKey: { _, _ in Self.key })
        var final: ConversionUpdate?
        for try await update in converter.convert("辛苦了") where update.isFinal { final = update }
        #expect(final.map { AIDrafts.versions($0.result) } == Self.versions)
        #expect(Self.streamValues(host) == [true, false])
    }

    // MARK: - 4. Test Connection

    #if canImport(Darwin)
    /// What Test Connection shows for `config` (in English), its key saved for this Mac's address the way Settings saves
    /// one, in memory (`MemorySecrets`).
    func testConnection(_ config: Config, provider: Provider) async throws -> SettingsStore.TestStatus {
        try APIKeys.save(Self.key, for: provider, host: "127.0.0.1")
        return await UIText.$scopedLanguage.withValue("en") {
            await SettingsStore.testConnection(config, loadCredentials: { _ in
                throw BedrockError.invalidResponse("no AWS credentials in this test")
            })
        }
    }

    /// The OpenAI-compatible API at `service`, a model no other test uses (the app's own client remembers backends for
    /// the process).
    func openAI(_ service: LoopbackService) -> Config {
        var config = openAI("127.0.0.1")
        config.openai = ProviderSettings(model: "oai248-\(UUID().uuidString.prefix(8))",
                                         baseURL: "http://127.0.0.1:\(service.port)/v1", effort: "")
        return config
    }

    /// Test Connection on the issue's backend passes, with the answer it gave without streaming, and says it didn't
    /// stream; again, the same (asked without streaming from the start).
    @Test(MemorySecrets()) func testConnectionPassesThroughTheFallbackAndSaysSo() async throws {
        let service = try LoopbackService(streamed: .init(contentType: "text/event-stream", body: Self.issueStream),
                                          whole: .init(contentType: "application/json", body: Self.completion(Self.answer)))
        defer { service.stop() }
        let config = openAI(service)

        let status = try await testConnection(config, provider: .openai)
        guard case let .passed(text) = status else {
            Issue.record("Test Connection didn't pass: \(status)")
            return
        }
        #expect(Self.versions.contains { text.contains($0) }, "\(text)")
        #expect(text.lowercased().contains("stream"), "doesn't say it didn't stream: \(text)")
        #expect(service.streamValues == [true, false])

        let again = try await testConnection(config, provider: .openai)
        guard case let .passed(second) = again else {
            Issue.record("Test Connection didn't pass the second time: \(again)")
            return
        }
        #expect(second.lowercased().contains("stream"), "\(second)")
        #expect(service.streamValues == [true, false, false], "the second test streamed first")
    }

    /// Test Connection on a backend that streams fine: passed as before, one streamed request, nothing about streaming.
    @Test(MemorySecrets()) func testConnectionOfAStreamingBackendIsUnchanged() async throws {
        let service = try LoopbackService(streamed: .init(contentType: "text/event-stream", body: Self.streamed(Self.answer)),
                                          whole: .init(contentType: "application/json", body: Self.completion("EN: Wrong.")))
        defer { service.stop() }
        let status = try await testConnection(openAI(service), provider: .openai)
        guard case let .passed(text) = status else {
            Issue.record("Test Connection didn't pass: \(status)")
            return
        }
        #expect(text.contains(Self.versions[0]), "\(text)")
        #expect(!text.lowercased().contains("stream"), "\(text)")
        #expect(service.streamValues == [true])
    }

    struct Silent: Sendable, CustomTestStringConvertible {
        var provider: Provider
        var streamed: String
        var name: String
        var testDescription: String { provider.rawValue }
    }

    static let silent: [Silent] = [
        Silent(provider: .openai, streamed: emptyAssistant + "\n\ndata: [DONE]\n\n", name: "OpenAI-compatible"),
        Silent(provider: .anthropic, streamed: #"data: {"type":"message_start","message":{"id":"msg_1"}}"# + "\n\n"
            + #"data: {"type":"message_delta","delta":{"stop_reason":"end_turn"}}"# + "\n\n" + #"data: {"type":"message_stop"}"# + "\n\n",
            name: "Claude API"),
        Silent(provider: .gemini,
               streamed: #"data: {"candidates":[{"content":{"role":"model","parts":[]},"finishReason":"STOP"}]}"# + "\n\n",
               name: "Gemini API"),
    ]

    /// A backend that answers nothing (streamed or not): Test Connection fails naming the provider in use, never Bedrock.
    @Test(MemorySecrets(), arguments: silent) func testConnectionWithNoResultNamesTheProvider(_ silent: Silent) async throws {
        let service = try LoopbackService(streamed: .init(contentType: "text/event-stream", body: silent.streamed),
                                          whole: .init(contentType: "application/json", body: Self.completion("")))
        defer { service.stop() }
        var config = openAI(service)
        config.provider = silent.provider
        let settings = ProviderSettings(model: "oai248-silent-\(UUID().uuidString.prefix(8))",
                                        baseURL: "http://127.0.0.1:\(service.port)" + (silent.provider == .openai ? "/v1" : ""),
                                        effort: "")
        switch silent.provider {
        case .anthropic: config.anthropic = settings
        case .gemini: config.gemini = settings
        default: config.openai = settings
        }
        let status = try await testConnection(config, provider: silent.provider)
        guard case let .failed(text) = status else {
            Issue.record("Test Connection didn't fail: \(status)")
            return
        }
        #expect(text.contains(silent.name), "\(text)")
        #expect(!text.contains("Bedrock"), "\(text)")
        #expect(!text.contains(Self.key), "\(text)")
    }
    #endif
}

#if canImport(Darwin)
/// An HTTP service on this Mac (127.0.0.1, a port the system picks), for Test Connection, which builds its own client
/// and so can't be given a stubbed session: a request whose body says `"stream": false` gets `whole`, every other
/// `streamed`. One request at a time, each on a connection of its own; every body is kept, in order.
final class LoopbackService: @unchecked Sendable {
    struct Reply: Sendable {
        var status = 200
        var contentType: String
        var body: String
    }

    let port: UInt16
    private let listener: Int32
    private let streamed: Reply
    private let whole: Reply
    private let state = Locked<(bodies: [Data], stopped: Bool)>(initialState: ([], false))

    init(streamed: Reply, whole: Reply) throws {
        self.streamed = streamed
        self.whole = whole
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw POSIXError(.EMFILE) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = 0
        address.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let listening = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                bind(fd, address, length) == 0 && listen(fd, 16) == 0 && getsockname(fd, address, &length) == 0
            }
        }
        guard listening else {
            close(fd)
            throw POSIXError(.EADDRINUSE)
        }
        listener = fd
        port = UInt16(bigEndian: address.sin_port)
        Thread { [self] in serve() }.start()
    }

    /// Each request's `"stream"` (nil: not sent), in order.
    var streamValues: [Bool?] {
        state.withLock { $0.bodies }.map { ((try? JSONSerialization.jsonObject(with: $0)) as? [String: Any])?["stream"] as? Bool }
    }

    func stop() { state.withLock { $0.stopped = true } }

    private func serve() {
        defer { close(listener) }
        while !state.withLock({ $0.stopped }) {
            var ready = pollfd(fd: listener, events: Int16(POLLIN), revents: 0)
            guard poll(&ready, 1, 50) > 0 else { continue }
            let client = accept(listener, nil, nil)
            guard client >= 0 else { continue }
            answer(client)
            close(client)
        }
    }

    private func answer(_ client: Int32) {
        var on: Int32 = 1
        setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        var wait = timeval(tv_sec: 5, tv_usec: 0)
        setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
        guard let body = Self.readBody(client) else { return }
        let object = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        let reply = object?["stream"] as? Bool == false ? whole : streamed
        state.withLock { $0.bodies.append(body) }
        let payload = Data(reply.body.utf8)
        let head = "HTTP/1.1 \(reply.status) \(reply.status == 200 ? "OK" : "Error")\r\nContent-Type: \(reply.contentType)\r\n"
            + "Content-Length: \(payload.count)\r\nConnection: close\r\n\r\n"
        let all = Data(head.utf8) + payload
        all.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var sent = 0
            while sent < raw.count {
                let count = write(client, base + sent, raw.count - sent)
                guard count > 0 else { return }
                sent += count
            }
        }
    }

    /// The request's body (by its Content-Length), once its headers and body are in; nil if the connection ended first.
    private static func readBody(_ client: Int32) -> Data? {
        var received = Data()
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            if let end = received.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(decoding: received[..<end.lowerBound], as: UTF8.self).lowercased()
                let length = head.components(separatedBy: "\r\n").first { $0.hasPrefix("content-length:") }
                    .flatMap { Int($0.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)) } ?? 0
                if received.count - end.upperBound >= length {
                    return received.subdata(in: end.upperBound..<end.upperBound + length)
                }
            }
            let count = read(client, &buffer, buffer.count)
            guard count > 0 else { return nil }
            received.append(contentsOf: buffer[0..<count])
        }
    }
}
#endif
