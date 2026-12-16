---
section: Fixed
---

## en

- `@reply` with text typed after it, and "Ask AI · with what's in front", read the conversation in Slack and the other
  Electron apps again where the app couldn't say at once whether the field you type in is a password field: the read
  itself checks the field, and nothing is read in a password field.
- Where the window in front can't be read for `@reply` (the app couldn't tell the field apart from a password field),
  `⏎` now says "Nothing readable in this window" and sends only what you typed, instead of skipping the window without a
  word.
- In Chrome and the other Chromium browsers, `@reply` no longer sends the web page when no chip in the panel named it
  (the window's read gave nothing, or wasn't allowed): it sends only what you typed then. The page goes only with the
  window's chip, shown before the `⏎` that sends it.
- With AllInOneIME Cloud, a request the AI's content filter refused now says "The AI declined this request" instead of
  an error that pointed at signing in.

## zh-CN

- 在 Slack 和其他 Electron App 里，App 一时说不清你打字的输入框是不是密码框时，`@reply` 后面打了字、以及「问 AI · 带上眼前
  的内容」，又能读到对话了：读的时候会检查这个输入框，密码框里什么都不读。
- `@reply` 读不了眼前的窗口时（App 分不清输入框是不是密码框），按 `⏎` 现在会提示「这个窗口里没有读得到的文字」，只发送你打的
  字，不再一声不响地跳过窗口。
- 在 Chrome 和其他 Chromium 浏览器里，面板里没有标签写明网页时（窗口没读到东西，或者不允许读），`@reply` 不再把网页发出去，
  只发送你打的字。网页只跟着窗口的标签发送，标签在发送它的那次 `⏎` 之前就显示出来。
- 用 AllInOneIME 云时，被 AI 内容过滤拒绝的请求现在提示「AI 拒绝了这个请求」，不再显示一个指向登录的错误。
