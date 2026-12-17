import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for the UI cleanup of 0.7.9, round 1, requirement R9 ("@improve also translates" leaves Settings;
// decided by the owner), the core's side, written from the spec (aio-notes/cleanup079/SPEC-r1.md, R9) by a separate agent
// (AGENTS.md rule 11): the implementer never edits this file; if a test looks wrong, say so in the PR.
//
// Option A, decided: the config key `improveTranslates` stays read and written and keeps its effect; its switch leaves
// Settings and the input menu; a config with it on shows a Restore Default row in its place, one with it off nothing.
//
//   R9.4  The core's settings document (`SettingsSchema.writing()`, section "writing", the one Windows' window draws, and
//         the Mac's flavor of it) has the `improveTranslates` field only while the value is true: off (the default, or
//         false in the file), no field, on either platform, in English and Chinese. On, the field is there as today (its
//         label "@improve also translates" / "@improve 同时翻译", the Magic key in place of "@"), and setting it to
//         false writes false (the row's Restore Default); then the field is gone.
//   R9.5  With the value true, `@improve` behaves as in 0.7.8: it does both (`WritingMode`), its conversation's title names
//         the languages ("@improve · Translate into Japanese"), its waiting line is "Translating…".
//   R9.6  With the value false, the two commands typed together still give both, either way round.
// Must not change: the key read from and written to the config file (Settings075Tests.theMovedAndRemovedKeysRoundTrip),
// synced by iCloud (`ICloudSync.settingsKeys`).
// The Mac window's switch, its Restore Default row and the input menu are the Mac shell's:
// Tests/AllInOneIMEMacTests/Acceptance/Cleanup079SettingsTextMacAcceptanceTests.swift.
struct Cleanup079ImproveTranslatesAcceptanceTests {
    typealias Field = SettingsDocument.Field

    static let languages = ["en", "zh-Hans"]

    /// A settings service on a config file of its own (`json`); keys in memory.
    func service(_ json: String, platform: SettingsPlatform) throws -> (SettingsService, URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cleanup079-improve-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("config.json")
        try Data(json.utf8).write(to: url)
        let library = PluginLibrary(directory: folder.appendingPathComponent("plugins", isDirectory: true))
        return (SettingsService(store: SettingsStore(configURL: url), platform: platform, library: library, secrets: .inMemory()), url)
    }

    static func config(_ language: String, _ rest: String) -> String {
        #"{"uiLanguage": "\#(language)", "provider": "anthropic", "inputLanguages": ["zh", "en"]"# + (rest.isEmpty ? "" : ", " + rest) + "}"
    }

    static func allFields(_ document: SettingsDocument) -> [Field] {
        func all(_ fields: [Field]) -> [Field] {
            fields.flatMap { field in [field] + (field.items ?? []).flatMap { all($0.fields ?? []) } }
        }
        return document.sections.flatMap { all($0.fields) }
    }

    // MARK: - R9.4 The document has the switch only while it is on

    @Test(arguments: [SettingsPlatform.mac, .windows])
    func offTheDocumentHasNoImproveTranslatesField(platform: SettingsPlatform) async throws {
        for language in Self.languages {
            for rest in ["", #""improveTranslates": false"#] {
                let (service, url) = try service(Self.config(language, rest), platform: platform)
                defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
                let document = await withInterfaceLanguage(language) { service.document() }
                let left = Self.allFields(document).filter { $0.id == "improveTranslates" }
                #expect(left.isEmpty, "\(platform), \(language), \(rest.isEmpty ? "no key" : rest): \(left.map(\.label))")
                // Must not change: the section keeps its other rows.
                let writing = document.sections.first { $0.id == "writing" }
                #expect(writing?.fields.contains { $0.id == "outputLanguages" } == true, "\(platform), \(language): \(writing?.fields.map(\.id) ?? [])")
            }
        }
    }

    @Test(arguments: [SettingsPlatform.mac, .windows])
    func onTheFieldShowsAndRestoringTheDefaultTakesItAway(platform: SettingsPlatform) async throws {
        for (language, label) in [("en", "@improve also translates"), ("zh-Hans", "@improve 同时翻译")] {
            let (service, url) = try service(Self.config(language, #""improveTranslates": true"#), platform: platform)
            defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
            let document = await withInterfaceLanguage(language) { service.document() }
            let writing = try #require(document.sections.first { $0.id == "writing" }, "\(platform), \(language): no writing section")
            let field = try #require(writing.fields.first { $0.id == "improveTranslates" }, "\(platform), \(language): on, no field")
            #expect(field.kind == .toggle && field.value == .bool(true) && field.label == label, "\(platform), \(language): \(field)")
            let set = await withInterfaceLanguage(language) { service.set("improveTranslates", to: .bool(false)) }
            #expect((try? set.get()) != nil, "\(platform), \(language): \(set)")
            #expect(try Config.load(from: url).improveTranslates == false)
            let json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
            #expect(json["improveTranslates"] as? Bool == false || json["improveTranslates"] == nil, "\(json)")
            let after = await withInterfaceLanguage(language) { service.document() }
            #expect(after.field("improveTranslates") == nil, "\(platform), \(language): the field stays after Restore Default")
        }
    }

    /// Must not change: on, the label names the command with the Magic key.
    @Test func onTheLabelNamesTheCommandWithTheMagicKey() async throws {
        let (service, url) = try service(Self.config("en", #""improveTranslates": true, "commandTrigger": "~""#), platform: .mac)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let document = await withInterfaceLanguage("en") { service.document() }
        #expect(document.field("improveTranslates")?.label == "~improve also translates", "\(String(describing: document.field("improveTranslates")))")
    }

    // MARK: - Must not change: the key itself

    @Test func theKeyIsStillReadWrittenAndSynced() throws {
        let on = try JSONDecoder().decode(Config.self, from: Data(#"{"improveTranslates": true}"#.utf8))
        #expect(on.improveTranslates)
        let written = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(on)) as? [String: Any])
        #expect(written["improveTranslates"] as? Bool == true)
        #expect(try JSONDecoder().decode(Config.self, from: Data("{}".utf8)).improveTranslates == false)
        #expect(ICloudSync.settingsKeys.contains("improveTranslates"))
    }

    // MARK: - R9.5 On, @improve does both, as in 0.7.8

    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")

    /// "@improve" Tab "hello" ⏎: its round 1 asked, not answered yet.
    func improveAsked() -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.setInputMode(.english)
        c.commands = Command.catalog([])
        _ = c.handleKeyDown(at)
        for ch in "improve" { _ = c.handleKeyDown(k(String(ch))) }
        _ = c.handleKeyDown(tab)
        for ch in "hello" { _ = c.handleKeyDown(k(String(ch))) }
        _ = c.handleKeyDown(enterKey)
        return c
    }

    func presenter(improveTranslates: Bool) -> PanelPresenter {
        var config = Config.default
        config.setOrder([OutputLanguage("ja")])
        config.improveTranslates = improveTranslates
        return PanelPresenter(config: config, language: "en", terms: .mac)
    }

    @Test func onImproveAloneTranslatesToo() throws {
        let c = improveAsked()
        try #require(c.isAIChat, "the premise: @improve's conversation, asked: \(c.draft)")
        let on = presenter(improveTranslates: true).model(for: c)
        #expect(on.chat?.title == "@improve · Translate into Japanese", "\(String(describing: on.chat?.title))")
        #expect(on.status == .loading("Translating…"), "\(on.status)")
        let off = presenter(improveTranslates: false).model(for: c)
        #expect(off.chat?.title == "@improve · Polish", "\(String(describing: off.chat?.title))")
        #expect(off.status == .loading("Polishing…"), "\(off.status)")
        let improve = Command.improve
        #expect(WritingMode.parse(improve, "hello", improveTranslates: true) == (.both, "hello"))
        #expect(WritingMode.parse(improve, "hello", improveTranslates: false) == (.improve, "hello"))
    }

    // MARK: - R9.6 Off, the two commands together still do both

    @Test func offTheTwoCommandsTogetherStillGiveBoth() {
        #expect(WritingMode.parse(Command.improve, "@translate 你好") == (.both, "你好"))
        #expect(WritingMode.parse(Command.translate, "@improve 你好") == (.both, "你好"))
        #expect(WritingMode.parse(Command.improve, "@translate 你好", improveTranslates: false) == (.both, "你好"))
        #expect(WritingMode.parse(Command.translate, "@improve 你好", improveTranslates: false) == (.both, "你好"))
    }
}
