import Foundation

/// What a text field's session asks of the system it runs on, or has it do: the settings as they are now, what is kept
/// between fields and launches, programs and terminals, notes, reminders, contacts and messages, the files `@open`
/// finds. The shell fills it in (the Mac's: `SessionServices.mac`, in the app); a test, or the Mac's self-test, puts
/// stand-ins in that never reach the user's own.
///
/// Called on the session's thread, except those marked `@Sendable`: `SessionTasks` runs them off it. The defaults do
/// nothing and keep nothing.
public struct SessionServices {
    /// Level two: the AI requests (one `Converter`, one cache, shared by every field).
    public var converter: Converter
    /// Whether a cloud provider's connection is opened ahead of a request, the draft an AI command or the first key in a
    /// field with cloud autocomplete (`Converter.warmConnection`: a HEAD, nothing of the user's, only to a built-in
    /// provider's own host a request succeeded at before). Off by default: a test's sessions send nothing they aren't
    /// asked to.
    public var warmsConnections = false
    /// The settings as they are now (re-read when the file changed).
    public var loadSettings: () -> Config

    // MARK: Level one

    /// Level one's engine for a field: librime's once it has deployed (`.engine`), none while it deploys (`.starting`: keys
    /// go to the application), none at all (`.none`: no Chinese pack, Latin letters: `LatinEngine`).
    public var levelOne: () -> LevelOne
    /// Whether an engine `levelOne` gave is still good (librime deployed again: its sessions are gone).
    public var engineIsValid: (PinyinEngine) -> Bool
    /// The keyboard layout the keys come from, for dead keys (`DeadKeyComposer`; nil: the platform composes them).
    public var keyTranslator: () -> (any KeyTranslator)?
    /// The Korean and Hindi packs' tables (nil: not installed), and which of the input languages can be typed (a pack
    /// still downloading can't).
    public var hangulTables: () -> HangulTables?
    public var hindiTables: () -> HindiTables?
    public var usableLanguages: ([Language]) -> [Language]
    /// Whether voice input can work here (the system's speech recognition).
    public var voiceSupported: () -> Bool
    /// rime-ice's English dictionary, for the English words put among librime's candidates (`EnglishWordsEngine`); nil:
    /// none are (no Chinese pack, a test's engine).
    public var englishDictionary: () -> EnglishDictionary?
    /// The Mac's Text Replacements (System Settings > Keyboard > Text Replacements), shortcut to phrase (#249): the Mac's
    /// shell reads NSSpellChecker's `userReplacementsDictionary`. None by default.
    public var textReplacements: () -> [String: String] = { [:] }
    /// An English word learned from letters put in as typed (`EnglishWords.learnable`): kept in the settings
    /// (`EnglishWords.learn`, `Config.englishWords`) off the session's thread (`EnglishWords.Writer`), as it is told
    /// while a key is handled; the session offers the word at once.
    public var learnEnglishWord: (String) -> Void
    /// A candidate the user removed (`Composer.Effect.candidateRemoved`): kept on the list of those removed in the
    /// settings (`RemovedCandidates.remove`, `Config.removedCandidates`), off the session's thread
    /// (`EnglishWords.Writer`), as it is told while a key (or a click) is handled; the session's engine leaves it out at
    /// once.
    public var removeCandidate: (String) -> Void
    /// The candidates removed (`removeCandidate`), in any field, not in the settings yet (`EnglishWords.Writer`: being
    /// written, or kept since their write failed), oldest first: level one leaves them out besides the settings' list,
    /// and one written is the list's from then on, which a restore there brings back (`RemovedCandidates.Given`). Asked
    /// just before the settings are read; never waits for a write. Nil: the shell can't tell (a test's): one removed in a
    /// field stays out there until the settings list it.
    public var unwrittenRemovals: (() -> [String])?
    /// The letters put in as typed once (learned the second time), shared by every field of a launch: the shell gives one
    /// for them all; the default is these services' own.
    public var englishTypedOnce: EnglishWords.TypedOnce
    /// The words learned while the settings were only the defaults (their file doesn't parse), held until the user's
    /// allow them (`EnglishWords.Held`), shared by every field of a launch: the shell gives one for them all; the default
    /// is these services' own.
    public var englishWordsHeld: EnglishWords.Held

    // MARK: What is kept

    /// The command usage as kept (the order of the command list), and keeping it.
    public var loadCommandUsage: () -> CommandUsage
    public var saveCommandUsage: (CommandUsage) -> Void
    /// The recent `@question`s as kept, and keeping one.
    public var loadQuestionHistory: () -> QuestionHistory
    public var recordQuestion: (QuestionHistory.Entry) -> Void
    /// What `@open` opened before (listed first), and keeping one it opened.
    public var loadOpenHistory: () -> OpenHistory
    public var recordOpen: (String) -> Void
    /// The handles last messaged (`@imessage`), and keeping them.
    public var loadRecentHandles: () -> [String]
    public var saveRecentHandles: ([String]) -> Void
    /// This week's stats (`WeekStats`): each command run and clipboard history paste is counted there, and `@stats`
    /// shows them. The shell gives one for every field, kept in a file of its own off the key's thread; the default is
    /// these services' own, in memory.
    public var weekStats: WeekStats

    // MARK: The system

    /// Whether secure input is on anywhere (a password field, the lock screen): nothing is sent to a model or run then.
    public var secureInputActive: () -> Bool
    /// Whether a mouse button, a drag or the scroll wheel was used in the last `seconds`, anywhere: a Shift-click is no
    /// tap of Shift. On the session's own panels too (what may have moved the caret leaves their wheel out:
    /// `InputSession.caretMayHaveMoved`).
    public var pointerUsedWithin: (_ seconds: TimeInterval) -> Bool
    /// Whether a mouse button or a drag was used in the last `seconds`, anywhere: `pointerUsedWithin` without the wheel,
    /// so that the wheel over the session's own panels doesn't hide a click in the field before it
    /// (`InputSession.caretMayHaveMoved`). A shell that can't tell them apart leaves it false: `pointerUsedWithin` then
    /// tells the clicks too.
    public var buttonUsedWithin: (_ seconds: TimeInterval) -> Bool
    /// Whether a key went down in the last `seconds`, anywhere, also one the input method was never handed (a shortcut
    /// the app's menu or the system took): the voice key held with it is that shortcut's, no dictation
    /// (`Composer.keyPressedWithin`). A shell that can't tell leaves it false.
    public var keyPressedWithin: (_ seconds: TimeInterval) -> Bool
    /// Whether the pointer moved in the last `seconds`, anywhere: the voice key held while aiming a click (fn-click, a
    /// Ctrl-click) is that click's, no dictation (`Composer.voiceHoldElapsed`). A shell that can't tell leaves it false.
    public var pointerMovedWithin: (_ seconds: TimeInterval) -> Bool
    /// Whether the voice key is still held with no mouse button down, when its hold timer fires.
    public var isVoiceKeyHeld: () -> Bool
    /// What macOS itself does on a press of fn, the Mac's voice key (`FnKeyAction`), read when fn is tapped: a tap says
    /// how to talk only where it does nothing (`Composer.fnKeyAction`). Nil: the shell can't tell (not a Mac), nothing said.
    public var fnKeyAction: () -> FnKeyAction? = { nil }
    /// What reads a screenshot's text on the device (`Platform.current.text` by default).
    public var recognizeText: any TextRecognizer
    /// Whether line breaks can go into a terminal as a paste (the Mac's `TerminalPaste`: it may ask for a permission, so
    /// it's asked only for an answer that has them): an answer then keeps them there.
    public var pastesInTerminal: () -> Bool
    /// The web page the field is in, for `@agent` and `@reply` (`PageSource`; nil: none, or not to be read: the setting,
    /// no permission).
    public var page: (_ app: String?) -> PageSource?
    /// The window the field in `app` is in, read for a request that points at it (`Composer+FrontContext.swift`) or for
    /// Ask AI with what's in front (Composer+AskRows.swift): a reader made now, on the session's thread, run off it (it
    /// may block for seconds), nil from it when nothing is readable. Nil: this shell reads no window (the default: Windows
    /// and the others answer "nothing readable" to a request that points, and never list Ask AI with what's in front).
    public var frontContext: ((_ app: String?) -> (@Sendable () throws -> FrontContext?)?)?
    /// Whether the shell has permission to read windows, without making a reader or asking for permission.
    public var frontContextAllowed: () -> Bool = { true }
    /// Whether `app` is one whose accessibility tree the shell wakes for its read of the window (the Mac: an Electron
    /// app, Slack or Obsidian, or a web view host, Microsoft Teams), which then tells the focused element itself and reads nothing in a password field: there
    /// a field the password check couldn't tell (asleep at the focus) doesn't keep the window from being asked for, as in
    /// a Chromium browser (`InputSession.frontMayBeRead`). None by default.
    public var wakesTree: (_ app: String?) -> Bool = { _ in false }
    /// The typing pause after which a word that ends a request points at the window (`FrontPointer.pause`; a test's may be
    /// shorter).
    public var frontPause: TimeInterval = FrontPointer.pause
    /// Errors only the user can fix (a permission, an account): their notice stays up longer, the text on the clipboard
    /// too. Called off the session's thread.
    public var needsTheUser: @Sendable (Error) -> Bool
    /// An error's kind for the log, without any server-provided text (a shell's own errors; nil: the core's
    /// `InputSession.errorKind`). Called off the session's thread.
    public var errorKind: @Sendable (Error) -> String?

    // MARK: Commands

    /// `@open`: the files and apps named like the query, what it opened before first. As the text is typed, what it has
    /// found so far may be told before it is done (`FileSearchProgress`).
    public var searchFiles: @Sendable (_ query: String, _ history: OpenHistory) async -> [SearchResult]
    /// `@open` as its text is typed, on the key that changed it: what is known at once, without searching (the Mac's app
    /// index, what `@open` opened before, a path's folder as it was listed a moment ago), ranked as `searchFiles` ranks
    /// them. Nothing that waits: no search, nothing read from the disk (a path's folder is listed by `searchFiles` and
    /// `searchFileNames`, off the key's thread).
    public var instantResults: (_ query: String, _ history: OpenHistory) -> [SearchResult]
    /// One @ as its text is typed: the files and folders whose names Spotlight has for it (the Mac's: what `searchFiles`
    /// finds by name, without what the files contain; for a path, its folder's entries), listed below what is known at
    /// once as they come. None by default: the rows simply don't appear.
    public var searchFileNames: @Sendable (_ query: String, _ history: OpenHistory) async -> [SearchResult]
    /// `@agent`: starts the agent's arguments (`AgentKind.terminalArguments`) with the prompt in a terminal window.
    public var runInTerminal: (_ arguments: [String], _ prompt: String) throws -> Void
    /// An `@question` conversation going on in a coding agent (`ChatHandoff`): its arguments with the conversation.
    public var continueInAgent: (_ arguments: [String], _ prompt: String) throws -> Void
    /// Opens the input method's Claude session in a terminal (`ClaudeSessionManager.handOffOnceEnded`), the next
    /// question typed (maybe empty) as its first message; returns once our process has ended and Terminal started.
    public var continueClaudeSession: (_ followUp: String) async throws -> Void
    /// Whether an agent is installed (a custom one by its command), for the `@question` hand-off's choices.
    public var agentInstalled: (AgentKind, _ custom: [String]) -> Bool
    /// Whether the app with this bundle id is on this device (`ChatHandoff.claudeAppID` …), where the conversation's button
    /// goes when its maker's CLI isn't (`ChatHandoff.continueDestination`).
    public var appInstalled: (_ bundleID: String) -> Bool = { _ in false }
    /// A custom `terminal` command: runs its arguments in a terminal window.
    public var launchInTerminal: ([String]) throws -> Void
    /// Whether a command's program is installed (`@agent`'s agent, a custom command's `argv[0]`).
    public var programInstalled: @Sendable (String) -> Bool
    /// `@agent` in the background (Claude Code's): starting one (its id back), and the list (`@tasks`).
    public var startAgent: @Sendable (String) async throws -> String
    public var listAgents: @Sendable () async throws -> [(session: AgentSession, reply: String?)]
    /// The list as last seen, newest first (the last `@tasks`, or the shell's last look at the tasks), at once: what ⏎ on
    /// `@tasks` shows while `listAgents` runs. Nil: none seen yet.
    public var lastAgents: () -> [(session: AgentSession, reply: String?)]?
    /// A custom `run` command's program (and `@py`, `@js`), and a script plugin told the interface language.
    public var runProgram: @Sendable (CustomCommand, String) -> AsyncThrowingStream<ConversionUpdate, Error>
    public var runPlugin: @Sendable (InstalledPlugin, String, Language) -> AsyncThrowingStream<ConversionUpdate, Error>
    /// The script extensions for these settings (`rescan`: a text field became active, the index is built again in the
    /// background), and the values a bundle's commands get (passwords from the secret store: never while a key is
    /// handled).
    public var loadExtensions: (Config, _ rescan: Bool) -> ExtensionIndex
    public var extensionPreferences: @Sendable (ExtensionBundle, Config) -> [String: String]
    /// Script extensions run for a field's request (the Mac's `ScriptTasks`: its menu bar panel lists those that go on in
    /// the background): started with their environment, `event` told what they print, from any thread (nil: not
    /// started); stopped; left to go on in the background (the field was left while a `show` runs).
    public var startScript: (ScriptCommand, _ arguments: [String], _ environment: [String: String],
                             _ event: @escaping @Sendable (ScriptRunEvent) -> Void) -> Int?
    public var cancelScript: (Int) -> Void
    public var detachScript: (Int) -> Void
    /// A `background` script extension: started on its own once `prepare` made its environment, even if the field is
    /// gone by then; `say` tells why it didn't start.
    public var startScriptInBackground: (ScriptCommand, _ arguments: [String],
                                         _ prepare: @escaping @Sendable () async -> Result<[String: String], DescribedError>,
                                         _ say: @escaping (String) -> Void) -> Void
    /// The installed plugins (`rescan`: a text field became active: looked for again).
    public var plugins: (_ rescan: Bool) -> [InstalledPlugin]
    /// The plugins looked for again off the session's thread (a text field became active: one installed or removed shows
    /// up there; looking hashes their files), `scanned` told from any thread once they are: `plugins(false)` gives them
    /// then. Nil: the session asks `plugins(true)` (a shell where that's quick, a test's).
    public var rescanPlugins: ((_ scanned: @escaping @Sendable () -> Void) -> Void)?
    /// The status line of a script extension the command list shows (`ScriptCommand.status`), and running those that are
    /// due: `environment` gives each its environment, `ended` (from any thread) says one ended.
    public var scriptStatus: (ScriptCommand) -> String?
    public var refreshStatuses: (_ shown: [ScriptCommand], _ environment: @escaping @Sendable (ScriptCommand) async -> [String: String]?,
                                 _ ended: @escaping @Sendable () -> Void) -> Void
    /// The user's jargon list, for a jargon (黑话) result's explanations.
    public var jargon: (Config) -> [JargonEntry]
    /// What `@reportissue` says about this system and the settings, with how many plugins and extensions there are.
    public var issueDiagnostics: (Config, _ plugins: Int, _ extensions: Int) -> IssueReport.Diagnostics
    /// Translate as You Type's chip in this field, when the shell shows one (`TranslateMode.Chip`).
    public var translateChip: () -> TranslateMode.Chip?
    /// Autocomplete's suggestions kept, what it learned per app and what it counted (`AutocompleteStore`): the shell
    /// gives one for every field; the default is these services' own, in memory.
    public var autocomplete: AutocompleteStore
    /// What is learned on this device: a field starts in what its app learned, and its switches teach it (Settings v2
    /// §3.1). The shell gives one for every field; the default is these services' own, in memory.
    public var learned: LearnedStore
    /// The time now, in seconds from any fixed point (the system's uptime): what autocomplete's Tab and its metrics go by.
    /// A test sets its own.
    public var uptime: () -> TimeInterval
    /// An app's name as the user knows it, from its id (the Mac: its bundle id; nil: none known), for what is said of it.
    public var appName: (String) -> String?
    /// The notice of the custom commands renamed for the built-in ones, once (`Config.freeBuiltinNames`).
    public var takeRenameNotice: (Composer.ReplyMessages) -> String?

    // MARK: Notes, reminders, messages

    /// `@note`: where the text is saved (`Config.notes`), made for each save; a saved note with an id told (from any
    /// thread: the Mac's menu bar panel lists them).
    public var noteDestination: (NoteSettings) -> any NoteDestination
    public var noteSaved: @Sendable (SavedNoteRef) -> Void
    /// `@reminder`: the reminder in a text, by the clock now; adding a confirmed one.
    public var parseReminder: (String) -> ReminderDraft
    public var addReminder: @Sendable (ReminderDraft) async throws -> Void
    /// `@imessage`: the address book (nil: no access), and sending.
    public var loadContacts: @Sendable () async -> [Contact]?
    /// The address book as last read, at once (nil: not read yet, or no access): the recipients are found in it on the key
    /// that changed the text. One read a while ago is used as it is (the shell reads it again in the background).
    public var cachedContacts: () -> [Contact]?
    public var messageSender: any MessageSender

    // MARK: Suggestions

    /// Plugin completions, Code's rows and the long press of Shift (`SuggestionsServices`, Suggestions/SuggestionsContract.swift).
    public var suggestions: SuggestionsServices

    /// Clipboard history: what the shell keeps (`ClipboardHistoryServices`, Session/ClipboardHistory.swift); none by default.
    public var clipboardHistory: ClipboardHistoryServices

    // MARK: Reporting an issue

    /// `@reportissue` (0.7.8): the event trace every field records into, in memory only (`ReportTraceRecorder`: the shell
    /// gives the process's, `ReportTraceRecorder.shared`; the default is these services' own); the recent problems' lines
    /// (`RecentProblems.lines`; none by default); the screenshot ⏎ puts on the clipboard (`ReportScreenshot`: none by
    /// default), `typed` when the report was started by typing its command.
    public var reportTrace = ReportTraceRecorder()
    public var recentProblems: () -> [String] = { [] }
    public var reportScreenshot: (_ typed: Bool) -> ReportScreenshot = { _ in .none }

    public init(converter: Converter = Converter(), loadSettings: @escaping () -> Config = { .default }) {
        self.converter = converter
        self.loadSettings = loadSettings
        levelOne = { .none }
        engineIsValid = { _ in true }
        keyTranslator = { nil }
        hangulTables = { nil }
        hindiTables = { nil }
        usableLanguages = { $0.filter { $0 != .korean && $0 != .hindi } }
        voiceSupported = { false }
        englishDictionary = { nil }
        learnEnglishWord = { _ in }
        removeCandidate = { _ in }
        englishTypedOnce = EnglishWords.TypedOnce()
        englishWordsHeld = EnglishWords.Held()
        page = { _ in nil }
        pastesInTerminal = { false }
        needsTheUser = { ($0 as? NoteError)?.needsTheUser ?? false }
        errorKind = { _ in nil }
        plugins = { _ in [] }
        scriptStatus = { _ in nil }
        refreshStatuses = { _, _, _ in }
        jargon = { _ in [] }
        issueDiagnostics = { config, plugins, extensions in
            IssueReport.Diagnostics(config: config, macOS: "-", architecture: "-", interfaceLanguage: config.uiLanguage ?? UIText.language,
                                    languagePacks: [], plugins: plugins, extensions: extensions)
        }
        translateChip = { nil }
        autocomplete = AutocompleteStore()
        learned = LearnedStore(file: nil, autocomplete: autocomplete, temperature: TemperatureSupport(file: nil))
        uptime = { ProcessInfo.processInfo.systemUptime }
        appName = { _ in nil }
        noteSaved = { _ in }
        loadCommandUsage = { CommandUsage() }
        saveCommandUsage = { _ in }
        loadQuestionHistory = { QuestionHistory() }
        recordQuestion = { _ in }
        loadOpenHistory = { OpenHistory() }
        recordOpen = { _ in }
        loadRecentHandles = { [] }
        saveRecentHandles = { _ in }
        weekStats = WeekStats()
        secureInputActive = { false }
        pointerUsedWithin = { _ in false }
        buttonUsedWithin = { _ in false }
        (keyPressedWithin, pointerMovedWithin, isVoiceKeyHeld) = ({ _ in false }, { _ in false }, { false })
        recognizeText = Platform.current.text
        searchFiles = { _, _ in [] }
        instantResults = { _, _ in [] }
        searchFileNames = { _, _ in [] }
        runInTerminal = { _, _ in throw SessionServicesError.unsupported }
        continueInAgent = { _, _ in throw SessionServicesError.unsupported }
        continueClaudeSession = { _ in throw SessionServicesError.unsupported }
        agentInstalled = { _, _ in false }
        launchInTerminal = { _ in throw SessionServicesError.unsupported }
        programInstalled = { _ in false }
        startAgent = { _ in throw SessionServicesError.unsupported }
        listAgents = { [] }
        lastAgents = { nil }
        runProgram = { command, input in CommandRunner.run(command, input: input) }
        runPlugin = { _, _, _ in AsyncThrowingStream { $0.finish(throwing: SessionServicesError.unsupported) } }
        loadExtensions = { _, _ in .empty }
        extensionPreferences = { _, _ in [:] }
        startScript = { _, _, _, _ in nil }
        cancelScript = { _ in }
        detachScript = { _ in }
        startScriptInBackground = { _, _, _, say in say(UIText.describe(SessionServicesError.unsupported)) }
        takeRenameNotice = { _ in nil }
        noteDestination = { _ in NoDestination() }
        parseReminder = { ReminderParser().parse($0, now: Platform.current.clock.now) }
        addReminder = { _ in throw SessionServicesError.unsupported }
        loadContacts = { nil }
        cachedContacts = { nil }
        messageSender = NoMessageSender()
        suggestions = SuggestionsServices()
        clipboardHistory = ClipboardHistoryServices()
    }

    /// Where a default can't do what was asked.
    struct NoDestination: NoteDestination {
        var name: String { "-" }
        var leavesDevice: Bool { false }
        func save(_ draft: NoteDraft) async throws -> SavedNoteRef { throw SessionServicesError.unsupported }
        func check() async throws -> String { throw SessionServicesError.unsupported }
    }

    struct NoMessageSender: MessageSender {
        func send(_ text: String, to recipient: Recipient) async throws { throw SessionServicesError.unsupported }
    }
}

/// Level one's engine for a field, as `SessionServices.levelOne` gives it.
public enum LevelOne {
    case engine(PinyinEngine)
    case starting
    case none
}

/// The web page a text field is in (the Mac's: Chrome's, read with Accessibility), as `@agent` and `@reply` take it along.
public struct PageSource {
    /// Asked for ahead of time (`@agent …` being written): the browser makes what is read, ready by ⏎.
    public var wake: () -> Void
    /// What `wake` asked for, given back (the draft given up, the field left).
    public var release: () -> Void
    /// What reads the page, made now (where the pointer is now, say), run off the session's thread (it blocks, up to
    /// seconds); it gives back what `wake` asked for once it has read.
    public var reader: () -> @Sendable () -> PageContext?

    public init(wake: @escaping () -> Void, release: @escaping () -> Void, reader: @escaping () -> @Sendable () -> PageContext?) {
        self.wake = wake
        self.release = release
        self.reader = reader
    }
}

/// What `@open`'s search as you type has found so far: a shell's `searchFiles` that searches in stages (the Mac's: the
/// names Spotlight found, then what the files contain) tells it a stage's rows before the next one starts, and the session
/// lists them meanwhile. Set while `SessionTasks.searchAsTyped` waits for the search; nil otherwise (⏎'s search lists what
/// it found once it is done). Called from any thread.
public enum FileSearchProgress {
    @TaskLocal public static var found: (@Sendable ([SearchResult]) -> Void)?
}

/// What a default service says when it is asked to do something its shell gave it no way to do.
public enum SessionServicesError: Error, Equatable, Sendable {
    case unsupported
}
