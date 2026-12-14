---
section: Fixed
---

## en

- Typing in any app no longer waits for the input method while none of its panels or suggestions is up. Before, every
  key in every app passed through the input method's own work first (to keep a panel's keys, ↓ ↑ Esc ⏎ Tab and ⌃V, from
  the app), so when that work got stuck, typing froze everywhere. Now only ⌃V and a key a panel may take wait for it, at
  most half a second; if the input method doesn't answer by then, the key goes on to the app.

## zh-CN

- 输入法没有显示候选框或补全建议时，在任何 App 里打字都不再等输入法。以前每个 App 的每个按键都要先经过输入法自己的处理
  （为了让候选框要的键 ↓ ↑ Esc ⏎ Tab 和 ⌃V 不传给 App），这部分处理一卡住，所有 App 里都打不了字。现在只有 ⌃V 和候选框可能要的键才等它，
  最多半秒；输入法到时没有回应，这个键就照常交给 App。
