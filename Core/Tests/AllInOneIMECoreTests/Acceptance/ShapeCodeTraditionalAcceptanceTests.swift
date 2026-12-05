import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// Shape codes with Traditional output (`ShapeCode.patch(schema:sharedData:characters:)`): Wubi 86's and Xiaohe's tables
/// index Simplified glyphs, so with Taiwan's or Hong Kong's characters their filter runs before the schema's conversion
/// (`simplifier@traditionalize`), which then turns the filtered candidates Traditional. Moqi and Cangjie look up the shown
/// Traditional glyph, so their filter stays where rime-ice's filter on "`" was. With Simplified characters every table's
/// filter takes rime-ice's place, or comes after the others when the schema has none.
struct ShapeCodeTraditionalAcceptanceTests {
    static let corrector = "lua_filter@*corrector"
    static let conversion = "simplifier@traditionalize"
    static let radical = "lua_filter@*search@radical_pinyin"
    static let between = "simplifier@emoji"
    static let uniquifier = "uniquifier"
    static let filter = "lua_filter@*aux_code"

    /// The schema's filters as rime-ice writes them: [corrector, conversion, rime-ice's filter on "`", uniquifier].
    static let rimeIce = [corrector, conversion, radical, uniquifier]

    /// A schema with these filters (`engine/filters`), in this order.
    static func schema(_ filters: [String]) -> String {
        "schema:\n  schema_id: rime_ice\nengine:\n  filters:\n"
            + filters.map { "    - \($0)\n" }.joined()
            + "key_binder:\n  search: \"`\"\n"
    }

    /// A shared data folder with the filter's script and every table in `aux_code/`.
    private func shared() throws -> URL {
        let shared = TestScratch.temporary("shape-code-traditional-\(UUID().uuidString)").appendingPathComponent("shared")
        let fm = FileManager.default
        try fm.createDirectory(at: shared.appendingPathComponent("lua"), withIntermediateDirectories: true)
        try fm.createDirectory(at: shared.appendingPathComponent(ShapeCode.folder), withIntermediateDirectories: true)
        try Data("-- filter".utf8).write(to: shared.appendingPathComponent("lua/\(ShapeCode.luaFilter).lua"))
        for code in ShapeCode.allCases {
            try Data("鱼=da\n".utf8).write(to: shared.appendingPathComponent("\(ShapeCode.folder)/\(code.table).txt"))
        }
        return shared
    }

    /// The patch's lines that place filters (`engine/filters/...`), in order.
    private func filterLines(_ code: ShapeCode, _ filters: [String], _ characters: ChineseCharacters) throws -> [String] {
        let shared = try shared()
        defer { try? FileManager.default.removeItem(at: shared.deletingLastPathComponent()) }
        let patch = try #require(code.patch(schema: Self.schema(filters), sharedData: shared, characters: characters))
        // The table and the trigger are set whatever the order.
        #expect(patch.contains("  aux_code/dictionary: \(code.table)\n  aux_code/learn_trigger: \"`\"\n"), "\(patch)")
        return patch.split(separator: "\n").map(String.init).filter { $0.contains("engine/filters/") }
    }

    static let traditional: [ChineseCharacters] = [.taiwan, .hongkong]
    static let simplifiedIndexed: [ShapeCode] = [.wubi86, .flypy]
    static let traditionalIndexed: [ShapeCode] = [.moqi, .cangjie]

    // MARK: 1. Simplified characters: in rime-ice's place, whatever the table

    @Test(arguments: ShapeCode.allCases)
    func simplifiedTakesRimeIcesPlace(code: ShapeCode) throws {
        #expect(try filterLines(code, Self.rimeIce, .simplified) == ["  engine/filters/@2: \(Self.filter)"])
        // Another position of rime-ice's filter: its own index, nothing moved even with the conversion before it.
        let later = [Self.corrector, Self.conversion, Self.between, Self.radical, Self.uniquifier]
        #expect(try filterLines(code, later, .simplified) == ["  engine/filters/@3: \(Self.filter)"])
    }

    @Test(arguments: ShapeCode.allCases)
    func simplifiedWithoutRimeIcesFilterComesAfterTheOthers(code: ShapeCode) throws {
        let filters = [Self.corrector, Self.conversion, Self.uniquifier]
        #expect(try filterLines(code, filters, .simplified) == ["  engine/filters/@next: \(Self.filter)"])
    }

    // MARK: 2. Traditional, Wubi 86 or Xiaohe, conversion before rime-ice's filter: the filter moves before the conversion

    @Test(arguments: Self.simplifiedIndexed, Self.traditional)
    func traditionalFiltersBeforeTheConversion(code: ShapeCode, characters: ChineseCharacters) throws {
        // Nothing between the conversion (@1) and rime-ice's filter (@2).
        #expect(try filterLines(code, Self.rimeIce, characters) == [
            "  engine/filters/@1: \(Self.filter)",
            "  engine/filters/@2: \(Self.conversion)",
        ])
    }

    @Test(arguments: Self.simplifiedIndexed, Self.traditional)
    func traditionalShiftsTheFiltersBetweenOneSlot(code: ShapeCode, characters: ChineseCharacters) throws {
        // One filter between the conversion (@1) and rime-ice's filter (@3): it moves one slot down with the conversion.
        let filters = [Self.corrector, Self.conversion, Self.between, Self.radical, Self.uniquifier]
        #expect(try filterLines(code, filters, characters) == [
            "  engine/filters/@1: \(Self.filter)",
            "  engine/filters/@2: \(Self.conversion)",
            "  engine/filters/@3: \(Self.between)",
        ])
    }

    @Test(arguments: Self.simplifiedIndexed, Self.traditional)
    func traditionalWithTheConversionFirst(code: ShapeCode, characters: ChineseCharacters) throws {
        // The conversion at @0, rime-ice's filter at @1.
        #expect(try filterLines(code, [Self.conversion, Self.radical], characters) == [
            "  engine/filters/@0: \(Self.filter)",
            "  engine/filters/@1: \(Self.conversion)",
        ])
    }

    // MARK: 3. Traditional, Wubi 86 or Xiaohe, a conversion but no rime-ice filter: inserted before the conversion

    @Test(arguments: Self.simplifiedIndexed, Self.traditional)
    func traditionalWithoutRimeIcesFilterInsertsBeforeTheConversion(code: ShapeCode, characters: ChineseCharacters) throws {
        let filters = [Self.corrector, Self.conversion, Self.uniquifier]
        #expect(try filterLines(code, filters, characters) == ["  \"engine/filters/@before 1\": \(Self.filter)"])
        let first = [Self.conversion, Self.uniquifier]
        #expect(try filterLines(code, first, characters) == ["  \"engine/filters/@before 0\": \(Self.filter)"])
    }

    // MARK: 4. The fallbacks: in rime-ice's place, or after the others

    @Test(arguments: Self.traditionalIndexed, Self.traditional)
    func moqiAndCangjieNeverReorder(code: ShapeCode, characters: ChineseCharacters) throws {
        #expect(try filterLines(code, Self.rimeIce, characters) == ["  engine/filters/@2: \(Self.filter)"])
        let between = [Self.corrector, Self.conversion, Self.between, Self.radical, Self.uniquifier]
        #expect(try filterLines(code, between, characters) == ["  engine/filters/@3: \(Self.filter)"])
        let noRadical = [Self.corrector, Self.conversion, Self.uniquifier]
        #expect(try filterLines(code, noRadical, characters) == ["  engine/filters/@next: \(Self.filter)"])
        // Their whole patch is the Simplified one.
        let shared = try shared()
        defer { try? FileManager.default.removeItem(at: shared.deletingLastPathComponent()) }
        let schema = Self.schema(Self.rimeIce)
        #expect(code.patch(schema: schema, sharedData: shared, characters: characters)
            == code.patch(schema: schema, sharedData: shared, characters: .simplified))
    }

    @Test(arguments: Self.simplifiedIndexed, Self.traditional)
    func traditionalWithoutAConversionStaysInPlace(code: ShapeCode, characters: ChineseCharacters) throws {
        // No `simplifier@traditionalize` in the schema: nothing to move before.
        #expect(try filterLines(code, [Self.corrector, Self.radical, Self.uniquifier], characters)
            == ["  engine/filters/@1: \(Self.filter)"])
        #expect(try filterLines(code, [Self.corrector, Self.uniquifier], characters)
            == ["  engine/filters/@next: \(Self.filter)"])
    }

    @Test(arguments: Self.simplifiedIndexed, Self.traditional)
    func traditionalWithTheConversionAfterRimeIcesFilterStaysInPlace(code: ShapeCode, characters: ChineseCharacters) throws {
        // rime-ice's filter (@1) already runs before the conversion (@2): replaced where it is.
        let filters = [Self.corrector, Self.radical, Self.conversion, Self.uniquifier]
        #expect(try filterLines(code, filters, characters) == ["  engine/filters/@1: \(Self.filter)"])
        let between = [Self.corrector, Self.radical, Self.between, Self.conversion, Self.uniquifier]
        #expect(try filterLines(code, between, characters) == ["  engine/filters/@1: \(Self.filter)"])
    }

    // MARK: 5. Taiwan's and Hong Kong's characters: the same patch

    @Test(arguments: ShapeCode.allCases)
    func taiwanAndHongKongPatchTheSame(code: ShapeCode) throws {
        let shared = try shared()
        defer { try? FileManager.default.removeItem(at: shared.deletingLastPathComponent()) }
        let schemas = [
            Self.rimeIce,
            [Self.corrector, Self.conversion, Self.between, Self.radical, Self.uniquifier],
            [Self.corrector, Self.conversion, Self.uniquifier],
            [Self.corrector, Self.radical, Self.uniquifier],
            [Self.corrector, Self.radical, Self.conversion, Self.uniquifier],
        ].map(Self.schema)
        for schema in schemas {
            let taiwan = try #require(code.patch(schema: schema, sharedData: shared, characters: .taiwan))
            #expect(taiwan == code.patch(schema: schema, sharedData: shared, characters: .hongkong), "\(schema)")
        }
    }
}
