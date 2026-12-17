import Foundation
import Testing
@testable import AllInOneIMECore

// Independent acceptance tests for rules 13, 19–21. The only new API used here is the agreed
// Config.writeRewriteStyleMigration(at:). The effective prompt is observed through the provider
// request, since the spec does not name a public preset-prompt property. `presetCommands` is read
// and written as JSON so these tests do not assume a new Swift representation for it.
@Suite(.serialized)
struct AICommandsMigrationAcceptanceTests {
    private func temporary(_ text: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("rewrite-migration-\(UUID().uuidString).json")
        try Data(text.utf8).write(to: url)
        return url
    }

    private func object(_ url: URL) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    private func presetPrompt(_ url: URL) throws -> String? {
        let presets = try object(url)["presetCommands"] as? [String: [String: Any]]
        return presets?["improve"]?["prompt"] as? String
    }

    private func sent(_ config: Config, command: String = "improve", input: String = "plain text",
                      jargon: [JargonEntry] = []) async throws -> QCSent {
        let rig = QCRig(configured: config, jargon: jargon)
        await rig.pick(command)
        await rig.type(input)
        await rig.key(enterKey)
        return try #require(rig.requests.first)
    }

    @Test func rule19_loadingBeforeMigrationAlreadyUsesTheEffectivePrompt() async throws {
        let url = try temporary(#"{"rewriteStyles":["正式","简洁"],"outputLanguages":["en"]}"#)
        defer { try? FileManager.default.removeItem(at: url) }
        let before = try Config.load(from: url)
        let request = try await sent(before)
        let formal = try #require(request.system.range(of: "formal", options: .caseInsensitive))
        let concise = try #require(request.system.range(of: "concise", options: .caseInsensitive))
        #expect(formal.lowerBound < concise.lowerBound)
        #expect(!request.system.contains("STYLE_"))
    }

    /// The styles' lines are written in the interface language (spec rule 19): pinned to English here, which other
    /// tests running alongside may change.
    @Test func rule19_migrationPatchesOnlyStylesAndIsIdempotent() throws {
        try UIText.$scopedLanguage.withValue("en") {
            let source = #"{"rewriteStyles":["正式","简洁"],"appProfiles":{"com.example.editor":{"rewriteStyles":["黑话"],"noAI":true}},"futureTop":{"keep":true},"presetCommands":{"futurePreset":{"prompt":"later"},"improve":{"summary":"My preset","futureField":7}}}"#
            let url = try temporary(source)
            defer { try? FileManager.default.removeItem(at: url) }
            #expect(try Config.writeRewriteStyleMigration(at: url))
            let once = try Data(contentsOf: url)
            let prompt = try #require(try presetPrompt(url))
            #expect(prompt.localizedCaseInsensitiveContains("formal"))
            #expect(prompt.localizedCaseInsensitiveContains("concise"))
            let contents = try object(url)
            #expect(contents["rewriteStyles"] == nil)
            #expect((contents["futureTop"] as? [String: Bool])?["keep"] == true)
            let presets = try #require(contents["presetCommands"] as? [String: [String: Any]])
            #expect(presets["futurePreset"]?["prompt"] as? String == "later")
            #expect(presets["improve"]?["summary"] as? String == "My preset")
            #expect(presets["improve"]?["futureField"] as? Int == 7)
            let profile = try #require((contents["appProfiles"] as? [String: [String: Any]])?["com.example.editor"])
            #expect(profile["rewriteStyles"] as? [String] == ["黑话"])
            #expect(try !Config.writeRewriteStyleMigration(at: url))
            #expect(try Data(contentsOf: url) == once)
        }
    }

    @Test func rule19_defaultAndExplicitPromptDoNotGetAStyleOverride() throws {
        let defaultStyles = try temporary(#"{"rewriteStyles":["润色","简洁","正式"]}"#)
        defer { try? FileManager.default.removeItem(at: defaultStyles) }
        #expect(try Config.writeRewriteStyleMigration(at: defaultStyles))
        #expect(try presetPrompt(defaultStyles) == nil)
        #expect(try object(defaultStyles)["rewriteStyles"] == nil)

        let edited = try temporary(#"{"rewriteStyles":["黑话"],"presetCommands":{"improve":{"prompt":"My own instructions."}}}"#)
        defer { try? FileManager.default.removeItem(at: edited) }
        #expect(try Config.writeRewriteStyleMigration(at: edited))
        #expect(try presetPrompt(edited) == "My own instructions.")
        #expect(try object(edited)["rewriteStyles"] == nil)
    }

    @Test func rule19_emptyAndUnknownStylesCreateNoStyleLines() throws {
        for styles in ["[]", "[\"not-a-style\"]"] {
            let url = try temporary("{\"rewriteStyles\":\(styles)}")
            defer { try? FileManager.default.removeItem(at: url) }
            #expect(try Config.writeRewriteStyleMigration(at: url))
            let prompt = try #require(try presetPrompt(url))
            #expect(!prompt.contains("1.") && !prompt.contains("2.") && !prompt.contains("3."))
        }
    }

    /// Settings' "Restore default" on a prompt migrated from the old styles: the default prompt again, and the old
    /// styles (the jargon one) don't come back. (Was: the file edited by hand and "jargon" looked for in lower case,
    /// which the migrated "Jargon" never matched, and `restorePreset` never called.)
    @Test func rule19_restoreDefaultCannotReviveOldStyles() throws {
        let url = try temporary(#"{"rewriteStyles":["黑话"]}"#)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(try Config.writeRewriteStyleMigration(at: url))
        let migrated = try Config.load(from: url)
        try #require(migrated.improveAsksForJargon, "the premise: the migrated prompt asks for jargon")
        SettingsStore(configURL: url).restorePreset(.improve)
        let restored = try Config.load(from: url)
        let prompt = restored.preset(.improve, language: AICommand.promptLanguage).prompt
        #expect(prompt == PresetCommand.improve.defaultPrompt(language: AICommand.promptLanguage), "\(prompt)")
        #expect(!restored.improveAsksForJargon)
        #expect(prompt.range(of: "jargon", options: .caseInsensitive) == nil && !prompt.contains("黑话"), "\(prompt)")
    }

    @Test func rules13and20_editedTranslateStillGetsTargetsAndJargonRequiresAnExplicitPrompt() async throws {
        let edited = try JSONDecoder().decode(Config.self, from: Data(#"{"presetCommands":{"translate":{"prompt":"Use my vocabulary."},"improve":{"prompt":"Make this clearer."}},"outputLanguages":["en","fr"]}"#.utf8))
        let translated = try await sent(edited, command: "translate", input: "你好")
        #expect(translated.system.contains("Use my vocabulary."))
        #expect(translated.system.lowercased().contains("english") && translated.system.lowercased().contains("french"))
        let terms = [JargonEntry(term: "EXAMPLETERM", meaning: "example meaning")]
        let plain = try await sent(edited, jargon: terms)
        #expect(!plain.body.contains("EXAMPLETERM"))

        let jargonConfig = try JSONDecoder().decode(Config.self, from: Data(#"{"presetCommands":{"improve":{"prompt":"Use JARGON where appropriate."}}}"#.utf8))
        let jargon = try await sent(jargonConfig, jargon: terms)
        #expect(jargon.body.contains("EXAMPLETERM"))
    }

    @Test func rule21_toneFollowsTheAppClassWithLegacyPerAppStylesPresent() throws {
        let config = try JSONDecoder().decode(Config.self, from: Data(#"{"appProfiles":{"com.apple.mail":{"rewriteStyles":["口语"]},"com.tinyspeck.slackmacgap":{"rewriteStyles":["正式"]}}}"#.utf8))
        #expect(TranslateMode.tone(app: "com.apple.mail", config: config) == .formal)
        #expect(TranslateMode.tone(app: "com.tinyspeck.slackmacgap", config: config) == .casual)
        #expect(TranslateMode.tone(app: "com.example.editor", config: config) == .natural)
    }
}
