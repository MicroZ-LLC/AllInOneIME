import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct SettingsAllKeptAcceptanceTests {
    typealias Redesign = SettingsRedesignAcceptanceTests
    typealias Words = SettingsFivePagesAcceptanceTests.Words

    struct Kept: Sendable, CustomTestStringConvertible {
        var spot: String
        var place: String
        var words: Words
        var testDescription: String { "\(spot) on \(place)" }

        init(_ spot: String, _ place: String, _ english: String, _ chinese: String) { (self.spot, self.place, words) = (spot, place, Words(english, chinese)) }
    }

    static let kept = [
        Kept("magicKey", "common", "Magic key", "魔法键"),
        Kept("candidateLayout", "common", "Candidate layout", "候选排列"),
        Kept("candidateLayout", "candidates", "Candidate layout", "候选排列"),
        Kept("autocomplete", "common", "Autocomplete (Beta)", "续写（Beta）"),
        Kept("voiceInput", "common", "Voice typing", "语音输入"),
        Kept("clipboardHistory", "common", "Clipboard history", "剪贴板历史"),
        Kept("inputLanguages", "inputs", "Input languages", "输入语言"),
        Kept("switchKey", "inputs", "Switch input language", "切换输入语言"),
        Kept("translateAsYouType", "inputs", "Translate as You Type (hold Shift 2 seconds)", "边打边译（长按 Shift 2 秒）"),
        Kept("keyHints", "candidates", "Show key hints", "显示按键提示"),
        Kept("pinyinScheme", "language", "Chinese typing", "中文输入方式"),
        Kept("chineseCharacters", "language", "Characters", "字形"),
        Kept("fuzzyPinyin", "language", "Fuzzy pinyin", "模糊音"),
        Kept("textReplacements", "language", "Show macOS Text Replacements", "显示 macOS 文本替换"),
        Kept("codingLanguage", "language.code", "Coding language", "编程语言"),
        Kept("personalDictionaries", "words", "Personal Dictionaries", "个人词库"),
        Kept("englishWords", "words", "Add English words", "添加英文词"),
        Kept("removedCandidates", "words", "Removed candidates", "删掉的候选词"),
        Kept("provider", "ai", "Change the AI", "更换 AI"),
        Kept("model", "connection", "Model", "模型"),
        Kept("apiKey", "connection", "API key", "API key"),
        Kept("awsProfile", "connection.bedrock", "AWS Profile", "AWS profile"),
        Kept("baseURL", "connection.ownBaseURL", "Base URL", "Base URL"),
        Kept("baseURL", "connection.foundBaseURL", "Base URL", "Base URL"),
        Kept("testConnection", "connection", "Test Connection", "测试连接"),
        Kept("mcpServers", "connection.cli", "MCP Servers", "MCP 服务器"),
        Kept("aiCommands", "aiCommands", "weekly", "weekly"),
        Kept("outputLanguages", "aiCommands", "Translate to", "翻译成"),
        Kept("improveTranslates", "aiCommands", "@improve also translates", "@improve 同时翻译"),
        Kept("jargonList", "aiCommands", "Jargon list", "黑话库"),
        Kept("questionContinueIn", "aiCommands", "Continue a conversation in", "对话接着在哪里聊"),
        Kept("rememberQuestions", "aiCommands", "Remember recent questions", "记住最近的问题"),
        Kept("customCommands", "commands", "lunch", "lunch"),
        Kept("plugins", "commands", "Available", "可以安装"),
        Kept("agent", "agent", "@agent hands it to", "@agent 交给"),
        Kept("notes", "notes", "Save to", "存到"),
        Kept("suggestions", "scripts", "What Suggestions does", "建议是做什么的"),
        Kept("suggestionsInsert", "scripts", "What Insert does", "插入是做什么的"),
        Kept("appInserts", "scripts", "What In these apps does", "在这些 App 里是做什么的"),
        Kept("scriptExtensions", "scripts", "Script extensions", "脚本扩展"),
        Kept("extensionSources", "scripts", "Extension sources", "扩展来源"),
        Kept("hideSensitive", "privacy", "Hide sensitive information before sending", "发送前隐藏敏感信息"),
        Kept("wordsToHide", "privacy", "Words to hide", "要隐藏的词"),
        Kept("appsWithoutAI", "privacy", "Apps without AI", "不用 AI 的 App"),
        Kept("pageContext", "privacy", "reads the window in front", "读眼前的窗口"),
        Kept("learned", "privacy", "Learned", "学到的内容"),
        Kept("learnEnglishWords", "learned", "Learn English words", "学习英文词"),
        Kept("updates", "updates", "Check for updates automatically", "自动检查更新"),
        Kept("installID", "updates", "Send an anonymous install ID with the daily update check", "每日检查更新时附带匿名安装 ID"),
        Kept("actionKey", "advanced", "Action key", "执行键"),
        Kept("typeOut", "advanced", "Type results out", "逐字上屏"),
        Kept("useSelection", "advanced", "Use the selected text", "使用选中的文字"),
        Kept("previousAppSettings", "advanced", "Previous per-app settings", "以前的按 App 设置"),
        Kept("configFile", "advanced", "Config file", "配置文件"),
        Kept("rimeFolder", "advanced", "Rime user folder", "Rime 用户目录"),
        Kept("menuBarIcon", "general", "Show in Menu Bar", "在菜单栏显示图标"),
        Kept("interfaceLanguage", "general", "Interface language", "界面语言"),
        Kept("iCloudSync", "general", "Sync through iCloud", "通过 iCloud 同步"),
        Kept("troubleshoot", "general", "Something wrong?", "哪里不对？"),
        Kept("reportIssue", "general", "Report an Issue", "报告问题"),
    ]

    @Test func theTableHasEverySetting() throws {
        let spots = try Redesign.texts("spots.all", "en")
        #expect(Set(spots) == Set(Self.kept.map(\.spot)), "\(Set(spots).symmetricDifference(Self.kept.map(\.spot)))")
    }

    @Test(arguments: SettingsNames.languages)
    func theConnectionOffersMoreWhileNoBaseURLIsSet(_ language: String) throws {
        #expect(try Redesign.texts("drawn.connection", language).contains(Words("More…", "更多…").text(language)))
    }

    @Test(arguments: kept, SettingsNames.languages)
    func everySettingIsStillDrawnOnItsPage(_ kept: Kept, _ language: String) throws {
        let drawn = try Redesign.texts("drawn.\(kept.place)", language), words = kept.words.text(language)
        #expect(kept.spot == "model" ? drawn.contains(words) : drawn.contains { $0.contains(words) }, "\(words) isn't on \(kept.place): \(drawn)")
    }
}
