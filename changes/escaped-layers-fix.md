---
section: Fixed
---

## en

- A word in Settings → Privacy → Words to hide written with a full-width `＆`, `＜` or `＞` (`AT＆T`) is hidden in
  `@reply`'s message, a screenshot's text and a page too, not only in what you type.
- A phrase to hide that a screenshot breaks over two lines (`AT&T Research`) is put back in the answer as the screenshot
  shows it, without `&amp;`.
- An answer kept from a question about a screenshot, or from `@reply` to a message, is no longer reused for the same text
  typed as it is (which put back `AT&T` where you typed `AT&amp;T`), nor the other way round.
- When a CLI session is told the earlier rounds of an `@question` conversation, a screenshot's text and the same text
  typed in another round each come back in the answer as they were.

## zh-CN

- 设置 → 隐私 →「要隐藏的词」里用全角 `＆`、`＜` 或 `＞` 写的词（`AT＆T`），在 `@reply` 的消息、截图的文字和网页里也会隐藏，
  不再只在你输入的文字里隐藏。
- 截图里分在两行的要隐藏的短语（`AT&T Research`），在回答里按截图上的样子还原，不再带 `&amp;`。
- 针对截图的提问或对消息的 `@reply` 留下的回答，不再被原样输入的同一段文字复用（那样会把你输入的 `AT&amp;T` 还原成
  `AT&T`），反过来也一样。
- 把 `@question` 对话前几轮告诉 CLI 会话时，截图里的文字和另一轮原样输入的同一段文字，在回答里各自按原样还原。
