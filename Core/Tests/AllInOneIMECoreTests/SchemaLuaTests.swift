import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// A schema's Lua entries left out of it by its patch when the pack hasn't their scripts (`SchemaLua`: a Chinese pack from
/// before 1.1.0, without rime-ice's `lua/`). librime on rime-ice's real schemas: `LuaInChinesePackRimeAcceptanceTests`.
struct SchemaLuaTests {
    static let schema = """
        schema:
          schema_id: rime_ice
        engine:
          processors:
            - lua_processor@*select_character  # 以词定字
            - ascii_composer
          segmentors:
            - abc_segmentor
          translators:
            - script_translator
            - lua_translator@*date_translator
            # - lua_translator@*commented_out
            - lua_translator@*cold_word_drop.filter
          filters:
            - lua_filter@*search@radical_pinyin
            - uniquifier
        date_translator:
          date: rq
        """

    private func shared(_ scripts: [String]) throws -> URL {
        let shared = TestScratch.temporary("schema-lua-\(UUID().uuidString)", isDirectory: true)
        for script in scripts {
            let url = shared.appendingPathComponent(script)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("-- \(script)".utf8).write(to: url)
        }
        try FileManager.default.createDirectory(at: shared, withIntermediateDirectories: true)
        return shared
    }

    @Test func theEngineListsAndTheScriptsTheirEntriesNeed() {
        let engine = SchemaLua.engine(ofSchema: Self.schema)
        #expect(engine["processors"] == ["lua_processor@*select_character", "ascii_composer"])
        #expect(engine["translators"] == ["script_translator", "lua_translator@*date_translator", "lua_translator@*cold_word_drop.filter"])
        #expect(SchemaLua.scripts(of: "lua_filter@*search@radical_pinyin") == ["lua/search.lua", "lua/search/init.lua"])
        #expect(SchemaLua.scripts(of: "lua_translator@*cold_word_drop.filter")?.first == "lua/cold_word_drop/filter.lua")
        #expect(SchemaLua.scripts(of: "lua_filter@old_style") == ["rime.lua"])
        #expect(SchemaLua.scripts(of: "simplifier@traditionalize") == nil)
    }

    /// The pack with rime-ice's scripts (1.1.0): nothing to leave out, the schema as it is.
    @Test func everyScriptThereLeavesTheSchemaAsItIs() throws {
        let shared = try shared(["lua/select_character.lua", "lua/date_translator.lua", "lua/cold_word_drop/filter.lua", "lua/search.lua"])
        defer { try? FileManager.default.removeItem(at: shared) }
        #expect(SchemaLua.patch(schema: Self.schema, sharedData: shared) == nil)
        #expect(SchemaLua.withMissingLeftOut(nil, schema: Self.schema, sharedData: shared) == nil)
        #expect(SchemaLua.withMissingLeftOut("x\npatch:\n  a: 1\n", schema: Self.schema, sharedData: shared) == "x\npatch:\n  a: 1\n")
    }

    /// A pack from before (only the app's own scripts in its `lua/`): each list with a missing script replaced whole by
    /// what is left (a filter by `uniquifier` in its place), first in the patch; a list with none left as it is.
    @Test func whatIsMissingIsLeftOutFirstInThePatch() throws {
        let shared = try shared(["lua/aux_code.lua", "lua/search/init.lua"])
        defer { try? FileManager.default.removeItem(at: shared) }
        let lines = try #require(SchemaLua.patch(schema: Self.schema, sharedData: shared))
        #expect(lines.contains("  engine/processors: [ ascii_composer ]\n"))
        #expect(lines.contains("  engine/translators: [ script_translator ]\n"))
        #expect(!lines.contains("engine/filters") && !lines.contains("engine/segmentors"), "\(lines)")
        let gone = try self.shared(["lua/aux_code.lua"])
        defer { try? FileManager.default.removeItem(at: gone) }
        #expect(SchemaLua.patch(schema: Self.schema, sharedData: gone)?.contains("  engine/filters: [ uniquifier, uniquifier ]\n") == true)
        let patched = try #require(SchemaLua.withMissingLeftOut(FuzzyPinyin.marker + "\npatch:\n  engine/filters/+:\n    - x\n",
                                                                schema: Self.schema, sharedData: shared))
        #expect(patched.hasPrefix(FuzzyPinyin.marker + "\npatch:\n" + lines), "\(patched)")
        #expect(patched.hasSuffix("  engine/filters/+:\n    - x\n"))
        // No patch: one of them alone, this app's (its first line).
        #expect(SchemaLua.withMissingLeftOut(nil, schema: Self.schema, sharedData: shared) == FuzzyPinyin.marker + "\npatch:\n" + lines)
    }
}
