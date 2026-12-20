---
section: Added
---

## en

- The magic key can also be a key combination: in Settings → Common → Magic key, **Change** → Key combination, press
  one modifier (⌘ ⌥ ⌃ ⇧) and one key, or click ⌥ Space (recommended). Pressed anywhere, even right after a word, it
  opens the commands, and every key is the input method's until the panel closes. Combinations macOS or another app
  takes first (⌘Space for Spotlight or Raycast, ⌃Space for input sources …) are named; **Use it anyway** turns that
  macOS shortcut off, as System Settings would, and back on when you choose another one, remove it or uninstall.
  `magicChord` in `config.json`. ⌥ with a letter, digit or symbol is refused, as ⌘ with one is, because it types
  characters (⌥E is an accent); ⌥ Space and ⌥ with an F-key work.
- With a key combination set, the character can be **None**: only the combination opens the commands (`commandTriggerOn`
  in `config.json`). Removing the key combination turns the character back on.

## zh-CN

- 魔法键也可以是组合键：在「设置 → 常用 → 魔法键」点「**更换**」→「组合键」，按一个修饰键（⌘ ⌥ ⌃ ⇧）加一个键，或点
  「⌥ 空格（推荐）」。在哪里按（紧跟在字后面也行）都能打开命令，命令面板关上之前每个键都归输入法。被 macOS 或别的 App 先拿走的组合
  （聚焦或 Raycast 的 ⌘空格、切换输入法的 ⌃空格……）会说明是谁占用；「**仍然使用**」会像系统设置那样关掉那个 macOS 快捷键，换成别的组合、去掉组合键或卸载时
  再打开。`config.json` 里是 `magicChord`。⌥ 加字母、数字或符号会被拒绝（和 ⌘ 加它们一样），因为会打出字符（⌥E 是重音符号）；⌥ 空格和 ⌥ 加 F 键可以用。
- 设了组合键以后，字符可以选「**无**」：只有组合键能打开命令（`config.json` 里是 `commandTriggerOn`）。去掉组合键，字符就重新打开。
