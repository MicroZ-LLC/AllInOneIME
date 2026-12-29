import Foundation
import Testing

struct CustomCommandEditorAcceptanceTests {
    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    @Test func existingEditorExposesAppearanceAndAnInlineTestRun() throws {
        let source = try String(contentsOf: Self.root.appendingPathComponent("Sources/AllInOneIME/CommandEditor.swift"), encoding: .utf8)
        let checks: [(Bool, String)] = [
            (source.contains("@State private var icon"), "icon selection state"),
            (source.contains("@State private var color"), "color selection state"),
            (source.contains("c.icon =") && source.contains("c.color ="), "save the selected icon and color"),
            (source.contains("IconToken"), "show the chosen appearance"),
            (source.contains("searchable") || source.contains("SearchField") || source.contains("searchText"), "search symbols"),
            (source.contains("Emoji") && source.contains("Default"), "Emoji and Default choices"),
            (source.contains("Test run") && source.contains("TextField"), "sample input beside Test run"),
            (source.contains("confirmationDialog") || source.contains("alert("), "confirm an AI test run"),
        ]
        for (present, behavior) in checks { #expect(present, "Missing \(behavior)") }
    }

    @Test func newEditorWordsAreTranslatedInEveryShippedLanguage() throws {
        let app = try Self.strings(in: Self.root.appendingPathComponent("Resources/Localizable.xcstrings"))
        for key in ["Icon", "Color", "Emoji…", "Default", "Test run", "Sample input", "Run"] {
            try Self.expectTranslated(key, in: app)
        }
        let core = try Self.strings(in: CoreCheckout.file("Resources/Localizable.xcstrings"))
        let sends = try Self.expectTranslated("commandTrial.sends", in: core)
        let english = (sends["en"] as? [String: Any])?["stringUnit"] as? [String: String]
        #expect(english?["value"] == "This sends the sample to %@")
    }

    private static func strings(in catalog: URL) throws -> [String: Any] {
        let content = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: catalog)) as? [String: Any])
        return try #require(content["strings"] as? [String: Any])
    }

    @discardableResult
    private static func expectTranslated(_ key: String, in strings: [String: Any]) throws -> [String: Any] {
        let entry = try #require(strings[key] as? [String: Any], "Missing Mac editor string: \(key)")
        let translations = try #require(entry["localizations"] as? [String: Any])
        for language in ["de", "es", "fr", "ja", "ko", "pt-BR", "zh-Hant"] {
            let localized = translations[language] as? [String: Any]
            let unit = localized?["stringUnit"] as? [String: String]
            #expect(unit?["state"] == "translated" && unit?["value"]?.isEmpty == false,
                    "\(key) needs a \(language) translation")
        }
        return translations
    }
}
