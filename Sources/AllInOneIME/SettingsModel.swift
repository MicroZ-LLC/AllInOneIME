import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import AuthenticationServices
import SwiftUI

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

    func triggered(_ text: String) -> String { config.triggered(text) }
    @Published private(set) var profiles: [String] = []
    @Published private(set) var testStatus: TestStatus = .idle
    @Published var keySources: [Provider: APIKeys.Source] = [:]
    @Published var keyEndings: [Provider: String] = [:]
    @Published var keyHosts: [Provider: String] = [:]
    @Published var keyError: String?
    @Published var learned: [LearnedItem] = []
    @Published var selectionOffApps: [String] = []
    @Published var weekStatsKept = false

    @Published var recentQuestions = QuestionHistoryStore.history.entries.count
    @Published var forgettingQuestions = QuestionHistoryStore.deleting

    typealias TestStatus = SettingsStore.TestStatus

    var configURL: URL { store.configURL }
    @Published var spot: SettingsSpot? { didSet { keepShown(spot) } }
    @Published var expandedLists: Set<CollapsedRows.Kind> = []
    @Published var untucked: Set<SettingsSpot> = []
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

    @Published var wordsField = ""
    var wordsShown: [String] = []
    var wordsEdited = false

    var applyMenuBarIcon: @MainActor (Bool) -> Void = { MenuBarIcon.shared.apply($0) }

    @Published var fuzzyBlocked = false
    var applyRimePatch: @MainActor ([String], ChineseCharacters, PinyinScheme, ShapeCode?) -> FuzzyPinyin.Outcome? = { RimeFuzzy.apply($0, characters: $1, scheme: $2, shapeCode: $3) }

    static var looksUpKeys = true
    var keyLookups = 0
    var keysShown = false

    @Published var sessionAvailability: [SessionAgent: ClaudeSession.Availability] = ClaudeSessionMac.managers.mapValues(\.availability)

    @Published var notionTokenSource: APIKeys.Source?
    @Published var notionTokenEnding: String?
    @Published var notionTokenError: String?
    @Published var notesTestStatus: TestStatus = .idle
    @Published var notionLink = ""
    var notesTestTask: Task<Void, Never>?
    var pickNotesFolder: @MainActor (URL?) -> URL? = { SettingsModel.askForNotesFolder($0) }

    @Published var notesFolderMissing = false
    var notesFolderLook = 0

    @Published var account: HostedAccount?
    @Published var accountBusy = false
    @Published var accountError: String?
    var accountRefresh: Task<Void, Never>?
    var authSession: ASWebAuthenticationSession?
    let presenter = AuthPresenter()

    @Published var plugins: [InstalledPlugin] = []
    @Published var skippedPlugins: [PluginStore.Skipped] = []
    @Published var pluginError: String?
    var pluginsFolder = PluginStore.directory
    var library = PluginLibrary()
    @Published var libraryEntries: [PluginIndex.Entry]?
    @Published var libraryStatus: [String: PluginLibrary.Status] = [:]
    @Published var libraryBusy = false
    @Published var installingPlugin: String?
    @Published var libraryError: String?
    @Published var installError: InstallFailure?
    @Published var route = SettingsRoute()
    @Published var commandsPlace = CommandShelfPlace()

    @Published var extensionFolders: [ExtensionStore.Folder] = []
    @Published var extensionIndex = ExtensionIndex.empty
    @Published var extensionNames: [String: String] = [:]
    @Published var skippedExtensions: [ExtensionStore.Skipped] = []
    @Published var hiddenExtensions: [String: ScriptCommand.Problem] = [:]
    @Published var snippetNames: [String: String] = [:]
    @Published var hiddenSnippets: [String: ScriptCommand.Problem] = [:]
    @Published var passwordsSaved: Set<String> = []
    @Published var passwordEndings: [String: String] = [:]
    @Published var extensionError: String?
    @Published var extensionDigests: [String: String?] = [:]
    var extensionReadSerials: [String: Int] = [:]
    var extensionSwitchPresses: [String: Int] = [:]
    var extensionSerial = 0
    @Published var extensionWork = 0
    var readExtension: (@Sendable (ScriptCommand, URL) -> String?)?

    var profileRegion: String {
        aws.status(for: config.awsProfile)?.region ?? aws.summaries.first { $0.name == config.awsProfile }?.region ?? "us-east-1"
    }

    var credentialStatus: String { aws.line(profile: config.awsProfile) }

    var credentialsReady: Bool { aws.status(for: config.awsProfile)?.isReady == true }

    @Published var installedModels: [Language: Bool] = [:]
    @Published var modelProgress: [Language: Double] = [:]
    @Published var microphone = VoiceInput.microphoneAccess
    @Published var voiceError: String?

    @Published var jargonCount = 0
    @Published var jargonExists = false { didSet { LiveJargon.listExists = jargonExists } }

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
