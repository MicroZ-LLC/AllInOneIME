import AllInOneIMECore
import Foundation

extension AgentTaskList {
    static func newest(_ sessions: [AgentSession], limit: Int = limit, now: Date = Date(), returns: (String) -> AgentTaskReturn?) -> [AgentSession] {
        let yesterday = (now.timeIntervalSince1970 - 24 * 3600) * 1000
        func isAwaited(_ session: AgentSession) -> Bool {
            if session.progress == .needsYou, session.startedAt.map({ $0 > yesterday }) ?? true { return true }
            return returns(session.shortID).map { $0.stage != .putIn } ?? false
        }
        let all = newest(sessions, limit: .max)
        return Array((all.filter { isAwaited($0) } + all.filter { !isAwaited($0) }).prefix(limit))
    }
}
