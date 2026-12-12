import AllInOneIMECore
import AppKit

extension SelfTest {
    /// One section alone, once `run` has set up what every section shares: clipboard history's (`--clipboard-only`), or
    /// the AI commands' images and their conversation's text selected and line edited (`--ai-commands-only`). Nil:
    /// neither, the whole run goes on.
    static func sectionOnly(clipboard: Bool, aiCommands: Bool, _ controller: AllInOneIMEInputController, _ client: FakeTextClient,
                            snapshotDirectory: URL, userConfig: Data?) -> Int32? {
        if clipboard { return clipboardOnly(controller, client, snapshotDirectory: snapshotDirectory, userConfig: userConfig) }
        guard aiCommands else { return nil }
        controller.ensureEngine()
        testAICommandImages(controller, client, snapshotDirectory: snapshotDirectory)
        testChatEditing(controller, client, snapshotDirectory: snapshotDirectory)  // its text selected, its line edited
        controller.deactivateServer(client)
        check((try? Data(contentsOf: Config.userURL)) == userConfig, "the user's config was left unchanged")
        return summary()
    }

    /// The AI commands' images (0.7.8; `--ai-commands-only`): the conversation of `@improve` (round 1 and 2), of
    /// `@translate` into English and Japanese (round 1 and 2) and of a prompt command (`@weekly`, round 1), each light and
    /// dark, and Settings → AI with the AI commands' list, then with `@improve`'s editor open. No AI is asked: canned
    /// answers behind the on-device model's interface (`CannedChatModel`), by the text each round sends. Made-up text
    /// only. The panel and the window are drawn offscreen: the screen may be locked.
    static func testAICommandImages(_ controller: AllInOneIMEInputController, _ client: FakeTextClient, snapshotDirectory: URL) {
        section("AI commands: the conversation and Settings → AI commands (canned answers, no AI asked)")
        let saved = (converter: controller.services.converter, settings: settings, load: controller.services.loadSettings,
                     secure: controller.services.secureInputActive, clipboard: controller.readClipboard)
        defer {
            controller.commitComposition(client)
            (controller.services.converter, settings, controller.services.loadSettings) = (saved.converter, saved.settings, saved.load)
            (controller.services.secureInputActive, controller.readClipboard) = (saved.secure, saved.clipboard)
            controller.applySettings()
        }
        settings.provider = .apple
        settings.uiLanguage = "zh"
        settings.setOrder([.english, OutputLanguage("ja")])
        settings.customCommands = [CustomCommand(name: "weekly", type: .prompt, summary: "整理成周报",
                                                 prompt: "把下面的要点整理成一份简短的周报，按时间顺序，只写给出的事实。只给一个版本。")]
        let fixed = settings
        controller.services.converter = Converter(loadConfig: { fixed }, appleModel: aiCommandAnswers())
        controller.services.loadSettings = { fixed }
        controller.services.secureInputActive = { false }  // a locked screen's secure input: nothing here leaves the Mac
        controller.applySettings()
        controller.setCommands(Command.catalog(fixed.customCommands), recheck: true)
        controller.composer.setInputMode(.english)
        aiCommandConversations(controller, client, snapshotDirectory: snapshotDirectory)
        aiCommandsSettingsImages(fixed, snapshotDirectory: snapshotDirectory)
    }

    /// The texts the images type, and the canned answer to each (`CannedChatModel`, by what each round sends).
    private enum AIImageText {
        static let improve = "明天会议我来不了了，帮我跟大家说一下", improveMore = "发给老板的，再客气一点"
        static let translate = "这个功能下周上线", translateMore = "英文更口语一点"
        static let weekly = "周一修好登录 bug，周三上线新首页，周五和设计对齐下个版本"
    }

    private static func aiCommandAnswers() -> CannedChatModel {
        func drafts(_ versions: [(String, String)]) -> String {
            "```drafts\n" + versions.map { $0.0.isEmpty ? $0.1 : "label: \($0.0)\n\($0.1)" }.joined(separator: "\n---\n") + "\n```"
        }
        return CannedChatModel(answers: [
            AIImageText.improve: drafts([("自然", "明天的会议我没法参加了，麻烦帮我跟大家说一声。"), ("正式", "抱歉，我明天无法出席会议，烦请代为转告各位。"),
                                         ("简短", "明天的会我去不了，帮我说一声。")]),
            AIImageText.improveMore: drafts([("客气", "王总，不好意思，明天的会议我临时有事无法参加，麻烦您帮我和大家说明一下，谢谢！"),
                                             ("请假", "王总您好，明天的会议我因故不能出席，向您请假，会后我会补看纪要。")]),
            AIImageText.translate: drafts([("", "This feature goes live next week."), ("", "この機能は来週リリースされます。")]),
            AIImageText.translateMore: drafts([("英语", "We're shipping this next week!"), ("英语", "This one's coming out next week.")]),
            AIImageText.weekly: drafts([("周报", "本周进展：\n1. 周一：修复登录 bug\n2. 周三：新首页上线\n3. 周五：与设计对齐下个版本")]),
        ])
    }

    /// @improve's rounds 1 and 2, @translate's, @weekly's round 1: checked, and drawn light and dark.
    private static func aiCommandConversations(_ controller: AllInOneIMEInputController, _ client: FakeTextClient, snapshotDirectory: URL) {
        func labels() -> [String] { controller.panelModel().rows.map(\.label).filter { !$0.isEmpty } }
        func shoot(_ name: String) {
            CandidatePanel.shared.hide()
            CandidatePanel.shared.show(controller.panelModel(), anchor: client.caretRect)
            for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                snapshot("\(name)-\(suffix)", in: snapshotDirectory, appearance: appearance)
            }
        }
        guard runAICommand("improve", AIImageText.improve, controller, client) else { return }
        check(controller.composer.isAIChat && labels() == ["1", "2", "3", "0"] && controller.panelModel().highlighted == nil,
              "@improve: versions 1–3, 0 the original, the line selected (\(labels()))")
        shoot("b-improve-round1")
        guard nextAIRound(AIImageText.improveMore, controller, client) else { return }
        check(controller.composer.chatRound == 2 && labels() == ["1", "2"], "@improve round 2: its versions, no 0 (\(labels()))")
        shoot("c-improve-round2")
        let inserted = client.inserted.count
        _ = escape(controller, client)
        check(!controller.composer.isComposing && client.inserted.count == inserted, "Esc closes, nothing inserted")

        guard runAICommand("translate", AIImageText.translate, controller, client) else { return }
        let comments = controller.panelModel().rows.filter { !$0.label.isEmpty }.map(\.comment)
        check(labels() == ["1", "2", "0"] && comments == ["英文", "日语", "原文"], "@translate: a row per language, labelled (\(comments))")
        shoot("d-translate-round1")
        guard nextAIRound(AIImageText.translateMore, controller, client) else { return }
        check(controller.composer.chatRound == 2 && labels() == ["1", "2"], "@translate round 2: its versions, no 0 (\(labels()))")
        shoot("e-translate-round2")
        _ = escape(controller, client)

        guard runAICommand("weekly", AIImageText.weekly, controller, client) else { return }
        check(labels() == ["1", "0"] && controller.panelModel().chat?.title == "@weekly · 整理成周报",
              "@weekly: one version, 0 the original (\(labels()), \(controller.panelModel().chat?.title ?? "-"))")
        shoot("f-weekly-round1")
        _ = escape(controller, client)
    }

    /// `text` put in after `@command` as a paste (⌘V: what is typed in Chinese without its pinyin), then ⏎.
    private static func runAICommand(_ command: String, _ text: String, _ controller: AllInOneIMEInputController,
                                     _ client: FakeTextClient) -> Bool {
        controller.readClipboard = { .text(text) }
        _ = press(controller, client, "@", code: 0x13, flags: .shift)
        type(command, controller, client)
        _ = press(controller, client, "\t", code: VirtualKey.tab)
        _ = press(controller, client, "v", code: 0x09, flags: .command)
        _ = pump(timeout: 2) { controller.composer.sentText == text }
        _ = enter(controller, client)
        return finishConversion(controller, "@\(command), round 1")
    }

    /// The next round's instruction pasted on the line (⌃V, the follow-up's paste), then ⏎.
    private static func nextAIRound(_ text: String, _ controller: AllInOneIMEInputController, _ client: FakeTextClient) -> Bool {
        controller.readClipboard = { .text(text) }
        _ = press(controller, client, "v", code: 0x09, flags: .control)
        _ = pump(timeout: 2) { controller.composer.refineText == text }
        _ = enter(controller, client)
        return finishConversion(controller, "round \(controller.composer.chatRound)")
    }

    /// Settings → AI, light and dark: the AI commands' list, the presets first (`a-settings-ai-commands`); then
    /// `@improve`'s editor open, its prompt edited (a version added), so that Restore Default shows
    /// (`g-settings-improve-editor`). Each from a config file of its own in `snapshotDirectory`.
    private static func aiCommandsSettingsImages(_ config: Config, snapshotDirectory: URL) {
        UIText.choice = "zh"
        var edited = config
        let prompt = config.preset(.improve).prompt.replacingOccurrences(of: "给 3 种说法", with: "给 4 种说法") + "\n4. 更口语、轻松"
        edited.presetCommands[PresetCommand.improve.rawValue] = PresetOverride(prompt: prompt)
        check(edited.preset(.improve).edited && edited.preset(.improve).prompt.hasSuffix("4. 更口语、轻松"),
              "@improve's prompt edited for the editor's image")
        let images = [("a-settings-ai-commands", "ai-commands-config.json", config, nil as String?),
                      ("g-settings-improve-editor", "ai-commands-edited-config.json", edited,
                       SettingsView.presetRow + PresetCommand.improve.rawValue)]
        defer { AICommandsList.openedForImage = nil }
        for (name, file, config, opened) in images {
            let url = snapshotDirectory.appendingPathComponent(file)
            try? config.write(to: url)
            let settingsModel = SettingsModel(configURL: url)
            AICommandsList.openedForImage = opened
            for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                SettingsImage.render(settingsModel, page: .ai, to: snapshotDirectory.appendingPathComponent("\(name)-\(suffix).png"),
                                     appearance: appearance) { _ = pump(timeout: $0) { false } }
            }
        }
    }
}
