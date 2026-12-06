import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// The app's stand-ins for the Lua modules a Chinese pack from before 1.1.0 has no script for (`LuaStandIn`), as
/// `LanguagePackStore.linkCode` places them. librime's side (pinyin types, no Lua error, the module's own script loaded
/// once it is there) is LuaStandInRimeTests and RimeIceLuaStandInsRimeAcceptanceTests.
@Suite(.serialized)
struct LuaStandInTests {
    static let schema = """
        engine:
          processors:
            - lua_processor@*select_character  # 以词定字
            - speller
          segmentors:
            - lua_segmentor@*my.segments
          translators:
            - lua_translator@*date_translator    # lua_translator@*commented_out
            - lua_translator@old_style_function
            - "lua_translator@*quoted"
          filters:
            - lua_filter@*search@radical_pinyin
            - lua_filter@*cold_word_drop.filter
            - lua_filter@*../escape
            - lua_filter@*a/b
            - uniquifier
        # - lua_filter@*commented_out_too
        """

    @Test func theModulesASchemaNamesWithTheirKinds() {
        let found = LuaStandIn.modules(inSchema: Self.schema)
        #expect(found.map(\.module) == ["select_character", "my.segments", "date_translator", "quoted", "search", "cold_word_drop.filter"])
        #expect(found.map(\.kind) == [.processor, .segmentor, .translator, .translator, .filter, .filter])
        #expect(LuaStandIn.paths(of: "cold_word_drop.filter") == ["cold_word_drop/filter.lua", "cold_word_drop/filter/init.lua"])
        #expect(!LuaStandIn.isPlain("..") && !LuaStandIn.isPlain("a..b") && !LuaStandIn.isPlain("") && LuaStandIn.isPlain("a-b.c_d"))
    }

    /// Each stand-in starts with the marker the app knows its own by, takes itself out of Lua's module cache, and names no
    /// license of rime-ice's.
    @Test func theStandInsTexts() {
        for kind in LuaStandIn.allCases {
            #expect(kind.text.hasPrefix(LuaStandIn.marker + ": a Lua \(kind.rawValue)"))
            #expect(kind.text.contains("package.loaded[name] = nil") && kind.text.contains("func = function("))
            #expect(!kind.text.contains("GPL") && !kind.text.contains("General Public"))
        }
        #expect(LuaStandIn.processor.text.contains("return 2"))
        #expect(LuaStandIn.filter.text.contains("yield(cand)"))
    }

    // MARK: Placed by linkCode

    private struct Pack {
        let root = TestScratch.temporary("lua-standin-\(UUID().uuidString)")
        var store: LanguagePackStore { LanguagePackStore(directory: root.appendingPathComponent("packs")) }
        var folder: URL { store.folder(.chinesePinyin) }
        var lua: URL { folder.appendingPathComponent("lua") }
        var app: URL { root.appendingPathComponent("App.app/Contents/SharedSupport/rime-lua") }

        init(schema: String, files: [String: String] = [:]) throws {
            try write(schema, "rime_ice.schema.yaml")
            for (path, text) in files { try write(text, path) }
            for name in LanguagePackStore.appLua { try Self.write("-- the app's \(name)", to: app.appendingPathComponent(name)) }
        }

        func write(_ text: String, _ path: String) throws { try Self.write(text, to: folder.appendingPathComponent(path)) }

        static func write(_ text: String, to url: URL) throws {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url)
        }

        func text(_ path: String) -> String? { try? String(contentsOf: lua.appendingPathComponent(path), encoding: .utf8) }
        func files() -> [String] { ((try? FileManager.default.subpathsOfDirectory(atPath: lua.path)) ?? []).sorted() }
    }

    /// A pack without `lua/`: every module its schemas name gets the stand-in of its kind, nested ones in a folder, beside
    /// the app's own links; linking again changes nothing.
    @Test func aPackWithoutLuaGetsAStandInForEachModule() throws {
        let pack = try Pack(schema: Self.schema)
        defer { try? FileManager.default.removeItem(at: pack.root) }
        try pack.write("engine:\n  translators:\n    - lua_translator@*uuid\n", "double_pinyin_mspy.schema.yaml")
        try pack.store.linkCode(.chinesePinyin, from: pack.app)
        let modules = ["select_character": LuaStandIn.processor, "my/segments": .segmentor, "date_translator": .translator,
                       "quoted": .translator, "search": .filter, "cold_word_drop/filter": .filter, "uuid": .translator]
        for (path, kind) in modules { #expect(pack.text("\(path).lua") == kind.text, "\(path).lua") }
        #expect(pack.files() == (LanguagePackStore.appLua + modules.keys.map { "\($0).lua" } + ["my", "cold_word_drop"]).sorted())
        let written = try FileManager.default.attributesOfItem(atPath: pack.lua.appendingPathComponent("uuid.lua").path)[.modificationDate] as? Date
        try pack.store.linkCode(.chinesePinyin, from: pack.app)
        #expect(try FileManager.default.attributesOfItem(atPath: pack.lua.appendingPathComponent("uuid.lua").path)[.modificationDate] as? Date == written)
        #expect(LanguagePackStore.standIns(in: pack.lua) == modules.keys.map { "\($0).lua" }.sorted())
    }

    /// A pack with its own scripts (rime-ice's, since 1.1.0): none is replaced; only a module it has no script for gets a
    /// stand-in, and one with a folder of its own (`search/init.lua`) or the app's link (`aux_code`) none.
    @Test func thePacksOwnScriptsAreNeverReplaced() throws {
        let own = ["lua/date_translator.lua": "-- rime-ice's date_translator\n", "lua/search/init.lua": "-- search\n",
                   "lua/cold_word_drop/filter.lua": "-- rime-ice's\n", "lua/tiny.lua": "--\n"]
        let schema = Self.schema + "\n        - lua_filter@*\(ShapeCode.luaFilter)\n"
        let pack = try Pack(schema: schema, files: own)
        defer { try? FileManager.default.removeItem(at: pack.root) }
        try pack.store.linkCode(.chinesePinyin, from: pack.app)
        for (path, text) in own { #expect(pack.text(String(path.dropFirst(4))) == text, "\(path) stays the pack's") }
        #expect(LanguagePackStore.standIns(in: pack.lua) == ["my/segments.lua", "quoted.lua", "select_character.lua"])
        #expect(!FileManager.default.fileExists(atPath: pack.lua.appendingPathComponent("search.lua").path))
        #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: pack.lua.appendingPathComponent("\(ShapeCode.luaFilter).lua").path)) != nil)
    }

    /// A stand-in goes once the module has its own script (a folder of its own), or no schema names it, with the folder it
    /// leaves empty; the app's own links stay, and a pack whose schemas name no module ends with only those.
    @Test func aStandInNoLongerWantedGoes() throws {
        let pack = try Pack(schema: Self.schema)
        defer { try? FileManager.default.removeItem(at: pack.root) }
        try pack.store.linkCode(.chinesePinyin, from: pack.app)
        try pack.write("-- search, the pack's own\n", "lua/search/init.lua")
        try pack.store.linkCode(.chinesePinyin, from: pack.app)
        #expect(!FileManager.default.fileExists(atPath: pack.lua.appendingPathComponent("search.lua").path), "the stand-in that hid it is gone")
        #expect(pack.text("search/init.lua") == "-- search, the pack's own\n")

        try pack.write("schema: {}\n", "rime_ice.schema.yaml")
        try pack.store.linkCode(.chinesePinyin, from: pack.app)
        #expect(pack.files() == (LanguagePackStore.appLua + ["search", "search/init.lua"]).sorted())
        try pack.store.linkCode(.chinesePinyin, from: nil)
        #expect(pack.files() == ["search", "search/init.lua"], "the pack's own folder stays")
    }

    /// No `lua/` and no module named: nothing is made (no app Lua either).
    @Test func nothingNamedNothingMade() throws {
        let pack = try Pack(schema: "schema: {}\n")
        defer { try? FileManager.default.removeItem(at: pack.root) }
        try pack.store.linkCode(.chinesePinyin, from: nil)
        #expect((try? FileManager.default.attributesOfItem(atPath: pack.lua.path)) == nil)
    }
}
