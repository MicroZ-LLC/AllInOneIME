---
section: Fixed
---

## en

- Changing a setting (in Settings, with the Assistant, through iCloud sync or after an update) keeps the rest of
  `config.json` as it was: entries AllInOneIME doesn't know, such as ones a newer version wrote, stay.
- Very large whole numbers (beyond 9,007,199,254,740,992) and long decimals in `config.json` are kept exactly as written
  when another setting changes. Before, they could be rounded.
- Turning AI back on for an app, or turning off the last setting an app had, no longer removes the app's whole entry
  from `config.json`: what a newer version wrote there stays. Removing the app in Settings still removes all of it.
- Editing, removing or syncing custom commands, and adding an extension source, change only those items: what a newer
  version wrote into each command and source stays.
- A Settings window left open no longer brings back an app's entry that was removed meanwhile (for example by the
  Assistant) when you then change something for that app.

## zh-CN

- 改一项设置（在设置里、用设置助手、经 iCloud 同步或更新以后）时，`config.json` 的其余部分保持原样：AllInOneIME 不认识的条目
  （例如更新版本写进去的）都保留。
- `config.json` 里很大的整数（超过 9,007,199,254,740,992）和很长的小数，在改别的设置时按原样保留。以前可能被四舍五入。
- 为某个 App 重新打开 AI，或关掉某个 App 的最后一项设置时，不再把这个 App 的整个条目从 `config.json` 里删掉：更新版本写在里面
  的内容会保留。在设置里移除这个 App 仍会把它整个删掉。
- 编辑、移除或同步自定义命令，以及添加扩展来源时，只改这些项：更新版本写进每条命令和每个来源的内容都会保留。
- 一直开着的设置窗口，不会再在你接着修改某个 App 时，把这期间已被删除的这个 App 的条目（例如被设置助手删除的）又写回来。
