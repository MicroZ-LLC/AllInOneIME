import AllInOneIMECore
import Foundation

public struct UpdateNotice: Equatable, Sendable {
    public enum Kind: String, Sendable {
        case available
        case failed
    }

    public var kind: Kind
    public var version: String
    public var title: String
    public var body: String

    public init(kind: Kind, version: String, title: String, body: String) {
        self.kind = kind
        self.version = version
        self.title = title
        self.body = body
    }

    public static func available(_ manifest: UpdateManifest) -> UpdateNotice {
        UpdateNotice(kind: .available, version: manifest.version,
                     title: tr("AllInOneIME \(manifest.version) 可以更新了", "AllInOneIME \(manifest.version) is available"),
                     body: summary(of: manifest, language: UIText.language)
                         ?? tr("现在更新，获得最新的修正。", "Update now to get the latest fixes."))
    }

    public static func failed(_ version: String) -> UpdateNotice {
        UpdateNotice(kind: .failed, version: version, title: tr("没能更新到 \(version)", "Couldn't update to \(version)"),
                     body: tr("点这里在 设置 →「通用」里看原因。", "Click to see why in Settings → General."))
    }

    public static func summary(of manifest: UpdateManifest, language: String) -> String? {
        for code in [language, InterfaceLanguage.Tag(language).language] {
            if let text = manifest.summary?[code]?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty { return text }
        }
        return nil
    }
}

public enum UpdateNoticePermission: Sendable {
    case notAsked
    case allowed
    case denied
}

public enum UpdateNoticeAction: String, Sendable {
    case open
    case update
    case dontShowAgain
}

@MainActor
public protocol UpdateNoticePoster: AnyObject {
    func permission() async -> UpdateNoticePermission
    func askPermission() async -> Bool
    func post(_ notice: UpdateNotice) async
    func withdraw(_ kinds: [UpdateNotice.Kind], _ version: String)
}

@MainActor
public final class UpdateNotifier {
    public static let notifiedKey = "updateLastNotified"
    public static let installingKey = "updateInstallingFromNotice"
    public static let reminderKey = "updateReminder"
    public static let offersBetaKey = "updateManifestIsBeta"
    public static let failedBetasKey = "updateFailedBetas"

    public var poster: any UpdateNoticePoster
    public var defaults: UserDefaults
    public var config: () -> Config?
    public var turnOff: () throws -> Void
    public var install: () -> String?
    public var openAbout: () -> Void
    public var now: () -> Date = Date.init
    private var posting: Int?
    private var forgotten = 0, failedBetasForgotten = 0

    public init(poster: any UpdateNoticePoster, defaults: UserDefaults = .standard, configURL: URL = Config.defaultURL) {
        self.poster = poster
        self.defaults = defaults
        config = { try? Config.load(from: configURL) }
        turnOff = { try Config.change(at: configURL) { $0.notifiesUpdates = false } }
        install = { nil }
        openAbout = {}
    }

    public var lastNotified: String? { defaults.string(forKey: Self.notifiedKey) }

    private var failedBetas: [String] { defaults.stringArray(forKey: Self.failedBetasKey) ?? [] }

    private var reminder: UpdateReminder? {
        defaults.data(forKey: Self.reminderKey).flatMap { try? JSONDecoder().decode(UpdateReminder.self, from: $0) }
    }

    private func isOlder(_ version: String) -> Bool {
        lastNotified.map { SemVer.compare(version, $0) < 0 } ?? false
    }

    private func wants(_ version: String) -> Bool {
        guard let config = config(), config.checkForUpdates, config.notifiesUpdates, !isOlder(version) else { return false }
        return UpdateReminder.isDue(version, after: reminder, now: now())
    }

    private func remember(_ reminder: UpdateReminder) {
        defaults.set(try? JSONEncoder().encode(reminder), forKey: Self.reminderKey)
        defaults.set(reminder.version, forKey: Self.notifiedKey)
    }

    @discardableResult
    public func found(_ manifest: UpdateManifest, availability: UpdateAvailability, installable: Bool) async -> Bool {
        guard availability == .available, installable, posting != forgotten, wants(manifest.version) else { return false }
        let round = forgotten
        posting = round
        defer { if posting == round { posting = nil } }
        let allowed: Bool
        switch await poster.permission() {
        case .allowed: allowed = true
        case .denied: allowed = false
        case .notAsked: allowed = await poster.askPermission()
        }
        guard allowed, round == forgotten, wants(manifest.version) else { return false }
        await poster.post(.available(manifest))
        guard round == forgotten else {
            poster.withdraw([.available], manifest.version)
            return false
        }
        remember(UpdateReminder.adding(manifest.version, to: reminder, now: now()))
        return true
    }

    public func shown(_ manifest: UpdateManifest, availability: UpdateAvailability) {
        guard availability == .available, !isOlder(manifest.version) else { return }
        let times = reminder.flatMap { $0.version == manifest.version ? $0.times : nil } ?? 1
        remember(UpdateReminder(version: manifest.version, times: times, last: now()))
    }

    public func forgetFailedBetas() {
        failedBetasForgotten += 1
        for version in failedBetas { poster.withdraw([.failed], version) }
        defaults.removeObject(forKey: Self.failedBetasKey)
    }

    public func forgetBetas() {
        forgetFailedBetas()
        defaults.removeObject(forKey: Self.installingKey)
        forgetOffer()
    }

    public func forgetOffer() {
        forgotten += 1
        if let lastNotified { poster.withdraw([.available], lastNotified) }
        for key in [Self.notifiedKey, Self.reminderKey] { defaults.removeObject(forKey: key) }
    }

    public func respond(_ action: UpdateNoticeAction) throws {
        switch action {
        case .open: openAbout()
        case .update:
            if let version = install() { defaults.set(version, forKey: Self.installingKey) }
        case .dontShowAgain: try turnOff()
        }
    }

    public func installFailed(_ version: String) async {
        guard defaults.string(forKey: Self.installingKey) == version else { return }
        defaults.removeObject(forKey: Self.installingKey)
        await postFailure(version)
    }

    public func restarted(after result: UpdateResult?) async {
        guard let installing = defaults.string(forKey: Self.installingKey), let result else { return }
        defaults.removeObject(forKey: Self.installingKey)
        if !result.ok, result.to == installing { await postFailure(installing) }
    }

    private func postFailure(_ version: String) async {
        let isBeta = defaults.bool(forKey: Self.offersBetaKey), round = failedBetasForgotten
        guard await poster.permission() == .allowed, !isBeta || round == failedBetasForgotten else { return }
        if isBeta { defaults.set(failedBetas.filter { $0 != version } + [version], forKey: Self.failedBetasKey) }
        await poster.post(.failed(version))
        if isBeta, round != failedBetasForgotten { poster.withdraw([.failed], version) }
    }
}
