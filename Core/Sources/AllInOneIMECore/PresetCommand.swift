import Foundation

/// The two preset AI commands (owner, 0.7.8): `@improve` and `@translate` are AI commands as the user's prompt commands
/// are, a name, a summary and a prompt, each with a default; what differs from it is in `Config.presetCommands`, by the
/// preset's id (`PresetOverride`). A preset can be renamed (its old name stays reserved), deleted (then nothing answers to
/// it, until it is added back in Settings) and restored to its default (its entry goes). Every AI command runs in the
/// conversation panel (`QuestionChat`, `AICommand`).
public enum PresetCommand: String, CaseIterable, Codable, Sendable {
    case improve, translate

    /// Its name while it isn't renamed: its id, as typed after "@".
    public var defaultName: String { rawValue }

    /// The other preset: the one written inside its text runs with it (`WritingMode.both`).
    public var other: PresetCommand { self == .improve ? .translate : .improve }

    /// Its summary while the user wrote none, in the interface language `language`: improve's what it does, translate's the
    /// languages it translates into ("翻译成：英语、日语").
    public func defaultSummary(language: String, config: Config) -> String {
        let t = InterfaceWords(language: language)
        switch self {
        case .improve:
            return t.tr("润色：同一种语言的几种说法", "Polish: a few ways to say it in the same language")
        case .translate:
            let names = config.outputLanguages.map { $0.name(in: language) }
            guard !names.isEmpty else { return t.tr("翻译成你加的语言", "Translate into your languages") }
            return t.tr("翻译成：\(names.joined(separator: "、"))", "Translate into: \(names.joined(separator: ", "))")
        }
    }

    /// Its prompt while the user wrote none, in the interface language `language` (what Settings shows and what is sent).
    /// Translate's says nothing of the languages: the request adds them (`AICommand.Spec`), the user's prompt or this one.
    public func defaultPrompt(language: String) -> String {
        let t = InterfaceWords(language: language)
        switch self {
        case .improve:
            return Self.improvePrompt(versions: [t.tr("自然、通顺", "Natural and fluent"), t.tr("更正式", "More formal"),
                                                 t.tr("更简短", "Shorter")], language: language)
        case .translate:
            return t.tr("把文字翻译成目标语言，像说这种语言的人自然会说的那样；意思不变，名字、数字、链接和代码保持原样。",
                        "Translate the text into the target languages, the way a native speaker would naturally say it; "
                            + "keep the meaning, and keep names, numbers, links and code as they are.")
        }
    }

    /// Improve's prompt with one numbered line per entry of `versions` (none: three versions, no lines): its default, or
    /// the rewrite styles of an earlier version in their place (`Config.migratedImprovePrompt`).
    static func improvePrompt(versions: [String], language: String) -> String {
        let t = InterfaceWords(language: language)
        let first = t.tr("把文字润色：保持原来的语言和意思，不翻译，不加原文没有的事实。",
                         "Polish the text: keep its language and meaning, don't translate it, and add no facts it doesn't have.")
        guard !versions.isEmpty else { return first + "\n" + t.tr("给 3 种说法。", "Give 3 versions.") }
        let lines = versions.enumerated().map { "\($0.offset + 1). \($0.element)" }
        return ([first, t.tr("给 \(versions.count) 种说法：", "Give \(versions.count) versions:")] + lines).joined(separator: "\n")
    }
}

/// What of a preset AI command differs from its default (`Config.presetCommands`): every field optional, none meaning the
/// default; `deleted` true takes it out of every list. A field of the wrong kind reads as unset. The fields a later
/// version added (`other`) are kept as the file has them, and written back with the rest (spec rule 2): through the config
/// written whole, Settings' edits and iCloud (`ICloudSync.carryingUnknownFields`).
public struct PresetOverride: Codable, Equatable, Sendable {
    public var name: String?
    public var summary: String?
    public var prompt: String?
    public var deleted: Bool?
    /// The fields this version doesn't know, as the file has them.
    public var other: [String: AIConfig.JSONValue] = [:]

    public init(name: String? = nil, summary: String? = nil, prompt: String? = nil, deleted: Bool? = nil) {
        self.name = name
        self.summary = summary
        self.prompt = prompt
        self.deleted = deleted
    }

    /// The fields this version knows (`ICloudSync.knownFields`).
    static let fields: Set<String> = ["name", "summary", "prompt", "deleted"]

    private struct Field: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Field.self)
        name = (try? c.decodeIfPresent(String.self, forKey: Field(stringValue: "name"))) ?? nil
        summary = (try? c.decodeIfPresent(String.self, forKey: Field(stringValue: "summary"))) ?? nil
        prompt = (try? c.decodeIfPresent(String.self, forKey: Field(stringValue: "prompt"))) ?? nil
        deleted = (try? c.decodeIfPresent(Bool.self, forKey: Field(stringValue: "deleted"))) ?? nil
        for key in c.allKeys where !Self.fields.contains(key.stringValue) {
            if let value = try? c.decode(AIConfig.JSONValue.self, forKey: key) { other[key.stringValue] = value }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Field.self)
        for (key, value) in other where !Self.fields.contains(key) { try c.encode(value, forKey: Field(stringValue: key)) }
        try c.encodeIfPresent(name, forKey: Field(stringValue: "name"))
        try c.encodeIfPresent(summary, forKey: Field(stringValue: "summary"))
        try c.encodeIfPresent(prompt, forKey: Field(stringValue: "prompt"))
        try c.encodeIfPresent(deleted, forKey: Field(stringValue: "deleted"))
    }

    /// Nothing set, not even a field of a later version's: the entry can go.
    public var isEmpty: Bool { self == PresetOverride() }

    /// Nothing this version knows differs from the default (a later version's fields aside): no "Restore default".
    public var isDefault: Bool { name == nil && summary == nil && prompt == nil && deleted == nil }
}

/// A preset as it is now (`Config.preset(_:)`): its default with what the user changed.
public struct ResolvedPreset: Equatable, Sendable {
    public var preset: PresetCommand
    /// What is typed after "@": a valid new name (`Config.presetName`), else the default.
    public var name: String
    /// What the @ list says next to it: the user's, else the default (`PresetCommand.defaultSummary`).
    public var summary: String
    /// What the request carries (`AICommand.Spec`): the user's, else the rewrite styles of an earlier version
    /// (`Config.migratedImprovePrompt`), else the default.
    public var prompt: String
    public var deleted: Bool
    /// Something differs from the default: Settings offers "Restore default".
    public var edited: Bool
}

extension Config {
    /// `preset` as it is now, its texts in the interface language `language`, its name the one it answers to with the
    /// plugins `plugins` (their names) installed.
    public func preset(_ preset: PresetCommand, language: String = UIText.language, plugins: [String] = []) -> ResolvedPreset {
        let entry = presetCommands[preset.rawValue] ?? PresetOverride()
        let summary = entry.summary.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        let prompt = entry.prompt.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        let migrated = preset == .improve ? migratedImprovePrompt(language: language) : nil
        return ResolvedPreset(preset: preset, name: presetName(preset, plugins: plugins), summary: summary ?? preset.defaultSummary(language: language, config: self),
                              prompt: prompt ?? migrated ?? preset.defaultPrompt(language: language), deleted: entry.deleted == true,
                              edited: !entry.isDefault || migrated != nil)
    }

    /// The name `preset` answers to (`PresetCommand.name(in:custom:plugins:)`), the plugins' names `plugins`.
    public func presetName(_ preset: PresetCommand, plugins: [String] = []) -> String {
        preset.name(in: presetCommands, custom: customCommands.map(\.name), plugins: plugins)
    }

    /// The name `preset` answers to (`presetName`), nil when it is deleted: nothing answers to it then, also written
    /// inside the other preset's text (spec rule 4: `WritingMode.parse(_:_:improveTranslates:trigger:offered:)`).
    public func offeredPresetName(_ preset: PresetCommand, plugins: [String] = []) -> String? {
        presetCommands[preset.rawValue]?.deleted == true ? nil : presetName(preset, plugins: plugins)
    }

    /// The improve prompt an earlier version's rewrite styles stand for (`rewriteStyles`, as the file had them before
    /// 0.7.8): its default with one numbered line per style instead of its three, the style's name and summary in the
    /// interface language (`language`), those this version doesn't know left out; none for an empty list. Nil when the
    /// file had the default styles (or none at all): the default prompt then. What `writeRewriteStyleMigration` writes.
    public func migratedImprovePrompt(language: String = UIText.language) -> String? {
        guard rewriteStyles != RewriteStyle.defaultNames else { return nil }
        let t = InterfaceWords(language: language)
        let lines = RewriteStyle.resolve(rewriteStyles).map { $0.name(in: language) + t.tr("：", ": ") + $0.summary(in: language) }
        return PresetCommand.improvePrompt(versions: lines, language: language)
    }

    /// Whether `@improve`'s prompt asks for jargon: names the jargon style in any interface language ("黑话", "jargon",
    /// "行話" …: `RewriteStyle.jargonNames`, any case). The user's jargon list goes with its requests then
    /// (`AICommand.Spec.jargon`), and its row shows in Settings.
    public var improveAsksForJargon: Bool {
        let prompt = preset(.improve, language: AICommand.promptLanguage).prompt
        return RewriteStyle.jargonNames.contains { prompt.range(of: $0, options: .caseInsensitive) != nil }
    }
}
