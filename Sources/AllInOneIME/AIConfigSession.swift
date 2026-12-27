import AllInOneIMECore
import AppKit
import Combine
import SwiftUI

extension Notification.Name {
    static let allInOneIMEFocusAPIKey = Notification.Name("AllInOneIMEFocusAPIKey")
}

@MainActor
enum AIConfigSession {
    static var url = Config.defaultURL
    static var service = AIConfigService()
    static var lastApplied: AIConfig.Applied?
    static var now: () -> Date = Date.init
    static var environment: (_ typed: String) async -> AIConfig.Environment = { await liveEnvironment(typed: $0) }
    static var openKeyField: (Provider) -> Void = { provider in
        if provider == .hosted, LiveConfig.current.ai != .provider(.hosted), LiveConfig.current.autocomplete {
            return SettingsWindow.shared.show(page: SettingsSpot.autocomplete.page, spot: .autocomplete, activating: true)
        }
        SettingsWindow.shared.show(page: .ai, card: .provider(provider), activating: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            NotificationCenter.default.post(name: .allInOneIMEFocusAPIKey, object: nil, userInfo: ["provider": provider.rawValue])
        }
    }
    static var keySource: @Sendable (Provider) -> APIKeys.Source = { APIKeys.source($0) }

    nonisolated static func providersWithKey(_ lookup: @Sendable (Provider) -> APIKeys.Source, config: Config) -> Set<Provider> {
        Set(
            Provider.allCases.filter { provider in
                provider != .bedrock && provider != .apple
                    && lookup(provider).sent(by: provider, in: config) != .none
            })
    }

    private static var prewarmed: Date?

    static func prewarmIfDue() {
        guard prewarmed.map({ Date().timeIntervalSince($0) > 60 }) ?? true else { return }
        prewarmed = Date()
        service.prewarm()
        Task { @MainActor in _ = await environment("") }
    }

    static var testConnection: (URL) async -> (ok: Bool, line: String) = { url in await runSettingsTest(url) }

    static func liveEnvironment(typed: String) async -> AIConfig.Environment {
        let installed = Set(Language.allCases.filter { LanguagePackManager.shared.isUsable($0) })
        let models = knownModels()
        let offered = Provider.offered
        let language = UIText.language
        let hosts = AIConfig.compatibleHosts.union(CompatibleService.all.compactMap { URL(string: $0.baseURL)?.host?.lowercased() })
        let config = (try? Config.load(from: url)) ?? .default
        let others = RecentApps.apps + Array(config.appProfiles.keys)
        let cached = cachedApps.flatMap { Date().timeIntervalSince($0.date) < 60 && $0.language == language ? $0.catalog : nil }
        let lookup = keySource
        let (keyed, apps) = await Task.detached(priority: .userInitiated) {
            (providersWithKey(lookup, config: config), cached ?? scanApps(adding: others, language: language))
        }.value
        if cached == nil { cachedApps = (Date(), language, apps) }
        let drive = ICloudSyncController.shared.engine.folder
        return AIConfig.Environment(
            packInstalled: { installed.contains($0) }, apps: apps, awsProfiles: { AIConfig.awsProfiles().map(\.name) },
            knownModels: { models[$0] ?? [] }, offeredProviders: offered, hasKey: { keyed.contains($0) }, language: language,
            typedText: typed, knownHosts: hosts, iCloudDriveAvailable: { drive.isAvailable })
    }

    static func knownModels() -> [Provider: [String]] {
        var models: [Provider: [String]] = [:]
        for provider in [Provider.bedrock, .anthropic, .gemini, .openai] {
            models[provider] = SuggestedModel.suggested(for: provider).map(\.id)
        }
        models[.openai, default: []] += CompatibleService.all.compactMap(\.model).filter { !(models[.openai] ?? []).contains($0) }
        return models
    }

    private static var cachedApps: (date: Date, language: String, catalog: AIConfig.AppCatalog)?

    nonisolated static func scanApps(adding others: [String], language: String) -> AIConfig.AppCatalog {
        var apps: [AIConfig.AppCatalog.App] = []
        var seen = Set<String>()
        let fm = FileManager.default
        let folders = [
            "/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
            fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path,
        ]
        for folder in folders {
            for name in (try? fm.contentsOfDirectory(atPath: folder)) ?? [] where name.hasSuffix(".app") {
                let url = URL(fileURLWithPath: folder).appendingPathComponent(name)
                guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier, seen.insert(id.lowercased()).inserted else {
                    continue
                }
                apps.append(AIConfig.AppCatalog.App(bundleID: id, names: names(of: bundle, at: url, language: language)))
            }
        }
        for id in others where seen.insert(id.lowercased()).inserted {
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
            let names = url.flatMap { url in Bundle(url: url).map { names(of: $0, at: url, language: language) } } ?? [id]
            apps.append(AIConfig.AppCatalog.App(bundleID: id, names: names))
        }
        return AIConfig.AppCatalog(apps: apps)
    }

    nonisolated static func names(of bundle: Bundle, at url: URL, language: String = "en") -> [String] {
        var names = [FileManager.default.displayName(atPath: url.path), url.deletingPathExtension().lastPathComponent]
        let info = bundle.infoDictionary ?? [:]
        names += [info["CFBundleDisplayName"], info["CFBundleName"]].compactMap { $0 as? String }
        let chinese = localizedNames(at: url, in: ["zh-Hans", "zh_CN", "zh-CN", "zh_Hans", "zh"])
        names += chinese
        let traditional = ["zh-Hant", "zh_TW", "zh-TW", "zh_HK", "zh-HK"]
        let interface =
            InterfaceLanguage.isSimplifiedChinese(language)
            ? chinese
            : InterfaceLanguage.isChinese(language)
                ? localizedNames(at: url, in: traditional) + chinese
                : language == "en" ? [] : localizedNames(at: url, in: [language, language.replacingOccurrences(of: "-", with: "_")])
        if let shown = interface.first { names.insert(shown, at: 0) }
        var seen = Set<String>()
        return names.map { $0.hasSuffix(".app") ? String($0.dropLast(4)) : $0 }.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    nonisolated static func localizedNames(at url: URL, in lprojs: [String]) -> [String] {
        lprojs.flatMap { lproj -> [String] in
            let strings = url.appendingPathComponent("Contents/Resources/\(lproj).lproj/InfoPlist.strings")
            guard let table = NSDictionary(contentsOf: strings) as? [String: Any] else { return [] }
            return [table["CFBundleDisplayName"], table["CFBundleName"]].compactMap { $0 as? String }
        }
    }

    static func tools(_ env: AIConfig.Environment) -> AIConfigService.Tools {
        let apps = env.apps
        let packs = Language.allCases.map { language in
            "\(language.rawValue) (\(language.englishName)): "
                + (LanguagePack.for(language) == nil
                    ? "built in"
                    : env.packInstalled(language) ? "installed" : "not installed")
        }.joined(separator: "\n")
        return AIConfigService.Tools(
            findApps: { query in
                let found = apps.search(query)
                return found.isEmpty ? "No app found for \"\(query)\"." : found.map { "\($0.name): \($0.bundleID)" }.joined(separator: "\n")
            },
            awsProfiles: {
                let profiles = AIConfig.awsProfiles()
                return profiles.isEmpty
                    ? "No AWS profiles in ~/.aws."
                    : profiles.map { "\($0.name) (region \($0.region ?? "-"))" }.joined(separator: "\n")
            },
            languagePacks: { packs })
    }

    static func runSettingsTest(_ url: URL) async -> (ok: Bool, line: String) {
        let model = SettingsModel(configURL: url, persists: false)
        model.runTest()
        for await status in model.$testStatus.values {
            switch status {
            case let .passed(line): return (true, line.replacingOccurrences(of: "\n", with: " · "))
            case let .failed(line): return (false, line)
            case .idle, .running: continue
            }
        }
        return (false, "")
    }
}

extension Provider {
    var needsKey: Bool { self == .anthropic || self == .gemini || self == .openai }
}
