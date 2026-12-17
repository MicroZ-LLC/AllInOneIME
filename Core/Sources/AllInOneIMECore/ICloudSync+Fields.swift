import Foundation

// MARK: - The fields of an object-valued key

extension ICloudSync {
    /// The fields this version knows of an object-valued key (`redaction`, a provider's settings, an app's settings, the
    /// presets edited: `presetCommands`, by preset, each with its own fields, `PresetOverride.fields`); nil for any other
    /// key. An app's own autocomplete and Suggestions are known (never carried up from iCloud), but never synced
    /// (`thisMacsOwnAppFields`); what a suggestion row inserts there is known and synced.
    public static func knownFields(of key: String) -> Set<String>? {
        if key.hasPrefix(appPrefix) {
            return ["inputLanguage", "rewriteStyles", "typeOut", "noAI", "translateAlways", "autocomplete", "suggestions",
                    "suggestionsInsert"]
        }
        switch key {
        case "redaction": return ["enabled", "emails", "phones", "cards", "keys", "ips", "customWords"]
        case "anthropic", "gemini", "openai": return ["model", "baseURL", "effort", "temperature"]
        case presetsKey: return Set(PresetCommand.allCases.map(\.rawValue))
        default: return nil
        }
    }

    /// The presets edited (`Config.presetCommands`): an object of objects, each preset's fields known one by one too.
    static let presetsKey = "presetCommands"

    /// The fields of an app's settings each Mac has for itself, as autocomplete's and Suggestions' switches are this Mac's
    /// own (`neverSynced`): whether autocomplete runs in the app, always or never (`AppProfile.autocomplete`), and whether
    /// Suggestions are off there (`AppProfile.suggestions`). Never sent; another Mac's settings for the app neither replace
    /// nor remove this Mac's (`withThisMacsOwn`). What a suggestion row inserts there (`AppProfile.suggestionsInsert`)
    /// isn't among them: it says what goes into the app, the same on every Mac, as its other fields do. Nor are the app's
    /// rewrite styles of before 0.7.8 (`AppProfile.rewriteStyles`): ignored here, they still sync as they did, sent,
    /// taken in and kept as they are, for the Macs on an older version that read them.
    public static let thisMacsOwnAppFields: Set<String> = ["autocomplete", "suggestions"]

    /// An app's settings as they sync (`profile` as the config file writes it): without `thisMacsOwnAppFields`; nil when
    /// nothing else is left.
    static func syncedPart(of profile: AIConfig.JSONValue) -> AIConfig.JSONValue? {
        guard case var .object(fields) = profile else { return profile }
        for field in thisMacsOwnAppFields { fields[field] = nil }
        return fields.isEmpty ? nil : .object(fields)
    }

    /// `incoming`, an app's settings from iCloud (nil: removed there), with this Mac's own fields of them (`own`, as the
    /// config file writes the app's settings now) in place of iCloud's: nil when nothing is left.
    static func withThisMacsOwn(_ incoming: AIConfig.JSONValue?, own: AIConfig.JSONValue?) -> AIConfig.JSONValue? {
        var fields: [String: AIConfig.JSONValue] = [:]
        if case let .object(theirs)? = incoming { fields = theirs } else if let incoming { return incoming }
        for field in thisMacsOwnAppFields {
            fields[field] = nil
            if case let .object(mine)? = own, let value = mine[field] { fields[field] = value }
        }
        return fields.isEmpty ? nil : .object(fields)
    }

    /// `mine` with the fields of `theirs` this version doesn't know (`knownFields`) carried over, as `AIConfig.merged`
    /// keeps them in config.json; nil when there are none to carry. Of `presetCommands`, a preset this version doesn't
    /// know is carried whole, also into this Mac's removal of `presetCommands` (no preset edited here any more: else the
    /// removal takes it along), and a known one's unknown fields into this Mac's entry for it, when it has one.
    public static func carryingUnknownFields(of theirs: AIConfig.JSONValue?, into mine: AIConfig.JSONValue?, key: String) -> AIConfig.JSONValue? {
        guard let known = knownFields(of: key) else { return nil }
        let mine = key == presetsKey ? mine ?? .object([:]) : mine
        let carried = carrying(of: theirs, into: mine, known: known)
        guard key == presetsKey, case let .object(icloud)? = theirs, case var .object(presets)? = carried ?? mine else { return carried }
        var changed = carried != nil
        for preset in known {
            guard let entry = carrying(of: icloud[preset], into: presets[preset], known: PresetOverride.fields) else { continue }
            presets[preset] = entry
            changed = true
        }
        return changed ? .object(presets) : nil
    }

    /// `mine` with the fields of `theirs` not in `known` that it lacks; nil when there are none.
    private static func carrying(of theirs: AIConfig.JSONValue?, into mine: AIConfig.JSONValue?, known: Set<String>) -> AIConfig.JSONValue? {
        guard case let .object(icloud)? = theirs, case var .object(fields)? = mine else { return nil }
        let unknown = icloud.filter { !known.contains($0.key) && fields[$0.key] == nil }
        guard !unknown.isEmpty else { return nil }
        for (name, value) in unknown { fields[name] = value }
        return .object(fields)
    }

    /// What is wrong with `value` as an app's settings from iCloud (`key`: `appProfiles.<bundle id>`), as `problem`
    /// says it. Its rewrite styles of before 0.7.8 are checked as they were: a list of names.
    static func appProblem(_ key: String, _ value: AIConfig.JSONValue) -> Problem? {
        guard AppProfile.isBundleID(String(key.dropFirst(appPrefix.count))), case let .object(fields) = value,
              decodes(AppProfile.self, value) != nil else { return .wrongType }
        if let language = fields["inputLanguage"], language != .null {
            guard case let .string(code) = language else { return .wrongType }
            if Input(rawValue: code) == nil { return .unknownValue }
        }
        if let styles = fields["rewriteStyles"], styles != .null, styles.strings == nil { return .wrongType }
        for flag in ["typeOut", "noAI", "translateAlways", "autocomplete"] {
            guard let field = fields[flag], field != .null else { continue }
            guard case .bool = field else { return .wrongType }
        }
        if let insert = fields["suggestionsInsert"], insert != .null { return insertProblem(insert) }
        return nil
    }
}
