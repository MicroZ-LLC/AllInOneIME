import AllInOneIMECore
import Foundation

enum OpenHistoryStore {
    static let key = "openHistory"

    static var history: OpenHistory = {
        guard let data = UserDefaults.standard.data(forKey: key),
            let history = try? JSONDecoder().decode(OpenHistory.self, from: data)
        else { return OpenHistory() }
        return history
    }()

    static func record(_ path: String) {
        history.record(path)
        if let data = try? JSONEncoder().encode(history) { UserDefaults.standard.set(data, forKey: key) }
    }
}
