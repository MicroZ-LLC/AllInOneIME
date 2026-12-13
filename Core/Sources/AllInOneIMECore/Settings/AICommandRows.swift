import Foundation

/// A row of Settings → AI → AI commands (owner, 0.7.8; spec rule 6) as the Mac's list shows it (`AICommandsList`): a
/// preset, or one of the user's prompt commands. The list lays its rows out; what they are, what keeps a Save from going
/// through and what Delete does are here.
public struct AICommandRow: Identifiable, Equatable, Sendable {
    /// A preset's "preset:improve" (`presetPrefix`); a prompt command's its name.
    public var id: String
    public var name: String
    public var summary: String
    public var prompt: String
    /// The preset it is, as it is now; nil: a prompt command.
    public var preset: ResolvedPreset?
    /// The prompt command it shows, as config.json has it; nil: a preset. What its Save saves over and its Delete
    /// deletes, of two of one name too (`SettingsStore.saveAICommand`, `SettingsStore.deleteCommand(named:shown:)`).
    public var command: CustomCommand?

    /// The start of a preset's row id: no command's name has a ":".
    public static let presetPrefix = "preset:"

    public init(id: String, name: String, summary: String, prompt: String, preset: ResolvedPreset? = nil,
                command: CustomCommand? = nil) {
        (self.id, self.name, self.summary, self.prompt, self.preset, self.command) = (id, name, summary, prompt, preset, command)
    }

    /// Its Delete asks first ("Remove this command?", as the Commands page's does): a prompt command deleted is gone for
    /// good (with iCloud Sync, from every Mac); a deleted preset stays in the list, dimmed, with Add Back.
    public var deleteAsksFirst: Bool { command != nil }
}

extension Config {
    /// The list's rows: the presets (a deleted one too), then the prompt commands in the order of the config, the
    /// presets' texts in the interface language `language`. A preset's name is the one it answers to with the plugins
    /// installed (`plugins`, their names): renamed to a plugin's, its default, as the @ list has it.
    public func aiCommandRows(language: String = UIText.language, plugins: [String] = []) -> [AICommandRow] {
        PresetCommand.allCases.map { preset in
            let resolved = self.preset(preset, language: language, plugins: plugins)
            return AICommandRow(id: AICommandRow.presetPrefix + preset.rawValue, name: resolved.name, summary: resolved.summary,
                                prompt: resolved.prompt, preset: resolved, command: nil)
        } + customCommands.filter { $0.type == .prompt }.map { command in
            AICommandRow(id: command.name, name: command.name, summary: command.summary ?? "", prompt: command.prompt ?? "",
                         preset: nil, command: command)
        }
    }

    /// What keeps the list's Save of `preset` renamed `name` (as typed; `plugins`: the installed plugins' names): a name
    /// it wouldn't answer to (`PresetCommand.name(in:custom:plugins:)`), not letters only or another command's; else nil,
    /// none typed or its default name too (its default then). Saved anyway, the name would be kept and not used.
    public func presetNameProblem(_ preset: PresetCommand, _ name: String, plugins: [String] = []) -> CustomCommand.Problem? {
        let name = name.trimmingCharacters(in: .whitespaces).lowercased()
        guard !name.isEmpty, name != preset.defaultName else { return nil }
        guard name.count <= 24, name.allSatisfy({ $0.isASCII && $0.isLetter }) else { return .nameNotLetters }
        var renamed = presetCommands
        renamed[preset.rawValue, default: PresetOverride()].name = name
        return preset.name(in: renamed, custom: customCommands.map(\.name), plugins: plugins) == name ? nil : .nameTaken
    }

    /// What keeps the list's Save of the prompt command `command` in place of the one named `original` (nil: a new one;
    /// `plugins`: the installed plugins' names): the command editor's checks (`CustomCommand.problem(among:plugins:unread:trigger:)`),
    /// and the name a preset answers to now (`presetName`, one renamed too) is taken: saved, the command would take it
    /// from the preset, which would silently answer to its default again.
    public func aiCommandProblem(_ command: CustomCommand, editing original: String?, plugins: [String] = []) -> CustomCommand.Problem? {
        if let problem = command.problem(among: CustomCommand.others(than: original, in: customCommands), plugins: plugins,
                                         unread: unreadCustomCommandNames, trigger: commandTrigger) {
            return problem
        }
        let presets = PresetCommand.allCases.map { presetName($0, plugins: plugins) }
        return presets.contains(command.name.lowercased()) ? .nameTaken : nil
    }
}

extension SettingsStore {
    /// The list's Save of `row` (nil, or the "＋ New AI command" row, neither a preset nor a command: a new prompt
    /// command) as its editor has it, the Mac's list's and the settings document's alike (`SettingsSchema.aiCommandAction`):
    /// refused for a name the command wouldn't answer to (`Config.presetNameProblem`, `Config.aiCommandProblem`;
    /// `plugins`: the installed plugins' names), checked against the settings as they are now, another Mac's change
    /// synced since the list was read too; else saved, nil. A prompt command saved is the command its row shows, of two
    /// of its name too, with what the form doesn't show kept (its icon, color …: #53), named in lowercase as the
    /// command editor names it.
    @discardableResult
    public func saveAICommand(_ row: AICommandRow?, name: String, summary: String, prompt: String,
                              plugins: [String] = []) -> CustomCommand.Problem? {
        // From the file's read to its write: no sync writes between the check and the save.
        AIConfig.fileLock.lock(); defer { AIConfig.fileLock.unlock() }
        refresh()
        if let preset = row?.preset?.preset {
            if let problem = config.presetNameProblem(preset, name, plugins: plugins) { return problem }
            savePreset(preset, name: name, summary: summary, prompt: prompt)
            return nil
        }
        var command = row?.command?.kept(as: .prompt) ?? CustomCommand(name: "", type: .prompt)
        command.name = name.trimmingCharacters(in: .whitespaces).lowercased()
        command.summary = summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : summary
        command.prompt = prompt
        let original = row?.command?.name
        if let problem = config.aiCommandProblem(command, editing: original, plugins: plugins) { return problem }
        return saveCommand(command, editing: original, shown: row?.command) ? nil : .nameTaken
    }
}
