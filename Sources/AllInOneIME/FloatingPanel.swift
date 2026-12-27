import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Carbon
import EventKit
import SwiftUI

enum ReminderAccess: Equatable {
    case allowed, notDetermined, denied

    static var current: ReminderAccess {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess: return .allowed
        case .notDetermined: return .notDetermined
        default: return .denied
        }
    }

    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders")!
}

enum NotesAccess {
    static func allowedWithoutAsking() -> Bool {
        let notes = NSAppleEventDescriptor(bundleIdentifier: "com.apple.Notes")
        return withExtendedLifetime(notes) {
            guard let target = notes.aeDesc else { return false }
            return AEDeterminePermissionToAutomateTarget(target, AEEventClass(typeWildCard), AEEventID(typeWildCard), false)
                == OSStatus(noErr)
        }
    }
}

enum NotesListing: Equatable {
    case notAllowed
    case noFolder
    case folder([NotesBridge.Note])

    init(recent notes: [NotesBridge.Note]?) {
        self = notes.map { .folder($0) } ?? .noFolder
    }
}

struct DashboardSources {
    var notesRunning: @MainActor () -> Bool
    var listNotes: @MainActor (_ limit: Int) async throws -> NotesListing
    var showNote: @MainActor (_ id: String) async throws -> Void
    var openURL: @MainActor (_ url: URL) -> Void
    var fileIsGone: @Sendable (_ url: URL) -> Bool
    var notesFolder: @MainActor () -> URL?
    var reminderAccess: @MainActor () async -> ReminderAccess
    var reminders: @MainActor (_ now: Date) async throws -> [RemindersBridge.Reminder]
    var completeReminder: @MainActor (_ id: String) async throws -> Void
    var openReminders: @MainActor () -> Void
    var openReminderSettings: @MainActor () -> Void
    var listAgents: @MainActor () async throws -> [AgentSession]?
    var lastReplies: @MainActor (_ sessions: [AgentSession], _ known: [String: AgentReplyCache.Read]) async
        -> [String: AgentReplyCache.Read]
    var monitorWatching: @MainActor () -> Bool
    var prompt: @MainActor (_ id: String) -> String?
    var openAgent: @MainActor (_ task: AgentTaskRow) -> Void
    var openAgentInTerminal: @MainActor (_ id: String) -> Void = { AgentMonitor.shared.openInTerminal($0) }
    var returns: @MainActor (_ id: String) -> AgentTaskReturn? = { AgentReturnKeeper.shared.shown[$0] }
    var askedIn: @MainActor (_ id: String) -> String? = { AgentSpots.shared.app(of: $0) }
    var defaults: any KeyValueStore
    var now: @MainActor () -> Date
    var autocompleteOn: @MainActor () -> Bool = { AutocompleteSwitch.shown(LiveConfig.current).on }
    var setAutocomplete: @MainActor (_ on: Bool) -> Bool = { on in
        AutocompleteSwitch.set(on, notify: AllInOneIMEInputController.activeController)
        return AutocompleteSwitch.shown(LiveConfig.current).on
    }
    var autocompleteSummary: @MainActor () -> String? = { AutocompleteSwitch.store.metrics.summary(language: UIText.language) }
    var autocompleteAvailable: @MainActor () -> Bool = { AutocompleteSwitch.shown(LiveConfig.current).available }
    var autocompleteDestination: @MainActor () -> String = { AutocompleteSwitch.words.destination(LiveConfig.current) }
    var autocompleteReason: @MainActor () -> Autocomplete.Reason? = { AutocompleteSwitch.shown(LiveConfig.current).reason }
    var commandTrigger: @MainActor () -> String = { LiveConfig.current.commandPrefix }
    var weekStats: @MainActor () -> WeekStatsMenuBar.Row? = { WeekStatsMenuBar.row(stats: WeekStatsShared.store.stats, language: UIText.language) }
    var openWeekStats: @MainActor () -> Void = { SettingsWindow.shared.show(page: .week, activating: true) }

    @MainActor static var live: DashboardSources {
        DashboardSources(
            notesRunning: { !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Notes").isEmpty },
            listNotes: { limit in
                guard await Task.detached(priority: .utility, operation: { NotesAccess.allowedWithoutAsking() }).value else {
                    return .notAllowed
                }
                return NotesListing(recent: try await NotesBridge.recent(limit: limit))
            },
            showNote: { try await NotesBridge.show(id: $0) },
            openURL: { NSWorkspace.shared.openWithoutWaiting($0) },
            fileIsGone: { FloatingPanel.isGone($0) },
            notesFolder: { LiveConfig.current.notes.folderURL },
            reminderAccess: { await Task.detached(priority: .utility) { ReminderAccess.current }.value },
            reminders: { try await RemindersBridge.incomplete(limit: FloatingPanel.reminderReadLimit, now: $0) },
            completeReminder: { try await RemindersBridge.complete(id: $0) },
            openReminders: { RemindersBridge.openApp() },
            openReminderSettings: { NSWorkspace.shared.openWithoutWaiting(ReminderAccess.settingsURL) },
            listAgents: {
                try await Task.detached(priority: .utility) { () -> [AgentSession]? in
                    guard let claude = ClaudeSessionMac.claudeURL else { return nil }
                    let output = try await AgentMonitor.run(claude.path, ClaudeAgents.listArguments)
                    return await ClaudeAgents.currentSessions(from: output)
                }.value
            },
            lastReplies: { sessions, known in
                await Task.detached(priority: .utility) { AgentReplyCache.readChanged(sessions, known: known) }.value
            },
            monitorWatching: { AgentMonitor.shared.isWatching },
            prompt: { AgentMonitor.shared.prompt(for: $0) },
            openAgent: { AgentMonitor.shared.open($0.id, asksInTerminal: $0.progress.isAnsweredInTerminal) },
            defaults: Platform.current.defaults,
            now: { Date() })
    }
}

@MainActor
final class FloatingPanel: ObservableObject {
    static let shared = OffMainPublishLog.watched(FloatingPanel(sources: .live))

    static let width = FloatingPanelView.width
    static let maxHeight: CGFloat = 600
    static let notesShown = 5
    static let remindersShown = 8
    static let reminderReadLimit = 100
    static let noteListLimit = 200


    enum RemindersState: Equatable {
        case loading
        case notDetermined
        case denied
        case list([RemindersBridge.Reminder])
        case failed(String)
    }

    enum TasksState: Equatable {
        case loading
        case notInstalled
        case list([AgentTaskRow])
        case failed(String)
    }

    let sources: DashboardSources
    var reminderInterval: TimeInterval = 60
    var agentInterval: TimeInterval = 15
    var prepareWindow: (NSPanel) -> Void = { _ in }
    var visibleFrames: @MainActor () -> [CGRect] = { NSScreen.screens.map(\.visibleFrame) }
    var checksOcclusion = true

    @Published private(set) var droppedDown = false

    var isShowing: Bool { droppedDown }
    @Published private(set) var notes: [SavedNotes.Note] = []
    @Published private(set) var reminders: RemindersState = .loading
    @Published private(set) var completing: Set<String> = []
    @Published private(set) var tasks: TasksState = .loading
    @Published private(set) var scriptRuns: [ScriptTasks.Run] = []
    @Published var taskQuery = ""
    @Published private(set) var swipedRow: PanelRow?
    @Published private(set) var swipeOffset: CGFloat = 0
    @Published private(set) var message: String?
    @Published private(set) var now: Date
    @Published private(set) var language = UIText.language
    @Published private(set) var commandTrigger = "@"
    @Published private(set) var weekStats: WeekStatsMenuBar.Row?
    @Published private(set) var autocomplete = false
    @Published private(set) var autocompleteSummary: String?
    @Published private(set) var autocompleteAvailable = false
    @Published private(set) var autocompleteDestination = ""
    @Published private(set) var autocompleteReason: Autocomplete.Reason?
    @Published var listHeight: CGFloat = 0 {
        didSet { if listHeight != oldValue { resize() } }
    }
    var pendingHeight: CGFloat?
    @Published private(set) var heightCap = FloatingPanel.maxHeight

    private(set) var window: DashboardWindow?
    private var observers: [NSObjectProtocol] = []
    private var screenEvents: ScreenEvents?
    private var noteRecorder: NSObjectProtocol?
    private var reminderTimer: Timer?
    private var agentTimer: Timer?
    private var changeTimer: Timer?
    private var messageTimer: Timer?
    private var generation = 0
    private var readingReminders = false, readRemindersAgain = false
    private var askingAgents = false, readingReplies = false, readRepliesAgain = false, askingNotes = false
    private var sessions: [AgentSession]?
    private var replies = AgentReplyCache()
    private var unseen = false
    private var scrollMonitor: Any?
    private var hoveredRow: PanelRow?
    private var tracking: Swipe?
    private var swallowingMomentum = false

    init(sources: DashboardSources) {
        self.sources = sources
        now = sources.now()
    }

    func recordSavedNotes() {
        guard noteRecorder == nil else { return }
        let center = NotificationCenter.default
        noteRecorder = center.addObserver(forName: .allInOneIMENoteSaved, object: nil, queue: .main) { [weak self] note in
            MainActor.assumeIsolated { self?.noteSaved(note.userInfo) }
        }
    }

    func stopRecordingSavedNotes() {
        noteRecorder.map(NotificationCenter.default.removeObserver)
        noteRecorder = nil
    }

    var isIdle: Bool {
        observers.isEmpty && screenEvents == nil && reminderTimer == nil && agentTimer == nil && changeTimer == nil && messageTimer == nil
            && window == nil && outsideClicks.isEmpty && scrollMonitor == nil
    }

    private var outsideClicks: [Any] = []

    func toggleDropDown(below anchor: CGRect) {
        if droppedDown { closeDropDown() } else { show(below: anchor) }
    }

    func show(below anchor: CGRect) {
        guard !droppedDown else { return }
        droppedDown = true
        generation += 1
        open(below: anchor)
        let close: (NSEvent) -> Void = { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, self.droppedDown, event.window !== self.window, !MenuBarIcon.shared.owns(event) else { return }
                self.closeDropDown()
            }
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: close) {
            outsideClicks.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { close($0); return $0 }) {
            outsideClicks.append(local)
        }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            MainActor.assumeIsolated { self?.swallows(event) == true } ? nil : event
        }
        log.notice("panel dropped down from the menu bar")
    }

    func closeDropDown() {
        guard droppedDown else { return }
        outsideClicks.forEach(NSEvent.removeMonitor)
        outsideClicks = []
        scrollMonitor.map(NSEvent.removeMonitor)
        scrollMonitor = nil
        droppedDown = false
        generation += 1
        shut()
    }

    private func open(below anchor: CGRect) {
        language = UIText.language
        commandTrigger = sources.commandTrigger()
        weekStats = sources.weekStats()
        now = sources.now()
        setAutocomplete(nil)
        notes = SavedNotesStore.load(sources.defaults).newest(Self.notesShown)
        dropMissingFiles()
        scriptRuns = ScriptTasks.shared.background
        (reminders, tasks, completing, message, sessions, replies) = (.loading, .loading, [], nil, nil, AgentReplyCache())
        (swipedRow, swipeOffset, hoveredRow, tracking, swallowingMomentum) = (nil, 0, nil, nil, false)
        unseen = false
        let screens = visibleFrames()
        heightCap = Self.screen(below: anchor, in: screens).map { Self.maxPanelHeight(screenVisibleHeight: $0.height) } ?? Self.maxHeight
        let window = makeWindow()
        placeMeasured(window, below: anchor, visible: screens)
        CandidatePanel.unhideAppIfHidden()
        window.orderFrontRegardless()
        observe(window)
        reminderTimer = repeating(reminderInterval) { $0.tick() }
        scheduleAgents()
        refreshReminders()
        lookAtTasks(force: true)
        refreshNoteTitles()
    }

    private func shut() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        screenEvents = nil
        for timer in [reminderTimer, agentTimer, changeTimer, messageTimer] { timer?.invalidate() }
        (reminderTimer, agentTimer, changeTimer, messageTimer) = (nil, nil, nil, nil)
        window?.orderOut(nil)
        window = nil
        (readingReminders, readRemindersAgain, askingAgents, askingNotes) = (false, false, false, false)
        (readingReplies, readRepliesAgain) = (false, false)
    }

    private func observe(_ window: NSWindow) {
        let center = NotificationCenter.default
        func on(_ name: Notification.Name, _ object: AnyObject? = nil, _ handle: @escaping (FloatingPanel, Notification) -> Void) {
            observers.append(center.addObserver(forName: name, object: object, queue: .main) { [weak self] note in
                MainActor.assumeIsolated {
                    guard let self, self.isShowing else { return }
                    handle(self, note)
                }
            })
        }
        on(.allInOneIMEReminderAdded) { panel, _ in panel.refreshReminders() }
        on(.EKEventStoreChanged) { panel, _ in panel.remindersChanged() }
        on(.allInOneIMEAgentsPolled) { panel, note in
            if let sessions = note.userInfo?["sessions"] as? [AgentSession] { panel.show(sessions) }
        }
        on(.allInOneIMEAgentStarted) { panel, _ in panel.lookAtTasks(force: true) }
        for changed in [Notification.Name.allInOneIMEAgentReturnsChanged, .allInOneIMEAgentSpotsChanged] {
            on(changed) { panel, _ in panel.listTasksAgain() }
        }
        on(.allInOneIMEScriptRunsChanged) { panel, _ in panel.scriptRuns = ScriptTasks.shared.background }
        on(NSApplication.didChangeScreenParametersNotification) { panel, _ in panel.closeDropDown() }
        on(.allInOneIMEInterfaceLanguageChanged) { panel, _ in panel.language = UIText.language }
        screenEvents = ScreenEvents { [weak self] in
            guard let self, self.isShowing, let window = self.window else { return }
            CandidatePanel.unhideAppIfHidden()
            window.orderFrontRegardless()
        }
        on(NSWindow.didChangeOcclusionStateNotification, window) { panel, _ in
            guard panel.isOnScreen else {
                panel.unseen = true
                return
            }
            guard panel.unseen else { return }
            panel.unseen = false
            panel.tick()
            if panel.tasksUnfinished { panel.lookAtTasks(force: false) }
        }
    }

    private func repeating(_ interval: TimeInterval, _ work: @escaping (FloatingPanel) -> Void) -> Timer {
        let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { if let self { work(self) } }
        }
        timer.tolerance = interval / 10
        return timer
    }

    private func tick() {
        guard isOnScreen else { return }
        now = sources.now()
        refreshReminders()
        refreshNoteTitles()
    }

    private func scheduleAgents() {
        agentTimer = repeating(agentInterval) { panel in
            if panel.isOnScreen, panel.tasksUnfinished { panel.lookAtTasks(force: false) }
        }
    }

    private var tasksUnfinished: Bool {
        sessions.map { newest($0).contains { $0.progress != .done } } ?? false
    }

    func refresh() {
        now = sources.now()
        commandTrigger = sources.commandTrigger()
        weekStats = sources.weekStats()
        notes = SavedNotesStore.load(sources.defaults).newest(Self.notesShown)
        refreshReminders()
        lookAtTasks(force: true)
        refreshNoteTitles()
        dropMissingFiles()
    }

    private func noteSaved(_ info: [AnyHashable: Any]?) {
        guard let id = info?["id"] as? String, !id.isEmpty else { return }
        var saved = SavedNotesStore.load(sources.defaults)
        saved.add(id: id, title: info?["title"] as? String ?? "", at: sources.now())
        SavedNotesStore.save(saved, to: sources.defaults)
        log.notice("menu bar panel: a note was saved (\(saved.notes.count) kept)")
        guard isShowing else { return }
        now = sources.now()
        notes = saved.newest(Self.notesShown)
    }

    private func refreshNoteTitles() {
        guard isShowing, !askingNotes, SavedNotesStore.load(sources.defaults).notes.contains(where: { SavedNotes.isInNotes($0.id) }),
              sources.notesRunning() else { return }
        askingNotes = true
        let generation = self.generation
        Task { [weak self] in
            let listing: NotesListing
            do {
                listing = try await self?.sources.listNotes(Self.noteListLimit) ?? .notAllowed
            } catch {
                listing = .notAllowed
                log.error("menu bar panel: Notes didn't list the notes: \(String(describing: error), privacy: .public)")
            }
            guard let self, generation == self.generation else { return }
            self.askingNotes = false
            let listed: [NotesBridge.Note]?
            switch listing {
            case .notAllowed: return
            case .noFolder: listed = nil
            case let .folder(notes): listed = notes
            }
            var saved = SavedNotesStore.load(self.sources.defaults)
            if saved.reconcile(with: listed?.map { ($0.id, $0.title, $0.modified) }, limit: Self.noteListLimit) {
                SavedNotesStore.save(saved, to: self.sources.defaults)
                log.notice("menu bar panel: \(saved.notes.count) notes after asking Notes")
            }
            self.notes = saved.newest(Self.notesShown)
        }
    }

    private func dropMissingFiles() {
        let files = SavedNotesStore.load(sources.defaults).files
        guard !files.isEmpty else { return }
        let (gone, generation) = (sources.fileIsGone, self.generation)
        Task { [weak self] in
            let there = await Task.detached(priority: .utility) { Set(files.filter { !gone($0) }) }.value
            guard let self, generation == self.generation else { return }
            var saved = SavedNotesStore.load(self.sources.defaults)
            guard saved.dropMissingFiles(exists: { !files.contains($0) || there.contains($0) }) else { return }
            SavedNotesStore.save(saved, to: self.sources.defaults)
            log.notice("menu bar panel: \(saved.notes.count) notes after looking at the files")
            self.notes = saved.newest(Self.notesShown)
        }
    }

    func setAutocomplete(_ on: Bool?) {
        if let on { _ = sources.setAutocomplete(on) }
        (autocomplete, autocompleteAvailable, autocompleteReason) = (sources.autocompleteOn(), sources.autocompleteAvailable(), sources.autocompleteReason())
        (autocompleteSummary, autocompleteDestination) = (sources.autocompleteSummary(), sources.autocompleteDestination())
    }

    func open(_ note: SavedNotes.Note) {
        if !SavedNotes.isInNotes(note.id) { return openElsewhere(note.id) }
        let generation = self.generation
        Task { [weak self] in
            guard let self else { return }
            var failure: String?
            do {
                try await self.sources.showNote(note.id)
            } catch let error as NotesBridge.NotesError where error == .notPermitted {
                failure = UIText.describe(error)
            } catch {
                log.error("menu bar panel: could not show a note: \(String(describing: error), privacy: .public)")
                failure = tr("打不开这条笔记", "Couldn't open this note")
            }
            guard generation == self.generation else { return }
            if let failure { self.say(failure) }
            self.refreshNoteTitles()
        }
    }

    private func openElsewhere(_ id: String) {
        let (gone, folder, generation) = (sources.fileIsGone, sources.notesFolder(), self.generation)
        Task { [weak self] in
            let (url, isGone) = await Task.detached(priority: .userInitiated) { () -> (URL?, Bool) in
                if let file = URL(string: id), file.isFileURL, gone(file) { return (nil, true) }
                return (NoteDestinations.openURL(forSaved: id, folder: folder), false)
            }.value
            guard let self else { return }
            if let url { return self.sources.openURL(url) }
            if isGone { self.dismiss(.note(id)) }
            if generation == self.generation { self.say(tr("打不开这条笔记", "Couldn't open this note")) }
        }
    }

    nonisolated static func isGone(_ file: URL) -> Bool {
        var isDirectory: ObjCBool = false
        let fm = FileManager.default
        guard fm.fileExists(atPath: file.deletingLastPathComponent().path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return false
        }
        return !fm.fileExists(atPath: file.path)
    }

    private func remindersChanged() {
        changeTimer?.invalidate()
        changeTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.changeTimer = nil
                self?.refreshReminders()
            }
        }
    }

    private func refreshReminders() {
        guard !readingReminders else {
            readRemindersAgain = true
            return
        }
        readingReminders = true
        let generation = self.generation
        Task { [weak self] in
            guard let self else { return }
            let state: RemindersState
            switch await self.sources.reminderAccess() {
            case .notDetermined: state = .notDetermined
            case .denied: state = .denied
            case .allowed:
                do {
                    let dismissed = self.dismissed(Self.dismissedRemindersKey)
                    state = .list(try await self.sources.reminders(self.sources.now()).filter { !dismissed.contains($0.id) })
                } catch RemindersBridge.RemindersError.notPermitted {
                    state = .denied
                } catch {
                    log.error("menu bar panel: could not read the reminders: \(String(describing: error), privacy: .public)")
                    state = .failed(UIText.describe(error))
                }
            }
            guard generation == self.generation else { return }
            self.readingReminders = false
            self.reminders = state
            if case let .list(items) = state { self.completing.formIntersection(items.map(\.id)) }
            if self.readRemindersAgain {
                self.readRemindersAgain = false
                self.refreshReminders()
            }
        }
    }

    func requestReminderAccess() {
        let generation = self.generation
        Task { [weak self] in
            guard let self else { return }
            do {
                _ = try await self.sources.reminders(self.sources.now())
            } catch {
                log.notice("menu bar panel: reminders not allowed: \(String(describing: error), privacy: .public)")
            }
            if generation == self.generation { self.refreshReminders() }
        }
    }

    func complete(_ reminder: RemindersBridge.Reminder) {
        guard !completing.contains(reminder.id) else { return }
        completing.insert(reminder.id)
        let generation = self.generation
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.sources.completeReminder(reminder.id)
                log.notice("menu bar panel: a reminder was completed")
            } catch {
                log.error("menu bar panel: could not complete a reminder: \(String(describing: error), privacy: .public)")
                self.completing.remove(reminder.id)
                self.say(UIText.describe(error))
            }
            if generation == self.generation { self.refreshReminders() }
        }
    }

    private func lookAtTasks(force: Bool) {
        if !force, sources.monitorWatching(), let sessions {
            readReplies(of: newest(sessions))
            return
        }
        guard !askingAgents else { return }
        askingAgents = true
        let generation = self.generation
        Task { [weak self] in
            guard let self else { return }
            let result: Result<[AgentSession]?, Error>
            do { result = .success(try await self.sources.listAgents()) } catch { result = .failure(error) }
            guard generation == self.generation else { return }
            self.askingAgents = false
            switch result {
            case .success(nil):
                self.sessions = nil
                self.tasks = .notInstalled
            case let .success(sessions?):
                self.show(sessions)
            case let .failure(error):
                log.error("menu bar panel: could not list the background tasks")
                if case .list = self.tasks {} else { self.tasks = .failed(UIText.describe(error)) }
            }
        }
    }

    private func show(_ sessions: [AgentSession]) {
        self.sessions = sessions
        let newest = newest(sessions)
        replies.keep(only: newest)
        tasks = .list(taskRows(newest))
        readReplies(of: newest)
    }

    private func readReplies(of newest: [AgentSession]) {
        guard !newest.isEmpty else { return }
        guard !readingReplies else {
            readRepliesAgain = true
            return
        }
        readingReplies = true
        let (generation, known) = (self.generation, replies.known)
        Task { [weak self] in
            guard let self else { return }
            let read = await self.sources.lastReplies(newest, known)
            guard generation == self.generation else { return }
            self.readingReplies = false
            self.replies.store(read)
            if let newest = self.sessions.map({ self.newest($0) }) {
                self.replies.keep(only: newest)
                if !read.isEmpty { self.listTasksAgain() }
                if self.readRepliesAgain {
                    self.readRepliesAgain = false
                    self.readReplies(of: newest)
                }
            }
        }
    }

    private func newest(_ sessions: [AgentSession]) -> [AgentSession] { AgentTaskList.newest(sessions, returns: sources.returns) }

    private func listTasksAgain() { if let sessions { tasks = .list(taskRows(newest(sessions))) } }

    private func taskRows(_ newest: [AgentSession]) -> [AgentTaskRow] {
        let dismissed = dismissed(Self.dismissedTasksKey)
        return AgentTaskList.rows(newest, replies: replies.replies, prompt: sources.prompt, returns: sources.returns, askedIn: sources.askedIn)
            .filter { !dismissed.contains($0.id) }
    }

    static let dismissedRemindersKey = "dismissedReminders"
    static let dismissedTasksKey = "dismissedTasks"

    private func dismissed(_ key: String) -> DismissedRows {
        sources.defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(DismissedRows.self, from: $0) } ?? DismissedRows()
    }

    func dismiss(_ row: PanelRow) {
        withAnimation(.easeOut(duration: 0.2)) {
            (swipedRow, swipeOffset) = (nil, 0)
            switch row {
            case let .note(id):
                var saved = SavedNotesStore.load(sources.defaults)
                saved.remove(id: id)
                SavedNotesStore.save(saved, to: sources.defaults)
                notes = saved.newest(Self.notesShown)
            case let .reminder(id):
                remember(id, under: Self.dismissedRemindersKey)
                if case let .list(items) = reminders { reminders = .list(items.filter { $0.id != id }) }
            case let .task(id):
                remember(id, under: Self.dismissedTasksKey)
                if case let .list(rows) = tasks { tasks = .list(rows.filter { $0.id != id }) }
            case let .scriptRun(id):
                ScriptTasks.shared.remove(id)
                scriptRuns = ScriptTasks.shared.background
            }
        }
        log.notice("menu bar panel: a row was removed")
    }

    private func remember(_ id: String, under key: String) {
        var rows = dismissed(key)
        rows.dismiss(id)
        if let data = try? JSONEncoder().encode(rows) { sources.defaults.set(data, forKey: key) }
    }

    func hover(_ row: PanelRow, _ inside: Bool) {
        if inside { hoveredRow = row } else if hoveredRow == row { hoveredRow = nil }
    }

    func showSwiped(_ row: PanelRow) { (swipedRow, swipeOffset) = (row, -RowSwipe.buttonWidth) }

    func closeSwipe() {
        guard swipedRow != nil else { return }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { (swipedRow, swipeOffset) = (nil, 0) }
    }

    private struct Swipe {
        let row: PanelRow
        let start: CGFloat
        var dx: CGFloat = 0, dy: CGFloat = 0
        var sideways: Bool?
        var velocity: CGFloat = 0
        var time: TimeInterval
    }

    private func swallows(_ event: NSEvent) -> Bool {
        guard event.window === window else { return false }
        if !event.momentumPhase.isEmpty {
            let swallow = swallowingMomentum
            if event.momentumPhase.contains(.ended) || event.momentumPhase.contains(.cancelled) { swallowingMomentum = false }
            return swallow
        }
        guard event.hasPreciseScrollingDeltas, !event.phase.isEmpty else { return false }
        if event.phase.contains(.began) {
            swallowingMomentum = false
            tracking = hoveredRow.map { Swipe(row: $0, start: swipedRow == $0 ? swipeOffset : 0, time: event.timestamp) }
        }
        guard var swipe = tracking else { return false }
        let dx = event.isDirectionInvertedFromDevice ? event.scrollingDeltaX : -event.scrollingDeltaX
        swipe.dx += dx
        swipe.dy += abs(event.scrollingDeltaY)
        if swipe.sideways == nil, abs(swipe.dx) + swipe.dy > 6 {
            swipe.sideways = abs(swipe.dx) > swipe.dy
            if swipe.sideways == false { closeSwipe() }
        }
        guard swipe.sideways == true else {
            tracking = swipe.sideways == false ? nil : swipe
            return false
        }
        if dx != 0, event.timestamp > swipe.time { swipe.velocity = dx / (event.timestamp - swipe.time) }
        swipe.time = event.timestamp
        let offset = swipe.start + swipe.dx
        if event.phase.contains(.ended) || event.phase.contains(.cancelled) {
            tracking = nil
            swallowingMomentum = true
            switch RowSwipe.rest(offset: offset, velocity: swipe.velocity) {
            case .closed: closeSwipe()
            case .open:
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    (swipedRow, swipeOffset) = (swipe.row, -RowSwipe.buttonWidth)
                }
            case .dismissed: dismiss(swipe.row)
            }
        } else {
            tracking = swipe
            (swipedRow, swipeOffset) = (swipe.row, RowSwipe.clamp(offset))
        }
        return true
    }

    private func say(_ text: String) {
        guard isShowing else { return }
        message = text
        messageTimer?.invalidate()
        messageTimer = Timer.scheduledTimer(withTimeInterval: 6, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.message = nil
                self?.messageTimer = nil
            }
        }
    }
}

extension FloatingPanel {
    private func makeWindow() -> DashboardWindow {
        let window = DashboardWindow()
        let host = DashboardHostingView(rootView: FloatingPanelView(panel: self))
        host.sizingOptions = []
        window.contentView = host
        prepareWindow(window)
        self.window = window
        return window
    }

    private func resize() {
        guard let window else { return }
        let frame = CGRect(x: window.frame.minX, y: window.frame.maxY - height, width: Self.width, height: height)
        let placed = PanelPlacement.onScreen(frame, visible: visibleFrames())
        guard placed != window.frame else { return }
        window.setFrame(placed, display: true)
        window.invalidateShadow()
    }

    private var isOnScreen: Bool {
        guard let window, window.isVisible else { return false }
        return !checksOcclusion || window.occlusionState.contains(.visible)
    }
}

final class DashboardWindow: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: FloatingPanel.width, height: FloatingPanel.maxHeight),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        title = "AllInOneIME"
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        isMovableByWindowBackground = false
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class DashboardHostingView: NSHostingView<FloatingPanelView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

enum PanelRow: Hashable {
    case note(String), reminder(String), task(String), scriptRun(Int)
}
