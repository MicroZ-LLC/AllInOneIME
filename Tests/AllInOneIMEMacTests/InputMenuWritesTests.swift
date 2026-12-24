import Foundation
import Testing

struct InputMenuWritesTests {
    static func source(_ name: String) throws -> String {
        try String(contentsOf: StringCatalogTests.root.appendingPathComponent("Sources/AllInOneIME/\(name)"), encoding: .utf8)
    }

    static func body(of name: String, in source: String) -> Substring? {
        guard let start = source.range(of: "func \(name)(") else { return nil }
        let lineStart = source[..<start.lowerBound].lastIndex(of: "\n").map { source.index(after: $0) } ?? source.startIndex
        let indent = source[lineStart..<start.lowerBound].prefix { $0 == " " }
        guard let end = source.range(of: "\n\(indent)}\n", range: start.upperBound..<source.endIndex) else { return nil }
        return source[start.lowerBound..<end.upperBound]
    }

    static let writers = [
        ("InputMenu.swift", "setOutputLanguage"),
        ("InputMenu.swift", "setDefaultInput"), ("InputMenu.swift", "setCodingLanguage"),
        ("AppProfiles.swift", "changeAppProfile"), ("AutocompleteOverlay.swift", "write"), ("Suggestions.swift", "toggleSuggestions"),
        ("Suggestions.swift", "markLapsed"), ("Suggestions.swift", "markFollowed"),
    ]

    @Test(arguments: writers)
    func itWritesOnlyWhatItChanged(_ file: String, _ function: String) throws {
        let body = try #require(Self.body(of: function, in: try Self.source(file)), "\(file): \(function)")
        #expect(body.contains("try Config.change"), "\(file): \(function)")
        #expect(!body.contains(".write()"), "\(file): \(function)")
    }

    @Test func noneWritesTheWholeConfig() throws {
        for file in Set(Self.writers.map(\.0)) {
            #expect(!(try Self.source(file)).contains("config.write()"), "\(file)")
        }
    }
}
