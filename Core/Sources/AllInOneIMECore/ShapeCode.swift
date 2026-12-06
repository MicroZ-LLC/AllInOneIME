import Foundation

/// Shape codes (辅助码, 形码筛选) for pinyin (`Config.shapeCode`, Settings → Input → Chinese → Typing): after the pinyin,
/// "`" and the first letters of a character's shape code in one of these tables leave only the candidates with it: a
/// character whose code starts with them, a word with such a character (those whose first character it is first). The
/// filter is HowcanoeWang/rime-lua-aux-code's `aux_code.lua` (MIT, unmodified, the app's other Lua beside it), its
/// tables the app carries (`Contents/SharedSupport/rime-aux-code/aux_code`, linked into the Chinese pack's `aux_code` file
/// by file: `LanguagePackStore.linkData`, `appTables`) but Cangjie's, which is the pack's own (`isPackTable`). On, it
/// takes the place of rime-ice's own filter on "`" (search.lua's
/// radical pinyin) in the patch of each pinyin schema (`patch`): one meaning per key. Full pinyin and every Shuangpin
/// scheme; never Zhuyin, Wubi or Quick (their keys aren't pinyin, and their patches have none of this).
public enum ShapeCode: String, CaseIterable, Sendable {
    /// 墨奇码 (gaboolic/moqima-tables, MIT).
    case moqi
    /// 鹤形, 小鹤音形's shape codes (rime-lua-aux-code's own table, MIT).
    case flypy
    /// 五笔 86 (rime/rime-wubi's table, LGPL-3.0).
    case wubi86
    /// 仓颉五代's first and last codes (rime/rime-cangjie's table, LGPL-3.0; made from its cangjie5.dict.yaml, whose header
    /// says "License: GPL": the Chinese pack's since its 1.1.0, not the app's).
    case cangjie
    // Not 自然码's: its only table (copperay/ZRM_Aux-code) has no license and says "禁止商用" (no commercial use), so the
    // app doesn't carry it; a config naming it ("ziranma") is off, as one a later version adds.

    /// The table's name in the `aux_code` folder, without ".txt" (`aux_code/dictionary`).
    public var table: String {
        switch self {
        case .moqi: "moqi_aux_code"
        case .flypy: "flypy_full"
        case .wubi86: "wubi86-code"
        case .cangjie: "cangjie5_quick_code"
        }
    }

    /// Its table in the shared data, where the filter reads it: "aux_code/moqi_aux_code.txt".
    public var tablePath: String { "\(Self.folder)/\(table).txt" }

    /// Whether its table is the Chinese pack's own (Cangjie's, since the pack's 1.1.0: what it is made from has a GPL
    /// header, and the app carries no such file) rather than one the app carries and links in. An earlier pack hasn't
    /// it: until the newer one is there the shape code leaves typing as it was (`patch`), and the Doctor says the pack
    /// needs an update (`LanguagePack.filesNeeded`).
    public var isPackTable: Bool { self == .cangjie }

    /// The tables the app carries, as linked into the pack (`LanguagePackStore.linkData`): beside the pack's own, never
    /// in their place.
    public static var appTables: [String] { allCases.filter { !$0.isPackTable }.map(\.tablePath) }

    /// The one `Config.shapeCode` names; nil (off) for none, "off", and one this version doesn't carry.
    public init?(setting: String?) {
        guard let code = setting.flatMap(ShapeCode.init(rawValue:)) else { return nil }
        self = code
    }

    /// Its name as Settings lists it: 墨奇码, Moqi.
    public func name(in language: String) -> String {
        let t = InterfaceWords(language: language)
        switch self {
        case .moqi: return t.tr("墨奇码", "Moqi")
        case .flypy: return t.tr("鹤形", "Xiaohe shape")
        case .wubi86: return t.tr("五笔 86", "Wubi 86")
        case .cangjie: return t.tr("仓颉", "Cangjie")
        }
    }

    // MARK: Where the filter comes from

    /// The key between the pinyin and the shape code: rime-ice's own for its filter (`key_binder/search`), in its schemas'
    /// alphabet. Not the plugin's ";", a final of Microsoft's and Sogou's Shuangpin.
    public static let trigger = "`"
    /// The filter's script (`lua/aux_code.lua` in the shared data, the app's Lua).
    public static let luaFilter = "aux_code"
    /// The folder of tables beside the pack's data, where the filter reads them (`aux_code/<table>.txt`).
    public static let folder = "aux_code"
    /// rime-ice's filter on "`" (search.lua, by the radicals' pinyin), which this one replaces.
    static let radicalFilter = "lua_filter@*search@radical_pinyin"

    /// Replaces rime-ice's filter on "`" with this table's and sets its trigger. Without the Lua script or table in
    /// `sharedData` typing stays as it was. `characters` is the user's setting, never assumed: with Traditional ones,
    /// Wubi 86's and Xiaohe's filter goes before the conversion (their tables index Simplified glyphs).
    public func patch(schema: String, sharedData: URL, characters: ChineseCharacters) -> String? {
        guard ["lua/\(Self.luaFilter).lua", tablePath].allSatisfy({
            FileManager.default.fileExists(atPath: sharedData.appendingPathComponent($0).path)
        }) else { return nil }
        let heading = "  # Shape codes (\(name(in: "en"))): Settings → Input → Chinese → Typing. In the place of rime-ice's filter on \"`\"."
        return ([heading] + filterPatch(Self.filters(ofSchema: schema), characters: characters, sharedData: sharedData) + [
            "  \(Self.folder)/dictionary: \(table)",
            "  \(Self.folder)/learn_trigger: \"\(Self.trigger)\"",
        ]).joined(separator: "\n") + "\n"
    }

    /// `patch(schema:sharedData:characters:)` with Simplified characters, the filter's place before any conversion.
    public func patch(schema: String, sharedData: URL) -> String? {
        patch(schema: schema, sharedData: sharedData, characters: .simplified)
    }

    /// The lines that put the filter in its place among the schema's `filters`, each place the schema's own (a filter whose
    /// script the pack hasn't is in its place too, out of the way: `SchemaLua.kept`).
    private func filterPatch(_ filters: [String], characters: ChineseCharacters, sharedData: URL) -> [String] {
        let radical = filters.firstIndex(of: Self.radicalFilter)
        let filter = "lua_filter@*\(Self.luaFilter)"
        // Wubi 86 and Xiaohe index simplified glyphs. Convert them for display after filtering.
        // Moqi and Cangjie can look up the displayed traditional glyph's own code.
        guard characters.isTraditional, self == .wubi86 || self == .flypy,
              let conversion = filters.firstIndex(of: "simplifier@traditionalize"),
              radical.map({ conversion < $0 }) ?? true else {
            return ["  engine/filters/@\(radical.map(String.init) ?? "next"): \(filter)"]
        }
        guard let radical else { return ["  \"engine/filters/@before \(conversion)\": \(filter)"] }
        let reordered = [filter] + filters[conversion..<radical].map { SchemaLua.kept($0, in: sharedData) }
        return reordered.enumerated().map { "  engine/filters/@\(conversion + $0.offset): \($0.element)" }
    }

    /// The schema's filters (`engine/filters`), in order, as written in its text (comments dropped).
    static func filters(ofSchema text: String) -> [String] {
        var filters: [String] = [], inEngine = false, inFilters = false
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let indent = line.prefix(while: { $0 == " " }).count
            var content = line.trimmingCharacters(in: .whitespaces)
            if content.isEmpty || content.hasPrefix("#") { continue }
            if let comment = content.range(of: " #") { content = content[..<comment.lowerBound].trimmingCharacters(in: .whitespaces) }
            if indent == 0 { inEngine = content == "engine:"; inFilters = false; continue }
            guard inEngine else { continue }
            if indent == 2 { inFilters = content == "filters:"; continue }
            if inFilters, content.hasPrefix("- ") { filters.append(content.dropFirst(2).trimmingCharacters(in: .whitespaces)) }
        }
        return filters
    }
}
