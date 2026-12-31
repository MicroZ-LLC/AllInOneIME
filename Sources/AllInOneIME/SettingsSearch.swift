import AllInOneIMECore
import SwiftUI

extension SettingsSpot {
    var page: SettingsPage {
        switch self {
        case .magicKey, .candidateLayout, .clipboardHistory, .autocomplete, .voiceInput: return .common
        case .inputLanguages, .switchKey, .translateAsYouType: return .inputs
        case .keyHints: return .candidates
        case .pinyinScheme, .chineseCharacters, .fuzzyPinyin, .textReplacements, .codingLanguage: return .language
        case .personalDictionaries, .englishWords, .removedCandidates: return .words
        case .provider: return .ai
        case .model, .apiKey, .awsProfile, .baseURL, .testConnection, .mcpServers: return .connection
        case .aiCommands, .outputLanguages, .improveTranslates, .jargonList, .questionContinueIn, .rememberQuestions: return .aiCommands
        case .customCommands, .agent, .notes, .plugins: return .commands
        case .suggestions, .suggestionsInsert, .appInserts, .scriptExtensions, .extensionSources: return .scripts
        case .hideSensitive, .wordsToHide, .appsWithoutAI, .pageContext, .learnEnglishWords, .learned: return .privacy
        case .updates, .installID: return .updates
        case .actionKey, .typeOut, .useSelection, .previousAppSettings, .configFile, .rimeFolder: return .advanced
        case .menuBarIcon, .interfaceLanguage, .iCloudSync, .troubleshoot, .reportIssue: return .general
        }
    }

    var destination: SettingsPage {
        switch self {
        case .agent: return .agent
        case .notes: return .notes
        default: return page
        }
    }

    var row: SettingsSpot {
        switch self {
        case .learnEnglishWords: return .learned
        default: return self
        }
    }

    var chip: Input? {
        switch self {
        case .pinyinScheme, .chineseCharacters, .fuzzyPinyin, .textReplacements: return .language(.chinese)
        case .codingLanguage: return .code
        default: return nil
        }
    }

    func isTucked(_ config: Config) -> Bool {
        switch self {
        case .textReplacements: return config.textReplacements
        case .suggestionsInsert: return config.suggestionsInsert == nil
        case .appInserts: return !config.appProfiles.values.contains { $0.insertChoice != nil }
        default: return false
        }
    }

    var title: String {
        switch self {
        case .inputLanguages: return tr("输入语言", "Input languages")
        case .pinyinScheme: return tr("中文输入方式", "Chinese typing")
        case .chineseCharacters: return UIText.chineseCharactersLabel
        case .fuzzyPinyin: return tr("模糊音", "Fuzzy pinyin")
        case .personalDictionaries: return tr("个人词库", "Personal Dictionaries")
        case .removedCandidates: return tr("删掉的候选词", "Removed candidates")
        case .textReplacements: return tr("文本替换", "Text Replacements")
        case .englishWords: return tr("你的英文词", "Your English words")
        case .codingLanguage: return tr("代码", "Code")
        case .outputLanguages: return tr("翻译成", "Translate to")
        case .aiCommands: return tr("AI 命令", "AI commands")
        case .improveTranslates: return UIText.triggered(tr("@improve 同时翻译", "@improve also translates"))
        case .jargonList: return tr("黑话库", "Jargon list")
        case .autocomplete: return tr("续写（Beta）", "Autocomplete (Beta)")
        case .suggestions: return tr("建议", "Suggestions")
        case .suggestionsInsert: return tr("插入", "Insert")
        case .appInserts: return tr("在这些 App 里", "In these apps")
        case .clipboardHistory: return tr("剪贴板历史", "Clipboard history")
        case .voiceInput: return tr("语音输入", "Voice typing")
        case .mcpServers: return tr("MCP 服务器", "MCP Servers")
        case .magicKey: return tr("魔法键", "Magic key")
        case .actionKey: return tr("执行键", "Action key")
        case .menuBarIcon: return tr("在菜单栏显示图标", "Show in Menu Bar")
        case .interfaceLanguage: return tr("界面语言", "Interface language")
        case .iCloudSync: return tr("通过 iCloud 同步", "Sync through iCloud")
        case .previousAppSettings: return tr("以前的按 App 设置", "Previous per-app settings")
        case .provider: return tr("选择 AI", "Choose the AI")
        case .model: return tr("模型", "Model")
        case .apiKey: return "API key"
        case .awsProfile: return "AWS profile"
        case .baseURL: return tr("Base URL", "Base URL")
        case .testConnection: return tr("测试连接", "Test Connection")
        case .hideSensitive: return tr("发送前隐藏敏感信息", "Hide sensitive information before sending")
        case .wordsToHide: return tr("要隐藏的词", "Words to hide")
        case .appsWithoutAI: return tr("不用 AI 的 App", "Apps without AI")
        case .pageContext: return UIText.triggered(UIText.pageContextSwitch)
        case .rememberQuestions: return tr("记住最近的问题", "Remember recent questions")
        case .learnEnglishWords: return tr("学习英文词", "Learn English words")
        case .learned: return tr("学到的内容", "Learned")
        case .installID: return tr("每日检查更新时附带匿名安装 ID", "Send an anonymous install ID with the daily update check")
        case .customCommands: return tr("我的命令", "My commands")
        case .agent: return UIText.triggered(tr("@agent 交给", "@agent hands it to"))
        case .questionContinueIn: return tr("对话接着在哪里聊", "Continue a conversation in")
        case .notes: return UIText.triggered(tr("笔记（@note）", "Notes (@note)"))
        case .plugins: return tr("插件库", "Plugin Library")
        case .scriptExtensions: return tr("脚本扩展", "Script extensions")
        case .extensionSources: return tr("扩展来源", "Extension sources")
        case .typeOut: return tr("逐字上屏", "Type results out")
        case .candidateLayout: return tr("候选排列", "Candidate layout")
        case .keyHints: return tr("显示按键提示", "Show key hints")
        case .switchKey: return UIText.switchKeyLabel
        case .translateAsYouType: return UIText.translateAsYouTypeLabel
        case .useSelection: return tr("使用选中的文字", "Use the selected text")
        case .configFile: return tr("配置文件", "Config file")
        case .rimeFolder: return tr("Rime 用户目录", "Rime user folder")
        case .updates: return tr("软件更新", "Software Update")
        case .troubleshoot: return tr("排查问题", "Troubleshoot")
        case .reportIssue: return tr("报告问题…", "Report an Issue…")
        }
    }

    var note: String? {
        switch self {
        case .pinyinScheme: return UIText.pinyinSchemeHelp
        case .chineseCharacters: return UIText.chineseCharactersHelp
        case .fuzzyPinyin: return tr("分不清的音两种拼法都能打出来，比如 zh 和 z：打 zi 也有「之」", "Sounds you don't tell apart typed either way, e.g. zh and z: zi also offers 之")
        case .personalDictionaries: return tr("UTF-8 Rime .dict.yaml，最多 32 MiB", "UTF-8 Rime .dict.yaml, up to 32 MiB")
        case .textReplacements: return TextReplacementsSection.note
        case .autocomplete: return tr("停一下，光标后出现浅紫色的字，按 Tab 接受", "Pause, and the rest of the sentence shows in violet after the caret; Tab takes it")
        case .suggestions:
            return tr("插件的补全和代码输入的关键字、代码片段：光标下面列出几行，按 Tab 插入。",
                      "Plugins' completions and Code's keywords and snippets, a few rows under the caret; Tab inserts.")
        case .suggestionsInsert: return SuggestionsInsert.help
        case .appInserts:
            return tr("这里的 App 用它自己的选择；选「关闭」，那个 App 里就不显示建议。", "An app here inserts its own choice; with Off it shows no suggestions.")
        case .clipboardHistory: return UIText.clipboardHistoryHelp()
        case .voiceInput: return UIText.voiceInputHelp
        case .magicKey: return MagicKeyText.cardLine(chord: UIText.magicChord, trigger: UIText.commandTrigger, language: UIText.language)
        case .menuBarIcon: return tr("笔记、提醒和后台的 Claude 任务，点一下就下拉出来", "Your notes, reminders and Claude tasks, a click away")
        case .iCloudSync: return Self.iCloudNote
        case .previousAppSettings: return Self.previousNote
        case .provider:
            return UIText.triggered(tr("选 @ 命令用的 AI", "Pick the AI your @ commands use"))
        case .hideSensitive:
            return tr("邮箱、电话、卡号、密钥这些先换成 [EMAIL_1] 这样的占位符再发给 AI，结果里再换回真实内容。",
                      "Emails, numbers and keys are replaced with placeholders such as [EMAIL_1] before the AI sees the text, and put back in the results.")
        case .wordsToHide: return tr("也要隐藏的名字、代号等词，不分大小写。", "Names, codenames and other words to hide as well, in any case.")
        case .appsWithoutAI:
            return UIText.triggered(tr("@improve、@translate、@question、@agent 等不会发给 AI，打字和别的命令照常。",
                                       "@improve, @translate, @question, @agent and the like send nothing to the AI; typing and the other commands work."))
        case .pageContext: return Self.pageContextNote
        case .learnEnglishWords: return Self.learnEnglishWordsNote
        case .learned:
            return tr("从你的用法里学到的，比如 App 用哪种输入开始、你选过的建议行，只存在这台 Mac 上。",
                      "What was learned from how you type, such as the input an app starts in or the rows you picked, kept on this Mac only.")
        case .installID:
            return tr("一个本机随机生成的编号，只用于统计安装数，不含其他信息。",
                      "A random number made on this Mac, so we can count installs. Nothing else is sent.")
        case .typeOut: return Self.typeOutNote
        case .keyHints: return UIText.keyHintsHelp()
        case .translateAsYouType: return UIText.translateAsYouTypeHelp()
        case .useSelection: return Self.useSelectionNote
        case .rimeFolder: return tr("学到的词和你自己的 Rime 设置", "Learned words and your own Rime settings")
        case .troubleshoot:
            return tr("检查这台 Mac 上的设置，也可以描述遇到的问题让 AI 帮你看。", "Checks the setup on this Mac, and can ask the AI about a problem you describe.")
        default: return nil
        }
    }

    static func providerNote(cli: Bool) -> String {
        guard cli else { return provider.note ?? "" }
        return UIText.triggered(tr("选了 CLI：@question 用它（要 1 秒以上）", "With a CLI: @question uses it (a second or more)"))
    }

    private var keywords: String {
        switch self {
        case .inputLanguages:
            return "pinyin english chinese mandarin french français francais azerty korean hangul hangeul dubeolsik "
                + "hindi devanagari inscript shift default chips language pack "
                + "拼音 中文 汉语 漢語 华语 華語 国语 國語 普通话 普通話 英文 英语 英語 "
                + "japanese nihongo romaji hiragana katakana kana 日本語 日语 日文 日語 にほんご ローマ字 かな ひらがな カタカナ 일본어 "
                + "法语 法文 法語 韩语 韩文 韓語 韓文 朝鲜语 朝鮮語 한국어 한글 "
                + "印地语 印地文 印地語 हिन्दी हिंदी 默认 預設 语言包 語言包"
        case .pinyinScheme:
            return "shuangpin double pinyin full pinyin quanpin typing scheme flypy zrm mspy "
                + "双拼 全拼 雙拼 双拼方案 雙拼方案 输入方式 輸入方式 方案 拼音 中文 小鶴 自然碼 微軟 "
                + "zhuyin bopomofo bpmf daqian taiwan 注音 注音符號 注音符号 注音输入法 注音輸入法 大千 標準 标准 ㄅㄆㄇㄈ 台灣 台湾 "
                + "wubi wubi86 86 五笔 五筆 五笔86 五筆86 五笔字型 五筆字型 五笔输入法 五筆輸入法 "
                + "quick quick5 sucheng jianyi cangjie 速成 簡易 简易 简化仓颉 簡化倉頡 简易仓颉 簡易倉頡 速成输入法 速成輸入法 简易输入法 簡易輸入法 "
                + PinyinScheme.others.map { $0.name(in: "en") + " " + $0.name(in: "zh-Hans") }.joined(separator: " ")
                + " shape codes aux code 辅助码 辅码 形码 輔助碼 輔碼 形碼 墨奇碼 鶴形 倉頡 " + UIText.shapeCodeLabel + " "
                + ShapeCode.allCases.map { $0.name(in: "en") + " " + $0.name(in: "zh-Hans") }.joined(separator: " ")
        case .chineseCharacters: return "simplified traditional taiwan hong kong characters chinese pinyin 简体 簡體 繁体 繁體 台湾 台灣 香港 字形 中文 拼音"
        case .fuzzyPinyin: return "zh ch sh z c s 拼音 pinyin"
        case .personalDictionaries: return "dictionary import dict yaml vocabulary 词库 导入 个人"
        case .removedCandidates: return "removed candidates delete remove right-click ⌃⌦ control delete restore 删掉 删除 候选词 右键 恢复 不再出现"
        case .textReplacements: return "text replacements macos show shortcut phrase keyboard system settings 文本替换 显示 缩写 短语 全文 键盘 系统设置"
        case .englishWords: return "english words dictionary bedrock 英文词 词典"
        case .codingLanguage: return "code coding languages programming packs python java go typescript javascript c++ keywords snippets 代码 编程语言 语言包 关键字 代码片段"
        case .outputLanguages: return "@translate ai commands translate languages 翻译 语言 AI 命令"
        case .aiCommands: return "AI 命令 ai commands @improve @translate improve translate prompt preset polish rewrite style 润色 翻译 改写 风格 提示词 预设"
        case .improveTranslates: return "improve translate restore default 润色 翻译 恢复默认"
        case .jargonList: return "jargon terms team 黑话 术语 团队"
        case .autocomplete: return "autocomplete continue ghost gray violet tab cloud sign in holidays calendar days until countdown 续写 灰字 浅紫色 云 登录 节假日 日历 倒数"
        case .suggestions: return "suggestions completions plugins # issues github code snippets 建议 补全 插件"
        case .suggestionsInsert: return "insert id title link 插入 标题 链接"
        case .appInserts: return "apps per-app insert off 每个 应用 插入 关闭"
        case .clipboardHistory: return "clipboard history paste copy copied ctrl v ⌃v clear keep privacy 剪贴板 历史 粘贴 复制 清除 保留 隐私"
        case .voiceInput: return "voice typing dictation speech microphone hold fn speak talk speech model download 语音 说话 听写 口述 麦克风 按住 语音模型 下载"
        case .mcpServers: return "mcp server servers tools claude codex read-only 服务器 工具 只读"
        case .magicKey: return "trigger @ ~ symbol commands key combination shortcut chord option space ⌥ 触发 符号 命令 组合键 快捷键"
        case .actionKey: return "action key return enter run 执行键 回车"
        case .menuBarIcon: return "menu bar panel 菜单栏 面板"
        case .interfaceLanguage: return "interface language 界面语言 english chinese"
        case .iCloudSync: return "icloud drive sync macs learned words hidden words sync now remove 同步 云盘 多台 学到的词 隐藏的词 立即同步 移除"
        case .previousAppSettings: return "per-app app profiles starts in translate as you type autocomplete type out rewrite styles 按 App 开始 边打边译 续写 逐字上屏 改写 移除"
        case .provider: return "ai provider change claude code codex antigravity agy google kiro cli subscription session sign in login @question api key anthropic claude api openai compatible deepseek ollama gemini api amazon bedrock aws allinoneime cloud apple intelligence on-device local 更换 订阅 会话 登录 提问 服务 本机 苹果 云"
        case .model: return "model id 模型"
        case .apiKey: return "api key keychain 密钥 钥匙串"
        case .awsProfile: return "aws profile region sso role assume credential_process sts mfa 区域 角色 登录"
        case .baseURL: return "base url more compatible services 更多 地址 常用服务"
        case .testConnection: return "test connection 测试连接"
        case .hideSensitive: return "privacy hide sensitive information redact placeholder email phone card key token ip address 隐私 隐藏 敏感信息 脱敏 占位符 邮箱 电话 卡号 地址"
        case .wordsToHide: return "words codename names hide 词 代号 名字"
        case .appsWithoutAI: return "no ai apps off 不用 AI 关掉"
        case .pageContext:
            return Features.frontContext ? "@agent @reply chrome page context window front this above accessibility your name names profile signed 网页 窗口 这个 上面 辅助功能 你的名字 名字 署名"
                : "@agent @reply chrome page context accessibility 网页 辅助功能"
        case .rememberQuestions: return "@question ai commands recent questions history forget 最近的问题 提问 记录 历史 忘掉 AI 命令"
        case .learnEnglishWords: return "learn english words 学习 英文词"
        case .installID: return "install id anonymous count installs statistics update check user agent 安装 编号 匿名 统计 安装数 检查更新"
        case .learned: return "learned forget starts in starting input autocomplete stopped typos picked rows suggestions temperature models 学到的内容 忘掉 开始 输入 续写 停下 打错 选过的行 建议 模型"
        case .customCommands: return "custom commands prompt program terminal link snippet 自定义 命令 程序 终端 网页"
        case .agent: return "@agent coding agent claude code gemini cli kiro custom command terminal installed background notify tasks @tasks claude tasks 编程 交给 终端 已安装 后台 通知 任务"
        case .questionContinueIn: return "@question ai commands continue conversation claude code chatgpt gemini copy 接着聊 对话 追问 复制 AI 命令"
        case .notes: return "@note note notes save to notion obsidian folder markdown vault token integration 笔记 备忘录 存到 文件夹 令牌 集成"
        case .plugins: return "plugins library stock xe completions preferences password 插件 插件库 补全 偏好 密码"
        case .scriptExtensions: return "raycast script commands scripts extensions bundles preferences folder spotlight 脚本 扩展 扩展包 偏好 文件夹 聚焦"
        case .extensionSources: return "extension sources git repository link clone update pin ssh trust its updates suggestions 扩展来源 仓库 链接 克隆 更新 固定 信任 建议"
        case .typeOut: return "type out typing speed typos mistakes 打字速度 打错"
        case .candidateLayout: return "candidate layout horizontal vertical 候选 排列 横排 竖排"
        case .keyHints: return "key hints shortcuts footer keys bottom hide smaller 按键 提示 快捷键 底部 隐藏 候选框"
        case .switchKey: return "switch key shift caps lock capslock capitals chinese english input language 切换 中英文 大写锁定 大写 输入语言"
        case .translateAsYouType: return "translate as you type hold shift long press live translation turn off 边打边译 边打边翻译 长按 按住 翻译 关闭"
        case .useSelection: return "selection selected text restore default 选中 文字 恢复默认"
        case .configFile: return "config file json 配置文件"
        case .rimeFolder: return "rime folder 目录"
        case .updates: return "updates version check automatically notify notification beta 更新 版本 自动检查 通知 测试版"
        case .troubleshoot: return "doctor check problems fix diagnose troubleshoot 检查 问题 修复 诊断"
        case .reportIssue: return "report issue bug feedback github 报告 问题 反馈"
        }
    }

    private var phrases: [String] {
        switch self {
        case .pinyinScheme: return ["simplified cangjie"]
        default: return []
        }
    }

    private func matchedPhrases(_ words: [Substring]) -> String {
        phrases.filter { phrase in
            let parts = phrase.lowercased().split(whereSeparator: \.isWhitespace)
            guard words.count >= parts.count else { return false }
            var used = Set<Int>()
            return parts.allSatisfy { part in
                guard let index = words.indices.first(where: { !used.contains($0) && part.hasPrefix(words[$0]) }) else {
                    return false
                }
                used.insert(index)
                return true
            }
        }.joined(separator: " ")
    }

    func matches(_ query: String, trigger: String = "@") -> Bool {
        matches(Self.words(query, trigger: trigger), trigger: trigger)
    }

    private func matches(_ words: [Substring], trigger: String) -> Bool {
        guard !words.isEmpty else { return false }
        let text = [title, note ?? "", keywords, matchedPhrases(words), page.title].joined(separator: " ").lowercased()
            .replacingOccurrences(of: trigger, with: "@")
        return words.allSatisfy { text.contains($0) }
    }

    private static func words(_ query: String, trigger: String) -> [Substring] {
        query.lowercased().replacingOccurrences(of: trigger, with: "@").split(whereSeparator: \.isWhitespace)
    }

    static func search(_ query: String, trigger: String, config: Config) -> [SettingsSpot] {
        let words = Self.words(query, trigger: trigger)
        func has(_ text: String) -> Bool {
            let text = text.lowercased().replacingOccurrences(of: trigger, with: "@")
            return words.allSatisfy { text.contains($0) }
        }
        func rank(_ spot: SettingsSpot) -> (Int, Int) {
            if has(spot.title) { return (0, spot.title.count) }
            if has(spot.title + " " + spot.keywords) { return (1, 0) }
            return has(spot.title + " " + spot.keywords + " " + spot.matchedPhrases(words)) ? (1, 1) : (2, 0)
        }
        let found = allCases.enumerated().filter { $0.element.isShown(config) && $0.element.matches(words, trigger: trigger) }
            .map { (spot: $0.element, offset: $0.offset, rank: rank($0.element)) }
        return found.sorted { a, b in a.rank != b.rank ? a.rank < b.rank : a.offset < b.offset }.map(\.spot)
    }

    func isShown(_ config: Config) -> Bool {
        switch self {
        case .apiKey, .baseURL: return config.ai.provider?.needsKey == true
        case .awsProfile: return config.ai == .provider(.bedrock)
        case .model: return config.ai.provider.map { $0 != .hosted && $0 != .apple } ?? false
        case .testConnection: return config.ai.provider != nil
        case .voiceInput: return Features.voiceInput
        case .mcpServers: return config.questionSessionAgent != nil
        case .jargonList: return SettingsView.showsJargon(config) || LiveJargon.listExists
        case .useSelection: return !config.useSelection
        case .improveTranslates: return config.improveTranslates
        case .previousAppSettings: return config.appProfiles.values.contains { !$0.previousFields.isEmpty }
        case .pinyinScheme, .chineseCharacters, .fuzzyPinyin, .personalDictionaries, .removedCandidates, .textReplacements:
            return config.inputLanguages.contains(.chinese)
        case .englishWords: return config.inputLanguages.contains { SettingsView.showsEnglishWords(under: $0, config) }
        default: return true
        }
    }

    static var iCloudNote: String {
        tr("设置、自定义命令和学到的词在你所有的 Mac 上都一样，只经过你自己的 iCloud。",
           "Your settings, custom commands and learned words, the same on all your Macs, through your own iCloud only.")
    }

    static var previousNote: String {
        tr("在以前的版本里按 App 设的，仍然生效；「移除」清掉那个 App 的这些设置。",
           "Set for an app in an earlier version and still used; Remove clears them for that app.")
    }

    static var pageContextNote: String {
        guard Features.frontContext else {
            return UIText.triggered(tr("网址和屏幕上看得到的内容也一起带上，不读密码框；需要「辅助功能」权限。",
                                       "The address and what's on screen go along, never a password field; needs Accessibility."))
        }
        return UIText.triggered(tr("打 @ 以后，这台 Mac 会读你打字的那个窗口里看得到的文字（不读密码框，不截屏）。只有带上它的请求才把它发出去；@agent 和 @reply 也带上 Chrome 的网页。需要「辅助功能」权限。",
                                   "After @, this Mac reads the text you can see in the window you type in (never a password field, no screen capture). It leaves the Mac only with a request that takes it; @agent and @reply also take the Chrome page. Needs Accessibility."))
    }

    static var learnEnglishWordsNote: String {
        tr("同一个英文词打两次，或 xswl 这样的字母上屏一次，以后就出现在拼音的候选里；需要辅助功能权限，用来避开密码框。",
           "An English word you type twice, or letters such as xswl you put in once, come up among pinyin's candidates; it needs Accessibility, to skip password fields.")
    }

    static var typeOutNote: String {
        tr("命令的结果像人打字一样一个字一个字打进去；按 Esc 停下，按别的键把剩下的一次打完。",
           "A command's result is typed in character by character, like a person typing; Esc stops it, any other key types the rest at once.")
    }

    static var useSelectionNote: String {
        tr("选中文字后打的命令处理选中的文字；结果放不回去的 App 会被记住。",
           "Commands typed with text selected work on it; an app that can't take the result back is learned.")
    }
}

extension View {
    func settingsRow(_ spot: SettingsSpot, shown: SettingsSpot?) -> some View {
        id(spot).overlay {
            if shown?.row == spot {
                RoundedRectangle(cornerRadius: 8).stroke(Color.settingsAccent, lineWidth: 2.5).padding(-4)
                    .allowsHitTesting(false)
            }
        }
    }

    func settingsRow(_ spot: SettingsSpot, standingIn others: [SettingsSpot], shown: SettingsSpot?) -> some View {
        settingsRow(shown.map(\.row).flatMap { others.contains($0) ? $0 : nil } ?? spot, shown: shown)
    }
}
