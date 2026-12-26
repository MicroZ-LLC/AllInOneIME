import AllInOneIMECore
import AllInOneIMEMac
import Foundation

@MainActor
final class ChineseStart: ObservableObject {
    static let shared = OffMainPublishLog.watched(ChineseStart())

    @Published private(set) var setup = ChineseSetup.none

    private init() {}

    func beginAndLaunchPacks(started: Bool) {
        begin(started: started)
        ChineseCrashGuard.watchStarts()
        LanguagePackManager.shared.launch()
    }

    private func begin(started: Bool) {
        guard ChineseSetup.isFresh(started: started, configFile: Config.defaultURL,
                                   rimeUserFolder: RimeDirectories.user) else { return }
        setup = ChineseSetup.propose(sources: EnabledInputSources.keyboardInput(),
                                     systemLanguages: Locale.preferredLanguages,
                                     ours: InputSourceRegistrar.bundleID)
        guard case let .chosen(typing) = setup else { return }
        write(typing)
    }

    func choose(_ typing: ChineseTyping, in settings: SettingsModel) {
        setup = .chosen(typing)
        write(typing)
        settings.reloadIfChanged()
        settings.applyRime()
        NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
        if !LanguagePackManager.shared.isInstalled(.chinesePinyin) { retry() }
    }

    func retry() {
        LanguagePackManager.shared.download(.chinesePinyin)
    }

    private func write(_ typing: ChineseTyping) {
        do {
            var fresh = Config.fresh
            fresh.setChinese(typing)
            if try !fresh.writeIfMissing() {
                try Config.change { $0.setChinese(typing) }
            }
            log.notice("Chinese typing set: \(typing.scheme.rawValue, privacy: .public)")
        } catch {
            log.error("could not write the settings: \(String(describing: error), privacy: .public)")
        }
    }
}
