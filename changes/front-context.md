---
section: Added
---

## en

- Ask about what is in front of you without copy and paste: a short request after @ that points at it ("@ 总结这个",
  "@ 这个怎么回", "@ what does this page say", `@translate 上面的，翻成日语`) reads the text of the window you are typing in,
  through Accessibility, never the screen: a chat app's conversation, the visible part of the page in Chrome, Edge, Arc,
  Brave, the other Chromium browsers and Safari, the files selected in Finder (a plain-text file's first characters too,
  which the panel says), any other app's visible window text. The panel shows what was read before anything is sent
  ("Slack: conversation, 12 messages", "Page: …", "Finder: 2 files", "Notes: window text, 8 lines"), "Reading…"
  meanwhile, and one @ puts Ask AI first once it has been read. Only words that stand for the window count: "this" as
  the last word, before page, message, email, file or text, or in "what does this mean"; 上面, 这个怎么回, 把这个…; "that"
  (and eso, isso, cela, das, それ, 그거) only before such a word or in "what does that mean", never as the last word.
  "@please improve this sentence", "@improve I know that", "@ 这个方案我觉得可以", anything with a colon, a quote or a link,
  or more than six words (twelve where the request names what it points at: "this page", 上面), is the text to work on,
  as before. A word at the end still being typed counts once a
  punctuation mark follows it or you pause for half a second, so the panel names the window before you send; nothing of
  it is sent before that: when the action key is what makes the request point, it reads and shows the window, sends
  nothing and says so, and ⏎ again sends it. Change the text so it no longer points and the window is set aside, not
  sent. Only the pointer ("@translate 这个") works on that text; `@translate` and `@improve` take the rest as their instruction; other
  commands take the window as what the request is about. Selected text or a ⌃V screenshot still comes first. ⌫ with
  nothing typed after the command takes it off for that draft. Only AI commands (one @'s rows, `@question`, `@reply`,
  `@translate`, `@improve`, your prompt commands), never `@agent`, `@note`, `@reminder` or scripts; never during secure
  input, in an app with No AI, in a field not known to be no password field, in a terminal or a password manager, from
  AllInOneIME's own windows; Hide sensitive information covers it. Where a window shows nothing (WeChat 4) it says so
  once: paste a screenshot with ⌃V. The switch is Settings → More Settings → Privacy → "@ reads the window in front and
  the Chrome page" (the `agentPageContext` key, as before).

## zh-CN

- 不用复制粘贴就能问眼前的内容：@ 后面短短一句、指着眼前的东西（“@ 总结这个”、“@ 这个怎么回”、“@ what does this page say”、
  `@translate 上面的，翻成日语`）时，通过辅助功能读取正在打字的窗口里的文字，从不截屏：聊天 App 的对话、Chrome、Edge、Arc、Brave 等
  Chromium 浏览器和 Safari 网页里看得到的部分、访达里选中的文件（纯文本文件也读开头一段，候选框会写明）、其他 App 窗口里看得到的文字。
  发送之前面板先显示读到了什么（“Slack：对话，12 条消息”、“网页：…”、“访达：2 个文件”、“备忘录：窗口文字，8 行”），读取时显示“读取中…”，
  读好以后一个 @ 把问 AI 排第一。只有确实指着窗口的词才算：“这个”在句末、后面跟着消息、网页、文章、文件这类词、或在“这个怎么回”
  “把这个…”里，“上面”，英文的 this 在句末或在 this page、what does this mean 里；“@please improve this sentence”、“@ 这个方案我觉得可以”，
  以及带冒号、引号、链接或超过六个词的（点明了指的是什么的，如“这封邮件”“上面”，放宽到十二个词），都是要处理的文字本身，和以前一样；
  that（以及 eso、isso、cela、das、それ、그거）只在 that page、
  what does that mean 这类说法里算，在句末不算，“@improve I know that”还是要处理的文字。句末还在打的英文词后面跟了标点、或停顿半秒才算，
  所以发送前候选框就写明了带什么；在那之前窗口里的东西一点都不发：要是按执行键才让这句话指着窗口，这一下只读窗口、显示出来，不发送，
  并提示一句，再按 ⏎ 才连同它一起发送。
  改了字、不再指着窗口时，窗口放到一边，不发送。只有指代词（“@translate 这个”）时处理的就是这段文字；`@translate`、`@improve` 把另外打的字
  当作要求；别的命令把窗口当作请求说的内容。选中的文字和 ⌃V 的截图仍然优先。命令后面什么都没写时按 ⌫ 拿掉它，这条草稿里不再读。只用于
  AI 命令（一个 @ 的各行、`@question`、`@reply`、`@translate`、`@improve`、你的提示词命令），不用于 `@agent`、`@note`、`@reminder` 和
  脚本；系统安全输入、不用 AI 的 App、还没确认不是密码框的输入框、终端、密码管理器和 AllInOneIME 自己的窗口都不读；“发送前隐藏敏感信息”
  同样适用。窗口里什么都读不到时（微信 4）提示一次：用 ⌃V 贴截图。开关在设置 →“更多设置”→“隐私”→“@ 读眼前的窗口和 Chrome 的网页”
  （仍是 `agentPageContext`）。
