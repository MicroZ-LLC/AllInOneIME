import Foundation

// MARK: - The preset AI commands (Settings → AI → AI commands)

extension SettingsStore {
    /// `preset` saved as edited: its name, summary and prompt, each kept only where it differs from the default
    /// (`PresetOverride`; the default prompt in the interface language). A name that isn't one a preset can take is kept
    /// as typed and not used (`Config.presetName`); a preset deleted stays deleted.
    public func savePreset(_ preset: PresetCommand, name: String, summary: String, prompt: String) {
        refresh()
        let language = UIText.language
        var entry = config.presetCommands[preset.rawValue] ?? PresetOverride()
        let name = name.trimmingCharacters(in: .whitespaces).lowercased()
        entry.name = name.isEmpty || name == preset.defaultName ? nil : name
        let summary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.summary = summary.isEmpty || summary == preset.defaultSummary(language: language, config: config) ? nil : summary
        let prompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let migrated = preset == .improve ? config.migratedImprovePrompt(language: language) : nil
        entry.prompt = prompt.isEmpty || prompt == preset.defaultPrompt(language: language) && migrated == nil ? nil : prompt
        setPreset(preset, entry)
    }

    /// "Restore default": `preset`'s entry goes, and it is its default again (an earlier version's rewrite styles too:
    /// `Config.writeRewriteStyleMigration` moved them out of the file already).
    public func restorePreset(_ preset: PresetCommand) {
        refresh()
        config.rewriteStyles = RewriteStyle.defaultNames
        setPreset(preset, nil)
    }

    /// `preset` deleted (`deleted` true, what else it has kept, for when it is added back) or added back.
    public func setPresetDeleted(_ preset: PresetCommand, _ deleted: Bool) {
        refresh()
        var entry = config.presetCommands[preset.rawValue] ?? PresetOverride()
        entry.deleted = deleted ? true : nil
        setPreset(preset, entry)
    }

    /// `entry` (nil or nothing set: none) for `preset`, saved.
    private func setPreset(_ preset: PresetCommand, _ entry: PresetOverride?) {
        if let entry, !entry.isEmpty { config.presetCommands[preset.rawValue] = entry } else { config.presetCommands[preset.rawValue] = nil }
        save()
    }
}
