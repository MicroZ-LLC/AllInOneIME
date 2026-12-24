import Foundation

enum AutocompleteChatSpecTexts {
    struct Text: Sendable, CustomStringConvertible {
        var place: String
        var file: String
        var words: String
        var description: String { "\(file), \(place)" }

        init(_ place: String, _ file: String, _ words: String) { (self.place, self.file, self.words) = (place, file, words) }
    }

    static let privacyItem: [Text] = [
        Text("part 1 of the Autocomplete item", "docs/privacy.md",
             #"Autocomplete (off by default) works after each pause. It reads the text around the caret: up to 1,500 characters before it and 200 after it. Of that it sends the caret's line, up to 200 characters before it in the same language and up to 200 after it to the AI provider you picked in Settings, the one commands use. AllInOneIME Cloud is such a provider too: it needs a sign-in, and Autocomplete has to be turned on for it once on each Mac. With Apple Intelligence picked, the text stays on this Mac, and Autocomplete reads no messages."#),
        Text("part 2 of the Autocomplete item", "docs/privacy.md",
             #"In a chat app it can read (Slack, Discord, WhatsApp; by design also Messages, Telegram, Signal and LINE) it also sends the last messages above the field, other people's included (0.7.9). You press no key for this. At most 600 characters of messages go with one request, as the app shows them, with names and times. They are the last rows of the list above the field, in the same part of the window."#),
        Text("part 3 of the Autocomplete item", "docs/privacy.md",
             #"The messages are read on this Mac with Accessibility (where you allowed it), never the screen, only when a request is about to go, and again for each request. They are not kept and not logged. If you press a key, click or leave the field while they are read, none of them is sent. Nothing else of the window is sent: not its title, not your other chats. Nor is "Your name"."#),
        Text("part 4 of the Autocomplete item", "docs/privacy.md",
             #"Autocomplete reads no messages during secure input, in a field the Mac hasn't told is no password field, in an app with No AI, or while "@ reads the window in front and the Chrome page" (Settings → More Settings → Privacy) is off. Microsoft Teams and Lark would have to be woken for it, so no messages go there; nor in WeChat, which tells no text, nor in mail apps and on web pages."#),
        Text("part 5 of the Autocomplete item", "docs/privacy.md",
             #"Sensitive information is hidden first, in the messages too, when "Hide sensitive information before sending" (Settings → More Settings → Privacy, on by default for new installs) is on, as for any request. It can't recognize people's names or addresses: add those to your own words. A phrase split over two messages is found only when no name and no time stands between its parts."#),
        Text("part 6 of the Autocomplete item", "docs/privacy.md",
             #"Where it's turned on, the switch says what goes and where. Kept are only its last 20 suggestions, in memory, and its counts (no text) in the input method's own preferences. In a chat app whose messages go along, a suggestion is kept only when you press Esc on it, so that it doesn't come back."#),
        Text("part 7 of the Autocomplete item", "docs/privacy.md",
             #"Autocomplete never runs during secure input, in a password field it can tell (without Accessibility a few aren't told: Troubleshoot says so) or in the apps it never runs in (terminals, password managers, remote desktops)."#),
        Text("part 8 of the Autocomplete item", "docs/privacy.md",
             #"To stop the messages only, turn off "@ reads the window in front and the Chrome page" (then @ does not read the window either). To stop it in one app, turn on No AI for that app. To stop all of it, turn off Autocomplete. An app that an earlier version set to always keeps Autocomplete, without messages, until you remove that in Settings → More Settings → Advanced → Previous per-app settings."#),
        Text("part 1 of the Autocomplete item", "docs/zh-CN/privacy.md",
             #"续写（默认关）在每次停顿后工作。它读光标前后的文字：前面最多 1,500 字，后面最多 200 字；把其中光标所在行、它前面同一语言的最多 200 字和光标后最多 200 字，发给你在设置里选的 AI 服务（命令用的那个）。AllInOneIME 云也是这样的服务：要先登录，并在每台 Mac 上为它打开一次续写。选的是 Apple Intelligence 时，文字留在这台 Mac 上，续写也不读消息。"#),
        Text("part 2 of the Autocomplete item", "docs/zh-CN/privacy.md",
             #"在读得到消息的聊天 App（Slack、Discord、WhatsApp；按设计还有「信息」、Telegram、Signal 和 LINE）里，它还会发送输入框上面最近的几条消息，包括别人发的（0.7.9）。这不需要你按任何键。一次请求最多带 600 字的消息，按 App 显示的样子，带着名字和时间。它们是窗口同一部分里、输入框上面那个列表的最后几行。"#),
        Text("part 3 of the Autocomplete item", "docs/zh-CN/privacy.md",
             #"这些消息用「辅助功能」（要你允许过）在这台 Mac 上读，从不截屏；只在马上要发请求时读，每次请求都重新读。读到的内容不保存，也不写进日志。读的时候你按了键、点了鼠标或离开了输入框，读到的消息一条也不发。窗口里别的内容不发：标题不发，别的聊天也不发。「你的名字」也不发。"#),
        Text("part 4 of the Autocomplete item", "docs/zh-CN/privacy.md",
             #"这些时候续写不读消息：安全输入时；Mac 还没确认不是密码框的输入框；设了「不用 AI」的 App；「@ 读眼前的窗口和 Chrome 的网页」（设置 →「更多设置」→「隐私」）关着时。Microsoft Teams 和 Lark 要先唤醒才读得到，所以那里不带消息；微信不把文字告诉辅助功能，也不带；邮件 App 和网页里也不带。"#),
        Text("part 5 of the Autocomplete item", "docs/zh-CN/privacy.md",
             #"打开了「发送前隐藏敏感信息」（设置 →「更多设置」→「隐私」，新安装默认开）时，先隐藏敏感信息，消息里的也一样，和所有请求相同。它认不出人名和地址：请加到「要隐藏的词」里。一个词组分在两条消息里时，中间没有名字和时间才找得到。"#),
        Text("part 6 of the Autocomplete item", "docs/zh-CN/privacy.md",
             #"打开它的地方都写明发什么、发到哪里。保存的只有内存里最近 20 条建议，和输入法偏好设置里的统计数字（不含文字）。在会带上消息的聊天 App 里不留建议；只记住你按 Esc 不要的那条，免得它再出来。"#),
        Text("part 7 of the Autocomplete item", "docs/zh-CN/privacy.md",
             #"安全输入时、认得出的密码框里（没有辅助功能时少数密码框认不出，「排查问题」会提示）和它从不运行的 App 里（终端、密码管理器、远程桌面），续写本身也不运行。"#),
        Text("part 8 of the Autocomplete item", "docs/zh-CN/privacy.md",
             #"只想不带消息：关掉「@ 读眼前的窗口和 Chrome 的网页」（关掉后 @ 也不读窗口）。只想在某个 App 里不用：给它打开「不用 AI」。全部不要：关掉续写。以前的版本设成总是续写的 App，关掉续写后照样续写，但不带消息；要停掉，在 设置 →「更多设置」→「高级」→「以前的按 App 设置」里点「移除」。"#),
    ]

    static let others: [Text] = [
        Text("the window in front", "docs/privacy.md",
             #"Autocomplete, while you have it on, sends a chat app's last messages by its own rule: see Autocomplete below."#),
        Text("the window in front", "docs/zh-CN/privacy.md",
             #"续写打开时，按它自己的规则发送聊天 App 里最近的几条消息：见下面「续写」一条。"#),
        Text("your name", "docs/privacy.md",
             #"Autocomplete doesn't send it: it only compares it, on this Mac, with the names on a chat's messages, to mark your own."#),
        Text("your name", "docs/zh-CN/privacy.md",
             #"续写不发送它，只在这台 Mac 上拿它和聊天消息上的名字比对，好标出哪些是你发的。"#),
        Text("what it learns", "docs/privacy.md",
             #"(Autocomplete, while it is on, reads a chat's last messages itself, for its own requests: see Autocomplete above.)"#),
        Text("what it learns", "docs/zh-CN/privacy.md",
             #"（续写打开时，会为它自己的请求另外读聊天里最近的消息：见上面「续写」一条。）"#),
        Text("what it sends", "docs/input.md",
             #"In a chat app it can read (Slack, Discord, WhatsApp; by design also Messages, Telegram, Signal and LINE) also the last messages above the field, other people's included, at most 600 characters, the newest last, so that the suggestion fits what you answer. They are read with Accessibility after the pause, for that request only, for at most 0.2 seconds; where that isn't enough, fewer messages go, or none. In Slack and Discord it can tell your messages from the others' only when "Your name" (Settings → More Settings → Privacy) is filled in. Not in Microsoft Teams and Lark, which would have to be woken for it, not in WeChat, which tells no text, and not in mail apps or on web pages. "@ reads the window in front and the Chrome page", on the same page, turns the messages off. See [Privacy](privacy.md)."#),
        Text("what it sends", "docs/zh-CN/input.md",
             #"在读得到消息的聊天 App（Slack、Discord、WhatsApp；按设计还有「信息」、Telegram、Signal、LINE）里，还发输入框上面最近的几条消息，包括别人发的，最多 600 字，最新的在最后，这样灰字才接得上你在回复的话。消息在停顿之后用「辅助功能」读，只为这一次请求，最多读 0.2 秒；来不及时少带几条，或者不带。在 Slack 和 Discord 里，要填了「你的名字」（设置 →「更多设置」→「隐私」）才分得清哪些消息是你发的。Microsoft Teams 和 Lark 要先唤醒才读得到，所以不带；微信不告诉文字，也不带；邮件 App 和网页里也不带。同一页的「@ 读眼前的窗口和 Chrome 的网页」可以关掉消息。见[隐私](privacy.md)。"#),
        Text("when", "docs/input.md",
             #"In a chat app whose messages go along, no suggestion is kept (another chat can have the same words before the caret), except one you pressed Esc on. If you click, scroll or use a shortcut before the answer is in, nothing shows."#),
        Text("when", "docs/zh-CN/input.md",
             #"在会带上消息的聊天 App 里不留灰字（换一个聊天，光标前可能是同样的字），只记住你按 Esc 不要的那条。回应回来之前你点了、滚动了或按了快捷键，就什么都不出。"#),
        Text("the model", "docs/input.md",
             #"with the lines "Each pause sends the text near the caret to …", "In chat apps it can read, such as Slack and WhatsApp, the last messages go too, other people's included" (only while "@ reads the window in front and the Chrome page" is on) and "Hidden words are removed first" (only when hiding sensitive information is on, as for commands)"#),
        Text("the model", "docs/zh-CN/input.md",
             #"下面几行「每次停顿会把光标附近的文字发给 …」「在读得到消息的聊天 App（如 Slack、WhatsApp）里，最近的几条消息也一起发，包括别人发的」（「@ 读眼前的窗口和 Chrome 的网页」开着时才有）和「隐藏词会先去掉」（开着「隐藏敏感信息」时才有，和命令一样）"#),
        Text("each app", "docs/input.md",
             #"; with Autocomplete off, an app set to always sends no messages"#),
        Text("each app", "docs/zh-CN/input.md",
             #"；续写关着时，设了总是的 App 不带消息"#),
        Text("the setting", "docs/settings.md",
             #"; while autocomplete is on, it also lets a chat app's last messages go with each request"#),
        Text("the setting", "docs/zh-CN/settings.md",
             #"；续写打开时，也管每次请求带不带聊天 App 里最近的几条消息"#),
        Text("reading the window", "docs/app-support.md",
             #"Autocomplete reads a chat's last messages in its own, lighter way: see [Autocomplete](#autocomplete)."#),
        Text("reading the window", "docs/zh-CN/app-support.md",
             #"续写用自己的、更轻的方式读聊天里最近的消息：见[续写](#续写)。"#),
        Text("the table of messages", "docs/app-support.md",
             #"Messages that go along with a request (with a cloud provider):"#),
        Text("the table of messages", "docs/zh-CN/app-support.md",
             #"请求会带上的消息（用云端服务时）："#),
        Text("the guide on autocomplete", "docs/guide/features/autocomplete.md",
             #"In chat apps it can read, such as Slack and WhatsApp, the last messages go too, other people's included. To stop that, turn off **@ reads the window in front and the Chrome page** in **Settings → More Settings → Privacy**."#),
        Text("the guide on autocomplete", "docs/zh-CN/guide/features/autocomplete.md",
             #"在读得到消息的聊天 App（如 Slack、WhatsApp）里，最近的几条消息也一起发，包括别人发的；在 **设置 → 更多设置 → 隐私** 里关掉 **@ 读眼前的窗口和 Chrome 的网页** 就不发。"#),
        Text("the guide on privacy", "docs/guide/features/privacy.md",
             #"In chat apps it can read, such as Slack and WhatsApp, it also sends the last messages, other people's included."#),
        Text("the guide on privacy", "docs/zh-CN/guide/features/privacy.md",
             #"在读得到消息的聊天 App（如 Slack、WhatsApp）里，还会发送最近的几条消息，包括别人发的。"#),
        Text("the guide on the window", "docs/guide/features/privacy.md",
             #"Autocomplete is the exception: while it is on, it sends a chat app's last messages by itself."#),
        Text("the guide on the window", "docs/zh-CN/guide/features/privacy.md",
             #"续写是例外：打开以后，它会自己发送聊天 App 里最近的几条消息。"#),
        Text("the shipped guide", "Resources/user-guide.md",
             #"In chat apps it can read, the last messages go too, other people's included; a switch in Privacy stops that."#),
        Text("the shipped guide", "Resources/user-guide.md",
             #"在读得到的聊天 App 里还会发最近几条消息，包括别人发的；「隐私」里能关。"#),
        Text("the shipped guide", "Resources/user-guide.md",
             #"or with Autocomplete on (a chat's last messages too)."#),
        Text("the shipped guide", "Resources/user-guide.md",
             #"或开了续写（聊天里最近的消息也发），"#),
        Text("the shipped guide", "Resources/user-guide.md",
             #"a few excerpts of this guide, never your settings or keys."#),
        Text("the shipped guide", "Resources/user-guide.md",
             #"这份指南的几段，不含你的设置或密钥。"#),
        Text("a row of the table", "docs/app-support.md",
             #"| App | State | Notes |"#),
        Text("a row of the table", "docs/app-support.md",
             #"| Slack, Discord, WhatsApp | By design | The last messages above the field go along, at most 600 characters. |"#),
        Text("a row of the table", "docs/app-support.md",
             #"| Messages, Telegram, Signal, LINE | By design | As above. Not tested. |"#),
        Text("a row of the table", "docs/app-support.md",
             #"| Microsoft Teams, Lark / Feishu | No | They show their chat only after a system accessibility switch is on; autocomplete doesn't turn it on at every pause. |"#),
        Text("a row of the table", "docs/app-support.md",
             #"| WeChat, Zoom | No | They give Accessibility no text. |"#),
        Text("a row of the table", "docs/app-support.md",
             #"| Mail apps, web pages, all other apps | No | Only the text around the caret goes. |"#),
        Text("a row of the table", "docs/zh-CN/app-support.md",
             #"| App | 状态 | 说明 |"#),
        Text("a row of the table", "docs/zh-CN/app-support.md",
             #"| Slack、Discord、WhatsApp | 按设计 | 带上输入框上面最近的几条消息，最多 600 字。 |"#),
        Text("a row of the table", "docs/zh-CN/app-support.md",
             #"| 信息、Telegram、Signal、LINE | 按设计 | 同上，没有测试。 |"#),
        Text("a row of the table", "docs/zh-CN/app-support.md",
             #"| Microsoft Teams、Lark / 飞书 | 不能 | 要打开一个系统辅助功能开关才给出聊天内容；续写不会在每次停顿时去打开它。 |"#),
        Text("a row of the table", "docs/zh-CN/app-support.md",
             #"| 微信、Zoom | 不能 | 它们不给「辅助功能」任何文字。 |"#),
        Text("a row of the table", "docs/zh-CN/app-support.md",
             #"| 邮件 App、网页、其他 App | 不能 | 只发光标附近的文字。 |"#),
    ]

    struct Change: Sendable, CustomStringConvertible {
        var note: String
        var changelog: String
        var words: String
        var released: Released
        var description: String { "\(note), \(changelog)" }
    }

    struct Released: Sendable {
        var start: String
        var facts: [[String]] = []
    }

    static let changes: [Change] = [
        Change(note: "autocomplete-messages.md", changelog: "CHANGELOG.md",
               words: #"- Autocomplete knows what you answer: in Slack, Discord and WhatsApp (by design also in Messages, Telegram, Signal and LINE, not tested yet), each pause also sends the last messages above the field (up to 600 characters, other people's included) to your AI provider, with sensitive information hidden first when that is turned on. Autocomplete stays off by default. Settings → More Settings → Privacy → "@ reads the window in front and the Chrome page" turns the messages off."#,
               released: Released(start: "Autocomplete knows what you answer:", facts: [
                   ["AI provider of your own", "last messages above the field", "600 characters", "other people's included", "sensitive information hidden first"],
                   ["Apple Intelligence", "stays on this Mac", "reads no messages"],
                   ["Autocomplete stays off by default"],
                   ["@ reads the window in front and the Chrome page", "turns the messages off"],
               ])),
        Change(note: "autocomplete-messages.md", changelog: "CHANGELOG.zh-CN.md",
               words: #"- 续写知道你在回复什么：在 Slack、Discord 和 WhatsApp 里（按设计「信息」、Telegram、Signal 和 LINE 里也行，还没有测试），每次停顿还会把输入框上面最近的几条消息（最多 600 字，包括别人发的）发给你选的 AI 服务；打开了「发送前隐藏敏感信息」时，先隐藏敏感信息。续写默认仍然关闭。设置 →「更多设置」→「隐私」→「@ 读眼前的窗口和 Chrome 的网页」可以关掉消息。"#,
               released: Released(start: "续写知道你在回复什么：", facts: [
                   ["你自己的 AI 服务", "输入框上面最近的几条消息", "600 字", "包括别人发的"],
                   ["发送前隐藏敏感信息", "先隐藏敏感信息"],
                   ["Apple Intelligence", "只在这台 Mac 上", "不读这些消息"],
                   ["续写默认仍然关闭"],
                   ["@ 读眼前的窗口和 Chrome 的网页", "关掉消息"],
               ])),
        Change(note: "autocomplete-click.md", changelog: "CHANGELOG.md",
               words: #"- Autocomplete shows nothing if you clicked, scrolled or used a shortcut before the answer was in."#,
               released: Released(start: #"Autocomplete shows nothing if you clicked, scrolled or used a shortcut before the answer was in."#)),
        Change(note: "autocomplete-click.md", changelog: "CHANGELOG.zh-CN.md",
               words: #"- 回应回来之前你点了、滚动了或按了快捷键，续写就什么都不出。"#,
               released: Released(start: #"回应回来之前你点了、滚动了或按了快捷键，续写就什么都不出。"#)),
    ]
}
