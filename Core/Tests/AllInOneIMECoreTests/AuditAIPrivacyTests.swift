import AllInOneIMETestSupport
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import AllInOneIMECore

/// Regression tests for AI privacy and security fixes: isolated CLI writing redaction, XML-escaped custom redaction
/// words, Antigravity offline PreToolUse hook, same-origin MCP redirects, and Bedrock redirect/auth refusal.
struct AuditAIPrivacyTests {
    @Test func cliWritingCommandUsesIsolatedRedaction() async throws {
        let root = TestScratch.temporary("audit-ai-02-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ClaudeSessionStore(directory: root.appendingPathComponent("session"))
        let fake = FakeClaude()
        let session = ClaudeSessionManager(launcher: fake, store: store, userSettings: { nil })
        defer { session.stop() }

        var cfg = Config.default
        cfg.ai = .cli(.claude)
        cfg.redaction = RedactionSettings(enabled: true)
        let config = cfg

        let conv = QuestionConversation(id: UUID().uuidString)
        let qStream = session.ask("hello question", in: conv)
        #expect(await Timing.eventually { fake.last != nil })
        let p1 = try #require(fake.last)
        p1.started()
        p1.messageStarted()
        p1.text("Got it.")
        p1.done("Got it.")
        for try await _ in qStream {}

        let questionRedaction = session.redacting(config.redaction) { r in
            r?.hide("My private email is alice.example@example.com") ?? ""
        }
        #expect(questionRedaction.result.contains("[EMAIL_1]"))

        let converter = Converter(loadConfig: { config }, appleModel: StubAppleModel(answer: []), claudeSession: session)
        let route = FastRoute(config: config, slow: true, session: session)
        let (writingRedaction, hiddenInput) = converter.redacting(route) { r in
            r?.hide("Reply to Bob: please confirm") ?? ""
        }
        #expect(hiddenInput == "Reply to Bob: please confirm")
        #expect(writingRedaction?.restore("Sure, contact [EMAIL_1]") == "Sure, contact [EMAIL_1]")
    }

    /// Captures the `LaunchSpec` passed by `ClaudeSessionManager` through `ProcessClaudeSessionLauncher` so tests can
    /// verify the exact process environment and arguments handed off at launch.
    final class CapturingProcessLauncher: ProcessLauncher, @unchecked Sendable {
        final class StubProcess: LaunchedProcess, @unchecked Sendable {
            var processIdentifier: Int32 { 0 }
            var isRunning: Bool { false }
            var treeIsRunning: Bool { false }
            var terminationStatus: Int32 { 0 }
            func waitUntilExit() {}
            func terminate() -> Bool { true }
            func kill() -> Bool { true }
        }

        private let specs = Locked<[LaunchSpec]>(initialState: [])
        var lastSpec: LaunchSpec? { specs.withLock { $0.last } }
        var canLaunch: Bool { true }
        var environment: [String: String] { [:] }
        var loginEnvironment: [String: String] { [:] }
        func isRunnable(_ program: URL) -> Bool { true }

        func launch(_ spec: LaunchSpec) throws -> any LaunchedProcess {
            specs.withLock { $0.append(spec) }
            for case let .pipe(pipe) in [spec.standardOutput, spec.standardError] {
                try? pipe.fileHandleForWriting.close()
            }
            let process = StubProcess()
            spec.onExit?(process)
            return process
        }
    }

    @Test func antigravityOfflineLaunchPassesOfflineEnvironmentAndDeniesSearchWeb() async throws {
        let dir = TestScratch.temporary("audit-ai-04-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let backend = AntigravityBackend(base: dir, signIn: { _, _ in true })
        let platform = CapturingProcessLauncher()
        let launcher = ProcessClaudeSessionLauncher(
            processes: platform,
            executable: { URL(fileURLWithPath: "/u/agy") },
            environment: { backend.environment }
        )
        let session = ClaudeSessionManager(backend: backend, launcher: launcher)
        defer { session.stop() }

        let offlineStream = session.ask("summarize this", in: QuestionConversation(web: .only([])))
        do { for try await _ in offlineStream {} } catch { /* stub process exits immediately */ }
        let offlineSpec = try #require(platform.lastSpec)
        let offlineEnv = try #require(offlineSpec.environment)
        #expect(offlineEnv[AntigravityBackend.sessionVariable] == AntigravityBackend.offlineSessionValue)
        #expect(offlineSpec.arguments.contains(AntigravityBackend.offlineAgentName))

        let onlineStream = session.ask("search news", in: QuestionConversation(web: .open))
        do { for try await _ in onlineStream {} } catch { /* stub process exits immediately */ }
        let onlineSpec = try #require(platform.lastSpec)
        let onlineEnv = try #require(onlineSpec.environment)
        #expect(onlineEnv[AntigravityBackend.sessionVariable] == "antigravity")
        #expect(onlineSpec.arguments.contains(AntigravityBackend.agentName))

        let script = dir.appendingPathComponent("gate.sh")
        try AntigravityBackend.gate.write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)

        #if os(macOS)
        func runGate(env extra: [String: String]) throws -> String {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = [script.path]
            var env = ProcessInfo.processInfo.environment
            for (k, v) in extra { env[k] = v }
            process.environment = env
            let stdin = Pipe(), stdout = Pipe()
            process.standardInput = stdin
            process.standardOutput = stdout
            try process.run()
            try stdin.fileHandleForWriting.write(contentsOf: Data(#"{"toolCall":{"name":"search_web","arguments":{"query":"x"}}}"#.utf8))
            try stdin.fileHandleForWriting.close()
            // swiftlint:disable:next blocking_call
            process.waitUntilExit()
            return String(decoding: stdout.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        #expect(try runGate(env: onlineEnv) == #"{"decision":"allow"}"#)
        #expect(try runGate(env: offlineEnv).contains(#""decision":"deny""#))
        #endif
    }

    @Test func redactionHidesXMLEscapedCustomWordsAndRestoresUnescaped() throws {
        let prompt = Prompt.replyMessageWithLayers(ReplyContext(intent: "ok", message: "Meet AT&T R&D <Alpha> team tomorrow"))
        var redaction = try #require(Redaction(RedactionSettings(enabled: true, customWords: ["AT&T", "R&D", "<Alpha>"])))
        let hidden = redaction.hide(prompt)
        #expect(!hidden.contains("AT&amp;T") && !hidden.contains("AT&T"))
        #expect(!hidden.contains("R&amp;D") && !hidden.contains("R&D"))
        #expect(!hidden.contains("&lt;Alpha&gt;") && !hidden.contains("<Alpha>"))
        let restored = redaction.restore("Sure, I'll meet [ITEM_1] [ITEM_2] [ITEM_3]!")
        #expect(restored == "Sure, I'll meet AT&T R&D <Alpha>!")

        // Appending a Chrome page layer preserves escaped-layer ranges across both parts.
        let page = PageContext(url: "https://example.com/?a=1&b=2", title: "AT&T News", visible: "Update from R&D")
        let withPage = Prompt.replyMessageWithLayers(prompt, page: page)
        var pageRedaction = try #require(Redaction(RedactionSettings(enabled: true, customWords: ["AT&T", "R&D", "<Alpha>"])))
        let hiddenWithPage = pageRedaction.hide(withPage)
        #expect(!hiddenWithPage.contains("AT&amp;T") && !hiddenWithPage.contains("R&amp;D"))
        #expect(pageRedaction.restore("Re: [ITEM_1] & [ITEM_2]") == "Re: AT&T & R&D")
    }

    @Test func redactionPreservesRawHTMLSpellingAndDistinguishesEscapedLayers() throws {
        let settings = RedactionSettings(enabled: true, customWords: ["AT&T"])

        // Raw HTML source: matched spelling AT&amp;T is hidden and restored verbatim as AT&amp;T.
        var raw = try #require(Redaction(settings))
        let hiddenRaw = raw.hide("Edit <p>AT&amp;T</p>")
        #expect(hiddenRaw == "Edit <p>[ITEM_1]</p>")
        #expect(raw.restore("Edited <p>[ITEM_1]</p>") == "Edited <p>AT&amp;T</p>")

        // Unescaped selection wrapper (Prompt.question(_:about:)): also raw input, spelling preserved.
        var selection = try #require(Redaction(settings))
        let hiddenSelection = selection.hide(Prompt.question("Fix HTML", about: "<p>AT&amp;T</p>"))
        #expect(!hiddenSelection.contains("AT&amp;T"))
        #expect(selection.restore("<p>[ITEM_1]</p>") == "<p>AT&amp;T</p>")

        // Mixed raw HTML input + XML-escaped front context layer: raw keeps AT&amp;T, escaped layer restores AT&T.
        let front = FrontContext(app: "Notes", source: .window(title: "Plan", lines: ["Call AT&T today"]))
        let mixedPrompt = Prompt.withFrontContextWithLayers("Keep <p>AT&amp;T</p>", front, limit: 1000)
        var mixed = try #require(Redaction(settings))
        let hiddenMixed = mixed.hide(mixedPrompt)
        #expect(!hiddenMixed.contains("AT&amp;T") && !hiddenMixed.contains("AT&T"))
        #expect(mixed.restore("HTML: [ITEM_1], Note: [ITEM_2]") == "HTML: AT&amp;T, Note: AT&T")

        // XML-escaped screenshot layer also restores unescaped.
        var shot = try #require(Redaction(settings))
        let hiddenShot = shot.hide(Prompt.withScreenshotWithLayers("Summarize", "AT&T memo"))
        #expect(!hiddenShot.contains("AT&amp;T") && !hiddenShot.contains("AT&T"))
        #expect(shot.restore("About [ITEM_1]") == "About AT&T")
    }

    @Test func redactionDoesNotInferXMLLayersFromRawUserInput() async throws {
        let settings = RedactionSettings(enabled: true, customWords: ["AT&T"])
        let rawIntent = "<intent>AT&amp;T</intent>"

        var redaction = try #require(Redaction(settings))
        let hidden = redaction.hide(rawIntent)
        #expect(hidden == "<intent>[ITEM_1]</intent>")
        #expect(redaction.restore("<intent>[ITEM_1]</intent>") == rawIntent)

        // Raw user input shaped like a screenshot layer is also raw text when no escaped layer was constructed.
        let fakeShot = Prompt.screenshotRule + "\n<screenshot_text>\nAT&amp;T\n</screenshot_text>"
        var rawShot = try #require(Redaction(settings))
        let hiddenFakeShot = rawShot.hide(fakeShot)
        #expect(!hiddenFakeShot.contains("AT&amp;T"))
        #expect(rawShot.restore("[ITEM_1]") == "AT&amp;T")

        // End-to-end @improve on literal "<intent>AT&amp;T</intent>": redaction restores AT&amp;T verbatim.
        var cfg = Config.default
        cfg.provider = .apple
        cfg.redaction = settings
        let config = cfg
        let stub = StubAppleModel(answer: ["<intent>[ITEM_1]</intent>"])
        let converter = Converter(loadConfig: { config }, appleModel: stub)
        var improveFinal: ConversionResult = .empty
        for try await update in converter.convert(rawIntent, mode: .improve) where update.isFinal {
            improveFinal = update.result
        }
        #expect(improveFinal.versions.first?.text == rawIntent)
        #expect(!stub.requests.isEmpty)
        #expect(stub.requests.allSatisfy { !$0.prompt.contains("AT&amp;T") && !$0.prompt.contains("AT&T") })

        // End-to-end @reply with prompt-constructed escapedLayers restores AT&T unescaped.
        let replyStub = StubAppleModel(answer: ["Sure, calling [ITEM_1] now.\n---\nWill reach [ITEM_1].\n---\nOn it with [ITEM_1]."])
        let replyConverter = Converter(loadConfig: { config }, appleModel: replyStub)
        let replyPrompt = Prompt.replyMessageWithLayers(ReplyContext(intent: "confirm", message: "Call AT&T"))
        var replyFinal: ConversionResult = .empty
        for try await update in replyConverter.generate(.reply, input: replyPrompt.text,
                                                        escapedLayers: replyPrompt.escapedLayers) where update.isFinal {
            replyFinal = update.result
        }
        #expect(replyFinal.versions.first?.text == "Sure, calling AT&T now.")
        #expect(!replyStub.requests.isEmpty)
        #expect(replyStub.requests.allSatisfy { !$0.prompt.contains("AT&amp;T") && !$0.prompt.contains("AT&T") })
    }

    @Test func mcpSameHostRedirectsBlocksDowngradeAndCrossPortAndNormalizesDefaultPorts() async throws {
        let delegate = SameHostRedirects()
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }

        let httpsURL = try #require(URL(string: "https://mcp.example.com/mcp"))
        let httpsTask = session.dataTask(with: URLRequest(url: httpsURL))
        let httpsResp = try #require(HTTPURLResponse(url: httpsURL, statusCode: 307, httpVersion: "HTTP/1.1", headerFields: nil))

        let downgrade = URLRequest(url: try #require(URL(string: "http://mcp.example.com/mcp")))
        let crossPort = URLRequest(url: try #require(URL(string: "https://mcp.example.com:8443/mcp")))
        let sameOrigin = URLRequest(url: try #require(URL(string: "https://MCP.EXAMPLE.COM/v2/mcp")))
        let explicitHTTPSPort = URLRequest(url: try #require(URL(string: "https://mcp.example.com:443/v2/mcp")))

        #expect(await delegate.urlSession(session, task: httpsTask, willPerformHTTPRedirection: httpsResp, newRequest: downgrade) == nil)
        #expect(await delegate.urlSession(session, task: httpsTask, willPerformHTTPRedirection: httpsResp, newRequest: crossPort) == nil)
        #expect(await delegate.urlSession(session, task: httpsTask, willPerformHTTPRedirection: httpsResp, newRequest: sameOrigin) != nil)
        #expect(await delegate.urlSession(session, task: httpsTask, willPerformHTTPRedirection: httpsResp, newRequest: explicitHTTPSPort) != nil)

        let httpURL = try #require(URL(string: "http://mcp.example.com/mcp"))
        let httpTask = session.dataTask(with: URLRequest(url: httpURL))
        let httpResp = try #require(HTTPURLResponse(url: httpURL, statusCode: 307, httpVersion: "HTTP/1.1", headerFields: nil))
        let explicitHTTPPort = URLRequest(url: try #require(URL(string: "http://mcp.example.com:80/v2/mcp")))
        let wrongHTTPPort = URLRequest(url: try #require(URL(string: "http://mcp.example.com:8080/v2/mcp")))

        #expect(await delegate.urlSession(session, task: httpTask, willPerformHTTPRedirection: httpResp, newRequest: explicitHTTPPort) != nil)
        #expect(await delegate.urlSession(session, task: httpTask, willPerformHTTPRedirection: httpResp, newRequest: wrongHTTPPort) == nil)
    }

    #if canImport(Darwin)
    /// Offline `URLProtocol` stub for `BedrockClient.converseStream` redirect and authentication refusal tests.
    final class BedrockAuditStub: URLProtocol, @unchecked Sendable {
        enum Mode: Sendable {
            case redirect(to: String)
            case authChallenge
            case ok
        }

        final class RecordingSender: NSObject, URLAuthenticationChallengeSender, @unchecked Sendable {
            private let onDecision: @Sendable (Bool) -> Void
            init(onDecision: @escaping @Sendable (Bool) -> Void) { self.onDecision = onDecision }
            func use(_ credential: URLCredential, for challenge: URLAuthenticationChallenge) { onDecision(false) }
            func continueWithoutCredential(for challenge: URLAuthenticationChallenge) { onDecision(false) }
            func cancel(_ challenge: URLAuthenticationChallenge) { onDecision(true) }
            func performDefaultHandling(for challenge: URLAuthenticationChallenge) { onDecision(false) }
        }

        private struct State {
            var modes: [String: Mode] = [:]
            var hits: [String: Int] = [:]
            var authAnswered: [String: Bool] = [:]
        }

        private static let state = Locked(initialState: State())
        /// Retains the `URLAuthenticationChallengeSender` while the challenge is in flight (`URLAuthenticationChallenge`
        /// does not strongly retain its sender).
        private var heldSender: RecordingSender?

        static func serve(_ host: String, mode: Mode) {
            state.withLock {
                $0.modes[host] = mode
                $0.hits[host] = 0
                $0.authAnswered[host] = false
            }
        }

        static func hits(_ host: String) -> Int { state.withLock { $0.hits[host, default: 0] } }
        static func authAnswered(_ host: String) -> Bool { state.withLock { $0.authAnswered[host, default: false] } }

        static func session() -> URLSession {
            let config = URLSessionConfiguration.ephemeral
            config.protocolClasses = [BedrockAuditStub.self]
            return URLSession(configuration: config)
        }

        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            guard let url = request.url, let host = url.host else {
                client?.urlProtocol(self, didFailWithError: URLError(.badURL))
                return
            }
            let mode = Self.state.withLock { state -> Mode? in
                state.hits[host, default: 0] += 1
                return state.modes[host]
            }
            guard let mode else {
                client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
                return
            }
            switch mode {
            case let .redirect(location):
                guard let nextURL = URL(string: location),
                      let response = HTTPURLResponse(url: url, statusCode: 302, httpVersion: "HTTP/1.1",
                                                     headerFields: ["Location": location, "Content-Type": "application/json"])
                else {
                    client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                    return
                }
                var next = request
                next.url = nextURL
                client?.urlProtocol(self, wasRedirectedTo: next, redirectResponse: response)
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(#"{"message":"Moved"}"#.utf8))
                client?.urlProtocolDidFinishLoading(self)
            case .authChallenge:
                let space = URLProtectionSpace(host: host, port: 443, protocol: "https", realm: "bedrock",
                                               authenticationMethod: NSURLAuthenticationMethodHTTPBasic)
                let proto = self
                let sender = RecordingSender { cancelled in
                    if cancelled {
                        proto.client?.urlProtocol(proto, didFailWithError: URLError(.userCancelledAuthentication))
                    } else {
                        Self.state.withLock { $0.authAnswered[host] = true }
                        if let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                                          headerFields: ["Content-Type": "application/vnd.amazon.eventstream"]) {
                            proto.client?.urlProtocol(proto, didReceive: response, cacheStoragePolicy: .notAllowed)
                            proto.client?.urlProtocolDidFinishLoading(proto)
                        }
                    }
                }
                heldSender = sender
                let challenge = URLAuthenticationChallenge(protectionSpace: space, proposedCredential: nil,
                                                           previousFailureCount: 0, failureResponse: nil, error: nil, sender: sender)
                client?.urlProtocol(self, didReceive: challenge)
            case .ok:
                if let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                                  headerFields: ["Content-Type": "application/vnd.amazon.eventstream"]) {
                    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                    client?.urlProtocolDidFinishLoading(self)
                }
            }
        }

        override func stopLoading() { heldSender = nil }
    }

    @Test func bedrockConverseStreamRefusesRedirectsAndAuthChallenges() async throws {
        let fakeCredentials = AWSCredentials(accessKeyId: "AKIAIOSFODNN7EXAMPLE",
                                             secretAccessKey: "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY")
        let body = ConverseRequest(system: [.init("Be brief.")], messages: [.init(role: "user", text: "Hi")],
                                   inferenceConfig: .init(maxTokens: 32, temperature: nil))

        // 1. Redirect is refused: 302 surfaces as BedrockError.http and target host is never contacted.
        let redirectHost = "bedrock-runtime.audit-redir.amazonaws.com"
        let targetHost = "evil-audit-bedrock.test"
        BedrockAuditStub.serve(redirectHost, mode: .redirect(to: "https://\(targetHost)/steal"))
        BedrockAuditStub.serve(targetHost, mode: .ok)

        let redirectSession = BedrockAuditStub.session()
        defer { redirectSession.invalidateAndCancel() }
        let redirectClient = BedrockClient(session: redirectSession)
        var redirectStatus: Int?
        do {
            for try await _ in redirectClient.converseStream(body, modelId: "anthropic.claude", region: "audit-redir",
                                                             credentials: fakeCredentials, timeout: 5) {}
        } catch let BedrockError.http(status, _, _) {
            redirectStatus = status
        }
        #expect(redirectStatus == 302)
        #expect(BedrockAuditStub.hits(redirectHost) == 1)
        #expect(BedrockAuditStub.hits(targetHost) == 0)

        // 2. Non-server-trust authentication challenge is cancelled rather than answered with system credentials.
        let authHost = "bedrock-runtime.audit-auth.amazonaws.com"
        BedrockAuditStub.serve(authHost, mode: .authChallenge)
        let authSession = BedrockAuditStub.session()
        defer { authSession.invalidateAndCancel() }
        let authClient = BedrockClient(session: authSession)
        var authError: Error?
        do {
            for try await _ in authClient.converseStream(body, modelId: "anthropic.claude", region: "audit-auth",
                                                         credentials: fakeCredentials, timeout: 5) {}
        } catch {
            authError = error
        }
        let urlError = try #require(authError as? URLError)
        #expect(urlError.code == .cancelled || urlError.code == .userCancelledAuthentication)
        #expect(!BedrockAuditStub.authAnswered(authHost))
    }
    #endif
}
