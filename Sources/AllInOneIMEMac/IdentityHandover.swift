import AllInOneIMECore
import Foundation

public enum IdentityHandover {
    public static let loginServices = [APIKeys.service, KeySync.replacedService]

    public static func handoverService(for service: String) -> String { service + " (handed over)" }

    public static func handoverStore(group: String, service: String) -> APIKeys.Keychain {
        .dataProtection(group: group, service: handoverService(for: service), synchronizable: false)
    }

    public static func loginStore(service: String) -> APIKeys.Keychain {
        .legacyKeychain(service: service, asking: false)
    }

    public static func same(_ a: Date?, _ b: Date?) -> Bool {
        guard let a, let b else { return a == nil && b == nil }
        return abs(a.timeIntervalSince(b)) < 0.001
    }

    public static func fileStore(_ file: URL, service: String) -> APIKeys.Keychain {
        @Sendable func entries() -> [[String: Any]] { NSArray(contentsOf: file) as? [[String: Any]] ?? [] }
        @Sendable func save(_ entries: [[String: Any]]) -> APIKeys.KeychainStatus {
            do {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try (entries as NSArray).write(to: file)
                return .ok
            } catch {
                return .failed(-36)
            }
        }
        @Sendable func index(_ entries: [[String: Any]], _ account: String) -> Int? {
            entries.firstIndex { $0["service"] as? String == service && $0["account"] as? String == account }
        }
        @Sendable func attributes(_ entry: [String: Any]) -> APIKeys.ItemAttributes {
            let values = entry["attributes"] as? [String: Any] ?? [:]
            return APIKeys.ItemAttributes(created: values["cdat"] as? Date, modified: values["mdat"] as? Date,
                                          comment: values["icmt"] as? String, ending: values["ending"] as? String,
                                          label: values["labl"] as? String,
                                          saved: (values["saved"] as? Double).map { Date(timeIntervalSince1970: $0) })
        }
        @Sendable func write(_ account: String, _ key: String, _ label: String, _ comment: String, _ ending: String?,
                             _ saved: Date?, adding: Bool) -> APIKeys.KeychainStatus {
            var all = entries()
            let found = index(all, account)
            if adding, found != nil { return .failed(APIKeys.Keychain.duplicateItem) }
            let now = Date()
            var values = found.flatMap { all[$0]["attributes"] as? [String: Any] } ?? ["cdat": now]
            values["labl"] = label
            values["icmt"] = comment
            values["ending"] = ending
            values["mdat"] = now
            if let saved { values["saved"] = saved.timeIntervalSince1970 }
            let entry: [String: Any] = ["service": service, "account": account, "synchronizable": false,
                                        "data": Data(key.utf8), "attributes": values]
            if let found { all[found] = entry } else { all.append(entry) }
            return save(all)
        }
        return APIKeys.Keychain(
            kind: .memory,
            accounts: { entries().filter { $0["service"] as? String == service }.compactMap { $0["account"] as? String }.sorted() },
            attributes: { account in
                let all = entries()
                return index(all, account).map { attributes(all[$0]) }
            },
            read: { account in
                let all = entries()
                return index(all, account).flatMap { (all[$0]["data"] as? Data).map { String(decoding: $0, as: UTF8.self) } }
            },
            write: { write($0, $1, $2, $3, $4, $5, adding: false) },
            setComment: { account, comment in
                var all = entries()
                guard let found = index(all, account) else { return .notFound }
                var values = all[found]["attributes"] as? [String: Any] ?? [:]
                values["icmt"] = comment
                all[found]["attributes"] = values
                return save(all)
            },
            delete: { account in
                var all = entries()
                guard let found = index(all, account) else { return .notFound }
                all.remove(at: found)
                return save(all)
            },
            add: { write($0, $1, $2, $3, $4, $5, adding: true) })
    }
}

public struct LoginKey: Codable, Hashable, Comparable, Sendable, CustomStringConvertible {
    public var service: String
    public var account: String

    public init(service: String, account: String) {
        self.service = service
        self.account = account
    }

    public static func < (a: Self, b: Self) -> Bool { (a.service, a.account) < (b.service, b.account) }

    public var description: String { "\(service)/\(account)" }
}

public struct CleanupRecord: Codable, Equatable, Sendable {
    public struct LaunchAgent: Codable, Hashable, Sendable {
        public var label: String
        public var plist: String?

        public init(label: String, plist: String?) {
            self.label = label
            self.plist = plist
        }
    }

    public struct KeychainItem: Codable, Hashable, Sendable {
        public var service: String
        public var account: String
        public var synchronizable: Bool

        public init(service: String, account: String, synchronizable: Bool) {
            self.service = service
            self.account = account
            self.synchronizable = synchronizable
        }
    }

    public static let currentFormat = 1
    public var format = currentFormat
    public var handedOver = false
    public var updated = Date()
    public var bundleIDs: [String] = []
    public var inputSource: String?
    public var defaultsDomains: [String] = []
    public var apps: [String] = []
    public var launchAgents: [LaunchAgent] = []
    public var keychainGroup: String?
    public var keychainItems: [KeychainItem] = []
    public var loginKeys: [LoginKey] = []
    public var caches: [String] = []

    public init() {}

    enum CodingKeys: String, CodingKey {
        case format, handedOver, updated, bundleIDs, inputSource, defaultsDomains, apps, launchAgents, keychainGroup, keychainItems
        case loginKeys, caches
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        format = try values.decode(Int.self, forKey: .format)
        handedOver = try values.decodeIfPresent(Bool.self, forKey: .handedOver) ?? false
        updated = try values.decodeIfPresent(Date.self, forKey: .updated) ?? Date()
        bundleIDs = try values.decodeIfPresent([String].self, forKey: .bundleIDs) ?? []
        inputSource = try values.decodeIfPresent(String.self, forKey: .inputSource)
        defaultsDomains = try values.decodeIfPresent([String].self, forKey: .defaultsDomains) ?? []
        apps = try values.decodeIfPresent([String].self, forKey: .apps) ?? []
        launchAgents = try values.decodeIfPresent([LaunchAgent].self, forKey: .launchAgents) ?? []
        keychainGroup = try values.decodeIfPresent(String.self, forKey: .keychainGroup)
        keychainItems = try values.decodeIfPresent([KeychainItem].self, forKey: .keychainItems) ?? []
        loginKeys = try values.decodeIfPresent([LoginKey].self, forKey: .loginKeys) ?? []
        caches = try values.decodeIfPresent([String].self, forKey: .caches) ?? []
    }

    public static let fileName = "identity-cleanup.json"

    public static var defaultURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/AllInOneIME", isDirectory: true).appendingPathComponent(fileName)
    }

    public static let staleAfter: TimeInterval = 10 * 60

    public var isEmpty: Bool {
        inputSource == nil && defaultsDomains.isEmpty && apps.isEmpty && launchAgents.isEmpty && keychainItems.isEmpty
            && loginKeys.isEmpty && caches.isEmpty
    }

    public func isHandedOver(now: Date = Date()) -> Bool {
        handedOver || now.timeIntervalSince(updated) > Self.staleAfter
    }

    public static func read(at url: URL) throws -> CleanupRecord? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(CleanupRecord.self, from: Data(contentsOf: url))
    }

    public mutating func write(to url: URL) throws {
        updated = Date()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(self)
        let manager = FileManager.default
        try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let temporary = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString)")
        guard manager.createFile(atPath: temporary.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
        }
        guard rename(temporary.path, url.path) == 0 else {
            let error = POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            try? manager.removeItem(at: temporary)
            throw error
        }
    }

    @discardableResult
    public static func remove(at url: URL) -> Bool {
        try? FileManager.default.removeItem(at: url)
        return !FileManager.default.fileExists(atPath: url.path)
    }
}
