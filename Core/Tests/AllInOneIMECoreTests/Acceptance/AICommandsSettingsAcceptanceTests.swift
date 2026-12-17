import Foundation
import Testing
@testable import AllInOneIMECore

// Independent acceptance tests for spec rules 1, 4 and 6. Assumption: the Settings document's
// existing `items` field is used for the AI command list; the test finds it by its visible label,
// not by an unagreed field id. Only the document is inspected, so no window or app is launched.
@Suite(.serialized)
struct AICommandsSettingsAcceptanceTests {
    private func document(_ json: String, language: String = "en") throws -> SettingsDocument {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ai-command-settings-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("config.json")
        try Data(json.utf8).write(to: url)
        let store = SettingsStore(configURL: url)
        let library = PluginLibrary(directory: folder.appendingPathComponent("plugins"))
        return UIText.$scopedLanguage.withValue(language) {
            SettingsService(store: store, platform: .mac, library: library).document()
        }
    }

    private func aiList(_ document: SettingsDocument) -> SettingsDocument.Field? {
        document.sections.flatMap(\.fields).first {
            $0.kind == .items && ($0.label.localizedCaseInsensitiveContains("AI commands") || $0.label.contains("AI 命令"))
        }
    }

    @Test func rule6_presetsComeBeforeUserPromptsAndRunCommandsStayOnCommandsPage() throws {
        let json = #"{"uiLanguage":"en","customCommands":[{"name":"brief","type":"prompt","prompt":"Make it brief."},{"name":"shout","type":"run","argv":["echo","{input}"]}]}"#
        let page = try document(json)
        let list = try #require(aiList(page))
        let titles = (list.items ?? []).map(\.title).map { $0.lowercased() }
        let improve = try #require(titles.firstIndex { $0.contains("improve") })
        let translate = try #require(titles.firstIndex { $0.contains("translate") })
        let brief = try #require(titles.firstIndex { $0.contains("brief") })
        #expect(improve < translate && translate < brief)
        #expect(!titles.contains { $0.contains("shout") })
        let commands = page.sections.first { $0.id == "commands" }
        let commandTitles = commands?.fields.flatMap { $0.items ?? [] }.map(\.title).map { $0.lowercased() } ?? []
        #expect(commandTitles.contains { $0.contains("shout") })
        #expect(!commandTitles.contains { $0.contains("brief") })
        #expect(list.actions?.contains("add") == true)
    }

    @Test func rules4and6_deletedPresetCanBeAddedBackAndEditedOneCanBeRestored() throws {
        let json = #"{"uiLanguage":"en","presetCommands":{"improve":{"deleted":true},"translate":{"name":"convertit","prompt":"Translate clearly."}}}"#
        let page = try document(json)
        let items = try #require(aiList(page)?.items)
        let deleted = try #require(items.first { $0.title.localizedCaseInsensitiveContains("improve") })
        let edited = try #require(items.first { $0.title.localizedCaseInsensitiveContains("convertit") })
        #expect((deleted.actions ?? []).contains { $0.localizedCaseInsensitiveContains("add") || $0.localizedCaseInsensitiveContains("restore") })
        #expect((edited.actions ?? []).contains { $0.localizedCaseInsensitiveContains("restore") })
    }

    @Test func rule6_listLabelIsLocalizedAndOldStyleControlIsGone() throws {
        for (language, expected) in [("en", "AI commands"), ("zh-Hans", "AI 命令")] {
            let page = try document(#"{"uiLanguage":"\#(language)"}"#, language: language)
            #expect(aiList(page)?.label.localizedCaseInsensitiveContains(expected) == true)
            #expect(page.field("rewriteStyles") == nil)
            #expect(!page.sections.flatMap(\.fields).contains { $0.label == "Rewrite styles" || $0.label == "改写风格" })
        }
    }
}
