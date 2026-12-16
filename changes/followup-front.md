---
section: Fixed
---

## en

- `@reply` with nothing typed after it reads the window in front once you pause, so one `⏎` sends the replies with it
  (it took two). A message pasted with `⌃V` meanwhile still goes instead of the window.
- `@reply` follows up your own message when the latest message in the window in front is yours (it begins with a name
  in Settings → More Settings → Privacy → "Your name", `yourName`, or it is on your side in WeChat, Messages, WhatsApp
  or Telegram), instead of answering the message before it again; the panel says "The last message is yours: this is a
  follow-up".
- In Chrome and the other Chromium browsers, `@` on selected text takes the selection: the page's accessibility tree is
  turned on for the read, as for the window in front, and the selection is read once the field is told no password
  field (nothing was read before). Editors that show themselves as a group (content-editable boxes) are read as fields
  there too.
- Settings → More Settings → Privacy → "Your name" is saved when you press `⏎` or leave the field, not on every key.
- The window in front is checked again after its text is read: where the focus moved to a password field or secure
  input started meanwhile, nothing of it goes. Where reading it for "Ask AI · with what's in front" was refused, `@reply`
  in the same draft doesn't take Chrome's page instead.

## zh-CN

- `@reply` 后面什么都不打时，停一下就读眼前的窗口，按一次 `⏎` 就连同它一起发送（以前要按两次）。这期间用 `⌃V` 粘贴的消息仍然替代窗口。
- 眼前窗口里最后一条消息是你发的（开头是设置 →「更多设置」→「隐私」→「你的名字」（`yourName`）里的名字，或在微信、信息、WhatsApp、Telegram 里在你这一侧）时，
  `@reply` 写的是对你这条消息的跟进，不再重新回复它前面那条；候选框提示「最后一条是你发的：写的是跟进」。
- 在 Chrome 和其他 Chromium 浏览器里，在选中的文字上按 `@` 能带上选中的文字了：和读眼前的窗口一样，读的时候打开网页的辅助功能树，
  确认输入框不是密码框之后才读（以前什么都读不到）。以分组形式出现的编辑框（content-editable）在那里也当作输入框来读。
- 设置 →「更多设置」→「隐私」→「你的名字」在按 `⏎` 或离开输入框时保存，不再每按一个键就保存。
- 读完眼前窗口的文字后会再检查一次：这期间焦点移到了密码框或开启了安全输入，就什么都不发。为「问 AI · 带上眼前的内容」读窗口被拒绝后，
  同一个草稿里的 `@reply` 也不会改带 Chrome 的网页。
