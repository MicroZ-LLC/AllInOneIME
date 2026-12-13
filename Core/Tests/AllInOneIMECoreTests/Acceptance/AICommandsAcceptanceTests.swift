import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Independent acceptance tests for the 0.7.8 AI command spec. The request rig and URL protocol are
// shared with QuestionChatAcceptanceTests; every request stays on its in-memory stub endpoint.
// Assumptions where no new API was agreed: InputSession obtains the effective preset catalog from
// Config when FakeHost focuses a field; the #290 `drafts` fence separates versions with `---`;
// an AI command uses the existing conversation presentation in PanelModel.Chat; and a deleted
// preset's name does not produce a `.startCommand`/`.startConversion` effect.
@Suite(.serialized)
struct AICommandsAcceptanceTests {
    private let shiftReturn = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .shift)
    private let digitTwo = KeyEvent(keyCode: 0x13, characters: "2")

    private func config(_ json: String) throws -> Config {
        try JSONDecoder().decode(Config.self, from: Data(json.utf8))
    }

    private func block(_ versions: [String]) -> String {
        "```drafts\n" + versions.joined(separator: "\n---\n") + "\n```"
    }

    private func run(_ name: String, input: String, rig: QCRig) async {
        await rig.pick(name)
        await rig.type(input)
        await rig.key(enterKey)
    }

    private func names(_ config: Config) -> [String] {
        let composer = Composer(engine: FakeEngine(), actionKey: .enter)
        composer.setInputMode(.english)
        let host = FakeHost(services: SessionServices(loadSettings: { config }), composer: composer)
        host.focus()
        host.type("@")
        return host.composer.oneAtRows.compactMap { $0.command?.name }
    }

    private func jsonObject(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func rules1to4_presetsCanBeRenamedAndDeletedWithoutTakingTheirOldNames() throws {
        let defaults = names(.default)
        #expect(defaults.contains("improve") && defaults.contains("translate"))
        let renamed = try config(#"{"presetCommands":{"improve":{"name":"polish","summary":"Clearer words","prompt":"Keep the meaning."}}}"#)
        let offered = names(renamed)
        #expect(offered.contains("polish"))
        #expect(!offered.contains("improve"))
        let invalid = try config(#"{"presetCommands":{"improve":{"name":"question"}}}"#)
        #expect(names(invalid).contains("improve"))
        let deleted = try config(#"{"presetCommands":{"improve":{"deleted":true},"translate":{"deleted":true}}}"#)
        #expect(!names(deleted).contains("improve") && !names(deleted).contains("translate"))
        #expect(names(deleted).contains("question") && names(deleted).contains("reply"))
    }

    @Test func rules2and3_unknownPresetDataSurvivesASettingsWrite() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ai-presets-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let source = #"{"presetCommands":{"improve":{"name":"polish","futureFlag":42},"futurePreset":{"prompt":"later"}},"futureTop":{"keep":true}}"#
        try Data(source.utf8).write(to: url)
        _ = try Config.change(at: url) { $0.uiLanguage = "en" }
        let object = try jsonObject(Data(contentsOf: url))
        let presets = try #require(object["presetCommands"] as? [String: [String: Any]])
        #expect(presets["improve"]?["futureFlag"] as? Int == 42)
        #expect(presets["futurePreset"]?["prompt"] as? String == "later")
        #expect((object["futureTop"] as? [String: Bool])?["keep"] == true)
    }

    @Test func rule3_reservedAndInvalidRenamesFallBackToTheDefault() throws {
        for name in ["translate", "question", "bad-name", "123", String(repeating: "a", count: 25)] {
            let raw = #"{"presetCommands":{"improve":{"name":"\#(name)"}}}"#
            #expect(names(try config(raw)).contains("improve"), "\(name)")
        }
        let valid = try config(#"{"presetCommands":{"translate":{"name":"convertit"}}}"#)
        #expect(names(valid).contains("convertit") && !names(valid).contains("translate"))
    }

    @Test func rules7to10_firstRoundHasDraftsOriginalAndConversationKeys() async throws {
        let rig = QCRig()
        QCStubProtocol.enqueue(rig.host, .answer(block(["I have an apple.", "I own an apple."])))
        await run("improve", input: "i has a apple", rig: rig)
        #expect(rig.requestCount == 1 && rig.c.isQuestionChat)
        #expect(rig.panel.chat != nil && rig.panel.highlighted == nil)
        #expect(rig.panel.rows.contains { $0.label == "0" && $0.text.contains("i has a apple") })
        #expect(rig.panel.rows.contains { $0.label == "1" && $0.text.contains("I have an apple.") })
        #expect(rig.panel.rows.contains { $0.label == "2" && $0.text.contains("I own an apple.") })
        #expect(rig.panel.footer.contains("⇧") && rig.panel.footer.contains("Esc"))
        let sent = try #require(rig.requests.first)
        #expect(sent.system.lowercased().contains("drafts"))
        #expect(sent.system.lowercased().contains("polish"))
        #expect(sent.lastUser.contains("i has a apple"))
        await rig.key(digitTwo)
        #expect(rig.committed == ["I own an apple."])
    }

    @Test func rules7and11_followUpKeepsHistoryAndShiftReturnInserts() async throws {
        let rig = QCRig()
        QCStubProtocol.enqueue(rig.host, .answer(block(["First version.", "Second version."])),
                               .answer(block(["Short version."])))
        await run("improve", input: "rough words", rig: rig)
        await rig.type("shorter")
        await rig.key(enterKey)
        #expect(rig.requestCount == 2 && rig.c.isQuestionChat)
        #expect(rig.panel.rows.contains { $0.text.contains("First version.") })
        #expect(rig.panel.rows.contains { $0.text.contains("Short version.") })
        #expect(!rig.panel.rows.contains { $0.label == "0" && $0.text.contains("rough words") && $0.chatLine == .version })
        let sent = try #require(rig.requests.last)
        // Round 1's text, its versions, then the instruction: as messages, not words found anywhere in the body.
        #expect(sent.messages.map(\.role) == ["user", "assistant", "user"], "\(sent.messages.map(\.role))")
        #expect(sent.messages.first?.text.contains("rough words") == true, "\(sent.messages.first?.text ?? "none")")
        #expect(sent.messages.dropFirst().first?.text.contains("First version.") == true, "\(sent.messages.map(\.text))")
        #expect(sent.lastUser.contains("shorter"), "\(sent.lastUser)")
        #expect(sent.system.lowercased().contains("polish"))
        await rig.key(shiftReturn)
        #expect(rig.committed == ["Short version."])
        #expect(rig.saved.entries.isEmpty)
    }

    @Test func rules9and12_improvePreservesMeaningAndCharacterSetInItsRequest() async throws {
        let rig = QCRig()
        await run("improve", input: "這個方案很實用", rig: rig)
        let sent = try #require(rig.requests.first)
        let system = sent.system.lowercased()
        #expect(system.contains("meaning") && system.contains("language"))
        #expect(sent.system.contains("2. More formal") && sent.system.contains("3. Shorter"), "\(sent.system)")
        #expect(system.contains("drafts"))
        #expect(sent.lastUser.contains("這個方案很實用"))
    }

    @Test func rule10_originalIsAvailableBeforeFailureAndRepeatedVersionsAreHidden() async throws {
        let failed = QCRig()
        QCStubProtocol.enqueue(failed.host, .status(500))
        await run("improve", input: "source text", rig: failed)
        #expect(failed.panel.rows.contains { $0.label == "0" && $0.text.contains("source text") })
        await failed.key(shiftReturn)
        #expect(failed.committed == ["source text"])

        let repeated = QCRig()
        QCStubProtocol.enqueue(repeated.host, .answer(block(["source text", "Better text", "Better text"])))
        await run("improve", input: "source text", rig: repeated)
        #expect(repeated.panel.rows.filter { $0.text.contains("Better text") }.count == 1)
        #expect(!repeated.panel.rows.contains { $0.label == "1" && $0.text == "source text" })
    }

    @Test func rules7and10_escapeClosesWithoutInsertingAndPlainAnswersArePickable() async throws {
        let rig = QCRig()
        QCStubProtocol.enqueue(rig.host, .answer("A single plain answer."))
        await run("improve", input: "rough words", rig: rig)
        #expect(rig.panel.rows.contains { $0.label == "1" && $0.text.contains("A single plain answer.") })
        #expect(rig.panel.rows.contains { $0.label == "0" && $0.text.contains("rough words") })
        await rig.key(escKey)
        #expect(rig.committed.isEmpty && rig.replaced.isEmpty && !rig.c.isQuestionChat)
    }

    @Test func rule10_atMostSixUniqueVersionsAreOffered() async throws {
        let rig = QCRig()
        QCStubProtocol.enqueue(rig.host, .answer(block((1...8).map { "Version \($0)." })))
        await run("improve", input: "original", rig: rig)
        let numbered = rig.panel.rows.filter { Int($0.label).map { $0 > 0 } == true }
        #expect(numbered.count == 6)
        #expect(numbered.map(\.label) == ["1", "2", "3", "4", "5", "6"])
        #expect(rig.panel.rows.contains { $0.label == "0" && $0.text.contains("original") })
    }

    @Test func rules13and14_translateTargetsAndCombinedCommandsShareOneRequest() async throws {
        let rig = QCRig { $0.outputLanguages = [.english, OutputLanguage("fr")] }
        QCStubProtocol.enqueue(rig.host, .answer(block(["Hello.", "Bonjour."])))
        await run("translate", input: "你好", rig: rig)
        let sent = try #require(rig.requests.first)
        #expect(sent.system.lowercased().contains("english") && sent.system.lowercased().contains("french"))
        #expect(rig.panel.rows.first { $0.text.contains("Hello.") }?.comment.lowercased().contains("english") == true)
        #expect(rig.panel.rows.first { $0.text.contains("Bonjour.") }?.comment.lowercased().contains("french") == true)

        let both = QCRig { $0.outputLanguages = [.english]; $0.improveTranslates = true }
        await run("improve", input: "你好", rig: both)
        let combined = try #require(both.requests.first)
        #expect(combined.system.lowercased().contains("polish"))
        #expect(combined.system.contains("Target language: English"), "\(combined.system)")
        #expect(both.requestCount == 1)
        let alone = QCRig { $0.outputLanguages = [.english]; $0.improveTranslates = false }
        await run("improve", input: "你好", rig: alone)
        let improved = try #require(alone.requests.first)
        #expect(!improved.system.contains("Target language"), "\(improved.system)")
    }

    @Test func rules13and14_oneTargetAsksForThreeAndEitherCommandOrderRunsOnce() async throws {
        let one = QCRig { $0.outputLanguages = [OutputLanguage("fr")] }
        await run("translate", input: "hello", rig: one)
        let oneRequest = try #require(one.requests.first)
        #expect(oneRequest.system.lowercased().contains("french"))
        #expect(oneRequest.system.contains("Target language: French. Give 3 versions in French."), "\(oneRequest.system)")

        for first in ["translate", "improve"] {
            let second = first == "translate" ? "improve" : "translate"
            let rig = QCRig { $0.outputLanguages = [OutputLanguage("fr")] }
            await rig.pick(first)
            await rig.type("@\(second) hello")
            await rig.key(enterKey)
            let sent = try #require(rig.requests.first)
            #expect(rig.requestCount == 1, "\(first)")
            #expect(sent.system.lowercased().contains("polish") && sent.system.lowercased().contains("french"))
        }
    }

    @Test func rule15_customPromptRunsInConversationWithTheOriginal() async throws {
        let prompt = CustomCommand(name: "brief", type: .prompt, prompt: "Give one brief result.")
        let rig = QCRig(commands: Command.catalog([prompt]))
        QCStubProtocol.enqueue(rig.host, .answer(block(["Brief result."])))
        await run("brief", input: "long source", rig: rig)
        #expect(rig.c.isQuestionChat)
        #expect(rig.panel.rows.contains { $0.label == "0" && $0.text.contains("long source") })
        #expect(rig.panel.rows.contains { $0.label == "1" && $0.text.contains("Brief result.") })
        let sent = try #require(rig.requests.first)
        #expect(sent.system.contains("Give one brief result."))
    }

    @Test func rule15_promptPluginUsesTheSameConversation() async throws {
        let plugin = InstalledPlugin(
            manifest: PluginManifest(name: "plainify", version: "1.0.0", minAppVersion: "0.5.0", type: .prompt,
                                     prompt: "Give one plain result."),
            directory: URL(fileURLWithPath: "/tmp/ai-commands-plugin"), isLocal: true)
        let rig = QCRig(commands: Command.catalog([], plugins: [plugin]))
        QCStubProtocol.enqueue(rig.host, .answer(block(["Plain result."])))
        await run("plainify", input: "technical text", rig: rig)
        #expect(rig.c.isQuestionChat)
        #expect(rig.panel.rows.contains { $0.label == "0" && $0.text.contains("technical text") })
        #expect(rig.panel.rows.contains { $0.label == "1" && $0.text.contains("Plain result.") })
        #expect(rig.requests.first?.system.contains("Give one plain result.") == true)
    }

    @Test func rules16and17_selectionAndPrivacyApplyToEveryRound() async throws {
        let selection = Composer.Selection(text: "rough selection", range: 2..<17)
        let rig = QCRig(selection: selection)
        QCStubProtocol.enqueue(rig.host, .answer(block(["Clean selection."])))
        await rig.pick("improve")
        await rig.key(enterKey)
        await rig.key(shiftReturn)
        #expect(rig.replaced == ["Clean selection."])

        let blocked = QCRig()
        blocked.noAI = "No AI"
        await run("improve", input: "private", rig: blocked)
        #expect(blocked.requestCount == 0)
        let secure = QCRig()
        secure.secure = true
        await run("translate", input: "private", rig: secure)
        #expect(secure.requestCount == 0)
    }

    @Test func rules7and17_manyRoundsRemainAvailableAndLaterRoundCanBeRefused() async throws {
        let rig = QCRig()
        await run("improve", input: "first text", rig: rig)
        for round in 2...6 {
            await rig.type("round \(round)")
            await rig.key(enterKey)
        }
        #expect(rig.requestCount == 6 && rig.c.isQuestionChat)
        rig.secure = true
        await rig.type("private follow up")
        await rig.key(enterKey)
        #expect(rig.requestCount == 6)
        #expect(rig.saved.entries.isEmpty)
    }

    @Test func rule16_multilineSelectionAndCustomInstructionAreBothSent() async throws {
        let selection = Composer.Selection(text: "First line\nSecond line", range: 3..<25)
        let command = CustomCommand(name: "brief", type: .prompt, prompt: "Make the text brief.")
        let rig = QCRig(selection: selection, commands: Command.catalog([command]))
        QCStubProtocol.enqueue(rig.host, .answer(block(["Two short lines."])))
        await rig.pick("brief")
        await rig.type("keep both points")
        await rig.key(enterKey)
        let sent = try #require(rig.requests.first)
        #expect(sent.body.contains("First line") && sent.body.contains("Second line"))
        #expect(sent.body.contains("keep both points"))
        await rig.key(shiftReturn)
        #expect(rig.replaced == ["Two short lines."])
    }

    @Test func rule17_questionAndOtherBuiltinsRemainAvailableWhenPresetsAreDeleted() throws {
        let deleted = try config(#"{"presetCommands":{"improve":{"deleted":true},"translate":{"deleted":true}}}"#)
        let listed = names(deleted)
        #expect(listed.contains("question") && listed.contains("reply") && listed.contains("agent"))
    }
}
