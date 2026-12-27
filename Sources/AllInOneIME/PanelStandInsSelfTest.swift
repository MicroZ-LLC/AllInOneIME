import AllInOneIMECore
import AllInOneIMEMac
import AppKit

@MainActor
final class PanelStandIns {
    var now = Date()
    var notesRunning = false
    var listedNotes = NotesListing.notAllowed
    var holdShow = false, holdList = false
    var showError: Error?
    var access = ReminderAccess.allowed
    var answer = ReminderAccess.allowed
    var reminders: [RemindersBridge.Reminder] = []
    var sessions: [AgentSession]? = []
    var replies: [String: String] = [:]
    var returns: [String: AgentTaskReturn] = [:], askedIn: [String: String] = [:]
    var monitorWatching = false
    var autocomplete = false
    var commandTrigger = "@"
    var week: WeekStatsMenuBar.Row?
    let defaults = MemoryKeyValueStore()

    private(set) var noteLists = 0, reminderReads = 0, agentLooks = 0, transcriptReads = 0
    private(set) var shownNotes: [String] = [], completed: [String] = [], openedAgents: [String] = [], openedInTerminal: [String] = []
    private(set) var openedURLs: [URL] = []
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
                if self.access == .notDetermined { self.access = self.answer }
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
            openAgent: { self.openedAgents.append($0.id) },
            defaults: defaults,
            now: { self.now })
        sources.openAgentInTerminal = { self.openedInTerminal.append($0) }
        sources.returns = { self.returns[$0] }
        sources.askedIn = { self.askedIn[$0] }
        sources.autocompleteOn = { self.autocomplete }
        sources.setAutocomplete = { self.autocomplete = $0; return $0 }
        sources.autocompleteSummary = { nil }
        sources.autocompleteAvailable = { true }
        sources.autocompleteDestination = { AutocompleteSwitch.words.destination(.default) }
        sources.autocompleteReason = { nil }
        sources.commandTrigger = { self.commandTrigger }
        sources.weekStats = { self.week }
        return sources
    }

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
        let language = chinese ? "zh" : "en"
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
        let byWeekday = [1: 10, 2: 18, 3: 15, 4: 22, 5: 17, 6: 19, 7: 31]
        let weeks = WeekStats.defaultCalendar()
        let days = WeekStats(now: { [now] in now }, calendar: weeks).snapshot(for: .current).days.filter { !$0.isFuture }
            .map { byWeekday[weeks.component(.weekday, from: $0.date)] ?? 0 }
        week = WeekStatsMenuBar.Row(title: title, percent: "18%", trend: .up, destination: .weekStats,
                                    spoken: title + (chinese ? "，比上周同期多 18%" : ", 18% more than the same days last week"),
                                    count: "132", unit: chinese ? "次指令" : "commands", days: days)
    }
}
