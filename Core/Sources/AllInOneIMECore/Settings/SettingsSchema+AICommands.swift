import Foundation

/// Settings → AI → "AI commands" (owner, 0.7.8; spec rule 6) in the settings document: one list of the AI commands, the
/// presets first (`PresetCommand`, marked "Preset"), then the user's prompt commands (`Config.customCommands` of type
/// `prompt`, no longer on the Commands page). Each is edited as a name, a summary and a prompt (`save`) and deleted; an
/// edited preset can be restored to its default (`restore`), a deleted one added back (`add` on its item); `add` on the
/// list adds a new prompt command.
extension SettingsSchema {
    static let aiCommandsField = "ai.commands"
    /// The start of a preset's item id ("preset:improve"): no command's name has a ":".
    static let presetItemPrefix = "preset:"

    mutating func aiCommands() -> [Field] {
        var fields: [Field] = []
        var list = Field(id: Self.aiCommandsField, kind: .items, label: UIText.triggered(tr("AI 命令", "AI commands")),
                         help: UIText.triggered(tr("打 @ 加名字使用。预设的也可以改名字和提示词，删掉后还能加回来。",
                                                   "Type @ and the name to use one. The presets can be renamed and edited too, and added back once deleted.")))
        list.actions = [SettingsAction.add]
        list.schema = Self.aiCommandSchema()
        let trigger = config.commandTrigger, language = UIText.language
        list.items = PresetCommand.allCases.map { preset in
            let resolved = config.preset(preset, language: language)
            let value: JSON = .object(["name": .string(resolved.name), "summary": .string(resolved.summary), "prompt": .string(resolved.prompt)])
            let actions = resolved.deleted ? [SettingsAction.add]
                : [SettingsAction.save, SettingsAction.delete] + (resolved.edited ? [SettingsAction.restore] : [])
            let detail = resolved.summary + " · " + tr("预设", "Preset") + (resolved.deleted ? " · " + tr("已删除", "Deleted") : "")
            return SettingsDocument.Item(id: Self.presetItemPrefix + preset.rawValue, title: trigger + resolved.name, detail: detail,
                                         value: value, actions: actions)
        } + config.customCommands.filter { $0.type == .prompt }.map { command in
            let value: JSON = .object(["name": .string(command.name), "summary": .string(command.summary ?? ""),
                                       "prompt": .string(command.prompt ?? "")])
            return SettingsDocument.Item(id: command.name, title: command.shownName(trigger: trigger),
                                         detail: command.summary ?? command.prompt.map { SessionText.preview($0, limit: 60) },
                                         value: value, actions: [SettingsAction.save, SettingsAction.delete])
        }
        add(list, to: &fields)
        let store = store
        handlers[list.id] = { action in Self.aiCommandAction(action, store: store) }
        return fields
    }

    /// An AI command's editor: its name, summary and prompt.
    static func aiCommandSchema() -> [Field] {
        var name = Field(id: "name", kind: .text, label: tr("名字", "Name"))
        name.placeholder = tr("只用英文字母，比如 weekly", "Letters only, e.g. weekly")
        var summary = Field(id: "summary", kind: .text, label: tr("说明", "Description"))
        (summary.placeholder, summary.optional) = (tr("命令列表里显示，可以不填", "Shown in the command list (optional)"), true)
        var prompt = Field(id: "prompt", kind: .text, label: tr("提示词", "Prompt"))
        prompt.multiline = true
        return [name, summary, prompt]
    }

    /// The list's actions: a preset's by its item ("preset:improve"), a prompt command's by its name.
    static func aiCommandAction(_ action: SettingsAction, store: SettingsStore) -> Result<SettingsActionOutcome, SettingsProblem> {
        let preset = action.item.flatMap { $0.hasPrefix(presetItemPrefix) ? PresetCommand(rawValue: String($0.dropFirst(presetItemPrefix.count))) : nil }
        var fields: [String: JSON] = [:]
        if case let .object(values)? = action.value { fields = values }
        let (name, summary, prompt) = (fields["name"]?.string ?? "", fields["summary"]?.string ?? "", fields["prompt"]?.string ?? "")
        func bad() -> Result<SettingsActionOutcome, SettingsProblem> {
            .failure(SettingsProblem(.badValue, field: action.field, message: SettingsService.badValue))
        }
        switch (action.name, preset) {
        case let (SettingsAction.save, preset?): store.savePreset(preset, name: name, summary: summary, prompt: prompt)
        case let (SettingsAction.restore, preset?): store.restorePreset(preset)
        case let (SettingsAction.delete, preset?): store.setPresetDeleted(preset, true)
        case let (SettingsAction.add, preset?): store.setPresetDeleted(preset, false)
        case (SettingsAction.add, nil), (SettingsAction.save, nil):
            // The command edited, with what the form doesn't show kept (its icon, color …: #53), or a new one.
            let editing = action.name == SettingsAction.save ? action.item?.lowercased() : nil
            var command = store.config.customCommands.first { $0.type == .prompt && $0.name.lowercased() == editing }?.kept(as: .prompt)
                ?? CustomCommand(name: "", type: .prompt)
            (command.name, command.summary, command.prompt) = (name.trimmingCharacters(in: .whitespaces), summary.isEmpty ? nil : summary, prompt)
            guard command.isValid, !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  store.saveCommand(command, editing: action.name == SettingsAction.save ? action.item : nil) else { return bad() }
        case (SettingsAction.delete, nil):
            guard let item = action.item, store.config.customCommands.contains(where: { $0.name.lowercased() == item.lowercased() && $0.type == .prompt })
            else { return bad() }
            store.deleteCommand(named: item)
        default:
            return .failure(SettingsProblem(.notChangeable, field: action.field, message: SettingsService.notChangeable))
        }
        return store.saveError.map { .failure(SettingsProblem(.failed, field: action.field, message: $0)) } ?? .success(SettingsActionOutcome())
    }
}
