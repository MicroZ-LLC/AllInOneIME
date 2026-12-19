---
section: Fixed
---

## en

- Sync through iCloud keeps every Mac's changes when two Macs sync at the same moment: a custom command added on each
  stays on both, also when one of them edits again before the other syncs, and of two edits of the same command the newer
  one wins on every Mac (also when the same edit was made again later, or when a run had to try again).
- Sync turned back on (or one of its switches): a custom command or word you edited while it was off counts as edited
  when you edited it, not when you turned sync on, so a newer edit made on another Mac meanwhile wins; one you removed
  while it was off stays removed only if you removed it after the other Mac's last edit of it.
- A jargon list saved in your editor while a sync runs keeps the lines you saved, and one deleted during a sync no
  longer makes that sync fail.
- Removing an input language in Settings while sync removes another one no longer leaves no language, which switched
  the input language to English: the newer list is kept.

## zh-CN

- 通过 iCloud 同步时，两台 Mac 同时同步也不会丢改动：两边各加的自定义命令两边都留着，其中一台在另一台同步前又改了也一样；同一个命令两边都改了，
  每台 Mac 上都用较新的那次（同样的改动后来又做了一次、或者同步要重试时也是如此）。
- 关掉同步（或其中一个开关）后再打开：关着期间改的自定义命令或词，按你改的时间算，不按打开同步的时间算，所以另一台 Mac 这期间更晚的改动会生效；
  关着期间删掉的，只有删得比另一台 Mac 最后一次改它更晚，才保持删除。
- 同步进行中在编辑器里保存黑话库，保存的内容会留着；同步中黑话库文件被删掉，也不再让这次同步失败。
- 在设置里移除一种输入语言、同时同步移除了另一种时，不会再一种语言都不剩、变成英文输入：保留较新的那份列表。
