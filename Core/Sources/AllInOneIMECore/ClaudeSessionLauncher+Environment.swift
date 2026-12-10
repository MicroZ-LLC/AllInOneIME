import Foundation

/// A `ClaudeSessionLauncher` that merges per-launch environment overrides (such as `AntigravityBackend.environment(for:)`
/// setting `ALLINONEIME_SESSION=antigravity-offline` when web tools are off).
public protocol ClaudeSessionEnvironmentLauncher: ClaudeSessionLauncher {
    func start(_ arguments: [String], in directory: URL, extraEnvironment: [String: String],
               output: @escaping @Sendable (Data) -> Void,
               exited: @escaping @Sendable (Int32, String) -> Void) throws -> any ClaudeSessionProcess
}

extension ClaudeSessionLauncher {
    func start(_ arguments: [String], in directory: URL, extraEnvironment: [String: String],
               output: @escaping @Sendable (Data) -> Void,
               exited: @escaping @Sendable (Int32, String) -> Void) throws -> any ClaudeSessionProcess {
        if let aware = self as? any ClaudeSessionEnvironmentLauncher, !extraEnvironment.isEmpty {
            return try aware.start(arguments, in: directory, extraEnvironment: extraEnvironment, output: output, exited: exited)
        }
        return try start(arguments, in: directory, output: output, exited: exited)
    }
}

extension ProcessClaudeSessionLauncher: ClaudeSessionEnvironmentLauncher {
    public func start(_ arguments: [String], in directory: URL, extraEnvironment: [String: String],
                      output: @escaping @Sendable (Data) -> Void,
                      exited: @escaping @Sendable (Int32, String) -> Void) throws -> any ClaudeSessionProcess {
        var copy = self
        let base = environment
        copy.environment = { base().merging(extraEnvironment) { $1 } }
        return try copy.start(arguments, in: directory, output: output, exited: exited)
    }
}
