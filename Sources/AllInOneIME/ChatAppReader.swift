import AllInOneIMECore
import Foundation

enum ChatAppClaim {
    case own, others, undecided
}

struct ChatAppRead {
    let context: FrontContext?
}

enum ChatAppReaders {
    static let all: [any ChatAppReader] = [LarkLikeReader()]

    static func wakes(_ app: String?) -> Bool {
        guard let app, AppClass(app: app) == .chat else { return false }
        return all.contains { $0.wakes(app) }
    }

    static func hasButtonsBesideTheText(_ app: String?) -> Bool {
        guard let app, AppClass(app: app) == .chat else { return false }
        return all.contains { $0.hasButtonsBesideTheText(app) }
    }

    static func read(app: String, pid: pid_t) throws -> ChatAppRead? {
        guard AppClass(app: app) == .chat else { return nil }
        let started = ProcessInfo.processInfo.systemUptime
        for reader in all {
            switch reader.claim(app, by: started + FrontContextReader.budget) {
            case .own: return ChatAppRead(context: try reader.read(app: app, pid: pid, by: started + FrontContextReader.wokenBudget))
            case .undecided: return ChatAppRead(context: nil)
            case .others: continue
            }
        }
        return nil
    }
}

protocol ChatAppReader: Sendable {
    func claim(_ app: String, by limit: TimeInterval) -> ChatAppClaim
    func wakes(_ app: String) -> Bool
    func hasButtonsBesideTheText(_ app: String) -> Bool
    func read(app: String, pid: pid_t, by deadline: TimeInterval) throws -> FrontContext?
}
