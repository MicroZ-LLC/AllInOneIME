import AllInOneIMECore
import SwiftUI

/// Settings → AI → AI commands (owner, 0.7.8; spec rule 6): one list of the AI commands, the presets first (`@improve`,
/// `@translate`, marked "Preset"), then the user's prompt commands (no longer on the Commands page). A row picked opens
/// its editor under the list: the name, the summary and the prompt; Save, Delete, and for an edited preset Restore Default.
/// A deleted preset stays in the list, dimmed, with Add Back; a prompt command's Delete asks first. "＋ New AI command"
/// adds a prompt command. The rows and what keeps a Save from going through are the core's (`AICommandRow`).
struct AICommandsList: View {
    @ObservedObject var model: SettingsModel
    /// The row whose editor is open: a preset's id ("preset:improve") or a prompt command's name; "" a new one.
    @State private var open: String?
    @State private var name = ""
    @State private var summary = ""
    @State private var prompt = ""
    @State private var problem: String?
    /// The prompt command whose Delete is being confirmed, as its row showed it.
    @State private var toDelete: CustomCommand?
    /// The row opened as the list first shows: the settings images' (`SelfTest.testAICommandImages`); nil none.
    @MainActor static var openedForImage: String?

    private typealias Row = AICommandRow

    private var rows: [Row] { model.config.aiCommandRows() }

    var body: some View {
        ForEach(rows) { row in
            HStack(spacing: 10) {
                Text(model.config.commandTrigger + row.name).font(.body.weight(.semibold)).frame(minWidth: 92, alignment: .leading)
                Text(row.summary).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                if let preset = row.preset, preset.deleted {
                    Text(tr("已删除", "Deleted")).font(.caption).foregroundStyle(.secondary)
                    Button(tr("加回来", "Add Back")) { model.store.setPresetDeleted(preset.preset, false) }
                } else if row.preset != nil {
                    Text(tr("预设", "Preset")).font(.caption).foregroundStyle(.secondary)
                        .padding(.horizontal, 6).padding(.vertical, 1).background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
                }
            }
            .opacity(row.preset?.deleted == true ? 0.55 : 1)
            .contentShape(Rectangle())
            .onTapGesture { if row.preset?.deleted != true { edit(row) } }
            .listRowBackground(open == row.id ? Color.accentColor.opacity(0.12) : nil)
            if open == row.id { editor(row) }
        }
        Button(tr("＋ 新的 AI 命令", "＋ New AI Command")) { edit(Row(id: "", name: "", summary: "", prompt: "", preset: nil)) }
            .buttonStyle(.link)
            .onAppear {
                if open == nil, let id = Self.openedForImage, let row = rows.first(where: { $0.id == id }) { edit(row) }
            }
            // A prompt command's Delete, as the Commands page asks it (a preset's has Add Back instead).
            .confirmationDialog(tr("移除这个命令？", "Remove this command?"),
                                isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } })) {
                Button(tr("移除", "Remove"), role: .destructive) {
                    if let command = toDelete { model.deleteCommand(named: command.name, shown: command) }
                    (toDelete, open) = (nil, nil)
                }
            } message: {
                if let command = toDelete { Text(command.shownName(trigger: model.config.commandTrigger)) }
            }
        if open == "" { editor(Row(id: "", name: "", summary: "", prompt: "", preset: nil)) }
    }

    private func edit(_ row: Row) {
        guard open != row.id else { return open = nil }
        (open, name, summary, prompt, problem) = (row.id, row.name, row.summary, row.prompt, nil)
    }

    /// The editor of `row`, under it: as the mockup lays it out (name, summary, prompt, then its buttons).
    @ViewBuilder private func editor(_ row: Row) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            field(tr("名字", "Name"), $name, tr("只用英文字母，比如 weekly", "Letters only, e.g. weekly"))
            field(tr("说明", "Description"), $summary, tr("命令列表里显示，可以不填", "Shown in the command list (optional)"))
            Text(tr("提示词", "Prompt")).foregroundStyle(.secondary)
            TextEditor(text: $prompt).font(.body).frame(minHeight: 110)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
            if let problem { Text(problem).font(.caption).foregroundStyle(.orange) }
            HStack {
                if let preset = row.preset, preset.edited {
                    Button(tr("恢复默认", "Restore Default")) {
                        model.store.restorePreset(preset.preset)
                        open = nil
                    }
                }
                Spacer()
                if !row.id.isEmpty {
                    Button(tr("删除", "Delete"), role: .destructive) {
                        guard !row.deleteAsksFirst else { return toDelete = row.command }
                        if let preset = row.preset { model.store.setPresetDeleted(preset.preset, true) }
                        open = nil
                    }
                }
                Button(tr("保存", "Save")) { save(row) }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(.vertical, 4)
    }

    /// A line of the editor: its name on the left, its field filling the rest, as the mockup has them.
    private func field(_ label: String, _ text: Binding<String>, _ placeholder: String) -> some View {
        HStack(spacing: 10) {
            Text(label).foregroundStyle(.secondary).frame(width: 64, alignment: .leading)
            TextField("", text: text, prompt: Text(placeholder)).textFieldStyle(.roundedBorder).labelsHidden()
        }
    }

    /// Save: refused, saying why, for a name the command wouldn't answer to (`Config.presetNameProblem`,
    /// `Config.aiCommandProblem`: as the command editor refuses it), else saved and the editor closed.
    private func save(_ row: Row) {
        let plugins = model.plugins.map(\.name)
        if let preset = row.preset {
            if let refused = model.config.presetNameProblem(preset.preset, name, plugins: plugins) { return problem = UIText.describe(refused) }
            model.store.savePreset(preset.preset, name: name, summary: summary, prompt: prompt)
            return open = nil
        }
        // The command edited, with what the form doesn't show kept (its icon, color …: #53), or a new one.
        var command = model.config.customCommands.first { $0.type == .prompt && $0.name == row.id && !row.id.isEmpty }?.kept(as: .prompt)
            ?? CustomCommand(name: "", type: .prompt)
        command.name = name.trimmingCharacters(in: .whitespaces)
        command.summary = summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : summary
        command.prompt = prompt
        let original = row.id.isEmpty ? nil : row.id
        if let refused = model.config.aiCommandProblem(command, editing: original, plugins: plugins) { return problem = UIText.describe(refused) }
        // Another command took the name meanwhile (from another Mac): the editor stays open saying so.
        guard model.saveCommand(command, editing: original) else { return problem = UIText.describe(.nameTaken) }
        open = nil
    }
}

extension SettingsView {
    /// The start of a preset's row id in `AICommandsList` ("preset:improve"): no command's name has a ":".
    static let presetRow = AICommandRow.presetPrefix
}
