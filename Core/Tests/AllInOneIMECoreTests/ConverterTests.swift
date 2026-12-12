import Foundation
import os
import Testing
@testable import AllInOneIMECore

/// Serves canned responses keyed by host, so tests using different regions can run in parallel.
final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    struct Response: Sendable {
        var status: Int
        var headers: [String: String]
        var chunks: [Data]
    }

    private struct State {
        /// What the host answers, in turn; the last one again after that.
        var responses: [String: [Response]] = [:]
        /// What it was asked since it was registered, in order.
        var requests: [String: [URLRequest]] = [:]
    }

    private static let state = OSAllocatedUnfairLock(initialState: State())

    static func register(host: String, _ response: Response) {
        register(host: host, [response])
    }

    /// `responses` in turn, one a request (a request sent again gets the next).
    static func register(host: String, _ responses: [Response]) {
        state.withLock {
            $0.responses[host] = responses
            $0.requests[host] = []
        }
    }

    static func lastRequest(host: String) -> URLRequest? {
        state.withLock { $0.requests[host]?.last }
    }

    /// Every request to `host` since it was registered, their bodies as `httpBody`.
    static func requests(host: String) -> [URLRequest] {
        state.withLock { $0.requests[host] ?? [] }
    }

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        var request = self.request
        // URLSession hands the body over as a stream, which reads once: kept as data, for every look at it.
        if request.httpBody == nil, let stream = request.httpBodyStream {
            var data = Data(), buffer = [UInt8](repeating: 0, count: 4096)
            stream.open()
            while true {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                data.append(buffer, count: count)
            }
            stream.close()
            request.httpBody = data
        }
        let host = request.url?.host ?? ""
        let asked = request
        let response = Self.state.withLock { state -> Response? in
            state.requests[host, default: []].append(asked)
            guard let next = state.responses[host]?.first else { return nil }
            if state.responses[host]!.count > 1 { state.responses[host]!.removeFirst() }
            return next
        }
        guard let response, let url = request.url,
              let http = HTTPURLResponse(url: url, statusCode: response.status, httpVersion: "HTTP/1.1",
                                         headerFields: response.headers)
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
            return
        }
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
        for chunk in response.chunks {
            client?.urlProtocol(self, didLoad: chunk)
        }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// What an AI command's conversation reads out of a result of `@improve`, `@translate` or another AI command (0.7.8): its
/// one line is the whole answer, restored; the rows are the versions of its block (`AICommand.round`), labels read off.
extension ConversionResult {
    func aiCommandVersions(complete: Bool = true) -> [String] {
        AICommand.round(question: "", written: versions.first?.text ?? "", complete: complete).versions.map { AICommand.labelled($0).text }
    }
}

struct ConverterTests {
    /// What the captured answer (`bedrock-converse-stream`) says, from before the block of versions of 0.7.8.
    let captured = """
        ZH: 我今天有点不舒服
        EN: I'm feeling a bit under the weather today.
        EN: I'm not feeling great today.
        EN: I'm a little off today.
        """

    func host(_ region: String) -> String { "bedrock-runtime.\(region).amazonaws.com" }

    func makeConverter(region: String) -> Converter {
        var config = Config.default
        config.region = region
        config.awsProfile = "test"
        let fixed = config
        return Converter(
            client: BedrockClient(session: StubURLProtocol.session()),
            loadConfig: { fixed },
            loadCredentials: { _ in
                AWSSharedConfig.Resolved(
                    credentials: AWSCredentials(accessKeyId: "AKIDTEST", secretAccessKey: "secret"),
                    region: nil)
            })
    }

    func chunks(_ bytes: [UInt8], size: Int) -> [Data] {
        stride(from: 0, to: bytes.count, by: size).map { Data(bytes[$0..<min($0 + size, bytes.count)]) }
    }

    func collect(_ stream: AsyncThrowingStream<ConversionUpdate, Error>) async throws -> [ConversionUpdate] {
        var updates: [ConversionUpdate] = []
        for try await update in stream { updates.append(update) }
        return updates
    }

    @Test func streamsRealResponseIntoCandidatesAndCaches() async throws {
        let region = "us-test-1"
        StubURLProtocol.register(host: host(region), .init(
            status: 200, headers: ["Content-Type": "application/vnd.amazon.eventstream"],
            chunks: chunks(try fixture("bedrock-converse-stream"), size: 37)))
        let converter = makeConverter(region: region)

        let updates = try await collect(converter.convert("我今天有点不舒服"))
        let final = try #require(updates.last)
        #expect(final.isFinal)
        #expect(!final.fromCache)
        #expect(final.firstTokenLatency != nil)
        // The capture predates the block of versions: an answer without one is one version, the whole of it (spec rule 10),
        // and no line of it is read as a translation or a rewrite.
        #expect(final.result.rewrites.isEmpty && final.result.translations.isEmpty)
        #expect(final.rawText == captured && final.result.versions.map(\.text) == [captured])
        #expect(final.result.aiCommandVersions() == [captured])
        #expect(updates.count > 3)  // progressive updates while streaming
        #expect(updates.dropLast().allSatisfy { !$0.isFinal })

        let request = try #require(StubURLProtocol.lastRequest(host: host(region)))
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString ==
            "https://bedrock-runtime.us-test-1.amazonaws.com/model/us.anthropic.claude-haiku-4-5-20251001-v1%3A0/converse-stream")
        let auth = request.value(forHTTPHeaderField: "Authorization") ?? ""
        #expect(auth.hasPrefix("AWS4-HMAC-SHA256 Credential=AKIDTEST/"))
        #expect(auth.contains("/us-test-1/bedrock/aws4_request"))
        #expect(request.value(forHTTPHeaderField: "X-Amz-Date") != nil)

        let cached = try await collect(converter.convert("我今天有点不舒服"))
        #expect(cached.count == 1)
        #expect(cached.first?.fromCache == true)
        #expect(cached.first?.result == final.result)
    }

    @Test func mapsHTTPErrors() async throws {
        let region = "us-test-2"
        StubURLProtocol.register(host: host(region), .init(
            status: 403,
            headers: [
                "x-amzn-ErrorType": "AccessDeniedException:http://internal.amazon.com/coral/com.amazon.coral.service/",
                "Content-Type": "application/json",
            ],
            chunks: [Data(#"{"message":"You don't have access to the model with the specified model ID."}"#.utf8)]))
        let converter = makeConverter(region: region)
        await #expect(throws: BedrockError.http(
            status: 403, type: "AccessDeniedException",
            message: "You don't have access to the model with the specified model ID.")) {
            _ = try await collect(converter.convert("abc"))
        }
    }

    @Test func throwsStreamExceptions() async throws {
        let region = "us-test-3"
        StubURLProtocol.register(host: host(region), .init(
            status: 200, headers: [:], chunks: [Data(try fixture("all-header-types"))]))
        let converter = makeConverter(region: region)
        await #expect(throws: BedrockError.stream(
            type: "ThrottlingException", message: "Too many requests, please wait before trying again.")) {
            _ = try await collect(converter.convert("abc"))
        }
    }

    @Test func truncatedStreamIsAnError() async throws {
        let region = "us-test-4"
        let bytes = try fixture("bedrock-converse-stream")
        StubURLProtocol.register(host: host(region), .init(
            status: 200, headers: [:], chunks: [Data(bytes.dropLast(10))]))
        let converter = makeConverter(region: region)
        await #expect(throws: BedrockError.invalidResponse("stream ended mid-message")) {
            _ = try await collect(converter.convert("abc"))
        }
    }

    @Test func credentialErrorsPropagate() async {
        let converter = Converter(
            client: BedrockClient(session: StubURLProtocol.session()),
            loadConfig: { .default },
            loadCredentials: { throw AWSConfigError.profileNotFound($0) })
        await #expect(throws: AWSConfigError.profileNotFound("default")) {
            _ = try await collect(converter.convert("abc"))
        }
    }

    @Test func requestJSONShape() throws {
        var config = Config.default
        config.temperature = nil
        let data = try JSONEncoder().encode(Prompt.request(for: "你好", config: config))
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let inference = try #require(json["inferenceConfig"] as? [String: Any])
        #expect(inference["temperature"] == nil)
        #expect(inference["maxTokens"] as? Int == Config.default.maxTokens)
        let messages = try #require(json["messages"] as? [[String: Any]])
        let roles = messages.compactMap { $0["role"] as? String }
        #expect(roles.count == Prompt.examples.count * 2 + 1)
        #expect(roles.enumerated().allSatisfy { $0.element == ($0.offset % 2 == 0 ? "user" : "assistant") })
        let last = try #require(messages.last?["content"] as? [[String: Any]])
        #expect(last.first?["text"] as? String == "你好")
        let system = try #require(json["system"] as? [[String: Any]])
        let systemText = system.first?["text"] as? String ?? ""
        // The presets as the AI commands they are (0.7.8): their prompts, the versions asked for in the block of #290, no
        // tagged lines and no rewrite styles.
        let improve = PresetCommand.improve.defaultPrompt(language: AICommand.promptLanguage)
        #expect(systemText.contains(PresetCommand.translate.defaultPrompt(language: AICommand.promptLanguage)) && systemText.contains(improve))
        #expect(systemText.contains("```" + QuestionChat.Drafts.tag) && !systemText.contains("EN:") && !systemText.contains("STYLE_"))
        // Answers tag rewrites STYLE_…; the bare tags of before still read.
        #expect(RewriteStyle.forTag("STYLE_POLISH")?.tag == "POLISH" && RewriteStyle.forTag("POLISH")?.tag == "POLISH"
                && RewriteStyle.forTag("STYLE_JARGON")?.tag == "JARGON" && RewriteStyle.forTag("STYLE_NOPE") == nil)
        // Few-shot answers are blocks of versions: the translations first, then @improve's three as its default prompt
        // asks (natural, more formal, shorter: the Polish, Formal and Concise example rewrites).
        let firstAnswer = try #require((messages[1]["content"] as? [[String: Any]])?.first?["text"] as? String)
        let versions = ConversionResult(versions: [CandidateLine(firstAnswer)]).aiCommandVersions()
        let rewrites = ["润色", "正式", "简洁"].compactMap { RewriteStyle.named($0)?.exampleRewrites[0] }
        #expect(versions.count == 6 && Array(versions.suffix(3)) == rewrites, "\(versions)")
    }

    /// The hand-written example rewrites teach the model what each preset means: each must really
    /// reword its input and differ from the other presets.
    @Test func everyPresetExampleReallyRewords() {
        for (index, example) in Prompt.examples.enumerated() {
            var seen: Set<String> = [example.input.wordingKey]
            for style in RewriteStyle.catalog {
                #expect(style.exampleRewrites.count == Prompt.examples.count, "\(style.name)")
                let rewrite = style.exampleRewrites[index]
                #expect(seen.insert(rewrite.wordingKey).inserted, "\(style.name) for \(example.input): \(rewrite)")
            }
            let answer = Prompt.exampleAnswer(index, styles: RewriteStyle.catalog)
            let parsed = CandidateParser.parse(answer, isFinal: true)
            #expect(parsed.versions.count == 3, "\(example.input)")
            #expect(parsed.rewrites.map(\.style) == RewriteStyle.catalog.map(\.name), "\(example.input)")
        }
        let concise = RewriteStyle.named("简洁")!
        for (index, example) in Prompt.examples.enumerated() where example.input.containsHan {
            #expect(concise.exampleRewrites[index].count <= example.input.count, "简洁 is not shorter: \(example.input)")
        }
    }

    @Test func chineseOutputPromptAndExamples() {
        var config = Config.default
        config.setOrder([OutputLanguage.chinese])  // only Chinese: English is translated, Chinese polished
        let text = "this is a blocker bug"
        let defaultSpec = AICommand.spec(.both, text: text, config: config)
        let defaultRequest = AICommand.request(defaultSpec, input: text, config: config)
        #expect(defaultRequest.messages.count > 1)
        #expect(defaultRequest.messages.dropLast().contains { $0.content.first?.text.contains("```drafts") == true })
        config.presetCommands["improve"] = PresetOverride(prompt: "Polish this using jargon where it fits.")
        let spec = AICommand.spec(.both, text: text, config: config) { _ in [JargonEntry(term: "bandwidth")] }
        let request = AICommand.request(spec, input: text, config: config)
        let system = request.system.first?.text ?? ""
        #expect(spec.targets == [.chinese])
        let target = OutputLanguage.chinese.promptName
        #expect(system.contains("Target language: \(target)") && system.contains("Give 3 versions in \(target)"))
        #expect(system.contains("jargon") && system.contains("bandwidth"))
        #expect(system.contains("```drafts") && !system.contains("STYLE_JARGON"))
        #expect(request.messages.count == 1 && request.messages.last?.content.first?.text == text)
    }

    @Test func otherOutputLanguages() {
        var config = Config.default
        config.setOrder([OutputLanguage("ja")])
        let request = Prompt.request(for: "辛苦了", config: config)
        let system = request.system.first?.text ?? ""
        #expect(system.contains("Target language: Japanese. Give 3 versions in Japanese."))
        // The examples are in English and Chinese: none are sent for Japanese, just the sentence.
        #expect(request.messages.count == 1 && request.messages.first?.content.first?.text == "辛苦了")
        // The answer's JA lines are the versions; lines in another language are ignored.
        let answer = "JA: お疲れさまです\nEN: Thanks\nja: ご苦労さま\n**JA:** お疲れ！\nSTYLE_POLISH: 辛苦啦"
        let parsed = CandidateParser.parse(answer, isFinal: true, output: OutputLanguage("ja"))
        #expect(parsed.versions.map(\.text) == ["お疲れさまです", "ご苦労さま", "お疲れ！"])
        #expect(parsed.rewrites.map(\.style) == ["润色"])
        // Traditional Chinese, tagged ZHHANT (also read as ZH-HANT); a ZH line isn't one of its versions.
        let traditional = CandidateParser.parse("ZH-HANT: 辛苦了\nZH: 辛苦了", isFinal: true, output: OutputLanguage("zh-Hant"))
        #expect(traditional.versions.map(\.text) == ["辛苦了"])
    }

    @Test func everyExampleHasThreeVersionsInBothLanguages() {
        for example in Prompt.examples {
            #expect(example.english.count == 3 && example.chinese.count == 3, "\(example.input)")
            #expect(example.english.allSatisfy { !$0.containsHan } && example.chinese.allSatisfy { $0.containsHan })
            let wordings = Set((example.english + example.chinese).map(\.wordingKey))
            #expect(wordings.count == 6, "\(example.input): versions repeat each other")
        }
    }

    @Test func outputLanguageIsPartOfTheCacheKey() async throws {
        let region = "us-test-5"
        StubURLProtocol.register(host: host(region), .init(
            status: 200, headers: [:], chunks: [Data(try fixture("bedrock-converse-stream"))]))
        var config = Config.default
        config.region = region
        let english = config
        config.setOrder([OutputLanguage.chinese])
        let chinese = config
        let output = OSAllocatedUnfairLock(initialState: english)
        let converter = Converter(
            client: BedrockClient(session: StubURLProtocol.session()),
            loadConfig: { output.withLock { $0 } },
            loadCredentials: { _ in
                AWSSharedConfig.Resolved(credentials: AWSCredentials(accessKeyId: "AKIDTEST", secretAccessKey: "s"), region: nil)
            })
        let first = try await collect(converter.convert("我今天有点不舒服"))
        #expect(first.last?.fromCache == false && first.last?.result.versions.count == 1)
        output.withLock { $0 = chinese }
        let second = try await collect(converter.convert("我今天有点不舒服"))
        #expect(second.last?.fromCache == false)
        // Asked again, for what Chinese output asks: the sentence polished, nothing to translate it into.
        let bodies = StubURLProtocol.requests(host: host(region)).map { String(decoding: $0.httpBody ?? Data(), as: UTF8.self) }
        #expect(bodies.count == 2 && bodies.first?.contains("Target language: English") == true
                && bodies.last?.contains("Target language") == false)
    }

    @Test func jargonListIsReadOnlyWithTheStyleAndPartOfTheCacheKey() async throws {
        let region = "us-test-6"
        StubURLProtocol.register(host: host(region), .init(
            status: 200, headers: [:], chunks: [Data(try fixture("bedrock-converse-stream"))]))
        var config = Config.default
        config.region = region
        config.rewriteStyles = ["简洁"]
        let state = OSAllocatedUnfairLock(initialState: (config: config, list: [JargonEntry(term: "PRFAQ")], reads: 0))
        let converter = Converter(
            client: BedrockClient(session: StubURLProtocol.session()),
            loadConfig: { state.withLock { $0.config } },
            loadCredentials: { _ in
                AWSSharedConfig.Resolved(credentials: AWSCredentials(accessKeyId: "AKIDTEST", secretAccessKey: "s"), region: nil)
            },
            loadJargon: { _ in state.withLock { $0.reads += 1; return $0.list } })
        _ = try await collect(converter.convert("我今天有点不舒服"))
        #expect(state.withLock { $0.reads } == 0)  // no jargon (黑话) style: the list isn't even read
        state.withLock { $0.config.rewriteStyles = ["黑话"] }
        let first = try await collect(converter.convert("我今天有点不舒服"))
        #expect(first.last?.fromCache == false && state.withLock { $0.reads } == 1)
        let again = try await collect(converter.convert("我今天有点不舒服"))
        #expect(again.last?.fromCache == true)
        state.withLock { $0.list = [JargonEntry(term: "LP")] }
        let changed = try await collect(converter.convert("我今天有点不舒服"))
        #expect(changed.last?.fromCache == false)  // a different list gives a different answer
    }

    @Test func serverErrorTextIsCapped() {
        let huge = String(repeating: "x", count: 100_000)
        guard case let .http(_, type, message) = BedrockClient.httpError(
            status: 500, typeHeader: String(repeating: "T", count: 500),
            body: Array(#"{"message":"\#(huge)"}"#.utf8))
        else { Issue.record("expected an HTTP error"); return }
        #expect(message.count <= 301)
        #expect((type ?? "").count <= 101)
    }

    @Test func truncatedOutputDropsTheCutOffLine() {
        let text = "EN: I'm under the weather.\nEN: I'm not feeling well.\nEN: I feel a bit o"
        let cut = Converter.finalResult(text, stopReason: "max_tokens")
        #expect(cut.versions.map(\.text) == ["I'm under the weather.", "I'm not feeling well."])
        #expect(cut.versions.allSatisfy { $0.isComplete })
        let rewriteCut = Converter.finalResult(text + "ff.\nSTYLE_POLISH: 我今天", stopReason: "max_tokens")
        #expect(rewriteCut.versions.count == 3)
        #expect(rewriteCut.rewrites.isEmpty)
        let secondCut = Converter.finalResult(text + "ff.\nSTYLE_POLISH: 我今天身体不太舒服。\nSTYLE_FORMAL: 今天", stopReason: "max_tokens")
        #expect(secondCut.rewrites == [Rewrite(style: "润色", line: CandidateLine("我今天身体不太舒服。"))])
        let normal = Converter.finalResult(text, stopReason: "end_turn")
        #expect(normal.versions.last?.text == "I feel a bit o")  // finished normally: last line is complete
    }

    @Test func lruEvictsOldest() {
        var cache = LRUCache(capacity: 2)
        let r = ConversionResult(versions: [CandidateLine("x")])
        cache.set("a", r)
        cache.set("b", r)
        _ = cache.get("a")
        cache.set("c", r)
        #expect(cache.get("a") == r)
        #expect(cache.get("b") == nil)
        #expect(cache.get("c") == r)
    }
}
