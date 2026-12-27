import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Foundation

enum ClaudeSessionMac {
    static let manager = ClaudeSessionManager(
        launcher: launcher(ClaudeCodeBackend(), executable: { claudeURL }),
        userSettings: { ClaudeSession.userSettingsFile(environment: environment(.claude)) }, mcp: { mcp(.claude) })

    static let codex = session(CodexBackend())
    static let antigravity = session(AntigravityBackend())
    static let kiro = session(ACPBackend.kiro)

    static var managers: [SessionAgent: ClaudeSessionManager] { [.claude: manager, .codex: codex, .antigravity: antigravity, .kiro: kiro] }

    private static func session(_ backend: any SessionBackend) -> ClaudeSessionManager {
        ClaudeSessionManager(
            backend: backend, launcher: launcher(backend, executable: { program(backend.agent) }),
            mcp: { mcp(backend.agent) })
    }

    static func mcp(_ agent: SessionAgent) -> SessionMCP {
        guard MCPServers.supports(agent), let checked = (try? Config.load())?.sessionMCP[agent.rawValue], !checked.isEmpty else {
            return .none
        }
        return SessionMCP.of(agent, checked: checked, found: MCPServers.found(agent, environment: environment(agent)))
    }

    private static func launcher(_ backend: any SessionBackend, executable: @escaping @Sendable () -> URL?) -> ProcessClaudeSessionLauncher
    {
        let (agent, extra) = (backend.agent, backend.environment)
        return ProcessClaudeSessionLauncher(
            executable: executable,
            environment: { environment(agent).merging(extra) { $1 } })
    }

    static func environment(_ agent: SessionAgent) -> [String: String] {
        ShellEnvironment.current(with: agent.environmentVariables)
    }

    static var claudeURL: URL? {
        TerminalLauncher.claudePath.map { URL(fileURLWithPath: $0) }
            ?? CommandRunner.resolve("claude", path: ShellEnvironment.path)
            ?? desktopBundled(.claude)
    }

    static func program(_ agent: SessionAgent) -> URL? {
        agent == .claude
            ? claudeURL
            : CommandRunner.resolve(agent.program, path: ShellEnvironment.path) ?? desktopBundled(agent)
    }

    static func agent(program: String) -> SessionAgent? {
        SessionAgent.allCases.first { $0.program == program }
    }

    static func continueFolder(_ arguments: [String]) throws -> String? {
        guard arguments.first.flatMap(agent(program:)) == .kiro else { return nil }
        let folder = CorePaths.dataDir.appendingPathComponent("kiro-continue", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.path
    }

    static func isInstalled(_ program: String) -> Bool {
        guard let agent = agent(program: program) else {
            return CommandRunner.isInstalled(program, path: ShellEnvironment.path)
        }
        return self.program(agent) != nil
    }

    static func desktopBundled(_ agent: SessionAgent) -> URL? {
        let fm = FileManager.default
        func executable(_ url: URL) -> URL? { fm.isExecutableFile(atPath: url.path) ? url : nil }
        switch agent {
        case .codex:
            guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex") else { return nil }
            return executable(app.appendingPathComponent("Contents/Resources/codex-cli/bin/codex"))
        case .claude:
            let root = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Claude/claude-code")
            let versions = ((try? fm.contentsOfDirectory(atPath: root.path)) ?? [])
                .sorted { $0.compare($1, options: .numeric) == .orderedDescending }
            for version in versions {
                let folder = root.appendingPathComponent(version)
                for hash in (try? fm.contentsOfDirectory(atPath: folder.path)) ?? [] {
                    if let url = executable(folder.appendingPathComponent("\(hash)/claude.app/Contents/MacOS/claude")) { return url }
                }
            }
            return nil
        case .antigravity:
            return executable(fm.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/agy"))
        default:
            return nil
        }
    }

    static func migrateGeminiCLIChoice() {
        DispatchQueue.global(qos: .utility).async {
            do {
                if try Config.migrateGeminiCLISession(antigravityInstalled: { program(.antigravity) != nil }) {
                    log.notice(
                        "Gemini CLI's session chosen: moved to \((try? Config.load())?.questionBackend?.rawValue ?? "the provider", privacy: .public)"
                    )
                }
            } catch {
                log.error("Gemini CLI's session choice not moved: \(String(describing: error), privacy: .public)")
            }
        }
    }

    static func manager(_ agent: SessionAgent) -> ClaudeSessionManager { managers[agent] ?? manager }

    static func checkAvailability(
        _ agents: [SessionAgent], force: Bool = false,
        done: (@MainActor @Sendable () -> Void)? = nil
    ) {
        let sessions = agents.compactMap { agent in managers[agent].map { (agent, $0) } }
        Task.detached {
            await withTaskGroup(of: Void.self) { group in
                for (agent, session) in sessions {
                    group.addTask {
                        let availability = await (force ? session.checkAvailability(force: true) : session.checkAvailability())
                        log.notice("\(agent.rawValue, privacy: .public) session: \(String(describing: availability), privacy: .public)")
                    }
                }
            }
            if let done { await done() }
        }
    }

    static func backendChanged() {
        for session in managers.values { session.stop() }
    }

    static func followConfig() {
        guard let config = LiveConfig.currentIfValid else { return }
        sharedConverter.questionSessionsFollow(config)
    }

    static func handOff(followUp: String) async throws {
        let session = manager((try? Config.load())?.questionSessionAgent ?? .claude)
        guard let program = program(session.backend.agent) else { throw ClaudeSessionError.notInstalled }
        let name = "\(session.backend.agent.rawValue)-session"
        try await session.handOffOnceEnded(program: program.path, followUp: !followUp.isEmpty) { arguments, directory, lock in
            let argv = ClaudeSessionManager.terminalCommand(arguments, lock: lock)
            if followUp.isEmpty {
                try TerminalLauncher.launch(argv, name: name, directory: directory.path)
            } else {
                try TerminalLauncher.agent(argv, prompt: followUp, directory: directory.path)
            }
        }
        log.notice("\(session.backend.agent.rawValue, privacy: .public) session handed to Terminal")
    }
}
