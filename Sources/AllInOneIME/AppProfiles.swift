import AllInOneIMECore
import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
enum RecentApps {
    static var defaults = UserDefaults.standard
    static let key = "recentApps"
    static let limit = 12

    static var apps: [String] { defaults.stringArray(forKey: key) ?? [] }

    static func record(_ app: String) {
        guard AppProfile.isBundleID(app), !app.hasPrefix("com.allinoneime."), apps.first != app else { return }
        defaults.set(Array(([app] + apps.filter { $0 != app }).prefix(limit)), forKey: key)
    }
}

@MainActor
enum AppNames {
    private static var names: [String: String] = [:]

    static func url(for app: String) -> URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) }

    static func name(for app: String) -> String {
        if let name = names[app] { return name }
        var name = app
        if let url = url(for: app) {
            name = FileManager.default.displayName(atPath: url.path)
            if name.hasSuffix(".app") { name = String(name.dropLast(4)) }
        }
        names[app] = name
        return name
    }

    static func icon(for app: String, size: CGFloat = 16) -> NSImage {
        let icon = url(for: app).map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSWorkspace.shared.icon(for: .application)
        let copy = (icon.copy() as? NSImage) ?? icon
        copy.size = NSSize(width: size, height: size)
        return copy
    }
}

enum AppProfileSamples {
    static let profiles: [String: AppProfile] = [
        "com.apple.mail": AppProfile(suggestionsInsert: .titleAndLink),
        "com.tencent.xinWeChat": AppProfile(inputLanguage: .chinese, typeOut: false),
        "com.apple.Terminal": AppProfile(noAI: true),
    ]
}

@MainActor
enum AppProfileText {
    static func inputName(_ language: Language) -> String {
        SessionText.inputName(language, language: UIText.language, chinese: LiveConfig.current.typedChinese)
    }

    static func inputName(_ input: Input, _ config: Config) -> String {
        SessionText.inputName(
            input, language: UIText.language, coding: config.codingLanguage.map(codingTitle), chinese: config.typedChinese)
    }

    static func codingTitle(_ language: String) -> String {
        CodingLanguagePack.title(of: language, installed: CodingPackManager.shared.installed)
    }

    static func insertEverywhere(_ config: Config) -> String {
        let label = config.suggestionsInsert.map(\.label) ?? tr("默认", "Default")
        return tr("跟全局一样（\(label)）", "Same as everywhere (\(label))")
    }

    static var refusal: String { InputSession.aiRefusal }
}

extension SettingsModel {
    func appsWith(_ has: (AppProfile) -> Bool) -> [String] {
        config.appProfiles.filter { has($0.value) }.keys
            .sorted { AppNames.name(for: $0).localizedStandardCompare(AppNames.name(for: $1)) == .orderedAscending }
    }

    func changeProfile(_ app: String, _ change: (inout AppProfile) -> Void) {
        store.changeProfile(app, change)
    }

    var previousAppSettings: [PreviousAppSettings] { config.previousAppSettings(appName: AppNames.name) }

    func removePreviousSettings(_ app: String) {
        config.removePreviousAppSettings(for: app)
        save()
    }
}

struct AppLabel: View {
    let app: String

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: AppNames.icon(for: app, size: 20)).accessibilityHidden(true)
            Text(AppNames.name(for: app))
        }
    }
}

struct AddAppMenu: View {
    @ObservedObject var model: SettingsModel
    let has: (AppProfile) -> Bool
    let add: (String) -> Void

    var body: some View {
        let recent = RecentApps.apps.filter { app in !(model.config.profile(for: app).map(has) ?? false) }
        Menu(tr("添加 App…", "Add App…")) {
            if !recent.isEmpty {
                Section(tr("最近打过字的", "Typed in lately")) {
                    ForEach(recent, id: \.self) { app in
                        Button {
                            add(app)
                        } label: {
                            Label {
                                Text(AppNames.name(for: app))
                            } icon: {
                                Image(nsImage: AppNames.icon(for: app))
                            }
                        }
                    }
                }
            }
            Button(tr("从「应用程序」里选…", "Choose from Applications…")) { chooseApp() }
        }
        .fixedSize().accessibilityLabel(tr("添加 App…", "Add App…"))
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = tr("添加", "Add")
        guard panel.runModal() == .OK, let url = panel.url, let app = Bundle(url: url)?.bundleIdentifier,
            AppProfile.isBundleID(app)
        else { return }
        add(app)
    }
}

struct AppsWithoutAISection: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        let apps = model.appsWith { $0.noAI == true }
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(SettingsSpot.appsWithoutAI.title)
                    Text(SettingsSpot.appsWithoutAI.note ?? "").font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                AddAppMenu(model: model, has: { $0.noAI == true }) { app in model.changeProfile(app) { $0.noAI = true } }
            }
            ForEach(apps, id: \.self) { app in
                HStack {
                    AppLabel(app: app)
                    Spacer()
                    Button(tr("移除", "Remove")) { model.changeProfile(app) { $0.noAI = nil } }
                }
                .padding(.leading, 4)
            }
        }
        .settingsRow(.appsWithoutAI, shown: model.spot)
    }
}

struct PreviousAppSettingsSection: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        let rows = model.previousAppSettings
        if !rows.isEmpty {
            Section {
                ForEach(rows, id: \.app) { row in
                    HStack(alignment: .firstTextBaseline) {
                        Image(nsImage: AppNames.icon(for: row.app, size: 20)).accessibilityHidden(true)
                        Text(row.text).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button(tr("移除", "Remove")) { model.removePreviousSettings(row.app) }
                    }
                }
            } header: {
                SectionTitle(
                    SettingsSpot.previousAppSettings.title, icon: CandidateView.Icon(symbol: "square.grid.2x2.fill", color: .systemIndigo)
                )
                .settingsRow(.previousAppSettings, shown: model.spot)
            } footer: {
                Text(SettingsSpot.previousNote).font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            }
            .disabled(!model.canSave)
        }
    }
}

extension AllInOneIMEInputController {
    @MainActor
    func appMenuItem(config: Config?, app: String?) -> NSMenuItem? {
        guard let app, AppProfile.isBundleID(app) else { return nil }
        let current = config ?? .default
        let profile = current.profile(for: app) ?? AppProfile()
        let item = NSMenuItem(title: tr("这个 App：", "This App: ") + AppNames.name(for: app), action: nil, keyEquivalent: "")
        let menu = NSMenu()
        if let learned = LearnedShared.store.startingInput(in: app) {
            let name = AppProfileText.inputName(learned, current)
            let starts = NSMenuItem(title: tr("用\(name)开始（学到的）", "Starts in \(name) (learned)"), action: nil, keyEquivalent: "")
            starts.isEnabled = false
            menu.addItem(starts)
            let forget = NSMenuItem(title: tr("忘掉", "Forget"), action: #selector(forgetAppStartingInput(_:)), keyEquivalent: "")
            forget.target = self
            forget.representedObject = ["app": app, "value": learned.rawValue]
            menu.addItem(forget)
            menu.addItem(.separator())
        }
        func add(_ title: String, _ action: Selector?, value: String = "", on: Bool) {
            let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
            entry.target = self
            entry.representedObject = ["app": app, "value": value]
            entry.state = on ? .on : .off
            entry.isEnabled = config != nil && action != nil
            menu.addItem(entry)
        }
        add(tr("不用 AI", "No AI"), #selector(toggleAppNoAI(_:)), on: profile.noAI == true)
        if !current.completionSources.isEmpty || current.customCommands.contains(where: { $0.type == .suggestions })
            || LiveExtensions.current(current).commands.contains(where: {
                if case .success? = $0.completion { return true } else { return false }
            })
        {
            menu.addItem(.separator())
            let inserts = NSMenuItem(title: tr("建议插入：", "Suggestions Insert:"), action: nil, keyEquivalent: "")
            inserts.isEnabled = false
            menu.addItem(inserts)
            let own = profile.insertChoice
            add(AppProfileText.insertEverywhere(current), #selector(setAppSuggestionsInsert(_:)), on: own == nil)
            for choice in AppInsertChoice.offered {
                add(choice.label, #selector(setAppSuggestionsInsert(_:)), value: choice.rawValue, on: own == choice)
            }
            if let own, !AppInsertChoice.offered.contains(own) {
                add(own.label, nil, on: true)
            }
        }
        item.submenu = menu
        return item
    }

    @MainActor
    private func changeAppProfile(_ sender: Any?, _ what: String, _ change: (inout AppProfile, String) -> Void) {
        guard let info = Self.menuItem(from: sender)?.representedObject as? [String: String], let app = info["app"] else {
            log.error("app menu action without an app")
            return
        }
        do {
            let config = try Config.change { config in
                config.changeProfile(for: app, dropsEmpty: true) { change(&$0, info["value"] ?? "") }
            }
            NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
            log.notice("app profile changed: \(what, privacy: .public) (\(config.appProfiles.count) apps with their own settings)")
            applySettings()
        } catch {
            log.error("could not update the app's settings: \(String(describing: error), privacy: .public)")
        }
    }

    @objc func forgetAppStartingInput(_ sender: Any?) {
        MainActor.assumeIsolated {
            guard let info = Self.menuItem(from: sender)?.representedObject as? [String: String], let app = info["app"],
                let input = info["value"].flatMap(Input.init(rawValue:))
            else {
                log.error("app menu action without an app's learned starting input")
                return
            }
            LearnedShared.store.forget(LearnedItem(kind: .startingInput(app: app, input: input)))
            log.notice("an app's learned starting input forgotten")
            applySettings()
        }
    }

    @objc func toggleAppNoAI(_ sender: Any?) {
        MainActor.assumeIsolated {
            changeAppProfile(sender, "no AI") { profile, _ in profile.noAI = profile.noAI == true ? nil : true }
        }
    }

    @objc func setAppSuggestionsInsert(_ sender: Any?) {
        MainActor.assumeIsolated {
            changeAppProfile(sender, "suggestions insert") { profile, value in profile.insertChoice = AppInsertChoice(rawValue: value) }
        }
    }
}
