[← Back to the README](../README.md)

# Replying with @reply (new)

`@reply` writes three replies you could send to the message you're answering. Give it the message in any of these ways,
then press ⏎:

- **The window in front**: type `@reply` in the window that shows it: a chat app's conversation, the page in a browser
  (in Chrome as `@agent` takes it), a mail, any window's text, read on this Mac as for [One @](commands.md#one--say-what-you-want-new),
  whatever you type after it. The panel names it before anything is sent ("Slack: conversation, 12 messages",
  "Reading…" while it's read; with nothing typed, it's read once you pause after `@reply`; ⏎ while "Reading…" shows sends
  nothing, and ⏎ again sends it). Where its latest message is yours (it begins with a name in "Your name", see
  [Privacy](privacy.md), or it is on your side in WeChat, Messages, WhatsApp or Telegram), the replies follow it up, and
  the panel says "The last message is yours: this is a follow-up".
  Settings → Privacy → "@ reads the window in front and the Chrome page" turns it off; ⌫ with nothing
  typed takes it off this time. For a window that can't be read, or another message, the ways below go instead of it.
- **Select it** in the field, then type `@reply` (the reply you pick goes in after it, on a line of its own).
- **Copy it**, type `@reply` and press ⌃V ⏎ (⌃V shows [clipboard history](input.md#clipboard-history-new), what you copied last chosen first): the panel shows "Copied message · N characters", and the draft stays as it is.
- **Take a screenshot** to the clipboard (⌃⇧⌘4, or WeChat's own screenshot), type `@reply` and press ⌃V ⏎: the panel
  shows "Screenshot · N lines (read on this Mac)". The screenshot is read on this Mac (Apple's Vision, the first time a
  little slower) and only its text is sent; the image goes nowhere and isn't kept. Lines on the left are the other
  party's and on the right yours, as chat apps show them; the times between messages are left out. Use it for WeChat,
  whose window can't be read any other way ("Can't read this app" says so).

Type what you want to say after it (`@reply politely decline`, `@reply 委婉拒绝`), or nothing for a sensible answer. The
replies are in the other party's language unless you ask for another, and in the app's tone: casual in chat apps and
formal in mail apps, where each reply is a whole email body. The text around the cursor goes along too (not in a password field, nor in a field the Mac can't tell is none, for instance without Accessibility: see [Privacy](privacy.md)). ⌫ with nothing typed after `@reply` removes what was pasted. ⏎ or
a digit inserts a reply; ⌘R writes three more (Esc brings these back), and typing an instruction (`shorter`, `say
I'll be late`) and ⏎ rewrites them by it; ⏎ inserts again once nothing is typed. With nothing to reply to and nothing typed, it says what it
needs. Hiding sensitive information covers the screenshot's text too; during secure input the clipboard isn't read
and nothing is sent. A custom command you had named `reply` is now `@myreply`.

A screenshot pasted into any other command works too: `@translate` ⌃V ⏎ translates it (into the caret), `@question what
does this say` ⌃V ⏎ asks about it, and commands without AI get its text as if it had been copied (`@note` keeps its lines).
With text selected, `@improve` and `@translate` keep working on the selection, and a notice says the screenshot wasn't
used.

A question about a screenshot (new): ⌃V in `@question`, after one @'s text (Ask AI moves to the top), or while typing a
follow-up in the conversation attaches it, and ⏎ asks. Its text, read on this Mac, always goes; the image itself goes
too, its long side at most 1568 pixels, when the AI can see images: the Claude API, Gemini, OpenAI's own API, Bedrock's
Claude and Nova models, and Claude Code, Codex, Antigravity and Kiro CLI. AllInOneIME Cloud, Apple Intelligence and
other OpenAI-compatible services get the text only. A screenshot with no text (a chart, a photo) can be asked about
only when the AI sees images. ⌫ on an empty follow-up line takes its screenshot away. When hiding sensitive information
took something out, the image isn't sent. A question asked with a screenshot isn't kept in the recent questions.
