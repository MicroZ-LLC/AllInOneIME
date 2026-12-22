import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct CommandRow: View {
    @ObservedObject var model: SettingsModel
    let row: SettingsRoute.Row
    let icon: IconToken
    let title: String
    let detail: String
    var note: String?
    var tooltip: String?
    var faded = false
    var action: (() -> Void)?
    @FocusState private var focused: Bool
    @AccessibilityFocusState private var spoken: Bool

    var body: some View {
        Group {
            if let action {
                Button(action: action) { content.contentShape(Rectangle()) }
                    .buttonStyle(.plain).focused($focused)
            } else {
                content.accessibilityElement(children: .combine)
            }
        }
        .accessibilityFocused($spoken)
        .modifier(RowMark(model: model, row: row))
        .onAppear {
            guard model.route.row == row else { return }
            DispatchQueue.main.async { (focused, spoken) = (true, true) }
        }
    }

    private var content: some View {
        HStack(spacing: 10) {
            LightTile(icon).opacity(faded ? 0.5 : 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).foregroundStyle(.primary)
                Text(detail).font(.subheadline).foregroundStyle(Color.quietText).lineLimit(1).truncationMode(.tail).help(tooltip ?? detail)
            }
            Spacer(minLength: 8)
            if let note { Text(note).foregroundStyle(Color.quietText) }
            if action != nil {
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct BuiltinRow: View {
    @ObservedObject var model: SettingsModel
    let command: Command
    let open: (() -> Void)?

    var body: some View {
        let preset = Self.preset(of: command, in: model)
        let removed = preset?.deleted == true
        let title = Self.title(of: command)
        let detail = Self.line(model.config.commandTrigger + Self.name(of: command, in: model), Self.summary(of: command, preset, in: model),
                               title: title, model)
        HStack {
            CommandRow(model: model, row: .builtin(command.name), icon: IconToken.command(command), title: title, detail: detail,
                       note: removed ? tr("已移除", "Removed") : nil, faded: removed, action: removed ? nil : open)
            if removed, let preset {
                Button(tr("加回来", "Add Back")) { model.store.setPresetDeleted(preset.preset, false) }
                    .disabled(!model.canSave).accessibilityLabel(tr("加回来", "Add Back") + " " + title)
            }
        }
    }

    static func preset(of command: Command, in model: SettingsModel) -> ResolvedPreset? {
        command.preset.map { model.config.preset($0, plugins: model.plugins.map(\.name)) }
    }

    static func name(of command: Command, in model: SettingsModel) -> String { preset(of: command, in: model)?.name ?? command.name }

    static func line(_ name: String, _ summary: String, title: String, _ model: SettingsModel) -> String {
        let detail = SummaryDetail.of(PanelPresenter.withTrigger(summary, model.config.commandTrigger), title: title)
        return detail.isEmpty || detail == title ? name : name + " · " + detail.prefix(1).uppercased() + detail.dropFirst()
    }

    static func summary(of command: Command, _ preset: ResolvedPreset?, in model: SettingsModel) -> String {
        if let preset {
            let (words, languages) = (UIText.language, model.config.outputLanguages)
            guard preset.preset == .translate, !languages.isEmpty,
                  preset.summary == preset.preset.defaultSummary(language: words, config: model.config) else { return preset.summary }
            let names = languages.map { $0.name(in: words) }.joined(separator: tr("、", ", ", key: "builtinCommand.languages"))
            return tr("翻译：翻成\(names)", "Translate: into \(names)")
        }
        switch command {
        case .question: return tr("答案可以直接上屏", "Get an answer you can insert")
        case .agent: return tr("让 \(UIText.agentName) 去做", "\(UIText.agentName) does the work")
        case .open: return tr("找文件、文件夹或 App", "Finds a file, folder or app")
        case .note: return tr("存到\(UIText.afterChineseWord(UIText.noteDestinationName))", "Goes to \(UIText.noteDestinationName)")
        case .stats: return tr("用了多少 AllInOneIME，可以存成图片分享", "How much you used AllInOneIME, as a picture to share")
        case .reminder: return tr("存到提醒事项，时间直接写在里面", "Goes to Reminders; write the time in it")
        case .js: return tr("结果可以直接上屏", "Insert the result of a line of code")
        case .tasks: return tr("Claude 任务的进度和回复", "Progress and replies from Claude")
        case .settings: return tr("打开这个窗口", "Opens this window")
        case .reportIssue: return tr("在 GitHub 上新建，附上版本等信息", "On GitHub, with your versions and settings")
        default: return UIText.summary(command)
        }
    }

    static func title(of command: Command) -> String {
        if let preset = command.preset { return preset == .improve ? tr("润色", "Polish") : tr("翻译", "Translate") }
        switch command {
        case .question: return tr("提问", "Ask")
        case .agent: return tr("交给 Agent", "Hand to agent")
        case .open: return tr("打开", "Open")
        case .reply: return tr("回复对方", "Reply", key: "builtinCommand.reply")
        case .note: return tr("记笔记", "Take a note")
        case .reminder: return tr("加提醒", "Add a reminder")
        case .js: return tr("运行 JavaScript", "Run JavaScript")
        case .tasks: return tr("后台任务", "Background tasks")
        case .settings: return tr("设置", "Settings")
        case .imessage: return tr("发 iMessage", "Send an iMessage")
        case .reportIssue: return tr("报告问题", "Report an issue")
        case .stats: return WeekStatsText.sidebarTitle(language: UIText.language)
        default: return PluginTitle.of(name: command.name, summary: UIText.summary(command))
        }
    }
}
