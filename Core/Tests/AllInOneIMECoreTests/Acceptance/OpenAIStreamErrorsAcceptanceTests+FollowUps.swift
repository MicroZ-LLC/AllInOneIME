import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import AllInOneIMECore

/// Two follow-ups to #252, on the OpenAI-compatible backends that can't stream (#248).
///
/// 1. A streamed request that failed before any answer text is still asked again once with `"stream": false`, whatever
///    failed; but the backend is remembered (asked without streaming from then on) only for the #248 pattern: an empty
///    stream (Chat Completions chunks with no text in any, not cut off) or a problem object sent outside the `data:` lines.
///    A `data:` event that is an error (`{"error": {…}}`, `{"error": "…"}`) is likely a passing provider error: the answer
///    asked again is the answer, nothing is remembered, the next request streams again, and Test Connection doesn't say it
///    didn't stream. When the request without streaming fails too, the error shown is today's, the same `ProviderError`.
/// 2. A streamed request answered (HTTP 200) with `Content-Type: application/json` and one whole `chat.completion` body
///    has that body for its answer: its text, its usage and its stop, in that one request; nothing remembered. An error or
///    problem object in such a body is an error as today (as one outside the `data:` lines), never with the key. SSE
///    answers (`text/event-stream`, or no JSON content type) and the other providers are read as today.
///
/// The rig (`StubURLProtocol`, a client and a host of its own per test, `LoopbackService` for Test Connection) is
/// `OpenAIStreamErrorsAcceptanceTests`' own; the hosts here start with `oai252-`.
extension OpenAIStreamErrorsAcceptanceTests {
    /// The Chat Completions chunk that ends a stream: no text, `finish_reason`.
    static func finish(_ reason: String) -> String {
        #"data: {"id":"chatcmpl-oai252","object":"chat.completion.chunk","choices":[{"index":0,"delta":{},"finish_reason":""#
            + reason + #""}]}"#
    }

    /// A chunk with `text`.
    static func chunk(_ text: String) -> String {
        #"data: {"id":"chatcmpl-oai252","object":"chat.completion.chunk","choices":[{"index":0,"delta":{"content":""#
            + text + #""},"finish_reason":null}]}"#
    }

    /// Each event's kind, in order: "text", "usage" or "stop".
    static func kinds(_ events: [BedrockStreamEvent]) -> [String] {
        events.map { event in
            switch event {
            case .textDelta, .textReplaced: "text"
            case .metadata: "usage"
            case .messageStop: "stop"
            }
        }
    }

    static func usage(_ outcome: Outcome) -> (input: Int?, output: Int?)? {
        for event in outcome.events {
            if case let .metadata(_, input, output) = event { return (input, output) }
        }
        return nil
    }

    // MARK: - 1. Remembered only for the #248 pattern

    struct StreamFailure: Sendable, CustomTestStringConvertible {
        var name: String
        /// What the backend streams (HTTP 200, `text/event-stream`).
        var streamed: String
        /// What the user is shown, as today, when the request without streaming fails too.
        var error: ProviderError
        var testDescription: String { name }
    }

    /// A `data:` event that is an error, before any text: a provider's (likely passing) error, not the #248 pattern. The
    /// spec names `{"error": {…}}` and `{"error": "…"}`; a problem object on a `data:` line isn't one sent outside them,
    /// so it isn't the pattern either.
    static let dataErrors: [StreamFailure] = [
        StreamFailure(name: "error-object",
                      streamed: emptyAssistant + "\n\n" + #"data: {"error":{"message":"Model overloaded","code":503}}"# + "\n\n",
                      error: .stream(provider: .openai, type: "503", message: "Model overloaded")),
        StreamFailure(name: "error-object-typed",
                      streamed: emptyAssistant + "\n\n"
                          + #"data: {"error":{"message":"The server had an error processing your request","type":"server_error"}}"#
                          + "\n\n",
                      error: .stream(provider: .openai, type: "server_error",
                                     message: "The server had an error processing your request")),
        StreamFailure(name: "error-string",
                      streamed: emptyAssistant + "\n\n" + #"data: {"error":"Upstream connection reset"}"# + "\n\n",
                      error: .stream(provider: .openai, type: "error", message: "Upstream connection reset")),
        StreamFailure(name: "error-first",
                      streamed: #"data: {"error":{"message":"Provider returned error","code":502}}"# + "\n\n",
                      error: .stream(provider: .openai, type: "502", message: "Provider returned error")),
        StreamFailure(name: "problem-in-data",
                      streamed: emptyAssistant + "\n\n"
                          + #"data: {"title":"Service Unavailable","detail":"Model is loading","status":503}"# + "\n\n",
                      error: .stream(provider: .openai, type: "503", message: "Model is loading")),
    ]

    /// A `data:` error event before any text, then a working answer without streaming: two requests, the second with
    /// `"stream": false`, and its answer (text, usage, stop) is the answer. Nothing is remembered: the same client's next
    /// request to the same backend streams first again.
    @Test(arguments: dataErrors)
    func aDataErrorEventIsAskedAgainWithoutStreamingButNotRemembered(_ failure: StreamFailure) async throws {
        let host = "oai252-data-\(failure.name).test"
        StubURLProtocol.register(host: host, [Self.sse(failure.streamed), Self.json(Self.completion(Self.answer)),
                                              Self.sse(Self.streamed(Self.answer))])
        let client = client(), config = openAI(host)

        let first = await send(client, config)
        #expect(first.error == nil, "\(Self.shown(first.error))")
        #expect(first.answerEvents == [.textDelta(Self.answer), .messageStop(reason: "stop")], "\(first.events)")
        #expect(Self.usage(first).map { [$0.input, $0.output] } == [21, 9], "\(first.events)")
        #expect(Self.streamValues(host) == [true, false])

        let second = await send(client, config)
        #expect(Self.streamValues(host) == [true, false, true],
                "the backend was remembered after a data: error event: the next request wasn't streamed")
        #expect(second.error == nil && second.text == Self.answer, "\(Self.shown(second.error)) \(second.events)")
    }

    /// The same, through the converter (a command's request): the versions come from the answer without streaming, and
    /// the next conversion streams again.
    @Test func aConversionAfterADataErrorEventIsNotRemembered() async throws {
        let host = "oai252-data-converter.test"
        let failure = try #require(Self.dataErrors.first)
        StubURLProtocol.register(host: host, [Self.sse(failure.streamed), Self.json(Self.completion(Self.drafts)),
                                              Self.sse(Self.streamed(Self.drafts))])
        let config = openAI(host)
        let converter = Converter(client: BedrockClient(session: StubURLProtocol.session()), loadConfig: { config },
                                  loadKey: { _, _ in Self.key })
        var final: ConversionUpdate?
        for try await update in converter.convert("辛苦了") where update.isFinal { final = update }
        #expect(final.map { AIDrafts.versions($0.result) } == Self.versions)
        #expect(Self.streamValues(host) == [true, false])

        // Another sentence: the converter answers one it already converted from its cache, with no request.
        final = nil
        var failed: Error?
        do {
            for try await update in converter.convert("让你久等了") where update.isFinal { final = update }
        } catch {
            failed = error
        }
        #expect(Self.streamValues(host) == [true, false, true], "the second conversion wasn't streamed")
        #expect(failed == nil && final.map { AIDrafts.versions($0.result) } == Self.versions, "\(Self.shown(failed))")
    }

    /// The #248 pattern: what was given when the stream failed.
    static let pattern248: [NoAnswer] = [
        NoAnswer(name: "empty", response: sse(emptyAssistant + "\n\ndata: [DONE]\n\n")),
        NoAnswer(name: "stop-without-text", response: sse(emptyAssistant + "\n\n" + finish("stop") + "\n\ndata: [DONE]\n\n")),
        NoAnswer(name: "empty-no-done", response: sse(emptyAssistant + "\n\n")),
        NoAnswer(name: "problem-line", response: sse(issueStream)),
        NoAnswer(name: "problem-lines", response: sse(emptyAssistant + "\n\n" + """
            {
              "title": "Bad Gateway",
              "detail": "The upstream model did not answer in time",
              "status": 502
            }

            """)),
        NoAnswer(name: "problem-body", response: json(problem, type: "application/problem+json")),
        NoAnswer(name: "json-problem-body", response: json(problem)),
    ]

    /// The #248 pattern (an empty stream, a problem object outside the `data:` lines) and a working answer without
    /// streaming: remembered as before, so the same client's next request to the backend is one, not streamed.
    @Test(arguments: pattern248) func theIssuePatternIsStillRemembered(_ shape: NoAnswer) async throws {
        let host = "oai252-remembered-\(shape.name).test"
        StubURLProtocol.register(host: host, [shape.response, Self.json(Self.completion(Self.answer)),
                                              Self.json(Self.completion(Self.answer))])
        let client = client(), config = openAI(host)

        let first = await send(client, config)
        #expect(first.error == nil && first.text == Self.answer, "\(Self.shown(first.error)) \(first.events)")
        #expect(Self.streamValues(host) == [true, false])

        let second = await send(client, config)
        #expect(second.error == nil && second.text == Self.answer, "\(Self.shown(second.error)) \(second.events)")
        #expect(Self.streamValues(host) == [true, false, false], "the backend wasn't remembered")
    }

    /// What failed in the stream, with the request without streaming failing too.
    static let bothFail: [StreamFailure] = dataErrors + [
        StreamFailure(name: "problem-line", streamed: issueStream,
                      error: .stream(provider: .openai, type: "502", message: detail)),
    ]

    /// The request without streaming fails too: the error shown is today's (the streamed attempt's problem, its detail),
    /// the very `ProviderError` it was, nothing wrapped around it; and nothing is remembered: the next request streams.
    @Test(arguments: bothFail)
    func aRetryThatFailsShowsTodaysErrorAndRemembersNothing(_ failure: StreamFailure) async throws {
        let host = "oai252-both-fail-\(failure.name).test"
        let proxy = #"{"error":{"message":"Bad gateway from the proxy","type":"server_error"}}"#
        StubURLProtocol.register(host: host, [Self.sse(failure.streamed), Self.json(proxy, status: 502),
                                              Self.sse(Self.streamed(Self.answer))])
        let client = client(), config = openAI(host)

        let first = await send(client, config)
        let error = try #require(first.error, "no error: \(first.events)")
        #expect(error as? ProviderError == failure.error, "\(type(of: error)): \(error)")
        let text = Self.shown(error)
        #expect(text == Self.shown(failure.error), "\(text)")
        #expect(text.contains("OpenAI-compatible") && !text.contains("Bedrock"), "\(text)")
        #expect(!text.contains("no result") && !text.contains(Self.key), "\(text)")
        #expect(first.text.isEmpty)
        #expect(Self.streamValues(host) == [true, false])

        let second = await send(client, config)
        #expect(second.error == nil && second.text == Self.answer, "\(Self.shown(second.error))")
        #expect(Self.streamValues(host) == [true, false, true], "a backend whose retry failed was remembered")
    }

    /// Text, then a `data:` error event: not asked again (as today); the text stays, and the error reaching the caller is
    /// the `ProviderError` it was, nothing wrapped around it.
    @Test func aDataErrorEventAfterTextIsNotAskedAgain() async throws {
        let host = "oai252-text-then-data-error.test"
        let stream = Self.emptyAssistant + "\n\n" + Self.chunk("EN: Thanks for") + "\n\n"
            + #"data: {"error":{"message":"Model overloaded","code":503}}"# + "\n\n"
        StubURLProtocol.register(host: host, [Self.sse(stream), Self.json(Self.completion(Self.answer))])
        let outcome = await send(client(), openAI(host))
        #expect(outcome.text == "EN: Thanks for")
        let error = try #require(outcome.error, "the error after the text was skipped: \(outcome.events)")
        #expect(error as? ProviderError == .stream(provider: .openai, type: "503", message: "Model overloaded"),
                "\(type(of: error)): \(error)")
        #expect(Self.streamValues(host) == [true])
    }

    /// A stream with no text that says it was cut off (`"finish_reason": "length"`, a reasoning model that spent its
    /// tokens thinking) isn't the #248 pattern: as today, one request each time, nothing asked again or remembered.
    @Test func aCutOffStreamWithNoTextIsNeitherAskedAgainNorRemembered() async throws {
        let host = "oai252-cut-off.test"
        let stream = Self.emptyAssistant + "\n\n" + Self.finish("length") + "\n\ndata: [DONE]\n\n"
        StubURLProtocol.register(host: host, [Self.sse(stream), Self.sse(stream), Self.json(Self.completion(Self.answer))])
        let client = client(), config = openAI(host)

        let first = await send(client, config)
        #expect(first.error == nil, "\(Self.shown(first.error))")
        #expect(first.text.isEmpty && first.events.contains(.messageStop(reason: "max_tokens")), "\(first.events)")
        #expect(Self.streamValues(host) == [true])

        let second = await send(client, config)
        #expect(second.error == nil && second.text.isEmpty, "\(Self.shown(second.error)) \(second.events)")
        #expect(Self.streamValues(host) == [true, true])
    }

    // MARK: - 2. A whole chat.completion JSON answer to a streamed request

    struct WholeBody: Sendable, CustomTestStringConvertible {
        var name: String
        var contentType: String
        var body: String
        var testDescription: String { name }
    }

    /// `json` over several lines, as some services write it.
    static func prettyPrinted(_ json: String) -> String {
        guard let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
        else { return json }
        return String(decoding: data, as: UTF8.self)
    }

    static let wholeAnswers: [WholeBody] = [
        WholeBody(name: "json", contentType: "application/json", body: completion(answer)),
        WholeBody(name: "json-charset", contentType: "application/json; charset=utf-8", body: completion(answer)),
        WholeBody(name: "json-pretty", contentType: "application/json", body: prettyPrinted(completion(answer))),
    ]

    /// A streamed request answered with HTTP 200, `Content-Type: application/json` and one whole Chat Completions body:
    /// that body is the answer (the text, the usage, then the stop), from that one request, `"stream": true`. Nothing is
    /// remembered: the next request is one streamed request again.
    @Test(arguments: wholeAnswers) func aWholeJSONAnswerToAStreamedRequestIsTheAnswer(_ whole: WholeBody) async throws {
        let host = "oai252-whole-\(whole.name).test"
        let answer = Self.json(whole.body, type: whole.contentType)
        StubURLProtocol.register(host: host, [answer, answer, Self.json(Self.completion("EN: Wrong."))])
        let client = client(), config = openAI(host)

        let first = await send(client, config)
        #expect(first.error == nil, "\(Self.shown(first.error))")
        #expect(first.answerEvents == [.textDelta(Self.answer), .messageStop(reason: "stop")], "\(first.events)")
        #expect(Self.usage(first).map { [$0.input, $0.output] } == [21, 9], "no usage: \(first.events)")
        #expect(Self.kinds(first.events) == ["text", "usage", "stop"], "\(first.events)")
        #expect(Self.streamValues(host) == [true], "not one streamed request")

        let second = await send(client, config)
        #expect(second.error == nil && second.text == Self.answer, "\(Self.shown(second.error)) \(second.events)")
        #expect(Self.streamValues(host) == [true, true], "the second request wasn't one streamed request")
    }

    /// The whole answer's finish reason reads as a streamed one's: "length" is cut off ("max_tokens").
    @Test func aCutOffWholeJSONAnswerSaysMaxTokens() async throws {
        let host = "oai252-whole-length.test"
        StubURLProtocol.register(host: host, [Self.json(Self.completion("EN: Thanks for", finish: "length")),
                                              Self.json(Self.completion(Self.answer))])
        let outcome = await send(client(), openAI(host))
        #expect(outcome.error == nil, "\(Self.shown(outcome.error))")
        #expect(outcome.answerEvents == [.textDelta("EN: Thanks for"), .messageStop(reason: "max_tokens")], "\(outcome.events)")
        #expect(Self.streamValues(host) == [true])
    }

    /// The whole way through the converter: the versions come from the whole answer, in one streamed request.
    @Test func aConversionGetsAWholeJSONAnswerInOneRequest() async throws {
        let host = "oai252-whole-converter.test"
        StubURLProtocol.register(host: host, [Self.json(Self.completion(Self.drafts)),
                                              Self.json(Self.completion(AIDrafts.block(["Wrong."])))])
        let config = openAI(host)
        let converter = Converter(client: BedrockClient(session: StubURLProtocol.session()), loadConfig: { config },
                                  loadKey: { _, _ in Self.key })
        var final: ConversionUpdate?
        for try await update in converter.convert("辛苦了") where update.isFinal { final = update }
        #expect(final.map { AIDrafts.versions($0.result) } == Self.versions)
        #expect(Self.streamValues(host) == [true])
    }

    struct JSONError: Sendable, CustomTestStringConvertible {
        var name: String
        var contentType: String
        var body: String
        /// What the error shown says (each).
        var says: [String]
        var testDescription: String { name }
    }

    /// Error and problem objects as the whole `application/json` body of an HTTP 200 answer, each echoing the key.
    static let jsonErrors: [JSONError] = [
        JSONError(name: "problem", contentType: "application/json",
                  body: #"{"title":"Unauthorized","detail":"Upstream refused the token \#(key) for this model","status":401}"#,
                  says: ["401", "Upstream refused the token"]),
        JSONError(name: "problem-pretty", contentType: "application/json; charset=utf-8",
                  body: prettyPrinted(#"{"title":"Service Unavailable","detail":"No capacity for \#(key) right now","status":503}"#),
                  says: ["503", "No capacity for"]),
        JSONError(name: "error-object", contentType: "application/json",
                  body: #"{"error":{"message":"Upstream refused the token \#(key)","type":"invalid_request_error"}}"#,
                  says: ["Upstream refused the token"]),
        JSONError(name: "error-string", contentType: "application/json",
                  body: #"{"error":"Upstream refused the token \#(key)"}"#,
                  says: ["Upstream refused the token"]),
    ]

    /// An `application/json` body that is an error or a problem object is an error as today, as one sent outside the
    /// `data:` lines: asked again once without streaming, and when that fails too the error shown is the object's (its
    /// status and detail), naming the OpenAI-compatible API, never the key.
    @Test(arguments: jsonErrors) func anErrorInAWholeJSONBodyIsAnErrorWithoutTheKey(_ body: JSONError) async throws {
        let host = "oai252-json-error-\(body.name).test"
        let proxy = #"{"error":{"message":"Bad gateway from the proxy","type":"server_error"}}"#
        StubURLProtocol.register(host: host, [Self.json(body.body, type: body.contentType), Self.json(proxy, status: 502)])
        let outcome = await send(client(), openAI(host))
        let error = try #require(outcome.error, "no error: \(outcome.events)")
        #expect(error is ProviderError, "\(type(of: error)): \(error)")
        let text = Self.shown(error)
        for part in body.says { #expect(text.contains(part), "\(body.name): \(text)") }
        #expect(text.contains("OpenAI-compatible") && !text.contains("Bedrock"), "\(text)")
        #expect(!text.contains(Self.key), "\(text)")
        #expect(!error.localizedDescription.contains(Self.key) && !"\(error)".contains(Self.key), "\(error)")
        #expect(outcome.text.isEmpty)
        #expect(Self.streamValues(host) == [true, false])
    }

    struct SSEType: Sendable, CustomTestStringConvertible {
        var name: String
        var headers: [String: String]
        var testDescription: String { name }
    }

    static let sseTypes: [SSEType] = [
        SSEType(name: "event-stream", headers: ["Content-Type": "text/event-stream"]),
        SSEType(name: "event-stream-charset", headers: ["Content-Type": "text/event-stream; charset=utf-8"]),
        SSEType(name: "text-plain", headers: ["Content-Type": "text/plain"]),
        SSEType(name: "no-content-type", headers: [:]),
    ]

    /// An SSE answer, whatever it's labelled short of JSON, is read as today: streamed, one request each time.
    @Test(arguments: sseTypes) func anSSEAnswerIsReadAsToday(_ type: SSEType) async throws {
        let host = "oai252-sse-\(type.name).test"
        let streamed = StubURLProtocol.Response(status: 200, headers: type.headers, chunks: [Data(Self.streamed(Self.answer).utf8)])
        StubURLProtocol.register(host: host, [streamed, streamed, Self.json(Self.completion("EN: Wrong."))])
        let client = client(), config = openAI(host)

        let first = await send(client, config)
        #expect(first.error == nil && first.text == Self.answer, "\(Self.shown(first.error)) \(first.events)")
        #expect(Self.streamValues(host) == [true])
        let second = await send(client, config)
        #expect(second.error == nil && second.text == Self.answer, "\(Self.shown(second.error)) \(second.events)")
        #expect(Self.streamValues(host) == [true, true])
    }

    /// Only the OpenAI-compatible API reads a whole JSON answer to a streamed request: the Claude API and Gemini, answered
    /// so, are read as today (no `data:` lines: no text, no error), in one request.
    @Test func theOtherProvidersAnsweredWithAWholeJSONBodyAreAsToday() async throws {
        let claude = "oai252-claude-json.test"
        let message = #"{"id":"msg_1","type":"message","role":"assistant","model":"claude-test","content":[{"type":"text","text":"EN: Thanks for waiting."}],"stop_reason":"end_turn","usage":{"input_tokens":21,"output_tokens":9}}"#
        StubURLProtocol.register(host: claude, [Self.json(message), Self.json(message)])
        var config = Config.default
        config.uiLanguage = "en"
        config.provider = .anthropic
        config.anthropic = ProviderSettings(model: "claude-test", baseURL: "https://\(claude)")
        let fromClaude = await send(client(), config)
        #expect(fromClaude.error == nil && fromClaude.text.isEmpty, "\(Self.shown(fromClaude.error)) \(fromClaude.events)")
        #expect(StubURLProtocol.requests(host: claude).count == 1)

        let gemini = "oai252-gemini-json.test"
        let candidates = #"{"candidates":[{"content":{"role":"model","parts":[{"text":"EN: Thanks for waiting."}]},"finishReason":"STOP"}],"usageMetadata":{"promptTokenCount":21,"candidatesTokenCount":9}}"#
        StubURLProtocol.register(host: gemini, [Self.json(candidates), Self.json(candidates)])
        config.provider = .gemini
        config.gemini = ProviderSettings(model: "gemini-test", baseURL: "https://\(gemini)")
        let fromGemini = await send(client(), config)
        #expect(fromGemini.error == nil && fromGemini.text.isEmpty, "\(Self.shown(fromGemini.error)) \(fromGemini.events)")
        #expect(StubURLProtocol.requests(host: gemini).count == 1)
    }

    // MARK: - Test Connection

    #if canImport(Darwin)
    /// Test Connection on a backend whose stream fails with a `data:` error event and whose answer without streaming
    /// works: passed, with that answer, saying nothing about streaming (nothing was remembered); a second test streams
    /// first again.
    @Test(MemorySecrets()) func testConnectionAfterADataErrorEventDoesNotSayItDidntStream() async throws {
        let failure = try #require(Self.dataErrors.first)
        let service = try LoopbackService(streamed: .init(contentType: "text/event-stream", body: failure.streamed),
                                          whole: .init(contentType: "application/json", body: Self.completion(Self.answer)))
        defer { service.stop() }
        let config = openAI(service)

        let status = try await testConnection(config, provider: .openai)
        guard case let .passed(text) = status else {
            Issue.record("Test Connection didn't pass: \(status)")
            return
        }
        #expect(Self.versions.contains { text.contains($0) }, "\(text)")
        #expect(!text.lowercased().contains("stream"), "says it didn't stream, as if remembered: \(text)")
        #expect(service.streamValues == [true, false])

        let again = try await testConnection(config, provider: .openai)
        guard case let .passed(second) = again else {
            Issue.record("Test Connection didn't pass the second time: \(again)")
            return
        }
        #expect(!second.lowercased().contains("stream"), "\(second)")
        #expect(service.streamValues == [true, false, true, false], "the second test didn't stream first")
    }

    /// Test Connection on a backend whose stream is empty (the #248 pattern) and whose answer without streaming works:
    /// passed, saying it didn't stream; a second test is one request, not streamed.
    @Test(MemorySecrets()) func testConnectionAfterAnEmptyStreamSaysItDidntStream() async throws {
        let service = try LoopbackService(streamed: .init(contentType: "text/event-stream",
                                                          body: Self.emptyAssistant + "\n\ndata: [DONE]\n\n"),
                                          whole: .init(contentType: "application/json", body: Self.completion(Self.answer)))
        defer { service.stop() }
        let config = openAI(service)

        let status = try await testConnection(config, provider: .openai)
        guard case let .passed(text) = status else {
            Issue.record("Test Connection didn't pass: \(status)")
            return
        }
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

    /// Test Connection on a backend that answers the streamed request with a whole `application/json` Chat Completions
    /// body: passed with its answer, one streamed request, nothing about streaming; the same again.
    @Test(MemorySecrets()) func testConnectionOfAWholeJSONAnswerPassesInOneRequest() async throws {
        let service = try LoopbackService(streamed: .init(contentType: "application/json", body: Self.completion(Self.answer)),
                                          whole: .init(contentType: "application/json", body: Self.completion("EN: Wrong.")))
        defer { service.stop() }
        let config = openAI(service)

        let status = try await testConnection(config, provider: .openai)
        guard case let .passed(text) = status else {
            Issue.record("Test Connection didn't pass: \(status)")
            return
        }
        #expect(text.contains(Self.versions[0]), "\(text)")
        #expect(!text.lowercased().contains("stream"), "\(text)")
        #expect(service.streamValues == [true])

        let again = try await testConnection(config, provider: .openai)
        guard case let .passed(second) = again else {
            Issue.record("Test Connection didn't pass the second time: \(again)")
            return
        }
        #expect(second.contains(Self.versions[0]) && !second.lowercased().contains("stream"), "\(second)")
        #expect(service.streamValues == [true, true])
    }
    #endif
}
