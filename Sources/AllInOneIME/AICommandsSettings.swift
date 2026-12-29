import AllInOneIMECore
import SwiftUI

struct AICommandsList: View {
    @ObservedObject var model: SettingsModel
    @State private var open: String?
    @State private var name = ""
    @State private var summary = ""
    @State private var prompt = ""
    @State private var problem: String?
    @State private var toDelete: CustomCommand?
    @State private var presetToRemove: ResolvedPreset?
    @MainActor static var openedForImage: String?

    private typealias Row = AICommandRow

    private var rows: [Row] { model.config.aiCommandRows(plugins: model.plugins.map(\.name)) }

    var body: some View {
        ForEach(rows) { row in
            HStack(spacing: 10) {
                Text(model.config.commandPrefix + row.name).font(.body.weight(.semibold)).frame(minWidth: 92, alignment: .leading)
                Text(row.summary).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                if let preset = row.preset, preset.deleted {
                    Text(tr("已移除", "Removed")).font(BlockLayout.note).foregroundStyle(.secondary)
                    Button(tr("加回来", "Add Back")) { model.store.setPresetDeleted(preset.preset, false) }
                } else if row.preset != nil {
                    Text(tr("预设", "Preset")).font(BlockLayout.note).foregroundStyle(.secondary)
                        .padding(.horizontal, 6).padding(.vertical, 1).background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
                }
            }
            .id(row.id)
            .opacity(row.preset?.deleted == true ? 0.55 : 1)
            .contentShape(Rectangle())
            .onTapGesture { if row.preset?.deleted != true { edit(row) } }
            .blockRowTint(open == row.id ? Color.settingsChosen(dark: 0.12) : nil)
            if open == row.id { editor(row) }
        }
        Button(tr("＋ 新的 AI 命令", "＋ New AI Command")) { edit(Row(id: "", name: "", summary: "", prompt: "", preset: nil)) }
            .buttonStyle(.plain).foregroundStyle(Color.settingsAccent)
            .onAppear {
                if open == nil, let id = model.route.aiCommand ?? Self.openedForImage, let row = rows.first(where: { $0.id == id }) { edit(row) }
            }
            .confirmationDialog(tr("移除这个命令？", "Remove this command?"),
                                isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } })) {
                Button(tr("移除", "Remove"), role: .destructive) {
                    if let command = toDelete { model.deleteCommand(named: command.name, shown: command) }
                    (toDelete, open) = (nil, nil)
                }
            } message: {
                if let command = toDelete { Text(command.shownName(trigger: model.config.commandPrefix)) }
            }
            .modifier(AskBeforePresetGoes(model: model, removing: $presetToRemove) { open = nil })
        if open == "" { editor(Row(id: "", name: "", summary: "", prompt: "", preset: nil)) }
    }

    private func edit(_ row: Row) {
        guard open != row.id else { return open = nil }
        (open, name, summary, prompt, problem) = (row.id, row.name, row.summary, row.prompt, nil)
    }

    @ViewBuilder private func editor(_ row: Row) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            field(tr("名字", "Name"), $name, tr("只用英文字母，比如 weekly", "Letters only, e.g. weekly"))
            field(tr("说明", "Description"), $summary, tr("命令列表里显示，可以不填", "Shown in the command list (optional)"))
            Text(tr("提示词", "Prompt")).foregroundStyle(.secondary)
            TextEditor(text: $prompt).font(.body).frame(minHeight: 110)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
            if let problem { Text(problem).font(BlockLayout.note).foregroundStyle(Color.warningText) }
            HStack {
                if let preset = row.preset, preset.edited {
                    Button(tr("恢复默认", "Restore Default")) {
                        model.store.restorePreset(preset.preset)
                        open = nil
                    }
                }
                Spacer()
                if !row.id.isEmpty {
                    Button(tr("移除", "Remove"), role: .destructive) {
                        if let preset = row.preset { presetToRemove = preset } else { toDelete = row.command }
                    }
                }
                Button(tr("保存", "Save")) { save(row) }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(.vertical, 4)
    }

    private func field(_ label: String, _ text: Binding<String>, _ placeholder: String) -> some View {
        HStack(spacing: 10) {
            Text(label).foregroundStyle(.secondary).frame(width: 64, alignment: .leading)
            TextField("", text: text, prompt: Text(placeholder)).textFieldStyle(.roundedBorder).labelsHidden()
        }
    }

    private func save(_ row: Row) {
        if let refused = model.store.saveAICommand(row, name: name, summary: summary, prompt: prompt, plugins: model.plugins.map(\.name)) {
            return problem = UIText.describe(refused)
        }
        open = nil
    }
}

extension SettingsView {
    static let presetRow = AICommandRow.presetPrefix
}
