import AllInOneIMECore
import SwiftUI

struct RemindersWidget: View {
    @ObservedObject var panel: FloatingPanel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        PanelBlock(title: tr("提醒事项", "Reminders"), symbol: "bookmark") {
            VStack(alignment: .leading, spacing: 0) { rows }
        }
    }

    @ViewBuilder
    private var rows: some View {
        switch panel.reminders {
        case .loading:
            WidgetLine(text: tr("正在读取…", "Loading…"))
        case .notDetermined:
            WidgetLine(text: tr("要列出提醒事项，需要你允许 AllInOneIME 读取。", "To list your reminders, AllInOneIME needs your permission."))
            WidgetLink(text: tr("允许读取提醒事项", "Allow Access to Reminders")) { panel.requestReminderAccess() }
        case .denied:
            WidgetLine(text: tr("没有读取提醒事项的权限", "No access to Reminders"))
            WidgetLink(text: tr("打开系统设置", "Open System Settings")) { panel.openReminderSettings() }
        case let .failed(text):
            Text(text).font(.system(size: 11)).foregroundStyle(Color.panelError).fixedSize(horizontal: false, vertical: true).blockText()
        case let .list(items) where items.isEmpty:
            EmptyListLine(list: .reminders, panel: panel)
        case let .list(items):
            ForEach(items.prefix(FloatingPanel.remindersShown), id: \.id) { reminder in row(reminder) }
            if items.count > FloatingPanel.remindersShown {
                let more = items.count - FloatingPanel.remindersShown
                Button { panel.openReminders() } label: {
                    Text(items.count >= FloatingPanel.reminderReadLimit ? tr("还有更多…", "More…") : tr("还有 \(more) 个…", "\(more) more…"))
                        .font(.system(size: 11)).foregroundStyle(Color.panelQuiet)
                        .padding(.leading, 26).padding(.top, 3).blockText()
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
                        .panelInk(done ? .quiet : .plain)
                    if let due {
                        Text(due).font(.system(size: 11)).lineLimit(1)
                            .panelInk(reminder.overdue ? .failed : .quiet)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help([reminder.title, due].compactMap(\.self).joined(separator: "\n"))
            .accessibilityLabel(reminder.title + (due.map { tr("，", ", ", key: "panel.clauseSeparator") + $0 } ?? ""))
            .accessibilityHint(tr("打开提醒事项", "Opens Reminders"))
        }
        .panelRow()
        .swipeable(.reminder(reminder.id), in: panel, scheme: scheme)
    }
}

struct CheckCircle: View {
    let done: Bool

    var body: some View {
        Image(systemName: done ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 14, weight: .medium)).panelInk(done ? .done : .quiet)
            .frame(width: StatusMark.width, height: 17)
            .contentShape(Rectangle())
    }
}

struct NotesWidget: View {
    @ObservedObject var panel: FloatingPanel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        PanelBlock(title: tr("笔记", "Notes", key: "panel.notes"), symbol: "note.text") {
            VStack(alignment: .leading, spacing: 0) {
                if panel.notes.isEmpty { EmptyListLine(list: .notes, panel: panel) }
                ForEach(panel.notes) { note in row(note) }
            }
        }
    }

    private func row(_ note: SavedNotes.Note) -> some View {
        let title = note.title.isEmpty ? tr("（无标题）", "(Untitled)") : note.title
        return Button { panel.click { panel.open(note) } } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .medium)).panelInk(.plain).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Text(RelativeTime.ago(note.saved, now: panel.now, language: UIText.language, style: .short))
                    .font(.system(size: 11)).panelInk(.quiet).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .panelRow()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(FloatingPanelView.openHint(note.id))
        .swipeable(.note(note.id), in: panel, scheme: scheme)
    }
}

struct ScriptRunsWidget: View {
    @ObservedObject var panel: FloatingPanel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        PanelBlock(title: tr("后台命令", "Background Commands"), symbol: "terminal") {
            VStack(alignment: .leading, spacing: 0) {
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
            StatusRow(title: run.command.title, mark: StatusRow.Mark(progress), ago: ago, line: line)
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

struct WidgetLine: View {
    let text: String

    var body: some View {
        Text(text).font(.system(size: 12)).foregroundStyle(Color.panelQuiet).fixedSize(horizontal: false, vertical: true).blockText()
    }
}

struct WidgetLink: View {
    let text: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text).font(.system(size: 12)).foregroundStyle(Color(nsColor: .linkColor))
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(.plain).blockText()
    }
}

struct EmptyListLine: View {
    let list: FloatingPanel.EmptyList
    @ObservedObject var panel: FloatingPanel

    var body: some View { WidgetLine(text: FloatingPanel.emptyLine(list, trigger: panel.commandTrigger)) }
}

struct CommandHintLine: View {
    let text: String
    @ObservedObject var panel: FloatingPanel

    var body: some View { WidgetLine(text: UIText.triggered(text, trigger: panel.commandTrigger)) }
}

extension FloatingPanel {
    var reminderCount: String {
        guard case let .list(items) = reminders else { return "" }
        return DashboardText.counts(reminders: items.count, moreReminders: items.count >= Self.reminderReadLimit, running: 0, language: UIText.language)
    }

    func due(_ reminder: RemindersBridge.Reminder) -> String? {
        guard reminder.due != nil else { return nil }
        return UIText.when(ReminderDraft(title: reminder.title, due: reminder.due, hasTime: reminder.hasTime), now: now)
    }

    var headline: (first: String, then: String) {
        guard case let .list(rows) = tasks else { return ("AllInOneIME", "") }
        let waiting = rows.filter { $0.progress == .needsYou || ($0.progress == .done && $0.returns?.stage == .waiting) }.count
        let running = rows.filter { $0.progress == .working }.count
        let said = [DashboardText.counts(reminders: 0, running: 0, waiting: waiting, language: UIText.language),
                    DashboardText.counts(reminders: 0, running: running, language: UIText.language)].filter { !$0.isEmpty }
        return (said.first ?? "AllInOneIME", said.dropFirst().first ?? "")
    }

    static func completeLabel(_ title: String) -> String {
        tr("完成「\(title)」", "Complete \u{201C}\(title)\u{201D}")
    }

    enum EmptyList { case notes, reminders, tasks }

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
