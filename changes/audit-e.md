---
section: Fixed
---

## en

- Typing in any app no longer waits for the input method while none of its panels or suggestions is up. Before, every
  key in every app passed through the input method's own work first (to keep a panel's keys, ↓ ↑ Esc ⏎ Tab and ⌃V, from
  the app), so when that work got stuck, typing froze everywhere. Now only ⌃V and a key a panel may take wait for it, at
  most half a second; if the input method doesn't answer by then, the key goes on to the app.
- When the system catches an error inside the input method that could leave it stuck, the input method now quits with a
  crash report (macOS starts it again) instead of running on and freezing typing in every app. `@reportissue` lists
  the last crash among the problems of the last 24 hours: when, what kind, and the input method's own function names.

## zh-CN

- 输入法没有显示候选框或补全建议时，在任何 App 里打字都不再等输入法。以前每个 App 的每个按键都要先经过输入法自己的处理
  （为了让候选框要的键 ↓ ↑ Esc ⏎ Tab 和 ⌃V 不传给 App），这部分处理一卡住，所有 App 里都打不了字。现在只有 ⌃V 和候选框可能要的键才等它，
  最多半秒；输入法到时没有回应，这个键就照常交给 App。
- 输入法内部出现系统捕获的错误、可能让它卡住时，输入法现在会带着崩溃报告退出（macOS 会再启动它），不再继续运行而让所有 App 都打不了字。
  `@reportissue` 会把上一次崩溃列进最近 24 小时的问题：时间、种类和输入法自己的函数名。
