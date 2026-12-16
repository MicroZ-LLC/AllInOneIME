---
section: Fixed
---

## en

- Clipboard history keeps recording while an app that owns the clipboard is frozen and doesn't hand over what was
  copied: a copy made in another app meanwhile is recorded at once, and a paste of ours puts your clipboard back after
  it, instead of both waiting up to a minute for macOS to give up on the frozen app.
- In ⌃V's panel with a long history, a key pressed after ⏎ while the filter's rows are still being found (⏎ again, ⌫, an
  arrow) no longer holds typing up for up to half a second: it goes on at once (that ⏎ puts nothing in, as when its rows
  took too long before), and the rows show as soon as they're found.
- An AI agent's session started just after you change Claude Code's `settings.json` gets the new provider settings:
  two starts at the same moment could leave the ones from before the change for every start after.

## zh-CN

- 占着剪贴板的 App 卡死、交不出复制的内容时，剪贴板历史照样记录：这期间在别的 App 里复制的内容马上记下，输入法粘贴后也照样把剪贴板还原，
  不再都等最多一分钟，直到 macOS 放弃那个卡死的 App。
- 历史很长时，在 ⌃V 面板里按 ⏎ 后、筛选结果还在查找时再按的键（再按 ⏎、⌫、方向键）不再让打字停最多半秒：这个键马上生效
  （那次 ⏎ 不放入内容，和以前结果找得太慢时一样），结果一找到就显示。
- 刚改完 Claude Code 的 `settings.json` 时启动的 AI 智能体会话用的是新的服务商设置：以前两次启动恰好同时发生时，
  可能留下改之前的设置，之后每次启动都用它。
