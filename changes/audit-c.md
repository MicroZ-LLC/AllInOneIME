---
section: Fixed
---

## en

- Typing no longer freezes while the input method waits for files, the clipboard or the audio hardware. Clipboard
  history and `⌃V` read the clipboard in the background, so a copy from Excel, a remote desktop or a very large image
  no longer holds up every app; one that takes longer than a few seconds isn't recorded. Pasting an image kept in
  clipboard history reads it in the background too, also into a command such as `@reply`, and a key typed after `⏎`
  in a long history's filter waits half a second at most for its rows: if they aren't in by then, that `⏎` puts
  nothing in, and the rows show once they are.
- A multi-line answer pasted into a terminal puts back what was on the clipboard only when all of it could be read;
  otherwise the answer goes in on one line and the clipboard is left as it was, never put back with part of it
  missing.
- Voice input starts and stops the microphone in the background: switching to a Bluetooth headset's microphone no
  longer freezes typing.
- Your jargon list's file is checked in the background, at most every 2 seconds, instead of on every key (it may be
  on a network volume); a change shows within 2 seconds. A `config.json` larger than 64 KB that you edited is read in
  the background too, the settings as they were kept until it is in.
- Whether an agent's program is installed is looked up in the background: `@agent`'s settings and the `@question`
  hand-off show it a moment later instead of making you wait.
- iCloud sync of learned words starts Rime's sync only once the other Macs' files have finished downloading, so
  Chinese input no longer stops while iCloud downloads them; it tries again every minute until they're in.
- The Assistant's fix that turns AllInOneIME on in Input Sources no longer freezes everything for up to 4 seconds.
- Settings → Input shows a language pack's size once it is measured in the background (`…` until then), and removing
  a pack returns at once, its files deleted after. Old update copies and interrupted extension downloads are deleted
  in the background at launch.
- Importing a large personal dictionary no longer holds up switching to another text field while its table is
  written.

## zh-CN

- 输入法等文件、剪贴板或音频设备时，打字不再卡住。剪贴板历史和 `⌃V` 改在后台读剪贴板，从 Excel、远程桌面复制的内容或很大的图片不再拖住所有
  App；几秒内读不完的那次复制不记录。粘贴剪贴板历史里保存的图片也改在后台读取，粘贴到 `@reply` 等命令里时也一样；在很长的历史里筛选、按 `⏎`
  后接着打的键，最多等半秒结果：半秒内没出来，这次 `⏎` 不放入任何内容，结果出来后照常显示。
- 往终端里粘贴多行回答时，只有剪贴板原来的内容能完整读出，才会在粘贴后放回去；否则回答改为放在一行里输入，剪贴板保持原样，不会放回缺了一部分的内容。
- 语音输入改在后台打开和关闭麦克风：切换到蓝牙耳机的麦克风时不再卡住打字。
- 黑话词表文件改在后台检查，最多每 2 秒一次，不再每按一个键都检查（它可能放在网络磁盘上）；改动在 2 秒内生效。你改过的、超过 64 KB 的
  `config.json` 也改在后台读取，读完之前沿用原来的设置。
- 某个 Agent 的程序装没装改在后台查：`@agent` 的设置和 `@question` 的转交稍后显示结果，不再让你等着。
- iCloud 同步学到的词时，要等其他 Mac 的文件都下载完才开始 Rime 的同步，下载期间中文输入不再中断；没下载完时每分钟再试一次。
- 助手里「在输入法列表中启用 AllInOneIME」这个修复不再让所有东西卡住最多 4 秒。
- 「设置 → 输入」里的语言包大小在后台量好后才显示（量好之前显示 `…`）；移除语言包会立刻完成，文件随后再删。启动时，旧的更新副本和中断的扩展下载改在后台删除。
- 导入很大的个人词库时，写入词表期间切换到别的输入框不再被拖住。
