import AllInOneIMECore
import AppKit
import SwiftUI

// The panel's cards that list things (`FloatingPanelView`): the reminders, the notes, the Claude tasks and the background
// commands, each row clicked to open, swiped or right-clicked away, and each card's loading, permission, failed and
// empty states.

/// The reminders as a to-do card: how many at the top right, a round check circle on each.
struct RemindersWidget: View {
    @ObservedObject var panel: FloatingPanel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        WidgetCard(title: tr("提醒事项", "Reminders"), icon: CommandIcons.icon(for: .reminder)) {
            if case let .list(items) = panel.reminders, !items.isEmpty {
                Text(verbatim: items.count >= FloatingPanel.reminderReadLimit ? "\(items.count)+" : "\(items.count)")
                    .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                    .accessibilityHidden(true)  // the header's counts say it
            }
        } content: {
            VStack(alignment: .leading, spacing: 7) { rows }
        }
    }

    @ViewBuilder
    private var rows: some View {
        switch panel.reminders {
        case .loading:
            WidgetLine(text: tr("正在读取…", "Loading…"))
        case .notDetermined:
            WidgetLine(text: tr("要列出提醒事项，需要你允许 AllInOneIME 读取。", "To list your reminders, AllInOneIME needs your permission."))
            Button(tr("允许读取提醒事项", "Allow Access to Reminders")) { panel.requestReminderAccess() }
                .buttonStyle(.link).font(.system(size: 12))
        case .denied:
            WidgetLine(text: tr("没有读取提醒事项的权限", "No access to Reminders"))
            Button(tr("打开系统设置", "Open System Settings")) { panel.openReminderSettings() }
                .buttonStyle(.link).font(.system(size: 12))
        case let .failed(text):
            Text(text).font(.system(size: 11)).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
        case let .list(items) where items.isEmpty:
            WidgetLine(text: FloatingPanel.emptyLine(.reminders, trigger: panel.commandTrigger))
        case let .list(items):
            ForEach(items.prefix(FloatingPanel.remindersShown), id: \.id) { reminder in row(reminder) }
            if items.count > FloatingPanel.remindersShown {
                let more = items.count - FloatingPanel.remindersShown
                Button { panel.openReminders() } label: {
                    Text(items.count >= FloatingPanel.reminderReadLimit ? tr("还有更多…", "More…") : tr("还有 \(more) 个…", "\(more) more…"))
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityHint(tr("打开提醒事项", "Opens Reminders"))
            }
        }
    }

    private func row(_ reminder: RemindersBridge.Reminder) -> some View {
        let done = panel.completing.contains(reminder.id)
        let due = panel.due(reminder)
        return HStack(alignment: .top, spacing: 8) {
            Button { panel.click { panel.complete(reminder) } } label: { CheckCircle(done: done) }
                .buttonStyle(.plain)
                .accessibilityLabel(FloatingPanel.completeLabel(reminder.title))
                .accessibilityAddTraits(.isToggle)
                .accessibilityValue(done ? tr("已完成", "completed") : "")
            Button { panel.click { panel.openReminders() } } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(reminder.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                        .foregroundStyle(done ? Color.secondary : Color.primary)
                    if let due {
                        Text(due).font(.system(size: 11)).lineLimit(1)
                            .foregroundStyle(reminder.overdue ? Color.red : Color.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(reminder.title + (due.map { tr("，", ", ", key: "panel.clauseSeparator") + $0 } ?? ""))
            .accessibilityHint(tr("打开提醒事项", "Opens Reminders"))
        }
        .rowHover()
        .swipeable(.reminder(reminder.id), in: panel, scheme: scheme)
    }
}

/// A to-do's round check circle; filled with a check while it's being ticked off.
struct CheckCircle: View {
    let done: Bool

    var body: some View {
        ZStack {
            if done {
                Circle().fill(Color.accentColor)
                Image(systemName: "checkmark").font(.system(size: 8, weight: .heavy)).foregroundStyle(.white)
            } else {
                Circle().strokeBorder(Color.primary.opacity(0.4), lineWidth: 1.5)
            }
        }
        .frame(width: 17, height: 17)
        .padding(.top, 1)
        .contentShape(Rectangle())
    }
}

/// The notes on a yellow sticky note inside the card, a title on up to two lines: dark ink on the paper in light and
/// dark mode alike.
struct NotesWidget: View {
    @ObservedObject var panel: FloatingPanel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        WidgetCard(title: tr("笔记", "Notes", key: "panel.notes"), icon: CommandIcons.icon(for: .note)) {
            VStack(alignment: .leading, spacing: 6) {
                if panel.notes.isEmpty {
                    WidgetLine(text: FloatingPanel.emptyLine(.notes, trigger: panel.commandTrigger))
                }
                ForEach(panel.notes) { note in row(note) }
            }
            .padding(.horizontal, 10).padding(.top, 14).padding(.bottom, 10)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background { paper }
            .environment(\.colorScheme, .light)
        }
    }

    private func row(_ note: SavedNotes.Note) -> some View {
        let title = note.title.isEmpty ? tr("（无标题）", "(Untitled)") : note.title
        return Button { panel.click { panel.open(note) } } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .medium)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Text(RelativeTime.ago(note.saved, now: panel.now, language: UIText.language, style: .short))
                    .font(.system(size: 10.5)).foregroundStyle(Color.black.opacity(0.5)).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .rowHover()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(FloatingPanelView.openHint(note.id))
        .swipeable(.note(note.id), in: panel, scheme: .light)
    }

    /// Yellow paper with a darker strip where it sticks, a little dimmer in dark mode.
    private var paper: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let dim = scheme == .dark ? 0.86 : 1.0
        return shape
            .fill(LinearGradient(colors: [Color(red: 1.0 * dim, green: 0.95 * dim, blue: 0.64 * dim),
                                          Color(red: 0.99 * dim, green: 0.89 * dim, blue: 0.5 * dim)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .top) {
                Rectangle().fill(Color(red: 0.93 * dim, green: 0.8 * dim, blue: 0.33 * dim).opacity(0.55)).frame(height: 6)
            }
            .clipShape(shape)
            .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
    }
}

/// The Claude tasks, each with its status ring; a search field once there are more than fit.
struct TasksWidget: View {
    @ObservedObject var panel: FloatingPanel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        WidgetCard(title: tr("Claude 任务", "Claude Tasks"), icon: CommandIcons.icon(for: .agent)) {
            VStack(alignment: .leading, spacing: 7) { rows }
        }
    }

    @ViewBuilder
    private var rows: some View {
        switch panel.tasks {
        case .loading:
            WidgetLine(text: tr("正在读取…", "Loading…"))
        case .notInstalled:
            WidgetLine(text: tr("没有安装 Claude Code（找不到 claude 命令）", "Claude Code isn't installed (no claude command)"))
        case let .failed(text):
            Text(text).font(.system(size: 11)).foregroundStyle(.red).lineLimit(3)
        case let .list(rows) where rows.isEmpty:
            WidgetLine(text: FloatingPanel.emptyLine(.tasks, trigger: panel.commandTrigger))
        case let .list(rows):
            // A few at a time: the rest scroll into view, or a search finds them.
            let shown = AgentTaskList.matching(rows, panel.taskQuery)
            if rows.count > AgentTaskList.shown { search }
            if shown.isEmpty {
                WidgetLine(text: tr("没有匹配的任务", "No matching tasks"))
            } else if shown.count > AgentTaskList.shown {
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 7) { ForEach(shown) { row in task(row) } }
                }
                .frame(height: CGFloat(AgentTaskList.shown) * 40)
            } else {
                ForEach(shown) { row in task(row) }
            }
        }
    }

    private var search: some View {
        HStack(spacing: 4) {
            Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(.secondary)
            TextField(tr("搜索任务", "Search tasks"), text: $panel.taskQuery)
                .textFieldStyle(.plain).font(.system(size: 12))
            if !panel.taskQuery.isEmpty {
                Button { panel.taskQuery = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .accessibilityLabel(tr("清除搜索", "Clear the search"))
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(Color.primary.opacity(scheme == .dark ? 0.1 : 0.06), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5))
    }

    private func task(_ row: AgentTaskRow) -> some View {
        let ago = row.started.map { RelativeTime.ago($0, now: panel.now, language: UIText.language, style: .short) }
        return Button { panel.click { panel.open(row) } } label: {
            StatusRow(title: row.title, progress: row.progress, ago: ago, line: row.reply)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([row.title, FloatingPanel.progressName(row.progress), ago, row.reply].compactMap { $0 }
            .joined(separator: tr("，", ", ", key: "panel.clauseSeparator")))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(tr("在终端里打开", "Opens it in Terminal"))
        .swipeable(.task(row.id), in: panel, scheme: scheme)
    }
}

/// The script extensions in the background, as the tasks: running, done or failed; a click opens what they printed.
struct ScriptRunsWidget: View {
    @ObservedObject var panel: FloatingPanel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        WidgetCard(title: tr("后台命令", "Background Commands"), icon: CommandIcons.scripts) {
            VStack(alignment: .leading, spacing: 7) {
                ForEach(panel.scriptRuns) { run in row(run) }
            }
        }
    }

    private func row(_ run: ScriptTasks.Run) -> some View {
        let progress: AgentSession.Progress = run.outcome == .running ? .working : run.outcome == .done ? .done : .needsYou
        let ago = RelativeTime.ago(run.finished ?? run.started, now: panel.now, language: UIText.language, style: .short)
        let line: String? = {
            if case let .failed(message) = run.outcome { return message }
            return run.output?.headline
        }()
        return Button { panel.click { ScriptTasks.shared.openResult(run.id) } } label: {
            StatusRow(title: run.command.title, progress: progress, ago: ago, line: line)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([run.command.title, FloatingPanel.progressName(progress), ago, line].compactMap { $0 }
            .joined(separator: tr("，", ", ", key: "panel.clauseSeparator")))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(tr("打开它的输出", "Opens what it printed"))
        .swipeable(.scriptRun(run.id), in: panel, scheme: scheme)
    }
}

/// A task's row: its status ring, its title and when, and the line it last said.
struct StatusRow: View {
    let title: String
    let progress: AgentSession.Progress
    let ago: String?
    let line: String?

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            StatusRing(progress: progress).padding(.top, 1)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    Spacer(minLength: 6)
                    if let ago { Text(ago).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).layoutPriority(1) }
                }
                if let line { Text(line).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1) }
            }
        }
        .rowHover()
    }
}

/// Running: an open ring in the status's color; done: a filled circle with a check; waiting for the user: filled, with
/// an exclamation mark. The colors are the status icons' (`IconToken.progress`).
struct StatusRing: View {
    let progress: AgentSession.Progress

    var body: some View {
        let color = Color(nsColor: CommandIcons.icon(for: progress).color)
        ZStack {
            switch progress {
            case .working:
                Circle().stroke(color.opacity(0.25), lineWidth: 2.5)
                Circle().trim(from: 0, to: 0.7).stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            case .done:
                Circle().fill(color)
                Image(systemName: "checkmark").font(.system(size: 8, weight: .heavy)).foregroundStyle(.white)
            case .needsYou:
                Circle().fill(color)
                Image(systemName: "exclamationmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(.black.opacity(0.75))
            }
        }
        .frame(width: 16, height: 16)
        .padding(1)
        .accessibilityHidden(true)
    }
}

/// A gray line in a card: loading, an empty list, a permission to give.
struct WidgetLine: View {
    let text: String

    var body: some View {
        Text(text).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - What the header and the rows say

extension FloatingPanel {
    /// 「3 个提醒 · 1 个任务进行中 · 1 个等你」 (nothing when there's nothing).
    var counts: String {
        var reminderCount = 0, more = false
        if case let .list(items) = reminders {
            reminderCount = items.count
            more = items.count >= Self.reminderReadLimit
        }
        var running = 0, waiting = 0
        if case let .list(rows) = tasks {
            running = rows.filter { $0.progress == .working }.count
            waiting = rows.filter { $0.progress == .needsYou }.count
        }
        return DashboardText.counts(reminders: reminderCount, moreReminders: more, running: running, waiting: waiting,
                                    language: UIText.language)
    }

    /// When a reminder is due, as @reminder says it (nil without a date).
    func due(_ reminder: RemindersBridge.Reminder) -> String? {
        guard reminder.due != nil else { return nil }
        return UIText.when(ReminderDraft(title: reminder.title, due: reminder.due, hasTime: reminder.hasTime), now: now)
    }

    /// The checkbox's VoiceOver label: 「完成「交房租」」 / "Complete “Pay the rent”".
    static func completeLabel(_ title: String) -> String {
        tr("完成「\(title)」", "Complete \u{201C}\(title)\u{201D}")
    }

    /// A list of the panel's with nothing in it yet.
    enum EmptyList { case notes, reminders, tasks }

    /// What an empty list says: the command that fills it, named with the command trigger (`trigger`).
    static func emptyLine(_ list: EmptyList, trigger: String) -> String {
        switch list {
        case .notes:
            return UIText.triggered(tr("用 @note 存的笔记会显示在这里", "Notes saved with @note show up here"), trigger: trigger)
        case .reminders:
            return UIText.triggered(tr("用 @reminder 加的提醒会显示在这里", "Reminders added with @reminder show up here"), trigger: trigger)
        case .tasks:
            return UIText.triggered(tr("用 @agent 交给 Claude Code 后台的任务会显示在这里",
                                       "Tasks @agent hands to Claude Code in the background show up here"), trigger: trigger)
        }
    }

    static func progressName(_ progress: AgentSession.Progress) -> String {
        switch progress {
        case .working: return tr("进行中", "running")
        case .done: return tr("完成了", "done")
        case .needsYou: return tr("在等你", "waiting for you")
        }
    }
}
