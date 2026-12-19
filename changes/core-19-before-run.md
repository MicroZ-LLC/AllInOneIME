---
section: Fixed
---

## en

- After ⌫ in an app that is slow to show the deletion or can't tell what is before the cursor (such as Microsoft
  Teams), the magic key and digit punctuation go by the text really before the cursor: the command list opens only in
  an empty field or at the start of a line, and in pinyin a `.` or `,` after a digit stays ASCII.
- For this, AllInOneIME reads up to two characters before the cursor in the background, only in a field it knows is not
  a password field, and never in terminals or password managers.

## zh-CN

- 在显示删除较慢、或说不出光标前是什么的 App 里（例如 Microsoft Teams）按 ⌫ 以后，魔法键和数字后的标点按光标前真正的文字来定：
  只在空输入框或行首才打开命令列表，拼音下数字后的 `.` 或 `,` 仍是英文标点。
- 为此，AllInOneIME 会在后台读取光标前最多两个字符，只在确认不是密码框的输入框里读，终端和密码管理器里从不读。
