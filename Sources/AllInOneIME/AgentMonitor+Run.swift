import AllInOneIMECore
import AllInOneIMEMac
import Foundation

extension AgentMonitor {
    nonisolated static func run(_ executable: String, _ arguments: [String],
                                in directory: URL = FileManager.default.homeDirectoryForCurrentUser,
                                timeout: TimeInterval = 30) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global().async {
                guard let url = CommandRunner.resolve(executable, path: ShellEnvironment.current["PATH"]) else {
                    continuation.resume(throwing: AgentError.failed(tr("找不到 claude 命令", "The claude command isn't installed")))
                    return
                }
                let result: ProcessOutput.Result
                do {
                    result = try ProcessOutput.run(url, arguments, environment: ShellEnvironment.current,
                                                   directory: directory, timeout: timeout)
                } catch {
                    continuation.resume(throwing: error)
                    return
                }
                let text = String(decoding: result.output, as: UTF8.self)
                guard result.status == 0 else {
                    let message = String(decoding: result.errors.isEmpty ? result.output : result.errors, as: UTF8.self)
                    continuation.resume(throwing: AgentError.failed(String(message.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))))
                    return
                }
                continuation.resume(returning: text)
            }
        }
    }
}
