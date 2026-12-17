import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for the UI cleanup of 0.7.9, round 1, requirement R5 ("Text that says something false"), the rows
// whose text is the core's, and the round's rule 3 for them, written from the spec (aio-notes/cleanup079/SPEC-r1.md,
// "Rules for this round" and R5) by a separate agent (AGENTS.md rule 11): the implementer never edits this file; if a
// test looks wrong, say so in the PR.
//
//   Row 1   `AIChoice.fallbackNote`, under a CLI's card in Settings › AI: with AllInOneIME Cloud the fast AI, autocomplete
//           isn't named (autocomplete never asks the Cloud: `Autocomplete.offersCloud`); every other fast AI, and no fast
//           AI, as today.
//   Rows 2, 3, 3b  Notion's messages name Settings → Commands → Notes (命令库 → 笔记).
//   Rows 4, 5  Troubleshoot's "Accessibility isn't allowed" names the commands with the Magic key (`UIText.triggered`).
//   Row 6   This Week's hint: "at the start of a line", in its 9 languages.
//   Row 10  The template of a new jargon file: the line that named the removed "jargon" rewrite style.
// The Mac shell's rows (7, 8, 9) are Tests/AllInOneIMEMacTests/Acceptance/Cleanup079SettingsTextMacAcceptanceTests.swift.
//
// Rule 3 ("For each changed English key the catalog entry is replaced, not added beside the old one"; the other 7
// languages follow by translation) is read from Core/Resources/Localizable.xcstrings: a changed key's new entry is there
// with the Chinese as its comment and a translation in each of the 7 languages, and the old key is gone (or stale).
//
// Assumptions where the spec leaves a choice:
// 1. Row 1, "the same name" in the Chinese: `AIChoice.provider(.hosted).name`, as the sentence names it today.
// 2. Rows 4 and 5 are read with the Magic key "~" set as the interface's command trigger (`UIText.commandTrigger`, scoped
//    to the test) and in the facts' config: either source of the key gives the same text.
// 3. Row 6: the 7 other languages are checked to have changed (none is still 0.7.8's sentence) and to keep "@" where
//    the trigger goes; their wording is the translators'.
struct Cleanup079FalseTextAcceptanceTests {

    // MARK: - Row 1: the note under a CLI's card

    @Test func withAllInOneIMECloudTheFastAITheNoteDoesNotNameAutocomplete() async throws {
        try #require(!Autocomplete.offersCloud(.hosted), "the premise: autocomplete never asks AllInOneIME Cloud")
        let english = await withInterfaceLanguage("en") { (AIChoice.fallbackNote(.hosted), AIChoice.provider(.hosted).name) }
        #expect(english.0 == "What has to be fast (rewriting, translating) uses \(english.1).", "\(english.0)")
        let chinese = await withInterfaceLanguage("zh") { (AIChoice.fallbackNote(.hosted), AIChoice.provider(.hosted).name) }
        #expect(chinese.0 == "改写、翻译这些要快的，自动用「\(chinese.1)」。", "\(chinese.0)")
    }

    /// Must not change: with any other fast AI autocomplete may ask it, and the note says so as today; with none, as today.
    @Test(arguments: [Provider.anthropic, .gemini, .openai, .bedrock, .apple])
    func withAnotherFastAITheNoteIsAsToday(_ fast: Provider) async {
        let english = await withInterfaceLanguage("en") { (AIChoice.fallbackNote(fast), AIChoice.provider(fast).name) }
        #expect(english.0 == "What has to be fast (rewriting, translating, autocomplete) uses \(english.1).", "\(fast): \(english.0)")
        let chinese = await withInterfaceLanguage("zh") { (AIChoice.fallbackNote(fast), AIChoice.provider(fast).name) }
        #expect(chinese.0 == "改写、翻译、续写这些要快的，自动用「\(chinese.1)」。", "\(fast): \(chinese.0)")
    }

    @Test func withNoFastAITheNoteIsAsToday() async {
        let english = await withInterfaceLanguage("en") { AIChoice.fallbackNote(nil) }
        #expect(english == "With no faster AI, autocomplete is off, and rewriting and translating go to the CLI too, more slowly.")
        let chinese = await withInterfaceLanguage("zh") { AIChoice.fallbackNote(nil) }
        #expect(chinese == "没有更快的 AI：续写关闭，改写、翻译也走 CLI，会慢一些。")
    }

    // MARK: - Rows 2, 3, 3b: Notion's messages

    @Test func notionsMessagesNameCommandsAndNotes() {
        let expected: [(NoteError, en: String, zh: String)] = [
            (.notionUnauthorized, "The Notion token isn't valid: paste a new one in Settings → Commands → Notes",
             "Notion 令牌无效：在设置 → 命令库 → 笔记里粘贴新的"),
            (.notionNotSetUp, "Notion isn't set up: Settings → Commands → Notes", "Notion 还没设置好：设置 → 命令库 → 笔记"),
            (.notionDatabaseRefused, "Notion refused the note: open Settings → Commands → Notes and press Test",
             "Notion 没有接受这条笔记：打开设置 → 命令库 → 笔记，按「测试」"),
        ]
        for (error, en, zh) in expected {
            #expect(error.message(language: "en") == en, "\(error) in English: \(error.message(language: "en"))")
            #expect(error.message(language: "zh-Hans") == zh, "\(error) in Chinese: \(error.message(language: "zh-Hans"))")
        }
    }

    /// Must not change: Notion's other messages.
    @Test func notionsOtherMessagesAreAsToday() {
        #expect(NoteError.notionNotShared.message(language: "en") == "The Notion page isn't shared with your integration: ··· → Connections")
        #expect(NoteError.folderMissing(path: "/tmp/notes").message(language: "en") == "The notes folder is gone: choose it again in Settings")
        #expect(NoteError.folderMissing(path: "/tmp/notes").message(language: "zh-Hans") == "笔记文件夹不在了：在设置里重新选择")
        #expect(NoteError.notNotionLink.message(language: "zh-Hans") == "不是 Notion 链接")
    }

    /// No message of Notion's points at Settings → Plugins any more (there is no Notes under Plugins).
    @Test func noNotionMessageNamesPlugins() {
        let all: [NoteError] = [.folderMissing(path: "/tmp/notes"), .notionUnauthorized, .notionNotShared, .notionBusy, .notionRefused(code: "x"),
                                .notionDatabaseRefused, .notionTrouble(status: 500), .offline, .notionTimedOut(seconds: 15),
                                .notionNotSetUp, .notNotionLink]
        for error in all {
            for language in ["en", "zh-Hans"] {
                let text = error.message(language: language)
                #expect(!text.contains("Plugins") && !text.contains("插件") && !text.contains("设置 → 命令 →"), "\(error), \(language): \(text)")
            }
        }
    }

    // MARK: - Rows 4, 5: Troubleshoot names the commands with the Magic key

    /// The detail of "Accessibility isn't allowed", one line per item, with the Magic key `trigger`.
    func accessibilityLines(trigger: String, chinese: Bool) -> [String] {
        var facts = Doctor.Facts()
        var config = Config.default
        config.commandTrigger = trigger
        facts.config = config
        facts.accessibility = .denied
        let found = UIText.$scopedCommandTrigger.withValue(trigger) {
            Doctor.findings(facts, chinese: chinese).filter { $0.area == .permissions && $0.status != .ok }
        }
        return (found.first?.detail ?? "").components(separatedBy: "\n")
    }

    @Test func troubleshootNamesTheCommandsWithTheMagicKey() {
        let english = accessibilityLines(trigger: "~", chinese: false)
        #expect(english.contains("• in Chrome and apps like Slack or VS Code, ~ commands may not read the selection, and ⌃V may not open clipboard history"),
                "\(english)")
        #expect(english.contains("• ~agent and ~reply can't take the Chrome page along"), "\(english)")
        let chinese = accessibilityLines(trigger: "~", chinese: true)
        #expect(chinese.contains("• 在 Chrome 和 Slack、VS Code 这类 App 里，~ 命令可能读不到选中的文字，⌃V 也可能打不开剪贴板历史"), "\(chinese)")
        #expect(chinese.contains("• ~agent 和 ~reply 带不上 Chrome 里的网页"), "\(chinese)")
        for line in english + chinese {
            #expect(!line.contains("@"), "a line still says \"@\" with the Magic key \"~\": \(line)")
        }
        let changed = zip(accessibilityLines(trigger: "@", chinese: false), english).filter { $0 != $1 }
        #expect(changed.count == 2, "the two lines that name commands follow the Magic key: \(changed)")
    }

    /// Must not change: with "@" the lines are as today; with "~" every line that names no command is the same, and a
    /// line that differs differs only by the Magic key.
    @Test func troubleshootsOtherLinesAreAsToday() {
        for chinese in [false, true] {
            let at = accessibilityLines(trigger: "@", chinese: chinese)
            let tilde = accessibilityLines(trigger: "~", chinese: chinese)
            #expect(at.count == 11 && tilde.count == at.count, "\(at)")
            #expect(at.filter { $0.contains("@") }.count == 2, "\(at)")
            for (with, without) in zip(at, tilde) where with != without {
                #expect(with.replacingOccurrences(of: "@", with: "~") == without, "\(with) / \(without)")
            }
        }
        let english = accessibilityLines(trigger: "@", chinese: false)
        #expect(english.contains("• @agent and @reply can't take the Chrome page along"), "\(english)")
    }

    // MARK: - Row 6: This Week's hint

    static let oldHints = [
        "zh-Hans": "在输入框开头打 @，可以看到全部指令", "en": "Type @ at the start of a text field to see every command",
        "zh-Hant": "在輸入框開頭打 @，可以看到全部指令", "ja": "入力欄の先頭で @ を打つと、すべてのコマンドが表示されます",
        "ko": "입력란 맨 앞에 @를 입력하면 모든 명령을 볼 수 있어요", "de": "Tippe @ am Anfang eines Textfelds, um alle Befehle zu sehen",
        "fr": "Tapez @ au début d’un champ de texte pour voir toutes les commandes",
        "es": "Escribe @ al principio de un campo de texto para ver todos los comandos",
        "pt-BR": "Digite @ no início de um campo de texto para ver todos os comandos",
    ]

    func weekHint(_ language: String) -> String? {
        WeekStatsText(WeekStats(salt: Data(repeating: 0x5A, count: 32)).snapshot(for: .current), language: language).commandHint
    }

    @Test func thisWeeksHintSaysTheStartOfALine() {
        #expect(weekHint("en") == "Type @ at the start of a line to see every command", "\(String(describing: weekHint("en")))")
        #expect(weekHint("zh-Hans") == "在行首打 @，可以看到全部命令", "\(String(describing: weekHint("zh-Hans")))")
        // Addendum after the review of group B: zh-Hant keeps its word 指令.
        #expect(weekHint("zh-Hant") == "在行首打 @，可以看到全部指令", "\(String(describing: weekHint("zh-Hant")))")
        for (language, old) in Self.oldHints.sorted(by: { $0.key < $1.key }) {
            let hint = weekHint(language)
            #expect(hint != nil && hint != old, "\(language): still 0.7.8's \"\(old)\"")
            #expect(hint?.contains("@") == true, "\(language): \(String(describing: hint))")
        }
    }

    // MARK: - Row 10: the template of a new jargon file

    @Test func theJargonTemplateNoLongerNamesTheRemovedStyle() {
        let lines = JargonLibrary.template.components(separatedBy: "\n")
        #expect(lines.contains("# @improve 的提示词里提到「黑话」时，模型会优先用这里的词；候选里会注明用到的词是什么意思。"), "\(lines)")
        #expect(!JargonLibrary.template.contains("改写风格"), "\(JargonLibrary.template)")
        // Must not change: the other lines.
        #expect(lines.first == "# AllInOneIME 黑话库：每行一个词，后面可以加解释，用「：」「=」或 Tab 隔开。# 开头的行会被忽略。")
        for line in ["# 例：", "# bandwidth：精力、时间", "# 抓手：着力点"] { #expect(lines.contains(line), "\(line)") }
        #expect(lines.filter { $0.hasPrefix("#") }.count == 5, "\(lines)")
    }

    // MARK: - Rule 3: the catalog entry replaced, translated

    static let catalogURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources/Localizable.xcstrings")
    static let others = ["de", "es", "fr", "ja", "ko", "pt-BR", "zh-Hant"]

    static func strings() throws -> [String: [String: Any]] {
        let root = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: catalogURL)) as? [String: Any])
        let strings = try #require(root["strings"] as? [String: Any])
        return strings.compactMapValues { $0 as? [String: Any] }
    }

    /// "%1$@", "%lld" … as "%@": a key's arguments, whatever their order or type.
    static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: #"%(\d+\$)?(@|lld|ld|d)"#, with: "%@", options: .regularExpression)
    }

    /// The live entry (not stale) whose key is `english`, arguments as "%@".
    static func entry(_ english: String, in strings: [String: [String: Any]]) -> [String: Any]? {
        strings.first { plain($0.key) == plain(english) && $0.value["extractionState"] as? String != "stale" }?.value
    }

    static func translations(_ entry: [String: Any]) -> [String: String] {
        (entry["localizations"] as? [String: Any] ?? [:]).compactMapValues {
            (($0 as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
        }
    }

    @Test func theChangedKeysAreReplacedAndTranslated() throws {
        let strings = try Self.strings()
        let changed: [(old: String?, new: String, chinese: String)] = [
            (nil, "What has to be fast (rewriting, translating) uses %@.", "改写、翻译这些要快的，自动用「%@」。"),
            ("The Notion token isn't valid: paste a new one in Settings → Plugins",
             "The Notion token isn't valid: paste a new one in Settings → Commands → Notes", "Notion 令牌无效：在设置 → 命令库 → 笔记里粘贴新的"),
            ("Notion isn't set up: Settings → Plugins → Notes", "Notion isn't set up: Settings → Commands → Notes", "Notion 还没设置好：设置 → 命令库 → 笔记"),
            (nil, "Notion refused the note: open Settings → Commands → Notes and press Test", "Notion 没有接受这条笔记：打开设置 → 命令库 → 笔记，按「测试」"),
        ]
        for (old, new, chinese) in changed {
            if let old { #expect(Self.entry(old, in: strings) == nil, "the old key is still in the catalog: \(old)") }
            guard let entry = Self.entry(new, in: strings) else {
                Issue.record("no catalog entry for \"\(new)\"")
                continue
            }
            #expect((entry["comment"] as? String).map(Self.plain) == Self.plain(chinese), "\(new): its Chinese is \(entry["comment"] ?? "none")")
            let translated = Self.translations(entry)
            for language in Self.others {
                #expect(!(translated[language] ?? "").isEmpty, "\(new): no \(language) translation")
            }
            #expect(!translated.values.contains { $0.contains("Plugins") || $0.contains("autocomplete") }, "\(new): \(translated)")
        }
        // Must not change: the sentence for every other fast AI stays, translated.
        let kept = try #require(Self.entry("What has to be fast (rewriting, translating, autocomplete) uses %@.", in: strings))
        #expect(Self.others.allSatisfy { !(Self.translations(kept)[$0] ?? "").isEmpty })
    }
}
