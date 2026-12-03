---
section: Changed
---

## en

- In terminals and code editors a plugin's suggestion rows put in what its `insert.terminal` says (`"{arg}"`,
  `["{arg} {title}", "{arg}"]`), as `default` and `chat` do in their apps, while Insert is the source's own; a plugin
  without `terminal` still puts in `{match}` there, `null` still shows no rows, and a template that replaces the token
  is skipped in terminals, which don't tell their text (code editors that do tell it replace the token).

## zh-CN

- 在终端和代码编辑器里，插件的建议行插入它 `insert.terminal` 写的内容（`"{arg}"`、`["{arg} {title}", "{arg}"]`），和 `default`、
  `chat` 在各自的 App 里一样（「插入」是来源自己的时）；没写 `terminal` 的插件在那里照旧插入 `{match}`，`null` 照旧不显示建议行，
  会替换掉已打内容的模板在终端里跳过（终端不告知文本）；会告知文本的代码编辑器里则替换。
