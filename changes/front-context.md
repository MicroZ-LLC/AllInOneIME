---
section: Added
---

## en

- Ask about what is in front of you without copy and paste. Type a request after @ (or after `@question`) and the list
  offers two rows next to each other: "Ask AI", which sends only what you typed, and "Ask AI · with what's in front",
  which sends it with the text of the window you are typing in; its comment says what would go ("Slack: conversation,
  12 messages", "Page: … · this thread", "Finder: 2 files", "Notes: window text, 8 lines"), "Reading…" until it has been
  read. You choose; the words only choose which row comes first: a request that points at what is in front ("@ 总结这个",
  "@ 这个怎么回", "@ what does this page say", "@ summarize the message above") puts "with what's in front" first and
  highlighted, anything else ("@ 总结下") puts "Ask AI" first. The two rows come first of what a request offers, before
  Improve and Translate; a command's name (`@tr`), a sum, a web address, an app or a reminder keeps its first row. One
  key sends: ⏎, Tab, the action key, ⌥ and the row's number, or a click. Picked while "Reading…" shows, it waits for the
  read and sends; with the text changed since the read, it reads again first, never sending a read made for other text
  (edit the text or move with ↑↓ while it waits and it sends nothing). The window is read on this Mac once you pause
  typing, once per pause, never per key and never while you type a command's name, through Accessibility, never the
  screen: a chat app's conversation (only the messages of the pane you type in), the visible part of the page in
  Chrome, Edge, Arc, Brave, the other Chromium browsers and Safari (with the caret in a message or reply box, only that
  box's thread, its latest part, or, with too little above the box to be a thread, the box's own pane: an open email's
  messages, never the inbox, the navigation or another pane beside it; `@reply` and `@agent` in Chrome take the same,
  never the whole page with it), the files selected in Finder (a plain-text file's first characters too, which the row
  says; none on a network volume), any other app's visible window text. Nothing of it leaves your Mac unless you pick
  that row. With selected text, a ⌃V screenshot or pasted text there is no second row: that is what goes, as before.
  Where nothing can be read (WeChat 4) only "Ask AI" shows, and where your request points at the window a hint says to
  paste a screenshot with ⌃V; a read that takes too long takes the row away for that draft. `@translate`, `@improve`,
  `@reply` and your prompt commands take the window when the request points at it, as a chip shown before anything is
  sent ("@translate 这个": the window's text is what's translated; `@translate 上面的，翻成日语`, `@translate this page into
  Japanese`, "@reply 这个怎么回"); the action key that makes the request point, or comes while "Reading…" shows, sends
  nothing, and ⏎ again sends it with the window. Only words that stand for the window point: "this" as the whole request
  or right after what you ask done to it ("summarize this", "总结一下这个", "总结下这个", "explain this to me"), before
  page, message, email, file or text, or in "what does this mean" or "what is this"; 上面, 这个怎么回, 把这个…; "that"
  (and eso, isso, cela, das, それ, 그거) only before such a word or in "what does that mean"; above, 上面, 以上, 上の, 위에,
  oben, arriba and acima only where they stand for what is above ("总结上面", "the message above", not "书在桌子上面" or
  "above 30 degrees"); "@ I love this", "@please improve this sentence", anything with a colon, a quote or a link, or
  more than six words (twelve where the request names what it points at), points at nothing. A word at the end still
  being typed counts once a punctuation mark follows it, you pause for half a second, or at the action key. Never for
  `@agent`, `@note`, `@reminder` or scripts; never during secure input, in an app with No AI, in a field not known to be
  no password field, in a terminal or a password manager, from AllInOneIME's own windows; ⌘R on a saved question never
  reads it; Hide sensitive information covers it. The switch is Settings → More Settings → Privacy → "@ reads the window
  in front and the Chrome page" (the `agentPageContext` key, as before): off, nothing is read and only "Ask AI" shows.

## zh-CN

- 不用复制粘贴就能问眼前的内容。在 @ 后面（或 `@question` 后面）写下请求，列表里并排给出两行：“问 AI”只发送你打的字，“问 AI · 带上眼前的内容”
  连同正在打字的窗口里的文字一起发送；它的备注写明会带什么（“Slack：对话，12 条消息”、“网页：… · 这段对话”、“访达：2 个文件”、
  “备忘录：窗口文字，8 行”），读好之前显示“读取中…”。由你来选，用词只决定哪一行排第一：指着眼前内容的请求（“@ 总结这个”、
  “@ 这个怎么回”、“@ what does this page say”、“@ summarize the message above”）把“带上眼前的内容”排第一并选中，其他的（“@ 总结下”）
  “问 AI”排第一。这两行排在请求给出的其他行前面，在改写、翻译之前；命令名（`@tr`）、算式、网址、App、提醒仍各自排第一。一个键就发送：
  ⏎、Tab、执行键、⌥ 加这一行的数字或点一下。在“读取中…”时选它，会等读完再发送；读完以后又改了字的，会先重读，从不把为别的文字读的内容发出去
  （等待时改了字或用 ↑↓ 移开，就不发送）。窗口在你停顿打字时在这台 Mac 上读取，每次停顿读一次，不是每个键都读，打命令名时不读；通过辅助功能读取，
  从不截屏：聊天 App 的对话（只带你打字的那一栏里的消息）、Chrome、Edge、Arc、Brave 等 Chromium 浏览器和 Safari 网页里看得到的部分（光标在
  回复框、消息框里时只带这个框所在的那个对话，最新的部分；框上面的内容太少、算不上对话时只带这个框所在的那一栏：打开的邮件只带这封邮件的往来，
  从不带旁边的收件箱、导航或其他栏；Chrome 里的 `@reply` 和 `@agent` 带的也一样，不会再连整个网页一起带）、访达里选中的文件（纯文本文件也读开头一段，
  这一行会写明；网络卷上的不读）、其他 App 窗口里看得到的文字。不选这一行，读到的东西一点都不离开你的 Mac。有选中的文字、⌃V 贴进来的截图或文字时
  没有第二行：和以前一样带的就是它们。什么都读不到时（微信 4）只有“问 AI”一行，请求指着窗口时提示用 ⌃V 贴截图；读得太久的，这条草稿里不再有这一行。
  `@translate`、`@improve`、`@reply` 和你的提示词命令在请求指着窗口时带上窗口，发送前先显示写明内容的标签（“@translate 这个”翻译的就是窗口里的文字；
  `@translate 上面的，翻成日语`、`@translate this page into Japanese`、“@reply 这个怎么回”）；按执行键才让请求指着窗口、或在“读取中…”时按了
  执行键，这一下不发送，再按 ⏎ 才连同窗口一起发送。只有确实指着窗口的词才算：“这个”单独一个或紧挨着要做的事（“总结一下这个”“总结下这个”、
  “summarize this”“explain this to me”）、后面跟着消息、网页、文章、文件这类词、或在 what does this mean、what is this 里；上面、这个怎么回、
  把这个…；that（以及 eso、isso、cela、das、それ、그거）只在这类词前面或 what does that mean 里才算；上面、above、以上、上の、위에、oben、
  arriba、acima 只在确实指着上文时才算（“总结上面”、“the message above”，“书在桌子上面”、“above 30 degrees”不算）；“@ 我很喜欢这个”、
  “@please improve this sentence”，以及带冒号、引号、链接或超过六个词的（点明了指的是什么的放宽到十二个词）都不算。句末还在打的英文词，
  后面跟了标点、停顿半秒或按执行键时才算。不用于 `@agent`、`@note`、`@reminder` 和脚本；系统安全输入、不用 AI 的 App、还没确认不是密码框的输入框、
  终端、密码管理器和 AllInOneIME 自己的窗口都不读；⌘R 重问保存的问题时不读窗口；“发送前隐藏敏感信息”同样适用。开关在设置 →“更多设置”→“隐私”→
  “@ 读眼前的窗口和 Chrome 的网页”（仍是 `agentPageContext`）：关掉后什么都不读，只有“问 AI”一行。
