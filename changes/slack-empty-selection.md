---
section: Fixed
---

## en

- The `@` list works in Slack's empty message field again. Slack tells an empty field as one line break, all of it
  selected, and `@` took that for selected text: `@3*7` listed what to do with "the selection" instead of `= 21`, and
  Esc after `@tr` put nothing in the field. A selection of nothing but spaces, tabs and line breaks is now no selection,
  in every app; one with anything else in it is worked on as before.

## zh-CN

- Slack 空的消息输入框里，`@` 列表又能正常用了。Slack 把空输入框报告成一个全部选中的换行，`@` 把它当成了选中的文字：`@3*7` 列出的是对「选中文字」做什么，而不是 `= 21`；`@tr` 后按 Esc，输入框里什么都没放进去。现在只有空格、制表符和换行的选中，在所有 App 里都当作没有选中；选中里有别的文字的，照旧对它操作。
