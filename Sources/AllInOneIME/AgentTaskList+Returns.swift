import AllInOneIMECore

extension AgentTaskList {
    static func newest(_ sessions: [AgentSession], limit: Int = limit, returns: (String) -> AgentTaskReturn?) -> [AgentSession] {
        func isAwaited(_ session: AgentSession) -> Bool {
            session.progress == .needsYou || returns(session.shortID).map { $0.stage != .putIn } ?? false
        }
        let all = newest(sessions, limit: .max)
        return Array((all.filter { isAwaited($0) } + all.filter { !isAwaited($0) }).prefix(limit))
    }
}
