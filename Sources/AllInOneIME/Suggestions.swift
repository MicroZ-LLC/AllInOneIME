import AllInOneIMECore
import AllInOneIMEMac
import AppKit

@MainActor
enum SuggestionsShared {
    static var store = SuggestionsStore()
    static var runtime: any CompletionRuntime = PluginCompletionRuntime()
    static var cacheFolder: URL? = CorePaths.cacheDir.appendingPathComponent("suggestions", isDirectory: true)
    private(set) static var refreshes: [CompletionSourceRefresh] = []
    static var packs = CodingPackStore() {
        didSet { installedPacks = nil }
    }
    private static var installedPacks: [CodingLanguagePack]?
    static var codingPacks: [CodingLanguagePack] {
        if let installedPacks { return installedPacks }
        let read = packs.installed()
        installedPacks = read
        return read
    }

    static func packsChanged() {
        installedPacks = nil
        NotificationCenter.default.post(name: .allInOneIMESuggestionsChanged, object: nil)
        AllInOneIMEInputController.activeController?.applySettings()
    }

    static func settings(_ config: Config) -> SuggestionsSettings { config.suggestionsSettings(refreshes: refreshes) }

    static func refreshNow(plugin: String, source: String) {
        refreshes.removeAll { $0.plugin == plugin && $0.source == source }
        refreshes.append(CompletionSourceRefresh(plugin: plugin, source: source, requested: Date()))
        settingsChanged()
    }

    static func settingsChanged() {
        if let field = AllInOneIMEInputController.activeController {
            field.received(.configChanged)
        } else if let config = LiveConfig.currentIfValid {
            let extensions = LiveExtensions.current(config).commands
            store.prune(keeping: settings(config).sourceKeys(extensions: extensions), folder: cacheFolder)
            let (root, store) = (ExtensionSourceGate.root, store)
            let follows = { @Sendable (command: ScriptCommand) in config.followsChanges(of: command, root: root) }
            markLapsed(CompletionSourceApproval.lapsed(config.completionSources, plugins: LivePlugins.current(rescan: true)))
            markFollowed(CompletionSourceApproval.followed(config.completionSources, extensions: extensions, follows: follows))
            DispatchQueue.global(qos: .userInitiated).async {
                let lapsed = CompletionSourceApproval.lapsed(
                    config.completionSources, extensions: extensions, follows: follows,
                    digest: { ExtensionDigest.of($0, root: root, sha256: store.sha256(of:)) })
                Task { @MainActor in markLapsed(lapsed) }
            }
        }
        NotificationCenter.default.post(name: .allInOneIMESuggestionsChanged, object: nil)
    }

    static func markLapsed(_ lapsed: [CompletionSourceApproval]) {
        guard !lapsed.isEmpty else { return }
        DispatchQueue.main.async {
            do {
                var marked = false
                try Config.change { marked = $0.markLapsed(lapsed) }
                guard marked else { return }
                log.notice("suggestions: \(lapsed.count, privacy: .public) approval(s) marked lapsed")
                NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
                NotificationCenter.default.post(name: .allInOneIMESuggestionsChanged, object: nil)
            } catch {
                log.error("suggestions: approvals couldn't be marked lapsed: \(String(describing: error), privacy: .public)")
            }
        }
    }

    static func pluginsFound(_ plugins: [InstalledPlugin]) {
        guard let config = LiveConfig.currentIfValid, config.hasNewPlugins(plugins) else { return }
        DispatchQueue.main.async {
            do {
                var changed = false
                try Config.change { changed = $0.approveNewPlugins(plugins) }
                guard changed else { return }
                log.notice("suggestions: plugins found here for the first time, their completion sources on")
                NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
                settingsChanged()
            } catch {
                log.error(
                    "suggestions: new plugins' completion sources couldn't be approved: \(String(describing: error), privacy: .public)")
            }
        }
    }

    static func markFollowed(_ followed: [CompletionSourceApproval]) {
        guard !followed.isEmpty else { return }
        DispatchQueue.main.async {
            do {
                var changed = false
                try Config.change { changed = $0.follow(followed) }
                guard changed else { return }
                log.notice("suggestions: \(followed.count, privacy: .public) approval(s) follow their extension as it is now")
                NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
                NotificationCenter.default.post(name: .allInOneIMESuggestionsChanged, object: nil)
            } catch {
                log.error("suggestions: approvals couldn't follow their extension: \(String(describing: error), privacy: .public)")
            }
        }
    }

    nonisolated static func reported(_ status: CompletionSourceStatus) {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .allInOneIMESuggestionsChanged, object: nil)
        }
    }

    static func services(field: WeakBox<AllInOneIMEInputController>) -> SuggestionsServices {
        var services = SuggestionsServices()
        services.store = store
        services.runtime = runtime
        services.settings = { MainActor.assumeIsolated { settings(LiveConfig.current) } }
        services.settingsValid = { MainActor.assumeIsolated { LiveConfig.currentIfValid != nil } }
        services.cacheFolder = cacheFolder
        services.preferences = { plugin in pluginPreferences(plugin) }
        services.codingPacks = { MainActor.assumeIsolated { codingPacks } }
        services.translateAsYouType = { MainActor.assumeIsolated { TranslateModeShared.state.isOn } }
        services.setTranslateAsYouType = { on in MainActor.assumeIsolated { field.value?.setTranslateMode(on) } }
        services.loadPicks = { MainActor.assumeIsolated { LearnedShared.store.picks } }
        services.recordPick = { pick in MainActor.assumeIsolated { LearnedShared.store.recordPick(pick) } }
        services.reportStatus = { reported($0) }
        services.approvalsLapsed = { lapsed in MainActor.assumeIsolated { markLapsed(lapsed) } }
        services.approvalsFollowed = { followed in MainActor.assumeIsolated { markFollowed(followed) } }
        services.extensionSourcesFolder = ExtensionSourceGate.root
        services.pointer = { MainActor.assumeIsolated { TranslateModeShared.pointer() } }
        services.stickyKeys = { MainActor.assumeIsolated { TranslateModeShared.stickyKeys() } }
        services.shiftHeld = { MainActor.assumeIsolated { TranslateModeShared.shiftHeld() } }
        services.shiftDown = { MainActor.assumeIsolated { TranslateModeShared.shiftDown() } }
        services.holdHint = { MainActor.assumeIsolated { field.value?.translateModeHoldHint() } }
        return services
    }

    nonisolated static func pluginPreferences(_ plugin: InstalledPlugin) -> [String: String] {
        let read = { MainActor.assumeIsolated { LiveConfig.current.pluginPreferences[plugin.name] ?? [:] } }
        // swiftlint:disable:next main_actor_blocking_call - nonisolated: main.sync only off the main thread
        return PluginPreference.stored(for: plugin, texts: Thread.isMainThread ? read() : DispatchQueue.main.sync(execute: read))
    }
}

extension Notification.Name {
    static let allInOneIMESuggestionsChanged = Notification.Name("AllInOneIMESuggestionsChanged")
}

@MainActor
final class CodingPackManager: ObservableObject {
    static let shared = OffMainPublishLog.watched(CodingPackManager())

    enum State: Equatable {
        case idle
        case downloading(Double)
        case failed(String)
    }

    @Published private(set) var offered: [CodingPackIndex.Entry]?
    @Published private(set) var offerError: String?
    @Published private(set) var fetching = false
    @Published private(set) var states: [String: State] = [:]
    @Published private(set) var installed: [CodingLanguagePack] = []
    @Published private(set) var picked: String?
    var library = CodingPackLibrary()
    private var tasks: [String: Task<Void, Never>] = [:]

    init() { installed = SuggestionsShared.codingPacks }

    func reload() { installed = SuggestionsShared.codingPacks }

    func fetch() {
        guard !fetching else { return }
        fetching = true
        offerError = nil
        let library = library
        Task {
            do {
                let index = try await library.fetchIndex()
                offered = library.offered(in: index)
            } catch {
                offerError = UIText.describe(error)
            }
            fetching = false
        }
    }

    func download(_ entry: CodingPackIndex.Entry) {
        guard tasks[entry.language] == nil else { return }
        states[entry.language] = .downloading(0)
        let library = library
        let language = entry.language
        tasks[language] = Task {
            do {
                try await library.install(entry, progress: Self.progress(language))
                states[language] = .idle
                log.notice("coding pack installed")
            } catch {
                states[language] = .failed(UIText.describe(error))
            }
            tasks[language] = nil
            SuggestionsShared.packsChanged()
            reload()
        }
    }

    func pick(_ language: String, then: @escaping @MainActor (String) -> Void) {
        if installed.contains(where: { $0.language == language }) {
            picked = nil
            return then(language)
        }
        guard tasks[language] == nil else { return }
        picked = language
        states[language] = .downloading(0)
        let library = library
        tasks[language] = Task {
            do {
                try await library.install(language: language, progress: Self.progress(language))
                states[language] = .idle
                tasks[language] = nil
                if picked == language { picked = nil }
                log.notice("coding pack installed for Code")
                SuggestionsShared.packsChanged()
                reload()
                then(language)
            } catch {
                tasks[language] = nil
                let cancelled = Task.isCancelled || (error as? LanguagePackError) == .cancelled
                states[language] = cancelled ? .idle : .failed(UIText.describe(error))
            }
        }
    }

    private static func progress(_ language: String) -> @Sendable (Double) -> Void {
        { share in
            Task { @MainActor in
                if case .downloading = CodingPackManager.shared.states[language] {
                    CodingPackManager.shared.states[language] = .downloading(share)
                }
            }
        }
    }

    func isDownloading(_ language: String) -> Bool {
        if case .downloading = states[language] { return true }
        return false
    }

    func cancel(_ language: String) {
        tasks[language]?.cancel()
        tasks[language] = nil
        states[language] = .idle
        if picked == language { picked = nil }
    }

    func remove(_ language: String) {
        do {
            try SuggestionsShared.packs.remove(language)
            states[language] = .idle
        } catch {
            states[language] = .failed(UIText.describe(error))
        }
        SuggestionsShared.packsChanged()
        reload()
    }
}

extension AllInOneIMEInputController {
    @MainActor
    func addingSuggestions(to menu: NSMenu) -> NSMenu {
        let config = LiveConfig.currentIfValid
        let item = NSMenuItem(title: tr("建议", "Suggestions"), action: #selector(toggleSuggestions(_:)), keyEquivalent: "")
        item.target = self
        item.state = (config ?? .default).suggestions != false ? .on : .off
        item.isEnabled = config != nil
        item.toolTip = tr(
            "插件的补全（比如 #12 → GitHub issue）和代码输入的关键字、代码片段，按 Tab 插入",
            "Plugins' completions (#12 → a GitHub issue, say) and Code's keywords and snippets: Tab inserts")
        let after =
            menu.items.lastIndex {
                $0.action == #selector(toggleAutocomplete(_:)) || $0.tag == Self.autocompleteDestinationTag
                    || $0.tag == Self.inputsTag || $0.action == #selector(signInForAutocomplete(_:))
            }.map { $0 + 1 } ?? menu.items.count
        menu.insertItem(item, at: after)
        return menu
    }

    @objc func toggleSuggestions(_ sender: Any?) {
        MainActor.assumeIsolated {
            do {
                let config = try Config.change { $0.suggestions = $0.suggestions == false ? nil : false }
                NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
                log.notice("suggestions: \(config.suggestions == false ? "off" : "on", privacy: .public)")
                SuggestionsShared.settingsChanged()
            } catch {
                log.error("could not switch suggestions: \(String(describing: error), privacy: .public)")
            }
        }
    }
}
