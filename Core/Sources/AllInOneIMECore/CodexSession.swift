import Foundation

/// A question session on Codex, over its app server (`codex app-server`: JSON-RPC on stdin/stdout, a message per line,
/// without a "jsonrpc" field). What is sent: `initialize` and `initialized`, then `config/read` (the MCP servers the
/// user's config has); `thread/resume` with the thread kept (the agent's id of the session,
/// `ClaudeSessionStore.agentSessionID`), else, or when that fails, `thread/start` in the session's folder, read-only,
/// never asking for approval, with the instructions and those MCP servers turned off, then `thread/name/set` to
/// "AllInOneIME" (`SessionAgent.sessionName`); one `turn/start` per question, `turn/interrupt` to stop one. What the
/// server asks (an approval for a command, a file change, a patch; anything else) is refused.
///
/// Like Claude Code's and Kiro CLI's sessions, it may read the web and nothing else: no shell, no files, no MCP servers,
/// no other agents (`lockdown`, `environment`). Codex 0.163 (checked with `codex app-server generate-json-schema`, its
/// source at rust-v0.163.0, and by running it against a local model server that records the tools it is offered):
/// - `CODEX_EXEC_SERVER_URL=none` (`environment`) leaves out the environment commands and files are reached through:
///   no shell (`exec_command`), no `apply_patch`, no `view_image`, and an MCP server of the user's that runs on this Mac
///   (stdio) can't start. Its tools are what is left: web search (`web.run`, which also opens pages), a clock, and
///   `exec`, a JavaScript sandbox with no files and no network that calls those tools.
/// - The folder's AGENTS.md isn't read without that environment: its text goes as the thread's `developerInstructions`
///   (read from the folder, so an edited one counts for the next new thread; Codex keeps a thread's own). Codex in
///   Terminal (the hand-off) has the environment, and reads the file.
/// - An MCP server it reaches over the network (`url`) still starts: each one `config/read` lists is turned off in the
///   thread's `config` (`enabled` false, given with its `url` or `command`, without which Codex rejects the config).
///   When `config/read` fails, which ones isn't known: the session isn't asked (`ClaudeSessionError.notWebOnly`).
/// - The thread's name is its title in Codex's own list; `codex resume AllInOneIME` opens it by that name. A follow-up
///   (the hand-off's) goes after "--": `codex resume <thread> -- <follow-up>`.
/// - Compacting the thread's context before it answers (`thread/compacted`, a `contextCompaction` item) isn't waited
///   for (`ClaudeSessionError.compacting`).
/// - The answer comes as `item/agentMessage/delta` notifications (`delta`, per `itemId`: a new item after a tool starts
///   the answer again); the turn ends with `turn/completed`, its `turn.status` "completed", "interrupted" or "failed"
///   (`turn.error`: `message`, `codexErrorInfo`). `turn/start`'s response has the turn's id, which `turn/interrupt` takes.
/// - Signed in or not: `account/read` (`account`: an API key, a ChatGPT login or Amazon Bedrock; null when signed out,
///   unless `requiresOpenaiAuth` is false: a provider of the user's own). The server exits when its input closes, before
///   it answers: the check writes its requests and is ended once the answer is read.
public struct CodexBackend: SessionBackend {
    /// The data folder, the session's parent (tests: their own).
    public var base: URL?

    public init(base: URL? = nil) {
        self.base = base
    }

    public var agent: SessionAgent { .codex }
    public var directory: URL { (base ?? CorePaths.dataDir).appendingPathComponent("codex-session", isDirectory: true) }
    public var files: [SessionFile] { [SessionFile(path: "AGENTS.md", content: ClaudeSession.instructions)] }
    public var usesProviderSettings: Bool { false }
    public var retryTogglesResume: Bool { false }

    /// The settings the session's server runs with over the user's config.toml (`-c`, which leaves a key this Codex
    /// doesn't know aside, where `--disable` would stop it): no shell or `view_image` (left out with the environment
    /// already, `environment`), no ChatGPT apps (Gmail, Notion …), plugins or offers to install them, no other agents
    /// (`agents.enabled` false: also the ones a model starts on its own), no goals, image generation or memories, no
    /// asking the user (`request_user_input`, which the input method refuses), no skills listed (they need the shell),
    /// no sandbox text telling the model it may read files; web search live, so that it opens pages as they are now, as
    /// the other sessions' web tools do.
    public static let lockdown = [
        "features.shell_tool=false", "features.view_image=false", "features.apps=false", "features.plugins=false",
        "features.tool_suggest=false", "features.multi_agent=false", "features.multi_agent_v2=false", "agents.enabled=false",
        "features.goals=false", "features.image_generation=false", "features.memories=false",
        "tools.experimental_request_user_input.enabled=false", "skills.include_instructions=false",
        "include_permissions_instructions=false", "web_search=\"live\"",
    ]

    /// Web search off (`web_search` "disabled"), for a conversation kept to some addresses (`SessionWeb`): Codex's web
    /// tool can't be kept to them.
    public static let noWeb = "web_search=\"disabled\""

    public func arguments(sessionID: String, resume: Bool, settings: URL?, web: SessionWeb) -> [String] {
        let settings = web == .open ? Self.lockdown : Self.lockdown.map { $0.hasPrefix("web_search=") ? Self.noWeb : $0 }
        return ["app-server"] + settings.flatMap { ["-c", $0] }
    }

    /// No environment for commands and files (`CODEX_EXEC_SERVER_URL=none`: the session's server only; Terminal's
    /// Codex has its own).
    public var environment: [String: String] { ["CODEX_EXEC_SERVER_URL": "none"] }

    public func driver(sessionID: String, agentSessionID: String?, resume: Bool, directory: URL, web: SessionWeb) -> any SessionDriver {
        driver(sessionID: sessionID, agentSessionID: agentSessionID, resume: resume, directory: directory, web: web, mcp: .none)
    }

    /// The servers checked turned on in the thread's config, with their read-only tools only (`SessionMCP.codexServers`).
    public func driver(sessionID: String, agentSessionID: String?, resume: Bool, directory: URL, web: SessionWeb,
                       mcp: SessionMCP) -> any SessionDriver {
        let written = try? String(contentsOf: directory.appendingPathComponent("AGENTS.md"), encoding: .utf8)
        let instructions = written.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        return CodexDriver(directory: directory, threadID: agentSessionID, instructions: instructions ?? ClaudeSession.instructions,
                           mcp: web == .open ? mcp : .none)
    }

    public func availabilityArguments(settings: URL?) -> [String] { ["app-server"] }

    /// The id of `account/read` in the sign-in check.
    static let accountRequest = 2

    public var availabilityInput: [Data] {
        [CodexDriver.line(["id": 1, "method": "initialize", "params": CodexDriver.initializeParams]),
         CodexDriver.line(["method": "initialized"]),
         CodexDriver.line(["id": Self.accountRequest, "method": "account/read", "params": [:] as [String: Any]])]
    }

    public func signedIn(line: Data) -> Bool? {
        guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              object["method"] == nil, object["id"] as? Int == Self.accountRequest else { return nil }
        guard let result = object["result"] as? [String: Any] else { return false }
        return result["account"] is [String: Any] || result["requiresOpenaiAuth"] as? Bool == false
    }

    public func signedIn(status: Int32, output: Data) -> Bool? { nil }

    public func terminalArguments(program: String, sessionID: String, agentSessionID: String?, resume: Bool,
                                  followUp: Bool) -> [String] {
        [program] + (agentSessionID.map { ["resume", $0] } ?? []) + (followUp ? ["--"] : [])
    }
}

/// One `codex app-server` process: the handshake, the thread, then a turn per question, as `CodexBackend` says.
final class CodexDriver: SessionDriver {
    private enum Request {
        case initialize, config, resume, start, name, turn, interrupt
    }

    private let directory: URL
    /// The session's instructions (its AGENTS.md), the thread's developer instructions.
    private let instructions: String
    /// The thread's config over the user's: their MCP servers turned off (`config/read`'s answer).
    private var config: [String: Any] = [:]
    /// The thread: the one to resume, then the one open.
    private var threadID: String?
    /// The thread is open: turns go.
    private var ready = false
    private var serial = 0
    private var requests: [Int: Request] = [:]
    /// A message waiting for the thread to open, and whether it was stopped meanwhile.
    private var queued: String?
    private var queuedImages: [PromptImage] = []
    private var queuedCancelled = false
    /// The turn being answered: started (its id, once `turn/start` answered), stopped before it had one.
    private var turnStarted = false
    private var turnID: String?
    private var interruptPending = false
    /// The agent message the answer's text comes from now.
    private var messageItem: String?
    /// The thread's tokens before the turn (its `total` less its first update's `last`), from the turn's first update.
    private var tokensBefore: Int?

    /// The MCP servers the thread gets (`SessionMCP`); every other one of the user's is off.
    private let mcp: SessionMCP

    init(directory: URL, threadID: String?, instructions: String = ClaudeSession.instructions, mcp: SessionMCP = .none) {
        self.directory = directory
        self.threadID = threadID
        self.instructions = instructions
        self.mcp = mcp
    }

    static var initializeParams: [String: Any] { ["clientInfo": ["name": "allinoneime", "title": "AllInOneIME", "version": "1"]] }

    /// What every thread is opened with: the session's folder, read-only, nothing asked, the instructions, the user's
    /// MCP servers off.
    private var threadParams: [String: Any] {
        var params: [String: Any] = ["cwd": directory.path, "sandbox": "read-only", "approvalPolicy": "never",
                                     "developerInstructions": instructions]
        if !config.isEmpty { params["config"] = config }
        return params
    }

    /// The thread's config that turns off each MCP server of `config/read`'s `config` (`mcp_servers`, by name): `enabled`
    /// false with the server's `url` or `command` (Codex rejects one without either). Empty when there are none.
    /// `mcp`: the servers kept on, each with only its read-only tools (`enabled_tools`).
    static func mcpServersOff(_ config: [String: Any]?, keeping mcp: SessionMCP = .none) -> [String: Any] {
        let servers = mcp.codexServers(config?["mcp_servers"] as? [String: Any] ?? [:])
        return servers.isEmpty ? [:] : ["mcp_servers": servers]
    }

    func opening() -> [Data] {
        [request(.initialize, "initialize", Self.initializeParams)]
    }

    func message(_ text: String, images: [PromptImage]) -> [Data] {
        guard ready else {
            (queued, queuedImages, queuedCancelled) = (text, images, false)
            return []
        }
        return [turn(text, images: images)]
    }

    func newConversation() -> [Data]? {
        guard ready, !turnStarted, queued == nil else { return nil }
        (ready, threadID, messageItem) = (false, nil, nil)
        return [startThread()]
    }

    func interrupt() -> [Data] {
        if turnStarted {
            guard let turnID, let threadID else {
                interruptPending = true
                return []
            }
            return [request(.interrupt, "turn/interrupt", ["threadId": threadID, "turnId": turnID])]
        }
        if queued != nil { queuedCancelled = true }
        return []
    }

    func received(_ line: Data) -> (events: [ClaudeSession.Event], replies: [Data]) {
        guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { return ([], []) }
        let method = object["method"] as? String
        if let method, let id = object["id"] {
            return ([.permissionRequest(id: "\(id)")], [Self.line(["id": id].merging(Self.refusal(method)) { $1 })])
        }
        if let method {
            return (notification(method, object["params"] as? [String: Any] ?? [:]), [])
        }
        guard let id = object["id"] as? Int, let request = requests.removeValue(forKey: id) else { return ([], []) }
        return response(request, result: object["result"] as? [String: Any], error: object["error"] as? [String: Any])
    }

    /// The answer to what the server asks: an approval declined (a command, a file change, a patch); anything else, no
    /// such method.
    static func refusal(_ method: String) -> [String: Any] {
        switch method {
        case "item/commandExecution/requestApproval", "item/fileChange/requestApproval":
            return ["result": ["decision": "decline"]]
        case "execCommandApproval", "applyPatchApproval":
            return ["result": ["decision": "denied"]]
        case "mcpServer/elicitation/request":
            return ["result": ["action": "decline"]]
        default:
            return ["error": ["code": -32601, "message": "Not supported by the input method"]]
        }
    }

    private func notification(_ method: String, _ params: [String: Any]) -> [ClaudeSession.Event] {
        guard turnStarted, params["threadId"] as? String == threadID else { return [] }
        switch method {
        case "item/agentMessage/delta":
            guard let delta = params["delta"] as? String else { return [] }
            let item = params["itemId"] as? String
            defer { messageItem = item }
            // Another message of the turn (after a tool): the answer starts again.
            return (messageItem != nil && item != messageItem ? [.messageStarted] : []) + [.text(delta)]
        case "item/started":
            let type = (params["item"] as? [String: Any])?["type"] as? String
            if type == "contextCompaction" { return [.compacting] }
            return type == "userMessage" ? [] : [.working]
        case "thread/compacted":
            return [.compacting]
        case "thread/tokenUsage/updated":
            // The thread's total so far, less what it had before the turn: the turn's.
            let usage = params["tokenUsage"] as? [String: Any]
            func tokens(_ key: String) -> Int? { ((usage?[key] as? [String: Any])?["totalTokens"] as? NSNumber)?.intValue }
            guard let total = tokens("total") else { return [] }
            if tokensBefore == nil { tokensBefore = total - (tokens("last") ?? 0) }
            return [.usage(total - (tokensBefore ?? 0))]
        case "item/reasoning/summaryTextDelta", "item/reasoning/textDelta", "item/reasoning/summaryPartAdded":
            return [.working]
        case "turn/completed":
            let turn = params["turn"] as? [String: Any] ?? [:]
            (turnStarted, turnID, interruptPending, messageItem) = (false, nil, false, nil)
            switch turn["status"] as? String {
            case "interrupted":
                return [.result(error: false, interrupted: true, text: "", status: nil)]
            case "failed":
                return [.failed(Self.error(turn["error"] as? [String: Any] ?? [:]), endsProcess: false)]
            default:
                return [.result(error: false, interrupted: false, text: "", status: nil)]
            }
        default:
            // Of its turn (a tool's progress, an item done): a sign the turn goes on (`answerIdleTimeout`).
            return [.other]
        }
    }

    private func response(_ kind: Request, result: [String: Any]?,
                          error: [String: Any]?) -> (events: [ClaudeSession.Event], replies: [Data]) {
        let failure = error.map(Self.error)
        switch kind {
        case .initialize:
            if let failure { return ([.failed(failure, endsProcess: true)], []) }
            return ([], [Self.line(["method": "initialized"]), request(.config, "config/read", ["cwd": directory.path])])
        case .config:
            // Unread (an error, or no config in the answer): which MCP servers to turn off isn't known, and one reached
            // over the network would start: not asked (the provider answers, saying why).
            guard failure == nil, let read = result?["config"] as? [String: Any] else {
                return ([.failed(.notWebOnly, endsProcess: true)], [])
            }
            config = Self.mcpServersOff(read, keeping: mcp)
            if let threadID {
                return ([], [request(.resume, "thread/resume", threadParams.merging(["threadId": threadID]) { $1 })])
            }
            return ([], [startThread()])
        case .resume:
            if let failure {
                // Signed out says so; any other failure: a new thread (the old one is gone).
                if failure == .signedOut { return ([.failed(failure, endsProcess: true)], []) }
                return ([], [startThread()])
            }
            let thread = result?["thread"] as? [String: Any]
            let named = thread?["name"] as? String == SessionAgent.sessionName
            return becameReady(naming: !named)
        case .start:
            if let failure { return ([.failed(failure, endsProcess: true)], []) }
            guard let id = (result?["thread"] as? [String: Any])?["id"] as? String, !id.isEmpty else {
                return ([.failed(.failed("No thread id"), endsProcess: true)], [])
            }
            threadID = id
            let (events, replies) = becameReady(naming: true)
            return ([.sessionID(id)] + events, replies)
        case .name, .interrupt:
            return ([], [])
        case .turn:
            if let failure {
                (turnStarted, interruptPending) = (false, false)
                return ([.failed(failure, endsProcess: false)], [])
            }
            guard turnStarted, let id = (result?["turn"] as? [String: Any])?["id"] as? String else { return ([], []) }
            turnID = id
            // Stopped before it had an id: stopped now.
            if interruptPending {
                interruptPending = false
                return ([], interrupt())
            }
            return ([], [])
        }
    }

    /// The thread is open (named "AllInOneIME" first when it isn't): the message waiting goes.
    private func becameReady(naming: Bool) -> (events: [ClaudeSession.Event], replies: [Data]) {
        ready = true
        let name = naming && threadID != nil
            ? [request(.name, "thread/name/set", ["threadId": threadID ?? "", "name": SessionAgent.sessionName])] : []
        guard let text = queued else { return ([.started], name) }
        let images = queuedImages
        (queued, queuedImages) = (nil, [])
        if queuedCancelled { return ([.started, .result(error: false, interrupted: true, text: "", status: nil)], name) }
        return ([.started], name + [turn(text, images: images)])
    }

    private func startThread() -> Data {
        request(.start, "thread/start", threadParams)
    }

    private func turn(_ text: String, images: [PromptImage]) -> Data {
        (turnStarted, turnID, interruptPending, messageItem, tokensBefore) = (true, nil, false, nil, nil)
        // A screenshot as an `image` input (a data URL, codex 0.163's `ImageUserInput`) before the text.
        let input: [[String: Any]] = images.map { ["type": "image", "url": $0.dataURL] } + [["type": "text", "text": text]]
        return request(.turn, "turn/start", ["threadId": threadID ?? "", "input": input])
    }

    private func request(_ kind: Request, _ method: String, _ params: [String: Any]) -> Data {
        serial += 1
        requests[serial] = kind
        return Self.line(["id": serial, "method": method, "params": params])
    }

    static func line(_ object: [String: Any]) -> Data { ClaudeSession.line(object) }

    /// A JSON-RPC error or a failed turn's error as the session's: not signed in (`codexErrorInfo` "unauthorized", or its
    /// words), the usage limit, else its message.
    static func error(_ error: [String: Any]) -> ClaudeSessionError {
        let message = error["message"] as? String ?? ""
        let info = error["codexErrorInfo"] as? String
        let text = message.lowercased()
        if info == "unauthorized" || text.contains("not logged in") || text.contains("unauthorized") || text.contains("codex login") {
            return .signedOut
        }
        if info == "usageLimitExceeded" || info == "sessionBudgetExceeded" { return .limitReached(message) }
        return .failed(message)
    }
}
