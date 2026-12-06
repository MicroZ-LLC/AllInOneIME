import Foundation

/// The Lua entries of a librime schema's engine (`lua_processor@*select_character`, `lua_translator@*date_translator`,
/// `lua_filter@*search@radical_pinyin`…) and the scripts they need, in the shared data's `lua/` (the Chinese pack's:
/// rime-ice's scripts since its 1.1.0, the app's own linked in beside them, `LanguagePackStore.linkCode`). With a pack
/// from before (1.0.0, no `lua/` of its own) rime-ice's scripts aren't there: an entry whose script is missing is left
/// out of the schema by its patch (`patch`, in rime_ice.custom.yaml and a Shuangpin scheme's, as the patch's other lines
/// are written), so that librime-lua has nothing to fail on (an error on every deploy and key, and a filter it can't load
/// leaves no candidate), and pinyin types as without them. A filter is put out of the way in its place (`placeholder`),
/// so that every place among the filters the patch's other lines name (the shape codes' filter in rime-ice's on "`")
/// is the same with the pack or without. The pack with its `lua/` gets the schema as it is.
public enum SchemaLua {
    /// The engine's lists, in the order a schema has them.
    static let lists = ["processors", "segmentors", "translators", "filters"]

    /// The schema's engine lists, each in order, as written in its text (comments dropped): "filters" → its entries.
    static func engine(ofSchema text: String) -> [String: [String]] {
        var lists: [String: [String]] = [:], inEngine = false, current: String?
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let indent = line.prefix(while: { $0 == " " }).count
            var content = line.trimmingCharacters(in: .whitespaces)
            if content.isEmpty || content.hasPrefix("#") { continue }
            if let comment = content.range(of: " #") { content = content[..<comment.lowerBound].trimmingCharacters(in: .whitespaces) }
            if indent == 0 { inEngine = content == "engine:"; current = nil; continue }
            guard inEngine else { continue }
            if indent == 2 {
                current = Self.lists.first { content == "\($0):" }
                if let current { lists[current] = [] }
                continue
            }
            if let current, content.hasPrefix("- ") { lists[current]?.append(content.dropFirst(2).trimmingCharacters(in: .whitespaces)) }
        }
        return lists
    }

    /// The script an entry needs, as librime-lua finds it in a `lua/` folder: "lua/search.lua" for
    /// `lua_filter@*search@radical_pinyin` (or "lua/search/init.lua"), "lua/cold_word_drop/filter.lua" for
    /// `lua_filter@*cold_word_drop.filter`; "rime.lua" for librime-lua's older kind, a function of rime.lua
    /// (`lua_filter@name`); nil for an entry that isn't Lua's.
    static func scripts(of entry: String) -> [String]? {
        let kinds = ["lua_processor@", "lua_segmentor@", "lua_translator@", "lua_filter@"]
        guard let kind = kinds.first(where: entry.hasPrefix) else { return nil }
        let name = entry.dropFirst(kind.count)
        guard name.hasPrefix("*") else { return ["rime.lua"] }
        let module = name.dropFirst().split(separator: "@", maxSplits: 1).first.map(String.init) ?? ""
        let path = module.replacingOccurrences(of: ".", with: "/")
        return ["\(LanguagePackStore.luaFolder)/\(path).lua", "\(LanguagePackStore.luaFolder)/\(path)/init.lua"]
    }

    /// Whether `entry` can be loaded from `sharedData`: not Lua's, or its script there.
    static func isAvailable(_ entry: String, in sharedData: URL) -> Bool {
        guard let scripts = scripts(of: entry) else { return true }
        return scripts.contains { FileManager.default.fileExists(atPath: sharedData.appendingPathComponent($0).path) }
    }

    /// What a filter whose script isn't there is replaced by, in its place: librime's `uniquifier`, which leaves out a
    /// candidate whose text an earlier one has, as the schema's own last filter does anyway (the candidates as without
    /// the missing filter). librime has no filter that does nothing, and none can be taken out of a list but by
    /// replacing the whole list.
    static let placeholder = "uniquifier"

    /// `entry` as the patch leaves it in the filters for `sharedData`: itself, or `placeholder` when it is a Lua filter
    /// whose script isn't there.
    static func kept(_ entry: String, in sharedData: URL) -> String {
        isAvailable(entry, in: sharedData) ? entry : placeholder
    }

    /// The lines of a schema's patch that leave out of its engine the Lua entries whose script isn't in `sharedData`: each
    /// list with one replaced whole (librime has no way to take one item out) by the list without them, the filters with
    /// `placeholder` in their place; nil when none is missing (the schema as it is).
    public static func patch(schema text: String, sharedData: URL) -> String? {
        let engine = engine(ofSchema: text)
        var lines: [String] = []
        for list in lists {
            guard let entries = engine[list], !entries.allSatisfy({ isAvailable($0, in: sharedData) }) else { continue }
            let kept = list == "filters" ? entries.map { Self.kept($0, in: sharedData) } : entries.filter { isAvailable($0, in: sharedData) }
            lines.append("  engine/\(list): [ \(kept.joined(separator: ", ")) ]")
        }
        guard !lines.isEmpty else { return nil }
        return (["  # rime-ice's Lua scripts aren't in the Chinese language pack yet (a pack from before 1.1.0): their entries left out."]
            + lines).joined(separator: "\n") + "\n"
    }

    /// `text`, a schema's patch (nil: none), with the lines that leave out the Lua the shared data hasn't (`patch`) first
    /// after its `patch:`, before any line that changes the lists further (the shape codes' filter put in its place, the
    /// filter of the candidates removed appended: librime applies a patch's keys in order, and these sort first too);
    /// without a patch, one of them alone. Unchanged when nothing is missing.
    static func withMissingLeftOut(_ text: String?, schema: String, sharedData: URL) -> String? {
        guard let lines = patch(schema: schema, sharedData: sharedData) else { return text }
        let text = text ?? FuzzyPinyin.marker + "\npatch:\n"
        guard let start = text.range(of: "\npatch:\n") else { return text }
        return String(text[..<start.upperBound]) + lines + String(text[start.upperBound...])
    }
}
