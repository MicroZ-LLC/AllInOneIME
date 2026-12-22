---
section: Fixed
guide: none
---

## en

- If AllInOneIME crashes at start several times in a row, it no longer keeps crashing at every start because of
  Chinese input: after two crashes it builds the Chinese dictionaries again (your learned words stay), and after a third
  it leaves Chinese off, so the other languages still type. It then looks for an update at once (unless "Check for
  updates automatically" is off) and says so in Settings → Common, where Retry installs the language pack again.
- Damaged or hand-edited data can no longer crash AllInOneIME: a usage file (`usage.json`) with huge counts, which
  crashed it at every start; a command with a huge `timeoutSeconds`, when its editor opened; a clipboard item with a
  date far in the past; huge token counts from an AI service in Autocomplete; and a Hindi or Korean language pack with
  parts missing or too many, which is now not used.

## zh-CN

- AllInOneIME 连续几次一启动就崩溃时，不会再因为中文输入而每次启动都崩溃：崩溃两次后，会重新生成中文词库（学过的词还在）；第三次还崩溃，就先停用
  中文，其他语言照常输入。这时它会马上检查更新（关掉了「自动检查更新」就不检查），并在 设置 →「常用」里说明，点「重试」会重新安装语言包。
- 损坏或手动改过的数据不会再让 AllInOneIME 崩溃：次数极大的使用统计文件（`usage.json`，以前每次启动都会崩溃）；`timeoutSeconds`
  极大的命令，打开它的编辑器时；日期极早的剪贴板记录；自动补全时 AI 服务返回的极大 token 数；以及缺少内容或内容过多的印地语、韩语
  语言包（现在不会使用它）。
