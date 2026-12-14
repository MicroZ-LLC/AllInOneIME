import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// What the review of the 0.7.8 audit's session fixes (group B) found still wrong, each reproduced as the user meets it:
/// a start that goes on with what it read before a stop, a slow provider settings file read under the session's lock,
/// a stalled Claude Code answer kept alive by lines of no use, a write to an ended process's input never let go, replies
/// to an agent that never reads them piling up, the MCP config read for a process that can't have its servers. Every
/// wait is bounded (AuditSessionFreezeTests' helpers); the programs started are killed by the end of each test.
struct AuditSessionReviewTests {
    let folder = TestScratch.temporary("audit-session-review-\(UUID().uuidString)")
    /// The programs' process IDs, one a line (each test's own programs write theirs).
    var pids: URL { folder.appendingPathComponent("pids") }

    static let docs = MCPServer(name: "docs", transport: .stdio(command: "/bin/echo", args: [], env: [:]))
    /// One MCP server checked, with one read-only tool.
    static let server = SessionMCP([.init(server: docs, tools: ["search"])])

    /// What the stream gives, and how it ended.
    func collect<T: Sendable>(_ stream: AsyncThrowingStream<T, Error>) async -> (answers: [T], error: Error?) {
        var answers: [T] = []
        do {
            for try await answer in stream { answers.append(answer) }
            return (answers, nil)
        } catch {
            return (answers, error)
        }
    }

    // MARK: - A: a stop while a start reads what it needs

    /// A. A start of the session's process reads what it needs (here the MCP servers checked) with the lock let go, then
    /// starts the process under it. The user unchecks an MCP server in Settings while such a read is under way (Settings
    /// stops the session), then asks a question: its process is started with what is read after the stop (no server),
    /// never with what the start before the stop read (the server). No process is ever started with the server.
    @Test func aQuestionAfterAStopIsStartedWithWhatIsReadAfterTheStop() async throws {
        let fake = FakeClaude()
        let (before, after) = (AuditHold(), AuditHold())
        let reads = Locked(initialState: 0)
        let session = ClaudeSessionManager(launcher: fake, store: ClaudeSessionStore(directory: folder), answerClock: ManualClock(),
                                           userSettings: { nil }, mcp: {
            let read = reads.withLock { reads -> Int in
                reads += 1
                return reads
            }
            // The first read, the server still checked; every later one, after it was unchecked.
            if read == 1 {
                before.pass(if: true)
                return Self.server
            }
            after.pass(if: true)
            return .none
        })
        let stream = Locked<AsyncThrowingStream<String, Error>?>(initialState: nil)
        defer {
            before.open()
            after.open()
            Thread.detachNewThread { session.stop() }
        }
        let warming = AuditCall { session.prewarm() }
        try #require(await Timing.eventually(within: 10) { before.entered }, "the prewarm's start never read the MCP servers")
        let stop = AuditCall { session.stop() }
        try #require(await stop.returned(within: 5), "stop() waits for the prewarm's start")
        let asking = AuditCall { stream.withLock { $0 = session.ask("q", in: nil) } }
        try #require(await Timing.eventually(within: 10) { after.entered }, "the question's start never read the MCP servers")
        before.open()
        try await Task.sleep(for: .milliseconds(500))
        after.open()
        #expect(await warming.returned(within: 10), "the prewarm never returned")
        #expect(await asking.returned(within: 10), "the question was never asked")
        let asked = await Timing.eventually(within: 10) { fake.processes.contains { $0.messages == ["q"] } }
        #expect(asked, "no process was started for the question")
        let withServer = fake.processes.filter { $0.arguments.contains("--mcp-config") }
        #expect(withServer.isEmpty,
                "\(withServer.count) process(es) started with the MCP server read before stop(); the question's has it: \(withServer.contains { $0.messages == ["q"] })")
    }

    // MARK: - B: the provider settings file

    #if os(macOS)
    /// B. Claude Code's session copies the user's provider settings from their settings.json into its folder before a
    /// start (`ClaudeSessionStore.writeProviderSettings(from:)`: `Data(contentsOf:)` of the address `userSettings`
    /// gives). That read slow (a home folder on a network volume, a file being synced): Settings reading whether the
    /// agent can answer (`availability`, on the main thread) and stopping the session return at once, not once it is
    /// read. Once it is, the prewarm returns, and the process stopped while it started isn't left running. The read
    /// that waits: the settings served from this Mac (127.0.0.1) only when the test says (`AuditSlowServer`); a FIFO
    /// can't stand in, `Data(contentsOf:)` refuses one at once (Cocoa error 257), and no regular file waits.
    @Test func settingsAndStopDontWaitForASlowProviderSettingsRead() async throws {
        let server = try AuditSlowServer(#"{"env":{"AWS_REGION":"us-west-2"}}"#)
        defer { server.answer() }
        let platform = AuditQuietPlatform()
        let program = URL(fileURLWithPath: "/opt/agents/claude")  // never run: the platform runs nothing
        let launcher = ProcessClaudeSessionLauncher(processes: platform, executable: { program }, environment: { [:] })
        let session = ClaudeSessionManager(launcher: launcher, store: ClaudeSessionStore(directory: folder),
                                           answerClock: ManualClock(), userSettings: { server.url })
        defer { Thread.detachNewThread { session.stop() } }
        let warming = AuditCall { session.prewarm() }
        try #require(await Timing.eventually(within: 10) { server.asked }, "the process's start never read the provider settings")
        let reading = AuditCall { _ = session.availability }
        #expect(await reading.returned(within: 3), "reading availability waits for the provider settings to be read")
        let stop = AuditCall { session.stop() }
        #expect(await stop.returned(within: 3), "stop() waits for the provider settings to be read")
        server.answer()
        #expect(await warming.returned(within: 10), "the prewarm never returned")
        #expect(await Timing.eventually(within: 10) { !session.isRunning && platform.allEnded },
                "the process stopped while it started is left running")
    }
    #endif

    // MARK: - C: Claude Code's lines of no use

    /// C. Claude Code's answer started (some of it shown), then stuck: it goes on writing lines, but none is stream-json
    /// (a log line, a JSON line without a `type`): `ClaudeStreamDriver` makes nothing of them. They don't keep it
    /// "answering": once `answerIdleTimeout` has passed since its last line about the turn, the question fails with
    /// `.noResponse` (the provider answers) and the process ends. (H8 is the same for an ACP agent.)
    @Test func aClaudeCodeAnswerWhoseAgentWritesOnlyLinesThatArentStreamJSONTimesOut() async throws {
        let agent = AuditFakeAgent()
        let clock = ManualClock()
        let session = ClaudeSessionManager(launcher: agent, store: ClaudeSessionStore(directory: folder), answerClock: clock,
                                           userSettings: { nil })
        defer { session.stop() }
        let got = Locked<(answers: [String], error: Error?)?>(initialState: nil)
        let stream = session.ask("one", in: nil)
        let reading = Task { [self] in
            let answer = await collect(stream)
            got.withLock { $0 = answer }
        }
        defer { reading.cancel() }
        let process = try #require(agent.last, "no process was started for the question")
        process.write(#"{"type":"system","subtype":"init","session_id":"x"}"#)
        process.write(#"{"type":"stream_event","parent_tool_use_id":null,"event":{"type":"message_start"}}"#)
        process.write(#"{"type":"stream_event","parent_tool_use_id":null,"event":{"type":"content_block_delta","index":0,"#
                      + #""delta":{"type":"text_delta","text":"Half"}}}"#)
        // Stuck: for 400 s (the idle time is 180 s) only lines that aren't stream-json, one of each kind every 50 s.
        for _ in 0..<8 where got.withLock({ $0 }) == nil {
            _ = await clock.sleepers(1, within: 5)
            clock.advance(by: .seconds(50))
            process.write("claude: waiting for the model")
            process.write(#"{"level":"info","msg":"waiting"}"#)
        }
        let ended = await Timing.eventually(within: 10) { got.withLock { $0 } != nil }
        #expect(ended, "still answering 400 s after its last stream-json line (the idle time is \(ClaudeSessionManager.answerIdleTimeout))")
        let answer = got.withLock { $0 }
        #expect(answer?.answers == ["Half"] && answer?.error as? ClaudeSessionError == .noResponse, "\(String(describing: answer))")
        #expect(process.terminated, "the stuck process wasn't ended")
    }

    // MARK: - D: a write to an ended process's input

    #if os(macOS)
    /// D. A session's process started something that left its process group (which the kill doesn't reach) and holds the
    /// process's standard input open without reading it; the process itself doesn't read it either. A line longer than
    /// the pipe holds is being written to it (the write waits) when the process is ended (stopped, or killed): its end is
    /// told, and our end of its standard input is let go (its descriptor closed, the write given up), not kept for as
    /// long as that child runs.
    @Test(arguments: [AuditEnding.terminate, .kill])
    func anEndedProcessesInputIsLetGoThoughAChildOutsideItsGroupBlocksAWriteToIt(_ ending: AuditEnding) async throws {
        let children = folder.appendingPathComponent("children")
        let program = try AuditChild.script(in: folder, "claude", """
            set -m
            /bin/sleep 120 &
            echo $! >> '\(children.path)'
            echo $$ >> '\(pids.path)'
            exec /bin/sleep 120
            """)
        defer {
            AuditChild.endAll(listedIn: children)
            AuditChild.endAll(listedIn: pids)
        }
        let launcher = ProcessClaudeSessionLauncher(processes: FoundationProcessLauncher(), executable: { program },
                                                    environment: { AuditChild.environment })
        let told = Locked<Int32?>(initialState: nil)
        let process = try launcher.start([], in: folder, output: { _ in },
                                         exited: { status, _ in told.withLock { $0 = status } })
        let child = try #require(await AuditChild.firstPID(in: children), "the child never started")
        let pid = try #require(await AuditChild.firstPID(in: pids), "the program never started")
        try #require(getpgid(child) != getpgid(pid), "the child didn't leave the program's process group")
        // Our end of its standard input, which the child holds too.
        let ours = try #require(AuditPipes.peers(of: child, descriptors: [0]), "the child's standard input isn't a pipe")
        try #require(!AuditPipes.held(ours).isEmpty, "this process doesn't hold the write end of the child's standard input")
        try process.send(Data(repeating: UInt8(ascii: "a"), count: 1 << 20) + Data([0x0A]))
        // The write fills the pipe at once and waits there: nothing reads it.
        try await Task.sleep(for: .seconds(1))
        if ending == .kill { process.kill() } else { process.terminate() }
        #expect(await Timing.eventually(within: 15) { told.withLock { $0 } != nil }, "its end was never told")
        #expect(AuditChild.running(child), "the child outside the group was ended with the program")
        #expect(await Timing.eventually(within: 10) { AuditPipes.held(ours).isEmpty },
                "its standard input is still held open here after it ended: the write to it waits for the child, the close behind it")
        #expect(AuditChild.running(child), "the child ended: it wasn't the input let go that ended the wait")
    }
    #endif

    // MARK: - E: replies to an agent that never reads them

    #if !os(Windows)
    /// E. Claude Code's process never reads its standard input and asks permission for a tool over and over, fast; each
    /// request is answered (denied) on its input, which it never reads. The replies don't pile up without bound: once its
    /// input holds as much as the pipe does and a bounded number more wait (a few hundred), it is given up and the
    /// process ended: it no longer runs and the question ends with an error. (100,000 requests, far more than any such
    /// bound, then it sleeps: an endless loop would only grow this test's memory today.)
    @Test func anAgentThatNeverReadsTheRepliesToItsRequestsIsEnded() async throws {
        let program = try AuditChild.script(in: folder, "claude", """
            echo $$ >> '\(pids.path)'
            echo '{"type":"system","subtype":"init","session_id":"x"}'
            i=0
            while [ $i -lt 100000 ]; do
                i=$((i + 1))
                echo '{"type":"control_request","request_id":"r'$i'","request":{"subtype":"can_use_tool","tool_name":"Bash","input":{}}}'
            done
            exec /bin/sleep 120
            """)
        let launcher = ProcessClaudeSessionLauncher(processes: FoundationProcessLauncher(), executable: { program },
                                                    environment: { AuditChild.environment })
        let session = ClaudeSessionManager(launcher: launcher, store: ClaudeSessionStore(directory: folder.appendingPathComponent("session")),
                                           answerClock: ManualClock(), userSettings: { nil })
        let got = Locked<(answers: [String], error: Error?)?>(initialState: nil)
        let stream = session.ask("one", in: nil)
        let reading = Task { [self] in
            let answer = await collect(stream)
            got.withLock { $0 = answer }
        }
        defer {
            AuditChild.endAll(listedIn: pids)
            reading.cancel()
            Thread.detachNewThread { session.stop() }
        }
        let pid = try #require(await AuditChild.firstPID(in: pids), "the session's process never started")
        #expect(await Timing.eventually(within: 10) { !AuditChild.running(pid) },
                "the process that never reads the replies to its requests still runs: they pile up unread")
        #expect(await Timing.eventually(within: 5) { got.withLock { $0 } != nil }, "the question never ended")
        #expect(got.withLock { $0 }.map { $0.error != nil } ?? true, "the question ended as answered: \(String(describing: got.withLock { $0 }))")
    }
    #endif

    // MARK: - F: the MCP config of a process with restricted web

    /// F. MCP servers are given only to a process whose web tools are open; reading the agent's MCP config (on the Mac a
    /// read of its config files) for one whose web is restricted to some addresses, or off, is wasted: it isn't read.
    @Test(arguments: AuditClosedWeb.allCases)
    func aProcessWhoseWebIsntOpenDoesntReadTheMCPConfig(_ closed: AuditClosedWeb) async throws {
        let fake = FakeClaude()
        let reads = Locked(initialState: 0)
        let session = ClaudeSessionManager(launcher: fake, store: ClaudeSessionStore(directory: folder), answerClock: ManualClock(),
                                           userSettings: { nil }, mcp: {
            reads.withLock { $0 += 1 }
            return Self.server
        })
        defer { session.stop() }
        let stream = session.ask("q", in: QuestionConversation(web: closed.web))
        try #require(await Timing.eventually(within: 10) { fake.last != nil }, "no process was started for the question")
        #expect(fake.last?.arguments.contains("--mcp-config") == false)
        #expect(reads.withLock { $0 } == 0, "the MCP config was read \(reads.withLock { $0 }) time(s) for a process whose web is \(closed)")
        withExtendedLifetime(stream) {}
    }
}

// MARK: - Helpers

/// A question's web tools when they aren't open (`AuditSessionReviewTests.aProcessWhoseWebIsntOpenDoesntReadTheMCPConfig`).
enum AuditClosedWeb: String, CaseIterable, Sendable, CustomTestStringConvertible {
    /// Kept to the address the user typed.
    case restricted
    /// No web at all (a writing task's, text the user didn't type with no address typed).
    case offline

    var web: SessionWeb {
        self == .restricted ? .only(SessionWeb.addresses(in: "https://example.com/page")) : .only([])
    }

    var testDescription: String { rawValue }
}

#if os(macOS)
/// An address on this Mac (127.0.0.1, nothing leaves it) whose content comes only when the test says (`answer`): what
/// reads it (`Data(contentsOf:)`) waits until then, 15 s at most, so that nothing waits for ever. One request.
final class AuditSlowServer: @unchecked Sendable {
    let url: URL
    private let listener: Int32
    private let state = Locked(initialState: (asked: false, answer: false))

    /// It was asked for its content (and waits to give it).
    var asked: Bool { state.withLock { $0.asked } }

    init(_ content: String) throws {
        let listener = socket(AF_INET, SOCK_STREAM, 0)
        guard listener >= 0 else { throw POSIXError(.EMFILE) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let listening = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(listener, $0, length) == 0 && getsockname(listener, $0, &length) == 0
            }
        } && listen(listener, 1) == 0
        guard listening, let url = URL(string: "http://127.0.0.1:\(UInt16(bigEndian: address.sin_port))/settings.json") else {
            Darwin.close(listener)
            throw POSIXError(.EADDRNOTAVAIL)
        }
        (self.listener, self.url) = (listener, url)
        Thread.detachNewThread { [self] in serve(content) }
    }

    /// Its content given now (or as soon as it is asked for).
    func answer() { state.withLock { $0.answer = true } }

    /// The one request: read, then answered once `answer` says (15 s at most); waited for 15 s at most.
    private func serve(_ content: String) {
        defer { Darwin.close(listener) }
        var waiting = pollfd(fd: listener, events: Int16(POLLIN), revents: 0)
        guard poll(&waiting, 1, 15_000) > 0 else { return }
        let connection = accept(listener, nil, nil)
        guard connection >= 0 else { return }
        defer { Darwin.close(connection) }
        var request = [UInt8](repeating: 0, count: 8192)
        _ = read(connection, &request, request.count)
        state.withLock { $0.asked = true }
        let deadline = Date().addingTimeInterval(15)
        while !state.withLock({ $0.answer }), Date() < deadline { Thread.sleep(forTimeInterval: 0.005) }
        let response = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: \(content.utf8.count)\r\n"
            + "Connection: close\r\n\r\n" + content
        _ = Array(response.utf8).withUnsafeBytes { write(connection, $0.baseAddress, $0.count) }
    }
}
#endif
