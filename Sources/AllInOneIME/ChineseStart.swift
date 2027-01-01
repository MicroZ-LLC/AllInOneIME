import AllInOneIMECore
import AllInOneIMEMac
import Foundation

@MainActor
final class ChineseStart: ObservableObject {
    static let shared = OffMainPublishLog.watched(ChineseStart())

    @Published private(set) var setup = ChineseSetup.none
    @Published private(set) var question: [ChineseTyping]?

    private init() {}

    func beginAndLaunchPacks(started: Bool) {
        begin(started: started)
        ChineseCrashGuard.watchStarts()
        LanguagePackManager.shared.launch()
    }

    private func begin(started: Bool) {
        guard ChineseSetup.isFresh(started: started, configFile: Config.defaultURL,
                                   rimeUserFolder: RimeDirectories.user) else { return }
        let languages = Locale.preferredLanguages
        setup = ChineseSetup.propose(sources: EnabledInputSources.keyboardInput(), systemLanguages: languages,
                                     ours: InputSourceRegistrar.bundleID)
        question = Self.question(setup, systemLanguages: languages)
        guard case let .chosen(typing) = setup else { return }
        write(typing)
    }

    nonisolated static func question(_ setup: ChineseSetup, systemLanguages: [String]) -> [ChineseTyping]? {
        switch setup {
        case .chosen: return nil
        case let .ask(choices): return choices
        case .none: return everyWay(systemLanguages)
        }
    }

    private nonisolated static func everyWay(_ systemLanguages: [String]) -> [ChineseTyping]? {
        let chinese = systemLanguages.filter { ["zh", "yue"].contains(InterfaceLanguage.Tag($0).language) }
        let unknownWay = EnabledInputSource(id: "chinese", languages: ["zh"])
        guard case let .ask(ways) = ChineseSetup.propose(sources: [unknownWay], systemLanguages: chinese, ours: "ours") else { return nil }
        return ways
    }

    func noChinese() {
        setup = .none
        question = nil
    }

    func choose(_ typing: ChineseTyping, in settings: SettingsModel) {
        setup = .chosen(typing)
        question = nil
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
