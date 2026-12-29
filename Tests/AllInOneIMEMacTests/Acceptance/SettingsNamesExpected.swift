struct SettingsNamesText: CustomStringConvertible, Sendable {
    var place: String
    var english: String
    var chinese: String
    var title: String?

    init(_ place: String, _ english: String, _ chinese: String? = nil, title: String? = nil) {
        (self.place, self.english, self.chinese, self.title) = (place, english, chinese ?? english, title)
    }

    var description: String { "\(place): \(english)" }

    func text(_ language: String) -> String { language == "en" ? english : chinese }
}

enum SettingsNamesExpected {
    static let aboutTheKey = [
        ("Type @ at line start to open the command panel.", "Press ⌥␣ anywhere to open the command panel."),
        ("在行首输入 @，打开命令面板。", "在任意位置按 ⌥␣，打开命令面板。"),
        ("Type @ at the start of a line to see every command", "Press ⌥␣ to see every command"),
        ("在行首打 @，可以看到全部命令", "按 ⌥␣，可以看到全部命令"),
        ("Type @, then say what you want", "Press ⌥␣, then say what you want"), ("打 @，说你想做什么", "按 ⌥␣，说你想做什么"),
        ("@agent's agent (", "The agent command's agent ("), ("@agent 的 agent（", "agent 命令用的 agent（"),
        ("Once saved, type @ and its name at the start of any text field, like @improve.",
         "Once saved, press ⌥␣ in any text field and type its name, like improve."),
        ("保存后，在任意输入框开头打 @ 加名字就能用，和 @improve 一样。", "保存后，在任意输入框按 ⌥␣ 再打名字就能用，和 improve 一样。"),
        ("For everything else, type @ at the start of a line and say what you want.", "For everything else, press ⌥␣ and say what you want."),
        ("别的事，在行首打 @，再打你想做的事。", "别的事，按 ⌥␣，再打你想做的事。"),
    ]

    static let ai = [
        SettingsNamesText("page.aiCommands", "Type @ and the name. The presets can be renamed and edited too, and added back once removed.",
                          "打 @ 加名字使用。预设的也可以改名字和提示词，移除后还能加回来。"),
        SettingsNamesText("page.aiCommands", "@improve"), SettingsNamesText("page.aiCommands", "@translate"), SettingsNamesText("page.aiCommands", "@weekly"),
        SettingsNamesText("page.aiCommands", "@agent's agent (Claude Code)", "@agent 的 agent（Claude Code）"),
        SettingsNamesText("page.ai", "Pick the AI your @ commands use", "选 @ 命令用的 AI"),
        SettingsNamesText("page.aiCommands.improve", "@improve also translates", "@improve 同时翻译"),
        SettingsNamesText("page.aiCommands", "Your terms for @improve, sent to the AI with its default prompt or one that asks for jargon: a text file, one term per line, optionally with its meaning.",
                          "@improve 用的词表，用默认提示词或提示词要黑话时会发给 AI：文本文件，每行一个词，可以加解释。"),
        SettingsNamesText("page.aiCommands", "⌘⏎ in a conversation of @question or an AI command continues it in one of these; the first is the default.",
                          "@question 或 AI 命令的对话里按 ⌘⏎，到这些地方接着聊；第一个是默认。"),
        SettingsNamesText("page.aiCommands", "@question with nothing after it lists your last ", "@question 后面不打字就列出最近 "),
        SettingsNamesText("page.connection.cli", "Each @question starts a new conversation. Start Over begins one now;", "每个 @question 都开一个新对话。「重新开始」现在就换一个；"),
        SettingsNamesText("page.ai.cli", "With a CLI: @question uses it (a second or more)", "选了 CLI：@question 用它（要 1 秒以上）"),
        SettingsNamesText("spots", "Pick the AI your @ commands use", "选 @ 命令用的 AI"),
        SettingsNamesText("spots", "@improve also translates", "@improve 同时翻译"),
    ]

    static let more = [
        SettingsNamesText("page.agent", "@agent hands it to", "@agent 交给"), SettingsNamesText("page.agent", "Agent"),
        SettingsNamesText("page.agent", "A notification says when it's done and opens it in Terminal; @tasks and the menu bar panel list these tasks.",
                          "做完弹通知，点通知在终端里接着聊；@tasks 和菜单栏面板列出这些任务。"),
        SettingsNamesText("page.notes", "Notes", "笔记"),
        SettingsNamesText("page.advanced", "Return runs a command typed with @; while pinyin isn't picked yet, it puts in the letters as typed. Without @, Return is a normal Return.",
                          "@ 命令写完按 ⏎ 执行。拼音没选完时，⏎ 把字母原样放进去，和平时打字一样。没有 @ 时 ⏎ 就是普通回车。"),
        SettingsNamesText("page.privacy", "@improve, @translate, @question, @agent and the like send nothing to the AI; typing and the other commands work.",
                          "@improve、@translate、@question、@agent 等不会发给 AI，打字和别的命令照常。"),
        SettingsNamesText("page.privacy", "Applies to requests to your AI service; @agent, plugins that fetch from or open a website (@stock, @x)",
                          "只用于发给你的 AI 服务的请求；@agent、从网站取数据或打开网站的插件（@stock、@x）"),
        SettingsNamesText("page.privacy", "After @, this Mac reads the text you can see in the window you type in", "打 @ 以后，这台 Mac 会读你打字的那个窗口里看得到的文字"),
        SettingsNamesText("page.privacy", "@agent and @reply also take the Chrome page.", "@agent 和 @reply 也带上 Chrome 的网页。"),
        SettingsNamesText("page.about", "For everything else, type @ at the start of a line and say what you want.", "别的事，在行首打 @，再打你想做的事。"),
        SettingsNamesText("page.troubleshoot", "in Chrome and apps like Slack or VS Code, @ commands may not read the selection",
                          "在 Chrome 和 Slack、VS Code 这类 App 里，@ 命令可能读不到选中的文字"),
        SettingsNamesText("page.troubleshoot", "@agent and @reply can't take the Chrome page along", "@agent 和 @reply 带不上 Chrome 里的网页"),
        SettingsNamesText("page.week", "@improve"), SettingsNamesText("page.week", "@translate"), SettingsNamesText("page.week", "@sig"),
        SettingsNamesText("page.week.empty", "Type @ at the start of a line to see every command", "在行首打 @，可以看到全部命令"),
        SettingsNamesText("search.improve", "Commands › @improve", "命令 › @improve"),
        SettingsNamesText("search.imessage", "Commands › @imessage", "命令 › @imessage"),
        SettingsNamesText("search.places", "Commands › @improve", "命令 › @improve"),
        SettingsNamesText("search.places", "Commands › @imessage", "命令 › @imessage"),
    ]

    static let commands = [
        SettingsNamesText("page.scripts",
                          "Each script is an @ command named after its file (weekly-report.sh → @weeklyreport); see docs/extensions.md.",
                          "每个脚本是一个 @ 命令，名字取自文件名（weekly-report.sh → @weeklyreport），写法见 docs/extensions.md。"),
        SettingsNamesText("commands.list", "Once saved, type @ and its name at the start of any text field, like @improve.",
                          "保存后，在任意输入框开头打 @ 加名字就能用，和 @improve 一样。"),
        SettingsNamesText("page.scripts", "@converttimestamp"), SettingsNamesText("page.scripts", "@bm"),
        SettingsNamesText("page.scripts", "Show in the @ list", "在 @ 列表里显示"),
        SettingsNamesText("page.scripts", "Off: it isn't in the @ command list, and @ with its name is just text; its suggestions still show.",
                          "关掉后，它不在 @ 命令列表里，打 @ 加它的名字也只是普通文字；它的建议照常出现。"),
        SettingsNamesText("page.scripts", "@bm Show in the @ list", "@bm 在 @ 列表里显示"),
        SettingsNamesText("page.scripts.all", "@improve is a built-in command", "@improve 是内置命令的名字"),
        SettingsNamesText("tile.plugin:projects.settings", "Show in the @ list", "在 @ 列表里显示"),
        SettingsNamesText("tile.plugin:projects.settings", "Off: it isn't in the @ command list, and @ with its name is just text;",
                          "关掉后，它不在 @ 命令列表里，打 @ 加它的名字也只是普通文字；"),
        SettingsNamesText("tile.plugin:projects.settings", "@projects Show in the @ list", "@projects 在 @ 列表里显示"),
        SettingsNamesText("commands.list", "@calculator", title: "Calculator"), SettingsNamesText("commands.list", "@imessage"),
        SettingsNamesText("commands.list", "@xe"),
        SettingsNamesText("commands.list", "@improve"), SettingsNamesText("commands.list", "@agent"), SettingsNamesText("commands.list", "@question"),
        SettingsNamesText("commands.list", "@weekly"), SettingsNamesText("commands.list", "@lunch"), SettingsNamesText("commands.list", "@broken"),
        SettingsNamesText("tile.plugin:stock", "What you type after @stock goes to quotes.example.com", "@stock 后面输入的内容会发到 quotes.example.com"),
        SettingsNamesText("tile.plugin:define", "Opens what you type after @define at dictionary.example.com in the browser",
                          "@define 后面的内容会在浏览器里打开 dictionary.example.com"),
        SettingsNamesText("tile.plugin:calculator", "Try @calculator", "试试 @calculator"),
        SettingsNamesText("tile.plugin:xe", "@xe"), SettingsNamesText("tile.addon:imessage", "@imessage"), SettingsNamesText("tile.own:weekly", "@weekly"),
        SettingsNamesText("tile.own:lunch", "@lunch"), SettingsNamesText("tile.refused:0", "@broken"),
        SettingsNamesText("tile.builtin:improve", "@improve"), SettingsNamesText("tile.builtin:agent", "@agent"),
        SettingsNamesText("commands.search", "@improve"), SettingsNamesText("commands.search", "@define"),
    ]

    static let apart = [
        SettingsNamesText("question.own", "@weekly"), SettingsNamesText("question.refused", "@broken"), SettingsNamesText("question.ai", "@weekly"),
        SettingsNamesText("question.plugin", "@define: its folder (", "@define：它的文件夹（"),
        SettingsNamesText("question.addon", "@imessage leaves the command list; you can install it here again at any time.",
                          "@imessage 不再出现在命令列表里；随时可以在这里装回来。"),
        SettingsNamesText("editor.examples", "@sig  Email signature", "@sig  邮件签名"),
        SettingsNamesText("editor.examples", "@py  "), SettingsNamesText("editor.examples", "@jira  Jira issues", "@jira  Jira 问题"),
        SettingsNamesText("review", "@deploy"), SettingsNamesText("review", "@sign"),
    ]

    static let all = ai + more + commands + apart
}
