import AllInOneIMETestSupport
import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import Testing

private let oldIME = "com.example.before.inputmethod.App", oldSettings = "com.example.before.settings"
private let oldGroup = "TEAMID.com.example.before.shared"
private let claude = LoginKey(service: APIKeys.service, account: "claude")
private let hosted = LoginKey(service: APIKeys.service, account: "hosted")
private let replacedOpenAI = LoginKey(service: KeySync.replacedService, account: "openai")
private let secrets = ["sk-test-claude-1", "test-session-2", "sk-test-replaced-3"]
private let savedAt = Date(timeIntervalSince1970: 1_790_000_000.25)

struct IdentityFinishTests {
    final class FakeActions: IdentityCleanupActions {
        var enabledSources: Set<String> = [oldIME, Updater.bundleID], domains: Set<String> = [oldIME, oldSettings]
        var apps: [String: String] = [:], agents: Set<String> = [], items: Set<CleanupRecord.KeychainItem> = [], caches: Set<String> = []
        var entitled: Set<String> = [oldGroup]
        var failing: Set<String> = []
        var calls: [String] = []

        func isInputSourceEnabled(_ id: String) -> Bool { enabledSources.contains(id) }
        func isInputSourceAdded(_ id: String) -> Bool { enabledSources.contains(id) }
        func removeCache(at path: String) -> Bool {
            calls.append("cache \(path)")
            caches.remove(path)
            return true
        }

        func disableInputSource(_ id: String) -> Bool {
            calls.append("disable \(id)")
            guard !failing.contains(id) else { return false }
            enabledSources.remove(id)
            return true
        }
        func removeDefaultsDomain(_ name: String) -> Bool {
            calls.append("domain \(name)")
            domains.remove(name)
            return true
        }
        func bundleID(ofAppAt path: String) -> String? { apps[path] }
        func removeApp(at path: String) -> Bool {
            calls.append("app \(path)")
            guard !failing.contains(path) else { return false }
            apps[path] = nil
            return true
        }
        func removeLaunchAgent(_ agent: CleanupRecord.LaunchAgent) -> Bool {
            calls.append("agent \(agent.label)")
            agents.remove(agent.label)
            return true
        }
        func isEntitled(to group: String) -> Bool { entitled.contains(group) }
        func deleteKeychainItem(_ item: CleanupRecord.KeychainItem, from group: String) -> Bool {
            calls.append("keychain \(group) \(item.account)")
            items.remove(item)
            return true
        }
    }

    final class Keys: @unchecked Sendable {
        var unreadable: Set<String> = [], failingDeletes: Set<String> = []
        private var logins: [String: APIKeys.Keychain] = [:], handovers: [String: APIKeys.Keychain] = [:]

        func store(_ service: String) -> APIKeys.Keychain {
            if let store = logins[service] { return store }
            let store = APIKeys.Keychain.inMemory()
            logins[service] = store
            return store
        }
        func handover(_ service: String) -> APIKeys.Keychain {
            if let store = handovers[service] { return store }
            let store = APIKeys.Keychain.inMemory()
            handovers[service] = store
            return store
        }
        func login(_ service: String) -> APIKeys.Keychain {
            var store = store(service)
            let base = store
            store.read = { [unowned self] account in self.unreadable.contains(account) ? nil : base.read(account) }
            store.delete = { [unowned self] account in
                guard !self.failingDeletes.contains(account) else { return .failed(-25293) }
                self.unreadable.remove(account)
                return base.delete(account)
            }
            return store
        }
        func handOver(_ key: LoginKey, _ value: String) {
            _ = handover(key.service).write(key.account, value, "AllInOneIME: \(key.account)", "api.example.com", nil, savedAt)
        }
    }

    final class Mac {
        let actions = FakeActions()
        let keys = Keys()
        let folder = TestScratch.temporary("identity-finish-\(UUID().uuidString)", isDirectory: true)
        var record: URL { folder.appendingPathComponent(CleanupRecord.fileName) }
        var available = true
        var now = Date()
        var lines: [String] = []

        init() {
            keys.handOver(claude, secrets[0])
            keys.handOver(hosted, secrets[1])
            keys.handOver(replacedOpenAI, secrets[2])
        }

        deinit { try? FileManager.default.removeItem(at: folder) }

        func leaveRecord(handedOver: Bool = true) throws {
            var record = CleanupRecord()
            record.handedOver = handedOver
            record.bundleIDs = [oldIME, oldSettings]
            record.inputSource = oldIME
            record.defaultsDomains = [oldIME, oldSettings]
            actions.apps = ["/test/aside/0-AllInOneIME.app": oldIME, "/test/Applications/AllInOneIME Settings copy.app": oldSettings]
            record.apps = actions.apps.keys.sorted()
            actions.agents = ["com.example.watch"]
            record.launchAgents = [CleanupRecord.LaunchAgent(label: "com.example.watch", plist: "/test/LaunchAgents/watch.plist")]
            record.keychainGroup = oldGroup
            actions.items = [CleanupRecord.KeychainItem(service: APIKeys.service, account: "openai", synchronizable: true)]
            record.keychainItems = Array(actions.items)
            for (key, value) in [(claude, secrets[0]), (hosted, secrets[1])] {
                _ = keys.store(key.service).write(key.account, value, "AllInOneIME: \(key.account)", "api.example.com", nil, savedAt)
            }
            keys.unreadable = [claude.account, hosted.account]
            record.loginKeys = [claude, hosted]
            actions.caches = [cachePath]
            record.caches = [cachePath]
            try record.write(to: self.record)
        }

        var cachePath: String {
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/\(oldIME)").path
        }

        func finish() -> IdentityFinish {
            var finish = IdentityFinish(record: record, actions: actions, login: keys.login, handover: keys.handover,
                                        handoverAvailable: available, say: { [unowned self] in self.lines.append($0) })
            finish.now = { [unowned self] in self.now }
            return finish
        }

        func run() -> IdentityFinish.Outcome { finish().run() }
        func imported(_ key: LoginKey) -> String? { keys.store(key.service).read(key.account) }
        func handedOver(_ key: LoginKey) -> String? { keys.handover(key.service).read(key.account) }
        var noSecretLogged: Bool { !lines.contains { line in secrets.contains { line.contains($0) } } }
    }

    @Test func handoverItemsAreImportedAsThisIdentitysOwnThenDeleted() throws {
        let mac = Mac()
        #expect(mac.run() == .done(left: false))
        for (key, value) in [(claude, secrets[0]), (hosted, secrets[1]), (replacedOpenAI, secrets[2])] {
            #expect(mac.imported(key) == value && mac.handedOver(key) == nil, "\(key)")
            let attributes = try #require(mac.keys.store(key.service).attributes(key.account))
            #expect(attributes.label == "AllInOneIME: \(key.account)" && attributes.comment == "api.example.com")
            #expect(IdentityHandover.same(attributes.saved, savedAt))
        }
        #expect(mac.lines.contains { $0.contains("imported") && $0.contains("claude") } && mac.noSecretLogged)
        #expect(mac.run() == .done(left: false) && mac.imported(claude) == secrets[0])
    }

    @Test func aKeySavedSinceInThisVersionIsKept() {
        let mac = Mac()
        _ = mac.keys.store(claude.service).write(claude.account, "sk-test-saved-since", "AllInOneIME: claude", "", nil, Date())
        #expect(mac.run() == .done(left: false))
        #expect(mac.imported(claude) == "sk-test-saved-since" && mac.handedOver(claude) == nil)
    }

    @Test func anItemThisVersionCantReadIsNeverWrittenOver() {
        let mac = Mac()
        _ = mac.keys.store(claude.service).write(claude.account, "sk-test-someone-elses", "", "", nil, nil)
        mac.keys.unreadable = [claude.account]
        #expect(mac.run() == .done(left: true))
        mac.keys.unreadable = []
        #expect(mac.imported(claude) == "sk-test-someone-elses" && mac.handedOver(claude) == secrets[0])
        #expect(mac.imported(hosted) == secrets[1])
    }

    @Test func withoutTheAccessGroupNothingIsImported() {
        let mac = Mac()
        mac.available = false
        #expect(mac.run() == .done(left: false))
        #expect(mac.imported(claude) == nil && mac.handedOver(claude) == secrets[0])
    }

    @Test func theRecordsStepsAreDoneThenItsDeleted() throws {
        let mac = Mac()
        try mac.leaveRecord()
        #expect(mac.run() == .done(left: false))
        #expect(!FileManager.default.fileExists(atPath: mac.record.path))
        #expect(mac.actions.enabledSources == [Updater.bundleID] && mac.actions.domains.isEmpty && mac.actions.apps.isEmpty)
        #expect(mac.actions.agents.isEmpty && mac.actions.items.isEmpty && mac.actions.caches.isEmpty)
        mac.keys.unreadable = []
        for (key, value) in [(claude, secrets[0]), (hosted, secrets[1]), (replacedOpenAI, secrets[2])] {
            #expect(mac.imported(key) == value && mac.handedOver(key) == nil, "\(key)")
        }
        #expect(mac.noSecretLogged)
    }

    @Test func aRecordNotHandedOverYetIsWaitedFor() throws {
        let mac = Mac()
        try mac.leaveRecord(handedOver: false)
        #expect(mac.run() == .waiting)
        #expect(mac.actions.calls.isEmpty && mac.handedOver(replacedOpenAI) == secrets[2] && mac.imported(replacedOpenAI) == nil)
        mac.now = Date().addingTimeInterval(CleanupRecord.staleAfter + 60)
        #expect(mac.run() == .done(left: false))
        #expect(!FileManager.default.fileExists(atPath: mac.record.path) && mac.actions.enabledSources == [Updater.bundleID])
    }

    @Test func theOldInputSourceGoesOnlyOnceThisOneIsEnabled() throws {
        let mac = Mac()
        try mac.leaveRecord()
        mac.actions.enabledSources = [oldIME]
        #expect(mac.run() == .done(left: true))
        #expect(!mac.actions.calls.contains("disable \(oldIME)") && mac.actions.enabledSources == [oldIME])
        let record = try #require(try CleanupRecord.read(at: mac.record))
        #expect(record.inputSource == oldIME && record.handedOver)
        var rest = record
        rest.inputSource = nil
        #expect(rest.isEmpty && mac.actions.domains.isEmpty && mac.actions.caches.isEmpty)
        #expect(mac.lines.contains { $0.contains("\(oldIME) can't be used any more; its entry is kept only to be taken out once this one is added") })
        #expect(!mac.lines.contains { $0.contains("stays until") })
        #expect(mac.finish().waitsForInputSource)
        mac.keys.unreadable = []
        #expect(mac.imported(claude) == secrets[0] && mac.imported(hosted) == secrets[1])

        mac.actions.enabledSources.insert(Updater.bundleID)
        #expect(mac.run() == .done(left: false))
        #expect(mac.actions.calls.contains("disable \(oldIME)") && mac.actions.enabledSources == [Updater.bundleID])
        #expect(!FileManager.default.fileExists(atPath: mac.record.path) && !mac.finish().waitsForInputSource)
    }

    @Test func anOldInputSourceTheUserDidntHaveDoesntWait() throws {
        let mac = Mac()
        try mac.leaveRecord()
        mac.actions.enabledSources = []
        #expect(mac.run() == .done(left: false))
        #expect(mac.actions.calls.contains("disable \(oldIME)") && !FileManager.default.fileExists(atPath: mac.record.path))
    }

    @Test func onlyTheRecordsAppsCachesGo() throws {
        let mac = Mac()
        var record = CleanupRecord()
        record.handedOver = true
        record.bundleIDs = [oldIME]
        let caches = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches")
        record.caches = [caches.appendingPathComponent(oldIME).path, caches.appendingPathComponent("com.apple.Safari").path,
                         "/tmp/Caches/\(oldIME)", caches.appendingPathComponent(Updater.bundleID).path]
        try record.write(to: mac.record)
        #expect(mac.run() == .done(left: false))
        #expect(mac.actions.calls == ["cache \(caches.appendingPathComponent(oldIME).path)"], "\(mac.actions.calls)")
        #expect(!FileManager.default.fileExists(atPath: mac.record.path))
    }

    @Test func theInputSourceIsCheckedAsItself() {
        let state = Locked(initialState: InputSourceState(registered: true, enabled: true, bundleID: oldIME))
        let registered = Locked(initialState: 0)
        func registrations() -> Int { registered.withLock { $0 } }
        let check = InputSourceCheck(id: Updater.bundleID, state: { state.withLock { $0 } }, register: {
            registered.withLock { $0 += 1 }
            state.withLock {
                $0.bundleID = Updater.bundleID
                $0.enabled = false
            }
        })
        #expect(!check.isEnabled() && registrations() == 1)
        state.withLock { $0.enabled = true }
        #expect(check.isEnabled() && registrations() == 1)
        state.withLock { $0 = InputSourceState() }
        #expect(!check.isEnabled() && registrations() == 2)
        let stuck = InputSourceCheck(id: Updater.bundleID, state: { InputSourceState(registered: true, enabled: true, bundleID: oldIME) },
                                     register: {})
        #expect(!stuck.isEnabled())
        #expect(InputSourceState(registered: true, enabled: false, listed: true).added)
        #expect(InputSourceState(registered: true, enabled: true).isEnabled(as: Updater.bundleID))
    }

    @Test func aStepThatFailsStaysInTheRecordForTheNextLaunch() throws {
        let mac = Mac()
        try mac.leaveRecord()
        mac.actions.failing = [oldIME, "/test/aside/0-AllInOneIME.app"]
        mac.keys.failingDeletes = [hosted.account]
        #expect(mac.run() == .done(left: true))
        let record = try #require(try CleanupRecord.read(at: mac.record))
        #expect(record.handedOver && record.inputSource == oldIME && record.apps == ["/test/aside/0-AllInOneIME.app"])
        #expect(record.defaultsDomains.isEmpty && record.launchAgents.isEmpty && record.keychainItems.isEmpty)
        #expect(record.loginKeys == [hosted])
        #expect(try FileManager.default.attributesOfItem(atPath: mac.record.path)[.posixPermissions] as? Int == 0o600)
        #expect(mac.handedOver(hosted) == secrets[1] && mac.handedOver(claude) == nil)

        mac.actions.failing = []
        mac.keys.failingDeletes = []
        #expect(mac.run() == .done(left: false))
        #expect(!FileManager.default.fileExists(atPath: mac.record.path) && mac.actions.apps.isEmpty)
        mac.keys.unreadable = []
        #expect(mac.imported(hosted) == secrets[1] && mac.handedOver(hosted) == nil)
    }

    @Test func anOriginalSavedAgainSinceIsKept() throws {
        let mac = Mac()
        try mac.leaveRecord()
        _ = mac.keys.store(claude.service).write(claude.account, "sk-test-newer", "", "", nil, savedAt.addingTimeInterval(30))
        #expect(mac.run() == .done(left: false))
        mac.keys.unreadable = []
        #expect(mac.imported(claude) == "sk-test-newer" && mac.handedOver(claude) == nil)
    }

    @Test func nothingOfThisIdentitysIsEverRemoved() throws {
        let mac = Mac()
        var record = CleanupRecord()
        record.handedOver = true
        record.bundleIDs = [Updater.bundleID, Updater.settingsBundleID, oldIME]
        record.inputSource = Updater.bundleID
        record.defaultsDomains = [Updater.bundleID, "com.apple.HIToolbox"]
        mac.actions.apps = ["/test/Input Methods/AllInOneIME.app": Updater.bundleID, "/test/Applications/Other.app": "com.example.other"]
        record.apps = mac.actions.apps.keys.sorted()
        record.launchAgents = [CleanupRecord.LaunchAgent(label: "com.allinoneime.realtest-watch", plist: nil),
                               CleanupRecord.LaunchAgent(label: "org.example.agent", plist: nil)]
        record.keychainGroup = KeySync.accessGroup
        record.keychainItems = [CleanupRecord.KeychainItem(service: APIKeys.service, account: "openai", synchronizable: true)]
        try record.write(to: mac.record)
        #expect(mac.run() == .done(left: false))
        #expect(mac.actions.calls.isEmpty, "\(mac.actions.calls)")
        #expect(mac.actions.apps.count == 2 && !FileManager.default.fileExists(atPath: mac.record.path))

        record.keychainGroup = oldGroup
        record.apps = []
        try record.write(to: mac.record)
        mac.actions.entitled = []
        #expect(mac.run() == .done(left: false))
        #expect(mac.actions.calls.isEmpty && mac.lines.contains { $0.contains("isn't entitled to \(oldGroup)") })
    }

    @Test func aRecordThatCantBeReadIsDeleted() throws {
        let mac = Mac()
        try FileManager.default.createDirectory(at: mac.folder, withIntermediateDirectories: true)
        try Data("not a record".utf8).write(to: mac.record)
        #expect(mac.run() == .done(left: false))
        #expect(!FileManager.default.fileExists(atPath: mac.record.path) && mac.imported(claude) == secrets[0])
    }

    @Test func theMacsStepsOnFilesOfTheTestsOwn() throws {
        let folder = TestScratch.temporary("identity-cleanup-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let system = SystemIdentityCleanup()
        let app = folder.appendingPathComponent("Old.app")
        try FakeApp.make(app, id: oldIME, version: "0.7.1", build: "24", sign: false)
        #expect(system.bundleID(ofAppAt: app.path) == oldIME)
        #expect(system.removeApp(at: app.path) && system.bundleID(ofAppAt: app.path) == nil)

        let label = "com.example.allinoneime-tests.\(UUID().uuidString)"
        let plist = folder.appendingPathComponent("agent.plist"), other = folder.appendingPathComponent("other.plist")
        try (["Label": label] as NSDictionary).write(to: plist)
        try (["Label": "com.example.other"] as NSDictionary).write(to: other)
        #expect(system.removeLaunchAgent(CleanupRecord.LaunchAgent(label: label, plist: plist.path)))
        #expect(!FileManager.default.fileExists(atPath: plist.path))
        #expect(system.removeLaunchAgent(CleanupRecord.LaunchAgent(label: label, plist: other.path)))
        #expect(FileManager.default.fileExists(atPath: other.path))

        let domain = "com.allinoneime.tests.identity-finish.\(UUID().uuidString)"
        UserDefaults(suiteName: domain)?.set("value", forKey: "key")
        CFPreferencesAppSynchronize(domain as CFString)
        #expect(system.removeDefaultsDomain(domain))
        #expect(UserDefaults.standard.persistentDomain(forName: domain)?.isEmpty ?? true)
        #expect(!FileManager.default.fileExists(atPath: system.preferences.appendingPathComponent(domain + ".plist").path))
    }
}
