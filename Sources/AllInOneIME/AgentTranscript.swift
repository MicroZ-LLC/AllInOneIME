import AllInOneIMECore
import Foundation

extension AgentSession {
    func lastReply() async -> String? {
        await Task.detached { ClaudeAgents.lastReply(sessionId: self.sessionId, cwd: self.cwd) }.value
    }

    func hasGoneOn(after turn: String) async -> Bool? {
        await Task.detached { ClaudeAgents.hasGoneOn(self, after: turn) }.value
    }

    func isUnchanged(since moment: Date) async -> Bool {
        await Task.detached(priority: .userInitiated) {
            let transcript = ClaudeAgents.transcript(sessionId: self.sessionId, cwd: self.cwd)
            let changed = try? transcript?.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            return changed.map { $0 < moment } ?? false
        }.value
    }
}
