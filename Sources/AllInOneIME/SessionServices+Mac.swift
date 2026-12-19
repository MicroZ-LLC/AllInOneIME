import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMERime
import AppKit
import os

extension SessionServices {
    /// The letters put in as typed once (an English word is learned the second time), every field's, until the input
    /// method quits.
    @MainActor
    private static let lettersTypedOnce = EnglishWords.TypedOnce()
    /// The words learned while the config file doesn't parse, every field's, until it does and allows them (or the input
    /// method quits).
    @MainActor
    private static let wordsHeld = EnglishWords.Held()

    /// Where the English words learned, and the candidates removed, are written into the config file, off the main
    /// thread (`EnglishWords.Writer`): every field's, in order. The file as it is then is read there too, so the next key
    /// finds it read (`LiveConfig.take`) and doesn't parse it again. What it couldn't write yet is tried again once the
    /// file reads anew and parses (`LiveConfig.parsedAnew`), and drained before the input method ends (`main.swift`):
    /// any thread.
    static let englishWordsWriter = EnglishWords.Writer { url in
        guard let read = LiveConfig.read(url) else { return }
        DispatchQueue.main.async { LiveConfig.take(read) }
    }

    /// This Mac's: the config file as of now, what UserDefaults keeps, Spotlight, Terminal, Notes or a folder or Notion,
    /// Reminders, Contacts and Messages, the keychain. Main thread only, but for the `@Sendable` ones.
    @MainActor
    static var mac: SessionServices {
        var services = SessionServices(converter: sharedConverter, loadSettings: { LiveConfig.current })
        // What hiding sensitive information hides, for what leaves for an agent, a CLI or a web chat (`Egress`): the file
        // as last read, nil while it doesn't parse. Without it a conversation handed on would read the file on the key's
        // thread (the converter's loader).
        services.redactionSettings = { LiveConfig.currentIfValid?.redaction }
        // The connection to the user's cloud provider opened as an AI command is written, after a pause.
        services.warmsConnections = true
        // librime's session once it has deployed; without the Chinese pack it never starts (Latin letters).
        services.levelOne = {
            if let session = RimeReadinessLogger.makeSession() { return .engine(session) }
            return RimeService.shared.isStarted ? .starting : .none
        }
        services.engineIsValid = { ($0 as? RimeSession)?.isValid ?? true }
        // English words among pinyin's candidates; a word learned, and a candidate removed, go into the config file (the
        // self-test's own while it runs) a moment later, never while the key is handled.
        services.englishDictionary = { RimeService.shared.englishDictionary }
        services.englishTypedOnce = lettersTypedOnce
        services.englishWordsHeld = wordsHeld
        services.learnEnglishWord = { englishWordsWriter.learn($0, at: Config.defaultURL) }
        services.removeCandidate = { englishWordsWriter.remove($0, at: Config.defaultURL) }
        // The Mac's Text Replacements among the candidates, read as a composition starts, on the main thread, only while
        // their switch is on (the session asks for none otherwise); the first read makes the spell checker. Never logged.
        services.textReplacements = { MainActor.assumeIsolated { MacTextReplacements.read() } }
        // Until it is in the file every field leaves it out; once it is, the file's list has the say (a restore there
        // reaches every field).
        services.unwrittenRemovals = { englishWordsWriter.unwrittenRemovals(at: Config.defaultURL) }
        services.hangulTables = { LanguagePackManager.shared.hangulTables() }
        services.hindiTables = { LanguagePackManager.shared.hindiTables() }
        services.usableLanguages = { LanguagePackManager.shared.usable($0) }
        services.voiceSupported = { VoiceInput.isSupported }
        services.plugins = { LivePlugins.current(rescan: $0) }
        // A field that takes the focus has them as last scanned at once, scanned again in the background.
        services.rescanPlugins = { scanned in LivePlugins.rescan(scanned: scanned) }
        services.scriptStatus = { command in MainActor.assumeIsolated { ScriptStatus.shared.text(for: command) } }
        services.refreshStatuses = { shown, environment, ended in
            MainActor.assumeIsolated { ScriptStatus.shared.refresh(shown, environment: environment, ended: ended) }
        }
        services.jargon = { LiveJargon.entries(for: $0) }
        services.issueDiagnostics = { config, plugins, extensions in
            MainActor.assumeIsolated { IssueReporting.diagnostics(config: config, plugins: plugins, extensions: extensions) }
        }
        // `@reportissue`: the process's trace and problems, in memory only; the screenshot, never asking for a permission.
        services.reportTrace = .shared
        services.recentProblems = { RecentProblems.shared.withLock { $0.lines(now: Date()) } }
        services.reportScreenshot = { typed in MainActor.assumeIsolated { ReportPictures.availability(typed: typed) } }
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
        // The menu bar panel lists the saved notes it can open.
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
        // A question is kept only with "Remember recent questions" on in the config file as it parses now: never by the
        // defaults while it doesn't (on by default), nor by the settings as they were while a change is still being read
        // (`LiveConfig.whenRead`); and never while they're being forgotten, until Remember is turned on again
        // (`QuestionHistoryStore.record`).
        services.recordQuestion = { entry in
            LiveConfig.whenRead {
                let latest = LiveConfig.latest
                guard latest.settled, latest.config?.rememberQuestions == true else { return }
                QuestionHistoryStore.record(entry)
            }
        }
        services.loadOpenHistory = { OpenHistoryStore.history }
        services.recordOpen = { OpenHistoryStore.record($0) }
        // This week's stats: counted in memory, written a moment later off the key's thread (`WeekStatsStore`).
        services.weekStats = WeekStatsShared.store.stats
        services.loadRecentHandles = { RecentRecipients.handles }
        services.saveRecentHandles = { RecentRecipients.handles = $0 }
        services.secureInputActive = { SecureInput.isOn }
        // The mouse's buttons and drags, and the wheel: the system times each kind apart, so that the wheel over our own
        // panels hides no click in the field before it (`InputSession.caretMayHaveMoved`).
        let buttons: [CGEventType] = [.leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown, .rightMouseUp,
                                      .rightMouseDragged, .otherMouseDown, .otherMouseUp, .otherMouseDragged]
        let used = { (kinds: [CGEventType], seconds: TimeInterval) in
            kinds.contains { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) < seconds }
        }
        services.pointerUsedWithin = { used(buttons + [.scrollWheel], $0) }
        services.buttonUsedWithin = { used(buttons, $0) }
        // Any key down, also one the input method is never handed (a key taken by the app's menu, fn-F, fn-A and the other
        // fn shortcuts by the system): fn held with it is that shortcut's, no dictation. The system's own count, no
        // permission.
        services.keyPressedWithin = { used([.keyDown], $0) }
        // The pointer moved: fn held while aiming a click is no hold to talk. The system's own count too.
        services.pointerMovedWithin = { used([.mouseMoved], $0) }
        // fn still down with no mouse button pressed, as a sanity check when the hold timer fires (the composer tracks the
        // key from the events: held on its own).
        services.isVoiceKeyHeld = macVoiceKeyHeld
        // What macOS itself does on fn (System Settings → Keyboard), read when fn is tapped: the tap says how to talk only
        // where it does nothing (a tap meant to switch the input source, or to open Emoji & Symbols, says nothing).
        services.fnKeyAction = { VoiceInput.fnKeyAction }
        services.recognizeText = Platform.current.text
        // The window in front for a request that points at it ("@ 总结这个"): Accessibility only, off the main thread.
        services.frontContextAllowed = { AXIsProcessTrusted() }
        services.frontContext = { app in MainActor.assumeIsolated { FrontContextReader.reader(for: app) } }
        // An Electron app's read wakes its tree and checks the focused field itself: a field its password check couldn't
        // tell (asleep at the focus, as Slack's often is) doesn't keep the window from being asked for.
        // A web view host too (Microsoft Teams): the window's read wakes its page tree and tells the focused element itself
        // before anything is read (`ChromiumApps.Known.wakesWithEnhancedUserInterface`).
        services.wakesTree = { app in
            app.map { FrontContextReader.wakesTree($0) || AllInOneIMEInputController.chromiumApps.isWebViewHost($0) } ?? false
        }
        // A web view host (Microsoft Teams) keeps telling a deleted character before the caret after ⌫: the core goes by
        // what it put in and what ⌫ took out instead (the magic key in a box emptied with ⌫ opens the list).
        services.staleAfterBackspace = { app in app.map { AllInOneIMEInputController.chromiumApps.isWebViewHost($0) } ?? false }
        // The same host's Accessibility tells the truth about the caret (the selected range's start, 0 in an emptied box): the
        // core asks it for the magic key only, once per key, where it would go by the field's stale character. Numbers only
        // in the log, also where it answers nothing or late (whether Teams answers while it waits for the key is not known).
        services.caretOffsetFromAccessibility = { app in
            guard let app, AllInOneIMEInputController.chromiumApps.isWebViewHost(app) else { return nil }
            let started = ProcessInfo.processInfo.systemUptime
            let offset = FocusedField.accessibilityCaretOffset(in: app)
            let milliseconds = Int((ProcessInfo.processInfo.systemUptime - started) * 1000)
            log.notice("magic key: accessibility caret \(offset.map(String.init) ?? "nil", privacy: .public) in a stale host (\(milliseconds, privacy: .public) ms)")
            return offset
        }
        // `@open`: Spotlight's names told before what the files contain, as its text is typed (`FileSearchProgress`); what
        // is known at once listed from the key that changed the text, from memory made ready now, off the main thread.
        // A row that opens an app, a folder or a file shows its own icon (`ItemIcons`): loaded off the main thread with the
        // results, as they are found (what is known at once as it is kept; a search's before it is told), kept by path
        // (`wireUI`). A row drawn before its icon was in has the symbol until it is, then its icon.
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
        // One @: Spotlight's names for its text, below what is known at once.
        services.searchFileNames = { query, history in
            let rows = await FileSearch.names(query, history: history)
            await ItemIcons.shared.load(paths(rows))
            return rows
        }
        services.runInTerminal = { try TerminalLauncher.agent($0, prompt: $1) }
        services.continueInAgent = { try TerminalLauncher.agent($0, prompt: $1) }
        services.continueClaudeSession = { try await ClaudeSessionMac.handOff(followUp: $0) }
        services.agentInstalled = { kind, custom in MainActor.assumeIsolated { AgentAvailability.installed(kind, custom: custom) } }
        // By bundle id (`ChatHandoff.claudeAppID` …), off the main thread (`AgentAvailability.installed(app:)`).
        services.appInstalled = { id in MainActor.assumeIsolated { AgentAvailability.installed(app: id) } }
        services.launchInTerminal = { try TerminalLauncher.launch($0) }
        services.programInstalled = { program in
            if program.isEmpty { return false }  // a custom agent without a command
            if program.hasSuffix(".app") { return FileManager.default.fileExists(atPath: program) }  // a send command's app
            return ClaudeSessionMac.isInstalled(program)  // an agent's CLI where its session finds it, a desktop app's too
        }
        services.startAgent = { try await AgentMonitor.shared.start($0) }
        services.listAgents = { try await AgentMonitor.shared.list() }
        services.lastAgents = { MainActor.assumeIsolated { AgentMonitor.shared.lastListed } }
        services.runProgram = { CommandRunner.run($0, input: $1) }
        // The plugin's preferences (`ctx.preferences`, as its completions get them), read once it runs: passwords from the
        // keychain.
        services.runPlugin = { plugin, input, language in
            PluginRunner.run(plugin, input: input, language: language, preferences: { SuggestionsShared.pluginPreferences(plugin) })
        }
        services.loadExtensions = { config, rescan in
            if rescan { LiveExtensions.discoverIfDue(config) }
            return LiveExtensions.current(config, rescan: rescan)
        }
        services.extensionPreferences = { LiveExtensions.preferences(of: $0, config: $1) }
        // Script extensions run where the menu bar panel lists those that go on in the background (`ScriptTasks`).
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
        services.takeRenameNotice = { BuiltinRenames.takeNotice($0) }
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

    /// How many times the panels' shared wiring was done (`wireUI`): once, at launch. A test sets it back to 0.
    @MainActor static var uiWirings = 0

    /// What every field's panel shares, wired once when the input method starts (`runServer`, the self-test), never for
    /// each field's session (`mac`): clipboard history's image rows show a larger picture of the one pointed at or chosen
    /// beside the panel (`ImagePreview`), and an image made ready and kept after the panel opened has its row there
    /// (`ClipboardHistoryShared.keptLater`); a row that opens an app, a folder or a file shows
    /// its own icon once it is loaded (`ItemIcons`), and what `@open` knows at once has its icons fetched as it is kept
    /// (`InstantFiles`); an `@question` conversation is drawn as a chat (`ChatPanelLook`).
    @MainActor
    static func wireUI() {
        guard uiWirings == 0 else { return }
        ImagePreview.shared.attach(to: CandidatePanel.shared)
        ClipboardHistoryShared.keptLater = { AllInOneIMEInputController.activeController?.received(.clipboardHistoryChanged) }
        CandidateView.itemIcon = { ItemIcons.shared.icon(requesting: $0) }
        CandidateView.chatLook = ChatPanelLook()
        ItemIcons.shared.onLoaded = { paths in MainActor.assumeIsolated { CandidateView.itemIconsCameIn(paths) } }
        InstantFiles.shared.onKept = { ItemIcons.shared.prefetch($0) }
        // `@open`'s row for AllInOneIME Settings (or the input method) opens this process's settings, in front.
        FileOpenPolicy.opensOwnApp = { SettingsWindow.shared.show(activating: true) }
        uiWirings += 1
    }

    /// The kind of this Mac's own errors (Notes, Reminders) for the public log, without their text; nil: another's.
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

    /// fn (the Mac's voice key, `ModifierRoles.mac`) still down and no mouse button pressed: the Mac's `isVoiceKeyHeld`.
    static func macVoiceKeyHeld() -> Bool {
        NSEvent.modifierFlags.contains(.function) && NSEvent.pressedMouseButtons == 0
    }
}
