---
section: Changed
---

## en

- `@improve` and `@translate` are preset AI commands, like your own prompt commands: a name and a prompt, all in one list
  in Settings → AI → AI Commands, the presets first (marked Preset), your prompt commands after them (no longer under
  Commands). Edit a command's name, description and prompt there; an edited preset has Restore Default, and a deleted one
  can be added back from the same list. `presetCommands` in `config.json` keeps only what differs from the defaults.
- Every AI command runs in the conversation of `@question`, with its keys: ⏎ gives versions `1`…`n` as before, as fast,
  then `0` the original (there from the start, and if the request fails); type what to change and ⏎ for the next round,
  with no round limit; a digit or ⇧⏎ inserts, Esc closes and leaves nothing, ⌘⏎ continues it in Claude or another AI.
  With nothing typed on the line, ⏎ inserts as ⇧⏎ does, so a chat app never gets that ⏎ and sends the message.
  `@improve` gives three versions: natural, more formal, shorter. `@translate` into two or more languages gives a row in
  each, labelled with the language; into one, three versions. On a selection, the version picked in any round replaces
  it, several lines too.
- Rewrite styles are gone as a setting: they're in `@improve`'s prompt now. On upgrade, styles other than the default
  become `@improve`'s prompt (one numbered line per style), and `rewriteStyles` leaves `config.json`. Per-app rewrite
  styles are dropped: an app's own styles are no longer used (they stay in `config.json`, unused, and still sync through
  iCloud for Macs on an older version), and Translate as You Type and `@reply` take the tone of the app's kind only.
  The input menu's Rewrite Styles is gone. The jargon list goes with a request only while `@improve`'s prompt asks for
  jargon.

## zh-CN

- `@improve` 和 `@translate` 成了预设的 AI 命令，和你自己的提示词命令一样：一个名字加一段提示词，都在 设置 →「AI」→「AI 命令」的同一个列表里，
  预设的在前（标着「预设」），你的提示词命令在后（不再在「命令库」里）。在那里改命令的名字、说明和提示词；改过的预设可以「恢复默认」，
  删掉的预设能在同一个列表里加回来。`config.json` 里的 `presetCommands` 只存和默认不同的部分。
- 每个 AI 命令都在 `@question` 的对话里运行，按键也一样：⏎ 照旧给出版本 `1`…`n`，一样快，然后是 `0` 原文（从一开始就在，请求失败也在）；
  接着打想怎么改再按 ⏎ 就是下一轮，轮数不限；按数字或 ⇧⏎ 上屏，Esc 关掉、什么都不放进去，⌘⏎ 到 Claude 或别的 AI 接着聊。
  那一行什么都没打时，⏎ 和 ⇧⏎ 一样上屏，聊天 App 不会收到这个 ⏎、把消息发出去。
  `@improve` 给三种说法：自然、更正式、更简短。`@translate` 翻译成两种以上语言时每种一行，标着语言名；只有一种时给三种说法。
  对选中的文字用时，哪一轮选好的版本都替换选中的文字，多行也一样。
- 「改写风格」不再是一项设置：它们写进了 `@improve` 的提示词。升级时，不是默认的改写风格会变成 `@improve` 的提示词（每种风格一行编号），
  `config.json` 里的 `rewriteStyles` 去掉。按 App 设的改写风格不再保留作用：App 自己的风格不再使用（留在 `config.json` 里，不用，
  照旧通过 iCloud 同步给还在用旧版本的 Mac），边打边译和 `@reply` 的语气只看 App 的类别。输入法菜单里的「改写风格」去掉了。
  黑话库只在 `@improve` 的提示词要黑话时随请求发出。
