---
section: Fixed
---

## en

- With Kiro CLI as the input method's own session, questions with text you didn't type (the window in front, a saved
  conversation) are answered by Kiro again: Kiro CLI 3.11 rewrote its no-tools agent file, so the provider had
  answered them in its place. The conversation's continue button opens Kiro CLI with the whole conversation as its
  first message, since Kiro's chat resumes without showing the rounds before; Kiro CLI no longer opens with an empty
  chat when the input method starts it with a first message (Kiro CLI 3.11 dropped a first message after "--"). A
  saved conversation picked again from the recent questions goes on elsewhere with its rounds as shown, never in the
  session's current conversation.

## zh-CN

- 把 Kiro CLI 设为输入法自己的会话时，带有不是你输入的文字的问题（眼前的窗口、保存的对话）重新由 Kiro 回答：Kiro CLI
  3.11 会改写它的无工具配置文件，之前这些问题都改由 AI 服务代答。对话的继续按钮会打开 Kiro CLI，第一句话就是整段对话，
  因为 Kiro 接回对话时不显示之前的内容；输入法带着第一句话启动 Kiro CLI 时，不再打开空聊天（Kiro CLI 3.11 会丢掉 "--" 之后的第一句话）。从最近的问题里重新打开的保存对话，会带着显示的各轮去别处继续，不再接回会话当前的对话。
