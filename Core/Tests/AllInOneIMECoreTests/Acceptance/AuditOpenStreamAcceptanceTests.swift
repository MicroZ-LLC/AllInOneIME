import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import AllInOneIMECore

// The 0.7.8 audit's answers that end while their connection stays open: an AI answer's stream (H23), and an MCP
// server's Streamable HTTP answers (H24). A server, or a proxy on the way, may keep a connection open after its last
// event; the answer is over then, not when the connection closes or the request times out. The stub below sends its
// events and then never finishes; each test waits with a deadline of its own, well inside the request's timeout.

/// Serves scripted answers by host and JSON-RPC method (the request body's `method`; "" for anything else): a status,
/// a content type, extra headers, then its steps, and then the response is left open (or finished, `finishes`).
/// Notes when each host's last step was sent.
final class AuditOpenStreamProtocol: URLProtocol, @unchecked Sendable {
    enum Step: Sendable {
        case send(String)
        case pause(TimeInterval)
    }

    struct Script: Sendable {
        var status = 200
        var contentType = "text/event-stream"
        var headers: [String: String] = [:]
        var steps: [Step]
        var finishes = false
    }

    private static let scripts = Locked(initialState: [String: Script]())
    private static let lastSent = Locked(initialState: [String: Date]())

    static func serve(_ host: String, method: String = "", _ script: Script) {
        scripts.withLock { $0["\(host) \(method)"] = script }
    }

    /// When `host`'s last step went out (the end of its answer), if it has.
    static func lastSent(_ host: String) -> Date? {
        lastSent.withLock { $0[host] }
    }

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuditOpenStreamProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let host = url.host else { return }
        let body = (try? JSONSerialization.jsonObject(with: Self.body(of: request))) as? [String: Any]
        let method = body?["method"] as? String ?? ""
        let script = Self.scripts.withLock { $0["\(host) \(method)"] }
        #if canImport(Darwin)
        let stub = self
        #else
        nonisolated(unsafe) let stub = self  // URLProtocol isn't Sendable off Apple platforms
        #endif
        // On a thread of its own: in a busy run the global queues' threads can all be taken for seconds.
        Thread { stub.play(script, url: url, host: host) }.start()
    }

    private func play(_ script: Script?, url: URL, host: String) {
        guard let script else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
            return
        }
        guard let response = HTTPURLResponse(url: url, statusCode: script.status, httpVersion: "HTTP/1.1",
                                             headerFields: script.headers.merging(["Content-Type": script.contentType]) { $1 })
        else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        for step in script.steps {
            switch step {
            case let .send(text): client?.urlProtocol(self, didLoad: Data(text.utf8))
            case let .pause(seconds): Thread.sleep(forTimeInterval: seconds)
            }
        }
        Self.lastSent.withLock { $0[host] = Date() }
        if script.finishes { client?.urlProtocolDidFinishLoading(self) }
    }

    override func stopLoading() {}

    /// A request's body: Foundation hands it to a protocol as a stream.
    static func body(of request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}

// MARK: - H23: an AI answer's stream ends at the provider's last event

struct AuditStreamEndAcceptanceTests {
    /// What came of a stream read with a deadline: its events, how it ended (nil: it hadn't), and when.
    struct Read {
        var events: [BedrockStreamEvent] = []
        var ended: Result<Void, any Error>?
        var endedAt: Date?
        var text: String { events.reduce(into: "") { text, event in _ = event.apply(to: &text) } }
    }

    /// Answers `provider`'s request from `host` with `events` (each a whole server-sent event), then leaves the
    /// connection open; reads the stream for `deadline` seconds at most (then it is cancelled).
    func readStream(_ provider: Provider, host: String, path: String, _ steps: [AuditOpenStreamProtocol.Step],
              deadline: TimeInterval = 10) async throws -> Read {
        AuditOpenStreamProtocol.serve(host, AuditOpenStreamProtocol.Script(steps: steps))
        // A long timeout, as an answer's request has: the code as it was waits that long once the events are over.
        var request = URLRequest(url: try #require(URL(string: "https://\(host)\(path)")), timeoutInterval: 60)
        request.httpMethod = "POST"
        request.httpBody = Data(#"{"stream":true}"#.utf8)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        let stream = SSEStream.events(request, provider: provider, session: AuditOpenStreamProtocol.session())
        let state = Locked(initialState: Read())
        let reader = Task {
            do {
                for try await event in stream { state.withLock { $0.events.append(event) } }
                state.withLock { $0.ended = .success(()); $0.endedAt = Date() }
            } catch {
                state.withLock { $0.ended = .failure(error); $0.endedAt = Date() }
            }
        }
        let end = Date().addingTimeInterval(deadline)
        while state.withLock({ $0.ended == nil }), Date() < end { try await Task.sleep(nanoseconds: 20_000_000) }
        if state.withLock({ $0.ended == nil }) { reader.cancel() }
        return state.withLock { $0 }
    }

    /// The stream ended normally within `grace` seconds of the stub's last event.
    func expectEnded(_ read: Read, host: String, within grace: TimeInterval, _ provider: Provider) {
        guard let ended = read.ended, let endedAt = read.endedAt else {
            Issue.record("\(provider)'s stream was still open 10 s after its last event, with the connection left open: \(read.events)")
            return
        }
        if case let .failure(error) = ended { Issue.record("\(provider)'s stream ended with an error: \(error)") }
        guard let last = AuditOpenStreamProtocol.lastSent(host) else {
            Issue.record("the stub never finished sending")
            return
        }
        let after = endedAt.timeIntervalSince(last)
        #expect(after < grace, "\(provider)'s stream ended \(String(format: "%.2f", after)) s after its last event")
    }

    static func host(_ name: String) -> String { "audit-sse-\(name)-\(UUID().uuidString.prefix(8).lowercased()).test" }

    @Test(.timeLimit(.minutes(1)))
    func claudeAPIStreamEndsAtMessageStop() async throws {
        let host = Self.host("anthropic")
        let read = try await readStream(.anthropic, host: host, path: "/v1/messages", [
            .send("event: message_start\ndata: {\"type\":\"message_start\",\"message\":{\"id\":\"msg_audit\",\"type\":\"message\",\"role\":\"assistant\",\"content\":[],\"model\":\"claude-test\",\"usage\":{\"input_tokens\":12,\"output_tokens\":1}}}\n\n"),
            .send("event: content_block_start\ndata: {\"type\":\"content_block_start\",\"index\":0,\"content_block\":{\"type\":\"text\",\"text\":\"\"}}\n\n"),
            .send("event: content_block_delta\ndata: {\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"text_delta\",\"text\":\"Hello\"}}\n\n"),
            .send("event: content_block_stop\ndata: {\"type\":\"content_block_stop\",\"index\":0}\n\n"),
            .send("event: message_delta\ndata: {\"type\":\"message_delta\",\"delta\":{\"stop_reason\":\"end_turn\",\"stop_sequence\":null},\"usage\":{\"output_tokens\":5}}\n\n"),
            .send("event: message_stop\ndata: {\"type\":\"message_stop\"}\n\n"),
        ])
        #expect(read.text == "Hello")
        #expect(read.events.contains(.messageStop(reason: "end_turn")), "\(read.events)")
        // At once: message_stop is the Claude API's last event, nothing is waited for after it.
        expectEnded(read, host: host, within: 1.5, .anthropic)
    }

    @Test(.timeLimit(.minutes(1)))
    func geminiStreamEndsAfterTheFinishReason() async throws {
        let host = Self.host("gemini")
        let read = try await readStream(.gemini, host: host, path: "/v1beta/models/gemini-test:streamGenerateContent?alt=sse", [
            .send("data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"Hello\"}],\"role\":\"model\"},\"index\":0}]}\n\n"),
            .send("data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\" there\"}],\"role\":\"model\"},\"finishReason\":\"STOP\",\"index\":0}],\"usageMetadata\":{\"promptTokenCount\":12,\"candidatesTokenCount\":5}}\n\n"),
        ])
        #expect(read.text == "Hello there")
        #expect(read.events.contains(.messageStop(reason: "stop")), "\(read.events)")
        expectEnded(read, host: host, within: 3, .gemini)
    }

    @Test(.timeLimit(.minutes(1)))
    func openAICompatibleStreamEndsAfterTheFinishReasonWithoutDone() async throws {
        let host = Self.host("openai")
        let read = try await readStream(.openai, host: host, path: "/v1/chat/completions", [
            .send("data: {\"id\":\"c1\",\"object\":\"chat.completion.chunk\",\"choices\":[{\"index\":0,\"delta\":{\"role\":\"assistant\",\"content\":\"Hello\"},\"finish_reason\":null}]}\n\n"),
            .send("data: {\"id\":\"c1\",\"object\":\"chat.completion.chunk\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n"),
        ])
        #expect(read.text == "Hello")
        #expect(read.events.contains(.messageStop(reason: "stop")), "\(read.events)")
        expectEnded(read, host: host, within: 3, .openai)
    }

    /// The usage chunk OpenAI-compatible services send right after the finish_reason chunk (`stream_options`) still
    /// counts: the stream doesn't end at the finish_reason before it.
    @Test(.timeLimit(.minutes(1)))
    func openAICompatibleUsageAfterTheFinishReasonIsStillRead() async throws {
        let host = Self.host("openai-usage")
        let read = try await readStream(.openai, host: host, path: "/v1/chat/completions", [
            .send("data: {\"id\":\"c2\",\"object\":\"chat.completion.chunk\",\"choices\":[{\"index\":0,\"delta\":{\"role\":\"assistant\",\"content\":\"Hi\"},\"finish_reason\":null}]}\n\n"),
            .send("data: {\"id\":\"c2\",\"object\":\"chat.completion.chunk\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n"),
            .pause(0.1),
            .send("data: {\"id\":\"c2\",\"object\":\"chat.completion.chunk\",\"choices\":[],\"usage\":{\"prompt_tokens\":12,\"completion_tokens\":5,\"total_tokens\":17}}\n\n"),
        ])
        #expect(read.text == "Hi")
        #expect(read.events.contains(.messageStop(reason: "stop")), "\(read.events)")
        #expect(read.events.contains(.metadata(latencyMs: nil, inputTokens: 12, outputTokens: 5)), "\(read.events)")
        expectEnded(read, host: host, within: 3, .openai)
    }

    @Test(.timeLimit(.minutes(1)))
    func hostedServiceStreamEndsAfterItsStop() async throws {
        let host = Self.host("hosted")
        let read = try await readStream(.hosted, host: host, path: "/chat", [
            .send("data: {\"text\":\"Hello\"}\n\n"),
            .send("data: {\"stop\":\"end_turn\"}\n\n"),
        ])
        #expect(read.text == "Hello")
        #expect(read.events.contains(.messageStop(reason: "end_turn")), "\(read.events)")
        expectEnded(read, host: host, within: 3, .hosted)
    }
}

// MARK: - H24: an MCP server's tool list over Streamable HTTP, its answers sent as event streams left open

struct AuditMCPStreamableHTTPAcceptanceTests {
    @Test(.timeLimit(.minutes(1)))
    func toolsListedOverEventStreamsLeftOpenArriveAtOnce() async throws {
        let host = "audit-mcp-\(UUID().uuidString.prefix(8).lowercased()).test"
        let initialized = #"{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2025-06-18","capabilities":{"tools":{}},"serverInfo":{"name":"audit-docs","version":"1.0.0"}}}"#
        let tools = #"{"jsonrpc":"2.0","id":2,"result":{"tools":[{"name":"search_docs","description":"Search","inputSchema":{"type":"object"},"annotations":{"readOnlyHint":true}},{"name":"write_doc","description":"Write","inputSchema":{"type":"object"}}]}}"#
        AuditOpenStreamProtocol.serve(host, method: "initialize", .init(headers: ["Mcp-Session-Id": "audit-session-1"],
                                                                        steps: [.send("event: message\ndata: \(initialized)\n\n")]))
        AuditOpenStreamProtocol.serve(host, method: "notifications/initialized",
                                      .init(status: 202, contentType: "application/json", steps: [], finishes: true))
        AuditOpenStreamProtocol.serve(host, method: "tools/list", .init(steps: [.send("event: message\ndata: \(tools)\n\n")]))
        let server = MCPServer(name: "docs", transport: .http(url: "https://\(host)/mcp", headers: [:], sse: false))

        let started = Date()
        let listing = Task {
            try await MCPToolList.list(server, session: AuditOpenStreamProtocol.session(), timeout: .seconds(10))
        }
        // The code as it was reads each answer to its end, which never comes: MCPToolListError.timedOut at 10 s.
        let result = await AuditDeadline.result(of: listing, within: 15)
        let waited = Date().timeIntervalSince(started)
        switch result {
        case nil:
            listing.cancel()
            Issue.record("the tool list was still waiting 15 s later, past its own 10 s timeout")
        case let .failure(error):
            Issue.record("the tool list failed after \(String(format: "%.1f", waited)) s: \(error)")
        case let .success(listed):
            #expect(listed == [MCPTool(name: "search_docs", readOnly: true), MCPTool(name: "write_doc", readOnly: false)])
            #expect(waited < 3, "the tools came \(String(format: "%.1f", waited)) s after the list was asked for")
        }
    }
}
