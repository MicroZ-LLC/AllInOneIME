---
section: Fixed
---

## en

- `@agent` and `@reply` in Google Chrome no longer take the page around a reply box: with the caret in a message or
  reply box (a multi-line one), they take only the thread that box belongs to, its latest part, or, with too little
  above the box to be a thread (a new chat, a short email, a compose form), the box's own pane, leaving out what the
  page marks as another pane beside it (navigation, banner, sidebar, footer, the inbox beside an open email, lists of
  links such as other chats or folders). A reply box in a dialog takes the dialog, a box in a frame at most its frame;
  where that shows nothing, nothing is read, never the rest of the page. A one-line box, or a page with no structure to
  tell by and under 200 characters before the box, takes the visible page as before.

## zh-CN

- Google Chrome 里的 `@agent` 和 `@reply` 不再带上回复框周围的网页：光标在回复框、消息框（多行的框）里时，只带这个框所在的那段
  对话（最新的部分）；框上面的内容太少、算不上对话时（新开的聊天、很短的邮件、写信的表单），只带这个框所在的那一栏；网页标明是旁边
  另一栏的不带（导航、页眉、侧栏、页脚、打开的邮件旁边的收件箱、别的聊天或文件夹的链接列表）。框在对话框里时带整个对话框，框在内嵌框架里时
  最多带这个框架；这些地方什么都看不到时什么都不带，不会改带整个网页。单行的框，以及没有可以分辨的结构、框前面又不到 200 个字的网页，
  和以前一样带看得到的网页。
