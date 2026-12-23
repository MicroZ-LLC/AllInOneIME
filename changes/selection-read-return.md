---
section: Fixed
guide: none
---

## en

- With text selected in Chrome, `⏎` right after the magic key no longer picks a command without the selection, however
  often it is pressed. The panel says "Reading the selection…" while it waits, and then does the highlighted row on the
  selected text. Typing on takes that `⏎` back.
- With text selected in Chrome, a request typed at once after the magic key, spaces included (`make it shorter`), is about
  the selected text, and so is a command (`@improve`, `⏎`). Before, a space typed within about two seconds sent it without
  the selected text. If you leave while the text is still being read, your draft never replaces what you selected.

## zh-CN

- 在 Chrome 中选中文字后按魔法键，马上按 `⏎`（按几次都一样）不会再在没有选中文字的情况下执行命令。等待时面板会显示“正在读取选中的文字…”，读到后再对选中的文字执行高亮的那一行。继续打字则会取消这次 `⏎`。
- 在 Chrome 中选中文字后按魔法键，马上打出整句要求（包括空格，如 `make it shorter`），或马上打 `@improve` 再按 `⏎`，都会带上选中的文字。以前在两秒内打了空格，选中的文字就不会带上。还在读取时离开，草稿也不会替换选中的文字。
