---
title: See your background tasks
order: 6
description: You handed something to Claude Code with @agent and want to know how it is going.
---

## When to use it

You handed something to Claude Code with `@agent` and want to know how it is going.

## How to use it

1. Type `@tasks` and press `⏎`.
2. Each row is a task: working, done, not finished (it failed or was stopped) or waiting for you, with its last reply.
   Tasks whose result goes back into a Slack message box or an Outlook email come first. They say where the result goes, or that it is already there.
   In each group the ones waiting for your answer come first, then the ones still working.
3. Press `⏎` to go back to where you asked it, or `⌘C` to copy its reply.
   Slack opens the chat; other apps come to the front with their window, tab and text field where they can.
   When the task is done, its result then shows beside the caret. Press `⏎` to put it in or `Esc` to close it. Typing on closes it too.
   A task that stopped at a prompt of Claude Code's, such as a permission, opens in Terminal. So does one that ended without a reply, and one the input method doesn't know the place of, such as an old one.
   A reply that is a question is a result too, as it may be the text you asked for. If Claude is asking you something, right-click the task in the menu bar panel to answer in Terminal. If Claude Code waits for that answer, you're told again once it has replied.

## Tips

- The menu bar panel shows the same tasks, in two groups that are always apart: “Back to the message box” (their result goes back into a Slack message box or an Outlook email) and “Other background tasks”. Click one to go back to where you asked it; right-click it to open it in Terminal.
