---
section: Fixed
---

## en

- In Google Chrome and the other Chromium browsers (Edge, Brave, Arc, Vivaldi, Opera), a request typed after one @ in
  a page's field (`@ what does this post say`) now lists "Ask AI · with what's in front", first where the request
  points at the page, as in Slack and other apps. The page is read once you pause or pick that row: the browser's
  accessibility tree is turned on for the read and back off after it, and nothing is read where the field you type in
  is a password field. Without Accessibility permission, "Ask AI" stays first and `⏎` sends only what you typed.

## zh-CN

- 在 Google Chrome 和其他 Chromium 浏览器（Edge、Brave、Arc、Vivaldi、Opera）的网页输入框里，一个 @ 后面打的请求
  （`@ 这个帖子说了什么`）现在会列出「问 AI · 带上眼前的内容」，请求指着网页时排在第一，和在 Slack 等 App 里一样。
  停下来或选中这一行时才读网页：只在读的时候打开浏览器的辅助功能树，读完关回去；你打字的输入框是密码框时什么都不读。
  没给「辅助功能」权限时，「问 AI」仍排在第一，按 `⏎` 只发送你打的字。
