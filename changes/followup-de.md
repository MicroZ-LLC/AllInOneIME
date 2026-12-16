---
section: Fixed
---

## en

- If the input method stalls while you paste from clipboard history with the app's own paste key (`⌃V` again, or an
  image) and you switch apps with `⌘Tab` meanwhile, nothing is pasted into the app you switched to.
- `⌘V` pressed while the input method stalls is no longer lost: once it responds, it pastes into the conversation or
  command that takes it, or else into the app (with an autocomplete suggestion showing, for one).
- A key pressed while the input method stalls is no longer applied in another field of the same app that has the focus
  by the time it responds.
- Moving between fields no longer waits on macOS to turn the input method's key interception on or off, so typing
  can't freeze there.
- `@reportissue` right after the input method restarted from a crash lists that crash at once, not seconds later.
- An error an OpenAI-compatible server sends after the answer's last part, without a line break after it, is shown
  instead of disappearing.
- Quitting the input method (an update, logging out) while you type Chinese, and a sync of learned words or a redeploy
  right as Chinese input prepares its session, can no longer crash it.

## zh-CN

- 用剪贴板历史以 App 自己的粘贴键粘贴（再按一次 `⌃V`，或粘贴图片）时，如果输入法卡住、你又用 `⌘Tab` 切到了别的 App，不会再粘贴进切过去的 App。
- 输入法卡住时按下的 `⌘V` 不再丢失：输入法恢复后，它会粘贴进接收它的对话或命令，否则（比如显示着自动补全建议时）粘贴进 App。
- 输入法卡住时按下的键，不会再作用到它恢复时已获得焦点的同一 App 的另一个输入框。
- 在输入框之间切换时，不再等 macOS 开关输入法的按键拦截，打字不会因此卡住。
- 输入法因崩溃重启后立刻用 `@reportissue`，会马上列出那次崩溃，而不是几秒之后。
- OpenAI 兼容服务器在回答最后一段之后发来、末尾没有换行的错误会显示出来，不再消失。
- 打中文时退出输入法（更新、注销），以及中文输入准备会话的同时同步学到的词或重新部署，都不会再让输入法崩溃。
