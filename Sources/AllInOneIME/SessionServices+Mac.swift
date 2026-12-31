import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMERime
import AppKit

extension SessionServices {
    @MainActor
    private static let lettersTypedOnce = EnglishWords.TypedOnce()
    @MainActor
    private static let wordsHeld = EnglishWords.Held()

    private static let ratesOnDisk = CurrencyRatesStore(file: CorePaths.dataDir.appendingPathComponent("currency-rates.json")) {
        try await CurrencyRatesStore.fromExchangeRateAPI()
    }

    private static let sharedResultCounts = ResultCountStore(defaults: UserDefaultsStore())

    static let englishWordsWriter = EnglishWords.Writer { url in
        guard let read = LiveConfig.read(url) else { return }
        DispatchQueue.main.async { LiveConfig.take(read) }
    }

    @MainActor
    static var mac: SessionServices {
        var services = SessionServices(converter: sharedConverter, loadSettings: { LiveConfig.current })
        services.redactionSettings = { LiveConfig.currentIfValid?.redaction }
        services.warmsConnections = true
        services.levelOne = {
            if let session = RimeReadinessLogger.makeSession() { return .engine(session) }
            return RimeService.shared.isStarted ? .starting : .none
        }
        services.engineIsValid = { ($0 as? RimeSession)?.isValid ?? true }
        services.englishDictionary = { RimeService.shared.englishDictionary }
        services.englishTypedOnce = lettersTypedOnce
        services.englishWordsHeld = wordsHeld
        services.learnEnglishWord = { englishWordsWriter.learn($0, at: Config.defaultURL) }
        services.removeCandidate = { englishWordsWriter.remove($0, at: Config.defaultURL) }
        services.textReplacements = { MainActor.assumeIsolated { MacTextReplacements.read() } }
        services.unwrittenRemovals = { englishWordsWriter.unwrittenRemovals(at: Config.defaultURL) }
        services.hangulTables = { LanguagePackManager.shared.hangulTables() }
        services.hindiTables = { LanguagePackManager.shared.hindiTables() }
        services.usableLanguages = { LanguagePackManager.shared.usable($0) }
        services.voiceSupported = { VoiceInput.isSupported }
        services.plugins = { LivePlugins.current(rescan: $0) }
        services.rescanPlugins = { scanned in LivePlugins.rescan(scanned: scanned) }
        services.scriptStatus = { command in MainActor.assumeIsolated { ScriptStatus.shared.text(for: command) } }
        services.refreshStatuses = { shown, environment, ended in
            MainActor.assumeIsolated { ScriptStatus.shared.refresh(shown, environment: environment, ended: ended) }
        }
        services.jargon = { LiveJargon.entries(for: $0) }
        services.issueDiagnostics = { config, plugins, extensions in
            MainActor.assumeIsolated { IssueReporting.diagnostics(config: config, plugins: plugins, extensions: extensions) }
        }
        services.reportTrace = .shared
        services.recentProblems = { RecentProblems.shared.withLock { $0.lines(now: Date()) } }
        services.reportScreenshot = { typed in MainActor.assumeIsolated { ReportPictures.availability(typed: typed) } }
        services.sendReport = { try await ReportDelivery.send($0) }
        services.needsTheUser = { error in
            switch error {
            case NotesBridge.NotesError.notPermitted, RemindersBridge.RemindersError.notPermitted,
                 RemindersBridge.RemindersError.noAccount:
                return true
            case let error as NoteError:
                return error.needsTheUser
            default:
                return false
            }
        }
        services.errorKind = { macErrorKind($0) }
        services.noteSaved = { saved in
            guard let id = saved.id else { return }
            let title = saved.title
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .allInOneIMENoteSaved, object: nil, userInfo: ["id": id, "title": title])
            }
        }
        services.loadCommandUsage = { CommandUsageStore.usage }
        services.saveCommandUsage = { CommandUsageStore.save($0) }
        services.loadQuestionHistory = { QuestionHistoryStore.history }
        services.recordQuestion = { entry in
            LiveConfig.whenRead {
                let latest = LiveConfig.latest
                guard latest.settled, latest.config?.rememberQuestions == true else { return }
                QuestionHistoryStore.record(entry)
            }
        }
        services.loadOpenHistory = { OpenHistoryStore.history }
        services.recordOpen = { OpenHistoryStore.record($0) }
        services.weekStats = WeekStatsShared.store.stats
        services.resultCounts = sharedResultCounts
        services.loadRecentHandles = { RecentRecipients.handles }
        services.saveRecentHandles = { RecentRecipients.handles = $0 }
        services.secureInputActive = { SecureInput.isOn }
        services.pointerUsedWithin = { RecentInput.shared.used([.button, .wheel], within: $0) }
        services.buttonUsedWithin = { RecentInput.shared.used([.button], within: $0) }
        services.keyPressedWithin = { RecentInput.shared.used([.key], within: $0) }
        services.pointerMovedWithin = { RecentInput.shared.used([.move], within: $0) }
        services.isVoiceKeyHeld = macVoiceKeyHeld
        services.fnKeyAction = { VoiceInput.fnKeyAction }
        services.recognizeText = Platform.current.text
        services.frontContextAllowed = { AXIsProcessTrusted() }
        services.frontContext = { app in MainActor.assumeIsolated { FrontContextReader.reader(for: app) } }
        services.recentMessages = { RecentMessagesReader.reader(for: $0) }
        services.wakesTree = { app in
            app.map { FrontContextReader.wakesTree($0) || AllInOneIMEInputController.chromiumApps.isWebViewHost($0) || ChatAppReaders.wakes($0) } ?? false
        }
        services.currencyRates = ratesOnDisk
        services.accountMail = { AccountMail.current() }
        services.calendarHolidays = { MainActor.assumeIsolated { HolidayCalendars.shared.holidaysToAnswerWith() } }
        services.systemAnswersSums = { app in
            guard #available(macOS 15, *), let app else { return false }
            let apps = AllInOneIMEInputController.chromiumApps
            return !apps.isChromium(app) && !apps.isWebViewHost(app)
        }
        services.staleAfterBackspace = { app in app.map { AllInOneIMEInputController.chromiumApps.isWebViewHost($0) } ?? false }
        services.emptiedUnseen = { app in app.map { AllInOneIMEInputController.chromiumApps.isChromium($0) } ?? false }
        @Sendable func paths(_ rows: [SearchResult]) -> [String] { rows.filter { $0.webURL == nil }.map(\.path) }
        services.searchFiles = { query, history in
            let found = FileSearchProgress.found.map { told in
                { @Sendable (rows: [SearchResult]) in
                    ItemIcons.shared.preload(paths(rows))
                    told(rows)
                }
            }
            let rows = await FileSearch.run(query, history: history, found: found)
            await ItemIcons.shared.load(paths(rows))
            return rows
        }
        InstantFiles.shared.prepare(history: OpenHistoryStore.history)
        services.instantResults = { InstantFiles.shared.results($0, history: $1) }
        services.searchFileNames = { query, history in
            let rows = await FileSearch.names(query, history: history)
            await ItemIcons.shared.load(paths(rows))
            return rows
        }
        services.runInTerminal = { try TerminalLauncher.agent($0, prompt: $1) }
        services.continueInAgent = { try TerminalLauncher.agent($0, prompt: $1, directory: ClaudeSessionMac.continueFolder($0)) }
        services.continueClaudeSession = { try await ClaudeSessionMac.handOff(followUp: $0) }
        services.agentInstalled = { kind, custom in MainActor.assumeIsolated { AgentAvailability.installed(kind, custom: custom) } }
        services.appInstalled = { id in MainActor.assumeIsolated { AgentAvailability.installed(app: id) } }
        services.launchInTerminal = { try TerminalLauncher.launch($0) }
        services.programInstalled = { program in
            if program.isEmpty { return false }
            if program.hasSuffix(".app") { return FileManager.default.fileExists(atPath: program) }
            return ClaudeSessionMac.isInstalled(program)
        }
        services.startAgent = { try await AgentMonitor.shared.start($0) }
        services.keepAgentPlace = { place in
            MainActor.assumeIsolated { AgentReturnKeeper.shared.keep(place, typedBy: AllInOneIMEInputController.activeController) }
        }
        services.showInAgentReply = { id, hidden in
            DispatchQueue.main.async { MainActor.assumeIsolated { AgentSpots.shared.keep(hidden, hiddenFrom: id) } }
        }
        services.listAgents = { try await AgentMonitor.shared.list() }
        services.lastAgents = { MainActor.assumeIsolated { AgentMonitor.shared.lastListed } }
        services.agentReturns = { MainActor.assumeIsolated { AgentReturnKeeper.shared.shown } }
        services.markAgentSpot = { MainActor.assumeIsolated { AgentSpots.shared.mark(typedBy: AllInOneIMEInputController.activeController) } }
        services.agentSpots = { MainActor.assumeIsolated { AgentSpots.shared.ids } }
        services.runProgram = { CommandRunner.run($0, input: $1) }
        services.runPlugin = { plugin, input, language in
            PluginRunner.run(plugin, input: input, language: language, preferences: { SuggestionsShared.pluginPreferences(plugin) })
        }
        services.loadExtensions = { config, rescan in
            if rescan { LiveExtensions.discoverIfDue(config) }
            return LiveExtensions.current(config, rescan: rescan)
        }
        services.extensionPreferences = { LiveExtensions.preferences(of: $0, config: $1) }
        services.startScript = { script, arguments, environment, event in
            MainActor.assumeIsolated {
                ScriptTasks.shared.start(script, arguments: arguments, environment: environment, detached: false) { update in
                    switch update {
                    case let .update(update): event(.update(update))
                    case let .failed(error): event(.failed(error))
                    }
                }
            }
        }
        services.cancelScript = { run in MainActor.assumeIsolated { ScriptTasks.shared.cancel(run) } }
        services.detachScript = { run in MainActor.assumeIsolated { ScriptTasks.shared.detach(run) } }
        services.startScriptInBackground = { script, arguments, prepare, say in
            MainActor.assumeIsolated { ScriptTasks.shared.startInBackground(script, arguments: arguments, prepare: prepare, say: say) }
        }
        services.takeRenameNotice = {
            BuiltinRenames.takeNotice($0) ?? MainActor.assumeIsolated { UpdateController.shared.automaticNotice() }
        }
        services.noteDestination = { settings in MainActor.assumeIsolated { NoteSaving.destination(settings) } }
        services.parseReminder = { ReminderParser().parse($0, now: Date()) }
        services.addReminder = { _ = try await RemindersBridge.add($0) }
        services.loadContacts = {
            if case let .contacts(contacts) = await ContactBook.load() { return contacts }
            return nil
        }
        services.cachedContacts = { ContactBook.cached() }
        services.messageSender = AppleScriptMessageSender()
        return services
    }

    @MainActor static var uiWirings = 0

    @MainActor
    static func wireUI() {
        guard uiWirings == 0 else { return }
        ImagePreview.shared.attach(to: CandidatePanel.shared)
        ClipboardHistoryShared.keptLater = { AllInOneIMEInputController.activeController?.received(.clipboardHistoryChanged) }
        CandidateView.itemIcon = { ItemIcons.shared.icon(requesting: $0) }
        CandidateView.chatLook = ChatPanelLook()
        ItemIcons.shared.onLoaded = { paths in MainActor.assumeIsolated { CandidateView.itemIconsCameIn(paths) } }
        InstantFiles.shared.onKept = { ItemIcons.shared.prefetch($0) }
        FileOpenPolicy.opensOwnApp = { SettingsWindow.shared.show(activating: true) }
        uiWirings += 1
    }

    static func macErrorKind(_ error: Error) -> String? {
        switch error {
        case NotesBridge.NotesError.notPermitted: return "notes not permitted"
        case let NotesBridge.NotesError.failed(number): return "notes error \(number)"
        case RemindersBridge.RemindersError.notPermitted: return "reminders not permitted"
        case RemindersBridge.RemindersError.noAccount: return "reminders no account"
        case RemindersBridge.RemindersError.notFound: return "reminder not found"
        case let RemindersBridge.RemindersError.failed(code): return "reminders error \(code)"
        default: return nil
        }
    }

    static func macVoiceKeyHeld() -> Bool {
        NSEvent.modifierFlags.contains(.function) && NSEvent.pressedMouseButtons == 0
    }
}
