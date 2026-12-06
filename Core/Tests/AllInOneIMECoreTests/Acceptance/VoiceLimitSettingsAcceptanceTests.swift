import Foundation
import Testing
@testable import AllInOneIMECore

// Independent acceptance tests for the setting of a hands-free recording's total length limit (the owner, 2026-12-05),
// `voiceLimitMinutes`, written from the specification only (what the limit does: VoiceLimitAcceptanceTests.swift). The
// points, as each test names them:
// M10. The settings document (`SettingsService.document`): `voiceLimitMinutes` comes after the voice switch
//      (`voiceInput`), only while voice input is on, only on the Mac; its choices are 1, 5, 10, 30 and 60 minutes;
//      setting 7 is refused, setting 30 is written to the file; a file's 15 shows among the choices, its 90 as 60.
// M11. The config file holds the key only when it isn't 10, with the value clamped to 1…60.
// M12. Sync, as `voiceInputOn`: whole numbers 1 to 60 come in from iCloud, others are refused; the key removed means
//      10. The AI assistant (@config) can't change it: refused as a setting it may not change, not as an unknown key.
// The sync rig (`ICA`, `ICAWorld`, `ICAMac`) is ICloudSyncAcceptanceTests.swift's, the assistant's (`AIC`)
// AIConfigAcceptanceTests.swift's.

@Suite("Voice input hands-free: the length limit's setting", MemorySecrets())
struct VoiceLimitSettingsAcceptanceTests {
    typealias Field = SettingsDocument.Field

    /// The minutes Settings offers.
    static let offered: [AIConfig.JSONValue] = [1, 5, 10, 30, 60].map { .number(Double($0)) }

    /// A folder of its own, removed when the test is done with it (`remove`).
    static func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("voice-limit-settings-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// A settings service on a config file of its own holding `json`'s members (the interface in `language`, Chinese
    /// and English typed), its plugins in its own folder.
    static func service(_ json: String, language: String = "en",
                        platform: SettingsPlatform = .mac) throws -> (SettingsService, URL) {
        let folder = try folder()
        let url = folder.appendingPathComponent("config.json")
        let members = [#""uiLanguage": "\#(language)""#, #""inputLanguages": ["zh", "en"]"#] + (json.isEmpty ? [] : [json])
        try Data("{\(members.joined(separator: ", "))}".utf8).write(to: url)
        let library = PluginLibrary(directory: folder.appendingPathComponent("plugins", isDirectory: true))
        return (SettingsService(store: SettingsStore(configURL: url), platform: platform, library: library), url)
    }

    static func remove(_ url: URL) { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    /// The config file's keys, as written.
    static func fileKeys(_ url: URL) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    /// The file's `voiceLimitMinutes` as a whole number; nil when the file doesn't hold the key.
    static func fileLimit(_ url: URL) throws -> Int? {
        try (fileKeys(url)["voiceLimitMinutes"] as? NSNumber)?.intValue
    }

    static func hasKey(_ url: URL) throws -> Bool { try fileKeys(url)["voiceLimitMinutes"] != nil }

    /// The config file as written, for a message.
    static func text(_ url: URL) -> String { (try? String(contentsOf: url, encoding: .utf8)) ?? "<no file>" }
}

// MARK: - M10 — Settings

extension VoiceLimitSettingsAcceptanceTests {
    /// Voice input on, on the Mac: the limit is a choice of minutes right after the voice switch, in its section, 10 by
    /// default, the choices 1, 5, 10, 30 and 60.
    @Test(arguments: ["en", "zh-Hans"])
    func onTheMacWithVoiceOnTheLimitComesAfterTheVoiceSwitch(_ language: String) async throws {
        let (service, url) = try Self.service(#""voiceInputOn": true"#, language: language)
        defer { Self.remove(url) }
        let document = await withInterfaceLanguage(language) { service.document() }
        let section = try #require(document.sections.first { $0.fields.contains { $0.id == "voiceInput" } },
                                   "no voice switch")
        let ids = section.fields.map(\.id)
        let switchAt = try #require(ids.firstIndex(of: "voiceInput"))
        let limitAt = try #require(ids.firstIndex(of: "voiceLimitMinutes"), "not in the voice switch's section: \(ids)")
        #expect(limitAt > switchAt, "\(ids)")
        let field = section.fields[limitAt]
        #expect(field.kind == .choice, "\(field.kind)")
        #expect(field.value == .number(10), "\(String(describing: field.value))")
        #expect(field.choices?.map(\.value) == Self.offered, "\(String(describing: field.choices))")
        #expect(field.readOnly != true)
        #expect(!field.label.isEmpty && field.choices?.allSatisfy { !$0.label.isEmpty } == true)
        #expect(document.sections.flatMap(\.fields).filter { $0.id == "voiceLimitMinutes" }.count == 1)
    }

    /// Voice input off (set so, or by default), or the document made for Windows: no limit.
    @Test(arguments: [#""voiceInputOn": false"#, "", #""voiceInputOn": true"#], [SettingsPlatform.mac, .windows])
    func theLimitIsThereOnlyWhileVoiceIsOnAndOnlyOnTheMac(_ voice: String, _ platform: SettingsPlatform) async throws {
        for limit in ["", #""voiceLimitMinutes": 30"#] {
            let json = [voice, limit].filter { !$0.isEmpty }.joined(separator: ", ")
            let (service, url) = try Self.service(json, platform: platform)
            defer { Self.remove(url) }
            let document = await withInterfaceLanguage("en") { service.document() }
            let shown = document.field("voiceLimitMinutes") != nil
            #expect(shown == (platform == .mac && voice.hasSuffix("true")), "\(json), \(platform): shown \(shown)")
        }
    }

    /// The field set to a value not offered (7, and those outside 1…60): refused, the file as it was.
    @Test(arguments: [7.0, 0, 61, 2.5])
    func aValueNotOfferedIsRefused(_ minutes: Double) async throws {
        let (service, url) = try Self.service(#""voiceInputOn": true"#)
        defer { Self.remove(url) }
        let before = try Data(contentsOf: url)
        let set = await withInterfaceLanguage("en") { service.set("voiceLimitMinutes", to: .number(minutes)) }
        #expect((try? set.get()) == nil, "\(minutes) was taken")
        #expect(try Data(contentsOf: url) == before, "\(minutes): the file changed")
        #expect(try Config.load(from: url).voiceLimit == 600)
        let document = await withInterfaceLanguage("en") { service.document() }
        #expect(document.field("voiceLimitMinutes")?.value == .number(10))
    }

    /// 30 set: written to the file, the document showing it; 10 set again: the key leaves the file (M11).
    @Test func thirtySetIsWrittenToTheFile() async throws {
        let (service, url) = try Self.service(#""voiceInputOn": true"#)
        defer { Self.remove(url) }
        let set = await withInterfaceLanguage("en") { service.set("voiceLimitMinutes", to: .number(30)) }
        #expect((try? set.get()) != nil, "30 refused: \(set)")
        #expect(try Self.fileLimit(url) == 30)
        #expect(try Config.load(from: url).voiceLimit == 1800)
        let document = await withInterfaceLanguage("en") { service.document() }
        #expect(document.field("voiceLimitMinutes")?.value == .number(30))
        let back = await withInterfaceLanguage("en") { service.set("voiceLimitMinutes", to: .number(10)) }
        #expect((try? back.get()) != nil, "10 refused: \(back)")
        #expect(try !Self.hasKey(url), "10 written: \(Self.text(url))")
        #expect(try Config.load(from: url).voiceLimit == 600)
    }

    /// A value set by hand in the file: one within 1…60 that isn't offered (15) shows as the value, among the choices
    /// (the offered ones still there); one past 60 (90) shows as 60.
    @Test func aFileValueShowsAmongTheChoicesOrAsSixty() async throws {
        let (fifteen, fifteenURL) = try Self.service(#""voiceInputOn": true, "voiceLimitMinutes": 15"#)
        defer { Self.remove(fifteenURL) }
        let shown = try #require(await withInterfaceLanguage("en") { fifteen.document() }.field("voiceLimitMinutes"))
        #expect(shown.value == .number(15), "\(String(describing: shown.value))")
        let values = shown.choices?.map(\.value) ?? []
        #expect(values.contains(.number(15)), "\(values)")
        #expect(Self.offered.allSatisfy(values.contains), "\(values)")
        let (ninety, ninetyURL) = try Self.service(#""voiceInputOn": true, "voiceLimitMinutes": 90"#)
        defer { Self.remove(ninetyURL) }
        let capped = try #require(await withInterfaceLanguage("en") { ninety.document() }.field("voiceLimitMinutes"))
        #expect(capped.value == .number(60), "\(String(describing: capped.value))")
        #expect(capped.choices?.map(\.value) == Self.offered, "\(String(describing: capped.choices))")
    }
}

// MARK: - M11 — the config file

extension VoiceLimitSettingsAcceptanceTests {
    /// The config written whole with each limit: the key only when it isn't 10, its value within 1…60.
    @Test(arguments: [(10, nil), (1, 1), (5, 5), (30, 30), (60, 60), (0, 1), (-3, 1), (61, 60), (1000, 60)] as [(Int, Int?)])
    func theFileHoldsTheKeyOnlyWhenItIsNotTenClamped(_ minutes: Int, _ written: Int?) throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("config.json")
        var config = Config.default
        config.voiceLimitMinutes = minutes
        try config.write(to: url)
        #expect(try Self.fileLimit(url) == written, "\(minutes): \(Self.text(url))")
        #expect(try Self.hasKey(url) == (written != nil))
        // A change made outside Settings (`Config.change`) writes it the same.
        let changed = folder.appendingPathComponent("changed.json")
        try Data(#"{"voiceLimitMinutes": 5}"#.utf8).write(to: changed)
        try Config.change(at: changed) { $0.voiceLimitMinutes = minutes }
        #expect(try Self.fileLimit(changed) == written, "\(minutes), changed: \(Self.text(changed))")
    }

    /// A file's value read and the config written whole again: what it acts as, the key only when that isn't 10.
    @Test(arguments: [("90", 60), ("0", 1), ("15", 15), (#""ten""#, nil), ("2.5", nil), ("null", nil), ("10", nil)] as [(String, Int?)])
    func aFilesValueIsWrittenBackAsItActs(_ json: String, _ written: Int?) throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("config.json")
        try Data(#"{"voiceLimitMinutes": \#(json)}"#.utf8).write(to: url)
        let rewritten = folder.appendingPathComponent("rewritten.json")
        try Config.load(from: url).write(to: rewritten)
        #expect(try Self.fileLimit(rewritten) == written, "\(json): \(Self.text(rewritten))")
        #expect(try Self.hasKey(rewritten) == (written != nil), "\(json)")
    }

    /// A config file from before the setting, changed by Settings in another way: it doesn't gain the key.
    @Test func aFileFromBeforeDoesNotGainTheKey() async throws {
        let (service, url) = try Self.service(#""voiceInputOn": true"#)
        defer { Self.remove(url) }
        let set = await withInterfaceLanguage("en") { service.set("voiceInput", to: .bool(false)) }
        #expect((try? set.get()) != nil, "\(set)")
        #expect(try !Self.hasKey(url), "\(Self.text(url))")
    }
}

// MARK: - M12 — sync, and the AI assistant

extension VoiceLimitSettingsAcceptanceTests {
    /// Synced as voice input's switch is: under the same category, and with it.
    @Test func itSyncsAsTheVoiceSwitchDoes() throws {
        #expect(ICloudSync.category(of: "voiceLimitMinutes") != nil)
        #expect(ICloudSync.category(of: "voiceLimitMinutes") == ICloudSync.category(of: "voiceInputOn"))
        let world = ICAWorld()
        let a = world.mac("A")
        let b = world.mac("B")
        let noSettings = world.mac("NoSettings") { $0.iCloudSync.settings = false }
        a.sync(at: 1)
        b.sync(at: 2)
        noSettings.sync(at: 3)
        a.edit(at: 100) { $0.voiceInput = true; $0.voiceLimitMinutes = 30 }
        #expect(a.file["voiceLimitMinutes"] as? Int == 30)
        a.sync(at: 110)
        b.sync(at: 120)
        noSettings.sync(at: 130)
        #expect(b.config.voiceInput && b.config.voiceLimit == 1800, "B: \(b.file["voiceLimitMinutes"] ?? "none")")
        #expect(b.file["voiceLimitMinutes"] as? Int == 30)
        // Where Settings don't sync, neither does it, as the switch doesn't.
        #expect(!noSettings.config.voiceInput && noSettings.config.voiceLimit == 600)
        #expect(noSettings.file["voiceLimitMinutes"] == nil)
    }

    /// Back to 10 on one Mac (the key leaves its file): the other Mac's is 10 too, its file without the key.
    @Test func theKeyRemovedMeansTen() throws {
        let (_, a, b) = ICA.pair { $0.voiceLimitMinutes = 5 }
        #expect(b.config.voiceLimit == 300 && b.file["voiceLimitMinutes"] as? Int == 5)
        a.edit(at: 100) { $0.voiceLimitMinutes = 10 }
        #expect(a.file["voiceLimitMinutes"] == nil)
        a.sync(at: 200)
        b.sync(at: 210)
        #expect(b.config.voiceLimit == 600, "\(b.file["voiceLimitMinutes"] ?? "none")")
        #expect(b.file["voiceLimitMinutes"] == nil, "\(b.file["voiceLimitMinutes"] ?? "none")")
    }

    /// Whole numbers from 1 to 60 come in from iCloud as they are.
    @Test(arguments: [1, 5, 15, 30, 59, 60])
    func aWholeNumberFromOneToSixtyComesIn(_ minutes: Int) throws {
        let world = ICAWorld()
        let b = world.mac("B") { $0.voiceLimitMinutes = 7 }
        b.sync(at: 1)
        world.put(["voiceLimitMinutes": minutes], at: ICA.t(100))
        let report = b.sync(at: 200)
        #expect(report.refused["voiceLimitMinutes"] == nil, "\(minutes) refused")
        #expect(b.config.voiceLimit == TimeInterval(minutes * 60), "\(minutes): \(b.file["voiceLimitMinutes"] ?? "none")")
    }

    /// Anything else from iCloud is refused: the Mac's own value stays, and the other keys still come in.
    @Test(arguments: ["0", "61", "-3", "1000", "2.5", #""ten""#, #""30""#, "true", "[30]"])
    func anythingElseFromICloudIsRefused(_ json: String) throws {
        let world = ICAWorld()
        let b = world.mac("B") { $0.voiceLimitMinutes = 7 }
        b.sync(at: 1)
        let before = b.config
        world.put(["voiceLimitMinutes": ICA.json(json), "typeOut": true], at: ICA.t(100))
        let report = b.sync(at: 200)
        #expect(report.refused["voiceLimitMinutes"] != nil, "\(json) taken")
        var expected = before
        expected.typeOut = true
        #expect(b.config == expected, "\(json) reached config.json: \(b.file["voiceLimitMinutes"] ?? "none")")
        #expect(b.file["voiceLimitMinutes"] as? Int == 7)
    }

    /// The AI assistant: a key it knows and may not change (as `questionRounds`), not an unknown one; its row refused,
    /// the rest of the answer still applied.
    @Test func theAIAssistantCannotChangeIt() throws {
        guard case .forbidden(_, secret: false)? = AIConfig.Key.parse("voiceLimitMinutes") else {
            Issue.record("\(String(describing: AIConfig.Key.parse("voiceLimitMinutes")))")
            return
        }
        #expect(throws: Never.self) { try AIConfig.parse(AIC.answer([("voiceLimitMinutes", 30)])) }
        let preview = try AIC.preview([("voiceLimitMinutes", 30), ("typeOut", true)]).get()
        #expect(preview.rows.first { $0.key == "voiceLimitMinutes" }?.isRefused == true, "\(preview.rows)")
        #expect(preview.edits == [.flag(.typeOut, true)], "\(preview.edits)")
        // Asked alone: nothing to apply.
        let alone = try AIC.preview([("voiceLimitMinutes", 1)])
        #expect((try? alone.get())?.edits.isEmpty ?? true, "\(alone)")
    }
}
