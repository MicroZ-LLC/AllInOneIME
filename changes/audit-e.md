---
section: Fixed
---

## en

- If the input method stalls for half a second while handling a key, the app won't receive that key. You can keep
  typing and shortcuts like `⌘Tab` still work. Until the input method responds, it intercepts `⌃V`. With a panel,
  suggestion or command draft active, it also intercepts `⌘V` and `↓` `↑` `→` `Esc` `Return` and `Tab` pressed on
  their own. This keeps `Return` on a suggestion from sending a message or running a shell command, and keeps `⌘V` in
  an unfinished command from pasting into the app. Switching fields drops pending panel keys.
- When the system catches an error inside the input method that could leave it stuck, the input method now quits with a
  crash report (macOS starts it again) instead of running on and freezing typing in every app. `@reportissue` lists
  the last crash among the problems of the last 24 hours, even if macOS writes the report shortly after relaunch.
  It includes the time, the kind of crash and the input method's own function names.

## zh-CN

- 如果按键后等了半秒输入法还没响应，这次按键就不会传给 App。之后可以继续打字，`⌘Tab` 等快捷键也照常可用。
  恢复前，输入法只拦住 `⌃V`，以及有面板、补全建议或命令草稿时的 `⌘V` 和单独按下的面板键（`↓` `↑` `→` `Esc` `回车` `Tab`）。
  按 `回车` 选建议不会误发消息或在终端里误执行命令，未执行的命令里按 `⌘V` 也不会误贴进 App。切换输入框后，等待处理的面板按键也不会带到新的输入框。
- 输入法内部出现系统捕获的错误、可能让它卡住时，输入法现在会带着崩溃报告退出（macOS 会再启动它），不再继续运行而让所有 App 都打不了字。
  即使 macOS 在输入法重启后几秒内才写好崩溃报告，`@reportissue` 也会把上一次崩溃的时间、种类和输入法自己的函数名列进最近 24 小时的问题。
