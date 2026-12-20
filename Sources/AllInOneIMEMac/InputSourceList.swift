public enum InputSourceList {
    public static let domain = "com.apple.HIToolbox"
    public static let key = "AppleEnabledInputSources"

    static let bundleIDKey = "Bundle ID"

    public static func entry(bundleID: String) -> [String: String] {
        [bundleIDKey: bundleID, "InputSourceKind": "Keyboard Input Method"]
    }

    public static func contains(_ list: [[String: Any]], bundleID: String) -> Bool {
        list.contains { $0[bundleIDKey] as? String == bundleID }
    }

    public static func adding(_ bundleID: String, to list: [[String: Any]]?) -> [[String: Any]]? {
        guard let list, !contains(list, bundleID: bundleID) else { return nil }
        return list + [entry(bundleID: bundleID)]
    }

    public static func removing(_ bundleID: String, from list: [[String: Any]]?) -> [[String: Any]]? {
        guard let list, contains(list, bundleID: bundleID) else { return nil }
        return list.filter { $0[bundleIDKey] as? String != bundleID }
    }

    public struct Filed: Equatable, Sendable {
        public var id: String
        public var bundleID: String?

        public init(id: String, bundleID: String?) {
            self.id = id
            self.bundleID = bundleID
        }
    }

    public enum Removal {
        case unlisted
        case removed([[String: Any]])
        case filedUnder(String)
    }

    public static func removingSource(_ id: String, from list: [[String: Any]]?, filed: [Filed]) -> Removal {
        guard let updated = removing(id, from: list) else { return .unlisted }
        if let other = filed.first(where: { $0.id != id && $0.bundleID == id }) { return .filedUnder(other.id) }
        return .removed(updated)
    }
}
