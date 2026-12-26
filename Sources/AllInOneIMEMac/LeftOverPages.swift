import Foundation

public struct LeftOverPages: Equatable, Sendable {
    public private(set) var off: [pid_t] = []
    public private(set) var later: [pid_t] = []

    public init(_ pids: [pid_t], app: (pid_t) -> String?, wakes: (String) -> Bool, unsettled: (String) -> Bool, inUse: (pid_t) -> Bool) {
        for pid in pids {
            guard let app = app(pid) else { continue }
            if wakes(app) {
                if inUse(pid) { later.append(pid) } else { off.append(pid) }
            } else if unsettled(app) {
                later.append(pid)
            }
        }
    }
}
