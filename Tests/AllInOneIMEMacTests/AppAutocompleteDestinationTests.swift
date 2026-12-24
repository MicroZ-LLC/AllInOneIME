import Foundation
import Testing

struct AppAutocompleteDestinationTests {
    static func source(_ name: String) throws -> String {
        try String(contentsOf: StringCatalogTests.root.appendingPathComponent("Sources/AllInOneIME/\(name)"), encoding: .utf8)
    }

    static func part(_ source: String, from start: String, to end: String) -> Substring? {
        guard let from = source.range(of: start), let to = source.range(of: end, range: from.upperBound..<source.endIndex) else {
            return nil
        }
        return source[from.lowerBound..<to.lowerBound]
    }

    @Test func settingsCommonSaysWhereTheTextGoes() throws {
        let text = try Self.source("SettingsWindow.swift")
        let row = try #require(Self.part(text, from: "var autocompleteSection: some View {", to: ".settingsRow(.autocomplete"))
        #expect(!row.contains("model.fastConfig") && row.contains("model.autocompleteConfig") && row.contains("AutocompleteSwitch.destination(fast)"), "\(row)")
    }

    @Test func thisAppMenuHasNoAutocompleteChoice() throws {
        let text = try Self.source("AppProfiles.swift")
        let menu = try #require(Self.part(text, from: "func appMenuItem(", to: "func changeAppProfile("))
        #expect(!menu.contains("autocomplete") && menu.contains("toggleAppNoAI") && menu.contains("setAppSuggestionsInsert"), "\(menu)")
    }
}
