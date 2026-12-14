---
section: Fixed
---

## en

- A question to the CLI chosen as the AI (Claude Code, Codex, Antigravity, Kiro CLI) no longer freezes typing or
  Settings when its agent is stuck: a long question (a screenshot, a long text) sent to an agent that stopped reading
  is written in the background, so `Esc`, quitting and changing the AI return at once and end it; a Kiro CLI or
  Antigravity question sent as the agent opens its session while it prints a lot is answered instead of hanging both
  sides; and Settings → AI no longer waits up to 10 seconds while the agent starts (reading your shell's setup, its MCP
  servers, its provider settings).
- An answer whose agent stalls while it goes on printing lines that aren't about the question (log lines, another
  session's updates) now fails after 3 minutes as any stalled answer does, and the provider answers, instead of showing
  as answering forever.
- Listing an MCP server's tools in Settings → AI stops at its time limit and ends the server even when the server
  stops reading what it is sent; before, the list never finished and the server was left running.
- An agent's process that ended no longer leaves a thread and its pipes open for as long as something it started in
  the background runs.
- The notice that a background `@agent` task is done reads its last reply from the end of the task's transcript, not
  the whole file (transcripts grow to many megabytes).

## zh-CN

- 向选作 AI 的命令行工具（Claude Code、Codex、Antigravity、Kiro CLI）提问时，代理卡住不再让打字或「设置」卡死：发给已不再读取的代理的长问题
  （截图、长文本）改在后台写入，所以 `Esc`、退出和更换 AI 都会立即返回并结束它；Kiro CLI 或 Antigravity 在打开会话时大量输出，
  这时发出的问题会得到回答，不再两边互相等待；「设置 → AI」也不再在代理启动时（读取你的 shell 设置、它的 MCP 服务器、它的服务商设置）
  等待长达 10 秒。
- 代理卡住、却一直输出与问题无关的行（日志行、别的会话的更新）时，回答现在和其他卡住的回答一样在 3 分钟后失败，由服务商回答，
  不再一直显示为正在回答。
- 在「设置 → AI」里列出 MCP 服务器的工具时，即使服务器不再读取发给它的内容，也会在时限到时停止并结束服务器；以前列表永远不结束，
  服务器也一直运行。
- 代理的进程结束后，不再因为它在后台启动的程序仍在运行而留下一个线程和它的管道。
- 后台 `@agent` 任务完成的通知从任务记录的末尾读取最后一条回复，不再读整个文件（任务记录会长到好几 MB）。
