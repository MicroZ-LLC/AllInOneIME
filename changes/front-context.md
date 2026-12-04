---
section: Added
---

## en

- Ask about what is in front of you without copy and paste: a request after @ that points at it ("@ how do I answer
  this", "@ 总结这个", `@translate this`, "@ what does the above mean") reads the text of the window you are typing in,
  through Accessibility, never the screen: a chat app's conversation, the visible part of the page in Chrome or Safari,
  the files selected in Finder (a plain-text file's first characters too), any other app's visible window text. The
  panel shows what was read before anything is sent ("Slack: conversation, 12 messages", "Page: …", "Finder: 2 files",
  "Notes: window text, 8 lines"), "Reading…" meanwhile; the action key waits for it as for a screenshot. Only the pointer
  ("@translate 这个") works on that text; with more ("@ 这个怎么回，委婉一点") it is context. Selected text or a ⌃V
  screenshot still comes first. ⌫ with nothing typed after the command takes it off for that draft. Only AI commands
  (one @'s Ask AI, `@question`, `@reply`, `@translate`, `@improve`, your prompt commands), never `@agent`, `@note`,
  `@reminder` or scripts; never during secure input, in an app with No AI, from a password field or from AllInOneIME's
  own windows; Hide sensitive information covers it. Where a window shows nothing (WeChat 4) it says so once: paste a
  screenshot with ⌃V. The switch is Settings → Privacy → "@ reads the window in front and the Chrome page" (the
  `agentPageContext` key, as before).

## zh-CN

- 不用复制粘贴就能问眼前的内容：@ 后面的话指着眼前的东西（“@ 这个怎么回”、“@ 总结这个”、`@translate this`、“@ 上面是什么意思”）时，
  通过辅助功能读取正在打字的窗口里的文字，从不截屏：聊天 App 的对话、Chrome 或 Safari 网页里看得到的部分、访达里选中的文件（纯文本文件也读开头
  一段）、其他 App 窗口里看得到的文字。发送之前面板先显示读到了什么（“Slack：对话，12 条消息”、“网页：…”、“访达：2 个文件”、“备忘录：窗口文字，
  8 行”），读取时显示“读取中…”；执行键像等截图识别一样等它读完。只有指代词（“@translate 这个”）时处理的就是这段文字；还写了别的
  （“@ 这个怎么回，委婉一点”）时它是上下文。选中的文字和 ⌃V 的截图仍然优先。命令后面什么都没写时按 ⌫ 拿掉它，这条草稿里不再读。只用于 AI
  命令（一个 @ 的问 AI、`@question`、`@reply`、`@translate`、`@improve`、你的提示词命令），不用于 `@agent`、`@note`、`@reminder` 和
  脚本；系统安全输入、不用 AI 的 App、密码框和 AllInOneIME 自己的窗口都不读；“发送前隐藏敏感信息”同样适用。窗口里什么都读不到时（微信 4）提示一次：
  用 ⌃V 贴截图。开关在设置 → 隐私 →“@ 读眼前的窗口和 Chrome 的网页”（仍是 `agentPageContext`）。
