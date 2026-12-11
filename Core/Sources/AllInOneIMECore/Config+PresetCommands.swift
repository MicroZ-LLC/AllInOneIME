import Foundation

// MARK: - Rewrite styles fold into the improve prompt (0.7.8)

extension Config {
    /// The config file at `url` moved on from rewrite styles, once (the shell runs it at launch): a top-level
    /// `rewriteStyles` other than the default gives `@improve` the prompt they stand for (`migratedImprovePrompt`, in the
    /// interface language `language`) unless it has a prompt of the user's already, and the key goes; every other key
    /// stays as the file has it (`AIConfig.patchingFile`), those this version doesn't know too. An app's own styles
    /// (`AppProfile.rewriteStyles`) aren't moved: they stay in the file, ignored, and only how many there are is logged.
    /// "Restore default" afterwards gives the default prompt: the styles are gone. Whether the file was written: false
    /// with no file, or nothing to move (a second run).
    @discardableResult
    public static func writeRewriteStyleMigration(at url: URL = defaultURL, language: String = UIText.language) throws -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        var wrote = false, perApp = 0
        try AIConfig.patchingFile(at: url) { file in
            if case let .object(apps)? = file["appProfiles"] {
                perApp = apps.values.filter { if case let .object(fields) = $0 { return fields["rewriteStyles"] != nil } else { return false } }.count
            }
            guard let styles = file["rewriteStyles"] else { return }
            var legacy = Config.default
            legacy.rewriteStyles = styles.strings ?? RewriteStyle.defaultNames
            var presets: [String: AIConfig.JSONValue] = [:]
            if case let .object(fields)? = file["presetCommands"] { presets = fields }
            var improve: [String: AIConfig.JSONValue] = [:]
            if case let .object(fields)? = presets[PresetCommand.improve.rawValue] { improve = fields }
            let ownPrompt: Bool
            if case let .string(text)? = improve["prompt"] { ownPrompt = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } else { ownPrompt = false }
            if !ownPrompt, let prompt = legacy.migratedImprovePrompt(language: language) {
                improve["prompt"] = .string(prompt)
                presets[PresetCommand.improve.rawValue] = .object(improve)
                file["presetCommands"] = .object(presets)
            }
            file.removeValue(forKey: "rewriteStyles")
            wrote = true
        }
        if perApp > 0 { log.notice("per-app rewrite styles left in the file and ignored: \(perApp)") }
        return wrote
    }

    /// `presetCommands` as a file holds it: only the presets with something set, and only that (no entry: the default).
    /// The rewrite styles of a file not moved on yet (`writeRewriteStyleMigration`), other than the default, are written
    /// back as they were: never the default, which a moved-on file no longer has.
    func encodePresets(into c: inout KeyedEncodingContainer<CodingKeys>) throws {
        let kept = presetCommands.filter { !$0.value.isEmpty }
        if !kept.isEmpty { try c.encode(kept, forKey: .presetCommands) }
        if rewriteStyles != RewriteStyle.defaultNames { try c.encode(rewriteStyles, forKey: .rewriteStyles) }
    }

    /// Whether `value` can be `presetCommands` (iCloud's, `ICloudSync.problem`): an object of an object per preset.
    static func isPresetCommands(_ value: AIConfig.JSONValue) -> Bool {
        guard case let .object(presets) = value else { return false }
        return presets.values.allSatisfy { if case .object = $0 { return true } else { return false } }
    }

    /// `presetCommands` as the file has it; an entry that isn't an object is no override.
    static func decodePresets(_ c: KeyedDecodingContainer<CodingKeys>) -> [String: PresetOverride] {
        (try? c.decodeIfPresent([String: AIConfig.JSONValue].self, forKey: .presetCommands))?.compactMapValues { value in
            guard case .object = value, let data = try? JSONEncoder().encode(value) else { return nil }
            return try? JSONDecoder().decode(PresetOverride.self, from: data)
        } ?? [:]
    }
}
