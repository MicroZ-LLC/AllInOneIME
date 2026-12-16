---
section: Fixed
---

## en

- Quitting the input method (an update, Quit, logging out) ends it within about two seconds, even while Chinese input
  is still deploying or syncing the learned words, or saving what it has to save hangs. Before, it could wait for them
  with no limit, and typing in every app waited with it. A slow Settings save no longer holds up stopping script
  extensions or question sessions.
- Chinese input prepares a session as soon as it is ready after launch, a sync of learned words or a redeploy, so
  the first key can use it right away.
- Cancel during a language pack's download, or Remove while the Chinese pack updates itself, also stops unpacking.
  Cancel no longer waits for the download's write to disk or for a missing exit notification from the unpacker.
- An AI answer ends as soon as its last part has come, even when the server or a proxy keeps the connection open after
  it. The request closes after the answer, and an error sent with the last part still appears.
- Settings → AI → MCP Servers lists the tools of a server that answers over Streamable HTTP and keeps its event stream
  open, even when one event spans several lines. Before, the list timed out.
- The update check gives up on a server that sends the update's details very slowly: after a minute for the details,
  and another for their signature, instead of waiting up to an hour.
- A large screenshot pasted into a draft is read within the read's time limit: making it smaller for the AI no longer
  runs before that limit, for as long as it takes.
- Updating an extension source from git no longer waits five seconds when git leaves a helper running in the
  background (a credential cache). The update keeps what git printed and releases the buffered output even on timeout.

## zh-CN

- 退出输入法（更新、退出、注销）最多大约两秒就结束，即使中文输入还在部署或同步学到的词，或者要保存的东西卡住。以前会无限期地等它们，
  所有 App 里的打字也跟着等。即使设置保存得慢，脚本扩展和问答会话也能及时停止。
- 启动、同步学到的词或重新部署后，中文输入一就绪就会预先创建会话，按下第一个键时就能直接使用。
- 下载语言包时按「取消」，或中文语言包自动更新时按「移除」，也会停止正在进行的解压。取消时不再等待下载写盘，也不会因收不到解压程序的退出通知而卡住。
- AI 的回答在最后一段到达时就结束，即使服务器或代理在那之后仍不关闭连接。回答结束后请求会关闭，最后一段附带的错误仍会显示。
- 设置 →「AI」→「MCP 服务器」能列出通过 Streamable HTTP 回答、且事件流一直不关闭的服务器的工具，即使同一个事件分成多行发送。以前列表会超时。
- 检查更新时，服务器发送更新信息极慢的话，更新信息和它的签名各等一分钟就放弃，而不是最多等一个小时。
- 粘贴到草稿里的大截图会在识别的时限内读完：为 AI 缩小图片不再在时限之前、不限时地先做。
- 从 git 更新扩展源时，若 git 在后台留下了辅助进程（凭据缓存），不再多等五秒，并保留 git 的输出。即使更新超时，也会释放缓冲区。
