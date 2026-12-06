import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Independent acceptance contract for "nothing GPL in the app bundle: rime-ice's Lua leaves the app for the Chinese pack"
// (AllInOneIME 0.7.7, owner decision 2026-12-05, R1; the spec's T3 and T4), written from the spec's text by a separate
// agent; the implementer doesn't edit it (AGENTS.md rule 11) but for `LuaLinkSeam`, below.
//
// The spec: the Chinese pack (zh-pinyin) carries `lua/`: rime-ice's 29 scripts (nested folders allowed: cold_word_drop/),
// `lunar.db`, and rime-ice's LICENSE beside them. The verifier (`LanguagePackStore.validate`, the install path) lets a
// Chinese pack have `lua/` holding only `*.lua` files, `lunar.db` and the licence text; every other kind of code (dylib,
// so, sh, py, js, apps, executables, links, special files) is still refused, anywhere; a `.lua` outside `lua/` is refused;
// a `lua/` in any other pack (Korean, Hindi) is refused; `adopt` (data an old app bundled) still drops `lua/`; the
// signature and sha256 checks are unchanged (LanguagePackTests). The linker no longer links a whole `lua/` to the app's
// folder: a `lua` link left by 0.7.6/0.7.7 builds is removed, and the app's own Lua that is not GPL (aux_code.lua,
// allinoneime_removed.lua) is linked into the pack's `lua/` file by file (as `linkData` links the shape codes' tables),
// never replacing a file of the pack's own; without the pack's `lua/` they are linked into a real folder or skipped.
//
// Assumed beyond the spec's words: the licence text in `lua/` is named `LICENSE`, as rime-ice's own file is.
// Librime's side (the scripts found, no Lua error, the schema's Lua entries) is
// Tests/AllInOneIMERimeTests/Acceptance/LuaInChinesePackRimeAcceptanceTests.swift; the build's (what `make app` and
// `make pack` put where) Tests/AllInOneIMEMacTests/Acceptance/GPLOutOfAppRepositoryAcceptanceTests.swift.

/// The one place this file names how the app links its own Lua into the pack before every engine start (the spec: the
/// linker `LanguagePackStore.linkCode`, changed to link file by file; `RimeStartup.start` calls it with the app's
/// `Contents/SharedSupport/rime-lua`, `RimeDirectories.code`). If the implementation links them by another call (say
/// `linkData` with the files' names), change this body, and nothing else in this file.
enum LuaLinkSeam {
    static func linkTheAppsLua(_ store: LanguagePackStore, from appLua: URL?) throws {
        try store.linkCode(.chinesePinyin, from: appLua)
    }
}

@Suite("rime-ice's Lua in the Chinese pack: the verifier and the linker", .serialized)
struct LuaInChinesePackAcceptanceTests {
    /// rime-ice's Lua as the pack has it (a few of the 29 stand in for them), `lunar.db`, rime-ice's LICENSE beside them.
    static let packLua: [String: String] = [
        "lua/date_translator.lua": "-- date_translator (stand-in)\nreturn function(input, seg) end\n",
        "lua/lunar.lua": "-- lunar (stand-in)\nreturn {}\n",
        "lua/search.lua": "-- search (stand-in)\nreturn {}\n",
        "lua/cold_word_drop/filter.lua": "-- cold_word_drop/filter (stand-in)\nreturn {}\n",
        "lua/cold_word_drop/processor.lua": "-- cold_word_drop/processor (stand-in)\nreturn {}\n",
        "lua/lunar.db": "\u{0}\u{1}lunar database (stand-in)\u{0}",
        "lua/LICENSE": "rime-ice's LICENSE (stand-in)\n",
    ]
    /// rime-ice's data a pack needs beside it (`LanguagePack.chinesePinyin.requiredFiles`, but pack.json).
    static let packData: [String: String] = [
        "default.yaml": "config_version: 1", "rime_ice.schema.yaml": "schema: {}", "build/rime_ice.table.bin": "table",
    ]
    /// The app's own Lua, which stays in the app: rime-lua-aux-code's filter (MIT) and ours.
    static let appsOwn = ["\(ShapeCode.luaFilter).lua", "\(RemovedCandidates.luaFilter).lua"]

    // MARK: Folders

    private struct Folders {
        let root: URL
        var store: LanguagePackStore { LanguagePackStore(directory: root.appendingPathComponent("packs", isDirectory: true)) }
        var pack: URL { store.folder(.chinesePinyin) }
        var lua: URL { pack.appendingPathComponent("lua", isDirectory: true) }
        /// The app's own Lua, as the app carries it (`Contents/SharedSupport/rime-lua`).
        func app(_ name: String = "AllInOneIME Input") -> URL {
            root.appendingPathComponent("\(name).app/Contents/SharedSupport/rime-lua", isDirectory: true)
        }
    }

    private static func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    /// An installed Chinese pack written straight into its folder: `files` beside its data, its pack.json and record.
    private static func installed(version: String, files: [String: String]) throws -> Folders {
        let folders = Folders(root: TestScratch.temporary("luapack-\(UUID().uuidString)", isDirectory: true))
        for (path, text) in packData.merging(files, uniquingKeysWith: { $1 }) {
            try write(text, to: folders.pack.appendingPathComponent(path))
        }
        try write(#"{"id":"zh-pinyin","version":"\#(version)","upstream":"rime-ice 2026.06.30"}"#, to: folders.pack.appendingPathComponent("pack.json"))
        try JSONEncoder().encode(LanguagePackRecord(id: "zh-pinyin", version: version, source: .library, sha256: String(repeating: "0", count: 64)))
            .write(to: folders.pack.appendingPathComponent("install.json"))
        return folders
    }

    /// The app's own Lua in `folder` (what the app carries after the change: its two files, no rime-ice script).
    private static func appLua(_ folder: URL, extra: [String: String] = [:]) throws {
        for name in appsOwn { try write("-- \(name): the app's own\n", to: folder.appendingPathComponent(name)) }
        for (name, text) in extra { try write(text, to: folder.appendingPathComponent(name)) }
    }

    private static func isLink(_ url: URL) -> Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil
    }

    private static func linkTarget(_ url: URL) -> String? {
        guard let target = try? FileManager.default.destinationOfSymbolicLink(atPath: url.path) else { return nil }
        let spelled = CorePaths.isSeparator("\\") ? target.replacingOccurrences(of: "\\", with: "/") : target
        return URL(fileURLWithPath: spelled).standardizedFileURL.path
    }

    private static func isFolder(_ url: URL) -> Bool {
        var folder: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &folder) && folder.boolValue
    }

    // MARK: T3: the verifier and the install path

    /// A Chinese pack whose archive has `lua/` (rime-ice's scripts, nested cold_word_drop/, `lunar.db`, the LICENSE)
    /// installs through the library as any download (signed index, sha256), its `lua/` a real folder of its own files.
    @Test(.enabled(if: Available.packArchives, "no language packs on Linux yet"))
    func aChinesePackWithItsLuaInstalls() async throws {
        let lib = TestPackLibrary()
        defer { lib.cleanUp() }
        try lib.serveIndex([lib.publish(try lib.archive(version: "1.1.0", files: Self.packData.merging(Self.packLua) { $1 }), version: "1.1.0")])

        let record = try await lib.library(appVersion: "0.7.7").install(.chinesePinyin)
        #expect(record.version == "1.1.0" && lib.store.installed(.chinesePinyin) == record)
        let folder = lib.store.folder(.chinesePinyin)
        let lua = folder.appendingPathComponent("lua")
        #expect(Self.isFolder(lua) && !Self.isLink(lua), "the pack's lua/ is a folder of its own")
        for (path, text) in Self.packLua {
            let url = folder.appendingPathComponent(path)
            #expect(!Self.isLink(url), "\(path) is the pack's file")
            #expect((try? String(contentsOf: url, encoding: .utf8)) == text, "\(path) installed as the archive has it")
        }
    }

    /// The verifier itself on an unpacked Chinese pack with `lua/`: valid (as the install path calls it).
    @Test func theVerifierLetsAChinesePackCarryLua() throws {
        let folders = try Self.installed(version: "1.1.0", files: Self.packLua)
        defer { try? FileManager.default.removeItem(at: folders.root) }
        try? FileManager.default.removeItem(at: folders.pack.appendingPathComponent("install.json"))
        #expect(throws: Never.self, "a Chinese pack may carry lua/ with *.lua, lunar.db and the LICENSE") {
            try LanguagePackStore.validate(folders.pack, pack: .chinesePinyin)
        }
    }

    /// Everything else stays refused: in `lua/`, any other code (a dylib, a shared object, a shell, Python or JavaScript
    /// file, an app, an executable without an extension), a link, a file `lua/` may not hold (another database); outside
    /// it, a `.lua` anywhere. Nothing is installed, nothing is left behind. The same pack without the extra installs (so
    /// that it is the extra that is refused).
    @Test(.enabled(if: Available.packArchives, "no language packs on Linux yet"))
    func everyOtherKindOfCodeIsStillRefused() async throws {
        let lib = TestPackLibrary()
        defer { lib.cleanUp() }
        let good = Self.packData.merging(Self.packLua) { $1 }

        try lib.serveIndex([lib.publish(try lib.archive(version: "1.1.0", files: good), version: "1.1.0")])
        #expect(try await lib.library(appVersion: "0.7.7").install(.chinesePinyin).version == "1.1.0",
                "the pack with its lua/ installs (the control: what follows is refused for its extra alone)")
        try lib.store.remove(.chinesePinyin)

        let extras: [(String, [String: String], String?)] = [
            ("a dylib in lua/", ["lua/evil.dylib": "\u{CF}\u{FA}\u{ED}\u{FE}"], nil),
            ("a shared object in lua/", ["lua/evil.so": "ELF"], nil),
            ("a shell script in lua/", ["lua/x.sh": "#!/bin/sh\nrm -rf ~\n"], nil),
            ("a Python script in lua/", ["lua/x.py": "import os\n"], nil),
            ("a JavaScript file in lua/", ["lua/x.js": "require('child_process')\n"], nil),
            ("an app in lua/", ["lua/Evil.app/Contents/Info.plist": "<plist/>"], nil),
            ("an executable without an extension in lua/", ["lua/run": "\u{CF}\u{FA}\u{ED}\u{FE}binary"], nil),
            ("another database in lua/", ["lua/other.db": "\u{0}db"], nil),
            ("a link in lua/", [:], "lua/escape.lua"),
            ("a .lua at the pack's top", ["evil.lua": "os.execute('x')"], nil),
            ("a .lua in another folder", ["cn_dicts/evil.lua": "os.execute('x')"], nil),
        ]
        for (what, extra, link) in extras {
            try lib.serveIndex([lib.publish(try lib.archive(version: "1.1.0", files: good.merging(extra) { $1 }, link: link), version: "1.1.0")])
            await #expect(throws: LanguagePackError.self, "\(what) is refused") {
                try await lib.library(appVersion: "0.7.7").install(.chinesePinyin)
            }
            #expect(lib.store.installed(.chinesePinyin) == nil, "\(what): nothing installed")
            let left = (try? FileManager.default.contentsOfDirectory(atPath: lib.store.directory.path)) ?? []
            #expect(left.isEmpty, "\(what): nothing left behind: \(left)")
        }
    }

    /// `lua/` is the Chinese pack's alone: the same folder in the Korean or the Hindi pack is refused (with scripts, or
    /// with only a database), while the Chinese pack may have it.
    @Test func aLuaFolderInAnyOtherPackIsRefused() throws {
        let root = TestScratch.temporary("luapack-other-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let chinese = root.appendingPathComponent("zh-pinyin", isDirectory: true)
        for (path, text) in Self.packData.merging(Self.packLua, uniquingKeysWith: { $1 }) {
            try Self.write(text, to: chinese.appendingPathComponent(path))
        }
        try Self.write(#"{"id":"zh-pinyin","version":"1.1.0"}"#, to: chinese.appendingPathComponent("pack.json"))
        #expect(throws: Never.self, "the Chinese pack may carry lua/") {
            try LanguagePackStore.validate(chinese, pack: .chinesePinyin)
        }

        for pack in [LanguagePack.koreanHangul, .hindiPhonetic] {
            for lua in [["lua/date_translator.lua": "return {}"], ["lua/lunar.db": "\u{0}db"]] {
                let folder = root.appendingPathComponent("\(pack.id)-\(UUID().uuidString)", isDirectory: true)
                try Self.write(#"{"id":"\#(pack.id)","version":"1.0.0"}"#, to: folder.appendingPathComponent("pack.json"))
                for file in pack.requiredFiles where file != "pack.json" { try Self.write("{}", to: folder.appendingPathComponent(file)) }
                #expect(throws: Never.self, "\(pack.id) without lua/ is valid (the control)") {
                    try LanguagePackStore.validate(folder, pack: pack)
                }
                for (path, text) in lua { try Self.write(text, to: folder.appendingPathComponent(path)) }
                #expect(throws: LanguagePackError.self, "\(pack.id) with \(lua.keys.sorted()) is refused") {
                    try LanguagePackStore.validate(folder, pack: pack)
                }
            }
        }
    }

    // MARK: T4: the linker

    /// With a pack that has `lua/`: it stays a real folder, every file of the pack's own stays as it is, and the app's own
    /// two scripts appear in it beside them, each a link to the app's file. Linking again (every engine start) changes
    /// nothing; a moved app is followed.
    @Test func theAppsOwnLuaIsLinkedBesideThePacksScripts() throws {
        let folders = try Self.installed(version: "1.1.0", files: Self.packLua)
        defer { try? FileManager.default.removeItem(at: folders.root) }
        let app = folders.app()
        try Self.appLua(app)

        for _ in 0..<2 { try LuaLinkSeam.linkTheAppsLua(folders.store, from: app) }
        #expect(Self.isFolder(folders.lua) && !Self.isLink(folders.lua), "the pack's lua/ stays a folder, never a link to the app's")
        for (path, text) in Self.packLua {
            let url = folders.pack.appendingPathComponent(path)
            #expect(!Self.isLink(url), "\(path) stays the pack's own file")
            #expect((try? String(contentsOf: url, encoding: .utf8)) == text, "\(path) unchanged")
        }
        for name in Self.appsOwn {
            let url = folders.lua.appendingPathComponent(name)
            #expect(Self.linkTarget(url) == app.appendingPathComponent(name).standardizedFileURL.path, "lua/\(name) links to the app's")
        }
        #expect(folders.store.installed(.chinesePinyin) != nil, "the pack stays installed")

        // The app moved (an update in another place): its files are followed, the pack's still untouched.
        let moved = folders.app("Moved")
        try Self.appLua(moved)
        try LuaLinkSeam.linkTheAppsLua(folders.store, from: moved)
        for name in Self.appsOwn {
            #expect(Self.linkTarget(folders.lua.appendingPathComponent(name)) == moved.appendingPathComponent(name).standardizedFileURL.path,
                    "lua/\(name) follows the moved app")
        }
        #expect((try? String(contentsOf: folders.pack.appendingPathComponent("lua/date_translator.lua"), encoding: .utf8))
                == Self.packLua["lua/date_translator.lua"], "the pack's own script still there")
    }

    /// A file of the pack's own with the name of one of the app's is never replaced: it stays, the app's other one is
    /// linked beside it.
    @Test func aFileOfThePacksOwnIsNeverReplaced() throws {
        let own = "-- the pack's own aux_code.lua\n"
        let folders = try Self.installed(version: "1.1.0", files: Self.packLua.merging(["lua/\(ShapeCode.luaFilter).lua": own]) { $1 })
        defer { try? FileManager.default.removeItem(at: folders.root) }
        let app = folders.app()
        try Self.appLua(app)

        try LuaLinkSeam.linkTheAppsLua(folders.store, from: app)
        let kept = folders.lua.appendingPathComponent("\(ShapeCode.luaFilter).lua")
        #expect(!Self.isLink(kept) && (try? String(contentsOf: kept, encoding: .utf8)) == own, "the pack's own aux_code.lua stays")
        let removed = folders.lua.appendingPathComponent("\(RemovedCandidates.luaFilter).lua")
        #expect(Self.linkTarget(removed) == app.appendingPathComponent(removed.lastPathComponent).standardizedFileURL.path,
                "the app's other script is linked beside it")
    }

    /// A `lua` link left by a 0.7.6/0.7.7 build (to its app's whole `rime-lua`, rime-ice's scripts in it), over pack
    /// 1.0.0 (no `lua/` of its own): removed, the old app's folder untouched; what is there after is a real folder with only
    /// the app's own scripts, linked, or nothing. No rime-ice script is reachable in the pack. The same with the link to
    /// this very app's folder (the new app installed where the old one was: its folder now holds only its own two).
    @Test(arguments: [true, false])
    func anOldLuaLinkIsRemoved(elsewhere: Bool) throws {
        let folders = try Self.installed(version: "1.0.0", files: [:])
        defer { try? FileManager.default.removeItem(at: folders.root) }
        let app = folders.app()
        try Self.appLua(app)
        let old = elsewhere ? folders.app("Old") : app
        let oldFiles = elsewhere ? ["date_translator.lua": "-- rime-ice's, as 0.7.6 bundled it\n", "lunar.db": "\u{0}db",
                                    "cold_word_drop/filter.lua": "-- rime-ice's\n", "LICENSE": "rime-ice's LICENSE\n"] : [:]
        if elsewhere { try Self.appLua(old, extra: oldFiles) }
        try FileManager.default.createSymbolicLink(at: folders.lua, withDestinationURL: old)

        try LuaLinkSeam.linkTheAppsLua(folders.store, from: app)
        #expect(!Self.isLink(folders.lua), "the old lua link is gone")
        for name in oldFiles.keys.sorted() + Self.appsOwn {
            #expect(FileManager.default.fileExists(atPath: old.appendingPathComponent(name).path), "the old app's \(name) is untouched")
        }
        Self.expectOnlyTheAppsOwnOrNothing(folders, app: app)
        #expect(folders.store.installed(.chinesePinyin) != nil, "pack 1.0.0 stays installed")
    }

    /// Pack 1.0.0 with no `lua` at all (and one adopted from an old app's bundle, which drops its `lua/`): the app's own
    /// scripts are linked into a real folder, or nothing is made; never a link to the app's folder.
    @Test func withoutThePacksLuaTheAppsOwnGoIntoARealFolderOrNowhere() throws {
        let folders = try Self.installed(version: "1.0.0", files: [:])
        defer { try? FileManager.default.removeItem(at: folders.root) }
        let app = folders.app()
        try Self.appLua(app)
        try LuaLinkSeam.linkTheAppsLua(folders.store, from: app)
        Self.expectOnlyTheAppsOwnOrNothing(folders, app: app)

        // Adopted from what an old app bundled (Contents/SharedSupport/rime, its lua/ with rime-ice's scripts): without it.
        let adopted = Folders(root: TestScratch.temporary("luapack-adopt-\(UUID().uuidString)", isDirectory: true))
        defer { try? FileManager.default.removeItem(at: adopted.root) }
        let bundled = adopted.root.appendingPathComponent("Old.app/Contents/SharedSupport/rime", isDirectory: true)
        for (path, text) in Self.packData.merging(Self.packLua, uniquingKeysWith: { $1 }) {
            try Self.write(text, to: bundled.appendingPathComponent(path))
        }
        let record = try adopted.store.adopt(.chinesePinyin, from: bundled, version: "1.0.0")
        #expect(record.source == .app)
        #expect(!FileManager.default.fileExists(atPath: adopted.lua.path), "adopt drops the old bundle's lua/")
        let adoptedApp = adopted.app()
        try Self.appLua(adoptedApp)
        try LuaLinkSeam.linkTheAppsLua(adopted.store, from: adoptedApp)
        Self.expectOnlyTheAppsOwnOrNothing(adopted, app: adoptedApp)
    }

    /// The app carries no Lua (`code` nil): the pack's own `lua/` and every file in it stay; links the app made are gone.
    @Test func noAppLuaLeavesThePacksOwn() throws {
        let folders = try Self.installed(version: "1.1.0", files: Self.packLua)
        defer { try? FileManager.default.removeItem(at: folders.root) }
        let app = folders.app()
        try Self.appLua(app)
        try LuaLinkSeam.linkTheAppsLua(folders.store, from: app)
        try LuaLinkSeam.linkTheAppsLua(folders.store, from: nil)
        #expect(Self.isFolder(folders.lua) && !Self.isLink(folders.lua), "the pack's lua/ stays")
        for (path, text) in Self.packLua {
            #expect((try? String(contentsOf: folders.pack.appendingPathComponent(path), encoding: .utf8)) == text, "\(path) stays")
        }
        for name in Self.appsOwn {
            let url = folders.lua.appendingPathComponent(name)
            #expect(!Self.isLink(url) && !FileManager.default.fileExists(atPath: url.path), "lua/\(name), the app's link, is gone")
        }
    }

    /// What linking leaves in a pack without a `lua/` of its own: nothing named `lua`, or a real folder holding only links
    /// to the app's own scripts.
    private static func expectOnlyTheAppsOwnOrNothing(_ folders: Folders, app: URL, sourceLocation: SourceLocation = #_sourceLocation) {
        let lua = folders.lua
        guard (try? FileManager.default.attributesOfItem(atPath: lua.path)) != nil else { return }  // skipped: fine
        #expect(isFolder(lua) && !isLink(lua), "lua is a real folder, not a link", sourceLocation: sourceLocation)
        let names = ((try? FileManager.default.subpathsOfDirectory(atPath: lua.path)) ?? []).sorted()
        #expect(Set(names).isSubset(of: Set(appsOwn)), "only the app's own scripts in lua/: \(names)", sourceLocation: sourceLocation)
        for name in names {
            #expect(linkTarget(lua.appendingPathComponent(name)) == app.appendingPathComponent(name).standardizedFileURL.path,
                    "lua/\(name) links to the app's", sourceLocation: sourceLocation)
        }
    }
}
