---
section: Changed
---

## en

- `@reportissue` drafts the report for you. Write one short sentence after it, in any language, or nothing, and press ⏎:
  with an AI provider set (and AI allowed in the app), the AI writes the issue in English while the candidate panel
  shows it coming in: a title of at most 80 characters and "What happened", "Steps to reproduce" and "What you
  expected", with your own sentence kept under "Reporter's words" when it isn't English. Without the AI (none set, an
  app with No AI, a request that fails or takes more than 20 seconds) the template is the draft: your sentence as the
  title and as what happened, the steps from what you did. Either way ⏎ opens GitHub's new-issue page filled in, and
  nothing is sent until you click Submit there; Esc goes back and opens nothing. The input menu's "Report an Issue…"
  and Settings → About start the same with nothing written (Settings shows the draft in a sheet, and so does the menu
  where no text field is being typed in).
- What goes with it, under "Diagnostics": the last input events (kept in memory only, at most 50, cleared when the input
  method quits): kinds only, such as "letter", "⇧⏎", "candidate picked (2)", "commit (4 chars)", "AI request failed
  (http 429 -)", never what you typed, the candidates or the clipboard, and only "paused" while secure input is on or in
  an app with No AI; the app you started it in (its bundle ID); the hangs and exceptions of the last 24 hours (their
  kind, when, and the input method's own function names on top); and a new diagnostics line, `Input scheme`: pinyin,
  shuangpin with its layout, zhuyin, wubi 86 or quick, and simplified or traditional. The AI gets your sentence and
  these facts through your own provider, with "Hide sensitive info" applied as for any AI command. When the page
  address would be too long, the event list is shortened first, then the diagnostics, then the text.
- On ⏎ a picture goes on the clipboard just before the page opens: the candidate panel as it was before you typed
  `@reportissue`, or, with no panel then, the window in front; the panel's last line says "Screenshot copied: press ⌘V
  on the GitHub page". It replaces the clipboard (what was there stays in clipboard history, ⌃V). Without screen
  recording permission only our own panel is taken, and the line says there is no screenshot; it is never asked for.

## zh-CN

- `@reportissue` 会替你写问题报告的草稿。在它后面写一句话（什么语言都行），或什么都不写，按 ⏎：设了 AI 服务（并且这个
  App 允许用 AI）时，AI 用英文写这份报告，候选框里边写边显示：不超过 80 个字符的标题，以及「What happened」「Steps to
  reproduce」「What you expected」；你写的那句话不是英文时，原话放在「Reporter's words」下面。没有 AI 时（没设、App 关了
  AI、请求失败或超过 20 秒），用固定的模板：你写的那句话当标题和「发生了什么」，步骤来自你刚才的操作。两种情况下按 ⏎ 都是在
  浏览器里打开填好的 GitHub 新问题页，你在那里点 Submit 之前什么都不会发送；Esc 返回，什么都不打开。输入法菜单的「报告问题…」
  和设置 →「关于」以什么都没写的方式开始同样的流程（设置里在一个面板中显示草稿；没有正在输入的文本框时，菜单也是这样）。
- 一起附上的「Diagnostics」：最近的输入事件（只在内存里，最多 50 条，输入法退出就清空）只有种类，比如「letter」「⇧⏎」
  「candidate picked (2)」「commit (4 chars)」「AI request failed (http 429 -)」，不含你打的字、候选词和剪贴板内容；系统安全
  输入开着或在关了 AI 的 App 里只记一条「paused」；开始报告时所在的 App（它的 bundle ID）；最近 24 小时的卡顿和异常（种类、
  时间和最上面几个输入法自己的函数名）；诊断信息新增一行 `Input scheme`：全拼、双拼及其方案、注音、五笔 86 或速成，以及简体或
  繁体。AI 只拿到你写的那句话和这些信息，走你自己的 AI 服务，和其他 AI 命令一样按「发送前隐藏敏感信息」处理。网址太长时先缩短
  事件列表，再缩短诊断信息，最后缩短正文。
- 按 ⏎ 时，在打开网页之前先把一张图放到剪贴板：你输入 `@reportissue` 之前那一刻的候选框；当时没有候选框就用最前面的窗口。
  候选框最后一行写着「截图已复制：在 GitHub 页面上按 ⌘V」。它会替换剪贴板（原来的内容还在剪贴板历史里，⌃V）。没有屏幕录制
  权限时只截输入法自己的候选框，否则这一行说明没有截图；从不为此请求权限。
