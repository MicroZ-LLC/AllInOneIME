# App support

As of 0.7.9. Tested on macOS 27.2 on 2026-12-17; Lark on 2026-12-19.

This page says, per feature, in which apps it works, in which it does not, and why. Most of AllInOneIME works the
same in every app. A few features read what the app shows to Accessibility, and there the app matters.

[中文](zh-CN/app-support.md)

## The three states

| State | Meaning |
|---|---|
| **Tested** | We ran it in that app, signed in, with the app in front. |
| **By design** | The code supports it. We did not run it in that app. |
| **No** | It does not work there. The reason is in the same row. |

## Features that work in every app

These features do not depend on the app in front:

- Typing in every input language (pinyin and the other inputs), candidates, Shift to switch the language.
- The `@` list and the commands that need no context: `@translate`, `@improve` and `@question` on what you type,
  `@open`, `@note`, `@reminder`, a sum (`@3*7`), an address, your own commands, snippets and script extensions.
- Pinyin after `@` typed as in normal typing, `⏎` putting its letters in as typed, and the commands listed after a pause:
  by design in every app. Tested with the panel alone, not by typing in installed apps.
- Letters put in as typed (`xswl`) that come up among the pinyin candidates: by design in every app but terminals, remote
  desktops, password managers and apps with No AI, never in a password field, and only with Accessibility allowed. Tested
  with librime alone, not by typing in installed apps.
- Hangul after `@` and in follow-ups with Korean input, and Korean and Japanese times in `@reminder`: tested in TextEdit in a
  trial build, by design in other apps.
- Clipboard history (⌃V). Its list beside a command's panel is by design in every app: tested with the panels alone, and
  tried once on screen in a trial build, not app by app.
- Translate as You Type.
- A screenshot or copied text pasted with ⌃V into `@reply` or `@question`.
- Lock the keyboard to clean it: by design in every app, tested on screen with TextEdit in front. While an app has secure input on (a
  password field), macOS lets no app hold the keys, so the lock says that the keyboard is not locked.
  Its command (`@lock keyboard`) needs a text field to type in, as every command does.

The general exceptions, the same for every feature:

- **Secure input and password fields.** While secure input is on (a password field, the lock screen, a terminal's
  Secure Keyboard Entry), nothing is sent to the AI and nothing of the field is read. Nothing is composed in the app
  that turned secure input on, in anything typed into while that app is in front (not when it is a terminal: Spotlight
  over a terminal's Secure Keyboard Entry still types Chinese), in macOS's own password dialogs, in a terminal, or when
  macOS does not tell which app turned it on. A password field that Accessibility tells is treated the same. A field
  that the Mac cannot tell is no password field is not read.
- **Terminals** (Terminal, iTerm2, Ghostty, Warp, kitty, Alacritty, WezTerm, Hyper, Tabby, Rio, Wave). Typing and
  commands work. Output with several lines is pasted, so the shell takes its line breaks as text (without Accessibility
  it goes in as one line, because a terminal runs every line). The selection, the text around the caret and the window
  are never read. Autocomplete is off. Clipboard history pastes an image with ⌃V there.
  A terminal inside an editor (VS Code, Cursor, JetBrains) has the editor's bundle ID, so it counts as the editor.
- **Password managers** (1Password, Bitwarden, Apple's Passwords, Keychain Access, KeePassXC and others): treated as a
  terminal for reads. No autocomplete, no suggestion rows, and nothing copied there goes into clipboard history.
- **The input method's own windows** (Settings, the AI conversation): never read for context.
- **Apps with No AI** (a per-app setting, below): typing and the commands without AI work; nothing goes to the AI.
- **The first key after the input method restarts** (an update). It arrives from about 0.3 s after the start, with the
  Accessibility permission: tested in TextEdit, Chrome and Terminal, by design in other apps. A key pressed earlier, the
  first one after a crash, or the first one without the permission goes into the field as plain text.

## Reading the conversation or the window

Used by `@reply` and by the row "Ask AI · with what's in front" (for example `@summarise this`). The window is read
with Accessibility, never the screen. What is read depends on the kind of app.
Autocomplete reads a chat's last messages in its own, lighter way: see [Autocomplete](#autocomplete).

- A chat app gives the messages of the pane you type in. If that pane cannot be read, nothing is read. The rest of the
  window (other chats) is never sent in its place.
- A browser gives the page. An Electron app gives its page. Finder gives the selected files. Any other app gives the
  window's title and visible text.
- Electron apps (Slack, Discord) build their Accessibility tree only when asked. The input method asks for it.
  Chromium browsers, apps built on Microsoft's Chromium web view (Teams), and chat apps built like Chrome under a name of
  their own (Lark), are woken for the read and let go after it.

| App | State | Notes |
|---|---|---|
| Slack 4.53 (Electron) | Tested | Conversation read. Also checked on screen with the real feature in 0.7.8. |
| Discord 0.0.428 (Electron) | Tested | Conversation read. The first read after Discord starts can take 4 to 6 s and can miss; try again. |
| WhatsApp 26.49 | Tested | Conversation read. Your messages and theirs are told apart by side. |
| Messages (macOS 27.2) | By design | Conversation read, from 0.7.9; earlier versions read only the labels between the messages. Measured in the real app on 2026-12-23 by counts alone (16 rows, both sides told apart); `@reply` itself not run there. |
| Notes | Tested | Window text read. |
| Gmail in Chrome | Tested | Page read; with the caret in a reply box, that box's thread. Run on screen with the real feature in 0.7.7 and 0.7.8; not run again on 2026-12-17. |
| Microsoft Teams 26304 | Tested | Conversation read, from 0.7.9. Teams shows its content only after a system accessibility switch is on; the input method turns it on for the read, if it was off, and back off after. In earlier versions nothing was read. |
| Lark 8.11 | Tested | Conversation read, from 0.7.9. Run on screen with the real feature on 2026-12-22, in a chat with one short message; not in a long chat. Lark shows its chat only once the system accessibility switch that Teams needs is on; the input method turns it on for the read, if it was off, and back off after, so a read takes 3 to 4 s. In earlier versions nothing was read. |
| Zoom 7.2.5 | No | Its chat view gives Accessibility no text (buttons only). Cannot be fixed on our side. |
| WeChat 4.2 | No | It gives Accessibility no text. Cannot be fixed on our side. Use a screenshot (⌃⇧⌘4 or WeChat's own) or copied text, then ⌃V in `@reply`. |
| Other Chromium browsers (Edge, Brave, Arc, Vivaldi, Opera, Chromium, Yandex, Whale) | By design | Read as Chrome is. |
| Safari | By design | Its page is read. Not re-tested. |
| Other Electron apps (Obsidian, VS Code …) | By design | Their page is read after the tree is woken. |
| Native AppKit apps (Mail, TextEdit …) | By design | Window title and visible text. |
| Finder | By design | The selected files' names and paths, and a plain-text file's start (not on a network volume). |

Seen only at the sign-in window, so not tested for chat content: WeCom 5.0, DingTalk 9.0. Not tested at
all: QQ, Telegram, Signal, LINE.

The chat apps the code knows (for the tone and for reading only the pane you type in): WeChat, Slack, Messages,
Telegram, Discord, Teams, WhatsApp, Signal, LINE, Lark / Feishu. In Messages, WhatsApp and Telegram, `@reply`
also tells your messages from theirs by side. The mail apps: Mail, Outlook, Spark (formal tone; a reply is an email
body).

Settings → Privacy → "@ reads the window in front and the Chrome page" turns all of this off.

## The web page for `@agent`

| App | State | Notes |
|---|---|---|
| Google Chrome | By design | `@agent` written in Chrome takes the page with it. |
| Other browsers, other apps | No | `@agent`'s own page read is for Chrome only (by code). The "with what's in front" row still reads them as above. |

## Commands on the selected text

Select text, type `@improve`, `@translate`, `@question` or `@reply`, and the result replaces the selection (or, for
`@reply`, goes after it).

| App | State | Notes |
|---|---|---|
| Native AppKit and WebKit apps | By design | The field tells the selection; it is read once Accessibility tells that the field is no password field (needs Accessibility permission). |
| Chromium browsers, Electron apps | By design | Read with Accessibility just after `@` (needs Accessibility permission). The caret comes after the result (tried on a Mac: Chrome, Slack). VS Code just started doesn't tell its selection: the text is kept, and the commands open without it. |
| WeChat | By design | WeChat tells no field to Accessibility; the selection is read through the field itself. |
| Terminals, password managers | No | Never read there (by code). |

"Turn into Chinese", the first row for selected pinyin letters, works wherever the selection is read (by design; it uses
the same replacement).

An app whose field does not put the result in place of the selection is remembered on this Mac, and its selection is
not used again. Settings → Privacy → Learned… lists it; Forget lets it try again.

## Autocomplete

| App | State | Notes |
|---|---|---|
| Native AppKit apps, browsers, Electron apps | By design | Gray text after the caret. Where the field does not tell where its caret is, it shows as a line in the candidate panel. |
| WeChat | By design | Its text cannot be read; what you typed since the field took the focus stands in. |
| Code editors (Xcode, VS Code, Cursor, Windsurf, Zed, JetBrains, Sublime Text …) | No | Off: Tab indents and takes the editor's own completion there. An app set to Always in an earlier version keeps it. |
| Terminals, password managers | No | Never (by code). |
| Remote desktops, virtual machines, SSH clients | No | Never: their password fields cannot be told. |
| Apps with No AI | No | Never. |

In an app where none of the last 30 suggestions was taken, it stops by itself and says so once.

Answers in violet (`3+5=`, `300 EUR`) show in the same apps, and Tab adds them after what you typed in all of them. Tried on
screen in signed test builds, on 2026-12-29 and 2026-12-30: `300 EUR`, `300 USD to TWD`, `15% of 230`, `9am to 5pm`, and
`my email is ` in TextEdit. The other new kinds, an answer after a space for the rest, and apps that tell their text late
are only covered by the unit tests so far.

Autocomplete always uses AllInOneIME Cloud, whatever AI you picked for commands. It is off by default.

Messages that go along with a request to AllInOneIME Cloud:

| App | State | Notes |
|---|---|---|
| Slack, Discord, WhatsApp | By design | The last messages above the field go along, at most 600 characters. |
| Messages, Telegram, Signal, LINE | By design | As above. Not tested. |
| Microsoft Teams, Lark / Feishu | No | They show their chat only after a system accessibility switch is on; autocomplete doesn't turn it on at every pause. |
| WeChat, Zoom | No | They give Accessibility no text. |
| Mail apps, web pages, all other apps | No | Only the text around the caret goes. |

## Suggestions and Code

Suggestion rows come from plugins, script extensions, your Suggestions commands and Code. The keys are the same in every app. What a row
puts in depends on the kind of app:

| Kind of app | What a row inserts |
|---|---|
| Chat apps and the browsers the code lists (Chrome, Edge, Brave, Arc, Vivaldi, Opera) | The source's `chat` form (for example the title and the link). |
| Code editors and terminals | The source's `terminal` form, else the match itself. A snippet puts in its name only. |
| Launchers (Raycast, Alfred, Spotlight, LaunchBar), remote desktops, virtual machines, SSH clients, password managers | No rows (by code). |
| Every other app | The `default` form. |

An app can have its own form, or Off, under Settings → Commands → Scripts, Sources and Suggestions → "In these apps" (hidden until an app has one: search Settings for it).

## Per-app settings

An app has two settings of its own: what a suggestion row inserts there (or Off), and No AI (Settings → Privacy → "Apps without AI"). The input menu's "This App" has both. The input method also learns, per app, on this Mac:

- the input a field starts in (not in terminals or remote desktops). Where an app starts in another input than the
  others do (WeChat's Chinese, or one it learned), a needless switch before typing is told by the caret, at most three
  times per app: by design, tested in a simulated app, not yet on screen;
- whether the field takes a result in place of the selection;
- whether the field can take a typo back (Type results out; typos are never made in terminals or in fields that do not
  tell the caret);
- whether autocomplete stopped there.

## Other differences by app

- **Tone.** Translate as You Type and `@reply` write casually in chat apps, formally in mail apps, naturally elsewhere.
- **Keys the panel uses.** With Accessibility allowed, ↓ ↑ → Esc ⏎ Tab never reach any app. Without it, Chromium and
  Electron apps (and WeChat, and apps built like Chrome under a name of their own, such as Lark) and terminals are kept
  from them with marked text during the key.
- **Paste.** Clipboard history pastes an image with ⌃V in terminals and code editors, ⌘V elsewhere.
- **Text of several lines** (a row of clipboard history, an AI's answer) goes in as typed text. Slack leaves the caret
  short of its end, so AllInOneIME moves it there (with Accessibility allowed), unless you press a key or click first.
  Put at the end of a line with another line below, the caret lands at the start of that next line.
  Tried on a Mac in Slack and Chrome; other apps from the code.
- **VS Code and editors like it** take a result put in place of the selection, or one line of text, as one change, which
  one ⌘Z takes out. Several lines put at the caret, or in place of everything the field holds, are typed in, so the
  editor may indent them, and its terminal never runs a line by itself. Tried on a Mac in VS Code; the other editors from
  the code.
- **Selected text VS Code doesn't tell** (in its first seconds, for example) is kept, and what you put in goes after it.
  Tried on a Mac in VS Code with a row, one character and two lines. AllInOneIME presses → first, so it needs
  Accessibility; without it, the text is replaced, and ⌘Z brings it back. From the code, not tried: with several
  selections it goes after each; if the editor doesn't follow within 2 seconds, or you click first, nothing is put in and
  a notice says so; press a key first and nothing is put in either; in the editor's terminal → isn't pressed; the other
  editors.
- **The language of each conversation** is remembered only where the window title tells the conversation apart (a web
  page's title, or one with the chat's name).

- **A draft kept for its field.** When a field loses the focus to another app (⌘Tab, or a click there) or without a
  click, what you were typing is kept and comes back in that field only. A click in the same app drops it, and so does
  one in a menu, or where the input method cannot tell the app clicked, such as an open or save panel (by code). The input method
  tells the field through Accessibility: where it cannot (Accessibility not allowed, or a page that does not tell its
  fields apart), the draft is dropped. WeChat is the exception: its draft comes back to its chat box. So does an app
  built on Chromium that tells Accessibility no field at all, as Lark (not the browsers the input method knows, not
  Teams), with the caret where it was (by code).
- **The last AI result** shows in the magic key's list only in the field it was asked in, told through Accessibility.
  Where the input method can't tell one chat from another, no row shows: WeChat and the other chat apps, and web browsers.
  In Slack it shows only in the chat it was asked in. Without Accessibility, none shows (by code).
- **The result of a background `@agent` task** goes back where it was asked in two apps, Slack and Outlook for Mac. Slack tells
  Accessibility which chat a box belongs to. It is put there only while the box is empty, and never sent. A task asked in a
  thread comes back to that thread. Elsewhere (Slack's search and a message being edited too), and without Accessibility, a
  notification says the task is done (by code; writing to Slack's box from behind was tried in Slack 4.53).
  In Outlook it goes into the email you were writing, at the cursor, also while you are in another app; the signature and the
  quoted text stay as they are. It goes in only while that email is open with the text and the cursor as you left them, and
  only into its body, not the subject. While you type elsewhere in Outlook it waits for a pause; when it can't go in for a
  minute, a notification tells you the result instead, as it does for a task asked in the subject line. Nothing is sent. Putting text in from behind was tried in Outlook 16.118, in an email's
  own window and in the main window. An email you write in the main window is closed as soon as you open another there: the
  result is then only told, so write in the email's own window if you want to read others meanwhile. `⌘Z` takes the result out
  again together with the last words you typed before it; `⇧⌘Z` brings back your words, not the result (it stays in `@tasks`).
  Outlook on the web gets a notification only.
- **Going back to where a background `@agent` task was asked** (a click on it in the menu bar panel, or `⏎` in `@tasks`) works
  from every app, as far as the app lets the input method see. The app comes to the front, then through Accessibility the same
  window, its tab and the text field, when they are still there. In Slack the conversation or thread opens, with the caret in
  its box. In browsers and the other chat apps it stops at the window and its tab: they don't tell whose chat a box belongs to.
  Chrome and Safari then put the caret back into the page's box themselves. Run on screen on 2026-12-26 in Slack (direct
  messages and a thread), Chrome 159, Safari, VS Code and TextEdit, also with the window minimized, hidden or in full screen;
  the other apps by code. When the tab or the window was closed, only the app comes to the front, with whatever it shows. A tab
  is chosen again only where the window is named after it (a browser's tabs) or, inside a page, what holds the text field is (a
  file's tab in VS Code); any other tab is left as it is, so Source Control's message box in VS Code doesn't come back if you
  chose another view in the side bar meanwhile (by code). If Slack's box went to another conversation between typing `@agent`
  and `⏎`, only Slack's window comes to the front. After a restart of the input method the app is left, and in Slack the
  conversation. Without Accessibility only the app comes to the front; a Slack conversation you asked in while the input method
  still had that permission opens too, without the caret being set (by code).
- **The result beside the caret** once you are back at a finished task's place: in every app where AllInOneIME types, when a
  text field has the caret. It shows as soon as Claude Code says the task is done, after a few seconds at most, and not when
  you typed or clicked meanwhile, when a password is asked for, or when the result went back into its Slack box or Outlook email
  by itself or still waits for it. When the input method could tell the Slack chat you asked in, it shows only there. In Outlook it
  shows only in the email you asked in, while that is still open and the input method hasn't restarted; otherwise `@tasks` has the result (`⌘C` copies it). Elsewhere, as
  when a window or file is closed or an app doesn't tell its chats apart, it shows wherever the caret is in that app; nothing
  goes in before you press a key.
  `⏎` and `Tab` put it in the way text from the clipboard history goes in. In a terminal several lines are pasted, so that
  nothing runs by itself. Run on screen on 2026-12-27 in TextEdit, Chrome 159, VS Code and Slack (a direct message and a thread,
  where the result went into its box and no small box showed), and in TextEdit and Slack after a restart of the input method too;
  in Teams (its web page in Chrome) and Lark 8.12.7 with the same chat still open. The other apps by code. In Teams and Lark another
  chat opened meanwhile stays open: the small box shows there. A page that puts another text field in the place of the one you asked in, as a web chat may when you
  open another chat, gets the small box at that field: look where you are before you press `⏎`.
- **The magic key after a deletion.** The magic key opens the list only at the start of a line. Teams does not tell the
  input method that a backspace moved the caret. From 0.7.9 the input method goes by the keys you typed there, so the
  list opens after you delete what you typed (tested in Teams). After ⌥⌫ or ⌘⌫ in such an app the list may not open
  until you type something.
- **The magic key in an empty box.** Some editors keep an invisible character in an empty box; Lark's empty message
  box seems to (Accessibility tells its placeholder and one more character before the caret). An invisible character
  right before the caret (U+200B, U+FEFF or U+2060) counts as nothing, so the list opens there (by code). The limit:
  where an editor keeps such a character after text (after an emoji or a mention, in some editors), the magic key
  typed right there opens the list too.
- **Lark 8.11**, tested on screen on 2026-12-19, signed in: typing, English and punctuation, the magic key after text,
  the paste guard, and clipboard history with Tab worked. The magic key in an empty box and the kept draft did not;
  both are changed by code after that test and not yet tested on screen again. ⏎ on a row was not tested: with
  Accessibility allowed it never reaches any app, and without it Lark is now kept from it as Slack is.
- **The magic key as a key combination.** A key combination works wherever the input method gets keys; in password fields it goes to the app. It replaces the character, which opens the commands at the start of a line in every app and input while no key combination is set (from the code, not tested on screen). When another app uses the same combination and you chose **Use anyway**, that app keeps it outside text fields, except in browsers, Electron apps, Lark, Teams and terminals: the input method can't tell reliably there whether a text field has the focus, so it takes the key.

## How to tell for an app that is not listed

The window features work only where the app shows its text to Accessibility. Accessibility Inspector (in Xcode's
developer tools) shows what an app gives: point it at the messages. Electron apps and Chromium browsers show their text
only once their tree is woken; the input method wakes those two kinds, Teams, and chat apps built like Chrome under a name of their own (Lark), not other web views. Where the
app gives only buttons or nothing, as WeChat and Zoom do, use a screenshot or copied text with ⌃V. Everything in
"Features that work in every app" works there either way.

To report an app that does not work, type `@reportissue` and one short sentence, or use Settings → General → Report an
Issue…. Both draft a report and show it; it is sent to us only when you confirm.
