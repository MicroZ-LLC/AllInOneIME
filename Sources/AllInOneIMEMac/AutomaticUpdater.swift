import AllInOneIMECore
import Foundation

public enum AutomaticUpdateKeys {
    public static let number = "updateShareNumber"
    public static let told = "updateToldAutomatic"
    public static let attempts = "updateAttempts"
    public static let installing = "updateInstallingItself"
    public static let updated = "updateUpdatedItself"
}

@MainActor
public final class AutomaticUpdater<Staged> {
    public var defaults: UserDefaults
    public var config: () -> Config? = { nil }
    public var now: () -> Date = Date.init
    public var uptime: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    public var inPlace: () -> Bool = { false }
    public var offer: () -> UpdateManifest? = { nil }
    public var quiet: () -> UpdateQuiet? = { nil }
    public var stage: (UpdateManifest) async throws -> Staged
    public var discard: (Staged) -> Void = { _ in }
    public var install: (Staged, UpdateManifest) throws -> Void = { _, _ in }
    private var staged: (manifest: UpdateManifest, value: Staged)?
    private var stepping = false
    private var installed = false

    public init(defaults: UserDefaults = .standard, stage: @escaping (UpdateManifest) async throws -> Staged) {
        self.defaults = defaults
        self.stage = stage
    }

    public func includes(_ manifest: UpdateManifest) -> Bool {
        UpdateShare.includes(manifest.share, version: manifest.version, number: number())
    }

    public func mayInstall(_ manifest: UpdateManifest) -> Bool {
        let date = now()
        if let told, told > date { defaults.set(date, forKey: AutomaticUpdateKeys.told) }
        return facts(manifest).mayInstall(now: date)
    }

    public func reminds(_ manifest: UpdateManifest) -> Bool { facts(manifest).reminds }

    public func step() async {
        guard !stepping, !installed, let manifest = offer(), mayInstall(manifest) else { return }
        stepping = true
        defer { stepping = false }
        if let held = staged, held.manifest != manifest { discardHeld() }
        if staged == nil {
            do {
                staged = (manifest, try await stage(manifest))
            } catch {
                if !Task.isCancelled { failed(manifest.version, error) }
                return
            }
        }
        guard !Task.isCancelled else { return discardHeld() }
        guard let held = staged, offer() == held.manifest, mayInstall(held.manifest),
              quiet()?.isQuiet(now: uptime()) == true else { return }
        installHeld(held.value, held.manifest)
    }

    public func discardHeld() {
        guard !installed, let held = staged else { return }
        staged = nil
        discard(held.value)
    }

    private func installHeld(_ value: Staged, _ manifest: UpdateManifest) {
        record(manifest.version, counts: true)
        defaults.set(manifest.version, forKey: AutomaticUpdateKeys.installing)
        do {
            try install(value, manifest)
            installed = true
        } catch {
            discard(value)
            staged = nil
            defaults.removeObject(forKey: AutomaticUpdateKeys.installing)
        }
    }

    public func failed(_ version: String, _ error: Error) {
        switch error as? UpdateError {
        case .unreachable, .http, .cancelled: record(version, counts: false)
        default: record(version, counts: true)
        }
    }

    public func started(running version: String) {
        guard let installing = defaults.string(forKey: AutomaticUpdateKeys.installing) else { return }
        if installing == version { defaults.set(version, forKey: AutomaticUpdateKeys.updated) }
        defaults.removeObject(forKey: AutomaticUpdateKeys.installing)
    }

    public func takeNotice() -> String? {
        if let version = defaults.string(forKey: AutomaticUpdateKeys.updated) {
            defaults.removeObject(forKey: AutomaticUpdateKeys.updated)
            return tr("AllInOneIME 已自动更新到 \(version)。更新内容：设置 →「通用」。",
                      "AllInOneIME updated itself to \(version). Release notes: Settings → General.")
        }
        guard enabled, inPlace(), told == nil else { return nil }
        defaults.set(now(), forKey: AutomaticUpdateKeys.told)
        return tr("AllInOneIME 以后会在你不打字的时候自己安装更新。想关掉：设置 →「通用」。",
                  "AllInOneIME now installs its updates by itself, while you aren't typing. To turn that off: Settings → General.")
    }

    public func tellAgain() {
        defaults.removeObject(forKey: AutomaticUpdateKeys.told)
    }

    private var enabled: Bool { config().map { $0.checkForUpdates && $0.installsUpdates } ?? false }

    private var told: Date? { defaults.object(forKey: AutomaticUpdateKeys.told) as? Date }

    private var attempts: UpdateAttempts? {
        defaults.data(forKey: AutomaticUpdateKeys.attempts).flatMap { try? JSONDecoder().decode(UpdateAttempts.self, from: $0) }
    }

    private func record(_ version: String, counts: Bool) {
        let next = UpdateAttempts.adding(version, to: attempts, counts: counts, now: now())
        defaults.set(try? JSONEncoder().encode(next), forKey: AutomaticUpdateKeys.attempts)
    }

    private func number() -> String {
        if let number = defaults.string(forKey: AutomaticUpdateKeys.number) { return number }
        let number = UUID().uuidString
        defaults.set(number, forKey: AutomaticUpdateKeys.number)
        return number
    }

    private func facts(_ manifest: UpdateManifest) -> AutomaticUpdate {
        AutomaticUpdate(version: manifest.version, share: manifest.share, number: number(), enabled: enabled,
                        inPlace: inPlace(), told: told, attempts: attempts)
    }
}
