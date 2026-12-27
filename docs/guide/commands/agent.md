---
title: Hand a task to a coding agent
order: 5
description: For jobs bigger than a question, such as changing code, looking into a page or running something.
---

## When to use it

The job is bigger than a question: change code, look into a page, run something.

## How to use it

1. Install a coding agent first: Claude Code, Gemini CLI or Kiro CLI. Pick it in **Settings → Commands → Agent**.
2. Type `@agent` and the task, then press `⏎`.
3. Claude Code works in the background and notifies you when it is done. The others open in Terminal.
4. Click the notification to open the session and go on. To put the result where you asked for it, click the task in the menu bar
   panel instead: you go back there and the result shows beside the caret. Press `⏎` to put it in.
5. Asked in a Slack message box, the result goes back into that box when it is empty, ready for you to send. Then no notification comes. If the box holds text, or you are in another chat, a notification tells you. Click it to go to that chat; the result goes in once the box is empty.
   You get only the notification when the result is longer than 4,000 characters, when a day has passed since you asked, or when the input method was restarted in between. A task that runs for more than a day isn't followed any more: look it up with `@tasks`.

## Example

| You type | You get |
|---|---|
| `@agent why does this page say the build is blocked` | A notification when Claude Code is done |

## Tips

- The first time, Claude Code may ask in Terminal whether you trust its folder. Agree, then type the task again.
- In Google Chrome it takes the visible part of the page along, so “why is this blocked” is about the page in front of you. This needs Accessibility.
- See running and finished tasks with `@tasks`.
