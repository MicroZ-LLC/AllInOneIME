import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import AuthenticationServices
import Carbon
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class SettingsModel: ObservableObject {
    let store: SettingsStore
    private var observation: SettingsStore.Observation?

    var config: Config {
        get { store.config }
        set { store.config = newValue }
    }
    var loadError: String? { store.loadError }
    var saveError: String? { store.saveError }

    func triggered(_ text: String) -> String { UIText.triggered(text, trigger: config.commandTrigger) }
    @Published private(set) var profiles: [String] = []
    @Published private(set) var testStatus: TestStatus = .idle
    @Published private(set) var keySources: [Provider: APIKeys.Source] = [:]
    @Published private(set) var keyEndings: [Provider: String] = [:]
    @Published private(set) var keyHosts: [Provider: String] = [:]
    @Published private(set) var keyError: String?
    @Published private(set) var learned: [LearnedItem] = []
    @Published private(set) var selectionOffApps: [String] = []
    @Published private(set) var weekStatsKept = false

    var learnedCount: Int { learned.count + selectionOffApps.count }

    func refreshLearned() {
        learned = LearnedShared.store.items(appName: { AppNames.name(for: $0) }, chinese: config.typedChinese)
        selectionOffApps = LearnedShared.store.selectionOffApps
        let week = WeekStatsShared.store.stats.snapshot(for: .current)
        weekStatsKept = WeekStatsShared.store.stats.hasCommands || week.firstRecordedDay != nil
    }

    func forgetWeekStats() {
        weekStatsKept = false
        WeekStatsShared.store.forgetAll()
    }

    func forget(_ item: LearnedItem) {
        LearnedShared.store.forget(item)
        refreshLearned()
    }

    func forgetSelectionOff(_ app: String) {
        LearnedShared.store.forgetSelectionOff(in: app)
        refreshLearned()
    }

    func forgetAllLearned() {
        LearnedShared.store.forgetAll()
        forgetWeekStats()
        refreshLearned()
        weekStatsKept = false
    }

    @Published private(set) var recentQuestions = QuestionHistoryStore.history.entries.count
    @Published private(set) var forgettingQuestions = QuestionHistoryStore.deleting

    func clearRecentQuestions() {
        QuestionHistoryStore.clear()
        recentQuestions = 0
        if persists { ICloudSyncController.shared.questionsCleared() }
    }

    private func forgetQuestions() {
        if ownsQuestions { QuestionHistoryStore.forget() } else { QuestionHistoryStore.clear() }
        refreshRecentQuestions()
    }

    func refreshRecentQuestions() {
        recentQuestions = QuestionHistoryStore.history.entries.count
        if forgettingQuestions != QuestionHistoryStore.deleting { forgettingQuestions = QuestionHistoryStore.deleting }
    }

    typealias TestStatus = SettingsStore.TestStatus

    var configURL: URL { store.configURL }
    @Published var spot: SettingsSpot?
    @Published var expandedLists: Set<CollapsedRows.Kind> = []
    @Published var aiPicker = AIPickerState(chosen: .provider(.hosted), groups: [])
    var cliChecks: (([SessionAgent]) -> Void)?
    private var testTask: Task<Void, Never>?
    var profileShownAs: String?
    let aws = OffMainPublishLog.watched(AWSProfileModel())

    init(configURL: URL = Config.defaultURL, persists: Bool = true) {
        store = SettingsStore(configURL: configURL, persists: persists)
        profiles = AWSSharedConfig.profileNames()
        if !profiles.contains(config.awsProfile) { profiles.insert(config.awsProfile, at: 0) }
        observation = store.observe { [weak self] _ in self?.storeChanged() }
        store.questionsForgotten = { [weak self] in self?.forgetQuestions() }
        if ownsQuestions { QuestionHistoryStore.forgetChanged = { [weak self] in self?.refreshRecentQuestions() } }
        store.questionBackendChanged = { [weak self] in if self?.persists == true { ClaudeSessionMac.backendChanged() } }
    }

    var canSave: Bool { store.canSave }

    var quitting = false

    func reloadIfChanged() { store.reloadIfChanged() }

    private var shownAt: Date?

    func windowShown(discoverExtensions: Bool) {
        if let shownAt, Date().timeIntervalSince(shownAt) < 1 { return }
        shownAt = Date()
        refreshPluginsInBackground { [weak self] in self?.refreshExtensionsInBackground(discover: discoverExtensions) }
        refreshKeys()
        refreshNotionTokenInBackground()
        refreshNotesFolder()
        refreshAccount()
        refreshVoice()
        refreshJargonInBackground()
        aws.refresh(profile: config.awsProfile)
    }

    func reopened() {
        (testStatus, notesTestStatus) = (.idle, .idle)
        (keyError, notionTokenError, accountError) = (nil, nil, nil)
        (pluginError, extensionError, voiceError) = (nil, nil, nil)
        (notionLink, spot, expandedLists) = ("", nil, [])
        Task { [weak self] in
            let names = await Task.detached(priority: .userInitiated) { AWSSharedConfig.profileNames() }.value
            guard let self else { return }
            self.profiles = names.contains(self.config.awsProfile) ? names : [self.config.awsProfile] + names
        }
    }

    @discardableResult
    func saveWords(field text: String, shown: [String]) -> [String] { store.saveWords(field: text, shown: shown) }

    @Published private(set) var wordsField = ""
    private(set) var wordsShown: [String] = []
    private(set) var wordsEdited = false

    func showWords(_ list: [String]) {
        wordsField = list.joined(separator: ", ")
        wordsShown = list
        wordsEdited = false
    }

    func editWords(_ text: String) {
        guard text != wordsField else { return }
        wordsField = text
        wordsEdited = true
    }

    func commitWords() {
        guard !quitting, wordsEdited else { return }
        showWords(saveWords(field: wordsField, shown: wordsShown))
    }

    func flushWords() {
        guard wordsEdited else { return }
        saveWords(field: wordsField, shown: wordsShown)
        wordsShown = RedactionSettings.words(from: wordsField)
    }

    @discardableResult
    func addEnglishWords(_ text: String) -> EnglishWords.Added { store.addEnglishWords(text) }

    func removeEnglishWord(_ word: String) { store.removeEnglishWord(word) }

    func restoreCandidate(_ text: String) { store.restoreCandidate(text) }

    func otherCommands(than original: String?) -> [CustomCommand] { store.otherCommands(than: original) }

    @discardableResult
    func saveCommand(_ command: CustomCommand, editing original: String?, shown: CustomCommand? = nil) -> Bool {
        guard store.saveCommand(command, editing: original, shown: shown) else { return false }
        commandSourceChanged(saved: command, was: shown)
        return true
    }

    func deleteCommand(named name: String, shown: CustomCommand? = nil) {
        store.deleteCommand(named: name, shown: shown)
        commandSourceChanged(saved: nil, was: shown)
    }

    func deleteRefusedCommand(_ refused: CustomCommand.Refused) { store.deleteRefusedCommand(refused) }

    func allowCommand(_ command: CustomCommand) {
        store.allowCommand(command)
        commandSourceChanged(saved: command, was: command)
    }

    func setUILanguage(_ language: String?) {
        store.setUILanguage(language)
        SettingsWindow.shared.updateTitle()
    }

    var applyMenuBarIcon: @MainActor (Bool) -> Void = { MenuBarIcon.shared.apply($0) }

    func setMenuBarIcon(_ on: Bool) {
        store.setMenuBarIcon(on)
        if persists { applyMenuBarIcon(on) }
    }

    func setAutocomplete(_ on: Bool) {
        config.autocomplete = on
        save()
        if persists { AutocompleteSwitch.store.switched(on: on) }
    }

    @Published private(set) var fuzzyBlocked = false
    var applyRimePatch: @MainActor ([String], ChineseCharacters, PinyinScheme, ShapeCode?) -> FuzzyPinyin.Outcome? = { RimeFuzzy.apply($0, characters: $1, scheme: $2, shapeCode: $3) }
    func applyRime() { fuzzyBlocked = applyRimePatch(config.fuzzyPinyin, config.typedChinese, config.typedPinyin, config.typedShapeCode) == .userFile }
    static let fuzzyDefaults = SettingsStore.fuzzyDefaults

    func setFuzzyPinyin(_ ids: [String]) {
        store.setFuzzyPinyin(ids)
        guard persists else { return }
        applyRime()
    }

    func setChineseCharacters(_ characters: ChineseCharacters) {
        guard characters != config.chineseCharacters else { return }
        store.setChineseCharacters(characters)
        guard persists else { return }
        applyRime()
    }

    func setPinyinScheme(_ scheme: PinyinScheme) {
        guard scheme != config.typedPinyin else { return }
        store.setPinyinScheme(scheme)
        guard persists else { return }
        applyRime()
    }

    func setFuzzy(_ id: String, on: Bool) {
        setFuzzyPinyin(on ? config.fuzzyPinyin + [id] : config.fuzzyPinyin.filter { $0 != id })
    }

    static var looksUpKeys = true
    private var keyLookups = 0

    func refreshKeys() {
        let providers = Provider.allCases.filter { $0 != .bedrock }
        guard persists, Self.looksUpKeys else {
            if !keysShown { keySources = Dictionary(uniqueKeysWithValues: providers.map { ($0, APIKeys.Source.none) }) }
            return
        }
        keyLookups += 1
        let lookup = AIConfigSession.keySource, generation = keyLookups
        Task.detached {
            let (sources, endings, hosts) = SettingsStore.keyStates(providers, lookup: lookup)
            await MainActor.run { [weak self] in
                guard let self, self.keyLookups == generation else { return }
                (self.keySources, self.keyEndings, self.keyHosts) = (sources, endings, hosts)
            }
        }
    }

    func showKeys(_ sources: [Provider: APIKeys.Source], endings: [Provider: String] = [:]) {
        keySources = sources
        keyEndings = endings
        keysShown = true
    }
    private var keysShown = false

    func saveKeyAndUse(_ key: String, for provider: Provider) {
        guard persists, !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        saveKey(key, for: provider)
        guard keyError == nil else { return }
        chooseAndCollapse(.provider(provider))
        runTest()
    }

    func saveKey(_ key: String, for provider: Provider) {
        guard persists, !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        keyError = store.saveKey(key, for: provider)
        refreshKeys()
    }

    func removeKey(_ provider: Provider) {
        guard persists else { return }
        keyError = store.removeKey(provider)
        refreshKeys()
    }

    func keyStatus(_ provider: Provider) -> String {
        keyState(provider).text(missing: tr("还没有 API key", "No API key yet"))
    }

    func providerSettings(_ provider: Provider) -> ProviderSettings { store.providerSettings(provider) }

    func setProviderSettings(_ settings: ProviderSettings, for provider: Provider) {
        store.setProviderSettings(settings, for: provider)
    }

    @Published var sessionAvailability: [SessionAgent: ClaudeSession.Availability] = ClaudeSessionMac.managers.mapValues(\.availability)

    @Published private(set) var notionTokenSource: APIKeys.Source?
    @Published private(set) var notionTokenEnding: String?
    @Published private(set) var notionTokenError: String?
    @Published private(set) var notesTestStatus: TestStatus = .idle
    @Published var notionLink = ""
    private var notesTestTask: Task<Void, Never>?
    var pickNotesFolder: @MainActor (URL?) -> URL? = { SettingsModel.askForNotesFolder($0) }

    func refreshNotionToken() {
        guard persists, Self.looksUpKeys else {
            notionTokenSource = APIKeys.Source.none
            return
        }
        notionTokenSource = APIKeys.source(account: NotionAPI.keyAccount, variables: [])
        notionTokenEnding = APIKeys.keyEnding(account: NotionAPI.keyAccount)
    }

    func refreshNotionTokenInBackground() {
        guard persists, Self.looksUpKeys else { return refreshNotionToken() }
        Task { [weak self] in
            let (source, ending) = await Task.detached(priority: .userInitiated) {
                (APIKeys.source(account: NotionAPI.keyAccount, variables: []), APIKeys.keyEnding(account: NotionAPI.keyAccount))
            }.value
            self?.notionTokenSource = source
            self?.notionTokenEnding = ending
        }
    }

    var notionTokenState: KeyState { KeyState(notionTokenSource, ending: notionTokenEnding) }

    func saveNotionToken(_ token: String) {
        guard persists, !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        notionTokenError = store.saveNotionToken(token)
        notesTestStatus = .idle
        refreshNotionToken()
    }

    func removeNotionToken() {
        guard persists else { return }
        notionTokenError = store.removeNotionToken()
        notesTestStatus = .idle
        refreshNotionToken()
    }

    func setNotesDestination(_ destination: NoteSettings.Destination) {
        let changed = store.setNotesDestination(destination) { pickNotesFolder(nil).map(Self.notesPath) }
        if changed { notesTestStatus = .idle }
    }

    func chooseNotesFolder() {
        guard let url = pickNotesFolder(config.notes.folderURL) else { return }
        store.setNotesFolder(Self.notesPath(url))
    }

    static func notesPath(_ url: URL) -> String { (url.path as NSString).abbreviatingWithTildeInPath }

    @Published private(set) var notesFolderMissing = false
    private var notesFolderLook = 0

    func refreshNotesFolder() {
        notesFolderLook += 1
        let look = notesFolderLook
        guard config.notes.destination == .folder, let folder = config.notes.folderURL else {
            notesFolderMissing = false
            return
        }
        Task { [weak self] in
            let missing = await Task.detached(priority: .utility) { () -> Bool in
                var isDirectory: ObjCBool = false
                return !(FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory) && isDirectory.boolValue)
            }.value
            guard let self, look == self.notesFolderLook else { return }
            self.notesFolderMissing = missing
        }
    }

    static func askForNotesFolder(_ current: URL?) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = current
        return panel.runModal() == .OK ? panel.url : nil
    }

    func testNotes() {
        notesTestTask?.cancel()
        notesTestStatus = .running
        let link = notionLink.trimmingCharacters(in: .whitespacesAndNewlines)
        let (kept, session) = (config.notes.notion, NoteSaving.notionSession)
        notesTestTask = Task { [weak self] in
            do {
                let target = try await SettingsStore.resolveNotion(link: link, kept: kept, session: session)
                guard let self, !Task.isCancelled else { return }
                self.store.useNotion(target)
                self.notionLink = ""
                self.notesTestStatus = .passed(target.label(language: UIText.language))
            } catch {
                guard !Task.isCancelled else { return }
                self?.notesTestStatus = .failed(UIText.describe(error))
            }
        }
    }

    @Published private(set) var account: HostedAccount?
    @Published private(set) var accountBusy = false
    @Published private(set) var accountError: String?
    private var authSession: ASWebAuthenticationSession?
    private let presenter = AuthPresenter()

    func refreshAccount() {
        guard persists, HostedService.isConfigured else { return }
        Task { [weak self] in
            do {
                let account = try await HostedAccount.current()
                self?.account = account
                self?.accountError = nil
            } catch {
                self?.accountError = UIText.describe(error)
            }
        }
    }

    func signIn(_ method: HostedSignIn.Method) {
        let signIn = HostedSignIn()
        accountBusy = true
        accountError = nil
        let session = ASWebAuthenticationSession(url: signIn.authorizationURL(method),
                                                 callbackURLScheme: HostedService.callbackScheme) { [weak self] url, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                defer { self.accountBusy = false }
                if let error {
                    if (error as? ASWebAuthenticationSessionError)?.code != .canceledLogin {
                        self.accountError = error.localizedDescription
                    }
                    return
                }
                guard let url, let code = signIn.code(from: url) else {
                    self.accountError = tr("没有拿到登录结果", "The sign-in didn't come back")
                    return
                }
                do {
                    let idToken = try await signIn.idToken(for: code)
                    self.account = try await HostedAccount.signIn(idToken: idToken)
                    self.choose(.provider(.hosted))
                } catch {
                    self.accountError = UIText.describe(error)
                }
            }
        }
        session.presentationContextProvider = presenter
        session.prefersEphemeralWebBrowserSession = false
        authSession = session
        if !session.start() {
            accountBusy = false
            accountError = tr("无法打开登录页面", "Couldn't open the sign-in page")
        }
    }

    func signOut() {
        try? HostedAccount.signOut()
        account = nil
    }

    func subscribe() {
        guard let account, let sub = account.sub, let url = HostedService.checkoutURL(sub: sub, email: account.email) else { return }
        NSWorkspace.shared.open(url)
    }

    func manageSubscription() {
        guard let url = URL(string: HostedService.portalLink), !HostedService.portalLink.isEmpty else { return }
        NSWorkspace.shared.open(url)
    }

    @Published private(set) var plugins: [InstalledPlugin] = []
    @Published private(set) var skippedPlugins: [PluginStore.Skipped] = []
    @Published private(set) var pluginError: String?
    var pluginsFolder = PluginStore.directory

    func refreshPlugins() {
        let (plugins, skipped) = PluginStore.load(from: pluginsFolder, or: PluginSamples.shown)
        take(plugins: plugins, skipped: skipped)
    }

    func refreshPluginsInBackground(then: @escaping @MainActor () -> Void = {}) {
        let (folder, shown) = (pluginsFolder, PluginSamples.shown)
        Task { [weak self] in
            let (plugins, skipped) = await Task.detached(priority: .userInitiated) { PluginStore.load(from: folder, or: shown) }.value
            guard let self else { return }
            self.take(plugins: plugins, skipped: skipped)
            then()
        }
    }

    private func take(plugins: [InstalledPlugin], skipped: [PluginStore.Skipped]) {
        (self.plugins, skippedPlugins) = (plugins, skipped)
        updateLibraryStatus()
        if persists, config.approveNewPlugins(plugins) {
            save()
            SuggestionsShared.settingsChanged()
        }
    }

    func uninstall(_ plugin: InstalledPlugin) {
        guard persists else { return }
        pluginError = store.uninstall(plugin)
        refreshPlugins()
        _ = LivePlugins.current(rescan: true)
        SuggestionsShared.settingsChanged()
    }

    func openPluginsFolder() {
        try? FileManager.default.createDirectory(at: PluginStore.directory, withIntermediateDirectories: true)
        NSWorkspace.shared.open(PluginStore.directory)
    }

    @Published private(set) var extensionFolders: [ExtensionStore.Folder] = []
    @Published private(set) var extensionIndex = ExtensionIndex.empty
    @Published private(set) var extensionNames: [String: String] = [:]
    @Published private(set) var skippedExtensions: [ExtensionStore.Skipped] = []
    @Published private(set) var hiddenExtensions: [String: ScriptCommand.Problem] = [:]
    @Published private(set) var snippetNames: [String: String] = [:]
    @Published private(set) var hiddenSnippets: [String: ScriptCommand.Problem] = [:]
    @Published private(set) var passwordsSaved: Set<String> = []
    @Published private(set) var passwordEndings: [String: String] = [:]
    @Published private(set) var extensionError: String?
    @Published var extensionDigests: [String: String?] = [:]
    var extensionReadSerials: [String: Int] = [:]
    var extensionSwitchPresses: [String: Int] = [:]
    var extensionSerial = 0
    @Published var extensionWork = 0
    var readExtension: (@Sendable (ScriptCommand, URL) -> String?)?

    func refreshExtensions(discover: Bool = false) {
        extensionFolders = ExtensionStore.folders(config, found: LiveExtensions.found)
        show(LiveExtensions.load(config), passwordsOffMain: false)
        if discover, persists { LiveExtensions.discoverIfDue(config, force: true) { [weak self] in self?.refreshExtensions() } }
    }

    func refreshExtensionsInBackground(discover: Bool = false) {
        extensionFolders = ExtensionStore.folders(config, found: LiveExtensions.found)
        LiveExtensions.loadInBackground(config) { [weak self] index in self?.show(index, passwordsOffMain: true) }
        if discover, persists { LiveExtensions.discoverIfDue(config, force: true) { [weak self] in self?.refreshExtensionsInBackground() } }
    }

    private func show(_ index: ExtensionIndex, passwordsOffMain: Bool) {
        extensionIndex = index
        let enabled = index.enabled(config.disabledExtensions)
        let enabledSnippets = index.enabledSnippets(config.disabledExtensions)
        let hidden = Command.hiddenScripts(enabled, custom: config.customCommands, plugins: plugins, snippets: enabledSnippets)
        let catalog = Command.catalog(config.customCommands, plugins: plugins, scripts: enabled, snippets: enabledSnippets)
        extensionNames = Dictionary(catalog.compactMap { command in command.script.map { ($0.id, command.name) } },
                                    uniquingKeysWith: { first, _ in first })
        snippetNames = Dictionary(catalog.compactMap { command -> (String, String)? in
            guard command.kind == .snippet, let bundle = command.bundle, let custom = command.custom else { return nil }
            return (bundle + "/" + custom.name, command.name)
        }, uniquingKeysWith: { first, _ in first })
        hiddenSnippets = Dictionary(Command.hiddenSnippets(enabledSnippets, scripts: enabled, custom: config.customCommands, plugins: plugins)
            .map { ($0.snippet.id, .nameTaken($0.snippet.name, by: $0.owner)) }, uniquingKeysWith: { first, _ in first })
        skippedExtensions = index.skipped
        hiddenExtensions = Dictionary(hidden.map { ($0.script.id, .nameTaken($0.script.name, by: $0.owner)) }, uniquingKeysWith: { first, _ in first })
        let bundles = persists ? index.bundles : []
        if passwordsOffMain {
            Task { [weak self] in
                let (saved, endings) = await Task.detached(priority: .userInitiated) { Self.passwords(of: bundles) }.value
                guard let self else { return }
                (self.passwordsSaved, self.passwordEndings) = (saved, endings)
            }
        } else {
            (passwordsSaved, passwordEndings) = Self.passwords(of: bundles)
        }
        readExtensionDigests()
    }

    nonisolated static func passwords(of bundles: [ExtensionBundle]) -> (saved: Set<String>, endings: [String: String]) {
        let preferences = bundles.flatMap { bundle in
            bundle.preferences.filter { $0.kind == .password }.map {
                (bundle.name + "/" + $0.name, ExtensionBundle.Preference.keychainAccount(bundle: bundle.name, name: $0.name))
            }
        }
        let saved = Set(preferences.compactMap { APIKeys.hasKeychainKey(account: $0.1) ? $0.0 : nil })
        let endings = Dictionary(preferences.compactMap { name, account in APIKeys.keyEnding(account: account).map { (name, $0) } },
                                 uniquingKeysWith: { first, _ in first })
        return (saved, endings)
    }

    func addExtensionFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = tr("添加", "Add")
        panel.message = tr("选择放脚本或扩展包的文件夹", "Choose a folder of scripts or extension bundles")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        store.addExtensionFolder(ExtensionStore.abbreviated(url.path))
        refreshExtensions()
    }

    func removeExtensionFolder(_ folder: ExtensionStore.Folder) {
        store.removeExtensionFolder(folder)
        refreshExtensions()
    }

    func revealExtensionFolder(_ folder: ExtensionStore.Folder) {
        if folder.path == ExtensionStore.defaultFolder, persists {
            try? FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true)
        }
        NSWorkspace.shared.open(folder.url)
    }

    func isEnabled(_ id: String) -> Bool { store.isEnabled(id) }

    func setEnabled(_ id: String, _ on: Bool) {
        store.setEnabled(id, on)
        refreshExtensions()
    }

    func preference(_ bundle: ExtensionBundle, _ preference: ExtensionBundle.Preference) -> String {
        store.preference(bundle, preference)
    }

    func setPreference(_ bundle: ExtensionBundle, _ preference: ExtensionBundle.Preference, _ value: String) {
        guard persists else { return }
        if preference.kind == .password {
            guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            extensionError = store.setPreference(bundle, preference, value)
        } else {
            _ = store.setPreference(bundle, preference, value)
        }
        refreshExtensions()
        reloadLists(of: bundle)
    }

    func removePassword(_ bundle: ExtensionBundle, _ preference: ExtensionBundle.Preference) {
        guard persists, preference.kind == .password else { return }
        extensionError = store.removePassword(bundle, preference)
        refreshExtensions()
        reloadLists(of: bundle)
    }

    private let library = PluginLibrary()
    @Published private(set) var libraryEntries: [PluginIndex.Entry]?
    @Published private(set) var libraryStatus: [String: PluginLibrary.Status] = [:]
    @Published private(set) var libraryBusy = false
    @Published private(set) var installingPlugin: String?
    @Published private(set) var libraryError: String?

    var libraryHost: String { library.host }

    func refreshLibrary() {
        guard !libraryBusy else { return }
        libraryBusy = true
        libraryError = nil
        let library = self.library
        Task { [weak self] in
            switch await SettingsStore.libraryEntries(library) {
            case let .success(entries):
                self?.libraryEntries = entries
                self?.updateLibraryStatus()
            case let .failure(error):
                self?.libraryError = error.message
            }
            self?.libraryBusy = false
        }
    }

    func updateLibraryStatus() {
        guard let entries = libraryEntries else { return }
        libraryStatus = Dictionary(uniqueKeysWithValues: entries.map { ($0.name, library.status(of: $0)) })
    }

    func libraryUpdate(for plugin: InstalledPlugin) -> PluginIndex.Entry? {
        guard case .update = libraryStatus[plugin.name] else { return nil }
        return libraryEntries?.first { $0.name == plugin.name }
    }

    func install(_ entry: PluginIndex.Entry) {
        guard persists, installingPlugin == nil else { return }
        installingPlugin = entry.name
        libraryError = nil
        let library = self.library
        let fresh = library.status(of: entry) == .notInstalled
        Task { [weak self] in
            let error = await SettingsStore.install(entry, from: library)
            if let error { self?.libraryError = error }
            if error == nil, fresh, self?.config.forgetPlugin(entry.name) == true { self?.save() }
            self?.installingPlugin = nil
            self?.refreshPlugins()
            _ = LivePlugins.current(rescan: true)
        }
    }

    var profileRegion: String {
        aws.status(for: config.awsProfile)?.region ?? aws.summaries.first { $0.name == config.awsProfile }?.region ?? "us-east-1"
    }

    var credentialStatus: String { aws.line(profile: config.awsProfile) }

    var credentialsReady: Bool { aws.status(for: config.awsProfile)?.isReady == true }

    @Published private(set) var installedModels: [Language: Bool] = [:]
    @Published private(set) var modelProgress: [Language: Double] = [:]
    @Published private(set) var microphone = VoiceInput.microphoneAccess
    @Published private(set) var voiceError: String?

    func refreshVoice() {
        guard Features.voiceInput else { return }
        microphone = VoiceInput.microphoneAccess
        for language in VoiceInput.downloads.keys where modelProgress[language] == nil { downloadModel(language) }
        Task { [weak self, chinese = config.typedChinese] in
            for language in [Language.chinese, .english] {
                let installed = await VoiceInput.isModelInstalled(language, chinese: chinese)
                self?.installedModels[language] = installed
            }
        }
    }

    func downloadModel(_ language: Language) {
        voiceError = nil
        modelProgress[language] = 0
        VoiceInput.startDownload(language, chinese: config.typedChinese, progress: { [weak self] in self?.modelProgress[language] = $0 }) { [weak self] error in
            self?.modelProgress[language] = nil
            if let error { self?.voiceError = tr("下载失败：", "Download failed: ") + UIText.describe(error) }
            self?.refreshVoice()
        }
    }

    func microphoneAction() {
        switch microphone {
        case .notDetermined:
            Task { [weak self] in
                _ = await VoiceInput.requestMicrophoneAccess()
                self?.microphone = VoiceInput.microphoneAccess
            }
        case .denied:
            NSWorkspace.shared.open(VoiceInput.microphoneSettingsURL)
        case .granted:
            break
        }
    }

    @Published private(set) var jargonCount = 0
    @Published private(set) var jargonExists = false

    var jargonPath: String { (config.jargonURL.path as NSString).abbreviatingWithTildeInPath }

    func refreshJargon() {
        let url = config.jargonURL
        jargonExists = FileManager.default.fileExists(atPath: url.path)
        jargonCount = jargonExists ? JargonLibrary.load(from: url).count : 0
    }

    func refreshJargonInBackground() {
        let url = config.jargonURL
        Task { [weak self] in
            let (exists, count) = await Task.detached(priority: .userInitiated) { () -> (Bool, Int) in
                let exists = FileManager.default.fileExists(atPath: url.path)
                return (exists, exists ? JargonLibrary.load(from: url).count : 0)
            }.value
            guard let self, self.config.jargonURL == url else { return }
            (self.jargonExists, self.jargonCount) = (exists, count)
        }
    }

    func chooseJargonFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText, .tabSeparatedText] + [UTType(filenameExtension: "md")].compactMap { $0 }
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = config.jargonURL.deletingLastPathComponent()
        panel.message = tr("选择你的黑话库：文本文件，每行一个词，可以加解释",
                           "Choose your jargon list: a text file, one term per line, optionally with its meaning")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        config.jargonFile = (url.path as NSString).abbreviatingWithTildeInPath
        save()
        refreshJargon()
    }

    func openJargonFile() {
        let url = config.jargonURL
        if !FileManager.default.fileExists(atPath: url.path) {
            guard persists else { return }
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(JargonLibrary.template.utf8).write(to: url, options: .withoutOverwriting)
            } catch {
                store.showSaveError(tr("无法创建黑话库：", "Couldn't create the jargon list: ") + error.localizedDescription)
                return
            }
        }
        NSWorkspace.shared.open(url)
        refreshJargon()
    }

    static var connectionTest: @MainActor (Config, @escaping Converter.CredentialLoader) async -> TestStatus = SettingsStore.testConnection

    func runTest() {
        testTask?.cancel()
        testStatus = .running
        let snapshot = config
        let resolver = aws.resolver
        testTask = Task { [weak self] in
            defer { self?.aws.refresh(profile: snapshot.awsProfile) }
            let status = await Self.connectionTest(snapshot) { try await resolver.resolve(profile: $0, forceRefresh: true) }
            self?.testStatus = status
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    @StateObject private var personalDictionaries = OffMainPublishLog.watched(PersonalDictionariesModel())
    @State private var customModel = false
    @State private var customProviderModel = false
    @State private var pluginToRemove: InstalledPlugin?
    @State private var pluginToInstall: PluginIndex.Entry?
    @State private var commandEdit: CommandEdit?
    @State private var commandToDelete: CustomCommand?
    @State private var refusedToDelete: CustomCommand.Refused?
    @State private var editingKey: Provider?
    @State private var keySheet: KeySheetRequest?
    @State private var editingNotionToken = false
    @State var page: SettingsPage
    @State private var query = ""
    @State private var chosen = 0
    @FocusState private var searchFocused: Bool
    @State private var openChip: Input?
    private let chipShown: Input?
    @State private var aiMore = SettingsDisclosure()
    @State private var troubleshooting = false
    @State var foldersAndSources = SettingsDisclosure()
    @State private var showsOtherFolders = false
    @ObservedObject private var packs = LanguagePackManager.shared
    @ObservedObject private var codingPacks = CodingPackManager.shared
    @ObservedObject private var extensionSources = ExtensionSourceController.shared
    @State private var packToRemove: LanguagePack?
    @State private var packToDelete: LanguagePack?
    @ObservedObject var assistant: AssistantModel

    private let keySheetShown: Provider?
    private let troubleshootShown: Bool
    private let learnedShown: Bool

    @MainActor
    init(model: SettingsModel, page: SettingsPage? = nil, inputTab: Input? = nil, keySheetShown: Provider? = nil,
         assistant: AssistantModel? = nil, query: String = "", troubleshootShown: Bool = false, learnedShown: Bool = false) {
        self.model = model
        self.keySheetShown = keySheetShown
        self.troubleshootShown = troubleshootShown
        self.learnedShown = learnedShown
        _assistant = ObservedObject(wrappedValue: assistant ?? .shared)
        chipShown = inputTab
        _page = State(initialValue: page ?? Self.firstPage)
        _query = State(initialValue: query)
    }

    static let firstPage = SettingsPage.common

    static let addOutputLanguageID = "outputLanguages.add"

    private func shown() {
        UIText.commandTrigger = model.config.commandTrigger
        assistant.expireUndo()
        assistant.dropStalePreview()
        assistant.probe()
        model.windowShown(discoverExtensions: page == .commands)
    }

    @ViewBuilder var loadErrorSection: some View {
        if let loadError = model.loadError {
            Section {
                Label(tr("配置文件有误，未做修改：", "The config file has an error and was left as is: ") + loadError,
                      systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
                Button(tr("打开配置文件", "Open Config File")) { NSWorkspace.shared.open(model.configURL) }
            }
        }
    }

    var actionKeyRow: some View {
        LabeledContent {
            KeyRecorder(key: $model.config.actionKey)
        } label: {
            titled(SettingsSpot.actionKey.title, Self.actionKeyNote(model.config.actionKey, trigger: model.config.commandTrigger))
        }
        .settingsRow(.actionKey, shown: model.spot)
    }

    @ViewBuilder var typeOutSection: some View {
        Section {
            Toggle(isOn: $model.config.typeOut) {
                titled(.typeOut)
            }
            .settingsRow(.typeOut, shown: model.spot)
            if model.config.typeOut {
                LabeledContent(tr("打字速度", "Typing speed")) {
                    HStack(spacing: 8) {
                        Text(tr("慢", "Slow")).font(.caption).foregroundStyle(.secondary)
                        Slider(value: Binding(get: { TypeOut.position(of: model.config.typeOutRate) },
                                              set: { model.config.typeOutRate = Self.roundedRate(TypeOut.rate(at: $0)) }))
                            .frame(width: 180)
                        Text(tr("快", "Fast")).font(.caption).foregroundStyle(.secondary)
                        Text(Self.rateLabel(model.config.typeOutRate)).monospacedDigit().frame(minWidth: 92, alignment: .trailing)
                    }
                }
                Toggle(tr("忽快忽慢（像真人打字）", "Speed up and slow down (like a person)"), isOn: $model.config.typeOutVaries)
                Toggle(isOn: $model.config.typeOutMistakes) {
                    titled(tr("偶尔打错再改", "Make occasional typos and fix them"), Self.typoNote)
                }
            }
        }
        .disabled(!model.canSave)
    }

    static var typoNote: String {
        tr("偶尔按到旁边的键或多打一个字母，马上改回来，终端里不打错；打完的文字一字不差。",
           "Now and then a neighboring key or a doubled letter, fixed at once and never in a terminal: the text ends up exactly the result.")
    }

    private var switchKeyRow: some View {
        LabeledContent {
            Picker("", selection: $model.config.switchKey) {
                ForEach(SwitchKey.allCases, id: \.self) { Text(UIText.name($0)).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
        } label: {
            if let note = UIText.switchKeyHelp(model.config.switchKey) {
                titled(SettingsSpot.switchKey.title, note)
            } else {
                Text(SettingsSpot.switchKey.title)
            }
        }
        .settingsRow(.switchKey, shown: model.spot)
    }

    @ViewBuilder var typingSection: some View {
        if !model.config.useSelection {
            Section {
                RestoreDefaultRow(title: SettingsSpot.useSelection.title + tr("：", ": ") + tr("关", "Off"),
                                  note: RestoreDefaultRow.defaultIs(tr("开", "On"))) {
                    model.config.useSelection = true
                }
                .settingsRow(.useSelection, shown: model.spot)
            }
            .disabled(!model.canSave)
        }
    }

    @ViewBuilder var appearanceSection: some View {
        Section {
            Toggle(isOn: Binding(get: { model.config.menuBarIcon }, set: { model.setMenuBarIcon($0) })) {
                titled(.menuBarIcon)
            }
            .settingsRow(.menuBarIcon, shown: model.spot)
            .disabled(!model.canSave)
            Picker(SettingsSpot.interfaceLanguage.title,
                   selection: Binding(get: { InterfaceLanguage.code(forSetting: model.config.uiLanguage, shipped: UIText.shipped) },
                                      set: { model.setUILanguage($0.map(InterfaceLanguage.setting(for:))) })) {
                Text(tr("跟随系统", "Follow the system")).tag(String?.none)
                Divider()
                ForEach(UIText.shipped, id: \.self) { code in
                    Text(InterfaceLanguage.name(code)).tag(String?.some(code))
                }
            }
            .pickerStyle(.menu)
            .settingsRow(.interfaceLanguage, shown: model.spot)
            CandidatePanelRows(model: model, rows: .keyHints)
        }
    }

    @ViewBuilder var inputSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    titled(SettingsSpot.inputLanguages.title,
                           UIText.inputLanguagesHelp(model.config.switchKey, switches: model.config.inputs.count > 1))
                    Spacer()
                }
                HStack(spacing: 6) {
                    LanguageChips(items: model.config.inputLanguages,
                                  name: { SessionText.inputName($0, language: UIText.language, chinese: model.config.typedChinese) },
                                  firstNote: tr("默认", "default"),
                                  keepsOne: !(model.config.inputLanguages.count == 1 && model.config.inputLanguages.first != .english),
                                  reorder: { model.config.setOrder($0) }, remove: removeInputLanguage,
                                  move: { language, step in model.store.moveInputLanguage(language, by: step) })
                    if let coding = model.config.codingLanguage { codeChip(coding) }
                    addInputMenu
                }
            }
            .settingsRow(.inputLanguages, shown: model.spot)
            ForEach(LanguagePack.catalog) { pack in packRow(pack) }
            CodeInputRow(model: model)
            if Features.voiceInput { VoiceInputRows(model: model) }
            if model.config.inputLanguages.contains(.chinese) { ChineseTypingRows(model: model) }
            switchKeyRow
            CandidatePanelRows(model: model, rows: .layout)
        } header: {
            SectionTitle(tr("打字", "Typing", key: "settings.typing"), icon: CommandIcons.input)
        }
        .disabled(!model.canSave)
        .onChange(of: model.spot) { openChipOfSpot() }
        .onAppear { openChipOfSpot() }
    }

    private func openChipOfSpot() {
        guard let chip = model.spot?.chip, model.config.inputs.contains(chip) else { return }
        DispatchQueue.main.async { openChip = chip }
    }

    private func codeChip(_ coding: String) -> some View {
        let open = openChip == .code
        let name = tr("代码", "Code") + " · " + CodingLanguagePack.title(of: coding, installed: codingPacks.installed)
        return HStack(spacing: 2) {
            Text(name).foregroundStyle(open ? .primary : .secondary)
            Button { model.config.codingLanguage = nil } label: { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.borderless)
                .help(tr("移除\(name)", "Remove \(name)")).accessibilityLabel(tr("移除\(name)", "Remove \(name)"))
        }
        .padding(.horizontal, 6).padding(.vertical, 2)
        .background(open ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.1), in: Capsule())
        .overlay(Capsule().strokeBorder(open ? Color.accentColor.opacity(0.7) : .clear, lineWidth: 1))
    }

    private var addInputMenu: some View {
        let languages = model.config.inputLanguages
        let missing = Language.allCases.filter { !languages.contains($0) }
        let full = languages.count >= Config.maxInputLanguages
        let codeAdded = model.config.codingLanguage != nil
        return Menu(tr("添加…", "Add…")) {
            ForEach(missing, id: \.self) { language in
                let download = !packs.isUsable(language)
                Button(SessionText.inputName(language, language: UIText.language, chinese: model.config.typedChinese)
                       + (download ? tr("（下载语言包）", " (downloads a language pack)") : "")) {
                    addInputLanguage(language)
                }
                .disabled(full || LanguagePack.for(language).map(isDownloading) ?? false)
            }
            if !missing.isEmpty { Divider() }
            Text(tr("更多输入语言即将支持", "More input languages are coming"))
            if !codeAdded {
                Divider()
                Section(tr("代码", "Code")) {
                    ForEach(CodingLanguagePack.offered, id: \.language) { offered in
                        let download = !codingPacks.installed.contains { $0.language == offered.language }
                        Button(offered.title + (download ? tr("（下载语言包）", " (downloads a language pack)") : "")) {
                            CodeInputSettings.pick(offered.language, model: model)
                        }
                        .disabled(codingPacks.isDownloading(offered.language))
                    }
                }
            }
        }
        .fixedSize()
        .disabled(full && codeAdded)
        .help(full ? tr("最多 \(Config.maxInputLanguages) 种输入语言", "Up to \(Config.maxInputLanguages) input languages")
                   : tr("添加输入语言", "Add an input language"))
    }

    @ViewBuilder var aiCommandsSection: some View {
        Section {
            Text(model.triggered(tr("打 @ 加名字使用。预设的也可以改名字和提示词，移除后还能加回来。",
                                    "Type @ and the name. The presets can be renamed and edited too, and added back once removed.")))
                .font(.callout).foregroundStyle(.secondary)
                .settingsRow(.aiCommands, shown: model.spot)
            AICommandsList(model: model)
            if model.config.improveTranslates {
                RestoreDefaultRow(title: SettingsSpot.improveTranslates.title + tr("：", ": ") + tr("开", "On"),
                                  note: RestoreDefaultRow.defaultIs(tr("关", "Off"))) {
                    model.config.improveTranslates = false
                }
                .settingsRow(.improveTranslates, shown: model.spot)
            }
            if Self.showsJargon(model.config) || model.jargonExists {
                LabeledContent {
                    HStack(spacing: 8) {
                        Text(model.jargonExists ? tr("\(model.jargonCount) 个词", "\(model.jargonCount) terms") : tr("未设置", "Not set"))
                            .foregroundStyle(.secondary)
                        Button(tr("选择文件…", "Choose File…")) { model.chooseJargonFile() }
                        Button(model.jargonExists ? tr("打开", "Open") : tr("新建", "New")) { model.openJargonFile() }
                    }
                } label: {
                    titled(SettingsSpot.jargonList.title, model.jargonExists ? model.jargonPath
                           : model.triggered(tr("@improve 的提示词要黑话时用的词表：文本文件，每行一个词，可以加解释。",
                                                "The terms @improve uses when its prompt asks for jargon: a text file, one term per line, optionally with its meaning.")))
                }
                .settingsRow(.jargonList, shown: model.spot)
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    titled(SettingsSpot.questionContinueIn.title,
                           model.triggered(tr("@question 或 AI 命令的对话里按 ⌘⏎，到这些地方接着聊；第一个是默认。",
                                              "⌘⏎ in a conversation of @question or an AI command continues it in one of these; the first is the default.")))
                    Spacer()
                    let missing = model.missingContinueChoices
                    if !missing.isEmpty {
                        Menu(tr("添加…", "Add…")) {
                            ForEach(missing, id: \.self) { destination in
                                Button(SessionText.name(destination, picked: model.config.agent,
                                                        custom: model.config.agentCommand, language: UIText.language)) {
                                    model.addContinueIn(destination)
                                }
                            }
                        }
                        .fixedSize()
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    LanguageChips(items: model.continueChoices,
                                  name: {
                                      SessionText.shortName($0, picked: model.config.agent, custom: model.config.agentCommand,
                                                            language: UIText.language)
                                  },
                                  firstNote: tr("默认", "default"),
                                  reorder: { model.setContinueIn($0) }, remove: { model.removeContinueIn($0) })
                        .fixedSize()
                }
            }
            .settingsRow(.questionContinueIn, shown: model.spot)
            Toggle(isOn: Binding(get: { model.config.rememberQuestions }, set: { model.setRememberQuestions($0) })) {
                titled(SettingsSpot.rememberQuestions.title,
                       model.triggered(tr("@question 后面不打字就列出最近 \(QuestionHistory.limit) 个问题和答案；关掉会忘掉它们。",
                                          "@question with nothing after it lists your last \(QuestionHistory.limit) questions and their answers; turning it off forgets them.")))
            }
            .settingsRow(.rememberQuestions, shown: model.spot)
            RecentQuestionsRow(model: model)
        } header: {
            SectionTitle(tr("AI 命令", "AI Commands"), icon: CommandIcons.icon(for: .improve))
        }
        .disabled(!model.canSave)
    }

    var outputLanguagesRow: some View {
        LabeledContent {
            HStack(spacing: 6) {
                let chinese = model.config.typedChinese
                LanguageChips(items: model.config.outputLanguages, name: { UIText.name($0, typing: chinese) },
                              firstNote: nil,
                              reorder: { model.config.setOrder($0) }, remove: removeOutputLanguage)
                Menu(tr("添加…", "Add…")) {
                    ForEach(OutputLanguage.catalog.filter { !model.config.outputLanguages.contains($0) }) { language in
                        Button(UIText.name(language, typing: chinese)) { addOutputLanguage(language) }
                    }
                }
                .fixedSize()
                .accessibilityIdentifier(Self.addOutputLanguageID)
            }
        } label: {
            if model.config.hasLanguageToTranslateInto {
                titled(SettingsSpot.outputLanguages.title, tr("每种一行，拖动排序", "A line in each; drag to reorder"))
            } else {
                let typed = model.config.inputLanguages.map { UIText.name(model.config.typedLanguage($0)) }.joined(separator: tr("、", ", "))
                VStack(alignment: .leading, spacing: 2) {
                    Text(SettingsSpot.outputLanguages.title)
                    Text(tr("再加一种\(typed)以外的语言：句子不会翻译成它本来的语言",
                            "Add one besides \(typed): a sentence isn't translated into its own language"))
                        .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .settingsRow(.outputLanguages, shown: model.spot)
    }

    static func showsJargon(_ config: Config) -> Bool {
        config.jargonFile != nil || config.improveAsksForJargon
    }

    @ViewBuilder var autocompleteSection: some View {
        Section {
            Toggle(isOn: Binding(get: { model.config.autocomplete && model.fastConfig != nil }, set: { model.setAutocomplete($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(SettingsSpot.autocomplete.title)
                    Text(SettingsSpot.autocomplete.note ?? "").font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let fast = model.fastConfig, let destination = AutocompleteSwitch.destination(fast) {
                        Text(destination).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .disabled(model.fastConfig == nil)
            .settingsRow(.autocomplete, shown: model.spot)
            if model.fastConfig == nil {
                Text(tr("选了 CLI、又没有更快的 AI 时，续写不会运行（设置 →「AI」）", "With a CLI chosen and no faster AI, autocomplete doesn't run (Settings → AI)"))
                    .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
        }
        .disabled(!model.canSave)
    }

    @ViewBuilder var commandsSection: some View {
        Section {
            let commands = model.config.customCommands.filter { $0.type != .prompt }
            let rows = model.rows(.commands, total: commands.count,
                                  always: commands.indices.filter { CustomCommandRow.isPinned(commands[$0], model.config) })
            ForEach(rows.shownIndexes, id: \.self) { index in
                CustomCommandRow(model: model, command: commands[index],
                                 edit: { commandEdit = CommandEdit(index: index, command: commands[index]) },
                                 remove: { commandToDelete = commands[index] })
            }
            if rows.needsToggle { CollapsibleRowsToggle(rows: rows, kind: .commands) { model.toggleList(.commands) } }
            ForEach(Array(model.config.refusedCustomCommands.enumerated()), id: \.offset) { _, refused in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange).frame(width: 20)
                        Text(model.config.commandTrigger + (refused.name ?? "?")).font(.body.monospaced())
                        Spacer()
                        Button(tr("移除…", "Remove…")) { refusedToDelete = refused }
                    }
                    Text(UIText.describe(refused)).font(.caption).foregroundStyle(.orange).padding(.leading, 36)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button(tr("添加命令…", "Add Command…")) {
                commandEdit = CommandEdit(index: nil, command: CustomCommand(name: "", type: .run))
            }
        } header: {
            SectionTitle(SettingsSpot.customCommands.title, icon: CommandIcons.commands)
                .settingsRow(.customCommands, shown: model.spot)
        } footer: {
            Text(tr("保存后，在任意输入框开头打 @ 加名字就能用，和 @improve 一样。",
                    "Once saved, type @ and its name at the start of any text field, like @improve.")
                    .replacingOccurrences(of: "@", with: model.config.commandTrigger))
                .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        }
        .disabled(!model.canSave)
    }

    @ViewBuilder var extensionsSection: some View {
        Section {
            let (bundles, loose) = (model.extensionIndex.bundles, model.extensionIndex.commands.filter { $0.source.bundleName == nil })
            let rows = model.rows(.extensions, total: bundles.count + loose.count)
            ForEach(rows.shown(bundles), id: \.name) { bundle in bundleRow(bundle) }
            ForEach(rows.shown(loose, from: bundles.count), id: \.id) { command in extensionRow(command) }
            if rows.needsToggle { CollapsibleRowsToggle(rows: rows, kind: .extensions) { model.toggleList(.extensions) } }
            ForEach(model.skippedExtensions, id: \.self) { skipped in
                let file = skipped.file.lastPathComponent == ExtensionBundle.manifestName
                    ? skipped.file.deletingLastPathComponent().lastPathComponent + "/" + skipped.file.lastPathComponent
                    : skipped.file.lastPathComponent
                Label(tr("没有加载 \(file)：", "Not loaded, \(file): ") + UIText.describe(skipped.problem, file: skipped.file),
                      systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange)
            }
            if model.extensionIndex.commands.isEmpty, model.skippedExtensions.isEmpty {
                Text(tr("还没有扩展。把脚本、扩展包或 Raycast 的脚本命令放进「文件夹和来源…」里的文件夹就行。",
                        "No extensions yet. Put scripts, extension bundles or Raycast Script Commands in a folder under “Folders and sources…”."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let error = model.extensionError { Text(error).foregroundStyle(.red) }
        } header: {
            SectionTitle(SettingsSpot.scriptExtensions.title, icon: CommandIcons.scripts)
                .settingsRow(.scriptExtensions, shown: model.spot)
        } footer: {
            Text(tr("每个脚本是一个 @ 命令，名字取自文件名（convert-timestamp.sh → @converttimestamp），写法见 docs/extensions.md。",
                    "Each script is an @ command named after its file (convert-timestamp.sh → @converttimestamp); see docs/extensions.md.")
                    .replacingOccurrences(of: "@", with: model.config.commandTrigger))
                .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        }
        .disabled(!model.canSave)
    }

    @ViewBuilder var extensionFolderRows: some View {
        HStack {
            Button(tr("打开插件文件夹", "Open Plugins Folder")) { model.openPluginsFolder() }
            Button(tr("刷新", "Refresh")) { model.refreshPlugins() }
        }
        Toggle(isOn: $model.config.findRaycastScripts) {
            titled(tr("自动查找 Raycast 脚本", "Find Raycast scripts automatically"),
                   tr("用聚焦（Spotlight）找带 @raycast 元数据的脚本，它们所在的文件夹会列在下面，用不着的可以隐藏。",
                      "Spotlight finds scripts with @raycast metadata; their folders are listed below, and you can hide the ones you don't want."))
        }
        let (bringing, others) = foldedFolders
        ForEach(bringing, id: \.path) { folder in folderRow(folder) }
        if !others.isEmpty {
            DisclosureGroup(isExpanded: $showsOtherFolders) {
                ForEach(others, id: \.path) { folder in folderRow(folder) }
            } label: {
                Label(others.count == 1 ? tr("另外 1 个文件夹没有新命令", "1 more folder with no new commands")
                          : tr("另外 \(others.count) 个文件夹没有新命令", "\(others.count) more folders with no new commands"),
                      systemImage: "folder").foregroundStyle(.secondary)
            }
            .disclosureGroupStyle(RowDisclosureStyle())
        }
        Button(tr("添加文件夹…", "Add Folder…")) { model.addExtensionFolder() }
        if !model.extensionIndex.identical.isEmpty {
            let identical = model.extensionIndex.identical
            Label(identical.count == 1 ? tr("跳过了 1 个完全相同的副本", "Skipped 1 identical copy")
                      : tr("跳过了 \(identical.count) 个完全相同的副本", "Skipped \(identical.count) identical copies"),
                  systemImage: "doc.on.doc")
                .font(.caption).foregroundStyle(.secondary)
                .help(identical.map { ExtensionStore.abbreviated($0.path) }.joined(separator: "\n"))
        }
    }

    private var foldedFolders: (bringing: [ExtensionStore.Folder], others: [ExtensionStore.Folder]) {
        let files = model.extensionIndex.commands.map { $0.file.resolvingSymlinksInPath().path }
            + model.extensionIndex.bundles.map { $0.folder.resolvingSymlinksInPath().path + "/" }
        func brings(_ folder: ExtensionStore.Folder) -> Bool {
            let root = folder.url.resolvingSymlinksInPath().path + "/"
            return !folder.hidden && files.contains { $0.hasPrefix(root) }
        }
        var bringing: [ExtensionStore.Folder] = [], others: [ExtensionStore.Folder] = []
        for folder in model.extensionFolders {
            if brings(folder) { bringing.append(folder) } else { others.append(folder) }
        }
        return (bringing, others)
    }

    private func folderRow(_ folder: ExtensionStore.Folder) -> some View {
        HStack {
            Image(systemName: folder.found ? "sparkle.magnifyingglass" : "folder").foregroundStyle(.secondary)
                .frame(width: 20)
            Text(folder.path).font(.body.monospaced()).lineLimit(1).truncationMode(.middle)
                .foregroundStyle(folder.hidden ? .secondary : .primary)
            Text(folder.hidden ? tr("自动找到 · 已隐藏", "found · hidden") : folder.found ? tr("自动找到", "found") : tr("添加的", "added"))
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button(tr("在访达中显示", "Show in Finder")) { model.revealExtensionFolder(folder) }
            Button(folder.found ? (folder.hidden ? tr("显示", "Show") : tr("隐藏", "Hide")) : tr("移除", "Remove")) {
                model.removeExtensionFolder(folder)
            }
        }
    }

    @ViewBuilder private func bundleRow(_ bundle: ExtensionBundle) -> some View {
        let on = model.isEnabled(bundle.name)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "shippingbox.fill").foregroundStyle(.secondary).frame(width: 20)
                Text(bundle.title).fontWeight(.medium)
                Text([bundle.version, bundle.author].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Toggle("", isOn: Binding(get: { on }, set: { model.setEnabled(bundle.name, $0) })).labelsHidden().toggleStyle(.switch)
                    .controlSize(.small)
            }
            ForEach(bundle.preferences, id: \.name) { preference in
                PreferenceField(preference: preference, value: model.preference(bundle, preference),
                                saved: model.passwordsSaved.contains(bundle.name + "/" + preference.name),
                                save: { model.setPreference(bundle, preference, $0) },
                                ending: model.passwordEndings[bundle.name + "/" + preference.name],
                                remove: { model.removePassword(bundle, preference) })
                .padding(.leading, 28)
            }
            if on {
                ForEach(model.extensionIndex.commands.filter { $0.source.bundleName == bundle.name }, id: \.id) { command in
                    extensionRow(command).padding(.leading, 28)
                }
            }
        }
    }

    private func extensionRow(_ command: ScriptCommand) -> some View {
        let hidden = model.hiddenExtensions[command.id]
        let on = model.isEnabled(command.id) && hidden == nil
        let name = model.extensionNames[command.id] ?? command.name
        let input = command.input == .none ? tr("不用输入", "no input")
            : command.arguments.count == 1 ? tr("1 个参数", "1 argument") : tr("\(command.arguments.count) 个参数", "\(command.arguments.count) arguments")
        let traits = [command.background ? tr("后台", "background") : UIText.name(command.output), input,
                      command.status != nil ? tr("状态", "status") : nil].compactMap { $0 }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                IconTile(icon: CommandIcons.icon(for: command))
                Text(model.config.commandTrigger + name).font(.body.monospaced()).foregroundStyle(on ? .primary : .secondary)
                Text(command.title).lineLimit(1).foregroundStyle(on ? .primary : .secondary)
                if command.source == .raycast { Text("Raycast").font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Text(traits).font(.caption).foregroundStyle(.secondary)
                Toggle("", isOn: Binding(get: { model.isEnabled(command.id) }, set: { model.setEnabled(command.id, $0) }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            if let description = command.description {
                Text(description).font(.caption).foregroundStyle(.secondary).lineLimit(2).padding(.leading, 28)
            }
            if let hidden {
                Label(tr("没有加载：", "Not loaded: ") + UIText.describe(hidden, file: command.file), systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange).padding(.leading, 28)
            }
            if command.completion != nil, model.isEnabled(command.id) {
                ScriptCompletionView(model: model, command: command).padding(.top, 2)
                if command.hasSuggestions { CommandListSwitch(model: model, id: command.id, name: name).padding(.top, 4) }
            }
        }
        .help(ExtensionStore.abbreviated(command.file.path))
    }

    @ViewBuilder var pluginsSection: some View {
        Section {
            let rows = model.rows(.plugins, total: model.plugins.count)
            ForEach(rows.shown(model.plugins), id: \.name) { plugin in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        IconTile(icon: CommandIcons.icon(for: plugin))
                        Text(model.config.commandTrigger + plugin.name).font(.body.monospaced()).fixedSize()
                        Text(PanelPresenter.withTrigger(plugin.manifest.summary?.text(chinese: UIText.chinese) ?? "", model.config.commandTrigger)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        if let update = model.libraryUpdate(for: plugin) {
                            Button(tr("更新到 \(update.version)", "Update to \(update.version)")) { pluginToInstall = update }
                        }
                        Button(tr("移除…", "Remove…")) { pluginToRemove = plugin }
                    }
                    Text(pluginDetail(plugin)).font(.caption).foregroundStyle(.secondary)
                    PluginCompletionsView(model: model, plugin: plugin).padding(.top, 4)
                }
            }
            if rows.needsToggle { CollapsibleRowsToggle(rows: rows, kind: .plugins) { model.toggleList(.plugins) } }
            ForEach(model.skippedPlugins, id: \.folder) { skipped in
                Label(tr("没有加载 \(skipped.folder)：", "Not loaded, \(skipped.folder): ") + skipped.reason,
                      systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange)
            }
            if model.plugins.isEmpty, model.skippedPlugins.isEmpty {
                Text(tr("还没有插件。插件是别人写好的 @ 命令，比如 @stock 查股价；装好后和其他命令一样用。",
                        "No plugins yet. Plugins are ready-made @ commands, like @stock for stock quotes; once installed they work like any command.")
                        .replacingOccurrences(of: "@", with: model.config.commandTrigger))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let error = model.pluginError { Text(error).foregroundStyle(.red) }
            pluginLibrary
        } header: {
            SectionTitle(SettingsSpot.plugins.title, icon: CommandIcons.plugins)
                .settingsRow(.plugins, shown: model.spot)
        }
        .disabled(!model.canSave)
    }

    @ViewBuilder var providerSection: some View {
        let facts = model.aiFacts
        let chosen = model.config.ai
        Section {
            if model.aiCards.choosing {
                AIChoiceSettings(model: model)
            } else {
                AIChosenRow(choice: chosen, status: facts.status(chosen, config: model.config)) {
                    withAnimation(.easeOut(duration: 0.15)) { model.changeAICards { $0.change() } }
                }
                .settingsRow(.provider, shown: model.spot)
                .onAppear { model.aiPageShown() }
                switch chosen {
                case let .cli(agent):
                    AISessionRows(model: model, agent: agent, status: facts.status(chosen, config: model.config))
                case .provider(.bedrock): bedrockSettings
                case .provider(.hosted): hostedSettings
                case .provider(.apple): appleSettings
                case let .provider(provider): apiKeySettings(provider)
                }
                if chosen.provider != nil {
                    HStack {
                        Button(SettingsSpot.testConnection.title) { model.runTest() }
                            .disabled(model.testStatus == .running)
                        switch model.testStatus {
                        case .idle: EmptyView()
                        case .running: ProgressView().controlSize(.small)
                        case let .passed(text): Text("✓ \(text)").foregroundStyle(.green).textSelection(.enabled)
                        case let .failed(text): Text("✗ \(text)").foregroundStyle(.red).textSelection(.enabled)
                        }
                    }
                    .settingsRow(.testConnection, shown: model.spot)
                }
            }
        } header: {
            AISectionHeader(cli: model.config.ai.agent != nil)
        }
        .disabled(!model.canSave)
    }

    @ViewBuilder var notesSection: some View {
        Section {
            Picker(tr("存到", "Save to"), selection: Binding(get: { model.config.notes.destination }, set: { destination in
                DispatchQueue.main.async { model.setNotesDestination(destination) }
            })) {
                Text(tr("备忘录", "Notes")).tag(NoteSettings.Destination.notes)
                Text("Notion").tag(NoteSettings.Destination.notion)
                Text(tr("文件夹（Obsidian 等）", "Folder (Obsidian or any)")).tag(NoteSettings.Destination.folder)
            }
            switch model.config.notes.destination {
            case .notes:
                EmptyView()
            case .folder:
                HStack {
                    Text(model.config.notes.folder ?? "").font(.callout.monospaced()).lineLimit(1).truncationMode(.middle)
                        .textSelection(.enabled)
                    Spacer()
                    Button(tr("选择文件夹…", "Choose Folder…")) { model.chooseNotesFolder() }
                }
                if model.config.notes.folderURL == nil {
                    Text(tr("还没选文件夹：笔记先存到备忘录", "No folder chosen: notes go to Notes until you choose one"))
                        .foregroundStyle(.orange)
                } else if model.notesFolderMissing {
                    Text(NoteError.folderMissing(path: "").message(language: UIText.language)).foregroundStyle(.red)
                }
            case .notion:
                HStack {
                    Button(tr("创建集成…", "Create Integration…")) { NSWorkspace.shared.open(NotionAPI.integrationsPage) }
                    Text(tr("新建集成 → 内部 → 复制令牌", "New integration → Internal → copy the token"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                LabeledContent(tr("令牌", "Token")) {
                    KeyRowContent(state: model.notionTokenState, missing: tr("还没有设置", "Not set yet"),
                                  prompt: tr("粘贴 Notion 集成的令牌", "Paste a Notion integration token"),
                                  removeTitle: { everywhere in
                                      everywhere ? tr("从你所有的 Mac 上移除 Notion 令牌？", "Remove the Notion token from all your Macs?")
                                          : tr("从这台 Mac 上移除 Notion 令牌？", "Remove the Notion token from this Mac?")
                                  },
                                  save: { model.saveNotionToken($0) },
                                  remove: model.notionTokenSource == .keychain ? { model.removeNotionToken() } : nil,
                                  editing: $editingNotionToken)
                }
                if let error = model.notionTokenError { Text(error).foregroundStyle(.red) }
                Text(tr("在 Notion 里打开那个页面 → ··· → 连接 → 加上你的集成", "In Notion, open the page → ··· → Connections → add your integration"))
                    .font(.caption).foregroundStyle(.secondary)
                LabeledContent(tr("页面或数据库链接", "Page or database link")) {
                    TextField("", text: $model.notionLink, prompt: Text(verbatim: "https://www.notion.so/…"))
                        .onSubmit { model.testNotes() }
                }
                HStack {
                    Button(tr("测试", "Test")) { model.testNotes() }
                        .disabled(model.notesTestStatus == .running
                                  || (model.notionLink.trimmingCharacters(in: .whitespaces).isEmpty && model.config.notes.notion == nil))
                    switch model.notesTestStatus {
                    case .idle:
                        if let target = model.config.notes.notion {
                            Text(target.label(language: UIText.language)).foregroundStyle(.secondary).textSelection(.enabled)
                        }
                    case .running: ProgressView().controlSize(.small)
                    case let .passed(text): Text("✓ \(text)").foregroundStyle(.green).textSelection(.enabled)
                    case let .failed(text): Text("✗ \(text)").foregroundStyle(.red).textSelection(.enabled)
                    }
                }
            }
        } header: {
            SectionTitle(model.triggered(tr("笔记（@note）", "Notes (@note)")), icon: CommandIcons.icon(for: .note))
        }
        .disabled(!model.canSave)
    }

    @ViewBuilder var requestSection: some View {
        let defaults = Config.default
        let usesTemperature = model.config.provider == .bedrock || model.config.provider == .apple
        let effort = model.config.provider.needsKey ? model.providerSettings(model.config.provider).effort : nil
        let defaultEffort = ProviderSettings.defaults(for: model.config.provider).effort
        let shows = model.config.maxTokens != defaults.maxTokens || model.config.timeoutSeconds != defaults.timeoutSeconds
            || (usesTemperature && model.config.temperature != defaults.temperature) || (effort != nil && effort != defaultEffort)
        if shows {
            Section {
                if model.config.maxTokens != defaults.maxTokens {
                    RestoreDefaultRow(title: tr("最多输出 \(model.config.maxTokens) tokens", "Up to \(model.config.maxTokens) output tokens"),
                                      note: RestoreDefaultRow.defaultIs("\(defaults.maxTokens)")) { model.config.maxTokens = defaults.maxTokens }
                }
                if usesTemperature, model.config.temperature != defaults.temperature {
                    RestoreDefaultRow(title: model.config.temperature.map { "temperature " + String(format: "%.1f", $0) }
                                          ?? tr("不发 temperature", "No temperature sent"),
                                      note: RestoreDefaultRow.defaultIs(defaults.temperature.map { String(format: "%.1f", $0) } ?? "-")) {
                        model.config.temperature = defaults.temperature
                    }
                }
                if model.config.timeoutSeconds != defaults.timeoutSeconds {
                    RestoreDefaultRow(title: tr("超时 \(Int(model.config.timeoutSeconds)) 秒", "Timeout \(Int(model.config.timeoutSeconds)) s"),
                                      note: RestoreDefaultRow.defaultIs(tr("\(Int(defaults.timeoutSeconds)) 秒", "\(Int(defaults.timeoutSeconds)) s"))) {
                        model.config.timeoutSeconds = defaults.timeoutSeconds
                    }
                }
                if let effort, effort != defaultEffort {
                    RestoreDefaultRow(title: tr("思考", "Thinking") + tr("：", ": ") + (effort.isEmpty ? tr("未设置", "Not set") : effort),
                                      note: RestoreDefaultRow.defaultIs(defaultEffort.map { $0.isEmpty ? tr("未设置", "Not set") : $0 } ?? tr("未设置", "Not set"))) {
                        model.store.setProviderField(model.config.provider, \.effort, to: "", empty: nil)
                    }
                }
            } header: {
                SectionTitle(tr("模型参数", "Model Settings"), icon: CommandIcons.provider)
            }
            .disabled(!model.canSave)
        }
    }

    @ViewBuilder var filesSection: some View {
        Section {
            let path = (model.configURL.path as NSString).abbreviatingWithTildeInPath
            LabeledContent {
                Button(tr("打开", "Open")) { NSWorkspace.shared.open(model.configURL) }
            } label: {
                titled(SettingsSpot.configFile.title, path)
            }
            .settingsRow(.configFile, shown: model.spot)
            LabeledContent {
                Button(tr("打开", "Open")) { NSWorkspace.shared.open(RimeDirectories.user) }
            } label: {
                titled(.rimeFolder)
            }
            .settingsRow(.rimeFolder, shown: model.spot)
            if let saveError = model.saveError {
                Text(saveError).foregroundStyle(.red)
            }
        } header: {
            SectionTitle(tr("文件", "Files"), icon: CommandIcons.advanced)
        } footer: {
            Text(tr("改完立即生效，不用重启。", "Changes apply right away, with no restart."))
                .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var sidebar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(tr("搜索设置…", "Search settings…"), text: $query)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
                    .onSubmit { pick(chosen) }
                    .onKeyPress(.upArrow) { moveChoice(-1) }
                    .onKeyPress(.downArrow) { moveChoice(1) }
                    .onKeyPress(.escape) {
                        guard !query.isEmpty else { return .ignored }
                        query = ""
                        return .handled
                    }
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                        .accessibilityLabel(tr("清除搜索", "Clear the search"))
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(Capsule().fill(Color(nsColor: .controlBackgroundColor).opacity(0.75)))
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.06), radius: 2, y: 1)
            .padding(.horizontal, 12)
            if typed.isEmpty { pageList } else { resultList }
        }
        .padding(.top, 8)
        .onChange(of: query) {
            chosen = 0
            follow(results)
            if !typed.isEmpty { AIConfigSession.prewarmIfDue() }
        }
    }

    private var typed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var results: [SettingsSpot] {
        typed.isEmpty ? [] : SettingsSpot.search(typed, trigger: model.config.commandTrigger, config: model.config)
    }

    private var pageList: some View {
        List(selection: Binding(get: { page.sidebarPage }, set: { if let new = $0, new != page.sidebarPage { page = new } })) {
            ForEach(SettingsPage.sidebar) { item in
                if item == .more {
                    Divider().padding(.horizontal, 6).padding(.vertical, 2)
                        .selectionDisabled()
                }
                let worst = assistant.issues.map(\.element).filter { SettingsPage.of($0.area).sidebarPage == item }.map(\.status).min()
                Label {
                    HStack {
                        Text(item.title).font(.system(size: 13.5)).padding(.leading, 4)
                        Spacer(minLength: 4)
                        if let worst {
                            Circle().fill(TroubleshootSheet.color(worst)).frame(width: 8, height: 8).accessibilityHidden(true)
                        }
                    }
                } icon: {
                    if item == .about {
                        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 26, height: 26)
                            .accessibilityHidden(true)
                    } else {
                        IconTile(icon: item.icon, size: 24)
                    }
                }
                .padding(.vertical, 3)
                .accessibilityLabel(item.title + (worst.map { tr("：", ": ") + ($0 == .problem ? tr("有问题", "Has a problem") : tr("有提醒", "Has a warning")) } ?? ""))
                .badge(item == .commands ? extensionSources.updateCount(for: model.config.extensionSources) : 0)
                .tag(item)
            }
        }
        .listStyle(.sidebar)
    }

    private var resultList: some View {
        let results = self.results
        return ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(results.enumerated()), id: \.offset) { index, spot in
                    resultRow(index) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(spot.title).lineLimit(1)
                            Text(spot.page.place).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if results.isEmpty {
                    Text(tr("没有匹配的设置", "No matching settings")).font(.callout).foregroundStyle(.secondary)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                }
                resultRow(results.count) {
                    Label(tr("修改：\(typed)", "Change: \(typed)"), systemImage: "wand.and.stars").lineLimit(2)
                }
                .help(tr("让 AI 按你写的改设置，先预览再应用", "Asks the AI to change the settings as you wrote, with a preview before anything is applied"))
            }
            .padding(.horizontal, 10)
        }
    }

    private func resultRow(_ index: Int, @ViewBuilder _ label: () -> some View) -> some View {
        Button {
            chosen = index
            pick(index)
        } label: {
            label()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(index == chosen ? Color.accentColor.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(index == chosen ? .isSelected : [])
    }

    private func moveChoice(_ step: Int) -> KeyPress.Result {
        guard !typed.isEmpty else { return .ignored }
        let results = self.results
        chosen = min(max(chosen + step, 0), results.count)
        follow(results)
        return .handled
    }

    private func follow(_ results: [SettingsSpot]) {
        guard results.indices.contains(chosen) else { return }
        show(results[chosen])
    }

    private func pick(_ index: Int) {
        let results = self.results
        if results.indices.contains(index) {
            show(results[index])
        } else if index == results.count, !typed.isEmpty {
            assistant.request = typed
            assistant.sendRequest()
        }
    }

    private func show(_ spot: SettingsSpot) {
        page = spot.page
        model.point(at: spot, search: typed)
    }

    @ViewBuilder func inputOptions(_ input: Input) -> some View {
        switch input {
        case .code:
            CodeOptions(model: model)
        case let .language(language):
            if language != .english || LanguagePack.for(language) != nil {
                languageOptions(language).disabled(personalDictionaries.isWorking)
            }
            if language == .chinese {
                PersonalDictionariesSection(model: model, dictionaries: personalDictionaries)
                RemovedCandidatesSection(model: model)
                TextReplacementsSection(model: model)
            }
            if Self.showsEnglishWords(under: language, model.config) {
                EnglishWordsSection(model: model)
            }
        }
    }

    @ViewBuilder private func languageOptions(_ language: Language) -> some View {
        Section {
            if let pack = LanguagePack.for(language) {
                if !packs.isInstalled(pack) {
                    Label(tr("语言包下载完以后才能打\(pack.name.text(chinese: true))。", "\(pack.name.en) can be typed once its language pack has downloaded."),
                          systemImage: "arrow.down.circle")
                        .foregroundStyle(.secondary)
                }
                packInfo(pack)
            }
            switch language {
            case .chinese:
                Toggle(isOn: Binding(get: { !model.config.fuzzyPinyin.isEmpty },
                                     set: { model.setFuzzyPinyin($0 ? SettingsModel.fuzzyDefaults : []) })) {
                    titled(.fuzzyPinyin)
                }
                .settingsRow(.fuzzyPinyin, shown: model.spot)
                if !model.config.fuzzyPinyin.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), alignment: .leading)], alignment: .leading, spacing: 8) {
                        ForEach(FuzzyPinyin.pairs) { pair in
                            Toggle(pair.label, isOn: Binding(get: { model.config.fuzzyPinyin.contains(pair.id) },
                                                             set: { model.setFuzzy(pair.id, on: $0) }))
                                .toggleStyle(.checkbox)
                                .font(.system(.body, design: .monospaced))
                        }
                    }
                }
                if model.fuzzyBlocked {
                    Label(tr("Rime 用户目录里有你自己的 \(FuzzyPinyin.fileName)，没有改动它，模糊音和字形没有生效。",
                             "The Rime user folder has your own \(FuzzyPinyin.fileName): it was left as is, so fuzzy pinyin and the characters aren't applied."),
                          systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.orange)
                }
            case .english:
                EmptyView()
            case .french:
                Picker(selection: Binding(get: { model.config.keyboardLayout(for: .french) ?? "" },
                                          set: { model.config.keyboardLayouts[Language.french.rawValue] = $0 })) {
                    ForEach(KeyboardLayouts.latin, id: \.id) { layout in Text(layout.name).tag(layout.id) }
                } label: {
                    titled(tr("键盘布局", "Keyboard layout"),
                           tr("切到法语时按这个布局打字；死键（^、¨、´）也按它组合", "French types with this layout, its dead keys (^, ¨, ´) too"))
                }
                .pickerStyle(.menu)
            case .korean:
                Text(tr("두벌식（两套式）：按键位打字母，自动组成音节，比如 g k s → 한。Shift 打紧音（ㄲ ㄸ ㅃ ㅆ ㅉ）和 ㅒ ㅖ。",
                        "Dubeolsik (2-set): keys give jamo, composed into syllables as you type, e.g. g k s → 한. Shift for ㄲ ㄸ ㅃ ㅆ ㅉ and ㅒ ㅖ."))
                    .foregroundStyle(.secondary)
            case .hindi:
                Text(tr("用拉丁字母按发音打出天城文（namaste → नमस्ते）：空格上屏第一种写法，数字选别的。",
                        "Type it as it sounds in Latin letters for Devanagari (namaste → नमस्ते): Space puts in the first spelling, a digit another."))
                    .foregroundStyle(.secondary)
            }
        } header: {
            SectionTitle(SessionText.inputName(language, language: UIText.language, chinese: model.config.typedChinese), icon: CommandIcons.input)
        } footer: {
            if language == .chinese {
                Text(tr("改完词库会重新部署，一两秒生效。", "Applied in a second or two: the dictionaries are deployed again."))
                    .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .disabled(!model.canSave)
    }

    @ViewBuilder var aboutSection: some View {
        InputSourceStepSection(status: .shared)
        Section {
            VStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
                Text("AllInOneIME").font(.title2).bold()
                if let version = Self.version {
                    Text(tr("版本 \(version)", "Version \(version)")).foregroundStyle(.secondary).textSelection(.enabled)
                }
                Text("© 2026 MicroZ LLC · FSL-1.1-ALv2").font(.caption).foregroundStyle(.secondary)
                Text(commandsSummary).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
        UpdateSection(updates: .shared, model: model)
            .settingsRow(.updates, shown: model.spot)
        Section {
            LabeledContent {
                Button(tr("排查问题…", "Troubleshoot…")) { troubleshooting = true }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(SettingsSpot.troubleshoot.title)
                    Text(SettingsSpot.troubleshoot.note ?? "").font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    TroubleshootSummary(assistant: assistant)
                }
            }
            .settingsRow(.troubleshoot, shown: model.spot)
            HStack(spacing: 18) {
                Link(tr("网站", "Website"), destination: URL(string: "https://allinoneime.com")!)
                Link(tr("使用说明", "Documentation"), destination: URL(string: "https://allinoneime.com/docs")!)
                Link(tr("更新日志", "Changelog"), destination: URL(string: "https://github.com/MicroZ-LLC/AllInOneIME/releases")!)
                Link(tr("源代码", "Source code"), destination: URL(string: "https://github.com/MicroZ-LLC/AllInOneIME")!)
                Spacer()
            }
            LabeledContent {
                ReportIssueButton(config: model.config)
            } label: {
                titled(tr("反馈", "Feedback"),
                       tr("AI 按版本号和按键、事件、设置的种类写一份草稿，不含你打的字。你看过以后，在 GitHub 上提交。",
                          "The AI drafts an issue from the versions and the kinds of keys, events and settings, never your text. You submit it."))
            }
            .settingsRow(.reportIssue, shown: model.spot)
        }
    }

    private func packDialogs(_ content: some View) -> some View {
        content
        .confirmationDialog(packToRemove.map { tr("也移除\($0.name.text(chinese: true))语言包？", "Also remove the \($0.name.en) language pack?") } ?? "",
                            isPresented: Binding(get: { packToRemove != nil }, set: { if !$0 { packToRemove = nil } })) {
            Button(tr("移除语言包", "Remove Pack"), role: .destructive) {
                if let pack = packToRemove { packs.remove(pack) }
                packToRemove = nil
            }
            Button(tr("保留", "Keep"), role: .cancel) { packToRemove = nil }
        } message: {
            if let pack = packToRemove {
                Text(tr("占用 \(packs.sizeText(pack))；以后用 ＋ 加回来时要重新下载。",
                        "It takes \(packs.sizeText(pack)); adding the language back with + downloads it again."))
            }
        }
        .confirmationDialog(packToDelete.map { tr("移除\($0.name.text(chinese: true))语言包？", "Remove the \($0.name.en) language pack?") } ?? "",
                            isPresented: Binding(get: { packToDelete != nil }, set: { if !$0 { packToDelete = nil } })) {
            Button(tr("移除语言包", "Remove Pack"), role: .destructive) {
                if let pack = packToDelete { deletePack(pack) }
                packToDelete = nil
            }
            Button(tr("取消", "Cancel"), role: .cancel) { packToDelete = nil }
        } message: {
            if let pack = packToDelete {
                Text(tr("\(pack.name.text(chinese: true))也会从输入语言里移除。占用 \(packs.sizeText(pack))；以后用 ＋ 加回来时要重新下载。",
                        "\(pack.name.en) is removed from your input languages too. It takes \(packs.sizeText(pack)); adding it back with + downloads it again."))
            }
        }
    }

    var body: some View {
        settings.overlay {
            if let keySheetShown {
                ZStack(alignment: .top) {
                    Color.black.opacity(0.18).ignoresSafeArea()
                    KeySheet(model: model, provider: keySheetShown) {}
                        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                        .shadow(color: .black.opacity(0.25), radius: 18, y: 6)
                        .padding(.top, 70)
                }
            } else if troubleshootShown {
                ZStack(alignment: .top) {
                    Color.black.opacity(0.18).ignoresSafeArea()
                    TroubleshootSheet(assistant: assistant) {}
                        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                        .shadow(color: .black.opacity(0.25), radius: 18, y: 6)
                        .padding(.top, 50)
                }
            } else if learnedShown {
                ZStack(alignment: .top) {
                    Color.black.opacity(0.18).ignoresSafeArea()
                    LearnedSheet(model: model) {}
                        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                        .shadow(color: .black.opacity(0.25), radius: 18, y: 6)
                        .padding(.top, 70)
                }
            }
        }
    }

    private var settings: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 280)
        } detail: {
            if page == .week {
                WeekStatsPage().id("\(page.rawValue)-\(UIText.language)")
            } else {
            ScrollViewReader { proxy in
                packDialogs(Form {
                    loadErrorSection
                    ProblemBanners(assistant: assistant, page: page)
                    ChangeCard(assistant: assistant)
                    pageContent
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .background(Color(nsColor: .textBackgroundColor))
                .onAppear { scroll(proxy) }
                .onChange(of: model.spotIDs) { scroll(proxy) }
                .id("\(page.rawValue)-\(UIText.language)"))
            }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 760, idealWidth: 860, minHeight: 480, idealHeight: 720)
        .sheet(item: $commandEdit) { edit in
            CommandEditor(edit: edit, others: model.otherCommands(than: edit.original),
                          plugins: model.plugins.map(\.name), unread: model.config.unreadCustomCommandNames, config: model.config,
                          refreshNow: { model.refreshNow(command: $0) }) { command in
                model.saveCommand(command, editing: edit.original, shown: edit.original == nil ? nil : edit.command)
            }
        }
        .confirmationDialog(tr("移除这个命令？", "Remove this command?"),
                            isPresented: Binding(get: { commandToDelete != nil }, set: { if !$0 { commandToDelete = nil } })) {
            Button(tr("移除", "Remove"), role: .destructive) {
                if let command = commandToDelete { model.deleteCommand(named: command.name, shown: command) }
                commandToDelete = nil
            }
        } message: {
            if let command = commandToDelete { Text(command.shownName(trigger: model.config.commandTrigger)) }
        }
        .confirmationDialog(tr("移除这个命令？", "Remove this command?"),
                            isPresented: Binding(get: { refusedToDelete != nil }, set: { if !$0 { refusedToDelete = nil } })) {
            Button(tr("移除", "Remove"), role: .destructive) {
                if let refused = refusedToDelete { model.deleteRefusedCommand(refused) }
                refusedToDelete = nil
            }
        } message: {
            if let refused = refusedToDelete { Text(model.config.commandTrigger + (refused.name ?? "?")) }
        }
        .confirmationDialog(tr("移除这个插件？", "Remove this plugin?"),
                            isPresented: Binding(get: { pluginToRemove != nil }, set: { if !$0 { pluginToRemove = nil } })) {
            Button(tr("移除", "Remove"), role: .destructive) {
                if let plugin = pluginToRemove { model.uninstall(plugin) }
                pluginToRemove = nil
            }
        } message: {
            if let plugin = pluginToRemove {
                let (name, folder) = (model.config.commandTrigger + plugin.name, ExtensionStore.abbreviated(plugin.directory.path))
                Text(tr("\(name)：它的文件夹（\(folder)）会移到废纸篓，还可以从那里放回来。",
                        "\(name): its folder (\(folder)) goes to the Trash, so you can still put it back."))
            }
        }
        .onChange(of: model.config.awsProfile) { model.save() }
        .onChange(of: model.config.provider) {
            customProviderModel = false
            editingKey = nil
            model.save()
        }
        .onChange(of: model.config.maxTokens) { model.save() }
        .onChange(of: model.config.temperature) { model.save() }
        .onChange(of: model.config.timeoutSeconds) { model.save() }
        .onChange(of: model.config.defaultInput) { model.save() }
        .onChange(of: model.config.outputLanguage) { model.save() }
        .onChange(of: model.config.outputLanguages) { model.save() }
        .onChange(of: model.config.inputLanguages) { model.save() }
        .onChange(of: model.config.keyboardLayouts) { model.save() }
        .onChange(of: model.config.codingLanguage) { model.save() }
        .onChange(of: model.config.improveTranslates) { model.save() }
        .onChange(of: model.config.voiceInput) { model.save() }
        .onChange(of: model.config.useSelection) { model.save() }
        .onChange(of: model.config.actionKey) { model.save() }
        .onChange(of: model.config.commandTrigger) {
            UIText.commandTrigger = model.config.commandTrigger
            model.save()
        }
        .onChange(of: model.config.claudeInBackground) { model.save() }
        .onChange(of: model.config.agent) { model.save() }
        .onChange(of: model.config.agentCommand) { model.save() }
        .onChange(of: model.config.agentPageContext) { model.save() }
        .onChange(of: model.config.rememberQuestions) { model.save() }
        .onChange(of: model.config.typeOut) { model.save() }
        .onChange(of: model.config.typeOutRate) { model.save() }
        .onChange(of: model.config.typeOutVaries) { model.save() }
        .onChange(of: model.config.typeOutMistakes) { model.save() }
        .onChange(of: model.config.switchKey) { model.save() }
        .onChange(of: model.config.findRaycastScripts) {
            model.save()
            model.refreshExtensions(discover: model.config.findRaycastScripts)
        }
        .onChange(of: page) {
            if page == .commands { model.refreshExtensionsInBackground(discover: true) }
            if let spot = model.spot, spot.page != page { model.spot = nil }
            model.collapseLists()
        }
        .onChange(of: model.config.customCommands) { model.refreshExtensions() }
        .onChange(of: model.config.notes) { model.refreshNotesFolder() }
        .onAppear { shown() }
        .onReceive(NotificationCenter.default.publisher(for: .allInOneIMESettingsReopened).receive(on: RunLoop.main)) { note in
            page = (note.userInfo?["page"] as? String).flatMap(SettingsPage.init(rawValue:)) ?? Self.firstPage
            (query, chosen, openChip) = ("", 0, nil)
            (editingKey, keySheet, editingNotionToken) = (nil, nil, false)
            (pluginToRemove, pluginToInstall, commandEdit, commandToDelete, refusedToDelete) = (nil, nil, nil, nil, nil)
            (customModel, customProviderModel, troubleshooting, showsOtherFolders) = (false, false, false, false)
            (aiMore, foldersAndSources) = (SettingsDisclosure(), SettingsDisclosure())
            (packToRemove, packToDelete) = (nil, nil)
            shown()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification).receive(on: RunLoop.main)) { note in
            model.windowBecameKey(note.object)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification).receive(on: RunLoop.main)) { _ in
            assistant.dropStalePreview()
            assistant.probe()
        }
        .onReceive(NotificationCenter.default.publisher(for: .allInOneIMEShowSettingsPage).receive(on: RunLoop.main)) { note in
            if let raw = note.userInfo?["page"] as? String, let shown = SettingsPage(rawValue: raw) { page = shown }
        }
        .onReceive(NotificationCenter.default.publisher(for: .allInOneIMEConfigChanged).receive(on: RunLoop.main)) { _ in
            model.reloadIfChangedOffMain {}
        }
        .onReceive(NotificationCenter.default.publisher(for: .allInOneIMEFocusAPIKey).receive(on: RunLoop.main)) { note in
            page = .ai
            model.reloadIfChangedOffMain(showingKeyOf: note) { provider, inUse in
                if inUse {
                    DispatchQueue.main.async { editingKey = provider }
                } else if provider.needsKey {
                    keySheet = KeySheetRequest(provider: provider)
                }
            }
        }
        .sheet(item: $keySheet) { request in
            KeySheet(model: model, provider: request.provider) { keySheet = nil }
        }
        .sheet(isPresented: $troubleshooting) {
            TroubleshootSheet(assistant: assistant) { troubleshooting = false }
        }
        .onDisappear { model.save() }
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        guard let spot = model.spot, spot.page == page else { return }
        DispatchQueue.main.async { withAnimation { for id in model.spotIDs { proxy.scrollTo(id, anchor: .center) } } }
    }

    static var version: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    static func hiddenByBuiltIn(_ command: CustomCommand) -> Bool {
        Command.builtins.contains { $0.name == command.name.lowercased() }
    }

    private var commandsSummary: String {
        let languages = model.config.inputLanguages.map { SessionText.inputName($0, language: UIText.language, chinese: model.config.typedChinese) }
            .joined(separator: tr("、", ", "))
        return tr("平时就是普通输入法：\(languages)。别的事，在行首打 @，再打你想做的事。",
                  "A regular input method: \(languages). For everything else, type @ at the start of a line and say what you want.")
            .replacingOccurrences(of: "@", with: model.config.commandTrigger)
    }

    private func addInputLanguage(_ language: Language) {
        guard let pack = LanguagePack.for(language), !packs.isInstalled(pack) else {
            model.store.addInputLanguage(language)
            return
        }
        let model = model
        packs.download(pack) {
            guard !model.config.inputLanguages.contains(language) else { return }
            model.store.addInputLanguage(language)
            model.save()
        }
    }

    private func isDownloading(_ pack: LanguagePack) -> Bool {
        if case .downloading = packs.state(pack) { return true }
        return false
    }

    @ViewBuilder private func packRow(_ pack: LanguagePack) -> some View {
        switch packs.state(pack) {
        case let .downloading(share):
            LabeledContent {
                HStack(spacing: 8) {
                    if let share {
                        ProgressView(value: share).frame(width: 140)
                        Text("\(Int(share * 100))%").monospacedDigit().foregroundStyle(.secondary)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                    Button(tr("取消", "Cancel")) { packs.cancel(pack) }
                }
            } label: {
                titled(tr("正在下载\(pack.name.text(chinese: true))语言包", "Downloading the \(pack.name.en) language pack"),
                       tr("下载完就能用，不用重启", "Ready when it's done, no restart"))
            }
        case let .failed(message):
            LabeledContent {
                Button(tr("重试", "Retry")) { if packs.isInstalled(pack) { packs.download(pack) } else { addInputLanguage(pack.language) } }
            } label: {
                titled(tr("\(pack.name.text(chinese: true))语言包没有下载成功", "The \(pack.name.en) language pack didn't download"), message)
            }
        case .notInstalled, .installed:
            EmptyView()
        }
    }

    @ViewBuilder private func packInfo(_ pack: LanguagePack) -> some View {
        if case let .installed(record) = packs.state(pack) {
            let size = packs.sizeText(pack)
            LabeledContent {
                Button(tr("移除…", "Remove…")) { packToDelete = pack }
            } label: {
                titled(tr("语言包", "Language pack"),
                       record.source == .library
                       ? tr("\(record.version) · \(size) · 从语言包库下载", "\(record.version) · \(size) · downloaded from the language library")
                       : tr("\(record.version) · \(size) · 更新时从旧版本留下，没有重新下载",
                            "\(record.version) · \(size) · kept from the earlier version when updating, not downloaded"))
            }
        }
    }

    private func deletePack(_ pack: LanguagePack) {
        model.store.removePackLanguage(pack.language)
        packs.remove(pack)
    }

    private func removeInputLanguage(_ language: Language) {
        model.store.removeInputLanguage(language)
        if !model.config.inputLanguages.contains(language), let pack = LanguagePack.for(language), packs.isInstalled(pack) {
            packToRemove = pack
        }
    }

    private func addOutputLanguage(_ language: OutputLanguage) {
        model.store.addOutputLanguage(language)
        if model.spot == .outputLanguages { model.spot = nil }
    }

    private func removeOutputLanguage(_ language: OutputLanguage) {
        model.store.removeOutputLanguage(language)
    }

    static func rateLabel(_ rate: Double) -> String { TypeOut.label(rate: rate) }

    static func roundedRate(_ rate: Double) -> Double { TypeOut.rounded(rate: rate) }

    static func actionKeyNote(_ key: ActionKey, trigger: String) -> String {
        UIText.$scopedCommandTrigger.withValue(trigger) { UIText.actionKeyNote(key) }
    }

    @ViewBuilder
    private var bedrockSettings: some View {
        Picker(tr("模型", "Model"), selection: modelSelection) {
            ForEach(SuggestedModel.all) { m in
                Text(m.title + tr("　", "  ") + m.note).tag(m.id)
            }
            Text(tr("自定义…", "Custom…")).tag("custom")
        }
        if customModel || !SuggestedModel.all.contains(where: { $0.id == model.config.modelId }) {
            TextField(tr("模型 ID", "Model ID"), text: modelIdBinding,
                      prompt: Text(tr("例如 ", "e.g. ") + "us.anthropic.claude-haiku-4-5-20251001-v1:0"))
                .onSubmit { model.save() }
        }
        AWSProfilePicker(selection: $model.config.awsProfile, names: model.profiles, shownAs: model.profileShownAs, aws: model.aws)
        TextField(tr("区域", "Region"), text: regionBinding,
                  prompt: Text(tr("留空用 profile 的区域（\(model.profileRegion)）",
                                  "Empty: the profile's region (\(model.profileRegion))")))
            .onSubmit { model.save() }
        AWSProfileStatusRow(profile: model.config.awsProfile, aws: model.aws, shownAs: model.profileShownAs, modelSent: model.bedrockModelSent)
    }

    @ViewBuilder
    private var hostedSettings: some View {
        if let account = model.account {
            LabeledContent(tr("账号", "Account")) {
                HStack {
                    Text(account.email ?? "").textSelection(.enabled)
                    Button(tr("退出", "Sign Out")) { model.signOut() }
                }
            }
            LabeledContent(tr("今天免费", "Free today")) {
                Text("\(account.freeRemaining) / \(account.freeLimit)").monospacedDigit()
            }
            LabeledContent(tr("订阅剩余", "Subscription")) {
                Text(account.isSubscribed || account.credits > 0 ? "\(account.credits)" : tr("未订阅", "None", key: "account.notSubscribed")).monospacedDigit()
            }
            HStack {
                if account.isSubscribed, !HostedService.portalLink.isEmpty {
                    Button(tr("管理订阅", "Manage Subscription")) { model.manageSubscription() }
                } else if !account.isSubscribed, !HostedService.paymentLink.isEmpty {
                    Button(tr("订阅：$3/月 3000 次", "Subscribe: $3/month for 3000")) { model.subscribe() }
                }
                Button(tr("刷新", "Refresh")) { model.refreshAccount() }
            }
            Text(tr("先用每天的免费次数，用完再用订阅的次数。付款在浏览器里完成，完成后点「刷新」。",
                    "The day's free requests are used first, then the subscription's. Payment happens in the browser; click Refresh afterwards."))
                .font(.caption).foregroundStyle(.secondary)
        } else {
            HStack {
                if HostedService.googleEnabled {
                    Button(tr("用 Google 登录", "Sign in with Google")) { model.signIn(.google) }.disabled(model.accountBusy)
                }
                Button(tr("用邮箱登录 / 注册", "Sign in / Sign up with Email")) { model.signIn(.email) }.disabled(model.accountBusy)
                if model.accountBusy { ProgressView().controlSize(.small) }
            }
            Text(tr("登录后每天免费 200 次，不用自己的 AWS 或 API key。",
                    "Signed in, you get 200 free requests a day, without an AWS account or API key of your own."))
                .font(.caption).foregroundStyle(.secondary)
        }
        if let error = model.accountError { Text(error).foregroundStyle(.red) }
    }

    @ViewBuilder
    private var appleSettings: some View {
        let availability = AppleModel.system.availability
        if availability == .available {
            Text(tr("✓ 这台 Mac 上可以使用", "✓ Ready on this Mac")).foregroundStyle(.green)
        } else {
            Text(UIText.describe(AppleModelError.unavailable(availability))).foregroundStyle(.orange)
            if availability != .deviceNotEligible, availability != .unsupportedSystem {
                Button(tr("打开「Apple 智能与 Siri」设置…", "Open Apple Intelligence & Siri Settings…")) {
                    NSWorkspace.shared.open(AppleModel.settingsURL)
                }
            }
        }
        let context = "\(AppleModel.system.contextSize / 1024)K"
        Text(tr("这台 Mac 自带的模型：免费，文字不离开这台 Mac，但比云端的模型小（上下文约 \(context) tokens）。",
                "The model built into this Mac: free, and nothing leaves the Mac, but smaller than the cloud models (about \(context) tokens of context)."))
            .font(.caption).foregroundStyle(.secondary)
    }

    @ViewBuilder
    private func apiKeySettings(_ provider: Provider) -> some View {
        let settings = model.config.settings(for: provider)
        let suggested = SuggestedModel.suggested(for: provider)
        if !suggested.isEmpty {
            Picker(tr("模型", "Model"), selection: providerModelSelection(provider)) {
                ForEach(suggested) { m in
                    Text(m.title + tr("　", "  ") + m.note).tag(m.id)
                }
                Text(tr("自定义…", "Custom…")).tag("custom")
            }
        }
        if suggested.isEmpty || customProviderModel || !suggested.contains(where: { $0.id == settings.model }) {
            TextField(tr("模型 ID", "Model ID"), text: providerBinding(provider, \.model),
                      prompt: Text(ProviderSettings.defaults(for: provider).model ?? tr("例如 ", "e.g. ") + Self.modelExample(provider)))
                .onSubmit { model.save() }
        }
        LabeledContent("API key") {
            KeyRowContent(state: model.keyState(provider), missing: tr("还没有 API key", "No API key yet"),
                          prompt: tr("粘贴新的 API key", "Paste a new API key"),
                          removeTitle: { everywhere in
                              everywhere ? tr("从你所有的 Mac 上移除 \(UIText.name(provider)) 的 API key？",
                                              "Remove the key for \(UIText.name(provider)) from all your Macs?")
                                  : tr("从这台 Mac 上移除 \(UIText.name(provider)) 的 API key？",
                                       "Remove the key for \(UIText.name(provider)) from this Mac?")
                          },
                          removeMessage: tr("移除后，要再粘贴一次 key 才能用 \(UIText.name(provider))。",
                                            "To use \(UIText.name(provider)) again, you'll have to paste the key again."),
                          save: { model.saveKey($0, for: provider) },
                          remove: model.keySources[provider] == .keychain ? { model.removeKey(provider) } : nil,
                          editing: Binding(get: { editingKey == provider }, set: { editingKey = $0 ? provider : nil }))
        }
        if let error = model.keyError { Text(error).foregroundStyle(.red) }
        let baseURLSet = model.providerSettings(provider).baseURL != nil
        DisclosureGroup(isExpanded: Binding(get: { aiMore.isExpanded(opensByItself: baseURLSet || model.spot == .baseURL) },
                                            set: { aiMore.click($0) })) {
            TextField(SettingsSpot.baseURL.title, text: providerBinding(provider, \.baseURL),
                      prompt: Text(ProviderSettings.defaults(for: provider).baseURL ?? ""))
                .onSubmit { model.save() }
                .settingsRow(.baseURL, shown: model.spot)
            if provider == .openai {
                LabeledContent {
                    Menu(tr("常用服务…", "Common Services…")) {
                        ForEach(CompatibleService.all) { service in
                            Button(service.name) { useService(service) }
                        }
                    }
                    .fixedSize()
                } label: {
                    titled(tr("兼容 OpenAI 的服务", "OpenAI-compatible services"),
                           tr("选一个会填好它的 Base URL，再在「自定义…」里填它的模型。", "Picking one fills in its base URL; then enter its model under Custom…."))
                }
            }
        } label: {
            Text(tr("更多…", "More…", key: "settings.more"))
        }
        .disclosureGroupStyle(RowDisclosureStyle())
    }

    private func useService(_ service: CompatibleService) {
        var settings = model.providerSettings(.openai)
        settings.baseURL = service.baseURL
        settings.model = service.model
        model.setProviderSettings(settings, for: .openai)
        customProviderModel = true
    }

    static func modelExample(_ provider: Provider) -> String {
        switch provider {
        case .anthropic: return "claude-sonnet-5-5"
        case .gemini: return "gemini-3.8-flash"
        case .openai: return "deepseek-chat"
        case .hosted, .apple: return ""
        case .bedrock: return "us.anthropic.claude-haiku-4-5-20251001-v1:0"
        }
    }

    private func providerBinding(_ provider: Provider, _ key: WritableKeyPath<ProviderSettings, String?>,
                                 empty: String? = nil, showsDefault: Bool = false) -> Binding<String> {
        Binding(
            get: {
                model.providerSettings(provider)[keyPath: key]
                    ?? (showsDefault ? model.config.settings(for: provider)[keyPath: key] : nil) ?? ""
            },
            set: { model.store.setProviderField(provider, key, to: $0, empty: empty) })
    }

    private func providerModelSelection(_ provider: Provider) -> Binding<String> {
        let suggested = SuggestedModel.suggested(for: provider)
        return Binding(
            get: {
                let current = model.config.settings(for: provider).model ?? ""
                return customProviderModel || !suggested.contains(where: { $0.id == current }) ? "custom" : current
            },
            set: { choice in
                customProviderModel = choice == "custom"
                guard choice != "custom" else { return }
                var settings = model.providerSettings(provider)
                settings.model = choice
                model.setProviderSettings(settings, for: provider)
            })
    }

    @ViewBuilder private var pluginLibrary: some View {
        if let entries = model.libraryEntries {
            HStack {
                Text(tr("插件库", "Plugin Library")).font(.headline)
                Spacer()
                if model.libraryBusy { ProgressView().controlSize(.small) }
                Button(tr("刷新插件库", "Refresh Library")) { model.refreshLibrary() }.disabled(model.libraryBusy)
            }
            .confirmationDialog(pluginToInstall.map { entry in
                                    let (name, version) = (UIText.verbatim(entry.name), UIText.verbatim(entry.version))
                                    return model.triggered(tr("安装 @\(name) \(version)？", "Install @\(name) \(version)?"))
                                } ?? "",
                                isPresented: Binding(get: { pluginToInstall != nil }, set: { if !$0 { pluginToInstall = nil } })) {
                Button(tr("安装", "Install")) {
                    if let entry = pluginToInstall { model.install(entry) }
                    pluginToInstall = nil
                }
            } message: {
                if let entry = pluginToInstall {
                    Text(libraryContacts(entry) + "\n" + tr("从 \(model.libraryHost) 下载，逐个文件核对签名的索引。",
                                                            "Downloaded from \(model.libraryHost), every file checked against the signed index."))
                }
            }
            ForEach(entries) { entry in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: entry.icon ?? "puzzlepiece.extension.fill")
                        .foregroundStyle(.white).frame(width: 22, height: 22)
                        .background(Color(nsColor: CommandIcons.color(entry.color) ?? .systemPink), in: RoundedRectangle(cornerRadius: 5))
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(model.config.commandTrigger + entry.name).font(.body.monospaced())
                            Text(entry.version).font(.caption).foregroundStyle(.secondary)
                        }
                        Text(PanelPresenter.withTrigger(entry.summary?.text(chinese: UIText.chinese) ?? "", model.config.commandTrigger)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Text(libraryContacts(entry)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    libraryButton(entry)
                }
            }
            if entries.isEmpty {
                Text(tr("插件库里暂时没有这个版本能用的插件。", "The library has no plugins for this version yet."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        } else {
            HStack {
                Button(tr("浏览插件库…", "Browse Library…")) { model.refreshLibrary() }.disabled(model.libraryBusy)
                if model.libraryBusy { ProgressView().controlSize(.small) }
            }
            Text(tr("插件库里的插件都经过审核和签名；打开时才会联网（\(model.libraryHost)）。",
                    "Library plugins are reviewed and signed; the library is fetched only when you open it (\(model.libraryHost))."))
                .font(.caption).foregroundStyle(.secondary)
        }
        if let error = model.libraryError { Text(error).foregroundStyle(.red) }
    }

    @ViewBuilder private func libraryButton(_ entry: PluginIndex.Entry) -> some View {
        if model.installingPlugin == entry.name {
            ProgressView().controlSize(.small)
        } else {
            switch model.libraryStatus[entry.name] ?? .notInstalled {
            case .notInstalled:
                Button(tr("安装", "Install")) { pluginToInstall = entry }.disabled(model.installingPlugin != nil)
            case let .update(from):
                Button(tr("更新（当前 \(from)）", "Update (from \(from))")) { pluginToInstall = entry }.disabled(model.installingPlugin != nil)
            case .installed:
                Text(tr("已安装", "Installed")).foregroundStyle(.secondary)
            case .local:
                Text(tr("已有同名本地插件", "Local plugin installed")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func libraryContacts(_ entry: PluginIndex.Entry) -> String {
        let hosts = UIText.verbatim(entry.hosts.joined(separator: ", ")), name = UIText.verbatim(entry.name)
        switch entry.type {
        case "prompt": return tr("AI 指令，发给你选的 AI 服务", "An AI instruction, sent to your AI provider")
        case "link":
            let target = entry.url.flatMap { URL(string: $0)?.host }.map(UIText.verbatim) ?? hosts
            return model.triggered(tr("@\(name) 后面的内容会在浏览器里打开 \(target)", "Opens what you type after @\(name) at \(target) in the browser"))
        default:
            return hosts.isEmpty ? tr("不联网", "No network")
                : model.triggered(tr("@\(name) 后面输入的内容会发到 \(hosts)", "What you type after @\(name) goes to \(hosts)"))
        }
    }

    private func pluginDetail(_ plugin: InstalledPlugin) -> String {
        var parts = [plugin.manifest.version]
        let name = UIText.verbatim(plugin.name)
        switch plugin.manifest.type {
        case .script:
            let hosts = UIText.verbatim(plugin.manifest.hosts.joined(separator: ", "))
            parts.append(hosts.isEmpty ? tr("不联网", "no network")
                         : model.triggered(tr("@\(name) 后面的内容会发到 \(hosts)", "sends the text after @\(name) to \(hosts)")))
        case .prompt:
            parts.append(tr("AI 指令，发给你选的 AI 服务", "an AI instruction, sent to your AI provider"))
        case .link:
            let host = UIText.verbatim(plugin.manifest.destinationHosts.joined(separator: ", "))
            parts.append(model.triggered(tr("@\(name) 后面的内容会在浏览器里打开 \(host)", "opens \(host) in the browser with the text after @\(name)")))
        }
        if plugin.isLocal { parts.append(tr("本地插件（未经审核）", "local (not reviewed)")) }
        return parts.joined(separator: " · ")
    }

    private var modelSelection: Binding<String> {
        Binding(
            get: {
                customModel || !SuggestedModel.all.contains(where: { $0.id == model.config.modelId })
                    ? "custom" : model.config.modelId
            },
            set: { choice in
                if choice == "custom" {
                    customModel = true
                } else {
                    customModel = false
                    model.config.modelId = choice
                    model.save()
                }
            })
    }

    private var modelIdBinding: Binding<String> {
        Binding(get: { model.config.modelId }, set: { model.store.setBedrockModelId($0) })
    }

    private var regionBinding: Binding<String> {
        Binding(get: { model.config.region ?? "" }, set: { model.store.setBedrockRegion($0) })
    }
}

@MainActor
final class SettingsWindow {
    static let shared = SettingsWindow()
    private(set) var window: NSWindow?
    private var model: SettingsModel?
    private var closing: NSObjectProtocol?

    static var title: String { tr("AllInOneIME 设置", "AllInOneIME Settings") }

    func updateTitle() { window?.title = Self.title }

    func programsFound() { model?.objectWillChange.send() }

    var isVisible: Bool { window?.isVisible == true }

    func saveOnQuit() -> (@Sendable () -> Void)? { model?.saveOnQuit() }

    func show(page: SettingsPage, spot: SettingsSpot? = nil, card: AIChoice? = nil, activating: Bool = false) {
        show(opening: page, activating: activating)
        model?.point(at: spot, card: card)
        NotificationCenter.default.post(name: .allInOneIMEShowSettingsPage, object: nil, userInfo: ["page": page.rawValue])
    }

    var spot: SettingsSpot? { model?.spot }

    func show(activating: Bool = false) { show(opening: nil, activating: activating) }

    var settings: SettingsModel {
        if let model, model.configURL == Config.defaultURL { return model }
        let model = OffMainPublishLog.watched(SettingsModel())
        self.model = model
        return model
    }

    private func show(opening page: SettingsPage?, activating: Bool = false) {
        AgentAvailability.forget()
        if let window, let model, !window.isVisible, model.configURL == Config.defaultURL {
            model.reopened()
            readAgain(model)
            AssistantModel.shared.showsFine = false
            window.title = Self.title
            NotificationCenter.default.post(name: .allInOneIMESettingsReopened, object: nil,
                                            userInfo: page.map { ["page": $0.rawValue] } ?? [:])
        } else if window?.isVisible != true {
            window?.close()
            let model = settings
            readAgain(model)
            AssistantModel.shared.showsFine = false
            let host = NSHostingController(rootView: SettingsView(model: model, page: page))
            let window = NSWindow(contentViewController: host)
            if let closing { NotificationCenter.default.removeObserver(closing) }
            closing = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window,
                                                             queue: .main) { _ in
                MainActor.assumeIsolated { model.save() }
            }
            window.title = Self.title
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.toolbarStyle = .unified
            window.isReleasedWhenClosed = false
            let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame.height ?? 900
            window.setContentSize(NSSize(width: 880, height: min(760, visible - 60)))
            window.center()
            self.window = window
        }
        EditMenu.install()
        if activating { NSApp.activate(ignoringOtherApps: true) } else { NSApp.activate() }
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }
}

final class AuthPresenter: NSObject, ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated { NSApp.keyWindow ?? NSApp.windows.first ?? ASPresentationAnchor() }
    }
}

private struct LanguageChips<Item: Hashable>: View {
    let items: [Item]
    let name: (Item) -> String
    let firstNote: String?
    var keepsOne = true
    let reorder: ([Item]) -> Void
    let remove: (Item) -> Void
    var move: ((Item, Int) -> Void)? = nil
    @State private var frames: [Item: CGRect] = [:]
    @State private var dragging: Item?
    @State private var offset: CGFloat = 0

    var body: some View {
        HStack(spacing: 6) {
            ForEach(items, id: \.self) { item in
                chip(item)
                    .background(GeometryReader { geometry in
                        Color.clear.preference(key: ChipFrames.self, value: [AnyHashable(item): geometry.frame(in: .global)])
                    })
                    .offset(x: dragging == item ? offset : 0)
                    .zIndex(dragging == item ? 1 : 0)
                    .opacity(dragging == item ? 0.8 : 1)
            }
        }
        .padding(1)
        .onPreferenceChange(ChipFrames.self) { all in
            frames = Dictionary(uniqueKeysWithValues: all.compactMap { key, frame in (key.base as? Item).map { ($0, frame) } })
        }
        .animation(.easeOut(duration: 0.15), value: items)
    }

    private func chip(_ item: Item) -> some View {
        let first = item == items.first && firstNote != nil
        let label = first && items.count > 1 ? name(item) + " · " + (firstNote ?? "") : name(item)
        return HStack(spacing: 2) {
            Text(label).foregroundStyle(first ? .primary : .secondary)
                .overlay {
                    if items.count > 1 {
                        DragHandle(onChanged: { dx in
                            dragging = item
                            offset = dx
                        }, onEnded: { x in
                            let moved = ChipOrder.moved(item, in: items, to: x, midX: { frames[$0]?.midX })
                            dragging = nil
                            offset = 0
                            if moved != items { reorder(moved) }
                        })
                    }
                }
            if items.count > 1 || !keepsOne {
                Button { remove(item) } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.borderless)
                    .help(tr("移除\(name(item))", "Remove \(name(item))"))
                    .accessibilityLabel(tr("移除\(name(item))", "Remove \(name(item))"))
            }
        }
        .padding(.horizontal, 6).padding(.vertical, 2)
        .background(Color.secondary.opacity(first ? 0.22 : 0.1), in: Capsule())
        .help(firstNote.map { tr("拖动排序，第一个是\($0)", "Drag to reorder; the first is \($0)") } ?? tr("拖动排序", "Drag to reorder"))
        .contextMenu {
            if let move, items.count > 1 {
                Button(tr("左移", "Move Left")) { move(item, -1) }.disabled(item == items.first)
                Button(tr("右移", "Move Right")) { move(item, 1) }.disabled(item == items.last)
            }
        }
        .accessibilityActions {
            if let move, items.count > 1 {
                if item != items.first { Button(tr("左移", "Move Left")) { move(item, -1) } }
                if item != items.last { Button(tr("右移", "Move Right")) { move(item, 1) } }
            }
        }
    }
}

private struct DragHandle: NSViewRepresentable {
    var onChanged: (CGFloat) -> Void
    var onEnded: (CGFloat) -> Void

    func makeNSView(context: Context) -> HandleView { HandleView() }

    func updateNSView(_ view: HandleView, context: Context) {
        view.onChanged = onChanged
        view.onEnded = onEnded
    }

    final class HandleView: NSView {
        var onChanged: ((CGFloat) -> Void)?
        var onEnded: ((CGFloat) -> Void)?

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

        override func mouseDown(with event: NSEvent) {
            let start = event.locationInWindow.x
            var moved = false
            while let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
                let dx = next.locationInWindow.x - start
                if next.type == .leftMouseUp {
                    if moved { onEnded?(next.locationInWindow.x) }
                    break
                }
                if abs(dx) > 3 { moved = true }
                if moved {
                    NSCursor.closedHand.set()
                    onChanged?(dx)
                }
            }
            window?.invalidateCursorRects(for: self)
        }
    }
}

private struct ChipFrames: PreferenceKey {
    static let defaultValue: [AnyHashable: CGRect] = [:]
    static func reduce(value: inout [AnyHashable: CGRect], nextValue: () -> [AnyHashable: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

enum ChipOrder {
    static func moved<Item: Equatable>(_ item: Item, in items: [Item], to x: CGFloat, midX: (Item) -> CGFloat?) -> [Item] {
        let others = items.filter { $0 != item }
        let index = others.filter { (midX($0) ?? .infinity) < x }.count
        var result = others
        result.insert(item, at: index)
        return result
    }
}

private struct KeyRecorder: View {
    @Binding var key: ActionKey
    @State private var recording = false
    @State private var refused = false
    @State private var monitor: Any?

    var body: some View {
        Button { recording ? stop() : start() } label: {
            Text(recording ? (refused ? tr("要带 ⌃、⌥ 或 ⌘", "Add ⌃, ⌥ or ⌘") : tr("按下新的键", "Type the key")) : UIText.pickerName(key))
                .foregroundStyle(recording ? Color.accentColor : .primary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(recording ? Color.accentColor.opacity(0.12) : .clear))
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(recording ? Color.accentColor : .clear, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, -6)
        .help(tr("点一下，再按新的键", "Click, then press the new key"))
        .accessibilityLabel(tr("执行键：", "Action key: ") + UIText.pickerName(key))
        .accessibilityHint(tr("点一下录制新的键", "Click to record another key"))
        .contextMenu {
            if key != .enter { Button(tr("恢复 ⏎", "Use ⏎")) { key = .enter } }
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        recording = true
        refused = false
        var optionDown = false
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            if event.type == .flagsChanged {
                let flags = event.modifierFlags.intersection([.shift, .control, .option, .command])
                if flags == .option { optionDown = true } else if flags.isEmpty, optionDown { finish(.optionTap) } else { optionDown = false }
                return event
            }
            optionDown = false
            if event.keyCode == VirtualKey.escape, event.modifierFlags.intersection([.control, .option, .command]).isEmpty {
                stop()
                return nil
            }
            let modifiers = AllInOneIMEInputController.modifiers(event.modifierFlags)
            if let recorded = ActionKey.recorded(keyCode: event.keyCode, usage: MacKeyboard.usage(event.keyCode), modifiers: modifiers,
                                                 name: Self.name(event)) {
                finish(recorded)
            } else {
                refused = true
            }
            return nil
        }
    }

    private func finish(_ recorded: ActionKey) {
        key = recorded
        stop()
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
    }

    static func name(_ event: NSEvent) -> String {
        let flags = event.modifierFlags
        var name = ""
        if flags.contains(.control) { name += "⌃" }
        if flags.contains(.option) { name += "⌥" }
        if flags.contains(.shift) { name += "⇧" }
        if flags.contains(.command) { name += "⌘" }
        let keys: [UInt16: String] = [
            VirtualKey.returnKey: "⏎", VirtualKey.keypadEnter: "⌤", VirtualKey.tab: "⇥", VirtualKey.space: tr("空格", "Space"),
            VirtualKey.delete: "⌫", VirtualKey.forwardDelete: "⌦", 0x7B: "←", 0x7C: "→", 0x7D: "↓", 0x7E: "↑",
            0x7A: "F1", 0x78: "F2", 0x63: "F3", 0x76: "F4", 0x60: "F5", 0x61: "F6", 0x62: "F7", 0x64: "F8",
            0x65: "F9", 0x6D: "F10", 0x67: "F11", 0x6F: "F12",
        ]
        return name + (keys[event.keyCode] ?? (event.charactersIgnoringModifiers ?? "?").uppercased())
    }
}

struct IconTile: View {
    let icon: CandidateView.Icon
    var size: CGFloat = 20

    var body: some View {
        if let path = icon.image, let image = CommandIcons.image(path) {
            Image(nsImage: image).resizable().scaledToFit().frame(width: size, height: size).accessibilityHidden(true)
        } else if let emoji = icon.emoji {
            Text(emoji).font(.system(size: size * 0.8)).frame(width: size, height: size).accessibilityHidden(true)
        } else {
            tile
        }
    }

    private var tile: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
        return Image(systemName: icon.symbol)
            .resizable()
            .symbolRenderingMode(.monochrome)
            .fontWeight(.semibold)
            .scaledToFit()
            .foregroundStyle(.white)
            .frame(width: size * 0.7, height: size * 0.58)
            .shadow(color: .black.opacity(0.15), radius: 0.5, y: 0.5)
            .frame(width: size, height: size)
            .background {
                ZStack {
                    shape.fill(Color(nsColor: icon.color))
                    shape.fill(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0), .black.opacity(0.08)],
                                              startPoint: .top, endPoint: .bottom))
                }
            }
            .overlay(shape.strokeBorder(Color.black.opacity(0.12), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.12), radius: 1, y: 0.5)
            .accessibilityHidden(true)
    }
}

struct RestoreDefaultRow: View {
    let title: String
    var note: String? = nil
    let restore: () -> Void

    static func defaultIs(_ value: String) -> String { tr("默认是 \(value)。", "The default is \(value).") }

    var body: some View {
        LabeledContent {
            Button(tr("恢复默认", "Restore Default"), action: restore)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let note {
                    Text(note).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

struct SectionTitle: View {
    let title: String
    let icon: CandidateView.Icon

    init(_ title: String, icon: CandidateView.Icon) {
        self.title = title
        self.icon = icon
    }

    var body: some View {
        Text(title).font(.system(size: 14, weight: .medium)).foregroundStyle(.primary).padding(.top, 6)
    }
}

@MainActor
func titled(_ title: String, _ note: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
        Text(title)
        Text(note).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

@MainActor @ViewBuilder
func titled(_ spot: SettingsSpot) -> some View {
    if let note = spot.note { titled(spot.title, note) } else { Text(spot.title) }
}

enum SettingsImage {
    @MainActor
    static func render(_ model: SettingsModel, page: SettingsPage, inputTab: Input? = nil, keySheet: Provider? = nil,
                       assistant: AssistantModel? = nil, query: String = "", troubleshoot: Bool = false, learned: Bool = false,
                       to url: URL, appearance: NSAppearance.Name = .aqua, width: CGFloat = 880,
                       settle: (TimeInterval) -> Void) {
        let host = NSHostingView(rootView: SettingsView(model: model, page: page, inputTab: inputTab, keySheetShown: keySheet,
                                                        assistant: assistant, query: query, troubleshootShown: troubleshoot,
                                                        learnedShown: learned))
        let size = NSSize(width: width, height: 2600)
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: size.width, height: size.height),
                              styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.alphaValue = 0
        window.appearance = NSAppearance(named: appearance)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        settle(0.8)
        defer { window.close() }
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let cropped = trimmed(rep, sidebar: 300) else { return }
        try? cropped.representation(using: .png, properties: [:])?.write(to: url)
        print("  \(url.path) (\(Int(cropped.size.width))×\(Int(cropped.size.height)))")
    }

    private static func trimmed(_ rep: NSBitmapImageRep, sidebar: CGFloat) -> NSBitmapImageRep? {
        let scale = CGFloat(rep.pixelsWide) / rep.size.width
        let (w, h) = (rep.pixelsWide, rep.pixelsHigh)
        let x0 = Int(sidebar * scale)
        guard let background = rep.colorAt(x: w - 4, y: h - 4) else { return nil }
        func differs(_ c: NSColor?) -> Bool {
            guard let c = c?.usingColorSpace(.deviceRGB), let b = background.usingColorSpace(.deviceRGB) else { return false }
            return abs(c.redComponent - b.redComponent) + abs(c.greenComponent - b.greenComponent) + abs(c.blueComponent - b.blueComponent) > 0.03
        }
        var last = 0
        for y in stride(from: h - 1, through: 0, by: -1) {
            if stride(from: x0, to: w - 30, by: 3).contains(where: { differs(rep.colorAt(x: $0, y: y)) }) { last = y; break }
        }
        let height = min(h, max(Int(560 * scale), last + Int(24 * scale)))
        guard let cg = rep.cgImage?.cropping(to: CGRect(x: 0, y: 0, width: w, height: height)) else { return nil }
        let out = NSBitmapImageRep(cgImage: cg)
        out.size = NSSize(width: rep.size.width, height: CGFloat(height) / scale)
        return out
    }
}

enum KeyboardLayouts {
    struct Layout: Hashable { let id: String; let name: String }

    static let latin: [Layout] = {
        let filter = [kTISPropertyInputSourceType as String: kTISTypeKeyboardLayout as String,
                      kTISPropertyInputSourceIsASCIICapable as String: true] as CFDictionary
        let sources = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource] ?? []
        let layouts = sources.compactMap { source -> Layout? in
            guard let id = InputSourceRegistrar.string(source, kTISPropertyInputSourceID),
                  let name = InputSourceRegistrar.string(source, kTISPropertyLocalizedName) else { return nil }
            return Layout(id: id, name: name)
        }
        return Array(Set(layouts)).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }()
}

private struct PreferenceField: View {
    let preference: ExtensionBundle.Preference
    let value: String
    let saved: Bool
    let save: (String) -> Void
    var ending: String? = nil
    let remove: () -> Void
    @State private var text = ""
    @State private var edited = false
    @State private var editingPassword = false
    @FocusState private var focused: Bool

    var body: some View {
        LabeledContent {
            switch preference.kind {
            case .checkbox:
                Toggle("", isOn: Binding(get: { value == "true" }, set: { save($0 ? "true" : "false") })).labelsHidden()
            case .dropdown:
                Picker("", selection: Binding(get: { value }, set: { save($0) })) {
                    ForEach(preference.choices, id: \.value) { Text($0.title).tag($0.value) }
                }
                .labelsHidden().frame(maxWidth: 220)
            case .password:
                KeyRowContent(state: saved ? .saved(ending: ending) : .missing, missing: tr("还没有设置", "Not set yet"),
                              prompt: tr("粘贴", "Paste it"),
                              removeTitle: { everywhere in
                                  everywhere ? tr("从你所有的 Mac 上移除「\(preference.title)」？", "Remove “\(preference.title)” from all your Macs?")
                                      : tr("从这台 Mac 上移除「\(preference.title)」？", "Remove “\(preference.title)” from this Mac?")
                              },
                              save: save, remove: remove, editing: $editingPassword)
                    .frame(maxWidth: 360)
            case .textfield:
                TextField("", text: Binding(get: { text }, set: { if $0 != text { text = $0; edited = true } }),
                          prompt: preference.defaultValue.map { Text($0) })
                    .labelsHidden().focused($focused)
                    .onSubmit(commitText)
                    .onChange(of: focused) { if !focused { commitText() } }
                    .onAppear { text = value }
                    .onChange(of: value) { if !edited { text = value } }
                    .frame(maxWidth: 220)
            }
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(preference.title + (preference.required ? " *" : ""))
                if let description = preference.description {
                    Text(description).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func commitText() {
        guard edited else { return }
        edited = false
        if text != value { save(text) }
    }
}
