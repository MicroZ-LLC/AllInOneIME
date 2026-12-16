import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import AllInOneIMECore

struct AuditStreamReviewAcceptanceTests {
    /// The stub leaves the connection open. Ending the event sequence alone would still leave the
    /// request running if the stop timer kept the body alive.
    private func read(_ provider: Provider, _ body: String) async throws -> [BedrockStreamEvent] {
        let host = AuditStreamEndAcceptanceTests.host("review")
        StreamStub.serve(host, [.respond(200), .send(body)])
        let request = URLRequest(url: try #require(URL(string: "https://\(host)/stream")), timeoutInterval: 60)
        let session = StreamStub.session()
        defer { session.invalidateAndCancel() }
        let reader = Task {
            var events: [BedrockStreamEvent] = []
            for try await event in SSEStream.events(request, provider: provider, session: session) {
                events.append(event)
            }
            return events
        }
        defer { reader.cancel() }
        let result = await AuditDeadline.result(of: reader, within: 6)
        let events = try #require(result, "The answer never ended").get()
        #expect(await Timing.eventually(within: 3) { StreamStub.stopped(host) }, "The request outlived the answer")
        return events
    }

    @Test func doneReleasesTheRequestAfterFinishReason() async throws {
        let stop = #"{"choices":[{"delta":{},"finish_reason":"stop"}]}"#
        let events = try await read(.openai, "data: \(stop)\n\ndata: [DONE]\n\n")
        #expect(events == [.messageStop(reason: "stop")])
    }

    @Test func messageStopReleasesTheRequestAfterStopReason() async throws {
        let delta = #"{"type":"message_delta","delta":{"stop_reason":"end_turn"}}"#
        let events = try await read(.anthropic, "data: \(delta)\n\ndata: {\"type\":\"message_stop\"}\n\n")
        #expect(events == [.messageStop(reason: "end_turn")])
    }

    @Test func aWholeJSONAnswerEndsEvenIfTheConnectionStaysOpen() async throws {
        let answer = #"{"choices":[{"message":{"content":"Hello"},"finish_reason":"stop"}]}"#
        let events = try await read(.openai, answer + "\n")
        #expect(events == [.textDelta("Hello"), .messageStop(reason: "stop")])
    }

    /// The HTTP reader can still have buffered data when the end timer cancels the request.
    @Test func firingTheTimerOnlySuppressesItsCancellation() {
        let problem = ProviderError.stream(provider: .openai, type: "error", message: "Failed")
        #expect(!SSEStream.shouldIgnore(problem, ended: true))
        #expect(!SSEStream.shouldIgnore(URLError(.networkConnectionLost), ended: true))
        #expect(!SSEStream.shouldIgnore(URLError(.cancelled), ended: false))
        #expect(SSEStream.shouldIgnore(URLError(.cancelled), ended: true))
    }

    @Test func toolsListSpanningSeveralDataLinesArrivesWithoutEOF() async throws {
        let host = AuditStreamEndAcceptanceTests.host("multiline")
        let opened = #"{"jsonrpc":"2.0","id":1,"result":{}}"#
        AuditOpenStreamProtocol.serve(host, method: "initialize", .init(steps: [.send("data: \(opened)\n\n")]))
        AuditOpenStreamProtocol.serve(host, method: "notifications/initialized", .init(status: 202, steps: [], finishes: true))
        let other = #"{"jsonrpc":"2.0","id":99,"result":{}}"#
        let first = #"data: {"jsonrpc":"2.0","id":2,"#
        let second = #"data:"result":{"tools":[{"name":"lookup","annotations":{"readOnlyHint":true}}]}}"#
        AuditOpenStreamProtocol.serve(host, method: "tools/list", .init(steps: [
            .send("data: \(other)\r\n\r\nevent: message\r\n\(first)\r\n"),
            .send(": keep-alive\r\n\(second)\r\n\r\n")
        ]))
        let server = MCPServer(name: "docs", transport: .http(url: "https://\(host)/mcp", headers: [:], sse: false))
        let tools = try await MCPToolList.list(server, session: AuditOpenStreamProtocol.session(), timeout: .seconds(5))
        #expect(tools == [MCPTool(name: "lookup", readOnly: true)])
    }
}
