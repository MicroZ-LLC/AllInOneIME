---
title: Polish a rough draft
order: 2
description: You typed something quickly and want it clearer or more polite, without switching apps.
---

## When to use it

You typed something quickly and want it clearer or more polite, without switching apps.

## How to use it

1. At the start of a line, type `@` and then your draft.
2. Press `↓` to **Improve**, then `⏎`. Or type `@improve` and the draft, then `⏎`.
3. You get three versions: natural, more formal and shorter. Row `0` is your original.
   Versions worded the same are listed once, so a very short draft may get fewer.
4. Press a digit to insert that row, or move to it with `↓` and press `⇧⏎`.

## See what changed

Check the marks before you send:

- Green: a changed word.
- Orange and underlined: a number, date, time, address or name that is different, missing or new. A short note says what, such as `3pm → 4pm`.

The inserted text has no marks. They are a hint, not a guarantee.

## Open the last AI result again

You left the field and want the answer back. You have 10 minutes.

1. Go to the field you asked in.
2. Type `@` and nothing after it.
3. Choose the second row, such as **Last @improve · 3 versions**. It opens without asking the AI again.

Nothing you typed or inserted is replaced by itself.

- In chat apps where the input method cannot tell one chat from another, such as WeChat, the row is not shown.
- In Slack it shows only in the chat you asked in.
- A password field, a locked or sleeping Mac, or **Forget All** clears the result.

## Example

| You type | You get |
|---|---|
| `@hey cant do thurs, something came up. friday ok?` | Hi Maya, unfortunately I am unable to attend on Thursday. Would Friday suit you? |

![Three versions; 0 is your original](picture:auto/improve)

![Round 2, after saying what to change](picture:auto/improve-2)

## Tips

- Not right yet? Type what to change, such as “shorter”, and press `⏎`. There is no round limit.
- Select text first, then use `@improve`: the version you pick replaces the selection. If the panel says it can't read the selected text, allow AllInOneIME in System Settings → Privacy & Security → Accessibility (since macOS 27.3: System & App Protection Override).
- Your team has its own words? Write them in `~/.config/allinoneime/jargon.txt`, one per line, and `@improve` names things as the list does (with its default prompt, or one that asks for jargon). The list goes to the AI with the request.
- `Esc` closes the panel and leaves nothing in the field.
