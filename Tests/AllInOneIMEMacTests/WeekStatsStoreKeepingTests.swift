import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMEMac

@Suite(.serialized)
struct WeekStatsStoreKeepingTests {
    private static func calendar() -> Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        result.firstWeekday = 2
        return result
    }

    private static let instant = calendar().date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 12))!

    private static func tempRoot() throws -> URL {
        let root = TestScratch.temporary("week-stats-keeping-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private static func store(_ root: URL, _ keychain: SecretStore) -> WeekStatsStore {
        WeekStatsStore(applicationSupportDirectory: root, now: { instant }, calendar: calendar(), keychain: keychain)
    }

    private final class Refusing: @unchecked Sendable {
        var refusesReads = false
        var refusesWrites = false
        var refusesDeletes = false
        private(set) var keychain = APIKeys.Keychain.inMemory()
        private let inside: @Sendable (String) -> String?

        init() {
            let (read, write, delete) = (keychain.read, keychain.write, keychain.delete)
            inside = read
            keychain.read = { [unowned self] account in refusesReads ? nil : read(account) }
            keychain.reading = { [unowned self] account in
                if refusesReads { throw APIKeys.KeychainError(status: -25308) }
                return read(account)
            }
            keychain.write = { [unowned self] account, key, label, comment, ending, saved in
                refusesWrites ? .failed(-25308) : write(account, key, label, comment, ending, saved)
            }
            keychain.delete = { [unowned self] account in refusesDeletes ? .failed(-25244) : delete(account) }
        }

        var salt: Data? { inside(WeekStatsStore.saltAccount).flatMap { Data(base64Encoded: $0) } }
    }

    private static func object(_ data: Data) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private static func object(_ file: URL) throws -> [String: Any] {
        try object(Data(contentsOf: file))
    }

    private static func apps(_ file: URL) throws -> [String]? {
        try apps(object(file))
    }

    private static func apps(_ object: [String: Any]) -> [String]? {
        (object["days"] as? [String: [String: Any]])?["2026-11-10"]?["apps"] as? [String]
    }

    private static func firstBuildsFile(_ root: URL, salt: Data) throws -> (file: URL, app: [String]) {
        let probe = WeekStats(now: { instant }, calendar: calendar(), salt: salt)
        probe.recordCommand(id: "x", source: .builtIn, bundleID: "com.example.editor", usedAI: false)
        let app = try #require(apps(object(probe.serializedData())))
        let file = root.appendingPathComponent("AllInOneIME/usage.json")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("""
        {"days":{"2026-11-10":{"apps":["\(app[0])"],"commands":{"foo":{"ai":1,"runs":3,"source":"own"}}}},\
        "salt":"\(salt.base64EncodedString())","since":"2026-11-10","version":1}
        """.utf8).write(to: file)
        return (file, app)
    }

    private static func logged(_ body: () async throws -> Void) async rethrows -> [String] {
        let heard = Locked<[String]>(initialState: [])
        let stop = CoreLog.listen { message in
            if message.hasPrefix("week stats:") { heard.withLock { $0.append(message) } }
        }
        defer { stop() }
        try await body()
        return heard.withLock { $0 }
    }

    @Test func theSaltIsInTheKeychainNeverInTheFile() async throws {
        let root = try Self.tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let keychain = APIKeys.Keychain.inMemory()
        let store = Self.store(root, keychain)
        store.stats.recordCommand(id: "improve", source: .builtIn, bundleID: "com.private.editor", usedAI: true)
        try await store.flush()

        let kept = try #require(keychain.read(WeekStatsStore.saltAccount))
        #expect(Data(base64Encoded: kept) == store.stats.salt)
        let file = try String(contentsOf: store.fileURL, encoding: .utf8)
        #expect(!file.contains(kept))
        #expect(!file.contains("\"salt\""))
        #expect(!file.contains("com.private.editor"))

        let again = Self.store(root, keychain)
        #expect(again.stats.salt == store.stats.salt)
        #expect(again.stats.snapshot(for: .current).distinctAppCount == 1, "the apps' hashes read back, by the same salt")

        let lost = Self.store(root, .inMemory())
        #expect(lost.stats.snapshot(for: .current).distinctAppCount == 0, "the salt gone: the apps start again")
        #expect(lost.stats.snapshot(for: .current).commandCount == 1)

        try await store.clearHistory()
        #expect(keychain.read(WeekStatsStore.saltAccount) == nil)
        #expect(!FileManager.default.fileExists(atPath: store.fileURL.path))
    }

    @Test func aCountJustAfterForgetAllIsKeptAndWritten() async throws {
        let root = try Self.tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let keychain = APIKeys.Keychain.inMemory()
        let store = Self.store(root, keychain)
        store.stats.recordCommand(id: "before", source: .builtIn, bundleID: "com.example.a", usedAI: false)
        try await store.flush()

        store.writes.suspend()
        let clearing = Task { try await store.clearHistory() }
        let deadline = Date().addingTimeInterval(5)
        while store.stats.snapshot(for: .current).commandCount > 0, Date() < deadline {
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        #expect(store.stats.snapshot(for: .current).commandCount == 0, "forgotten when asked, not when the queue gets to it")
        store.stats.recordCommand(id: "after", source: .builtIn, bundleID: "com.example.b", usedAI: false)
        store.writes.resume()
        try await clearing.value

        #expect(store.stats.snapshot(for: .current).topCommands.map(\.id) == ["after"])
        let file = try String(contentsOf: store.fileURL, encoding: .utf8)
        #expect(file.contains("after") && !file.contains("before"), "written by the clearing, no other count needed")
        #expect(Self.store(root, keychain).stats.snapshot(for: .current).topCommands.map(\.id) == ["after"])
        #expect(Self.store(root, keychain).stats.snapshot(for: .current).distinctAppCount == 1)
    }

    @Test func forgetAllForgetsAtTheClickAndACountBeforeItsFileIsKept() async throws {
        let root = try Self.tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let keychain = APIKeys.Keychain.inMemory()
        let store = Self.store(root, keychain)
        store.stats.recordCommand(id: "before", source: .builtIn, bundleID: "com.example.a", usedAI: false)
        try await store.flush()
        let oldSalt = store.stats.salt

        store.writes.suspend()
        store.forgetAll()
        #expect(store.stats.snapshot(for: .current).commandCount == 0, "forgotten at the click, nothing awaited")
        #expect(store.stats.salt != oldSalt)
        store.stats.recordCommand(id: "after", source: .builtIn, bundleID: "com.example.b", usedAI: false)
        store.writes.resume()
        try await store.flush()

        let file = try String(contentsOf: store.fileURL, encoding: .utf8)
        #expect(file.contains("after") && !file.contains("before"))
        #expect(keychain.read(WeekStatsStore.saltAccount).flatMap { Data(base64Encoded: $0) } == store.stats.salt)
        let again = Self.store(root, keychain).stats.snapshot(for: .current)
        #expect(again.topCommands.map(\.id) == ["after"])
        #expect(again.distinctAppCount == 1)
    }

    @Test func aFileOfTheFirstBuildsKeepsItsCountsAndItsSaltMovesToTheKeychain() async throws {
        let root = try Self.tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let salt = Data((0..<32).map { UInt8(255 - $0) })
        let probe = WeekStats(now: { Self.instant }, calendar: Self.calendar(), salt: salt)
        probe.recordCommand(id: "x", source: .builtIn, bundleID: "com.example.editor", usedAI: false)
        let probed = try #require(JSONSerialization.jsonObject(with: probe.serializedData()) as? [String: Any])
        let app = try #require(((probed["days"] as? [String: [String: Any]])?["2026-11-10"]?["apps"] as? [String])?.first)
        let file = root.appendingPathComponent("AllInOneIME/usage.json")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("""
        {"days":{"2026-11-09":{"apps":["\(app)"],"charactersTyped":40,"clipboardPastes":2,\
        "commands":{"bar":{"ai":0,"runs":1,"source":"plugin"},"foo":{"ai":1,"runs":3,"source":"own"}}}},\
        "salt":"\(salt.base64EncodedString())","since":"2026-11-09","version":1}
        """.utf8).write(to: file)

        let keychain = APIKeys.Keychain.inMemory()
        let store = Self.store(root, keychain)
        let week = store.stats.snapshot(for: .current)
        #expect(week.commandCount == 4)
        #expect(week.topCommands.map { "\($0.id)/\($0.source)/\($0.count)" } == ["foo/own/3", "bar/plugin/1"])
        #expect(week.aiCommandCount == 1)
        #expect(week.distinctAppCount == 1)
        #expect(week.clipboardPasteCount == 2 && week.charactersTyped == 40)
        #expect(store.stats.salt == salt)

        try await store.flush()
        let written = try String(contentsOf: file, encoding: .utf8)
        #expect(!written.contains("\"salt\"") && !written.contains(salt.base64EncodedString()))
        #expect(written.contains("\"version\":2"))
        #expect(keychain.read(WeekStatsStore.saltAccount).flatMap { Data(base64Encoded: $0) } == salt)
        let again = Self.store(root, keychain)
        #expect(again.stats.snapshot(for: .current) == week)
        again.stats.recordCommand(id: "foo", source: .own, bundleID: "com.example.editor", usedAI: false)
        #expect(again.stats.snapshot(for: .current).distinctAppCount == 1, "the same app")
    }

    @Test func aFileOfTheFirstBuildsKeepsItsSaltInItUntilTheKeychainTakesIt() async throws {
        let root = try Self.tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let salt = Data((0..<32).map { UInt8(255 - $0) })
        let (file, app) = try Self.firstBuildsFile(root, salt: salt)

        let refusing = Refusing()
        refusing.refusesWrites = true
        let store = Self.store(root, refusing.keychain)
        #expect(store.stats.snapshot(for: .current).distinctAppCount == 1)
        let heard = try await Self.logged { try await store.flush() }
        #expect(heard.contains { $0.contains("didn't keep the apps' salt") }, "\(heard)")
        #expect(refusing.salt == nil)
        let written = try Self.object(file)
        #expect(written["version"] as? Int == 2)
        #expect(written["salt"] as? String == salt.base64EncodedString(), "the salt stays in the file")
        #expect(try Self.apps(file) == app)

        let restarted = Self.store(root, refusing.keychain)
        #expect(restarted.stats.salt == salt)
        #expect(restarted.stats.snapshot(for: .current).distinctAppCount == 1, "the app count kept after a restart")
        #expect(restarted.stats.snapshot(for: .current).commandCount == 3)
        try await restarted.flush()
        #expect(try Self.object(file)["salt"] as? String == salt.base64EncodedString())

        refusing.refusesWrites = false
        let taken = Self.store(root, refusing.keychain)
        try await taken.flush()
        #expect(refusing.salt == salt)
        #expect(try Self.object(file)["salt"] == nil, "out of the file once the keychain has it")
        #expect(try Self.apps(file) == app)
        let again = Self.store(root, refusing.keychain)
        #expect(again.stats.snapshot(for: .current).distinctAppCount == 1)
        again.stats.recordCommand(id: "foo", source: .own, bundleID: "com.example.editor", usedAI: false)
        #expect(again.stats.snapshot(for: .current).distinctAppCount == 1, "the same app")
    }

    @Test func aFileOfTheFirstBuildsKeepsItsAppsWhenTheKeychainCantBeReadNorWritten() async throws {
        let root = try Self.tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let salt = Data((0..<32).map { UInt8(255 - $0) })
        let (file, app) = try Self.firstBuildsFile(root, salt: salt)

        let refusing = Refusing()
        try #require(refusing.keychain.write(WeekStatsStore.saltAccount, Data(repeating: 9, count: 32).base64EncodedString(),
                                             "", "", nil, nil) == .ok)
        (refusing.refusesReads, refusing.refusesWrites) = (true, true)
        for _ in 0..<2 {
            let store = Self.store(root, refusing.keychain)
            #expect(store.stats.snapshot(for: .current).distinctAppCount == 1)
            store.stats.recordCommand(id: "y", source: .builtIn, bundleID: "com.example.other", usedAI: false)
            try await store.flush()
            #expect(try Self.object(file)["salt"] as? String == salt.base64EncodedString())
            #expect(try Self.apps(file) == app)
        }
        (refusing.refusesReads, refusing.refusesWrites) = (false, false)
        let recovered = Self.store(root, refusing.keychain)
        #expect(recovered.stats.snapshot(for: .current).distinctAppCount == 1)
        try await recovered.flush()
        #expect(refusing.salt == salt, "the file's salt, in place of the one there")
        #expect(try Self.object(file)["salt"] == nil)
        #expect(Self.store(root, refusing.keychain).stats.snapshot(for: .current).distinctAppCount == 1)
    }

    @Test func aFileThatCantBeReadIsKeptAsideNeverWrittenOver() async throws {
        let root = try Self.tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appendingPathComponent("AllInOneIME")
        let file = folder.appendingPathComponent("usage.json")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let broken = Data(#"{"version":2,"days":{"2026-11-10":{"commands":7}}}"#.utf8)
        let later = Data(#"{"version":3,"days":{"2026-11-10":{"commands":{"own":{"sig":{"runs":5,"ai":0}}}}}}"#.utf8)
        let keychain = APIKeys.Keychain.inMemory()

        try broken.write(to: file)
        var store: WeekStatsStore?
        let heard = await Self.logged { store = Self.store(root, keychain) }
        let first = folder.appendingPathComponent("usage.json.unreadable-2026-11-10")
        #expect(try Data(contentsOf: first) == broken)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(heard.contains { $0.contains("couldn't be read") && $0.contains("usage.json.unreadable-2026-11-10") }, "\(heard)")
        let counting = try #require(store)
        #expect(counting.stats.snapshot(for: .current).commandCount == 0)
        counting.stats.recordCommand(id: "improve", source: .builtIn, bundleID: nil, usedAI: true)
        try await counting.flush()
        #expect(try String(contentsOf: file, encoding: .utf8).contains("improve"))
        #expect(try Data(contentsOf: first) == broken)

        try later.write(to: file)
        let heardLater = await Self.logged { store = Self.store(root, keychain) }
        let second = folder.appendingPathComponent("usage.json.unreadable-2026-11-10-2")
        #expect(try Data(contentsOf: second) == later)
        #expect(heardLater.contains { $0.contains("a later version's") && $0.contains("usage.json.unreadable-2026-11-10-2") }, "\(heardLater)")

        try await #require(store).clearHistory()
        let left = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(left.isEmpty, "\(left)")
    }

    @Test func aSaltTheKeychainCantReadLosesNoApp() async throws {
        let root = try Self.tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let refusing = Refusing()
        let store = Self.store(root, refusing.keychain)
        store.stats.recordCommand(id: "improve", source: .builtIn, bundleID: "com.example.a", usedAI: true)
        store.stats.recordCommand(id: "sig", source: .own, bundleID: "com.example.b", usedAI: false)
        try await store.flush()
        let salt = try #require(refusing.salt)
        let (check, apps) = try (Self.object(store.fileURL)["saltCheck"] as? String, Self.apps(store.fileURL))
        #expect(check != nil && apps?.count == 2)

        refusing.refusesReads = true
        var unread: WeekStatsStore?
        let heard = await Self.logged { unread = Self.store(root, refusing.keychain) }
        #expect(heard.contains { $0.contains("couldn't read the apps' salt") && $0.contains("-25308") }, "\(heard)")
        let reading = try #require(unread)
        #expect(!reading.stats.countsApps)
        #expect(reading.stats.snapshot(for: .current).distinctAppCount == 2, "the apps counted are kept")
        reading.stats.recordCommand(id: "improve", source: .builtIn, bundleID: "com.example.c", usedAI: true)
        #expect(reading.stats.snapshot(for: .current).distinctAppCount == 2, "none counted this run")
        try await reading.flush()
        let written = try Self.object(reading.fileURL)
        #expect(written["saltCheck"] as? String == check)
        #expect(written["salt"] == nil)
        #expect(try Self.apps(reading.fileURL) == apps)
        #expect(refusing.salt == salt, "neither written over nor deleted")

        let restarted = Self.store(root, refusing.keychain)
        #expect(restarted.stats.snapshot(for: .current).distinctAppCount == 2)
        refusing.refusesReads = false
        let again = Self.store(root, refusing.keychain)
        #expect(again.stats.salt == salt)
        #expect(again.stats.snapshot(for: .current).distinctAppCount == 2)
        #expect(again.stats.snapshot(for: .current).commandCount == 3)
        again.stats.recordCommand(id: "sig", source: .own, bundleID: "com.example.a", usedAI: false)
        #expect(again.stats.snapshot(for: .current).distinctAppCount == 2, "the same app, by the same salt")
    }

    @Test func forgetAllForgetsASaltTheKeychainCantRead() async throws {
        let root = try Self.tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let refusing = Refusing()
        let store = Self.store(root, refusing.keychain)
        store.stats.recordCommand(id: "improve", source: .builtIn, bundleID: "com.example.a", usedAI: true)
        try await store.flush()

        refusing.refusesReads = true
        let unread = Self.store(root, refusing.keychain)
        try await unread.clearHistory()
        #expect(refusing.salt == nil)
        #expect(!FileManager.default.fileExists(atPath: unread.fileURL.path))
        unread.stats.recordCommand(id: "sig", source: .own, bundleID: "com.example.b", usedAI: false)
        try await unread.flush()
        #expect(refusing.salt == unread.stats.salt)
        #expect(try Self.object(unread.fileURL)["salt"] == nil)
        #expect(unread.stats.snapshot(for: .current).distinctAppCount == 0)
    }

    @Test func aSaltTheKeychainRefusesCountsNoMoreAppsAndIsTriedAgain() async throws {
        let root = try Self.tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let refusing = Refusing()
        refusing.refusesWrites = true
        let store = Self.store(root, refusing.keychain)
        store.stats.recordCommand(id: "improve", source: .builtIn, bundleID: "com.example.a", usedAI: true)
        let heard = try await Self.logged { try await store.flush() }
        #expect(heard.contains { $0.contains("didn't keep the apps' salt") && $0.contains("-25308") }, "\(heard)")
        #expect(refusing.keychain.read(WeekStatsStore.saltAccount) == nil)
        #expect(!store.stats.countsApps)
        store.stats.recordCommand(id: "improve", source: .builtIn, bundleID: "com.example.b", usedAI: true)
        #expect(store.stats.snapshot(for: .current).distinctAppCount == 1, "no app counted once the salt can't be kept")
        #expect(store.stats.snapshot(for: .current).commandCount == 2)
        let heardAgain = try await Self.logged { try await store.flush() }
        #expect(heardAgain.isEmpty, "logged once: \(heardAgain)")
        #expect(try String(contentsOf: store.fileURL, encoding: .utf8).contains("improve"))

        refusing.refusesWrites = false
        store.stats.recordCommand(id: "sig", source: .own, bundleID: "com.example.c", usedAI: false)
        try await store.flush()
        #expect(refusing.keychain.read(WeekStatsStore.saltAccount).flatMap { Data(base64Encoded: $0) } == store.stats.salt)
        #expect(!store.stats.countsApps, "for the rest of the run")
        let again = Self.store(root, refusing.keychain).stats.snapshot(for: .current)
        #expect(again.commandCount == 3)
        #expect(again.distinctAppCount == 1)
    }

    @Test func forgetAllLeavesNoOldSaltWhenTheNewOneIsRefused() async throws {
        let root = try Self.tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let refusing = Refusing()
        let store = Self.store(root, refusing.keychain)
        store.stats.recordCommand(id: "before", source: .builtIn, bundleID: "com.example.a", usedAI: false)
        try await store.flush()
        #expect(refusing.keychain.read(WeekStatsStore.saltAccount) != nil)

        refusing.refusesWrites = true
        store.writes.suspend()
        store.forgetAll()
        store.stats.recordCommand(id: "after", source: .builtIn, bundleID: "com.example.b", usedAI: false)
        store.writes.resume()
        let heard = try await Self.logged { try await store.flush() }
        #expect(heard.contains { $0.contains("didn't keep the apps' salt") }, "\(heard)")
        #expect(refusing.keychain.read(WeekStatsStore.saltAccount) == nil, "the old salt is gone")
        #expect(try String(contentsOf: store.fileURL, encoding: .utf8).contains("after"))
    }

    @Test func aSaltTheKeychainWontDeleteIsLoggedAndTheFileGoesAllTheSame() async throws {
        let root = try Self.tempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let refusing = Refusing()
        let store = Self.store(root, refusing.keychain)
        store.stats.recordCommand(id: "improve", source: .builtIn, bundleID: "com.example.a", usedAI: true)
        try await store.flush()

        refusing.refusesDeletes = true
        let heard = try await Self.logged { try await store.clearHistory() }
        #expect(!FileManager.default.fileExists(atPath: store.fileURL.path))
        #expect(heard.contains { $0.contains("didn't delete the apps' salt") && $0.contains("-25244") }, "\(heard)")
        #expect(refusing.keychain.read(WeekStatsStore.saltAccount) != nil)

        refusing.refusesDeletes = false
        try await store.clearHistory()
        #expect(refusing.keychain.read(WeekStatsStore.saltAccount) == nil)
        #expect(!FileManager.default.fileExists(atPath: store.fileURL.path))
    }
}
