import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// The AI commands' review (0.7.8, PR #294), each finding reproduced as a test before it was fixed: an app's rewrite
/// styles of before 0.7.8 sync as they did; a preset renamed or edited reads as a preset in the hints; a deleted preset
/// written inside the other's text runs nothing; the jargon style is found by its name in every interface language; a
/// translation's row keeps its own language when another row is hidden; a preset's fields this version doesn't know stay.
@Suite(.serialized)
struct AICommandsReviewTests {
    let t0 = SyncRig.t0
    func t(_ minutes: Double) -> Date { t0.addingTimeInterval(minutes * 60) }

    private let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    private let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")

    private func block(_ versions: [String]) -> String { "```drafts\n" + versions.joined(separator: "\n---\n") + "\n```" }

    private func file(_ json: String) throws -> URL {
        let folder = TestScratch.temporary("ai-commands-review-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("config.json")
        try Data(json.utf8).write(to: url)
        return url
    }

    private func object(_ url: URL) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    /// Two Macs that have both synced: A first, then B, then A again.
    private func pair(_ rig: SyncRig, _ change: (inout Config) -> Void = { _ in }) throws -> (SyncMac, SyncMac) {
        let a = try rig.mac("A", change), b = try rig.mac("B")
        a.sync(at: t(0))
        b.sync(at: t(1))
        a.sync(at: t(2))
        return (a, b)
    }

    private func entry(_ rig: SyncRig, _ key: String) throws -> ICloudSync.Entry? {
        let data = try Data(contentsOf: rig.folder.url.appendingPathComponent(ICloudSync.settingsFile))
        return try ICloudSync.RemoteSettings.parse(data).entries[key]
    }

    /// `entries` put into iCloud's settings as another Mac (`by`) wrote them at `date`.
    private func put(_ rig: SyncRig, _ entries: [String: Any], at date: Date, by: String) throws {
        let url = rig.folder.url.appendingPathComponent(ICloudSync.settingsFile)
        var file = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        for (key, value) in entries { file[key] = ["value": value, "modified": ICloudSync.dateText(date), "by": by] }
        try JSONSerialization.data(withJSONObject: file).write(to: url)
    }

    // MARK: 1. An app's rewrite styles sync as before 0.7.8

    /// An app's rewrite styles (`AppProfile.rewriteStyles`) are no setting since 0.7.8, but a Mac still on an older
    /// version has them: they go up with the app's settings, come down into the file as they are, and are never taken
    /// out of iCloud by this version, also for an app with nothing else (else the older Mac loses them, or the app).
    @Test func anAppsRewriteStylesRoundTripThroughSyncUnchanged() throws {
        let rig = try SyncRig()
        let mail = "com.apple.mail", slack = "com.tinyspeck.slackmacgap"
        let (_, b) = try pair(rig) { $0.appProfiles[mail] = AppProfile(rewriteStyles: ["正式"], typeOut: true) }
        let sent: AIConfig.JSONValue = .object(["rewriteStyles": .array([.string("正式")]), "typeOut": .bool(true)])
        #expect(try entry(rig, ICloudSync.appPrefix + mail)?.value == sent)
        #expect(try b.config().appProfiles[mail] == AppProfile(rewriteStyles: ["正式"], typeOut: true))

        // An older Mac's app with only its styles: taken in as it is, and left in iCloud.
        try put(rig, [ICloudSync.appPrefix + slack: ["rewriteStyles": ["口语", "Future"]]], at: t(5), by: "OLDER")
        b.sync(at: t(10))
        b.sync(at: t(11))
        let styles: AIConfig.JSONValue = .object(["rewriteStyles": .array([.string("口语"), .string("Future")])])
        #expect(try b.config().appProfiles[slack] == AppProfile(rewriteStyles: ["口语", "Future"]))
        #expect(try entry(rig, ICloudSync.appPrefix + slack)?.value == styles)

        // Another field of that app changed here: its styles go up with it.
        try b.edit(at: t(12)) { $0.appProfiles[slack]?.typeOut = true }
        b.sync(at: t(13))
        #expect(try entry(rig, ICloudSync.appPrefix + slack)?.value
            == .object(["rewriteStyles": .array([.string("口语"), .string("Future")]), "typeOut": .bool(true)]))
    }

    // MARK: 2. A preset renamed or edited is a preset in the hints

    /// "⏎ → …" says what a preset does whatever it is called and whatever its summary says, and reads the other preset
    /// written inside by the name it answers to now.
    @Test func aRenamedOrEditedPresetsHintSaysWhatItDoes() throws {
        let t = InterfaceWords(language: "en")
        var config = Config.default
        config.presetCommands = ["improve": PresetOverride(name: "polish", summary: "Mine"), "translate": PresetOverride(name: "fanyi")]
        let commands = Command.catalog([], presets: config.presetCommands)
        let improve = try #require(Command.preset(.improve, in: commands))
        #expect(improve.name == "polish" && improve != .improve)
        let alone = t.action(improve, input: .chinese, config: config, draft: "@polish 你好")
        #expect(!alone.isEmpty && alone == t.action(.improve, input: .chinese, config: .default, draft: "@improve 你好"))
        #expect(t.action(improve, input: .chinese, config: config, draft: "@polish @fanyi 你好")
            == t.action(.improve, input: .chinese, config: .default, draft: "@improve @translate 你好"))
    }

    /// On a selection, the other preset written after one under its new name goes along with it (as `Composer` runs it):
    /// no "rewrite the selection as you asked".
    @Test func aRenamedOtherPresetOnASelectionIsNoInstruction() async throws {
        let selection = Composer.Selection(text: "rough selection", range: 2..<17)
        let presets = ["translate": PresetOverride(name: "fanyi")]
        let renamed = QCRig(selection: selection, commands: Command.catalog([], presets: presets)) { $0.presetCommands = presets }
        await renamed.pick("improve")
        await renamed.key(at)
        await renamed.type("fanyi")
        await renamed.key(tab)
        #expect(renamed.c.draft.hasPrefix("@improve @fanyi"))
        let plain = QCRig(selection: selection)
        await plain.pick("improve")
        await plain.key(at)
        await plain.type("translate")
        await plain.key(tab)
        #expect(plain.c.draft.hasPrefix("@improve @translate"))
        let hint = SessionText.draftHint(renamed.c, config: renamed.config, language: "en")
        #expect(!hint.isEmpty && hint == SessionText.draftHint(plain.c, config: plain.config, language: "en"), "\(hint)")
    }

    // MARK: 3. A deleted preset runs nothing

    /// `@improve 你好 @translate` with `@translate` deleted: `@improve` alone, "@translate" part of its text (spec rule 4),
    /// in what is sent and on a selection.
    @Test func aDeletedPresetWrittenInsideTheOthersTextRunsNothing() async throws {
        let presets = ["translate": PresetOverride(deleted: true)]
        let rig = QCRig { $0.presetCommands = presets }
        let (mode, text) = rig.converter.aiText(.improve, "你好 @translate", mode: nil, config: rig.config)
        #expect(mode == .improve && text == "你好 @translate")
        let kept = QCRig()
        let (both, rest) = kept.converter.aiText(.improve, "你好 @translate", mode: nil, config: kept.config)
        #expect(both == .both && rest == "你好")

        // On a selection: what is typed is an instruction for `@edit`, not the deleted preset.
        let selection = Composer.Selection(text: "rough selection", range: 2..<17)
        let selected = QCRig(selection: selection, commands: Command.catalog([], presets: presets)) { $0.presetCommands = presets }
        await selected.pick("improve")
        // "@translate" ends the draft: Space, as ⏎ there gives the keys back when no command answers to it.
        await selected.type("@translate ")
        #expect(selected.c.sentText.trimmingCharacters(in: .whitespaces) == "@translate")
        let effects = await selected.key(enterKey)
        #expect(effects.contains { if case let .startCommand(command, _, _) = $0 { return command == .edit } else { return false } },
                "\(effects)")
    }

    // MARK: 4. The jargon style in every interface language

    /// The jargon list goes with `@improve`'s requests when its prompt names the jargon style in any interface language
    /// the String Catalog has (a prompt migrated from rewrite styles is written in the interface language).
    @Test func theJargonStyleIsFoundByItsNameInEveryInterfaceLanguage() throws {
        let data = try Data(contentsOf: InterfaceTextTests.root.appendingPathComponent("Resources/Localizable.xcstrings"))
        let catalog = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let entry = try #require((catalog["strings"] as? [String: [String: Any]])?["style.jargon"])
        let localizations = try #require(entry["localizations"] as? [String: [String: Any]])
        let names = localizations.compactMap { ($0.value["stringUnit"] as? [String: Any])?["value"] as? String }
        #expect(names.count == localizations.count && names.contains("行話") && names.contains("업계 용어"))
        #expect(Set(names).isSubset(of: RewriteStyle.jargonNames), "a language's name missing from `jargonNames`")
        for name in names + [RewriteStyle.jargonName] {
            var config = Config.default
            config.presetCommands = ["improve": PresetOverride(prompt: "Give 2 versions:\n1. \(name): more of it\n2. Shorter")]
            #expect(config.improveAsksForJargon, "\(name)")
        }
        #expect(!Config.default.improveAsksForJargon)
    }

    // MARK: 5. A translation's row keeps its language

    /// Into English, Japanese and Korean: the Japanese version only repeats the original and is hidden; the Korean one
    /// is still labelled Korean.
    @Test func aHiddenTranslationDoesntShiftTheOthersLanguages() async throws {
        let rig = QCRig { $0.setOrder([.english, OutputLanguage("ja"), OutputLanguage("ko")]) }
        QCStubProtocol.enqueue(rig.host, .answer(block(["Hello.", "你好", "안녕하세요."])))
        await rig.pick("translate")
        await rig.type("你好")
        await rig.key(enterKey)
        let rows = rig.panel.rows.filter { !$0.label.isEmpty }
        #expect(rows.map(\.label) == ["1", "2", "0"])
        #expect(rows.map(\.comment) == ["English", "Korean", "Original"])
    }

    // MARK: 6. A preset's fields this version doesn't know stay

    /// What a later version adds to `presetCommands` (a field of a preset, a preset) stays through the config written
    /// whole and Settings' edits, an entry with only such fields too; "Restore default" removes the entry (spec rule 2).
    @Test func unknownPresetFieldsStayInTheFile() throws {
        let url = try file(#"{"presetCommands":{"improve":{"name":"polish","futureField":7},"translate":{"deleted":true,"later":{"a":"b"}},"futurePreset":{"prompt":"later"}}}"#)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let config = try Config.load(from: url)
        #expect(config.preset(.improve).name == "polish" && config.preset(.translate).deleted)
        try config.write(to: url)
        var presets = try #require(try object(url)["presetCommands"] as? [String: [String: Any]])
        #expect(presets["improve"]?["futureField"] as? Int == 7 && presets["futurePreset"]?["prompt"] as? String == "later")
        #expect((presets["translate"]?["later"] as? [String: String]) == ["a": "b"])

        // Added back in Settings: only the unknown field is left, and it stays.
        let store = SettingsStore(configURL: url)
        store.setPresetDeleted(.translate, false)
        presets = try #require(try object(url)["presetCommands"] as? [String: [String: Any]])
        #expect(presets["translate"]?.keys.sorted() == ["later"])
        #expect(try !Config.load(from: url).preset(.translate).deleted && !Config.load(from: url).preset(.translate).edited)
        #expect(try Config.load(from: url).presetCommands["translate"]?.isEmpty == false)
        store.savePreset(.improve, name: "polished", summary: "", prompt: "")
        presets = try #require(try object(url)["presetCommands"] as? [String: [String: Any]])
        #expect(presets["improve"]?["name"] as? String == "polished" && presets["improve"]?["futureField"] as? Int == 7)
        store.restorePreset(.improve)
        presets = try #require(try object(url)["presetCommands"] as? [String: [String: Any]])
        #expect(presets["improve"] == nil && presets["futurePreset"]?["prompt"] as? String == "later")
    }

    /// Through iCloud: a later version's fields come down into the file and go back up with an edit made here, also
    /// one made before they came down (carried over from iCloud's, as an app's unknown fields are).
    @Test func unknownPresetFieldsStayThroughSync() throws {
        let rig = try SyncRig()
        let (a, b) = try pair(rig)
        let later: [String: Any] = ["improve": ["summary": "S", "futureField": 7], "futurePreset": ["prompt": "later"]]
        try put(rig, ["presetCommands": later], at: t(5), by: "NEWER")
        b.sync(at: t(10))
        let presets = try #require(try object(b.configURL)["presetCommands"] as? [String: [String: Any]])
        #expect(presets["improve"]?["futureField"] as? Int == 7 && presets["futurePreset"]?["prompt"] as? String == "later")
        try b.edit(at: t(12)) { $0.presetCommands["improve"]?.name = "polish" }
        b.sync(at: t(13))
        let improve: AIConfig.JSONValue = .object(["name": .string("polish"), "summary": .string("S"), "futureField": .number(7)])
        #expect(try entry(rig, "presetCommands")?.value
            == .object(["improve": improve, "futurePreset": .object(["prompt": .string("later")])]))

        // A's edit, made before the later version's newer fields reached it, carries them up.
        a.sync(at: t(14))
        let newer: [String: Any] = ["improve": ["name": "polish", "summary": "S", "futureField": 7, "futureTwo": true],
                                    "futurePreset": ["prompt": "later"], "futurePresetTwo": ["prompt": "two"]]
        try put(rig, ["presetCommands": newer], at: t(20), by: "NEWER")
        try a.edit(at: t(30)) { $0.presetCommands["translate"] = PresetOverride(name: "fanyi") }
        a.sync(at: t(31))
        let value = try #require(try entry(rig, "presetCommands")?.value)
        guard case let .object(fields) = value else { Issue.record("\(value)"); return }
        #expect(fields["translate"] == .object(["name": .string("fanyi")]))
        #expect(fields["futurePreset"] == .object(["prompt": .string("later")]))
        #expect(fields["futurePresetTwo"] == .object(["prompt": .string("two")]))
        #expect(fields["improve"] == .object(["name": .string("polish"), "summary": .string("S"), "futureField": .number(7),
                                              "futureTwo": .bool(true)]))
    }
}
