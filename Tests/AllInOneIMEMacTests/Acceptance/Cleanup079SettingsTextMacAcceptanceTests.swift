import Foundation
import Testing

// Acceptance tests for the UI cleanup of 0.7.9, round 1, the Mac shell's side of group B: R5 rows 7–9, R6 (Settings:
// three titles and two lines), R7 (Settings: one word for "remove"), R8 (five long help texts) and R9.1–R9.3 ("@improve
// also translates" leaves Settings and the input menu), written from the spec (aio-notes/cleanup079/SPEC-r1.md) by a
// separate agent (AGENTS.md rule 11): the implementer never edits this file; if a test looks wrong, say so in the PR.
// The core's side is in the core's repository (MicroZ-LLC/AllInOneIME-Core), in
// Tests/AllInOneIMECoreTests/Acceptance/Cleanup079FalseTextAcceptanceTests.swift and
// Cleanup079ImproveTranslatesAcceptanceTests.swift.
//
// How it is seen. These texts are drawn inside SwiftUI views and alerts of the input method's executable target, which
// can't be imported or linked into a test (InputMenuWritesTests reads them from the sources the same way). So each
// requirement is read twice, as the user gets it:
//   - the source file the spec names (Sources/AllInOneIME/…, Sources/AllInOneIMEInstaller/Installer.swift) holds the new
//     English and Chinese text and no longer the old; and
//   - the string catalogs the app ships (Resources/Localizable.xcstrings, and the core's, read from its checkout
//     through CoreCheckout, for a key the core already has) hold the new English as a live key (not stale) whose
//     Chinese (the key's comment, the `tr("中文", …)` text) is the spec's, translated into the other 7 languages, and
//     the old English is no longer a live key (rule 3: "the catalog entry is replaced, not added beside the old one").
// In both, an interpolation (`\(name)` in the code, `%@` / `%1$@` / `%lld` in the catalog) is read as "%@", and a literal
// written in pieces joined by "+" is read whole. The search's rows for R9 are seen through the child process of
// Settings075MacTests (its variant `improveOn`: the config with `improveTranslates` true).
//
// Assumptions where the spec leaves a choice:
// 1. R5 row 7 gives only the changed part of the installer's sentence ("… At the start of a line in any text field, type
//    @, then whatever you want, …"): that part is checked, the rest of the text is as today.
// 2. R6.1: `kiro-session` is `sessionName` and `Kiro CLI` the agent's name, so both are interpolations ("%@").
// 3. R6.3 ("the row under the header does not repeat the header"): the card's file says "Removed candidates" once (its
//    header), and keeps the count line and "None yet".
// 4. R7 row 7: the four buttons are told by what they set (`remove` in SettingsLongLists.swift, `refusedToDelete` and
//    `pluginToRemove` in SettingsWindow.swift).
// 5. R8 text 2: "no sentence added for voice input" and the cost "the voice sentence of text 2 is removed": the voice
//    sentence is gone.
// 6. R9.2's row is checked in the source as the window's other restore rows are written (`RestoreDefaultRow` under
//    `if model.config.improveTranslates`, its note `RestoreDefaultRow.defaultIs(tr("关", "Off"))`, its title ending in
//    `tr("开", "On")`, its button setting the value false); what the search finds is checked through the child.
@Suite(.serialized)
struct Cleanup079SettingsTextMacAcceptanceTests {
    typealias T = Cleanup079MacText

    // MARK: - R5 rows 7, 8, 9

    @Test func r5_7_theInstallersLastDialogSaysTheStartOfALine() throws {
        let source = try T.source("Sources/AllInOneIMEInstaller/Installer.swift")
        T.expectHas(source, "At the start of a line in any text field, type @, then whatever you want, ", "Installer.swift")
        T.expectHas(source, "在任意输入框的行首打 @，后面想说什么就打什么", "Installer.swift")
        T.expectHasNot(source, "In any text field, type @", "Installer.swift")
        T.expectHasNot(source, "在任意输入框里先打 @", "Installer.swift")
        try T.expectCatalog(containing: "At the start of a line in any text field, type @, then whatever you want, ",
                            chinese: "在任意输入框的行首打 @，后面想说什么就打什么")
        try T.expectNoLiveKey(containing: "In any text field, type @")
    }

    @Test func r5_8_noExtensionsYetQuotesTheButtonsName() throws {
        let english = "No extensions yet. Put scripts, extension bundles or Raycast Script Commands in a folder under “Folders and sources…”."
        let chinese = "还没有扩展。把脚本、扩展包或 Raycast 的脚本命令放进「文件夹和来源…」里的文件夹就行。"
        let source = try T.source("Sources/AllInOneIME/SettingsWindow.swift")
        T.expectHas(source, english, "SettingsWindow.swift")
        T.expectHas(source, chinese, "SettingsWindow.swift")
        T.expectHasNot(source, "in a folder under Folders and sources….", "SettingsWindow.swift")
        try T.expectCatalog(english, chinese: chinese)
        try T.expectNoLiveKey("No extensions yet. Put scripts, extension bundles or Raycast Script Commands in a folder under Folders and sources….")
    }

    @Test func r5_9_aChangedPluginSaysItChangedSinceTurnedOnInChinese() throws {
        let english = "Changed since you turned it on (its hosts, prefix, queries or script), so it's off: turn it on again to use it."
        let chinese = "打开以后它改过（联系的网址、前缀、查询或脚本），已经关掉：要用的话再打开一次。"
        let source = try T.source("Sources/AllInOneIME/PluginCompletionsSettings.swift")
        T.expectHas(source, chinese, "PluginCompletionsSettings.swift")
        T.expectHas(source, english, "PluginCompletionsSettings.swift")  // English does not change
        T.expectHasNot(source, "插件更新后变了", "PluginCompletionsSettings.swift")
        try T.expectCatalog(english, chinese: chinese)
    }

    // MARK: - R6 Settings: three titles and two lines

    @Test func r6_1_aCLIsCardSaysConversation() throws {
        let source = try T.source("Sources/AllInOneIME/AIPicker.swift")
        let texts: [(String, String)] = [
            ("Conversation", "对话"),
            ("Each @question starts a new conversation. Start Over begins one now; the old one stays in %@'s history, as “%@”.",
             "每个 @question 都开一个新对话。「重新开始」现在就换一个；旧的还在 %@ 的历史里，名字是「%@」。"),
            ("✓ The next question starts a new conversation", "✓ 下一个问题开一个新对话"),
        ]
        for (english, chinese) in texts {
            T.expectHas(source, "\"" + english + "\"", "AIPicker.swift")
            T.expectHas(source, "\"" + chinese + "\"", "AIPicker.swift")
            try T.expectCatalog(english, chinese: chinese)
        }
        for old in ["Session: %@", "会话：", "starts a new session", "新会话", "Each @question conversation is a new one here"] {
            T.expectHasNot(source, old, "AIPicker.swift")
        }
        for old in ["Session: %@", "✓ The next question starts a new session"] { try T.expectNoLiveKey(old) }
        try T.expectNoLiveKey(containing: "Each @question conversation is a new one here")
        // Must not change: the button and what names the AI.
        T.expectHas(source, "\"Start Over\"", "AIPicker.swift")
        T.expectHas(source, "startOver()", "AIPicker.swift")
    }

    @Test func r6_2_commonHasNoCommandsAndFeaturesHeader() throws {
        let source = try T.source("Sources/AllInOneIME/SettingsPages.swift")
        T.expectHasNot(source, "Commands and features", "SettingsPages.swift")
        T.expectHasNot(source, "命令与功能", "SettingsPages.swift")
        try T.expectNoLiveKey("Commands and features")
        // Must not change: "Translate to" stays where it is, in Common's commands section.
        T.expectHas(source, "outputLanguagesRow", "SettingsPages.swift")
        T.expectHas(source, "case .commands", "SettingsPages.swift")
    }

    @Test func r6_3_removedCandidatesSaysItsNameOnce() throws {
        let source = try T.source("Sources/AllInOneIME/RemovedCandidatesSettings.swift")
        #expect(T.count(source, "\"Removed candidates\"") == 1, "the card says \"Removed candidates\" \(T.count(source, "\"Removed candidates\"")) times")
        #expect(T.count(source, "\"删掉的候选词\"") == 1, "the card says 「删掉的候选词」 \(T.count(source, "\"删掉的候选词\"")) times")
        // The row's one line: the count, or None yet.
        for text in ["\"%@, the newest first\"", "\"%@ 个，新的在前\"", "\"None yet\"", "\"还没有\""] {
            T.expectHas(source, text, "RemovedCandidatesSettings.swift")
        }
        T.expectHas(source, "SectionTitle(", "RemovedCandidatesSettings.swift")
    }

    @Test func r6_4_chooseTheAIsHelpIsOneClause() throws {
        let source = try T.source("Sources/AllInOneIME/SettingsSearch.swift")
        T.expectHas(source, "\"Pick the AI your @ commands use\"", "SettingsSearch.swift")
        T.expectHas(source, "\"选 @ 命令用的 AI\"", "SettingsSearch.swift")
        T.expectHasNot(source, "what has to be fast may go to a faster one", "SettingsSearch.swift")
        T.expectHasNot(source, "要快的功能可能交给更快的 AI", "SettingsSearch.swift")
        try T.expectCatalog("Pick the AI your @ commands use", chinese: "选 @ 命令用的 AI")
        try T.expectNoLiveKey("Pick the AI your @ commands use; with a CLI, what has to be fast may go to a faster one")
    }

    @Test func r6_5_commonsLastLineIsShort() throws {
        let source = try T.source("Sources/AllInOneIME/SettingsPages.swift")
        T.expectHas(source, "\"%@ more settings are in More Settings.\"", "SettingsPages.swift")
        T.expectHas(source, "\"另外 %@ 项在「更多设置」里。\"", "SettingsPages.swift")
        T.expectHasNot(source, "rarely change", "SettingsPages.swift")
        T.expectHasNot(source, "不常改的", "SettingsPages.swift")
        try T.expectCatalog("%@ more settings are in More Settings.", chinese: "另外 %@ 项在「更多设置」里。")
        try T.expectNoLiveKey("%@ settings you rarely change are in More Settings, in %@ groups; or just say what to change above.")
    }

    // MARK: - R7 One word for "remove"

    /// The editor's destructive button (it removes the command, a preset's or a prompt command's) says Remove / 移除, and
    /// no "Delete" is left in the editor or live in the catalogs.
    @Test func r7_1_theAICommandEditorSaysRemove() throws {
        let source = try T.source("Sources/AllInOneIME/AICommandsSettings.swift")
        let destructive = T.matches(source, #"Button\((tr\("[^"]*", "[^"]*"\)), role: \.destructive\)"#)
        #expect(!destructive.isEmpty, "AICommandsSettings.swift: no destructive button")
        for label in destructive { #expect(label == "tr(\"移除\", \"Remove\")", "the editor's destructive button: \(label)") }
        T.expectHasNot(source, ", \"Delete\"", "AICommandsSettings.swift")
        T.expectHasNot(source, "\"删除\"", "AICommandsSettings.swift")
        try T.expectNoLiveKey("Delete")
        try T.expectCatalog("Remove", chinese: "移除")
    }

    /// Addendum after the review of group B: after Remove, a preset's row says "Removed" / 已移除 (with Add Back); the help
    /// above the list says 移除后还能加回来; the keychain failure says 没能从钥匙串里移除.
    @Test func r7_theStateTheHelpAndTheFailureSayRemove() throws {
        let editor = try T.source("Sources/AllInOneIME/AICommandsSettings.swift")
        T.expectHas(editor, "\"已移除\", \"Removed\"", "AICommandsSettings.swift")
        T.expectHasNot(editor, "\"Deleted\"", "AICommandsSettings.swift")
        T.expectHasNot(editor, "已删除", "AICommandsSettings.swift")
        try T.expectCatalog("Removed", chinese: "已移除")
        let window = try T.source("Sources/AllInOneIME/SettingsWindow.swift")
        T.expectHas(window, "移除后还能加回来", "SettingsWindow.swift")
        T.expectHasNot(window, "删掉后还能加回来", "SettingsWindow.swift")
        let plugins = try T.source("Sources/AllInOneIME/PluginCompletionsSettings.swift")
        T.expectHas(plugins, "没能从钥匙串里移除", "PluginCompletionsSettings.swift")
        T.expectHasNot(plugins, "没能从钥匙串里删除", "PluginCompletionsSettings.swift")
    }

    /// Addendum after the review of group B, widened by the second review: in es and fr every live entry of the app's
    /// catalog whose English holds "remove" in any case says Quitar / Retirer, never Eliminar / Supprimer (the stems
    /// "elimin", "supprim", any case). The one exception, named: an entry whose English says "delete" too (the
    /// uninstaller's "removes it from your input sources, and deletes the input method"), where the deleting is
    /// Eliminar / Supprimer. The core's catalog: Cleanup079RemoveWordAcceptanceTests.
    @Test func r7_spanishAndFrenchSayQuitarAndRetirerInTheAppsCatalog() throws {
        let removes = try T.appEntries().filter {
            let english = $0.english ?? $0.key
            return english.range(of: "remove", options: .caseInsensitive) != nil && english.range(of: "delete", options: .caseInsensitive) == nil
        }
        #expect(removes.count >= 10, "the premise: the app's remove entries: \(removes.map(\.key))")
        var wrong: [String] = []
        for entry in removes.sorted(by: { $0.key < $1.key }) {
            if let es = entry.translations["es"], es.range(of: "elimin", options: .caseInsensitive) != nil { wrong.append("es \(entry.key): \(es)") }
            if let fr = entry.translations["fr"], fr.range(of: "supprim", options: .caseInsensitive) != nil { wrong.append("fr \(entry.key): \(fr)") }
        }
        #expect(wrong.isEmpty, "not Quitar / Retirer:\n\(wrong.joined(separator: "\n"))")
    }

    @Test func r7_2_3_keyRowsAndTheirAlertSayRemove() throws {
        let source = try T.source("Sources/AllInOneIME/KeyRow.swift")
        T.expectHasNot(source, "删除", "KeyRow.swift")
        for (key, english, chinese) in [("keyRow.delete", "Remove…", "移除…"), ("remove.delete", "Remove", "移除")] {
            let entry = try #require(try T.liveEntry(key: key), "no catalog entry \(key)")
            #expect(entry.chinese == chinese, "\(key): its Chinese is \(entry.chinese ?? "none")")
            #expect(entry.english == english, "\(key): its English is \(entry.english ?? "none")")
        }
    }

    @Test func r7_4_5_theAlertsSayRemoveInChinese() throws {
        let window = try T.source("Sources/AllInOneIME/SettingsWindow.swift")
        for text in ["从你所有的 Mac 上移除 Notion 令牌？", "从这台 Mac 上移除 Notion 令牌？", "从你所有的 Mac 上移除「%@」？", "从这台 Mac 上移除「%@」？"] {
            T.expectHas(window, text, "SettingsWindow.swift")
        }
        let plugins = try T.source("Sources/AllInOneIME/PluginCompletionsSettings.swift")
        for text in ["从你所有的 Mac 上移除「%@」？", "从这台 Mac 上移除「%@」？"] { T.expectHas(plugins, text, "PluginCompletionsSettings.swift") }
        for old in ["上删除 Notion 令牌", "上删除「"] {
            T.expectHasNot(window, old, "SettingsWindow.swift")
            T.expectHasNot(plugins, old, "PluginCompletionsSettings.swift")
        }
        try T.expectCatalog("Remove the Notion token from all your Macs?", chinese: "从你所有的 Mac 上移除 Notion 令牌？")
        try T.expectCatalog("Remove the Notion token from this Mac?", chinese: "从这台 Mac 上移除 Notion 令牌？")
        try T.expectCatalog("Remove “%@” from all your Macs?", chinese: "从你所有的 Mac 上移除「%@」？")
        try T.expectCatalog("Remove “%@” from this Mac?", chinese: "从这台 Mac 上移除「%@」？")
    }

    @Test func r7_6_theICloudDialogSaysRemove() throws {
        let source = try T.source("Sources/AllInOneIME/ICloudSyncSettings.swift")
        T.expectHas(source, "要从所有 Mac 上移除某个密钥，在同步开着时点它的「移除…」。", "ICloudSyncSettings.swift")
        T.expectHasNot(source, "删除一个 key", "ICloudSyncSettings.swift")
        T.expectHasNot(source, "「删除…」", "ICloudSyncSettings.swift")
        try T.expectCatalog(containing: "use its Remove… while sync is on.", chinese: "要从所有 Mac 上移除某个密钥，在同步开着时点它的「移除…」。")
    }

    @Test func r7_7_aRemoveThatAsksFirstHasAnEllipsis() throws {
        let lists = try T.source("Sources/AllInOneIME/SettingsLongLists.swift")
        #expect(T.count(lists, "\"移除\", \"Remove\")") == 0, "SettingsLongLists.swift: a Remove without …")
        #expect(T.count(lists, "\"移除…\", \"Remove…\")") >= 2, "SettingsLongLists.swift: \(T.count(lists, "\"移除…\", \"Remove…\")")) Remove…")
        let window = try T.source("Sources/AllInOneIME/SettingsWindow.swift")
        for action in ["refusedToDelete", "pluginToRemove"] {
            let labels = T.buttonLabels(window, settingFirst: action)
            #expect(!labels.isEmpty, "SettingsWindow.swift: no button that sets \(action)")
            for label in labels { #expect(label == "tr(\"移除…\", \"Remove…\")", "the button that sets \(action): \(label)") }
        }
        try T.expectCatalog("Remove…", chinese: "移除…")
    }

    /// Must not change: Forget, Forget All, Clear History, Restore Default, Remove Pack.
    @Test func r7_theOtherWordsStay() throws {
        for (english, chinese) in [("Forget", "忘掉"), ("Forget All", "全部忘掉"), ("Clear History", "清除历史"),
                                   ("Restore Default", "恢复默认"), ("Remove Pack", "移除语言包")] {
            try T.expectCatalog(english, chinese: chinese)
        }
    }

    // MARK: - R8 Five long help texts

    /// Text 4 as the addendum after the review of group B words it (116 characters; the wording merged before it must go).
    static let helpTexts: [(file: String, english: String, chinese: String?, limit: Int, old: [String])] = [
        ("Sources/AllInOneIME/SettingsSearch.swift",
         "After @, this Mac reads the text you can see in the window you type in (never a password field, no screen capture). It leaves the Mac only with a request that takes it; @agent and @reply also take the Chrome page. Needs Accessibility.",
         "打 @ 以后，这台 Mac 会读你打字的那个窗口里看得到的文字（不读密码框，不截屏）。只有带上它的请求才把它发出去；@agent 和 @reply 也带上 Chrome 的网页。需要「辅助功能」权限。",
         234, ["While you type after @ or @question, this Mac reads"]),
        ("Sources/AllInOneIME/Updates.swift",
         "AllInOneIME now has its own system identity, so macOS asks again for the permissions you gave it. Allow them when macOS asks; Troubleshoot… lists those still to allow. In your input sources, it's listed under English.",
         "AllInOneIME 现在有了自己的系统身份，所以 macOS 会重新询问你给过它的权限。macOS 询问时选允许；「排查问题…」会列出还没允许的。在输入法列表里，它在「英语」下面。",
         217, ["Accessibility (reading the selection, autocomplete)"]),
        ("Sources/AllInOneIME/SettingsWindow.swift",
         "A regular input method: %@. For everything else, type @ at the start of a line and say what you want.",
         "平时就是普通输入法：%@。别的事，在行首打 @，再打你想做的事。",
         115, ["Type @ first for commands"]),
        ("Sources/AllInOneIME/SettingsWindow.swift",
         "The AI drafts an issue from the versions and the kinds of keys, events and settings, never your text. You submit it.",
         "AI 按版本号和按键、事件、设置的种类写一份草稿，不含你打的字。你看过以后，在 GitHub 上提交。",
         116, ["The AI drafts an issue from what you just did", "The AI drafts an issue from the kinds of keys and events, never your text",
               "AI 按按键和事件的种类写一份草稿"]),
        ("Sources/AllInOneIME/PrivacySettings.swift",
         "Tells the AI which messages in the window are yours. Sent only with a request that takes the window; empty sends nothing.",
         nil, 121, ["Used to tell which messages in the window in front are yours"]),
    ]

    @Test(arguments: 0..<5)
    func r8_eachHelpTextIsShort(_ index: Int) throws {
        let text = Self.helpTexts[index]
        let name = (text.file as NSString).lastPathComponent
        let source = try T.source(text.file)
        T.expectHas(source, "\"" + text.english + "\"", name)
        for old in text.old { T.expectHasNot(source, old, name) }
        // "the English of each text is at most the number in the table" (text 3 with "English, Chinese" for its languages).
        let shown = text.english.replacingOccurrences(of: "%@", with: "English, Chinese")
        #expect(shown.count <= text.limit, "text \(index + 1): \(shown.count) characters, more than \(text.limit)")
        // Text 5's Chinese does not change.
        let chinese = text.chinese ?? "读眼前的内容时用来分清哪些消息是你发的，回复和总结才不会弄反。只随带上眼前内容的请求发送；不填就不发。"
        T.expectHas(source, "\"" + chinese + "\"", name)
        try T.expectCatalog(text.english, chinese: chinese)
        for old in text.old { try T.expectNoLiveKey(containing: old) }
    }

    @Test func r8_theMoveTextHasNoVoiceSentence() throws {
        let source = try T.source("Sources/AllInOneIME/Updates.swift")
        T.expectHasNot(source, "Voice input asks for the microphone and speech recognition again too.", "Updates.swift")
        try T.expectNoLiveKey("Voice input asks for the microphone and speech recognition again too.")
    }

    /// Must not change: text 1's other form (the front window's reading off) and the controls beside the texts.
    @Test func r8_theOtherFormOfText1Stays() throws {
        let english = "The address and what's on screen go along, never a password field; needs Accessibility."
        T.expectHas(try T.source("Sources/AllInOneIME/SettingsSearch.swift"), "\"" + english + "\"", "SettingsSearch.swift")
        try T.expectCatalog(english, chinese: "网址和屏幕上看得到的内容也一起带上，不读密码框；需要「辅助功能」权限。")
        T.expectHas(try T.source("Sources/AllInOneIME/SettingsWindow.swift"), "ReportIssueButton(", "SettingsWindow.swift")
    }

    // MARK: - R9.1–R9.3 "@improve also translates" leaves Settings and the input menu

    @Test func r9_1_theAICommandsSectionHasNoSwitch() throws {
        let source = try T.source("Sources/AllInOneIME/SettingsWindow.swift")
        #expect(T.count(source, "Toggle(isOn: $model.config.improveTranslates)") == 0, "the switch is still in Settings › AI › AI Commands")
    }

    @Test func r9_2_onARestoreDefaultRowTakesItsPlace() throws {
        let source = try T.source("Sources/AllInOneIME/SettingsWindow.swift")
        let block = try #require(T.block(source, after: "if model.config.improveTranslates", length: 900),
                                 "no row shown only while improveTranslates is on")
        T.expectHas(block, "RestoreDefaultRow(", "the row shown while improveTranslates is on")
        T.expectHas(block, "tr(\"开\", \"On\")", "its title")
        T.expectHas(block, "RestoreDefaultRow.defaultIs(tr(\"关\", \"Off\"))", "its note")
        T.expectHas(block, "improveTranslates = false", "its button")
        #expect(block.contains("improveTranslates.title") || block.contains("\"@improve also translates\""), "its title names the row: \(block)")
        #expect(block.contains(".settingsRow(.improveTranslates"), "the row is the search's improveTranslates row: \(block)")
    }

    /// As the sidebar's search finds rows (Settings075MacTests' child): off (the default), the row isn't there to find;
    /// on, its restore row is found by the row's words, on the AI page.
    @Test func r9_2_theSearchFindsTheRestoreRowOnlyWhileItIsOn() throws {
        typealias Ask = Settings075Child.Ask
        let queries = ["title:improveTranslates", "@improve", "improve translate"]
        var asks: [Ask] = []
        for variant in [Settings075Child.Variant.plain, .improveOn] {
            asks += ["en", "zh"].flatMap { interface in queries.map { Ask(variant, interface, $0) } }
        }
        let report = try Settings075Child.run(asks)
        for ask in asks {
            let found = try #require(report.found(ask), "\(ask) not searched: \(report)")
            let rows = found.filter { $0.row == "improveTranslates" }
            if ask.variant == .plain {
                #expect(rows.isEmpty, "\(ask): off, there is no row to find: \(found)")
            } else {
                #expect(rows == [.init("improveTranslates", "ai")], "\(ask): \(found)")
            }
        }
    }

    /// In any case: the menu's code (comments left out) never says "also translates", 同时翻译 or the setting's name, but
    /// in `SettingsSpot`'s list of rows declared in the same file.
    @Test func r9_3_theInputMenuHasNoImproveTranslatesItem() throws {
        let code = T.withoutComments(try T.source("Sources/AllInOneIME/InputMenu.swift")).lowercased()
        let lines = code.components(separatedBy: "\n").filter { !($0.trimmingCharacters(in: .whitespaces).hasPrefix("case ") && $0.contains("improvetranslates,")) }
        let menu = lines.joined(separator: "\n")
        T.expectHasNot(menu, "also translates", "InputMenu.swift")
        T.expectHasNot(menu, "同时翻译", "InputMenu.swift")
        T.expectHasNot(menu, "improvetranslates", "InputMenu.swift")
        #expect(code.contains("case aicommands, improvetranslates,"), "the premise: SettingsSpot still lists the row")
        try T.expectNoLiveKey("@improve Also Translates")
        try T.expectNoLiveKey("@improve also translates: On")  // the restore row's title is built from parts, no key of its own
    }

    /// Must not change: the settings page's line for the key (English and Simplified Chinese); the search's words for the row.
    @Test func r9_theKeysDocumentationAndWordsStay() throws {
        T.expectHas(try T.source("docs/settings.md"), "| `improveTranslates` |", "docs/settings.md")
        T.expectHas(try T.source("docs/zh-CN/settings.md"), "| `improveTranslates` |", "docs/zh-CN/settings.md")
        T.expectHas(try T.source("Sources/AllInOneIME/SettingsSearch.swift"), "case .improveTranslates", "SettingsSearch.swift")
    }
}

/// Reading the sources and the catalogs as the user's text: interpolations as "%@", pieces joined by "+" read whole.
enum Cleanup079MacText {
    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    /// `path`'s text (relative to the repository), its literals' interpolations as "%@" and `"…" + "…"` joined.
    static func source(_ path: String) throws -> String {
        let text = try String(contentsOf: repository.appendingPathComponent(path), encoding: .utf8)
        return joined(interpolationsAsArguments(text))
    }

    /// `\( … )` (balanced, nested parentheses and all) as "%@".
    static func interpolationsAsArguments(_ text: String) -> String {
        var out = "", chars = Array(text), index = 0
        while index < chars.count {
            if chars[index] == "\\", index + 1 < chars.count, chars[index + 1] == "(" {
                var depth = 0
                index += 1
                while index < chars.count {
                    if chars[index] == "(" { depth += 1 }
                    if chars[index] == ")" { depth -= 1; if depth == 0 { break } }
                    index += 1
                }
                out += "%@"
            } else {
                out.append(chars[index])
            }
            index += 1
        }
        return out
    }

    /// `"abc" + "def"` (across lines too) as `"abcdef"`.
    static func joined(_ text: String) -> String {
        text.replacingOccurrences(of: #""\s*\+\s*""#, with: "", options: .regularExpression)
    }

    static func count(_ text: String, _ part: String) -> Int { text.components(separatedBy: part).count - 1 }

    /// `text` without its `//` comments (a "//" after the start of a line or a space: not a URL's).
    static func withoutComments(_ text: String) -> String {
        text.replacingOccurrences(of: #"(?m)(^|\s)//.*$"#, with: "$1", options: .regularExpression)
    }

    /// The first capture group of each match of `pattern` in `text`.
    static func matches(_ text: String, _ pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range(at: 1)) }
    }

    /// The live entries of the app's own catalog (Resources/Localizable.xcstrings) alone.
    static func appEntries() throws -> [Entry] { try entries.get().filter { $0.catalog == "Resources/Localizable.xcstrings" } }

    static func expectHas(_ text: String, _ part: String, _ place: String, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(text.contains(part), "\(place) doesn't say \"\(part)\"", sourceLocation: sourceLocation)
    }

    static func expectHasNot(_ text: String, _ part: String, _ place: String, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(!text.contains(part), "\(place) still says \"\(part)\"", sourceLocation: sourceLocation)
    }

    /// `length` characters of `text` from the first `start`.
    static func block(_ text: String, after start: String, length: Int) -> String? {
        guard let range = text.range(of: start) else { return nil }
        return String(text[range.lowerBound...].prefix(length))
    }

    /// The labels (`tr(…)`) of the buttons whose action begins by setting `variable` (`Button(tr(…)) { variable = …`).
    static func buttonLabels(_ text: String, settingFirst variable: String) -> [String] {
        let pattern = #"Button\((tr\("[^"]*", "[^"]*"\))\)\s*\{\s*"# + NSRegularExpression.escapedPattern(for: variable) + #"\s*="#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range(at: 1)) }
    }

    // MARK: The catalogs

    struct Entry {
        var catalog: String
        var key: String
        var english: String?
        var chinese: String?
        var translations: [String: String]
    }

    static let others = ["de", "es", "fr", "ja", "ko", "pt-BR", "zh-Hant"]

    /// The live (not stale) entries of the app's catalog and the core's, keys and texts with their arguments as "%@".
    static let entries: Result<[Entry], Error> = Result {
        var all: [Entry] = []
        // The app's catalog is in this repository; the core's is in its checkout (CoreCheckout: it fails, never
        // skips, when the checkout isn't there).
        let catalogs: [(name: String, url: URL)] = [
            ("Resources/Localizable.xcstrings", repository.appendingPathComponent("Resources/Localizable.xcstrings")),
            ("the core's Resources/Localizable.xcstrings", try CoreCheckout.file("Resources/Localizable.xcstrings")),
        ]
        for (path, url) in catalogs {
            let data = try Data(contentsOf: url)
            guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let strings = root["strings"] as? [String: Any] else { continue }
            for (key, value) in strings {
                guard let entry = value as? [String: Any], entry["extractionState"] as? String != "stale" else { continue }
                let translations = (entry["localizations"] as? [String: Any] ?? [:]).compactMapValues {
                    (($0 as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
                }.mapValues(plain)
                all.append(Entry(catalog: path, key: key, english: plain(translations["en"] ?? key), chinese: (entry["comment"] as? String).map(plain),
                                 translations: translations))
            }
        }
        return all
    }

    /// "%1$@", "%lld" … as "%@".
    static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: #"%(\d+\$)?(@|lld|ld|d)"#, with: "%@", options: .regularExpression)
    }

    static func liveEntry(key: String) throws -> Entry? { try entries.get().first { $0.key == key } }

    /// A live key whose English is `english` (or, keyed, whose English text is), with `chinese` its Chinese and a
    /// translation in each of the other 7 languages.
    static func expectCatalog(_ english: String, chinese: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let matching = try entries.get().filter { $0.english == plain(english) || plain($0.key) == plain(english) }
        guard !matching.isEmpty else {
            Issue.record("no live catalog entry \"\(english)\"", sourceLocation: sourceLocation)
            return
        }
        #expect(matching.contains { $0.chinese == plain(chinese) }, "\"\(english)\": its Chinese is \(matching.map { $0.chinese ?? "none" }), not \"\(chinese)\"",
                sourceLocation: sourceLocation)
        for entry in matching where entry.chinese == plain(chinese) {
            let missing = others.filter { (entry.translations[$0] ?? "").isEmpty }
            #expect(missing.isEmpty, "\"\(english)\": not translated into \(missing)", sourceLocation: sourceLocation)
        }
    }

    /// A live key whose English holds `part`, with Chinese holding `chinese`.
    static func expectCatalog(containing part: String, chinese: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let matching = try entries.get().filter { ($0.english ?? $0.key).contains(plain(part)) }
        #expect(matching.contains { $0.chinese?.contains(plain(chinese)) == true },
                "no live catalog entry with \"\(part)\" and 「\(chinese)」: \(matching.map { $0.chinese ?? "none" })", sourceLocation: sourceLocation)
    }

    static func expectNoLiveKey(_ english: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let left = try entries.get().filter { plain($0.key) == plain(english) }
        #expect(left.isEmpty, "the old key is still live in the catalog: \"\(english)\"", sourceLocation: sourceLocation)
    }

    static func expectNoLiveKey(containing part: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let left = try entries.get().filter { plain($0.key).contains(plain(part)) || ($0.english ?? "").contains(plain(part)) }
        #expect(left.isEmpty, "an old text is still live in the catalog: \(left.map(\.key))", sourceLocation: sourceLocation)
    }
}
