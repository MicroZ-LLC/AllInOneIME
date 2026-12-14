---
section: Fixed
---

## en

- Ordinary typing goes straight to the app when no panel or suggestion is showing. The keyboard waits at most half
  a second for the input method to answer `⌃V` or a key a panel may take. If the input method stalls, those keys
  stay out of the app, so pressing `Return` on a suggestion can't accidentally send a message or run a shell command.
  Switching fields also drops pending panel keys.
- When the system catches an error inside the input method that could leave it stuck, the input method now quits with a
  crash report (macOS starts it again) instead of running on and freezing typing in every app. `@reportissue` lists
  the last crash among the problems of the last 24 hours: when, what kind, and the input method's own function names.

## zh-CN

- 没有显示面板或补全建议时，普通按键直接交给 App。按 `⌃V` 或面板可能用到的键时，最多等输入法半秒。
  输入法卡住时，这些键也不会传给 App，按 `回车` 选建议不会误发消息或在终端里误执行命令。
  切换输入框后，等待处理的面板按键也不会带到新的输入框。
- 输入法内部出现系统捕获的错误、可能让它卡住时，输入法现在会带着崩溃报告退出（macOS 会再启动它），不再继续运行而让所有 App 都打不了字。
  `@reportissue` 会把上一次崩溃列进最近 24 小时的问题：时间、种类和输入法自己的函数名。
