import AllInOneIMECore
import AllInOneIMEMac
import Foundation

struct AgentFolder: Sendable {
    static let own = AgentFolder(
        url: FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/AllInOneIME/Agent", isDirectory: true))

    let url: URL
    var askForTrust: @Sendable (_ claude: String, _ directory: String) throws -> Void = {
        try TerminalLauncher.launch([$0], name: "claude-trust", directory: $1)
    }

    static func isTrustRefusal(_ message: String) -> Bool { message.localizedCaseInsensitiveContains("workspace not trusted") }

    func start(_ claude: String, _ prompt: String) async throws -> String {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        do {
            return try await AgentMonitor.run(claude, ClaudeAgents.startArguments(prompt), in: url)
        } catch let AgentMonitor.AgentError.failed(message) where Self.isTrustRefusal(message) {
            log.notice("Claude Code doesn't trust the agents' folder yet: asked in Terminal")
            try askForTrust(claude, url.path)
            throw AgentMonitor.AgentError.failed(
                tr(
                    "Claude Code 要你先信任它的工作文件夹：在打开的终端里同意，再交代一次",
                    "Claude Code asks you to trust its folder first: agree in the Terminal window, then ask again"))
        }
    }
}
