import AllInOneIMECore
import Carbon
import Foundation
import Security

public protocol IdentityCleanupActions {
    func isInputSourceEnabled(_ id: String) -> Bool
    func isInputSourceAdded(_ id: String) -> Bool
    func disableInputSource(_ id: String) -> Bool
    func removeDefaultsDomain(_ name: String) -> Bool
    func bundleID(ofAppAt path: String) -> String?
    func removeApp(at path: String) -> Bool
    func removeLaunchAgent(_ agent: CleanupRecord.LaunchAgent) -> Bool
    func isEntitled(to group: String) -> Bool
    func deleteKeychainItem(_ item: CleanupRecord.KeychainItem, from group: String) -> Bool
    func removeCache(at path: String) -> Bool
}

public struct IdentityFinish {
    public var record: URL
    public var actions: any IdentityCleanupActions
    public var login: (String) -> APIKeys.Keychain
    public var handover: (String) -> APIKeys.Keychain
    public var handoverAvailable: Bool
    public var ownBundleIDs = [Updater.bundleID, Updater.settingsBundleID]
    public var ownKeychainGroup = KeySync.accessGroup
    public var ownInputSource = Updater.bundleID
    public var caches = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches", isDirectory: true)
    public var say: (String) -> Void
    public var now: () -> Date = { Date() }

    public init(
        record: URL, actions: any IdentityCleanupActions, login: @escaping (String) -> APIKeys.Keychain,
        handover: @escaping (String) -> APIKeys.Keychain, handoverAvailable: Bool, say: @escaping (String) -> Void
    ) {
        self.record = record
        self.actions = actions
        self.login = login
        self.handover = handover
        self.handoverAvailable = handoverAvailable
        self.say = say
    }

    public static func system(say: @escaping (String) -> Void) -> IdentityFinish {
        IdentityFinish(
            record: CleanupRecord.defaultURL, actions: SystemIdentityCleanup(bundle: Bundle.main.bundleURL),
            login: IdentityHandover.loginStore(service:),
            handover: { IdentityHandover.handoverStore(group: KeySync.accessGroup, service: $0) },
            handoverAvailable: APIKeys.Keychain.processIsEntitled, say: say)
    }

    public enum Outcome: Equatable, Sendable {
        case waiting
        case done(left: Bool)
    }

    public func run() -> Outcome {
        var waiting: Set<LoginKey> = []
        var left = false
        switch readRecord() {
        case .absent:
            break
        case let .notYet(record):
            say("identity: the move's record isn't handed over yet (\(record.updated)); waiting")
            return .waiting
        case let .handedOver(record):
            if let remaining = finish(record) {
                waiting = Set(remaining.loginKeys)
                left = true
            }
        case .unknownFormat:
            left = true
        }
        if !importKeys(waiting: waiting) { left = true }
        return .done(left: left)
    }

    public static let queue = DispatchQueue(label: "com.allinoneime.identity-finish", qos: .utility)

    public func start(queue: DispatchQueue = IdentityFinish.queue, attempts: Int = 18, interval: TimeInterval = 10) {
        queue.async {
            for attempt in 1...max(attempts, 1) {
                guard run() == .waiting, attempt < attempts else { return }
                Thread.sleep(forTimeInterval: interval)
            }
        }
    }

    public var waitsForInputSource: Bool {
        guard case let .handedOver(record) = readRecord() else { return false }
        return record.inputSource != nil
    }

    enum Found {
        case absent, unknownFormat
        case notYet(CleanupRecord)
        case handedOver(CleanupRecord)
    }

    func readRecord() -> Found {
        let found: CleanupRecord?
        do {
            found = try CleanupRecord.read(at: record)
        } catch {
            say("identity: \(record.path) can't be read (\(error)); deleted")
            CleanupRecord.remove(at: record)
            return .absent
        }
        guard let found else { return .absent }
        guard found.format == CleanupRecord.currentFormat else {
            say("identity: \(record.path) has another layout (\(found.format)); left as it is")
            return .unknownFormat
        }
        return found.isHandedOver(now: now()) ? .handedOver(found) : .notYet(found)
    }

    func finish(_ found: CleanupRecord) -> CleanupRecord? {
        var record = found
        let ids = Set(record.bundleIDs).subtracting(ownBundleIDs)
        let prefixes = Set(ids.map { $0.split(separator: ".").prefix(2).joined(separator: ".") + "." }).filter { $0.count > 2 }
        let ours = Set(ownBundleIDs.map { $0.split(separator: ".").prefix(2).joined(separator: ".") + "." })

        record.loginKeys = record.loginKeys.filter { !removeOriginal($0) }

        if let id = record.inputSource {
            if !ids.contains(id) {
                say("cleanup: the input source \(id) isn't one of the record's apps; left")
                record.inputSource = nil
            } else if actions.isInputSourceAdded(id), !actions.isInputSourceEnabled(ownInputSource) {
                say(
                    "cleanup: the input source \(id) can't be used any more; its entry is kept only to be taken out once this one "
                        + "is added (System Settings → Keyboard → Input Sources → + → English → AllInOneIME)")
            } else if actions.disableInputSource(id) {
                say("cleanup: \(id) disabled and out of the input sources")
                record.inputSource = nil
            }
        }

        record.defaultsDomains = record.defaultsDomains.filter { domain in
            guard ids.contains(domain) else {
                say("cleanup: the defaults domain \(domain) isn't one of the record's apps; left")
                return false
            }
            guard actions.removeDefaultsDomain(domain) else { return true }
            say("cleanup: \(domain) removed")
            return false
        }

        record.apps = record.apps.filter { path in
            guard let id = actions.bundleID(ofAppAt: path) else { return false }
            guard ids.contains(id) else {
                say("cleanup: \(path) is \(id), not one of the record's apps; left")
                return false
            }
            guard actions.removeApp(at: path) else { return true }
            say("cleanup: removed \(path)")
            return false
        }

        record.launchAgents = record.launchAgents.filter { agent in
            guard prefixes.contains(where: { agent.label.hasPrefix($0) }), !ours.contains(where: { agent.label.hasPrefix($0) }) else {
                say("cleanup: the launch agent \(agent.label) isn't under the record's apps' names; left")
                return false
            }
            guard actions.removeLaunchAgent(agent) else { return true }
            say("cleanup: removed the launch agent \(agent.label)")
            return false
        }

        if let group = record.keychainGroup, !record.keychainItems.isEmpty {
            if group == ownKeychainGroup {
                say("cleanup: \(group) is this version's own keychain group; its items are left")
                record.keychainItems = []
            } else if !actions.isEntitled(to: group) {
                say("cleanup: this version isn't entitled to \(group): its \(record.keychainItems.count) item(s) stay there, unused")
                record.keychainItems = []
            } else {
                record.keychainItems = record.keychainItems.filter { item in
                    guard actions.deleteKeychainItem(item, from: group) else { return true }
                    say("cleanup: deleted from \(group): \(item.service)/\(item.account)\(item.synchronizable ? " (synced)" : "")")
                    return false
                }
            }
        }

        record.caches = record.caches.filter { path in
            let folder = URL(fileURLWithPath: path).standardizedFileURL
            guard ids.contains(folder.lastPathComponent),
                folder.deletingLastPathComponent().path == caches.standardizedFileURL.path
            else {
                say("cleanup: \(path) isn't the caches of one of the record's apps; left")
                return false
            }
            guard actions.removeCache(at: folder.path) else { return true }
            say("cleanup: removed \(folder.path)")
            return false
        }

        guard !record.isEmpty else {
            if CleanupRecord.remove(at: self.record) {
                say("cleanup: done; the move's record is deleted")
            } else {
                say("cleanup: done, but \(self.record.path) can't be deleted")
            }
            return nil
        }
        do {
            try record.write(to: self.record)
        } catch {
            say("cleanup: \(self.record.path) can't be written (\(error.localizedDescription))")
        }
        say(
            "cleanup: left for the next launch: "
                + [
                    record.inputSource.map { "input source \($0)" },
                    record.defaultsDomains.isEmpty ? nil : "\(record.defaultsDomains.count) defaults domain(s)",
                    record.apps.isEmpty ? nil : "\(record.apps.count) app(s)",
                    record.launchAgents.isEmpty ? nil : "\(record.launchAgents.count) launch agent(s)",
                    record.keychainItems.isEmpty ? nil : "\(record.keychainItems.count) keychain item(s)",
                    record.loginKeys.isEmpty ? nil : "\(record.loginKeys.count) login keychain key(s)",
                    record.caches.isEmpty ? nil : "\(record.caches.count) cache folder(s)",
                ]
                .compactMap { $0 }.joined(separator: ", "))
        return record
    }

    func removeOriginal(_ key: LoginKey) -> Bool {
        guard IdentityHandover.loginServices.contains(key.service) else { return true }
        let (login, handover) = (self.login(key.service), self.handover(key.service))
        guard let original = login.attributes(key.account) else { return true }
        guard handoverAvailable, let handed = handover.attributes(key.account) else {
            say("cleanup: \(key) has no handover item: left where it is")
            return true
        }
        guard IdentityHandover.same(original.changed, handed.saved) else {
            say("cleanup: \(key) was saved again since it was handed over: kept, its handover item deleted")
            _ = handover.delete(key.account)
            return true
        }
        let status = login.delete(key.account)
        guard status == .ok || status == .notFound else {
            say("cleanup: \(key) can't be deleted from the login keychain (\(status.code)); tried again at the next launch")
            return false
        }
        say("cleanup: \(key) deleted from the login keychain (its handover item takes its place)")
        return true
    }

    func importKeys(waiting: Set<LoginKey>) -> Bool {
        guard handoverAvailable else { return true }
        var imported: [LoginKey] = [], kept: [LoginKey] = []
        var complete = true
        for service in IdentityHandover.loginServices {
            let (login, handover) = (self.login(service), self.handover(service))
            let accounts: [String]
            do {
                accounts = try handover.listedAccounts()
            } catch {
                say("keys: the handover items of \(service) can't be listed (\(error)); tried again at the next launch")
                complete = false
                continue
            }
            for account in accounts {
                let key = LoginKey(service: service, account: account)
                guard !waiting.contains(key) else {
                    say("keys: \(key) waits for its original to be deleted")
                    complete = false
                    continue
                }
                guard let attributes = handover.attributes(account), let value = handover.read(account), !value.isEmpty else {
                    say("keys: \(key)'s handover item can't be read; tried again at the next launch")
                    complete = false
                    continue
                }
                if login.attributes(account) != nil {
                    guard let ours = login.read(account) else {
                        say(
                            "keys: the login keychain has an item for \(key) this version can't read without asking; its handover item waits"
                        )
                        complete = false
                        continue
                    }
                    if ours != value { kept.append(key) }
                } else {
                    let status = login.adding(
                        account, value, attributes.label ?? APIKeys.label(account: account),
                        attributes.comment ?? "", attributes.ending ?? APIKeys.ending(of: value), attributes.saved)
                    guard status == .ok, login.read(account) == value else {
                        if status == .ok { _ = login.delete(account) }
                        say("keys: \(key) not imported (\(status.code)); tried again at the next launch")
                        complete = false
                        continue
                    }
                    imported.append(key)
                }
                _ = handover.delete(account)
            }
        }
        if !imported.isEmpty { say("keys: imported into the login keychain: \(imported.map(\.description).joined(separator: ", "))") }
        if !kept.isEmpty { say("keys: a key saved since is kept: \(kept.map(\.description).joined(separator: ", "))") }
        return complete
    }
}

public struct SystemIdentityCleanup: IdentityCleanupActions, Sendable {
    public var preferences = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
        "Library/Preferences", isDirectory: true)
    public var bundle: URL?

    public init(bundle: URL? = nil) {
        self.bundle = bundle
    }

    public func isInputSourceEnabled(_ id: String) -> Bool {
        InputSourceCheck.system(id: id, bundle: bundle).isEnabled()
    }

    public func isInputSourceAdded(_ id: String) -> Bool {
        InputSourceCheck.state(of: id).added
    }

    public func removeCache(at path: String) -> Bool {
        try? FileManager.default.removeItem(atPath: path)
        return (try? FileManager.default.attributesOfItem(atPath: path)) == nil
    }

    static let lsregister =
        "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

    public func disableInputSource(_ id: String) -> Bool {
        guard Thread.isMainThread else { return DispatchQueue.main.sync { disableInputSource(id) } }
        let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
        var done = true
        for source in (TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource]) ?? [] {
            guard let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceIsEnabled),
                CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(pointer).takeUnretainedValue())
            else { continue }
            done = TISDisableInputSource(source) == noErr && done
        }
        let domain = InputSourceList.domain as CFString
        switch InputSourceList.removingSource(id, from: InputSourceCheck.userList(), filed: InputSourceCheck.filed()) {
        case .unlisted:
            return done
        case .filedUnder:
            return false
        case let .removed(updated):
            CFPreferencesSetValue(
                InputSourceList.key as CFString, updated as CFArray, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            done = CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) && done
            DistributedNotificationCenter.default().postNotificationName(
                Notification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String), object: nil, userInfo: nil,
                deliverImmediately: true)
            return done
        }
    }

    public func removeDefaultsDomain(_ name: String) -> Bool {
        UserDefaults.standard.removePersistentDomain(forName: name)
        CFPreferencesAppSynchronize(name as CFString)
        CFPreferencesAppSynchronize(name as CFString)
        guard UserDefaults.standard.persistentDomain(forName: name)?.isEmpty ?? true else { return false }
        let file = preferences.appendingPathComponent(name + ".plist")
        let deadline = Date().addingTimeInterval(15)
        while FileManager.default.fileExists(atPath: file.path) {
            if (NSDictionary(contentsOf: file) as? [String: Any])?.isEmpty == true { try? FileManager.default.removeItem(at: file) }
            guard FileManager.default.fileExists(atPath: file.path), Date() < deadline else { break }
            Thread.sleep(forTimeInterval: 0.25)
        }
        return true
    }

    public func bundleID(ofAppAt path: String) -> String? {
        guard (try? FileManager.default.attributesOfItem(atPath: path)) != nil else { return nil }
        return NSDictionary(contentsOf: URL(fileURLWithPath: path).appendingPathComponent("Contents/Info.plist"))?["CFBundleIdentifier"]
            as? String ?? ""
    }

    public func removeApp(at path: String) -> Bool {
        _ = Self.run(Self.lsregister, ["-u", path])
        try? FileManager.default.removeItem(atPath: path)
        return (try? FileManager.default.attributesOfItem(atPath: path)) == nil
    }

    public func removeLaunchAgent(_ agent: CleanupRecord.LaunchAgent) -> Bool {
        let target = "gui/\(getuid())/\(agent.label)"
        if Self.run("/bin/launchctl", ["print", target]) == 0 { _ = Self.run("/bin/launchctl", ["bootout", target]) }
        if let plist = agent.plist, NSDictionary(contentsOfFile: plist)?["Label"] as? String == agent.label {
            try? FileManager.default.removeItem(atPath: plist)
        }
        let plistGone = agent.plist.map { NSDictionary(contentsOfFile: $0)?["Label"] as? String != agent.label } ?? true
        return plistGone && Self.run("/bin/launchctl", ["print", target]) != 0
    }

    public func isEntitled(to group: String) -> Bool {
        guard let task = SecTaskCreateFromSelf(nil),
            let value = SecTaskCopyValueForEntitlement(task, "keychain-access-groups" as CFString, nil)
        else { return false }
        return (value as? [String])?.contains(group) == true
    }

    public func deleteKeychainItem(_ item: CleanupRecord.KeychainItem, from group: String) -> Bool {
        let status = SecItemDelete(
            [
                kSecClass as String: kSecClassGenericPassword, kSecUseDataProtectionKeychain as String: true,
                kSecAttrAccessGroup as String: group, kSecAttrService as String: item.service,
                kSecAttrAccount as String: item.account,
                kSecAttrSynchronizable as String: item.synchronizable ? kCFBooleanTrue! : kCFBooleanFalse!,
            ] as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    static func run(_ path: String, _ arguments: [String]) -> Int32 {
        (try? ProcessOutput.run(URL(fileURLWithPath: path), arguments, timeout: 60))?.status ?? -1
    }
}

public struct InputSourceState: Equatable, Sendable {
    public var registered = false
    public var enabled = false
    public var listed = false
    public var bundleID: String?

    public init(registered: Bool = false, enabled: Bool = false, listed: Bool = false, bundleID: String? = nil) {
        self.registered = registered
        self.enabled = enabled
        self.listed = listed
        self.bundleID = bundleID
    }

    public var added: Bool { enabled || listed }

    public func isEnabled(as bundleID: String) -> Bool {
        registered && enabled && (self.bundleID == nil || self.bundleID == bundleID)
    }
}

public struct InputSourceCheck: Sendable {
    public var id: String
    public var state: @Sendable () -> InputSourceState
    public var register: @Sendable () -> Void
    let looks = InputSourceLooks()

    public init(id: String, state: @escaping @Sendable () -> InputSourceState, register: @escaping @Sendable () -> Void) {
        self.id = id
        self.state = state
        self.register = register
    }

    public func isEnabled() -> Bool {
        var now = state()
        if !now.registered || (now.bundleID != nil && now.bundleID != id) {
            register()
            now = state()
        }
        return now.isEnabled(as: id)
    }

    static func source(_ id: String) -> TISInputSource? {
        let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
        return (TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource])?.first
    }

    static func bool(_ source: TISInputSource, _ key: CFString) -> Bool {
        guard let pointer = TISGetInputSourceProperty(source, key) else { return false }
        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(pointer).takeUnretainedValue())
    }

    static func string(_ source: TISInputSource, _ key: CFString) -> String? {
        guard let pointer = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
    }

    static func userList() -> [[String: Any]]? {
        let domain = InputSourceList.domain as CFString
        CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return CFPreferencesCopyValue(
            InputSourceList.key as CFString, domain, kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost) as? [[String: Any]]
    }

    static func filed() -> [InputSourceList.Filed] {
        ((TISCreateInputSourceList(nil, true)?.takeRetainedValue() as? [TISInputSource]) ?? []).compactMap { source in
            string(source, kTISPropertyInputSourceID).map { InputSourceList.Filed(id: $0, bundleID: string(source, kTISPropertyBundleID)) }
        }
    }

    public static func state(of id: String) -> InputSourceState {
        var state = onMain { registration(of: id) }
        state.listed = userList().map { InputSourceList.contains($0, bundleID: id) } ?? false
        return state
    }
}
