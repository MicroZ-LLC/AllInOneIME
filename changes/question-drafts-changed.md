---
section: Changed
---

## en

- One @: text that is no sum, web address, app, folder, file or reminder time (a question, a sentence, one in another
  language) has Ask AI first, the `@question` conversation, then Translate and Improve; a command's name, a sum, an
  address, an app and a reminder keep their first row, and with text selected the rows are as before.
- In an `@question` conversation, once an answer is in no row is highlighted: the next question's line is, so typing
  goes on with the conversation and never inserts anything. `⇧⏎` inserts the latest (version 1, or the latest answer),
  marked by a faint `⇧⏎` on its row; a digit or a click inserts that one; `↓` or `↑` moves onto the rows (`↓` past the
  last one back to the line), and `Esc`, `⌫` or typing goes back to the line. The footer says "⏎ send · ⇧⏎ insert · 1–n pick · Esc close".
- An `@question` conversation looks like a chat: "You" and "AI" before what each said, each round's name, a light header
  with who answers and the round ("Claude · Round 2"), and the next question's line at the bottom ("Continue…"). The
  panel is as tall as the current round; the earlier rounds, never folded, sit above it: scroll or swipe up, or press `↑`
  from version 1, to reach them, a fade with "↑ Round 1" and a thin scroll bar saying they're there. Their versions show
  on one line each, dimmed, without numbers.
- An `@question` conversation has no round limit any more, with every AI: `⌘⏎` at any round offers where to continue it,
  and nothing is offered by itself after 5 rounds. The `questionRounds` setting is gone (a config file that still has it
  loads as before, the key ignored). A conversation too long for the model's context sends its first round and the
  latest rounds that fit, and says "earlier rounds shortened".

## zh-CN

- 一个 @：不是算式、网址、App、文件夹、文件或提醒时间的文字（提问、一句话、另一种语言的一句话）第一行是「问 AI」，也就是 `@question` 对话，
  然后是翻译和改写；命令名、算式、网址、App 和提醒照旧排第一，选中文字时的几行也和以前一样。
- `@question` 对话里答案出完后不高亮任何一行，选中的是下一个问题那一行：打的字接着对话，打字从不上屏。`⇧⏎` 上屏最新的（版本 1，或最新的答案），
  那一行右边淡淡地标着 `⇧⏎`；按数字或点一下上屏那一个；`↓` 或 `↑` 进到这几行（在最后一行再按 `↓` 回到下一个问题那一行），`Esc`、`⌫` 或打字回到下一个问题那一行。底部写着「⏎ 发送 · ⇧⏎ 上屏 · 1–n 选 · Esc 关闭」。
- `@question` 对话看起来就是聊天：说话的前面标着「你」和「AI」，每一轮开头写着第几轮，顶上一行淡淡的标题写着谁在回答和第几轮（「Claude · 第 2 轮」），
  下一个问题那一行在最下面（「继续说…」）。候选框的高度只按当前这一轮来定；前几轮从不折叠，留在它上面：往上滚动或滑动，或在版本 1 上按 `↑` 就能看到，
  顶部的渐隐、「↑ 第 1 轮」和细细的滚动条表示上面还有。前几轮的版本每个只占一行、颜色淡一些、不带编号。
- `@question` 对话不再限制轮数，用哪个 AI 都一样：随时按 `⌘⏎` 列出可以接着聊的地方，聊满 5 轮后也不再自动列出。`questionRounds` 设置去掉了（还有这一项的配置文件照常读取，
  这一项不再起作用）。对话长到放不进模型的上下文时，发出去的是第一轮和放得下的最近几轮，并写着「前面几轮已缩短」。
