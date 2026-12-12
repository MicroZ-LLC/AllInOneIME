import Foundation

// MARK: - The AI commands (0.7.8)

extension Command {
    /// An AI command (owner, 0.7.8): a preset (`@improve`, `@translate`, maybe renamed), a custom command of type
    /// `prompt`, or a prompt plugin. Each runs in the conversation panel (`Composer.isQuestionChat`, `AICommand`). Not
    /// `@question` (the conversation with no prompt), `@reply`, nor the edit of a selection (`Command.edit`).
    public var isAICommand: Bool { preset != nil || kind == .generate && custom?.type == .prompt }

    /// The built-ins as the catalog offers them (`catalog`): the presets under the names they answer to
    /// (`PresetCommand.name(in:custom:plugins:)`), with the summaries the user wrote, a deleted one left out.
    static func withPresets(_ presets: [String: PresetOverride], custom: [CustomCommand], plugins: [String]) -> [Command] {
        guard !presets.isEmpty else { return offeredBuiltins }
        return offeredBuiltins.compactMap { command in
            guard let preset = command.preset else { return command }
            let entry = presets[preset.rawValue] ?? PresetOverride()
            guard entry.deleted != true else { return nil }
            let summary = entry.summary.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
            return Command(name: preset.name(in: presets, custom: custom.map(\.name), plugins: plugins), kind: command.kind,
                           preset: preset, presetSummary: summary)
        }
    }

    /// The command in `commands` that is `preset` (by its id, whatever it is called now); nil: deleted, or not offered.
    public static func preset(_ preset: PresetCommand, in commands: [Command]) -> Command? {
        commands.first { $0.preset == preset }
    }
}

extension PresetCommand {
    /// The name it answers to with `overrides` (`Config.presetCommands`): a new name that is one a command can have
    /// (letters only, at most 24, as a custom command's: `CustomCommand.isValid`) and no other command has (a built-in's,
    /// the other preset's new one, a plugin's in `plugins`, a custom command's in `custom`); else its default (spec rule 3).
    public func name(in overrides: [String: PresetOverride], custom: [String], plugins: [String]) -> String {
        guard let raw = overrides[rawValue]?.name else { return defaultName }
        let name = raw.trimmingCharacters(in: .whitespaces).lowercased()
        let others = Self.allCases.filter { $0 != self }.compactMap { overrides[$0.rawValue]?.name?.lowercased() }
        let taken = Command.builtinNames.union(plugins.map { $0.lowercased() }).union(custom.map { $0.lowercased() }).union(others)
        guard !name.isEmpty, name.count <= 24, name.allSatisfy({ $0.isASCII && $0.isLetter }), !taken.contains(name) else {
            return defaultName
        }
        return name
    }
}
