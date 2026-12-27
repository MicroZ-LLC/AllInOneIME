import AllInOneIMECore
import Foundation

public final class WeekStatsStore: @unchecked Sendable {
    public static var defaultURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/AllInOneIME/usage.json")
    }

    public let stats: WeekStats
    public let fileURL: URL
    public static let delay: TimeInterval = 2

    public static let saltService = "AllInOneIME week stats"
    static let saltAccount = "salt"

    public static var saltKeychain: SecretStore {
        APIKeys.Keychain.processIsEntitled
            ? .dataProtection(group: KeySync.accessGroup, service: saltService, synchronizable: false)
            : .legacyKeychain(service: saltService, asking: false)
    }

    static let log = CoreLog(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "ime")

    private let keychain: SecretStore
    let writes = DispatchQueue(label: "com.allinoneime.week-stats", qos: .utility)
    private let state = Locked(initialState: (dirty: false, scheduled: false))
    private var keptSalt: Data?
    private var refusedSalt: Data?
    private var mayWrite = true

    public convenience init() {
        self.init(
            applicationSupportDirectory: FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support"), keychain: Self.saltKeychain)
    }

    public init(
        applicationSupportDirectory: URL, now: @escaping () -> Date = { Platform.current.clock.now },
        calendar: Calendar = WeekStats.defaultCalendar(), keychain: SecretStore = .inMemory()
    ) {
        fileURL = applicationSupportDirectory.appendingPathComponent("AllInOneIME/usage.json")
        self.keychain = keychain
        var salt: Data?
        var unread: Error?
        do {
            salt = try keychain.readKey(Self.saltAccount).flatMap { Data(base64Encoded: $0) }.flatMap { $0.count == 32 ? $0 : nil }
        } catch {
            unread = error
        }
        keptSalt = salt
        stats = WeekStats(now: now, calendar: calendar, salt: salt)
        if let unread {
            stats.saltUnread()
            let code = (unread as? APIKeys.KeychainError).map { "\($0.status)" } ?? String(describing: type(of: unread))
            Self.log.error(
                "week stats: the keychain couldn't read the apps' salt (\(code)): the apps counted before are kept as they are, none is counted until the input method starts again"
            )
        }
        var again = false
        if FileManager.default.fileExists(atPath: fileURL.path) {
            do {
                again = try stats.restore(from: Data(contentsOf: fileURL))
            } catch {
                setAside(error, day: WeekStats.key(now(), calendar: calendar))
            }
        }
        stats.changed = { [weak self] in self?.scheduleWrite() }
        if again { scheduleWrite() }
    }

    private func setAside(_ error: Error, day: String) {
        let folder = fileURL.deletingLastPathComponent(), name = Self.asidePrefix + day
        var (aside, number) = (folder.appendingPathComponent(name), 1)
        while FileManager.default.fileExists(atPath: aside.path) {
            number += 1
            aside = folder.appendingPathComponent("\(name)-\(number)")
        }
        let why = error is WeekStats.LaterVersion ? "a later version's" : String(describing: type(of: error))
        do {
            try FileManager.default.moveItem(at: fileURL, to: aside)
            Self.log.error("week stats: usage.json couldn't be read (\(why)): kept as \(aside.lastPathComponent), counting starts again")
        } catch {
            mayWrite = false
            Self.log.error(
                "week stats: usage.json couldn't be read (\(why)) nor kept aside (\(String(describing: type(of: error)))): not written over, nothing counted is kept this run"
            )
        }
    }

    static let asidePrefix = "usage.json.unreadable-"

    public func flush() async throws {
        try await onWrites { try self.writeIfChanged() }
    }

    public func flushNow() {
        writes.sync { try? writeIfChanged() }
    }

    public func forgetAll() {
        stats.clearHistory()
        writes.async { [self] in
            do {
                try writeIfChanged(forgetting: true)
            } catch {
                Self.log.error(
                    "week stats: usage.json couldn't be deleted or written after Forget All (\(String(describing: type(of: error))))")
            }
        }
    }

    public func clearHistory() async throws {
        forgetAll()
        try await flush()
    }

    private func onWrites(_ body: @escaping @Sendable () throws -> Void) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            writes.async {
                do {
                    try body()
                    done.resume()
                } catch {
                    done.resume(throwing: error)
                }
            }
        }
    }

    private func scheduleWrite() {
        let start = state.withLock { state -> Bool in
            state.dirty = true
            defer { state.scheduled = true }
            return !state.scheduled
        }
        guard start else { return }
        writes.asyncAfter(deadline: .now() + Self.delay) { [weak self] in
            guard let self else { return }
            self.state.withLock { $0.scheduled = false }
            try? self.writeIfChanged()
        }
    }

    private func writeIfChanged(forgetting: Bool = false) throws {
        guard
            state.withLock({ state -> Bool in
                defer { state.dirty = false }
                return state.dirty
            }) || forgetting
        else { return }
        guard mayWrite || forgetting else { return }
        do {
            let (kept, salt) = try stats.kept()
            if forgetting {
                mayWrite = true
                removeSetAside()
            }
            guard var data = kept else {
                forgetSalt(always: forgetting)
                if FileManager.default.fileExists(atPath: fileURL.path) { try FileManager.default.removeItem(at: fileURL) }
                return
            }
            if let salt {
                if keptSalt != salt { keep(salt) }
                if keptSalt == salt, stats.keptApart(salt), let without = try stats.kept().data { data = without }
            }
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Platform.current.files.writePrivate(data, to: fileURL)
        } catch {
            state.withLock { $0.dirty = true }
            throw error
        }
    }

    private func keep(_ salt: Data) {
        let status = keychain.write(
            Self.saltAccount, salt.base64EncodedString(), Self.saltService,
            "The salt of this Mac's week stats (apps are counted as its hashes); never synced", nil, nil)
        guard status != .ok else {
            keptSalt = salt
            return
        }
        stats.countsApps = false
        if refusedSalt != salt {
            refusedSalt = salt
            Self.log.error(
                "week stats: the keychain didn't keep the apps' salt (\(status.code)): the apps aren't counted until the input method starts again"
            )
        }
        forgetSalt(always: false)
    }

    private func forgetSalt(always: Bool) {
        guard keptSalt != nil || always else { return }
        let status = keychain.delete(Self.saltAccount)
        if status == .ok || status == .notFound {
            keptSalt = nil
        } else {
            Self.log.error("week stats: the keychain didn't delete the apps' salt (\(status.code))")
        }
    }

    private func removeSetAside() {
        let folder = fileURL.deletingLastPathComponent()
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return }
        for name in names where name.hasPrefix(Self.asidePrefix) {
            do {
                try FileManager.default.removeItem(at: folder.appendingPathComponent(name))
            } catch {
                Self.log.error("week stats: \(name) couldn't be deleted (\(String(describing: type(of: error))))")
            }
        }
    }
}
