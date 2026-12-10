import AllInOneIMETestSupport
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import AllInOneIMECore

/// Regression tests for AI privacy and security fixes: isolated CLI writing redaction, XML-escaped custom redaction
/// words, Antigravity offline PreToolUse hook, and same-origin MCP redirects.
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

    @Test func antigravityOfflineGateDeniesSearchWeb() throws {
        let dir = TestScratch.temporary("audit-ai-04-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let script = dir.appendingPathComponent("gate.sh")
        try AntigravityBackend.gate.write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)

        let backend = AntigravityBackend(base: dir)
        let onlineEnv = backend.environment(for: .open)
        let offlineEnv = backend.environment(for: .only([]))
        #expect(onlineEnv[AntigravityBackend.sessionVariable] == "antigravity")
        #expect(offlineEnv[AntigravityBackend.sessionVariable] == AntigravityBackend.offlineSessionValue)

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
        let prompt = Prompt.replyMessage(ReplyContext(intent: "ok", message: "Meet AT&T R&D <Alpha> team tomorrow"))
        var redaction = try #require(Redaction(RedactionSettings(enabled: true, customWords: ["AT&T", "R&D", "<Alpha>"])))
        let hidden = redaction.hide(prompt)
        #expect(!hidden.contains("AT&amp;T") && !hidden.contains("AT&T"))
        #expect(!hidden.contains("R&amp;D") && !hidden.contains("R&D"))
        #expect(!hidden.contains("&lt;Alpha&gt;") && !hidden.contains("<Alpha>"))
        let restored = redaction.restore("Sure, I'll meet [ITEM_1] [ITEM_2] [ITEM_3]!")
        #expect(restored == "Sure, I'll meet AT&T R&D <Alpha>!")
    }

    @Test func mcpSameHostRedirectsBlocksDowngradeAndCrossPort() async {
        let delegate = SameHostRedirects()
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let original = URLRequest(url: URL(string: "https://mcp.example.com/mcp")!)
        let task = session.dataTask(with: original)
        let resp = HTTPURLResponse(url: original.url!, statusCode: 307, httpVersion: "HTTP/1.1", headerFields: nil)!

        let downgrade = URLRequest(url: URL(string: "http://mcp.example.com/mcp")!)
        let crossPort = URLRequest(url: URL(string: "https://mcp.example.com:8443/mcp")!)
        let sameOrigin = URLRequest(url: URL(string: "https://MCP.EXAMPLE.COM/v2/mcp")!)

        #expect(await delegate.urlSession(session, task: task, willPerformHTTPRedirection: resp, newRequest: downgrade) == nil)
        #expect(await delegate.urlSession(session, task: task, willPerformHTTPRedirection: resp, newRequest: crossPort) == nil)
        #expect(await delegate.urlSession(session, task: task, willPerformHTTPRedirection: resp, newRequest: sameOrigin) != nil)
    }
}
