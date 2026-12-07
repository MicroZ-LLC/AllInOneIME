import Foundation

// rime-ice's Lua scripts (GPL-3.0) are the Chinese pack's since its 1.1.0, in its `lua/`, with rime-ice's lunar
// database and LICENSE beside them: since 0.7.7 the app carries nothing GPL (the owner, 2026-12-05). The app keeps only
// its own Lua, which isn't (`LanguagePackStore.appLua`), and links it into the pack's `lua/` file by file. A pack from
// before (1.0.0) has no `lua/`: each module its schemas (or the user's own Rime files) name gets a stand-in of the app's
// that does nothing (`LuaStandIn`).

extension LanguagePack {
    /// Whether the pack may carry a `lua/` of scripts (`LanguagePackStore.validateLua`): the Chinese pack alone, whose
    /// schemas (rime-ice's) use them. Any other pack with one is refused.
    public var mayHaveLua: Bool { self == .chinesePinyin }
}

extension LanguagePackStore {
    /// The folder of Lua scripts in librime's shared data (the pack's folder), where librime-lua looks for them.
    public static let luaFolder = "lua"

    /// The app's own Lua, which it carries in `Contents/SharedSupport/rime-lua` (`RimeDirectories.code`) and links into
    /// the pack's `lua/` (`linkCode`): rime-lua-aux-code's filter of the shape codes (`ShapeCode.luaFilter`, MIT) and
    /// AllInOneIME's filter of the candidates removed (`RemovedCandidates.luaFilter`). Neither needs a script of
    /// rime-ice's; the patches add them to the schemas (`ShapeCode.patch`, `PersonalDictionaryStore`).
    public static let appLua = ["\(ShapeCode.luaFilter).lua", "\(RemovedCandidates.luaFilter).lua"]

    /// What a pack's `lua/` may hold beside its scripts, at its top: rime-ice's lunar database, which its `lunar.lua`
    /// reads (copied into the Rime user folder: `RimeService.prepareLunarDatabase`), and rime-ice's license text.
    static let luaData: Set<String> = ["lunar.db", "LICENSE"]

    /// Whether `url` is right inside `folder` (a walk's URL: the same spelling, or the same once links are resolved).
    static func isTop(_ url: URL, of folder: URL) -> Bool {
        let parent = url.deletingLastPathComponent()
        return parent.standardizedFileURL.path == folder.standardizedFileURL.path
            || parent.resolvingSymlinksInPath().path == folder.resolvingSymlinksInPath().path
    }

    /// The Chinese pack's `lua/`: Lua scripts (`*.lua`, source, not compiled chunks), in folders of their own too
    /// (rime-ice's `cold_word_drop/`), and at its top `luaData`; nothing else (no library, no other script, no
    /// executable, no other database), no link, no special file, no folder with code's name (`Evil.app`).
    static func validateLua(_ lua: URL) throws {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .isExecutableKey]
        guard let walker = fm.enumerator(at: lua, includingPropertiesForKeys: keys) else {
            throw LanguagePackError.invalidContent("unreadable (\(luaFolder)/)")
        }
        for case let url as URL in walker {
            let values = try url.resourceValues(forKeys: Set(keys))
            let name = url.lastPathComponent
            if values.isSymbolicLink == true { throw LanguagePackError.invalidContent("it has a link (\(luaFolder)/…/\(name))") }
            if values.isDirectory == true {
                guard !codeExtensions.contains(url.pathExtension.lowercased()) else {
                    throw LanguagePackError.invalidContent("it has code (\(luaFolder)/…/\(name))")
                }
                continue
            }
            guard values.isRegularFile == true else { throw LanguagePackError.invalidContent("it has a special file (\(luaFolder)/…/\(name))") }
            let script = url.pathExtension == "lua" && !isCompiledLua(url)
            guard script || (luaData.contains(name) && isTop(url, of: lua)) else {
                throw LanguagePackError.invalidContent("\(luaFolder)/ holds only Lua scripts, \(luaData.sorted().joined(separator: " and ")) (\(name))")
            }
            // Nothing in it runs by itself: librime-lua reads the scripts.
            if values.isExecutable == true { try fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path) }
        }
    }

    /// A compiled Lua chunk (it starts with ESC "Lua"), which `require` would load as readily as a script: not source.
    private static func isCompiledLua(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return true }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: 1))?.first == 0x1B
    }

    /// Links the app's own Lua (`appLua`, in `code`: `Contents/SharedSupport/rime-lua`) into the pack's `lua/` file by
    /// file, beside the pack's own scripts (rime-ice's, since its 1.1.0), never in place of one: a file of the pack's own
    /// with the name stays (as `linkData` does for the shape codes' tables). Then each module the pack's schemas, or the
    /// Rime user folder's (`userDir`) own schemas and patches, name that has no script there gets the app's stand-in
    /// (`LuaStandIn`, `placeStandIns`), there and never in the user folder: with a pack from before 1.1.0, each of
    /// rime-ice's. A pack without a `lua/` (1.0.0, or one taken over from an old app's bundle) gets a real folder for them.
    /// A link to a file the app doesn't have (`code` nil, or without it) goes, and a folder left empty with it (never one
    /// the automatic update swapped in meanwhile: `removeIfStill`). The `lua` link 0.7.6's and 0.7.7's first builds made
    /// to their whole `rime-lua` (rime-ice's scripts in it) is removed, never what it points to. Called before every
    /// engine start (`RimeStartup.start`), so a moved or updated app, a pack updated in place and the user's own patches
    /// are followed.
    public func linkCode(_ pack: LanguagePack, from code: URL?, userDir: URL? = nil) throws {
        let fm = FileManager.default
        let lua = folder(pack).appendingPathComponent(Self.luaFolder, isDirectory: true)
        if (try? fm.destinationOfSymbolicLink(atPath: lua.path)) != nil { try fm.removeItem(at: lua) }
        let wanted = Self.appLua.compactMap { name in
            code.map { $0.appendingPathComponent(name) }.flatMap { fm.fileExists(atPath: $0.path) ? (name, $0) : nil }
        }
        let modules = LuaStandIn.modules(inSchemasOf: folder(pack), user: userDir)
        var folder: ObjCBool = false
        if !fm.fileExists(atPath: lua.path, isDirectory: &folder) {
            guard !wanted.isEmpty || !modules.isEmpty else { return }
            try fm.createDirectory(at: lua, withIntermediateDirectories: true)
        } else if !folder.boolValue {
            return  // not a folder: nothing librime-lua reads, and not the app's to touch
        }
        // Links in it are only ever the app's (the pack holds none: `validateLua`): one no longer wanted goes.
        for name in try fm.contentsOfDirectory(atPath: lua.path) where !wanted.contains(where: { $0.0 == name }) {
            let item = lua.appendingPathComponent(name)
            if (try? fm.destinationOfSymbolicLink(atPath: item.path)) != nil { try fm.removeItem(at: item) }
        }
        for (name, source) in wanted {
            let link = lua.appendingPathComponent(name)
            if let current = try? fm.destinationOfSymbolicLink(atPath: link.path) {
                // On Windows a link's target reads back with "\" ("C:\…\aux_code.lua"), a URL's path with "/".
                if (CorePaths.isSeparator("\\") ? current.replacingOccurrences(of: "\\", with: "/") : current) == source.path { continue }
                try fm.removeItem(at: link)
            } else if (try? fm.attributesOfItem(atPath: link.path)) != nil {
                continue  // the pack's own
            }
            try fm.createSymbolicLink(at: link, withDestinationURL: source)
        }
        try placeStandIns(modules, in: lua)
        if Self.isEmptyFolder(lua) { _ = try Self.removeIfStill(lua, Self.isEmptyFolder) }
    }
}
