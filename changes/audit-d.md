---
section: Fixed
---

## en

- Quitting the input method (an update, Quit, logging out) ends it within about two seconds, even while Chinese input
  is still deploying or syncing the learned words, or saving what it has to save hangs. Before, it could wait for them
  with no limit, and typing in every app waited with it.
- Cancel during a language pack's download, or Remove while the Chinese pack updates itself, stops it at once: the
  unpacking under way is stopped too, and Cancel no longer waits for the download's write to the disk.
- An AI answer ends as soon as its last part has come, even when the server or a proxy keeps the connection open after
  it. Before, the answer stayed under way until the connection closed or timed out.
- Settings → AI → MCP Servers lists the tools of a server that answers over Streamable HTTP and keeps its event stream
  open. Before, the list timed out.
- The update check gives up after a minute on a server that sends the update's details very slowly, instead of waiting
  up to an hour.
- A large screenshot pasted into a draft is read within the read's time limit: making it smaller for the AI no longer
  runs before that limit, for as long as it takes.
- Updating an extension source from git no longer waits five seconds when git leaves a helper running in the
  background (a credential cache), and keeps what git said: before, it came back empty.

## zh-CN

- 退出输入法（更新、退出、注销）最多大约两秒就结束，即使中文输入还在部署或同步学到的词，或者要保存的东西卡住。以前会无限期地等它们，
  所有 App 里的打字也跟着等。
- 下载语言包时按「取消」，或中文语言包自动更新时按「移除」，都会立即停下：正在进行的解压也一起停掉，「取消」也不再等下载写盘。
- AI 的回答在最后一段到达时就结束，即使服务器或代理在那之后仍不关闭连接。以前回答会一直处于进行中，直到连接关闭或超时。
- 设置 →「AI」→「MCP 服务器」能列出通过 Streamable HTTP 回答、且事件流一直不关闭的服务器的工具。以前列表会超时。
- 检查更新时，服务器发送更新信息极慢的话，一分钟后就放弃，而不是最多等一个小时。
- 粘贴到草稿里的大截图会在识别的时限内读完：为 AI 缩小图片不再在时限之前、不限时地先做。
- 从 git 更新扩展源时，若 git 在后台留下了辅助进程（凭据缓存），不再多等五秒，并保留 git 的输出：以前会是空的。
