import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Reproduction of the misuse; delete this file when the 2-argument overload is removed.

/// The public 2-argument `ShapeCode.patch(schema:sharedData:)` can't be told the characters: it always writes the
/// Simplified patch, so a caller with Taiwan's or Hong Kong's characters that uses it gets Wubi 86's filter after the
/// conversion (`simplifier@traditionalize`), where it reads Traditional glyphs its Simplified table doesn't index.
struct ShapeCodeMisuseRepro {
    @Test func theTwoArgumentPatchIgnoresTraditional() throws {
        let shared = TestScratch.temporary("shape-code-misuse-\(UUID().uuidString)").appendingPathComponent("shared")
        defer { try? FileManager.default.removeItem(at: shared.deletingLastPathComponent()) }
        let fm = FileManager.default
        try fm.createDirectory(at: shared.appendingPathComponent("lua"), withIntermediateDirectories: true)
        try fm.createDirectory(at: shared.appendingPathComponent(ShapeCode.folder), withIntermediateDirectories: true)
        try Data("-- filter".utf8).write(to: shared.appendingPathComponent("lua/\(ShapeCode.luaFilter).lua"))
        try Data("鱼=da\n".utf8).write(to: shared.appendingPathComponent("\(ShapeCode.folder)/\(ShapeCode.wubi86.table).txt"))
        // The conversion (@1) before rime-ice's filter on "`" (@2), as in rime-ice's schemas.
        let schema = """
            schema:
              schema_id: rime_ice
            engine:
              filters:
                - lua_filter@*corrector
                - simplifier@traditionalize
                - lua_filter@*search@radical_pinyin
                - uniquifier
            """

        let twoArgument = try #require(ShapeCode.wubi86.patch(schema: schema, sharedData: shared))
        let simplified = try #require(ShapeCode.wubi86.patch(schema: schema, sharedData: shared, characters: .simplified))
        let taiwan = try #require(ShapeCode.wubi86.patch(schema: schema, sharedData: shared, characters: .taiwan))
        // The 2-argument form is the Simplified patch: the filter in rime-ice's place, after the conversion.
        #expect(twoArgument == simplified)
        #expect(twoArgument.contains("  engine/filters/@2: lua_filter@*aux_code\n"), "\(twoArgument)")
        #expect(!twoArgument.contains("simplifier@traditionalize"), "\(twoArgument)")
        // A Traditional user needs the filter moved before the conversion, which the 2-argument form can't ask for.
        #expect(twoArgument != taiwan)
        #expect(taiwan.contains("  engine/filters/@1: lua_filter@*aux_code\n  engine/filters/@2: simplifier@traditionalize\n"),
                "\(taiwan)")
    }
}
