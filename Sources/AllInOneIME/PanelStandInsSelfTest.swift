import AllInOneIMECore
import AllInOneIMEMac
import AppKit

/// Stand-ins for everything the menu bar panel reads and opens, for the self-test and `--showcase`: sample data, and a
/// record of what it asked for. Nothing reaches Notes, EventKit or Claude Code; the setting, the frame and the saved
/// notes stay in memory; this week's stats and the Mac's readings are fixed.
@MainActor
final class PanelStandIns {
    var now = Date()
    var notesRunning = false
    /// What Notes would say of the folder.
    var listedNotes = NotesListing.notAllowed
    /// Opening a note, listing the folder: they wait while these are set (the panel is turned off
    /// meanwhile); opening fails with `showError`.
    var holdShow = false, holdList = false
    var showError: Error?
    var access = ReminderAccess.allowed
    /// The user's answer when the panel's button has macOS ask.
    var answer = ReminderAccess.allowed
    var reminders: [RemindersBridge.Reminder] = []
    /// What `claude agents` lists (nil: Claude Code isn't installed).
    var sessions: [AgentSession]? = []
    /// The transcripts' last replies (session id → reply): one changed is a transcript changed.
    var replies: [String: String] = [:]
    var monitorWatching = false
    /// Autocomplete's switch, as the panel turns it (nothing is written).
    var autocomplete = false
    /// The command trigger the settings would have.
    var commandTrigger = "@"
    /// This week's stats as the panel's card shows them (nil: no command counted yet), never the user's.
    var week: WeekStatsMenuBar.Row?
    /// The Mac's readings: fixed, never this Mac's.
    var sampler = FakeSampler.design()
    let defaults = MemoryKeyValueStore()

    /// `transcriptReads`: the transcripts read (not those the panel already read as they are).
    private(set) var noteLists = 0, reminderReads = 0, agentLooks = 0, transcriptReads = 0
    private(set) var shownNotes: [String] = [], completed: [String] = [], openedAgents: [String] = []
    /// The files and Notion pages the panel would have opened (nothing is).
    private(set) var openedURLs: [URL] = []
    /// The folder notes are saved to, as the config would say it: only files in it are opened.
    var notesFolder: URL?
    private(set) var openedReminders = 0, openedSettings = 0

    var sources: DashboardSources {
        var sources = DashboardSources(
            notesRunning: { self.notesRunning },
            listNotes: { _ in
                self.noteLists += 1
                while self.holdList { try await Task.sleep(nanoseconds: 10_000_000) }
                return self.listedNotes
            },
            showNote: { id in
                while self.holdShow { try await Task.sleep(nanoseconds: 10_000_000) }
                if let error = self.showError { throw error }
                self.shownNotes.append(id)
            },
            openURL: { self.openedURLs.append($0) },
            fileIsGone: { FloatingPanel.isGone($0) },
            notesFolder: { self.notesFolder },
            reminderAccess: { self.access },
            reminders: { _ in
                self.reminderReads += 1
                if self.access == .notDetermined { self.access = self.answer }  // macOS asked
                guard self.access == .allowed else { throw RemindersBridge.RemindersError.notPermitted }
                return self.reminders
            },
            completeReminder: { id in
                self.completed.append(id)
                self.reminders.removeAll { $0.id == id }
            },
            openReminders: { self.openedReminders += 1 },
            openReminderSettings: { self.openedSettings += 1 },
            listAgents: {
                self.agentLooks += 1
                return self.sessions
            },
            lastReplies: { sessions, known in
                var read: [String: AgentReplyCache.Read] = [:]
                for session in sessions {
                    let id = session.sessionId
                    guard let reply = self.replies[id], known[id]?.reply != reply else { continue }
                    self.transcriptReads += 1
                    read[id] = AgentReplyCache.Read(file: URL(fileURLWithPath: "/stand-in/\(id).jsonl"),
                                                    size: UInt64(reply.utf8.count), modified: self.now, reply: reply)
                }
                return read
            },
            monitorWatching: { self.monitorWatching },
            prompt: { _ in nil },
            openAgent: { self.openedAgents.append($0) },
            defaults: defaults,
            now: { self.now })
        sources.autocompleteOn = { self.autocomplete }
        sources.setAutocomplete = { self.autocomplete = $0; return $0 }
        sources.autocompleteSummary = { nil }
        sources.autocompleteModel = { tr("本机 Apple Intelligence", "Apple Intelligence on this Mac") }
        sources.autocompleteAvailable = { true }
        sources.autocompleteDestination = { nil }
        sources.commandTrigger = { self.commandTrigger }
        sources.weekStats = { self.week }
        sources.sampler = sampler
        return sources
    }

    /// Neutral sample data (README images are public), as of a fixed time so the images stay the same:
    /// two notes, a reminder that is overdue and one tomorrow, a task in progress and one done, 132 commands this week.
    func sample(chinese: Bool) {
        let calendar = ReminderParser.localCalendar
        now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 17, hour: 9, minute: 41)) ?? now
        reminders = [
            RemindersBridge.Reminder(id: "rent", title: chinese ? "交房租" : "Pay the rent",
                                     due: DateComponents(year: 2026, month: 10, day: 15), hasTime: false, overdue: true),
            RemindersBridge.Reminder(id: "call", title: chinese ? "给张三打电话" : "Call Alex",
                                     due: DateComponents(year: 2026, month: 10, day: 18, hour: 15, minute: 0), hasTime: true,
                                     overdue: false),
        ]
        let ms = now.timeIntervalSince1970 * 1000
        let language = chinese ? "zh" : "en"  // other sessions for the other language (their replies are read anew)
        sessions = [
            AgentSession(id: "a1b2c3d4", sessionId: "a1b2c3d4-\(language)", name: chinese ? "重构登录模块" : "Refactor the login module",
                         state: "working", startedAt: ms - 25 * 60_000),
            AgentSession(id: "e5f6a7b8", sessionId: "e5f6a7b8-\(language)", name: chinese ? "写单元测试" : "Write unit tests",
                         state: "done", startedAt: ms - 2 * 3_600_000),
        ]
        replies = ["a1b2c3d4-\(language)": chinese ? "正在拆分 LoginService，已改完 3 个文件" : "Splitting LoginService: 3 files done so far",
                   "e5f6a7b8-\(language)": chinese ? "写好了 12 个单元测试，全部通过" : "Added 12 unit tests; all of them pass"]
        var notes = SavedNotes()
        notes.add(id: "x-coredata://sample/p2", title: chinese ? "买牛奶和鸡蛋" : "Buy milk and eggs", at: now - 3 * 3600)
        notes.add(id: "x-coredata://sample/p1", title: chinese ? "周会要点" : "Weekly meeting notes", at: now - 10 * 60)
        SavedNotesStore.save(notes, to: defaults)
        let title = chinese ? "本周 132 次指令" : "132 commands this week"
        // Each day's commands so far this week, the week as the system cuts it (the strip under the clock's): by weekday,
        // Sunday (1) to Saturday (7).
        let byWeekday = [1: 10, 2: 18, 3: 15, 4: 22, 5: 17, 6: 19, 7: 31]
        let days = WeekStrip.days(now: now, calendar: .current).filter { $0 <= now }
            .map { byWeekday[Calendar.current.component(.weekday, from: $0)] ?? 0 }
        week = WeekStatsMenuBar.Row(title: title, percent: "18%", trend: .up, destination: .weekStats,
                                    spoken: title + (chinese ? "，比上周同期多 18%" : ", 18% more than the same days last week"),
                                    count: "132", unit: chinese ? "次指令" : "commands", days: days)
    }
}

/// Fixed readings of the Mac, for the self-test and `--showcase`: the CPU busy as `cpuValues` say, one a sample in turn
/// (round and round), the memory used likewise, and `batteryReading` (nil: none, as on a Mac mini).
final class FakeSampler: SystemSampling {
    let cpuValues: [Double]
    let memoryValues: [Double]
    let batteryReading: BatteryReading?
    private var cpuIndex = 0, memoryIndex = 0
    private var ticks: (busy: UInt64, total: UInt64) = (0, 0)
    private static let installed: UInt64 = 16 << 30

    init(cpu: [Double], memory: [Double], battery: BatteryReading?) {
        (cpuValues, memoryValues, batteryReading) = (cpu, memory, battery)
    }

    /// The design's readings: a calm CPU about a quarter busy, two thirds of the memory used, the battery 82% full.
    static func design(battery: Bool = true) -> FakeSampler {
        FakeSampler(cpu: [0.18, 0.26, 0.21, 0.34, 0.29, 0.17, 0.22, 0.31, 0.19, 0.25, 0.2, 0.23],
                    memory: [0.61, 0.62, 0.62, 0.64, 0.66, 0.65, 0.65, 0.67, 0.68, 0.67, 0.68, 0.68],
                    battery: battery ? BatteryReading(fraction: 0.82, charging: false) : nil)
    }

    func cpuTicks() -> (busy: UInt64, total: UInt64)? {
        guard !cpuValues.isEmpty else { return nil }
        // The first sample has nothing before it: the next one's value is the first of `cpuValues`.
        if ticks.total > 0 {
            ticks.busy += UInt64((cpuValues[cpuIndex % cpuValues.count] * 1000).rounded())
            cpuIndex += 1
        }
        ticks.total += 1000
        return ticks
    }

    func memory() -> (used: UInt64, total: UInt64)? {
        guard !memoryValues.isEmpty else { return nil }
        defer { memoryIndex += 1 }
        return (UInt64(memoryValues[memoryIndex % memoryValues.count] * Double(Self.installed)), Self.installed)
    }

    func battery() -> BatteryReading? { batteryReading }
}
