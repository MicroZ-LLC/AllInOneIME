---
section: Added
---

## en

- The magic key can also be a key combination: in Settings → Common → Magic key, **Change** → Key combination, press
  one modifier (⌘ ⌥ ⌃ ⇧) and one key, or click **Recommended** (⌥␣). Pressed anywhere, even right after a word, it
  opens the commands, and every key is the input method's until the panel closes. Combinations macOS or another app
  takes first (⌘␣ for Spotlight or Raycast, ⌃␣ for input sources …) are named; **Use anyway** turns a macOS shortcut off after you confirm, as System Settings would, and back on when you choose another one, remove it or uninstall. It is offered for an app's combination too: in text fields it opens AllInOneIME, elsewhere the other app while it is running (this needs Accessibility).
  `magicChord` in `config.json`. ⌥ with a letter, digit or symbol is refused, as ⌘ with one is, because it types
  characters (⌥E is an accent); ⌥␣ and ⌥ with an F-key work. ⌃ with a letter is refused too: it edits text in text fields or is a control key in terminals. Space is drawn as ␣, a wide key.
- With a key combination set, the character can be **None**: only the combination opens the commands (`commandTriggerOn`
  in `config.json`). Removing the key combination turns the character back on.

## zh-CN

- 魔法键也可以是组合键：在「设置 → 常用 → 魔法键」点「**更换**」→「组合键」，按一个修饰键（⌘ ⌥ ⌃ ⇧）加一个键，或点
  「**推荐**」（⌥␣）。在哪里按（紧跟在字后面也行）都能打开命令，命令面板关上之前每个键都归输入法。被 macOS 或别的 App 先拿走的组合
  （聚焦或 Raycast 的 ⌘␣、切换输入法的 ⌃␣……）会说明是谁占用；「**仍然使用**」经你确认后像系统设置那样关掉那个 macOS 快捷键，换成别的组合、去掉组合键或卸载时
  再打开。App 占用的组合也可以「仍然使用」：在文本框里它打开 AllInOneIME，在别处，那个 App 正在运行时仍打开它（需要「辅助功能」权限）。`config.json` 里是 `magicChord`。⌥ 加字母、数字或符号会被拒绝（和 ⌘ 加它们一样），因为会打出字符（⌥E 是重音符号）；⌥␣ 和 ⌥ 加 F 键可以用。⌃ 加字母也会被拒绝：它在文本框里编辑文字，在终端里是控制键。空格画成 ␣，是一个宽键。
- 设了组合键以后，字符可以选「**无**」：只有组合键能打开命令（`config.json` 里是 `commandTriggerOn`）。去掉组合键，字符就重新打开。
