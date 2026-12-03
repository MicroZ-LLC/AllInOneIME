import Foundation

extension AIConfig {
    /// The apps an app name in the answer can be ("WeChat", "微信", "com.tencent.xinWeChat"): the installed ones, the
    /// ones typed in lately and those with settings of their own, each by its bundle id and its names.
    public struct AppCatalog: Equatable, Sendable {
        public struct App: Equatable, Sendable {
            public var bundleID: String
            /// Its names: as Finder shows it, its bundle's name, and in other languages ("WeChat", "微信").
            public var names: [String]

            public init(bundleID: String, names: [String]) {
                self.bundleID = bundleID
                self.names = names
            }

            public var name: String { names.first ?? bundleID }
        }

        public enum Match: Equatable, Sendable {
            case found(bundleID: String, name: String)
            case none
            /// More than one app has that name: which (by name).
            case ambiguous([String])
        }

        public var apps: [App]

        public init(apps: [App] = []) { self.apps = apps }

        /// The app `query` names: its bundle id (in any case); else the one app with that name (ignoring case, spaces and
        /// ".app"); else the one app with it as a word of its name ("Word" → Microsoft Word). None when nothing matches,
        /// ambiguous when several do: never a guess.
        public func resolve(_ query: String) -> Match {
            let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return .none }
            if let app = apps.first(where: { $0.bundleID.caseInsensitiveCompare(text) == .orderedSame }) {
                return .found(bundleID: app.bundleID, name: app.name)
            }
            let wanted = Self.normalized(text)
            let exact = unique(apps.filter { $0.names.contains { Self.normalized($0) == wanted } })
            if let match = Self.match(exact) { return match }
            let words = unique(apps.filter { app in
                app.names.contains { name in
                    name.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains { String($0) == wanted }
                }
            })
            return Self.match(words) ?? .none
        }

        /// The apps whose names contain `query` (for the on-device model's lookup tool), at most `limit`.
        public func search(_ query: String, limit: Int = 8) -> [App] {
            let wanted = Self.normalized(query)
            guard !wanted.isEmpty else { return [] }
            return Array(unique(apps.filter { app in
                app.bundleID.lowercased().contains(wanted) || app.names.contains { Self.normalized($0).contains(wanted) }
            }).prefix(limit))
        }

        private func unique(_ found: [App]) -> [App] {
            var seen = Set<String>()
            return found.filter { seen.insert($0.bundleID.lowercased()).inserted }
        }

        private static func match(_ found: [App]) -> Match? {
            switch found.count {
            case 0: return nil
            case 1: return .found(bundleID: found[0].bundleID, name: found[0].name)
            default: return .ambiguous(found.map(\.name))
            }
        }

        static func normalized(_ name: String) -> String {
            var text = name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            if text.hasSuffix(".app") { text = String(text.dropLast(4)) }
            return text.filter { !$0.isWhitespace }
        }
    }
}
