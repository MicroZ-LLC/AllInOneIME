import AllInOneIMECore
import SwiftUI

/// Settings → AI → AI commands (owner, 0.7.8; spec rule 6): one list of the AI commands, the presets first (`@improve`,
/// `@translate`, marked "Preset"), then the user's prompt commands (no longer on the Commands page). A row picked opens
/// its editor under the list: the name, the summary and the prompt; Save, Delete, and for an edited preset Restore Default.
/// A deleted preset stays in the list, dimmed, with Add Back. "＋ New AI command" adds a prompt command.
struct AICommandsList: View {
    @ObservedObject var model: SettingsModel
    /// The row whose editor is open: a preset's id ("preset:improve") or a prompt command's name; "" a new one.
    @State private var open: String?
    @State private var name = ""
    @State private var summary = ""
    @State private var prompt = ""
    @State private var problem: String?
    /// The row opened as the list first shows: the settings images' (`SelfTest.testAICommandImages`); nil none.
    @MainActor static var openedForImage: String?

    /// What a row is.
    private struct Row: Identifiable {
        var id: String
        var name: String
        var summary: String
        var prompt: String
        var preset: ResolvedPreset?
    }

    private var rows: [Row] {
        let config = model.config
        return PresetCommand.allCases.map { preset in
            let resolved = config.preset(preset)
            return Row(id: SettingsView.presetRow + preset.rawValue, name: resolved.name, summary: resolved.summary,
                       prompt: resolved.prompt, preset: resolved)
        } + config.customCommands.filter { $0.type == .prompt }.map { command in
            Row(id: command.name, name: command.name, summary: command.summary ?? "", prompt: command.prompt ?? "", preset: nil)
        }
    }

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
                        if let preset = row.preset { model.store.setPresetDeleted(preset.preset, true) } else { model.deleteCommand(named: row.id) }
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

    private func save(_ row: Row) {
        if let preset = row.preset {
            model.store.savePreset(preset.preset, name: name, summary: summary, prompt: prompt)
            return open = nil
        }
        // The command edited, with what the form doesn't show kept (its icon, color …: #53), or a new one.
        var command = model.config.customCommands.first { $0.type == .prompt && $0.name == row.id && !row.id.isEmpty }?.kept(as: .prompt)
            ?? CustomCommand(name: "", type: .prompt)
        command.name = name.trimmingCharacters(in: .whitespaces)
        command.summary = summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : summary
        command.prompt = prompt
        guard command.isValid, !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              model.saveCommand(command, editing: row.id.isEmpty ? nil : row.id) else {
            problem = tr("名字只用英文字母，不能和别的命令重名；提示词不能空着。",
                         "Use letters only for the name, one no other command has, and write a prompt.")
            return
        }
        open = nil
    }
}

extension SettingsView {
    /// The start of a preset's row id in `AICommandsList` ("preset:improve"): no command's name has a ":".
    static let presetRow = "preset:"
}
