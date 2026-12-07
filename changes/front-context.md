---
section: Added
---

## en

- Ask about what is in front of you without copy and paste: a short request after @ that points at it ("@ 总结这个",
  "@ 这个怎么回", "@ what does this page say", `@translate 上面的，翻成日语`) reads the text of the window you are typing in,
  through Accessibility, never the screen: a chat app's conversation, the visible part of the page in Chrome, Edge, Arc,
  Brave, the other Chromium browsers and Safari (with the caret in a message or reply box, a multi-line one, only the
  thread that box belongs to, its latest part, or, with too little above the box to be a thread (a new chat, a short
  email, a compose form), the box's own pane, leaving out what the page marks as another pane beside it: its landmarks
  (navigation, banner, sidebar, footer), its tables (the inbox beside an open email) and its lists of links (other chats
  or folders); a reply box after the page's main content takes that content's posts, a box in a dialog the whole dialog,
  a box in a frame at most its frame; where that shows nothing, nothing is read, never the rest of the window; a one-line
  box, or a page that gives no structure to tell by (no landmarks, tables or lists of links) with under 200 characters
  before the box, takes the visible page; `@reply` and `@agent` in Chrome take the same, never the whole page with it), the files selected in Finder
  (a plain-text file's first characters too, which the panel says; none on a network volume), any other app's visible window text. The panel shows what was read before anything is sent
  ("Slack: conversation, 12 messages", "Page: …", "Page: … · this thread" or "· this pane" where only that goes,
  "Finder: 2 files", "Notes: window text, 8 lines"), "Reading…"
  meanwhile, and one @ puts Ask AI first once it has been read. Only words that stand for the window count: "this" as
  the whole request or next to what you ask done to it ("summarize this", "总结一下这个", "总结下这个", "这个总结下",
  "check this", "explain this to me"; "@ I love this", "@ 我很喜欢这个" are text), before page, message, email, file
  or text, or in "what does this mean" or "what is this"; 上面, 这个怎么回, 把这个…; "that"
  (and eso, isso, cela, das, それ, 그거) only before such a word or in "what does that mean", never as the last word;
  上面, above, 以上, 上の, 위에, oben, arriba and acima only where they stand for what is above ("上面说的对吗", "总结上面",
  "the message above"), not in "书在桌子上面", "above 30 degrees", "三个月以上", "100MB以上" or "files above 2GB".
  "@please improve this sentence", "@improve I know that", "@ 这个方案我觉得可以", anything with a colon, a quote or a link,
  or more than six words (twelve where the request names what it points at: "this page", 上面), is the text to work on,
  as before. A word at the end still being typed counts once a
  punctuation mark follows it or you pause for half a second, so the panel names the window before you send; nothing of
  it is sent before that: when the action key is what makes the request point, or you press it (⏎, Tab) while
  "Reading…" shows, it sends nothing (in one @ it picks no row unless you moved to one with ↑↓: Ask AI is first once the
  window is read); once the panel names the window it says so, and ⏎ again sends it. Change the text so it no longer
  points and the window is set aside, not sent. `@translate` and `@improve` take the window only when the request is the
  pointer, alone ("@translate 这个": the window's text is what's translated), into a language in any interface language
  (`@translate これを英語に翻訳して`, `@translate 이거 영어로`, `@translate esto al inglés`) or before a comma and their
  instruction (`@translate 上面的，翻成日语`, `@translate 这个，正式一点`); "@translate 这个怎么卖", "@translate I love this"
  or "@translate 这个，我觉得不行" translates what is typed, as before. Other commands take the window
  as what the request is about. Selected text or a ⌃V screenshot still comes first. ⌫ with nothing typed after the
  command (or after a lone @) takes it off for that draft. A read that takes too long isn't tried again in that draft:
  ⏎ sends without the window (in one @, Ask AI stays first). ⌘R on a saved question never reads it. Only AI commands (one @'s rows, `@question`, `@reply`,
  `@translate`, `@improve`, your prompt commands), never `@agent`, `@note`, `@reminder` or scripts; never during secure
  input, in an app with No AI, in a field not known to be no password field, in a terminal or a password manager, from
  AllInOneIME's own windows; Hide sensitive information covers it. Where a window shows nothing (WeChat 4) it says so
  once: paste a screenshot with ⌃V. The switch is Settings → More Settings → Privacy → "@ reads the window in front and
  the Chrome page" (the `agentPageContext` key, as before).

## zh-CN

- 不用复制粘贴就能问眼前的内容：@ 后面短短一句、指着眼前的东西（“@ 总结这个”、“@ 这个怎么回”、“@ what does this page say”、
  `@translate 上面的，翻成日语`）时，通过辅助功能读取正在打字的窗口里的文字，从不截屏：聊天 App 的对话、Chrome、Edge、Arc、Brave 等
  Chromium 浏览器和 Safari 网页里看得到的部分（光标在回复框、消息框（多行的框）里时只带这个框所在的那个对话，最新的部分；框上面的内容太少、算不上对话时
  （新开的聊天、很短的邮件、写信的表单）只带这个框所在的那一栏；网页标明是旁边另一栏的不带：地标（导航、页眉、侧栏、页脚）、表格（打开的邮件旁边的收件箱）
  和链接列表（别的聊天、文件夹）；回复框在网页主要内容之后时连同主要内容里的帖子一起带，框在对话框里时带整个对话框，框在内嵌框架里时最多带这个框架；
  这些地方什么都看不到时什么都不带，不会改带整个窗口；单行的框，以及没有可以用来分辨的结构（没有地标、表格或链接列表）、框前面又不到 200 个字的网页，带看得到的网页；Chrome 里的
  `@reply` 和 `@agent` 带的也一样，不会再连整个网页一起带）、访达里选中的文件（纯文本文件也读开头一段，候选框会写明；网络卷上的不读）、其他 App 窗口里看得到的文字。
  发送之前面板先显示读到了什么（“Slack：对话，12 条消息”、“网页：…”，只带那段对话或那一栏时“网页：… · 这段对话”“网页：… · 这一栏”，“访达：2 个文件”、“备忘录：窗口文字，8 行”），读取时显示“读取中…”，
  读好以后一个 @ 把问 AI 排第一。只有确实指着窗口的词才算：“这个”单独一个或紧挨着要做的事（“总结一下这个”“总结下这个”“这个总结下”“看看这个”）、后面跟着
  消息、网页、文章、文件这类词、或在“这个怎么回”“把这个…”里，“上面”，英文的 this 单独一个或紧跟在动词后面（summarize this、check this、
  explain this to me）、或在 this page、what does this mean、what is this 里（“@ 我很喜欢这个”“@ I love this”是文字本身）；“@please improve this sentence”、“@ 这个方案我觉得可以”，
  以及带冒号、引号、链接或超过六个词的（点明了指的是什么的，如“这封邮件”“上面”，放宽到十二个词），都是要处理的文字本身，和以前一样；
  that（以及 eso、isso、cela、das、それ、그거）只在 that page、
  what does that mean 这类说法里算，在句末不算，“@improve I know that”还是要处理的文字；上面、above、以上、上の、위에、oben、arriba、
  acima 只在确实指着上文时才算（“上面说的对吗”、“总结上面”、“the message above”），“书在桌子上面”、“above 30 degrees”、“三个月以上”、“100MB以上”、“files above 2GB”不算。句末还在打的英文词后面跟了标点、或停顿半秒才算，
  所以发送前候选框就写明了带什么；在那之前窗口里的东西一点都不发：要是按执行键才让这句话指着窗口，或在“读取中…”时按了执行键（⏎、Tab），
  这一下都不发送（一个 @ 里也不选哪一行，除非用 ↑↓ 移到了某一行：读好以后问 AI 排第一）；候选框写明了窗口以后提示一句，再按 ⏎ 才连同它
  一起发送。改了字、不再指着窗口时，窗口放到一边，不发送。`@translate`、`@improve` 只在这句话就是指代词时才带窗口：单独一个
  （“@translate 这个”，翻译的就是窗口里的文字）、翻成某种语言（各种界面语言的说法都行：`@translate これを英語に翻訳して`、
  `@translate 이거 영어로`、`@translate esto al inglés`）、或加逗号再写要求（`@translate 上面的，翻成日语`、`@translate 这个，正式一点`）；
  “@translate 这个怎么卖”、“@translate I love this”、“@translate 这个，我觉得不行”翻译的是打的字，和以前一样。别的命令把窗口当作请求说的内容。选中的文字和 ⌃V 的截图仍然优先。命令后面（或单独一个 @ 后面）什么都没写时
  按 ⌫ 拿掉它，这条草稿里不再读。读得太久的，这条草稿里不再重读：按 ⏎ 不带窗口发送（一个 @ 里问 AI 仍排第一）。⌘R 重问保存的问题时不读窗口。只用于
  AI 命令（一个 @ 的各行、`@question`、`@reply`、`@translate`、`@improve`、你的提示词命令），不用于 `@agent`、`@note`、`@reminder` 和
  脚本；系统安全输入、不用 AI 的 App、还没确认不是密码框的输入框、终端、密码管理器和 AllInOneIME 自己的窗口都不读；“发送前隐藏敏感信息”
  同样适用。窗口里什么都读不到时（微信 4）提示一次：用 ⌃V 贴截图。开关在设置 →“更多设置”→“隐私”→“@ 读眼前的窗口和 Chrome 的网页”
  （仍是 `agentPageContext`）。
