import Foundation
import Testing
@testable import AllInOneIMECore

/// The implementation's own tests of the AI commands (0.7.8): the presets in the catalog and in Settings, their edits on
/// disk, the rewrite styles' migration, an AI command's conversation and its rows, and how an answer is read.
@Suite(.serialized)
struct AICommandsTests {
    private func file(_ json: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ai-commands-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("config.json")
        try Data(json.utf8).write(to: url)
        return url
    }

    private func object(_ url: URL) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    private func block(_ versions: [String]) -> String { "```drafts\n" + versions.joined(separator: "\n---\n") + "\n```" }

    // MARK: The preset list

    @Test func thePresetsLeadTheCatalogRenamedOrDeleted() throws {
        #expect(Array(Command.catalog([]).prefix(2)) == [.improve, .translate])
        let renamed = Command.catalog([], presets: ["improve": PresetOverride(name: "Polish", summary: "Mine")])
        #expect(renamed.first?.name == "polish" && renamed.first?.preset == .improve && renamed.first?.presetSummary == "Mine")
        #expect(!renamed.contains { $0.name == "improve" })
        // A name a custom command has is no new name: the default stays, and the custom command keeps its own.
        let custom = CustomCommand(name: "polish", type: .prompt, prompt: "Polish it.")
        let taken = Command.catalog([custom], presets: ["improve": PresetOverride(name: "polish")])
        #expect(taken.first?.name == "improve" && taken.contains { $0.name == "polish" && $0.custom != nil })
        let deleted = Command.catalog([], presets: ["translate": PresetOverride(deleted: true)])
        #expect(Command.preset(.translate, in: deleted) == nil && Command.preset(.improve, in: deleted) == .improve)
        // Its old name stays reserved: a custom "translate" is still hidden.
        #expect(!Command.catalog([CustomCommand(name: "translate", type: .prompt, prompt: "x")], presets: ["translate": PresetOverride(deleted: true)])
            .contains { $0.name == "translate" })
    }

    @Test func settingsListsPresetsThenPromptCommandsWithTheirActions() throws {
        let url = try file(#"{"presetCommands":{"translate":{"deleted":true},"improve":{"summary":"Mine"}},"customCommands":[{"name":"weekly","type":"prompt","prompt":"Make a weekly report."}]}"#)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let service = SettingsService(store: SettingsStore(configURL: url), platform: .mac,
                                      library: PluginLibrary(directory: url.deletingLastPathComponent().appendingPathComponent("plugins")))
        let items = try #require(UIText.$scopedLanguage.withValue("en") { service.document().field(SettingsSchema.aiCommandsField)?.items })
        #expect(items.map(\.title) == ["@improve", "@translate", "@weekly"])
        #expect(items[0].actions == ["save", "delete", "restore"] && items[1].actions == ["add"] && items[2].actions == ["save", "delete"])
        #expect(items[0].detail?.contains("Preset") == true && items[1].detail?.contains("Deleted") == true)
    }

    /// Editing a prompt command in the AI commands list keeps what the form doesn't show (its icon, color, `ascii`), as the
    /// Commands page's editor did (#53).
    @Test func editingAPromptCommandKeepsWhatTheFormDoesntShow() throws {
        let url = try file(##"{"customCommands":[{"name":"polite","type":"prompt","summary":"Reply politely","prompt":"Be polite.","icon":"bubble.left","color":"#FF8800","ascii":true}]}"##)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let service = SettingsService(store: SettingsStore(configURL: url), platform: .mac,
                                      library: PluginLibrary(directory: url.deletingLastPathComponent().appendingPathComponent("plugins")))
        let value: AIConfig.JSONValue = .object(["name": .string("polite"), "summary": .string("Edited description"),
                                                 "prompt": .string("Be polite.")])
        let saved = service.performNow(SettingsAction(field: SettingsSchema.aiCommandsField, name: SettingsAction.save, item: "polite",
                                                      value: value))
        #expect((try? saved.get()) != nil, "\(saved)")
        let commands = try #require(try object(url)["customCommands"] as? [[String: Any]])
        let polite = try #require(commands.first)
        #expect(polite["summary"] as? String == "Edited description")
        #expect(polite["icon"] as? String == "bubble.left" && polite["color"] as? String == "#FF8800" && polite["ascii"] as? Bool == true,
                "\(polite)")
    }

    // MARK: Restore default, delete, add back

    @Test func editsKeepOnlyWhatDiffersAndRestoreRemovesTheEntry() throws {
        let url = try file(#"{"maxTokens":1234,"presetCommands":{"improve":{"futureField":7}}}"#)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = SettingsStore(configURL: url)
        let language = UIText.language
        store.savePreset(.improve, name: "improve", summary: PresetCommand.improve.defaultSummary(language: language, config: store.config),
                         prompt: "Make it warmer.")
        var improve = try #require((try object(url)["presetCommands"] as? [String: [String: Any]])?["improve"])
        #expect(improve["prompt"] as? String == "Make it warmer." && improve["name"] == nil && improve["summary"] == nil)
        #expect(improve["futureField"] as? Int == 7, "a field this version doesn't know stays")
        store.setPresetDeleted(.improve, true)
        improve = try #require((try object(url)["presetCommands"] as? [String: [String: Any]])?["improve"])
        #expect(improve["deleted"] as? Bool == true && improve["prompt"] as? String == "Make it warmer.")
        #expect(Command.preset(.improve, in: Command.catalog([], presets: try Config.load(from: url).presetCommands)) == nil)
        store.setPresetDeleted(.improve, false)
        improve = try #require((try object(url)["presetCommands"] as? [String: [String: Any]])?["improve"])
        #expect(improve["deleted"] == nil && improve["prompt"] as? String == "Make it warmer.")
        store.restorePreset(.improve)
        #expect(try object(url)["presetCommands"] == nil && (try object(url))["maxTokens"] as? Int == 1234)
        #expect(try Config.load(from: url).preset(.improve, language: "en").prompt == PresetCommand.improve.defaultPrompt(language: "en"))
    }

    // MARK: The migration

    @Test func theMigrationKeepsUnknownKeysAndRunsOnce() throws {
        let url = try file(#"{"rewriteStyles":["口语","黑话","Future"],"futureKey":[1,2],"appProfiles":{"com.example.a":{"rewriteStyles":["正式"]}}}"#)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        #expect(try Config.writeRewriteStyleMigration(at: url, language: "en"))
        let once = try Data(contentsOf: url)
        let json = try object(url)
        let prompt = try #require((json["presetCommands"] as? [String: [String: Any]])?["improve"]?["prompt"] as? String)
        #expect(prompt.contains("Give 2 versions:") && prompt.contains("1. Casual: ") && prompt.contains("2. Jargon: "))
        #expect(json["rewriteStyles"] == nil && json["futureKey"] as? [Int] == [1, 2])
        #expect((json["appProfiles"] as? [String: [String: Any]])?["com.example.a"]?["rewriteStyles"] as? [String] == ["正式"])
        #expect(try !Config.writeRewriteStyleMigration(at: url, language: "en") && Data(contentsOf: url) == once)
        // The jargon style asks for the jargon list; the prompt restored, it doesn't.
        #expect(try Config.load(from: url).improveAsksForJargon)
        #expect(!Config.default.improveAsksForJargon)
        // No file: nothing.
        #expect(try !Config.writeRewriteStyleMigration(at: url.deletingLastPathComponent().appendingPathComponent("none.json")))
    }

    // MARK: A prompt command's conversation

    @Test func aPromptCommandsConversationHasItsOriginalInRoundOneOnly() async throws {
        let command = CustomCommand(name: "weekly", type: .prompt, prompt: "Make a weekly report.")
        let rig = QCRig(commands: Command.catalog([command]))
        QCStubProtocol.enqueue(rig.host, .answer(block(["label: Short\nDone: A.", "label: Long\nDone: A, and B."])),
                               .answer(block(["Done: A and B."])))
        await rig.pick("weekly")
        await rig.type("did a and b")
        await rig.key(enterKey)
        #expect(rig.c.isAIChat && rig.panel.chat?.title.hasPrefix("@weekly") == true)
        #expect(rig.panel.rows.filter { !$0.label.isEmpty }.map(\.label) == ["1", "2", "0"])
        #expect(rig.panel.rows.first { $0.label == "1" }.map { ($0.text, $0.comment) } ?? ("", "") == ("Done: A.", "Short"))
        #expect(rig.panel.rows.first { $0.label == "0" }?.text == "did a and b")
        let system = try #require(rig.requests.first?.system)
        #expect(system.contains("Make a weekly report.") && system.contains("```drafts"))
        await rig.type("one line")
        await rig.key(enterKey)
        #expect(rig.panel.rows.filter { !$0.label.isEmpty }.map(\.label) == ["1"])
        #expect(rig.requests.last?.messages.map(\.role) == ["user", "assistant", "user"])
        await rig.key(KeyEvent(keyCode: 0x12, characters: "1"))
        #expect(rig.committed == ["Done: A and B."])
    }

    // MARK: ⏎ with nothing on the line

    /// ⏎ with nothing on the continue line inserts what ⇧⏎ would (owner, 0.7.8: a ⏎ the panel takes never reaches the
    /// app): round 1's version 1, on a selection in its place; the row ↓ moved onto; a later round's version 1. Whether ⏎
    /// is the action key (`.enter`) or not (`.optionSpace`).
    @Test(arguments: [ActionKey.enter, .optionSpace])
    func returnOnAnEmptyLineInsertsWhatShiftReturnWould(_ actionKey: ActionKey) async throws {
        let optionSpace = KeyEvent(keyCode: VirtualKey.space, characters: "\u{A0}", charactersIgnoringModifiers: " ",
                                   modifiers: .option)
        let start = actionKey == .enter ? enterKey : optionSpace
        let first = QCRig(actionKey: actionKey)
        QCStubProtocol.enqueue(first.host, .answer(block(["First version.", "Second version."])))
        await first.pick("improve")
        await first.type("rough words")
        await first.key(start)
        #expect(first.c.isAIChat && first.panel.highlighted == nil)
        await first.key(enterKey)
        #expect(first.committed == ["First version."] && first.requestCount == 1 && !first.c.isLevelTwo)

        let selected = QCRig(actionKey: actionKey, selection: Composer.Selection(text: "rough selection", range: 2..<17))
        QCStubProtocol.enqueue(selected.host, .answer(block(["Clean selection."])))
        await selected.pick("improve")
        await selected.key(start)
        await selected.key(enterKey)
        #expect(selected.replaced == ["Clean selection."] && selected.committed.isEmpty)

        let moved = QCRig(actionKey: actionKey)
        QCStubProtocol.enqueue(moved.host, .answer(block(["First version.", "Second version."])))
        await moved.pick("improve")
        await moved.type("rough words")
        await moved.key(start)
        await moved.key(downKey)
        await moved.key(downKey)
        await moved.key(enterKey)
        #expect(moved.committed == ["Second version."])

        let later = QCRig(actionKey: actionKey)
        QCStubProtocol.enqueue(later.host, .answer(block(["First version."])), .answer(block(["Short version.", "Tiny."])))
        await later.pick("improve")
        await later.type("rough words")
        await later.key(start)
        await later.type("shorter")
        await later.key(enterKey)
        #expect(later.requestCount == 2 && later.committed.isEmpty)
        await later.key(enterKey)
        #expect(later.committed == ["Short version."] && later.requestCount == 2)
    }

    /// ⏎ with nothing on the line where it doesn't insert: after round 1 failed it asks again; in `@question`'s
    /// conversation it does nothing.
    @Test func returnElsewhereInTheConversationIsAsBefore() async throws {
        let failed = QCRig()
        QCStubProtocol.enqueue(failed.host, .status(500), .answer(block(["Second try."])))
        await failed.pick("improve")
        await failed.type("rough words")
        await failed.key(enterKey)
        #expect(failed.requestCount == 1 && failed.c.isAIChat)
        await failed.key(enterKey)
        #expect(failed.requestCount == 2 && failed.committed.isEmpty)

        let question = QCRig()
        QCStubProtocol.enqueue(question.host, .answer("An answer."))
        await question.ask("what is it")
        await question.key(enterKey)
        #expect(question.committed.isEmpty && question.c.isQuestionChat && question.requestCount == 1)
    }

    @Test func translateIntoTwoLanguagesLabelsEachRowByItsLanguage() async throws {
        let rig = QCRig { $0.setOrder([.english, OutputLanguage("ja")]) }
        QCStubProtocol.enqueue(rig.host, .answer(block(["label: Casual\nHello.", "こんにちは。"])))
        await rig.pick("translate")
        await rig.type("你好")
        await rig.key(enterKey)
        let rows = rig.panel.rows.filter { !$0.label.isEmpty }
        #expect(rows.map(\.label) == ["1", "2", "0"])
        #expect(rows.map(\.comment) == ["English", "Japanese", "Original"])
        let system = try #require(rig.requests.first?.system)
        #expect(system.contains("Target languages, in this order: English, Japanese"))
    }

    @Test func translateIntoOneLanguageAsksForThreeAndLabelsByTheModelOrTheLanguage() async throws {
        let rig = QCRig { $0.setOrder([OutputLanguage("ja")]) }
        QCStubProtocol.enqueue(rig.host, .answer(block(["label: Polite\nこんにちは。", "やあ。", "どうも。"])))
        await rig.pick("translate")
        await rig.type("hello")
        await rig.key(enterKey)
        let rows = rig.panel.rows.filter { !$0.label.isEmpty }
        #expect(rows.map(\.label) == ["1", "2", "3", "0"])
        #expect(rows.map(\.comment) == ["Polite", "Japanese", "Japanese", "Original"])
        #expect(try #require(rig.requests.first?.system).contains("Give 3 versions in Japanese"))
    }

    // MARK: Going on elsewhere

    /// ⌘⏎ works in every AI command's conversation as in @question's: what goes on elsewhere (here copied) is the text it
    /// ran on and the versions as the panel shows them, without their label lines; a preset's as a prompt command's.
    @Test func handingOnAConversationTakesItsRounds() async throws {
        let command = CustomCommand(name: "weekly", type: .prompt, prompt: "Make a weekly report.")
        for name in ["improve", "weekly"] {
            let rig = QCRig(commands: Command.catalog([command]))
            QCStubProtocol.enqueue(rig.host, .answer(block(["label: Natural\nHello, world.", "label: Shorter\nHi, world."])))
            await rig.pick(name)
            await rig.type("helo wrld")
            await rig.key(enterKey)
            await rig.key(KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .command))
            #expect(rig.c.isAIChat && rig.c.showsHandoff, "\(name)")
            let copied = rig.c.handOff(to: .copy).compactMap { effect -> String? in
                if case let .copy(text) = effect { return text }
                return nil
            }.first ?? ""
            #expect(copied.contains("helo wrld") && copied.contains("1. Hello, world.") && copied.contains("2. Hi, world."),
                    "\(name): \(copied)")
            #expect(!copied.contains("label:") && !copied.contains("```"), "\(name): \(copied)")
        }
    }

    /// Going on in the input method's own session (questions go to a CLI) after an AI command: its round 1 never went
    /// there, so the CLI starts in Terminal with the whole conversation, not the session's last one resumed.
    @Test func handingAnAIConversationToTheSessionStartsItsCLIWithTheConversation() async throws {
        let rig = QCRig()
        QCStubProtocol.enqueue(rig.host, .answer(block(["label: Natural\nHello, world."])))
        await rig.pick("improve")
        await rig.type("helo wrld")
        await rig.key(enterKey)
        rig.c.questionSession = true
        rig.c.questionSessionAgent = .claude
        let effects = rig.c.handOff(to: .claudeSession)
        #expect(!effects.contains { if case .continueClaudeSession = $0 { return true } else { return false } }, "\(effects)")
        let prompt = effects.compactMap { effect -> String? in
            if case let .continueInClaudeCode(prompt) = effect { return prompt }
            return nil
        }.first ?? ""
        #expect(prompt.contains("helo wrld") && prompt.contains("1. Hello, world."), "\(effects)")
    }

    // MARK: Reading an answer

    @Test func anAnswerIsReadWhileItStreamsAndWithoutItsFormat() {
        let streaming = AICommand.round(question: "q", written: "```drafts\nlabel: A\nOne\n---\nTw", complete: false)
        #expect(streaming.versions == ["label: A\nOne", "Tw"])
        #expect(AICommand.round(question: "q", written: "```drafts\nOne\n--", complete: false).versions == ["One"])
        #expect(AICommand.round(question: "q", written: "```dra", complete: false).versions.isEmpty)
        // The on-device model's ways: no closing fence, no fence at all, plain text.
        #expect(AICommand.round(question: "q", written: "```drafts\nOne\n---\nTwo", complete: true).versions == ["One", "Two"])
        #expect(AICommand.round(question: "q", written: "One\n---\nTwo", complete: true).versions == ["One", "Two"])
        #expect(AICommand.round(question: "q", written: "Just this.", complete: true).versions == ["Just this."])
        #expect(AICommand.labelled("label: Formal\nDear team,\nhello") == AICommand.Version(label: "Formal", text: "Dear team,\nhello"))
        #expect(AICommand.labelled("label: only a label") == AICommand.Version(label: "", text: "label: only a label"))
    }
}
