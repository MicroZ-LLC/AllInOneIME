---
section: Added
guide: commands/agent, commands/tasks
---

## en

- `@agent` in a Slack message box: when Claude Code is done in the background, its result goes back into that box, ready
  for you to read and send. It goes in only when the box is empty. If you moved to another chat, it goes in when you come
  back. What you ask in a thread comes back to that thread.
- `@tasks` and the menu bar panel keep these tasks apart from your other background tasks: they come first, and say which chat
  the result goes back to, or that it is already there. The panel shows both groups, also when one
  of them is empty or long. In each group the tasks waiting for your answer come first, then the ones still working.
- Click a task there, or press `⏎` on it in `@tasks`, to go back to where you asked it: in Slack the chat, in
  other apps the window, tab and text field, as far as the app allows. It used to open in Terminal;
  that is in the panel's right-click menu now, and still what happens when Claude stops at a prompt, such as a permission.
  A reply that is a question, such as “Could we meet on Friday?”, is a result like any other: it goes back into its Slack box, or
  shows beside the caret. If it was a question to you, answer it in Terminal; if Claude Code waits for that answer,
  you're told once it has replied again.
- A click on the notification that a task is done leads back there too. It used to open Terminal.
- Once you are back, the result of a finished task shows in a small box beside the caret, not put in yet: `⏎` puts it in, `Esc`
  closes it, and typing on closes it too. A result that is in its Slack box already isn't shown again.
- Ask `@agent` for a text, in any app, and only that text comes back: plain, without remarks around it, so it can go in as it is.
  If a fact is missing, Claude tells you instead of guessing. Questions and changes are answered as before.

## zh-CN

- 在 Slack 的消息框里用 `@agent`：Claude Code 在后台做完后，结果会放回那个消息框，由你看过再发送。框里已经有字时不会放；
  你切到了别的对话时，回到原来的对话它才放进去。在消息列里交代的，结果回到那个消息列。
- `@tasks` 和菜单栏面板把这些任务和其他后台任务分开：它们排在前面，写明结果放回哪个对话，或已经放回。面板里两组都会显示，
  其中一组空着或很长时也一样。每一组里，等你回答的排最前，然后是还在做的。
- 在面板里点一条任务，或在 `@tasks` 里按 `⏎`，会回到当初交代它的地方：Slack 里是那个对话，别的 App 里是窗口、
  标签页和输入框，App 让做到哪一步就到哪一步。以前是在终端里打开；
  现在这一项在面板的右键菜单里；Claude 停下来等你选择或批准权限时，仍在终端里打开。
  回复本身是一句问话时，比如“周五能见面吗？”，和别的结果一样：放回 Slack 的消息框，或显示在光标旁。
  如果是 Claude 在问你，到终端里回答；Claude Code 在等这个回答的话，它再回复时会再通知你。
- 点“Claude 完成了”的通知，也会回到那里，以前是打开终端。
- 回去之后，做完的任务会在光标旁的小框里显示结果，还没放进去：按 `⏎` 放进去，按 `Esc` 收起，接着打字也会收起。
  已经放回 Slack 消息框的结果不会再显示一次。
- 在任何 App 里用 `@agent` 要一段文字，回来的就只有那段文字：纯文字，前后不带说明，可以直接放进去。
  缺了关键信息时，Claude 会告诉你缺什么，不会编。问问题、改东西时照常回答。
