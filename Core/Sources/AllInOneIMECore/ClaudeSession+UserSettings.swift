import Foundation

extension ClaudeSession {
    /// The user's Claude Code settings file: settings.json in `CLAUDE_CONFIG_DIR` when the environment the session runs
    /// with sets it, else in ~/.claude.
    public static func userSettingsFile(environment: [String: String] = ProcessInfo.processInfo.environment,
                                        home: URL = CorePaths.home) -> URL {
        let configured = environment["CLAUDE_CONFIG_DIR"].map { ($0 as NSString).expandingTildeInPath } ?? ""
        let directory = configured.isEmpty ? home.appendingPathComponent(".claude", isDirectory: true)
            : URL(fileURLWithPath: configured, isDirectory: true)
        return directory.appendingPathComponent("settings.json")
    }
}

extension ClaudeSessionStore {
    /// One write of the provider settings at a time in the process (`writeProviderSettings`).
    private static let writing = NSLock()

    /// The provider settings in `user` (the user's settings.json) written for `--settings`, readable by the user only
    /// (an `env` may hold a key); nil, and no file, when there are none or `user` can't be read. One at a time, from the
    /// read of `user` to the write: two starts at once (a prewarm's and a question's) each wrote it, and one that read
    /// `user` before the user changed it and wrote last left the settings from before the change for every start after.
    public func writeProviderSettings(from user: URL) -> URL? {
        Self.writing.withLock {
            guard let settings = (try? Data(contentsOf: user)).flatMap(ClaudeSession.providerSettings),
                  (try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)) != nil else {
                try? FileManager.default.removeItem(at: providerSettingsFile)
                return nil
            }
            if (try? Data(contentsOf: providerSettingsFile)) != settings {
                guard (try? settings.write(to: providerSettingsFile, options: .atomic)) != nil else { return nil }
            }
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: providerSettingsFile.path)
            return providerSettingsFile
        }
    }
}
