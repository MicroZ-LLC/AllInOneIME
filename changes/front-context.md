---
section: Added
---

## en

- Ask about what is in front of you without copy and paste. Type a request after @ (or after `@question`) and the list
  offers two rows next to each other: "Ask AI" sends only what you typed, "Ask AI · with what's in front" sends it with
  the text of the window you are typing in, read on this Mac through Accessibility, never the screen: a chat app's
  conversation (only the pane you type in), the visible part of the page in Chrome, Edge, Arc, Brave, the other Chromium
  browsers and Safari (with the caret in a message or reply box, only that box's thread or pane), the files selected in
  Finder (a plain-text file's first characters too, which the row says), any other app's visible window text. The row's
  comment says what would go ("Slack: conversation, 12 messages", "Page: …", "Page: … · this thread", "Finder: 2 files",
  "Notes: window text, 8 lines"), "Reading…" until it has been read and again once that read is 10 seconds old
  (picked then, the window is read again first). To say that, the window is read once you pause
  typing, whatever you typed, then not again for 10 seconds while you edit that request in the same app; nothing of it
  leaves your Mac unless you pick that row. Continuing such a conversation elsewhere with ⌘⏎ (copying it, claude.ai,
  ChatGPT, Gemini, a coding agent in Terminal) sends the window's text as that request had it (never read again),
  named as there ("Context (Slack: conversation)"), then your question as the panel shows it and the answers; the input
  method's own session, whose history holds it, isn't offered then.
- Your words only choose which of the two rows comes first: a request that points at what is in front ("@ 总结这个",
  "@ 总结下这个", "@ 这个怎么回", "@ what does this page say", "@ summarize the message above") puts "with what's in
  front" first and highlighted, "Ask AI" right after it; any other keeps the list's order (free text has "Ask AI"
  first, then Translate and Improve; your commands, a sum, an address, an app or a reminder keep their first row, "Ask
  AI" after them), "with what's in front" right after "Ask AI". What the read finds never moves a row, and a key acts on the
  rows as the panel shows them. One key sends either row: ⏎, Tab, the action key, ⌥ and the row's number, or a click;
  picked while "Reading…" shows, it waits for the read and sends then (edit the text, move with ↑↓, end the draft or
  switch to another app while it waits, and nothing is sent).
- Where nothing can be read (WeChat 4 shows Accessibility nothing, a window with no text, a read that takes too long)
  the row stays in its place, dimmed, saying "Can't read this app" (VoiceOver says it is dimmed): it sends nothing, the
  draft stays, and the window isn't read again in that draft; where your request points at the window, or you press a
  key on that row, the panel says "Can't read this app: take a screenshot and press ⌃V to paste it". "Ask AI" still
  sends what you typed.
- There is no second row, and nothing is read, with text selected or a screenshot or text pasted with ⌃V (that is what
  goes, as before); while what you typed is a single word of Latin letters, digits and punctuation (a mention such as
  `@john`, a command's name, `@3*7`; a space, or Chinese, Japanese or Korean text, makes it a request); during secure
  input, in a password field (or one the Mac can't tell apart), a terminal, a password manager or an app with No AI; in
  an `@question` conversation once an answer is in (the next question goes on from what its first round sent, the window
  not read again). Leaving the field, or the Mac locking or going to sleep, drops a read that hasn't started or finished.
- `@reply` always takes the window as the message you're answering, whatever you type after it: what you type says how
  to reply (`@reply 婉拒`, `@reply say I'll be there tomorrow`); text selected, or a message or screenshot pasted with
  ⌃V, goes instead. `@translate`, `@improve` and your prompt commands take it when the request points at it
  ("@translate 这个", "@translate 上面的，翻成日语"). None of them has a second row: the window is named in the panel
  before anything is sent ("Reading…" meanwhile); the action key that brings it (it makes the request point, or
  `@reply` has nothing typed), or comes while "Reading…" shows, sends nothing, and ⏎ again sends it.
- Settings → More Settings → Privacy → "@ reads the window in front and the Chrome page" (`agentPageContext`, on by
  default) turns it all off, the second row too; `@agent` and `@reply` then don't take the Chrome page either.

## zh-CN

- 不用复制粘贴就能问眼前的内容。在 @（或 `@question`）后面写请求时，列表并排给出两行：「问 AI」只发送你打的字，
  「问 AI · 带上眼前的内容」连同你正在打字的那个窗口里的文字一起发送，在这台 Mac 上用「辅助功能」读，从不截屏：聊天 App 的对话
  （只有你打字的那一栏）、Chrome、Edge、Arc、Brave 等 Chromium 浏览器和 Safari 里网页看得到的部分（光标在回复框、消息框里时只带这个框
  所在的那段对话或那一栏）、访达里选中的文件（纯文本文件连开头的内容，这一行会写明）、别的 App 窗口里看得到的文字。这一行的备注写明会带什么
  （「Slack：对话，12 条消息」「网页：…」「网页：… · 这段对话」「访达：2 个文件」「备忘录：窗口文字，8 行」），读好之前显示「读取中…」，
  读到的超过 10 秒也又显示「读取中…」（这时选它，先重新读一遍）。
  为了写明这一点，你停顿打字时窗口就读一下，不管你打的是什么，之后同一个 App 里改这条请求的 10 秒内不再读；不选这一行，
  读到的东西一点都不离开你的 Mac。这样的对话用 ⌘⏎ 换个地方接着聊（复制对话、claude.ai、ChatGPT、Gemini、终端里的编程 agent）时，
  发过去的是当时随请求发出的窗口文字（不会重读，标题和那时一样，如「Context (Slack: conversation)」），再是候选框里显示的问题和回答；输入法自己的会话记录里有它，这时不提供在那个会话里接着聊。
- 你的话只决定这两行哪一行排第一：指着眼前内容的请求（「@ 总结这个」「@ 总结下这个」「@ 这个怎么回」「@ what does this page say」
  「@ summarize the message above」）把「带上眼前的内容」排第一并选中，「问 AI」紧跟其后；别的请求列表顺序不变（一般的文字「问 AI」排第一，
  然后是翻译和改写；你的命令、算式、网址、App、提醒照旧排第一，「问 AI」在它们后面），「带上眼前的内容」紧跟在「问 AI」后面。
  读到什么都不会挪动哪一行，按键作用在候选框显示的那几行上。一个键就发送任一行：⏎、Tab、执行键、⌥ 加这一行的数字，或用鼠标点；
  在「读取中…」时选它，读完就发送（等待时改了字、用 ↑↓ 移开、结束草稿或换到别的 App，就不发送）。
- 读不到时（微信 4 对「辅助功能」什么都不显示、窗口里没有文字、读得太久），这一行留在原位，变灰，写着「读不到当前应用」（旁白会说它变灰了）：
  它什么都不发送，草稿留着，这次草稿不再读；请求指着窗口时，或在这一行上按了键，候选框提示「读不到当前应用：截图后按 ⌃V 粘贴」。
  「问 AI」照样发送你打的字。
- 有选中的文字、或用 ⌃V 贴了截图或文字时（和以前一样，带的就是它们）；打的只是一个由拉丁字母、数字和标点组成的词时（`@john` 这样的提及、
  命令名、`@3*7`；加个空格，或打中文、日文、韩文，就是一句请求）；系统安全输入时、密码框（或 Mac 分不清是不是密码框的输入框）、终端、
  密码管理器和设了「不用 AI」的 App 里，`@question` 对话里答案出来以后（下一个问题接着第一轮发过的内容问，不再读窗口）：没有第二行，什么都不读。离开这个输入框、Mac 锁屏或睡眠时，还没开始或还没读完的都作废。
- `@reply` 总是把眼前的窗口当成要回复的消息，后面打什么都一样：打的字只说怎么回（`@reply 婉拒`、`@reply say I'll be there
  tomorrow`）；有选中的文字、或用 ⌃V 贴了消息或截图时，带的是它们。`@translate`、`@improve` 和你的提示词命令在请求指着眼前的内容时
  带上窗口（「@translate 这个」「@translate 上面的，翻成日语」）。它们都没有第二行：发送之前候选框先写明带了窗口（读的时候显示「读取中…」）；
  按执行键才带上窗口时（这一下才让请求指着窗口，或 `@reply` 后面没打字）、或在「读取中…」时按执行键，这一下不发送，再按 ⏎ 才发送。
- 设置 →「更多设置」→「隐私」→「@ 读眼前的窗口和 Chrome 的网页」（`agentPageContext`，默认开）可以全部关掉，第二行也没有了；
  这时 `@agent` 和 `@reply` 也不带 Chrome 的网页。
