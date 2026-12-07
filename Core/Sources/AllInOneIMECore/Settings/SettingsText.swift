import Foundation

// What the settings say about a value, the same in every settings window: the Mac's and Windows' (the settings
// document, `SettingsDocument`).

extension UIText {
    /// How the chosen action key works, and what Space does with it; the keys as `terms` names them (on Windows Enter,
    /// a tap of Ctrl, Ctrl+Space, a recorded shortcut as it is pressed there), the commands with the trigger (`triggered`).
    public static func actionKeyNote(_ key: ActionKey, terms: PlatformTerms = Platform.current.terms) -> String {
        triggered(terms.keyStyle == .names ? windowsActionKeyNote(key, terms: terms) : macActionKeyNote(key))
    }

    private static func macActionKeyNote(_ key: ActionKey) -> String {
        switch key {
        case .enter:
            return tr("@ 命令写完按 ⏎ 执行，拼音没选完也能直接按。没有 @ 时 ⏎ 就是普通回车。",
                      "Return runs a command typed with @, also on pinyin not yet picked. Without @, Return is a normal Return.")
        case .optionTap:
            // Dictation is held on fn (`ModifierRoles.mac`), not on an Option key: nothing to tell apart here.
            return tr("按一下 ⌥ 马上松开，左右都行。@ 命令按 ⏎ 也执行。",
                      "Press either ⌥ and let go right away. @ commands also run on Return.")
        case .optionSpace:
            return tr("拼音没选完也可以直接按 ⌥空格。⌥空格被 Alfred、Raycast 等占用时，改用「单按 ⌥」。@ 命令按 ⏎ 也执行。",
                      "⌥Space also works before the pinyin is picked. If Alfred, Raycast or another app uses ⌥Space, "
                          + "choose Tap ⌥. @ commands also run on Return.")
        case .space:
            return tr("空格先选词，没有要选的了再按一次空格执行；英文模式下连按两次空格。@ 命令按 ⏎ 也执行。",
                      "Space picks words; once nothing is left to pick, Space again runs it. In English mode, press Space twice. "
                          + "@ commands also run on Return.")
        case let .shortcut(key):
            return tr("@ 命令写完按 \(key.name) 执行；⏎ 也执行，没有 @ 时 ⏎ 是普通回车。",
                      "\(key.name) runs a command typed with @; Return does too, and without @ Return is a normal Return.")
        }
    }

    /// `actionKeyNote` with the keys' names (Windows'): no dictation there, so a tap of Ctrl does nothing else.
    private static func windowsActionKeyNote(_ key: ActionKey, terms: PlatformTerms) -> String {
        switch key {
        case .enter:
            return tr("@ 命令写完按 Enter 执行，拼音没选完也能直接按。没有 @ 时 Enter 就是普通的换行。",
                      "Enter runs a command typed with @, also on pinyin not yet picked. Without @, Enter is a normal Enter.")
        case .optionTap:
            return tr("按一下 Ctrl 马上松开，左右都行。@ 命令按 Enter 也执行。",
                      "Press either Ctrl and let go right away. @ commands also run on Enter.")
        case .optionSpace:
            return tr("拼音没选完也可以直接按 Ctrl+空格。@ 命令按 Enter 也执行。",
                      "Ctrl+Space also works before the pinyin is picked. @ commands also run on Enter.")
        case .space:
            return tr("空格先选词，没有要选的了再按一次空格执行；英文模式下连按两次空格。@ 命令按 Enter 也执行。",
                      "Space picks words; once nothing is left to pick, Space again runs it. In English mode, press Space twice. "
                          + "@ commands also run on Enter.")
        case let .shortcut(key):
            let name = terms.name(key, space: tr("空格", "Space"))
            return tr("@ 命令写完按 \(name) 执行；Enter 也执行，没有 @ 时 Enter 是普通的换行。",
                      "\(name) runs a command typed with @; Enter does too, and without @ Enter is a normal Enter.")
        }
    }

    /// The words of a settings window's own controls (`SettingsDocument.strings`), in the interface language: its title,
    /// the buttons of the fields' actions ("action.<name>", and "action.<name>.item" where an item's differs), of the
    /// lists and the editors, and the confirmation an action that deletes asks for ("confirm.<name>", "{name}" the thing's).
    public static var settingsWindowStrings: [String: String] {
        [
            "window.title": tr("AllInOneIME 设置", "AllInOneIME Settings"),
            "action.setKey": tr("保存", "Save"),
            "action.removeKey": tr("删除…", "Remove…", key: "action.removeKey"),
            "action.test": tr("测试", "Test"),
            "action.browse": tr("打开插件库", "Open the Library"),
            "action.install": tr("安装", "Install"),
            "action.remove": tr("移除", "Remove"),
            "action.save": tr("新建…", "New…"),
            "action.save.item": tr("编辑…", "Edit…"),
            "action.delete": tr("删除…", "Delete…"),
            "action.add": tr("添加", "Add"),
            "action.hide": tr("隐藏", "Hide"),
            "action.show": tr("显示", "Show"),
            "action.cancel": tr("取消", "Cancel"),
            "confirm.removeKey": tr("删除「{name}」？", "Remove “{name}”?"),
            "confirm.delete": tr("删除「{name}」？", "Delete “{name}”?"),
            "confirm.removeItem": tr("移除「{name}」？", "Remove “{name}”?", key: "confirm.removeItem"),
            "save": tr("保存", "Save"),
            "cancel": tr("取消", "Cancel"),
            "choose": tr("选择…", "Choose…"),
            "moveUp": tr("上移", "Move up"),
            "moveDown": tr("下移", "Move down"),
            "remove": tr("移除", "Remove"),
            "add": tr("添加…", "Add…"),
            "paste": tr("粘贴", "Paste it"),
            "working": tr("正在进行…", "Working…"),
        ]
    }

    /// What keeps a custom command from being saved, as its editor says it.
    public static func describe(_ problem: CustomCommand.Problem) -> String {
        switch problem {
        case .emptyName: return tr("给命令起个名字", "Give the command a name")
        case .nameNotLetters: return tr("名字只能用英文字母（最多 24 个）", "Names are letters only (24 at most)")
        case .nameTaken: return tr("这个名字已经有命令在用了", "Another command has this name")
        case .emptyPrompt: return tr("写上给 AI 的指令", "Write the instruction for the AI")
        case .emptyCommand: return tr("写上要运行的命令", "Write the command to run")
        case .unbalancedQuote: return tr("命令里有引号没有配对", "A quote in the command isn't closed")
        case .link(.empty): return tr("写上要打开的网址", "Write the address to open")
        case .link(.notHTTPS): return tr("网址要以 https:// 开头", "The address must start with https://")
        case .link(.placeholderCount): return tr("网址里要有一个 {input}", "Put {input} in the address once")
        case .link(.placeholderNotInQuery): return tr("{input} 要放在 ? 后面", "Put {input} after the ? in the address")
        case .link(.invalid): return tr("网址格式不对", "The address isn't valid")
        case .emptyText: return tr("写上要插入的文字", "Write the text to insert")
        case .twoCursors: return tr("{cursor} 只能有一个", "{cursor} can appear only once")
        case .badPrefix:
            return tr("前缀要写 1 到 16 个英文字母、数字或 . _ - #，不能以 @ 开头，比如 JIRA-",
                      "The prefix must be 1 to 16 letters, digits or . _ - #, not starting with @, like JIRA-")
        case let .prefixIsMagicKey(trigger):
            return tr("前缀不能以魔法键 \(trigger) 开头：打 \(trigger) 会打开命令列表", "The prefix can't start with the magic key \(trigger): typing it opens the command list")
        case .badTemplate: return tr("插入模板写得不对：每个 { 都要有 }，比如 {arg} {title}", "An insert template isn't valid: close each { with }, like {arg} {title}")
        case .timeoutTooLong: return tr("建议来源最多运行 20 秒", "A suggestion source can run 20 seconds at most")
        case let .suggestions(reason): return tr("不能作为建议来源：", "Can't be a suggestion source: ") + reason
        }
    }

    /// When a custom `suggestions` command's program runs on `device`, as its editor says it (the Mac's, the settings
    /// document's): as the session runs it (InputSession+Suggestions), its list as a text field takes the focus (before
    /// anything is typed, so maybe in a password field; given nothing of the field) and at its refresh interval; a query
    /// only with what follows the prefix, where rows may show (never in a password field).
    public static func suggestionsProgramRuns(on device: PlatformTerms.Device) -> String {
        device == .mac
            ? tr("这个程序会在你的 Mac 上运行：有输入框获得焦点时拿列表（可能是密码框，但输入框里的内容一概不给它），之后按刷新间隔再拿；边打边查时把前缀后面打的字作为一个参数给它，密码框里从不查。只加你自己写的、信得过的程序。",
                 "The program runs on your Mac: for its list when a text field gets the focus (it may be a password field: nothing of the field is given to it), then at the refresh interval; with Look up as you type, with what you type after the prefix as one argument, never in a password field. Add only programs you wrote and trust.")
            : tr("这个程序会在这台电脑上运行：有输入框获得焦点时拿列表（可能是密码框，但输入框里的内容一概不给它），之后按刷新间隔再拿；边打边查时把前缀后面打的字作为一个参数给它，密码框里从不查。只加你自己写的、信得过的程序。",
                 "The program runs on this PC: for its list when a text field gets the focus (it may be a password field: nothing of the field is given to it), then at the refresh interval; with Look up as you type, with what you type after the prefix as one argument, never in a password field. Add only programs you wrote and trust.")
    }

    /// "Show in the @ list", the switch under a plugin or script extension command with suggestions, next to their
    /// switch (`Config.hiddenFromCommandList`): the commands named with `trigger` (a window's own settings').
    public static func showInCommandList(trigger: String = UIText.commandTrigger) -> String {
        triggered(tr("在 @ 列表里显示", "Show in the @ list"), trigger: trigger)
    }

    /// What "Show in the @ list" does, under it: off, the command is out of the list and its name after the magic key is
    /// text like any other; its suggestions are as they were.
    public static func showInCommandListHelp(trigger: String = UIText.commandTrigger) -> String {
        triggered(tr("关掉后，它不在 @ 命令列表里，打 @ 加它的名字也只是普通文字；它的建议照常出现。",
                     "Off: it isn't in the @ command list, and @ with its name is just text; its suggestions still show."), trigger: trigger)
    }

    /// Clipboard history's switch (Settings → General, `Config.clipboardHistory`), under its name: what ⌃V does with it,
    /// what is kept and where, and that off, ⌃V is as before.
    public static func clipboardHistoryHelp(terms: PlatformTerms = Platform.current.terms) -> String {
        tr("按 \(terms.paste) 列出最近复制的文字和图片，选一条放进去；只存在这台 Mac 上，不记密码管理器隐藏的内容。",
           "\(terms.paste) lists the text and images you copied lately to put one back in; kept on this Mac only, never what a password manager hides.")
    }

    /// How many texts clipboard history keeps (`Config.clipboardHistoryLimit`), the label of its number.
    public static var clipboardHistoryLimitLabel: String { tr("保留最近几条", "Keep the last") }

    /// The key hints' switch (Settings → Input, `Config.keyHints`), under its name: the keys the candidate panel explains
    /// at its bottom, as `terms` names them (⏎; Enter), and why one would turn them off.
    public static func keyHintsHelp(terms: PlatformTerms = Platform.current.terms) -> String {
        tr("候选框底部的按键说明（\(terms.enter) 上屏、Esc 取消……）。熟悉以后可以关掉，候选框更小。",
           "The keys explained at the bottom of the candidate box (\(terms.enter) inserts, Esc cancels…). Turn them off once you know them for a smaller box.")
    }

    /// Voice input's switch (the Mac's Settings → Typing, `Config.voiceInput`): its name, held on fn (`ModifierRoles.mac`),
    /// and what it says under it, a line each: fn tapped with ⌃ talks hands-free (`ModifierRoles.voiceToggle`); where
    /// speech is recognized, and that fn must reach the Mac (many keyboards of other makers handle their fn themselves,
    /// and macOS never hears it: holding it then does nothing); another app listening for fn held, or fn with ⌃, too
    /// (WeChat's voice input does both, out of the box) records as well. What macOS itself does on fn is said after it where it acts
    /// (`FnKeyAction.voiceAdvice`).
    public static var voiceInputLabel: String { tr("按住 fn 说话，松开结束", "Hold fn to talk, release to stop") }
    public static var voiceInputHelp: String {
        [tr("或者一起按下 fn 和 ⌃ 再松开：不用一直按着就能说，再这样按一次结束。",
            "Or press fn and ⌃ together and let go to talk without holding a key; do it again to stop."),
         tr("在这台 Mac 上识别，不上传。键盘要有 fn 键，而且 macOS 收得到它（不少其他品牌的键盘，fn 只在键盘里起作用，Mac 收不到）。",
            "Recognized on this Mac, never uploaded. Needs a keyboard with an fn key that macOS sees (on many other makers' "
                + "keyboards fn works only inside the keyboard, and the Mac never gets it)."),
         tr("别的 App 也可能在听长按 fn 或 fn ⌃（微信的语音输入默认就是），那样两边会同时录音：请在那个 App 里关掉这些快捷键。",
            "Other apps may also listen for fn held, or fn with ⌃ (WeChat's voice input does by default), and then both "
                + "record: turn those shortcuts off in the other app.")].joined(separator: "\n")
    }

    /// How long hands-free dictation goes on in all (the Mac's Settings → Typing, under voice input's switch while it is
    /// on, `Config.voiceLimitMinutes`): its row's name, what it says under it, and a choice's name.
    public static var voiceLimitLabel: String { tr("不按键说话最长", "Hands-free talking stops after") }
    public static var voiceLimitHelp: String {
        tr("旁边一直有人说话或开着电视也会到时结束；听到的内容照常上屏。",
           "Even if others keep talking or a TV is on. What was heard goes in.")
    }
    public static func voiceLimitChoice(_ minutes: Int) -> String {
        minutes == 1 ? tr("1 分钟", "1 minute") : tr("\(minutes) 分钟", "\(minutes) minutes")
    }

    /// The characters Chinese is typed in (Settings → Input → Chinese, `Config.chineseCharacters`): its name, and what it
    /// says under it.
    public static var chineseCharactersLabel: String { tr("字形", "Characters") }
    public static var chineseCharactersHelp: String {
        // Not "translates": into the other characters is a translation (the output languages name Simplified Chinese so).
        tr("拼音和 AI 的回复用简体字还是繁体字；台湾的还会换成台湾的用词（软件 → 軟體）。",
           "Simplified or Traditional characters, for pinyin and the AI's replies; Taiwan's also uses Taiwan's words (软件 → 軟體).")
    }

    /// The key that switches the input language (Settings → Input, `Config.switchKey`): its row's name, each choice's,
    /// and what the row says under it (with Caps Lock: that it no longer locks capitals).
    public static var switchKeyLabel: String { tr("切换输入语言", "Switch input language") }
    public static func name(_ key: SwitchKey) -> String {
        switch key {
        case .shift: return tr("单按 Shift", "Tap Shift")
        case .capsLock: return tr("按大写锁定键", "Caps Lock")
        }
    }
    public static func switchKeyHelp(_ key: SwitchKey) -> String? {
        key == .capsLock ? tr("大写锁定键不再锁大写，打大写用 Shift。", "Caps Lock no longer locks capitals; type them with Shift.") : nil
    }

    /// What the input languages' row says under them: with more than one input (`switches`), the key that switches them
    /// (`Config.switchKey`); with one, that it doesn't.
    public static func inputLanguagesHelp(_ key: SwitchKey, switches: Bool) -> String {
        switch (key, switches) {
        case (.shift, true): return tr("单按 Shift 切换；新的输入框从第一个开始。", "Tap Shift to switch; new text fields start in the first.")
        case (.shift, false): return tr("只有一种时 Shift 不切换", "With one, Shift doesn't switch")
        case (.capsLock, true):
            return tr("按大写锁定键切换；新的输入框从第一个开始。", "Press Caps Lock to switch; new text fields start in the first.")
        case (.capsLock, false): return tr("只有一种时大写锁定键不切换", "With one, Caps Lock doesn't switch")
        }
    }

    /// How Chinese is typed in pinyin (Settings → Input → Chinese, `Config.pinyinScheme`): its name, and what it says
    /// under it.
    public static var pinyinSchemeLabel: String { tr("输入方式", "Typing") }
    public static var pinyinSchemeHelp: String {
        tr("全拼把每个音节拼全（nihao），双拼每个音节打两个键（小鹤双拼：nihc），注音按大千键位打注音符号（ㄋㄧˇ：su3），五笔 86 按字形打（王：gggg），速成打仓颉码的头尾两码（你：of）。",
           "Full pinyin spells each syllable out (nihao), Shuangpin types each in two keys (Xiaohe: nihc), Zhuyin types Bopomofo on the Daqian keys (ㄋㄧˇ: su3), Wubi 86 types by the characters' shapes (王: gggg), Quick (Sucheng) types the first and last keys of the Cangjie code (你: of).")
    }

    /// Shape codes after "`" while typing pinyin (Settings → Input → Chinese → Typing, `Config.shapeCode`): its name, what
    /// it says under it (a tap of the right ⌥ is "`" there too: `Composer.shapeCodeTap`), and its Off.
    public static var shapeCodeLabel: String { tr("辅助码", "Shape codes") }
    public static var shapeCodeHelp: String {
        tr("拼音后按 ` 或单击右 ⌥，再打形码，筛出想要的字",
           "After the pinyin, press ` or tap right ⌥, then type the shape code to narrow the candidates")
    }
    public static var shapeCodeOff: String { tr("关闭", "Off", key: "shapeCode.off") }

    /// Why a custom command in config.json isn't used (`CustomCommand.Refused`), as Settings → Custom Commands says it
    /// under its name: "This command isn't used: “minChars” should be a whole number".
    public static func describe(_ refused: CustomCommand.Refused) -> String {
        let reason: String
        switch refused.reason {
        case let .wrongKind(field, kind):
            let kind = switch kind {
            case .text: tr("文字", "text")
            case .number: tr("数字", "a number")
            case .wholeNumber: tr("整数", "a whole number")
            case .trueOrFalse: tr("true 或 false", "true or false")
            case .list: tr("列表 [ … ]", "a list, [ … ]")
            }
            reason = tr("「\(field)」应该是\(kind)", "“\(field)” should be \(kind)")
        case let .missing(field): reason = tr("缺少「\(field)」", "“\(field)” is missing")
        case .unreadable: reason = tr("读不出一个命令", "it can't be read as a command")
        }
        return tr("这个命令没有用上：\(reason)", "This command isn't used: \(reason)")
    }
}

extension TypeOut {
    /// The typing speed as shown: "每秒 16 个字" / "16 a second", or slower than one a second "6 秒一个字" / "6 s each".
    public static func label(rate: Double) -> String {
        if rate >= 1 { return tr("每秒 \(Int(rate.rounded())) 个字", "\(Int(rate.rounded())) a second") }
        let seconds = 1 / rate
        let shown = seconds < 2 ? String(format: "%.1f", seconds) : String(Int(seconds.rounded()))
        return tr("\(shown) 秒一个字", "\(shown) s each")
    }

    /// A speed rounded to what the label shows (whole characters a second, or whole / tenth seconds each).
    public static func rounded(rate: Double) -> Double {
        if rate >= 1 { return rate.rounded() }
        let seconds = 1 / rate
        return 1 / (seconds < 2 ? (seconds * 10).rounded() / 10 : seconds.rounded())
    }
}
