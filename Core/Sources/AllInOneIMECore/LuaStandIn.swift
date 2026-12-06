import Foundation

/// AllInOneIME's own stand-ins for the Lua modules the Chinese pack's schemas name and the pack has no script for. A pack
/// from before 1.1.0 has no `lua/`: its schemas (rime-ice's, the Shuangpin schemes') still name rime-ice's scripts
/// (`lua_translator@*date_translator`, `lua_filter@*search@radical_pinyin`…), which since 0.7.7 the app no longer
/// carries. librime-lua can't load a module it doesn't find, and a filter it couldn't load leaves no candidate at all,
/// whoever's patch the schema has (the user's own `rime_ice.custom.yaml` too). So each such module gets a stand-in in the
/// pack's `lua/` (`LanguagePackStore.linkCode`), which does nothing: a translator gives no candidate, a filter passes
/// every candidate on, a processor lets every key go on, a segmentor lets the next one work. Pinyin types as it does
/// without those features, and no schema is patched for it.
///
/// They are the app's own code (this file, under the app's license; nothing of rime-ice's), written by the app as small
/// files whose first line is `marker`, which is how it tells them from the pack's own: a script of the pack's (rime-ice's,
/// since 1.1.0) is never replaced, and a stand-in goes once the pack has the module's own script. librime-lua looks in
/// the Rime user folder's `lua/` before the shared data's (the pack's), so a script of the user's own of a module's name
/// still wins. A stand-in takes itself out of Lua's module cache as it is set up (`init`): librime-lua keeps one Lua state
/// for the input method's life, and the module's own script, which the automatic update brings, is then loaded at the
/// next deployment, not at the next restart.
public enum LuaStandIn: String, CaseIterable, Sendable {
    case processor, segmentor, translator, filter

    /// The first line of every stand-in, by which the app knows its own.
    static let marker = "-- AllInOneIME stand-in"

    /// The stand-in's text: `marker`, then the function that does nothing, as librime-lua takes a module's
    /// (`init`, `func`).
    var text: String {
        let function: String
        switch self {
        case .processor:
            function = "  -- Every key goes on to the next processor (kNoop).\n  func = function(key, env) return 2 end,"
        case .segmentor:
            function = "  -- The next segmentor goes on.\n  func = function(segmentation, env) return true end,"
        case .translator:
            function = "  -- No candidate.\n  func = function(input, segment, env) end,"
        case .filter:
            function = "  -- Every candidate goes on, in its order.\n"
                + "  func = function(input, env)\n    for cand in input:iter() do yield(cand) end\n  end,"
        }
        return """
            \(Self.marker): a Lua \(rawValue) for a module this Chinese language pack has no script for (a pack from before
            -- its 1.1.0). It does nothing; once the pack has the module's own script, that is used instead. AllInOneIME's own.
            local name = ...
            return {
              -- Not kept in Lua's module cache: the module's own script, once there, is loaded at the next deployment.
              init = function(env) package.loaded[name] = nil end,
            \(function)
            }

            """
    }

    /// The Lua modules `schema` (a schema's text) names in its `lua_processor@*…`, `lua_segmentor@*…`,
    /// `lua_translator@*…` and `lua_filter@*…` entries (comments left out), with the kind of each, in order:
    /// `lua_filter@*search@radical_pinyin` → "search", a filter; `lua_filter@*cold_word_drop.filter` →
    /// "cold_word_drop.filter". An entry of librime-lua's older kind (no `*`: a function of the user's rime.lua) names no
    /// module, and one whose name isn't a plain module name (`isPlain`: "../x", "a/b") is left out.
    static func modules(inSchema schema: String) -> [(module: String, kind: LuaStandIn)] {
        var found: [(module: String, kind: LuaStandIn)] = []
        for line in schema.split(separator: "\n") {
            guard let code = line.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first,
                  code.contains("lua_") else { continue }
            var rest = code[...]
            while let entry = rest.range(of: "lua_") {
                rest = rest[entry.upperBound...]
                guard let kind = allCases.first(where: { rest.hasPrefix("\($0.rawValue)@*") }) else { continue }
                let after = rest.dropFirst(kind.rawValue.count + 2)
                let name = after.prefix { $0.isASCII && ($0.isLetter || $0.isNumber || "_-.".contains($0)) }
                // Where the entry ends: its namespace (`@radical_pinyin`), or the YAML around it.
                let end = after.dropFirst(name.count).first
                if isPlain(String(name)), end.map({ " \t\r@\"',]}".contains($0) }) ?? true { found.append((String(name), kind)) }
            }
        }
        return found
    }

    /// Whether `module` is a plain module name, one or more names of letters, digits, `_` and `-` joined by dots: its
    /// path in a `lua/` folder (`paths(of:)`) then stays in it.
    static func isPlain(_ module: String) -> Bool {
        let parts = module.split(separator: ".", omittingEmptySubsequences: false)
        return !parts.isEmpty && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") } }
    }

    /// Where librime-lua looks for `module` in a `lua/` folder, in its order: "cold_word_drop/filter.lua", then
    /// "cold_word_drop/filter/init.lua".
    static func paths(of module: String) -> [String] {
        let path = module.replacingOccurrences(of: ".", with: "/")
        return ["\(path).lua", "\(path)/init.lua"]
    }

    /// The modules the schemas in `folder` (each `*.schema.yaml` at its top: the pack's, and those the app links in)
    /// name, each with its kind (where two schemas give one module two kinds, which no schema of rime-ice's does, the first
    /// in the files' order).
    static func modules(inSchemasOf folder: URL) -> [String: LuaStandIn] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        var modules: [String: LuaStandIn] = [:]
        for name in names.sorted() where name.hasSuffix(".schema.yaml") {
            guard let data = try? Data(contentsOf: folder.appendingPathComponent(name)) else { continue }
            for (module, kind) in Self.modules(inSchema: String(decoding: data, as: UTF8.self)) where modules[module] == nil {
                modules[module] = kind
            }
        }
        return modules
    }

    /// Whether `url` is a stand-in the app wrote: a plain file (not a link) that starts with `marker`.
    static func isStandIn(_ url: URL) -> Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              attributes[.type] as? FileAttributeType == .typeRegular,
              let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        let marker = Data(marker.utf8)
        return (try? handle.read(upToCount: marker.count)) == marker
    }
}

extension LanguagePackStore {
    /// The stand-ins (`LuaStandIn`) in `lua`, the pack's `lua/`, for `modules`: one written for each module that has no
    /// script there (neither `<module>.lua` nor `<module>/init.lua`, of the pack's own or a link to the app's), or left as
    /// it is; one there already that is no longer wanted (the module's own script there, or no schema naming it) goes, and
    /// a folder it leaves empty. A file of the pack's own is never touched.
    func placeStandIns(_ modules: [String: LuaStandIn], in lua: URL) throws {
        let fm = FileManager.default
        var wanted = Set<String>()
        for (module, kind) in modules.sorted(by: { $0.key < $1.key }) {
            let paths = LuaStandIn.paths(of: module)
            let provided = paths.contains { path in
                let url = lua.appendingPathComponent(path)
                return fm.fileExists(atPath: url.path) && !LuaStandIn.isStandIn(url)
            }
            guard !provided, let path = paths.first else { continue }
            wanted.insert(path)
            let file = lua.appendingPathComponent(path)
            let text = Data(kind.text.utf8)
            if (try? Data(contentsOf: file)) == text { continue }
            try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: file, options: .atomic)
        }
        for path in Self.standIns(in: lua) where !wanted.contains(path) {
            try fm.removeItem(at: lua.appendingPathComponent(path))
            // Its folders, up to `lua` (not it), when it leaves them empty.
            var folder = (path as NSString).deletingLastPathComponent
            while !folder.isEmpty, (try? fm.contentsOfDirectory(atPath: lua.appendingPathComponent(folder).path))?.isEmpty == true {
                try fm.removeItem(at: lua.appendingPathComponent(folder))
                folder = (folder as NSString).deletingLastPathComponent
            }
        }
    }

    /// The stand-ins in `lua`, by their paths in it: plain `.lua` files no larger than a stand-in that start with its
    /// marker (rime-ice's scripts, the pack's own, are larger or start otherwise: their first bytes are read only when
    /// they're as small).
    static func standIns(in lua: URL) -> [String] {
        let fm = FileManager.default
        let largest = LuaStandIn.allCases.map { $0.text.utf8.count }.max() ?? 0
        guard let walker = fm.enumerator(atPath: lua.path) else { return [] }
        var found: [String] = []
        for case let path as String in walker where path.hasSuffix(".lua") {
            let url = lua.appendingPathComponent(path)
            guard let size = (try? fm.attributesOfItem(atPath: url.path))?[.size] as? NSNumber, size.intValue <= largest,
                  LuaStandIn.isStandIn(url) else { continue }
            found.append(path)
        }
        return found.sorted()
    }
}
