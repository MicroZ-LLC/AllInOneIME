---
section: Fixed
---

## en

- A damaged or hand-edited `config.json` can no longer crash AllInOneIME or Settings. A file nested too deep is treated
  as unreadable and left as it is, and a `typeOutRate` out of range (for example `0`) is used as the nearest speed
  Settings allows; Troubleshoot still reports the value in the file.
- Settings can change a `config.json` saved with a byte-order mark (Windows Notepad adds one), saved as UTF-16 or
  UTF-32, or with a comma after its last setting. The rest of the file (order, layout, other values, exact numbers)
  stays as it was; a UTF-16 or UTF-32 file is written back as UTF-8. Before, such a save failed, or wrote the whole
  file again and could change a large number in it.
- A setting written twice in `config.json` is now changed or restored completely. Before, Restore Default could leave
  the second copy, so nothing seemed to change.
- When a setting can't be changed in place, the change isn't saved and `config.json` is left as it is. It is never
  written again whole.
- These no longer crash AllInOneIME: words to hide made only of invisible characters, such as a zero-width joiner
  (they are ignored); a script extension with a very large `timeout` or `statusRefresh`, such as `1e999` (the longest
  a script can set is one year); an app or field that reports a wrong selection or a very long scroll.
- When `@question` uses Claude Code and its settings file (`settings.json`) can't be read or isn't valid JSON, or the
  gateway it sets can't be passed on to the session, the question stops and says why. It no longer starts the session
  without those settings or goes to your AI provider, so it never goes around the gateway set there. Once the file is
  fixed, the next question uses the session again.

## zh-CN

- 损坏或手动改过的 `config.json` 不会再让 AllInOneIME 或设置崩溃。嵌套太深的文件被当作读不了，保持原样；超出范围的
  `typeOutRate`（例如 `0`）按设置允许的最近速度使用；「排查问题」仍会报告文件里的值。
- 带字节顺序标记（BOM，Windows 记事本会加）、以 UTF-16 或 UTF-32 保存、或者最后一项设置后面多一个逗号的 `config.json`，设置
  现在都能修改。文件其余部分（顺序、排版、其他值、精确的数字）保持原样；UTF-16 或 UTF-32 的文件改写为 UTF-8。以前这种保存会
  失败，或者整个重写文件，里面的大数字可能被改。
- `config.json` 里写了两次的设置，现在会被完整地修改或恢复。以前「恢复默认」可能留下第二份，看起来什么都没变。
- 设置没法在原处修改时，这次修改不保存，`config.json` 保持原样，不会再整个重写。
- 以下情况不会再让 AllInOneIME 崩溃：只由不可见字符（例如零宽连接符）组成的要隐藏的词（这些词被忽略）；`timeout` 或
  `statusRefresh` 非常大（例如 `1e999`）的脚本扩展（脚本能设的最长时间是一年）；报告了错误选区或超长滚动的 App 或输入框。
- `@question` 使用 Claude Code、但它的设置文件（`settings.json`）读不了或不是有效的 JSON，或者没法把其中设置的网关交给会话时，
  问题会停下并说明原因。它不再撇开这些设置启动会话，也不再改发给你的 AI 服务，所以不会绕过那里设置的网关。文件修好后，下一个
  问题会重新使用会话。
