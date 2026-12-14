import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// The 0.7.8 audit's freezes (group B) in what the session reads around it: an MCP server's tools listed for Settings
/// (a server that stops reading), and a background `@agent` task's last reply read from its transcript (one that has
/// grown long). The session's own: AuditSessionFreezeTests.
struct AuditSessionFreezeReadsTests {
    let folder = TestScratch.temporary("audit-session-reads-\(UUID().uuidString)")

    // MARK: - H9: MCP discovery

    #if !os(Windows)
    /// H9. Listing a stdio MCP server's tools (Settings → AI) is bounded by its timeout whatever the server does. Here
    /// it gives a page of tools with a `nextCursor` longer than a pipe holds, then stops reading its input: asking for
    /// the next page (that cursor in the request) can't be written. `list` still throws `.timedOut` once its time is up,
    /// and the server is ended, not left running.
    @Test func listingAServerThatStopsReadingTimesOutAndEndsIt() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let pids = folder.appendingPathComponent("pids")
        let page = folder.appendingPathComponent("page")
        let cursor = String(repeating: "c", count: 256 * 1024)
        try Data((#"{"jsonrpc":"2.0","id":2,"result":{"tools":[{"name":"look","annotations":{"readOnlyHint":true}}],"#
                  + #""nextCursor":"\#(cursor)"}}"# + "\n").utf8).write(to: page)
        // `initialize` answered; `notifications/initialized` and the first `tools/list` read; then the page, and nothing
        // read any more.
        let server = try AuditChild.script(in: folder, "server.sh", """
            echo $$ >> '\(pids.path)'
            read -r line
            echo '{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2025-06-18","capabilities":{},"serverInfo":{"name":"stuck","version":"1"}}}'
            read -r line
            read -r line
            cat '\(page.path)'
            exec /bin/sleep 30
            """)
        defer { AuditChild.endAll(listedIn: pids) }
        let mcp = MCPServer(name: "stuck", transport: .stdio(command: "/bin/sh", args: [server.path], env: [:]))
        let outcome = Locked<Result<[MCPTool], Error>?>(initialState: nil)
        Task.detached {
            do {
                let tools = try await MCPToolList.list(mcp, processes: FoundationProcessLauncher(), timeout: .seconds(1))
                outcome.withLock { $0 = .success(tools) }
            } catch {
                outcome.withLock { $0 = .failure(error) }
            }
        }
        let returned = await Timing.eventually(within: 15) { outcome.withLock { $0 } != nil }
        #expect(returned, "list(timeout: 1 s) hasn't returned after 15 s: it waits for a write the server never reads")
        if returned {
            guard case let .failure(error)? = outcome.withLock({ $0 }) else {
                Issue.record("listed tools from a server that never finished its list")
                return
            }
            #expect(error as? MCPToolListError == .timedOut, "\(error)")
        }
        let pid = try #require(AuditChild.pids(in: pids).first, "the server never started")
        #expect(await Timing.eventually(within: 10) { !AuditChild.running(pid) }, "the server is left running")
    }
    #endif

    // MARK: - H32: a background task's transcript

    /// A transcript line with the assistant's `text`.
    func replyLine(_ text: String) -> String {
        #"{"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"\#(text)"}]}}"#
    }

    /// The folder of transcripts and the transcript of session "abc-123" run in /Users/me.
    func transcript() throws -> (root: URL, file: URL) {
        let root = folder.appendingPathComponent("projects")
        let project = root.appendingPathComponent(ClaudeAgents.projectFolder(for: "/Users/me"))
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        return (root, project.appendingPathComponent("abc-123.jsonl"))
    }

    /// H32. A background `@agent` task is done (`AgentMonitor`): its last reply is read from the end of its transcript,
    /// as the menu bar panel reads it (`AgentReplyCache.tailBytes`), never the whole file: transcripts grow to many MB.
    /// Here one of 256 MB (its earlier lines a hole in the file, taking no disk), its last reply at the end: found, for
    /// far less work than reading 256 MB would take.
    @Test func aDoneTasksLastReplyIsReadFromTheEndOfALongTranscript() throws {
        let (root, file) = try transcript()
        defer { try? FileManager.default.removeItem(at: folder) }
        FileManager.default.createFile(atPath: file.path, contents: nil)
        let handle = try FileHandle(forWritingTo: file)
        try handle.truncate(atOffset: 256 << 20)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(("\n" + replyLine("Done: the tests pass.") + "\n").utf8))
        try handle.close()
        let (reply, seconds) = Timing.cpuSeconds { ClaudeAgents.lastReply(sessionId: "abc-123", cwd: "/Users/me", root: root) }
        #expect(reply == "Done: the tests pass.")
        #expect(seconds < 0.1, "reading the last reply of a 256 MB transcript took \(seconds) s of CPU: the whole file was read")
    }

    /// H32. Read from its end, a transcript's last reply doesn't depend on what is far before it: here an early line cut
    /// in the middle of a character (bytes that aren't UTF-8), more than a megabyte before the end. Read whole, the
    /// file isn't UTF-8 and no reply is found.
    @Test func aDoneTasksLastReplyIsFoundWhateverIsFarBeforeIt() throws {
        let (root, file) = try transcript()
        let tool = #"{"type":"user","message":{"role":"user","content":[{"type":"tool_result","content":"ok"}]}}"#
        var data = Data(#"{"type":"user","message":{"content":"caf"#.utf8) + Data([0xC3]) + Data("\"}}\n".utf8)
        data += Data(String(repeating: tool + "\n", count: 12_000).utf8)
        data += Data((replyLine("Fixed it.") + "\n").utf8)
        try data.write(to: file)
        #expect(data.count > 1 << 20)
        #expect(ClaudeAgents.lastReply(sessionId: "abc-123", cwd: "/Users/me", root: root) == "Fixed it.")
    }
}
