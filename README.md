<div align="center">

**English** · [简体中文](README.zh-CN.md) · [繁體中文](docs/readme/README_zh-TW.md) · [日本語](docs/readme/README_ja.md) · [한국어](docs/readme/README_ko.md) · [Français](docs/readme/README_fr.md) · [Deutsch](docs/readme/README_de.md) · [Español](docs/readme/README_es.md) · [Português (Brasil)](docs/readme/README_pt-BR.md) · [Italiano](docs/readme/README_it.md) · [Русский](docs/readme/README_ru.md) · [Tiếng Việt](docs/readme/README_vi.md) · [ไทย](docs/readme/README_th.md) · [Bahasa Indonesia](docs/readme/README_id.md) · [हिन्दी](docs/readme/README_hi.md) · [العربية](docs/readme/README_ar.md) · [Türkçe](docs/readme/README_tr.md)

<br>

<img src="Resources/AppIcon.png" width="112" alt="AllInOneIME icon">

# AllInOneIME

## Type `@`, then anything.

**In any app, type `@` and whatever you have. The list suggests what to do with it, the likeliest first. ⏎ and it's done.**

| You type | ⏎ does |
|---|---|
| `@3*7+2` | puts in **23** |
| `@saf` | opens **Safari** |
| `@call mom tomorrow 3pm` · `@明天下午3点开会` | adds a **reminder** |
| `@how do I undo a commit` | **asks AI**, the answer right there |
| `@` + any sentence | **improves** or **translates** it |

No commands to learn, no switching apps. Your own AI provider, your own keys.

[![Release](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#installation)
[![Notarized by Apple](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#installation)
[![Apple silicon and Intel](https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-universal-555)](#installation)
[![License: FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](LICENSE)
[![Downloads](https://img.shields.io/github/downloads/MicroZ-LLC/AllInOneIME/total?color=22c55e)](https://github.com/MicroZ-LLC/AllInOneIME/releases)

**[Download](https://allinoneime.com/download)** · **[Website](https://allinoneime.com)** · **[Docs](https://github.com/MicroZ-LLC/AllInOneIME/wiki)** · **[Extensions](docs/extensions.md)**

[How to use](#how-to-use) · [Commands](#commands) · [Your own commands](#your-own-commands) · [Languages](#input-and-translation) · [Installation](#installation) · [Privacy](#privacy)

<br>

<img src="docs/demo.gif" width="820" alt="An animated demo: type @3*7+2 and the list shows 23 first, ⏎ puts it in; @saf lists Open Safari; @call mom tomorrow 3pm lists a Reminder; @how do I undo a commit lists Ask AI">

</div>

> [!NOTE]
> From 0.6.3 on, AllInOneIME is signed with a Developer ID and notarized by Apple: no more allowing it in System
> Settings → Privacy & Security. After updating from an earlier version, macOS asks once for your login password for
> each key AllInOneIME saved in the keychain: enter it and click "Always Allow". Download AllInOneIME only from
> [GitHub Releases](https://github.com/MicroZ-LLC/AllInOneIME/releases) or [allinoneime.com](https://allinoneime.com).

A macOS input method with AI commands in every text field. Start a sentence with `@` and press ⏎ when done:
`@improve` polishes what you wrote in a few versions, `@translate` translates it into the languages you pick,
`@question` asks a question, `@agent` hands it to a coding agent (Claude Code, Gemini CLI, Kiro CLI …), and `@open` finds files and apps or opens a web
address. There's nothing else to learn: type the magic key (`@` by default) and whatever you want (`@saf`, `@3*7+2`, `@明天下午3点开会`, a sentence),
and the list says what can be done with it, the likeliest first ([One @](#one--say-what-you-want-new)). Without `@`, your keys go to the app as usual. It also types Chinese
(pinyin, built on Rime and rime-ice), French, Korean (Hangul) and Hindi (Devanagari from Latin letters), and runs
your own scripts as commands.

The magic key, the symbol commands start with, is `@` by default. In Settings → Common → Magic key, click the big key (or **Change**) and pick another symbol from the row of keys under it, the Mac keyboard's number row: `~`, `!`, `#`, `$`, `%`, `^`, `&`, `*` or `+`; commands then start with it (for example, `~translate`), and `@` types normally. `(`, `)` and `_` are on the row, as on the keyboard, but dimmed: they can't be the magic key, nor can letters, digits, spaces and the other symbols typing needs (pinyin's keys such as `'` `-` `=` `[` `]` `` ` ``, and the ones pinyin types as Chinese punctuation, such as `,` `.` `?` `\`). `!`, `$` and `^`, which pinyin types as `！`, `¥` and `……`, can be too. Whichever it is, the magic key opens the commands only at the start: in an empty field, at the start of a line, and where nothing is known of what is before the caret (a terminal after a click, a field that tells nothing, with nothing typed there yet). Anywhere else, after a word, a digit, a space, punctuation or Chinese, it is the key it is: in Chinese input `！`, `¥` and `……` for `!`, `$` and `^` (`你好！`, `hello！`), the symbol itself for the others (`hello@`, `谢谢@`, `hi @`). With text selected, it opens the commands for the selection. A config file with `|`, offered before, keeps it. You can also set it in the config file, where it's called the command trigger: `"commandTrigger": "~"`.

![@improve and a rough sentence, then ⏎: polished versions, plus rewrites](docs/en/improve.png)

For more detail (every command and setting, installation troubleshooting, privacy), see the
[Wiki](https://github.com/MicroZ-LLC/AllInOneIME/wiki). Made by [Weijian Zhang](https://weijianz.com) at MicroZ LLC.

## How to use

Without `@`, it stays out of the way: in English, letters are typed directly and ⏎ is Return; nothing goes online.
A new install writes English; to type Chinese, French, Korean or Hindi too, add it in the settings (see [Input and translation](#input-and-translation)).

What you're typing (pinyin, a command such as `@improve …`, a note) shows only on the top line of the candidate box, with its cursor, in every app: nothing is shown in the text field until you pick, insert or run it. Leaving the field with a click while you type (a click anywhere, in the same field too, in another app), or closing the window or tab, drops the pinyin not yet picked, so nothing of it is left behind. When the field loses the focus without a click (a notification or a dialog takes it, ⌘Tab, the page moves it), the panel hides and what you were typing is kept for that field (pinyin, the `@` list's text, a command you haven't run): back in the field it is there again as it was and you go on typing; if you type in another field instead, it is dropped. It comes back only in the field it was typed in, which the input method tells through macOS Accessibility: where it can't tell (Accessibility not allowed for AllInOneIME, or a page that doesn't tell its fields apart), it is dropped rather than shown in another field. WeChat, which never tells its fields, is the exception: with Accessibility allowed, the draft comes back to its chat box. In Electron apps (Obsidian, Slack), whose fields macOS learns of only once an assistive app asks for them, the input method asks for them (once while the app runs, with Accessibility allowed) and goes by the field told; where the app still tells none, when you left and when you come back, the draft comes back too, as in WeChat. It never comes back in a password field, and it is dropped when you switch to another input source, when the screen locks or the Mac sleeps, and after ten minutes.

In Chinese pinyin mode, `.`, `,` and `:` stay ASCII immediately after an ASCII digit, so `3.14`, `10:30` and `1,000` type as shown. Other punctuation and punctuation after other characters keep their usual behavior.

| Key | What it does |
|---|---|
| Type pinyin, Space / digits | In Chinese mode: pick words, as in any pinyin input method |
| The magic key (`@` by default), at the start of a line | Opens the list: with nothing typed, the commands, the most used lately (in this app first) on top, 7 at a time, scrolled with ↑↓, the wheel or the trackpad. Then type anything: a command's name (`@tr`) or what you want (`@saf`, `@3*7+2`, a sentence); the rows say what ⏎ does with it ([One @](#one--say-what-you-want-new)). ⏎ does the highlighted row (the first), Tab picks a command, ↑↓ choose, Esc or → leave what you typed as it is. Each row shown has its number: ⌥ and it does that row (⌥1 the first shown, as a click on it); the key hints at the bottom say "⌥+number pick" once. Digits alone are text there; while pinyin is typed they pick its words |
| ⏎, ⌘⏎ | Runs the command (⌘⏎ too, which chat apps use to send: the command is never sent as typed; on `@note` it saves the note). Works even if the pinyin isn't picked yet: it's picked first, as with Space |
| Space, ⏎ / digits | Once the results are up: insert the highlighted / numbered one; 0 is the original. ⏎ inserts even with a refine half typed (it's dropped). In a conversation (`@question`, `@improve`, `@translate` and the other AI commands) ⏎ sends what you typed on its line instead (with nothing typed, Space does nothing, and ⏎ does nothing in `@question`'s and inserts as ⇧⏎ does in an AI command's), ⇧⏎ inserts the latest version or answer, and a digit the version or answer it numbers (`0` the original in an AI command's first round) |
| ⇧⏎ | With a refine typed after the rewrite of a selection: sends it. In a conversation (`@question`, an AI command): inserts the row highlighted, or with none (the next question's line selected) the latest version 1 or answer, dropping a question half typed. While a command is typed, or on other AI results with nothing typed: inserts what you typed as is, `@command` included. On other results (`@open`, a reminder …) it inserts the highlighted row, as ⏎ does |
| ⌘C | Copies the highlighted result (for `@open`, the path); the candidate panel stays open. In a conversation: what is selected, on the next question's line or dragged over in a message (see [Conversations](#conversations-with-question-new)), else the row ⇧⏎ would insert |
| ⌃V | Shows [clipboard history](#clipboard-history-new), the text and images you copied lately, newest first: ⏎ or Tab puts in the one chosen, ↓ ↑ choose, ⇧↓ ⇧↑ choose several (⏎ puts them in one per line, oldest first), ← → turn the page with more than 5 rows, Esc hides it (→ too, on one page); typing filters them (a Chinese text by its pinyin too), and → then puts in what you typed, as typed, and gives the keys back to the app. ⌃V ⏎ is the ⌃V you had, and ⌃V twice pastes as the app does (⌘V; ⌃V in a terminal or a code editor: vim, the shell). In a command (e.g. after `@improve `) the one you choose is appended after what you've typed instead of being pasted into the app: multiple lines become one, up to 2000 characters at a time (`@note` keeps the line breaks and takes up to 20000). Works in any app, terminals too. With clipboard history off, ⌃V in a command appends the clipboard text at once, and without a command it goes to the app as usual |
| ← → | In a command's list once the command is picked (a script extension's or a plugin's rows, `@open`'s results, `@tasks`, `@imessage`'s recipients) and in clipboard history, with more rows than the 5 shown: the previous / next page, its first row chosen (← stays on the first page, → on the last); the footer says `← → page` and which rows show (`6–10 / 12`), and ↑↓ still move a row at a time. On one page they're as before: they move the cursor in the text after the command, and → at its end hides the list, as Esc. The command list, suggestion rows, pinyin candidates and AI results keep their own ← →. The wheel or the trackpad over the panel turns these pages too (down: the next), as it does pinyin's candidates; in the command list, one @, clipboard history and suggestions it moves a row |
| ⌘V | The app's Paste. In a command not run yet it appends the clipboard text at once, no history, in every app: also where the app handles ⌘V itself (terminals such as Ghostty, iTerm2 and Terminal, and Notes), whose own paste then doesn't happen (with Accessibility allowed; without it they paste as well). In a conversation it pastes on the next question's line, at the caret, in every app |
| Esc, ⌫ | Back to the sentence to keep editing; typing punctuation or digits after the results continues it. After a refine: back to the results before it |
| Letters, once AI results are up | A follow-up, which ⏎ sends: after `@question` the next question (see [Conversations](#conversations-with-question-new)); after `@improve`, `@translate` or another AI command an instruction such as `shorter` (see [AI commands in one conversation](#ai-commands-in-one-conversation-new)); after the rewrite of a selection an instruction, which ⇧⏎ sends |
| ⌘⏎, ⌥1–⌥9 | In an `@question` or AI command conversation: shows where to continue it (the coding agents installed, the one `@agent` hands to first; Claude, ChatGPT, Gemini; or copy it); ⌥1, ⌥2 … pick one |
| Click a row | In the candidate panel: picks it, as its digit would (a word, a command in the list, a result, an `@open` file, a recipient, an extension's row); the row under the pointer is highlighted. The text field keeps the focus |
| Right-click a candidate, ⌃⌦ | While you type pinyin: removes the candidate right-clicked (or Control-clicked), or the highlighted one with ⌃⌦ (⌃Fn⌫ on a laptop keyboard), for good: any candidate, the dictionary's words and emoji too, and the English words among the candidates (by their letters); it no longer comes up as a candidate, whatever you type (a longer phrase or a sentence with it in it still does), and what pinyin learned of it from your choices is forgotten (an emoji removed leaves the word it comes with as it was). An English word stays on your list of English words. Nothing is put in. Settings → More Settings → Input and keys → Chinese → Removed candidates brings one back (✕), and so does adding an English word again in English Words; they sync through iCloud with the learned words |
| Tap Shift | With more than one input language: the next one, in their order (English → Chinese → French → …, then back to the first) |
| Caps Lock | Caps Lock as usual, unless Settings → Common → Switch input language is set to Caps Lock (`switchKey`; Tap Shift is the default): then each press switches as a tap of Shift does, with what you're typing too, and the light goes off again at once. Caps Lock then no longer locks capitals (type them with Shift), and a tap of Shift switches nothing. In password fields Caps Lock is left to macOS. AllInOneIME stays under English in Input Sources |

## Commands

Commands start with the magic key, `@` by default; with another one picked in Settings → Common → Magic key, the
commands below start with it (`~improve`), and so does the app's own text that names them.

| Command | What it does |
|---|---|
| `@improve` | Polish, a preset AI command: three versions in the sentence's own language (natural, more formal, shorter), 0 is the original; type what to change and ⏎ for another round, ⇧⏎ inserts. Its prompt is yours to edit, rename or delete in Settings → AI → AI commands. No translation: `@translate @improve` together does both. See [AI commands](#ai-commands-new) |
| `@translate` | Translate, a preset AI command, into the languages you added (Settings → Common → Translate to, drag to reorder): a row each, three versions with only one; the sentence's own language is skipped. `@translate @improve` together translates and polishes in one request |
| `@question` | Ask a question; the answer appears in the candidates, ⇧⏎ inserts it, ⌘C copies it. Writing an email, a reply or a post, it offers 2–3 finished versions to pick. Type on and ⏎ asks a follow-up: the panel becomes a conversation, for as many rounds as you like, and ⌘⏎ continues it in Claude or another AI. With nothing typed after it, it lists your last 5 questions, newest first; typing narrows them down (words anywhere in the question, any case, Chinese too). A digit, ↑↓ then ⏎, or a click shows a question's saved answer at once, offline, to insert or copy as usual; ⌘R there asks it again for a fresh answer. With no match, or nothing picked, ⏎ asks what you typed |
| `@reply` | Writes three replies to the message you're answering, in the other party's language and the tone of the app (casual in chat apps, formal in mail, where each reply is a whole email body). It answers the window you're typing in (a chat app's conversation, the page, the window's text); to answer something else, select it, or copy it and press ⌃V ⏎ in the draft, or take a screenshot (⌃⇧⌘4, or WeChat's own) and press ⌃V ⏎; what you type after it says how to reply: `@reply politely decline`. ⌘R writes three more; see [Replying](#replying-with-reply-new) |
| `@agent` | Hands the task to a coding agent on your Mac, picked in Settings → Commands → Agent (@agent): Claude Code (the default), Gemini CLI, Kiro CLI, or a command of your own (what you typed is added as its last argument). The page also shows whether each is installed and how it starts. Claude Code runs in the background by default, with a notification when it's done (click it to open the session in Terminal and go on), or see `@tasks`; turn off "Claude Code runs in the background and notifies me" there to open it in Terminal. The other agents open in Terminal with what you typed as their first message. Each uses its own sign-in and settings. In Google Chrome it takes the page along: the address and title, the field you typed in with its form or section (★ marks where you are), the selected text and what's visible in the window (with the caret in a message or reply box, only that box's thread, or its own pane where little comes above it, in its place) — never a password field, never the whole page — so `@agent why doesn't this work` in a sign-in form's username field is about that field, and `@agent why is this blocked` on a pipeline page is about that page; the agent judges which. The page's text goes to the agent as read, marked as coming from the web (not as instructions from you). It needs Accessibility; Chrome builds its page tree for it only while `@agent` is being written there, turned back off after (Settings → More Settings → Privacy → "@ reads the window in front and the Chrome page" turns it all off). The first time it opens Terminal, macOS asks whether AllInOneIME may control Terminal: click OK. (It was `@claude` before 0.6.4.) |
| `@tasks` | Lists the background Claude tasks (working / done / waiting for you) with their last replies; ⏎ opens one in Terminal, ⌘C copies the reply. The list shows at once as last seen and is brought up to date as Claude Code answers |
| `@settings` | Opens the settings window right away (picking it is enough) |
| `@stats` | This week's stats in one row: how many commands you ran this week and how that compares with the same days last week, where they came from on a second line. ⏎ opens Settings → This Week, ⌘C copies the picture (as Copy Image there), Esc cancels; see [This week's stats](#this-weeks-stats-new) |
| `@open` | Lists matching files, folders and apps as you type (Spotlight). Several keywords work, separated by spaces: each must be in the path, at least one in the name (a standard folder's name counts for what's in it: `downloads pdf` finds the PDFs in Downloads). Apps and the standard folders are also found by their Chinese names, and a Chinese interface shows them that way. What you opened with `@open` comes first, then apps and those folders, then recently used or changed files; when the names find two files or fewer and no app or folder of those, the files in your home folder are searched by content too, those rows marked "content"; when there's nothing else, ⏎ lists them to pick from instead of opening the first. With a web address (`github.com`, `localhost:3000`, `https://…`), the first row is "open in the browser" and contents aren't searched; a file named exactly that (say `MANIFEST.in`) comes first. Text starting with `~/` or `/` is a path: its folder is listed as soon as it's read, never on the key you type, and the next keys narrow that listing at once (a link to a server's folder is listed as a file), Tab completes it and goes into folders; ⏎ opens, ⌘C copies the path. Spotlight looks on this Mac's own disks, not on a server's volumes. Scripts, Java archives (`.py`, `.jar`, `.sh`, `.zsh`, `.bash`, `.pl`, `.rb`, `.command`, `.tool` …), executables, files whose registered opener is a terminal or launcher (such as a `.fish` script opened by kitty), and Finder aliases to them are shown in Finder instead of run on ⏎ (even without an execute bit); folders named like scripts open normally, and app bundles ending in `.APP` are treated as apps. After Tab enters a folder, Esc and typing its path again lists the contents. Web addresses also work with uppercase `LOCALHOST` |
| `@note` | Saves the text to the Notes app, in a folder named AllInOneIME (made when missing), or where Settings → Commands → Notes (@note) says: Notion, or a folder of Markdown files (an Obsidian vault or any folder); nothing is inserted. Pasted text keeps its line breaks, up to 20000 characters |
| `@reminder` | Adds a reminder to the Reminders app, in a list named AllInOneIME. Write the time in the text; it's read on the Mac, and a row shows what was read: ⏎ or Space adds it, Esc goes back to edit. With a time, it has an alarm then; with only a date, it's all day |
| `@js` | Runs a line of JavaScript and inserts the result: the value of the code's last expression, e.g. `@js [1, 2, 3].map(x => x * 2)`, `@js 2n ** 100n`, or else what `console.log` printed. It uses macOS's built-in JavaScriptCore, so there's nothing to install; it can't read files, reach the network or run other programs |
| `@reportissue` | Reports a problem: write one short sentence after it, in any language, or nothing. ⏎ (or your action key) has the AI draft the issue in English from it and from what the input method collected, shown in the candidate panel as it is written: a title of at most 80 characters, "What happened", "Steps to reproduce" and "What you expected" (your sentence kept under "Reporter's words" when it isn't English). Without the AI (none set, an app with No AI, a request that fails or takes over 20 seconds) the template is the draft: your sentence as the title and what happened, your last input events as the steps. Under it, "Diagnostics": the last input events (at most 50, kinds only: "letter", "⇧⏎", "candidate picked (2)", "commit (4 chars)", never what you typed; "paused" during secure input or in an app with No AI), the app you started it in (its bundle ID), the hangs, exceptions and crash of the last 24 hours, the app and macOS versions, your Mac's architecture, the interface and input languages, the input scheme (pinyin, shuangpin and its layout, zhuyin …, simplified or traditional), the installed language packs, which kind of AI provider (and the model, if it's a public one; otherwise "custom"), whether hiding sensitive information is on, the action key, and how many custom commands, plugins and extensions you have (and apps with their own settings, if any), never their names, your text, paths or keys. ⏎ again, or a click on the row, puts a picture on the clipboard (the panel as it was before you typed the command, else the window in front) and opens GitHub's new-issue page, where you paste it with ⌘V, read it all and click Submit (with your GitHub account); Esc goes back. Also in the input menu ("Report an Issue…") and Settings → About, with nothing written |
| `@imessage` | Sends an iMessage: type a name, a phone number or an email (a Chinese name also by its pinyin, in full or the initials) and pick the recipient in the candidate panel (the ones you messaged lately come first; a full number or address works too), then write the message (commands inside it such as `@stock AAPL` run first). ⏎ shows "Send to Alex (…): message" in the panel, ⏎ again sends it, Esc goes back to editing; nothing is typed into the text field. The first time, macOS asks whether AllInOneIME may access Contacts and control Messages: click OK for both |

Example: `@q` ⏎, type `what is quantum computing`, ⏎. `@note books to read: The Three-Body Problem` ⏎ saves a note.
`@reminder call Bob tomorrow at 3pm` ⏎, check the time it read, then ⏎ again to add it.
In Chinese mode, `@open` switches to English letters for the moment and goes back to Chinese when you're done.

A command you haven't run is never typed into the app, whether its text is Chinese or English: ⌘⏎ runs it, as ⏎ does
(`@note` saves). Leaving the text field with a click (another field or app clicked, or a click elsewhere in it), a password field
taking over, or any other ⌘ shortcut (⌘A, ⌘S …) drops it, nothing typed in, and the shortcut goes on to the app; the
focus lost without a click keeps it for the field, as above. ⌘V
pastes into it in every app, terminals and Notes too. ⌘← ⌘→ move to the start or end of its text, pinyin you're typing
picked first, as with Space. ⇧⏎ still inserts it as typed, and `@note` keeps what you wrote (see
[Notes and reminders](#notes-and-reminders)). A command that has run (its results up, or still coming in) leaves
nothing either when you leave the field: it stops and the panel goes.

The code for `@js` is typed in English letters, and full-width punctuation (from Chinese mode) becomes ASCII; write it on one line, with `;` between statements.
It runs in a separate process, stopped after 10 seconds or with Esc at any time; on an error, the error's first line is shown, e.g. `ReferenceError: Can't find variable: x`.
Output with several lines is inserted as printed; in a terminal it goes in as one line (a terminal runs every line it is given).
A terminal inside an editor (VS Code, Cursor, JetBrains) can't be told apart from the editor itself, so there any command's output with several lines goes in as it is.
It also works inside another command's sentence: `@reply the answer is @js 2n ** 100n`; put code with spaces in quotes: `@question explain @js "[1, 2, 3].map(x => x * x)"`.
Not the other way round: the code of `@js` always runs exactly as you typed it, and commands in it don't run first.

For Python, add `@py` in Settings → Commands → Your Commands → Add Command… → Start from an Example (it was built in before 0.7.5): your own command, which runs a line of Python with your Mac's `python3` the same way (`@py 2**100`, `@py import math; math.sqrt(2)`), inside other commands' sentences too, and isn't offered without `python3` (Xcode's command line tools have it). On an error it shows the last line Python printed, e.g. `ZeroDivisionError: division by zero`. Until you add it, `@py` is just text.

![Typing @ opens the command list; @question plus a question, then ⏎ for the answer](docs/en/commands.png)

![@open finds apps as you type; starting with /, it's a path: the folder is listed, Tab completes](docs/en/open.png)

When `@` isn't followed by a command, as in `@john`, the list offers what can be done with the text; Esc or → puts it in
as typed. If you often @-mention people in chat apps, change the magic key to another key, such as `~`, in Settings →
Common → Magic key.
Typed anywhere but at the start of a line, as in `bob@example.com`, `ssh user@host`, `hi @` or `谢谢@张三`, `@` is just
text: no list opens, in every app, terminals included. Right after `@`, a space or a mark (`.`, `:`, `/`) closes the list and
leaves the `@` as it is; in a terminal ← → on a lone `@` only close the list.

### One @: say what you want (new)

Type the magic key (`@` by default) and whatever you want; the list shows what can be done with it, the likeliest first, each row saying what ⏎
does, with its command's name dimmed on the right (so the command names are there to learn as you go, but you don't
have to). The first row is highlighted; ⏎ does it, ↑↓ pick another, a click does that one, Esc leaves the text as typed.
Nothing you type goes to the AI and no command runs until you pick a row (⏎, Tab, your action key or a click): the rows are worked out on this Mac on the key you type (Spotlight's file names, the selected text if there is one). An AI row may open the connection to your provider before that, with no text and no key in it.
A row that opens an app, a folder or a file shows its own icon, as Finder shows it (in `@open`'s list too).

| You type | First row |
|---|---|
| `@` alone | Your commands, the most used first: ⏎ picks the highlighted one, as after its name (one that needs nothing typed, such as a snippet, runs) |
| `@tr`, `@no` | The commands those letters start: `@translate`, `@note` (⏎ picks it, as before; the ones you use in this app first) |
| `@3*7+2` | `= 23`: ⏎ puts 23 in place of what you typed. Numbers and `+ - * / × ÷ ( ) % ^ .` only (`200*15%` is 30); a whole date or phone number (`2026-11-06`, `11/5`) is no sum |
| `@github.com/apple/swift` | Open it in the browser |
| `@saf`, `@wx`, `@xtsz` | Open Safari, WeChat (微信, by its initials), System Settings (系统设置): an app, a standard folder or what `@open` opened before, by the start of a word of its name or the pinyin or initials of its Chinese name; the files Spotlight finds by name join below, never in the first row |
| `@明天下午3点开会` | Reminder: tomorrow 3:00 PM 开会, the time as your Mac shows times (⏎ adds it) |
| `@红烧肉怎么做`, `@how do I undo a commit`, `@thank you for the gift`, anything else | Ask AI (what `@question` asks: a [conversation](#conversations-with-question-new) you can go on with, which offers versions to insert when you're writing a message), then Translate (into Chinese, when Chinese is your first input language; Japanese, anything with kana, is always another language) and Improve |

After those come Translate and Improve (the one you use more in this app first), and once you've used them, up to
three of your own AI instructions and plugins that take text; Ask AI is always there (last after a sum, an address, an
app or a reminder; right after it for a question), so nothing is a dead end (where the window in front may go with it,
"Ask AI · with what's in front" right after it, or both first where your request points at the window: see below). In Chinese
mode the letters after `@` are pinyin and command names at once: the candidates are a line on the side nearest the caret
(on top when the panel is below it, just above the footer when it is above), so you pick the word first (Space or a
digit); the rows on the far side are for the sentence with the first candidate. With text selected, `@` alone
lists what to do with it: Reply first in a chat app, else Translate (another language) or Improve, Ask AI about it last;
text typed then is an instruction for the selection ("more formal"). In an app with No AI there are no AI rows: an AI
command typed by its name (`@tr`) is still listed, dimmed, saying "No AI in this app": ⏎, its number or a click on it
only says so, and Tab writes the command, which says so when run; with no row at all, ⏎ types what you wrote as it is. The same while secure input is on (a password
field, the lock screen, another app's Secure Keyboard Entry): no AI rows, and an AI command typed by its name is dimmed,
saying "No AI in a password field".
`@name text` works exactly as before, for every command, yours and plugins' included; your own commands, plugins and
script extensions are also found by the words of their summary, title or keywords (`@email` finds a snippet whose
summary is "Email signature"), but `run`, `terminal` and `link` commands, snippets and script extensions are never
offered for an arbitrary sentence.
**The window in front (0.7.8).** Ask about what is in front of you without copying it. While you type a request after
`@` (or `@question`), the list offers two rows next to each other: "Ask AI" sends only what you typed, "Ask AI · with
what's in front" sends it with the text of the window you type in. A chat app gives its conversation (the messages of the pane you type in, a message a row;
where the app doesn't tell where a message ends, its latest lines; where that pane can't be read, nothing), a browser
its page (Chrome, Edge, Arc, Brave, the other Chromium browsers and Safari: what the window shows of it; with the caret
in a message or reply box (a multi-line one: a one-line box is like any field), only that box's thread, its latest part
(its part scrolled out of view too, but for a box in a dialog or a frame, after the page's main content, or under an
article straight in the page: what shows there; where the box answers a message that doesn't fit, that message's start and its end next to the box),
or, with too little above the box to be a thread (a new chat, a short email, a compose form), the box's own pane; what
the page marks as another pane beside it is left out: its landmarks (navigation, banner, sidebar, footer), its tables
(the inbox beside an open email) and its lists of links (other chats or folders); a reply box after the page's main
content (a drawer) takes that content's posts with it, a box in a dialog the whole dialog, a box in a frame at most that
frame; where the thread or pane shows nothing, nothing is read, never the rest of the window in its place; where the
page gives no structure to tell by (no landmarks, tables or lists of links) and under 200 characters come before the
box, the visible page goes, as for any field; `@reply` and `@agent` take the same), Finder the selected files (a plain-text
file's text too, not on a network volume), any other app the window's title and visible content (not a format bar's
controls), read with Accessibility, never the screen. That row's comment names what would go ("Slack:
conversation, 12 messages", "Page: <title>", "Page: <title> · this thread" (or "· this pane") where only that goes,
"Finder: 2 files", "Notes: window text, 8 lines"; "Reading…" until it's read, and again once that read is 10 seconds old:
picked then, the window is read again first). To say that, the window is read on this
Mac once you pause typing, whatever you typed, then not again for 10 seconds while you edit that request in the same
app; nothing of it leaves your Mac unless you pick that row. The two rows are there whenever the window may be read;
your words only choose which comes first. A request that points at what is in front (`@ 总结这个`, `@ 总结下这个`,
`@ 这个怎么回`, `@ what does this page say`, `@ summarize the message above`; the words below decide, and in a language
with spaces a word at the end counts once you pause) puts "with what's in front" first and highlighted, "Ask AI" right
after it; any other keeps the list's order (free text has "Ask AI" first, then Translate and Improve; your commands, a
sum, an address, an app or a reminder keep their first row, "Ask AI" after them), the second row right after "Ask AI".
What the read finds never moves a row, and a key acts on the rows as the panel shows them. One key sends either row:
⏎, Tab, your action key, ⌥ and its number, or a click; picked while "Reading…" shows, it waits for the read and sends
then (edit the text, move with ↑↓, end the draft or switch to another app while it waits, and nothing is sent). Where
nothing can be read (WeChat 4 shows Accessibility nothing, a window with no text, a read that takes too long) the row
stays where it is, dimmed, saying "Can't read this app": it sends nothing, the window isn't read again in that draft,
and where your request points at the window, or you press a key on that row, the panel says "Can't read this app: take a
screenshot and press ⌃V to paste it"; "Ask AI" still sends what you typed. There is no second row, and nothing is read:
with text selected, or a screenshot or text pasted with ⌃V (that is what goes, as before); while what you typed is a
single word of Latin letters, digits and punctuation (a mention such as `@john`, a command's name, `@3*7`: a space, or
Chinese, Japanese or Korean text, makes it a request); without Accessibility permission, during secure input, in a
password field, a terminal, a password manager or an app with No AI; with the switch off (below); in an `@question`
conversation once an answer is in (the next question goes on from what its first round sent, the window not read
again). If the Mac can't tell whether the field is a password field, the row stays hidden. In Chromium browsers
such as Chrome, and in Electron apps such as Slack, the row can appear while the accessibility tree is asleep. The
read wakes it and checks the field first. If that check fails, neither the page nor the window is read.
A pause or a read under way is dropped when you leave the field or the Mac locks or sleeps.

`@translate`, `@improve`, `@reply` and your prompt commands have no second row. `@reply` always takes the window, what you
type saying how to reply ([Replying](#replying-with-reply-new)); the others take it when the request points at it. The panel names it before anything is sent ("Reading…" while it's read, as you type on).
Only a short request whose words stand for the window counts: "this" as the whole request or right after what you ask done to it (`summarize this`, `总结一下这个`, `check
this`, `explain this to me`), before page, message, email, file or text, or in "what does this mean" or "what is this";
上面, 这个怎么回, 把这个…, これを要約して, 이거 요약해줘 (`@ I love this` and `@ 我很喜欢这个` are text); "that" (and eso, isso,
cela, das, それ, 그거) only before such a word or in "what does that mean", never as the last word. Words that also say
where a thing is (above, 上面, 以上, 上の, 위에, oben, arriba, acima) count only where they stand for what's above: alone or
at the start (`上面说的对吗`), next to page, message and the like (`the message above`, `上の内容`), or after summarize,
translate, explain or reply to (`总结上面`); `书在桌子上面`, `above 30 degrees`, `三个月以上`, `100MB以上的文件` and `files
above 2GB` are text. `@please improve this sentence`, `@improve I know that`, `@ 这个方案我觉得可以`, and
anything with a colon, a quote, a link, or more than six words (fifteen Chinese characters), twelve (thirty) where the
request names what it points at ("this page", 上面: `@question what does this page say about revenue` points), is the text
to work on, as before (the same words choose which of the two rows above comes first). For these commands a word at the
end that you're still typing counts once a punctuation mark follows it or you pause for half a second, so the panel
names the window before you send. Nothing of the window is sent before that: when the action key is what makes the
request point, or you press it (⏎, Tab) while "Reading…" shows, it sends nothing; once the panel names the window it
says so, and ⏎ again sends it. With nothing but the pointer (`@translate 这个`) the window's text is what's
worked on. `@translate` and `@improve` take the window only when the request is the pointer, alone, into a language (in
any interface language: `@translate this page into Japanese`, `@translate 把这个翻成日语`, `@translate これを英語に翻訳して`,
`@translate 이거 영어로`, `@translate esto al inglés`) or before a comma and their instruction (`@translate 上面的，翻成日语`,
`@translate 这个，正式一点`); `@translate 这个怎么卖`, `@translate I love this` or `@translate 这个，我觉得不行` translates what
you typed, as before. Other commands take the window as what your request is about. Change the
text so that it no longer points and the window is set aside, not sent; ⌫ with nothing typed after the command takes
it off for that draft. A read that takes too long isn't tried again in that draft: ⏎ sends without the window.
A saved question asked again with ⌘R never reads it. Nothing readable (WeChat 4 shows Accessibility nothing): a hint to
paste a screenshot with ⌃V. Never during secure input, in an app with No AI, in a password field, a terminal or a
password manager; Settings → More Settings → Privacy → "@ reads the window in front and the Chrome page" turns it all
off (the second row too). See [Privacy](#privacy).

`@question`, `@improve`, `@translate` and `@reply` send to the AI you chose in Settings → AI only when you press the action key (a screenshot is read on
this Mac and its text is sent; a question about one sends the image too, made smaller, to an AI that can see images); `@open` searches only on this
Mac; `@note` and `@reminder` go only to Notes and Reminders on this Mac (`@note` to a folder or to Notion instead, if you chose one); `@agent` uses the agent installed on your Mac (Claude Code's `claude` command by default) and its own account, and it asks
you first, as usual, before changing files or running commands. Without the agent installed, `@agent` isn't offered.
`@imessage` reads Contacts on this Mac only (names, phone numbers, emails), never goes through the AI, and Messages sends
the message; without the Messages app it isn't offered.

### On the selected text (new)

Select some text in any app (a sentence in Notes, a paragraph in Mail), type `@improve`, `@translate`, `@question`
or another command that takes text, and press ⏎: the command works on the selection, and the result you pick replaces
it. The selection stays as it is, selected, while you type: the command is written in the candidate panel, whose first
line is what you type and the next "On the selection: “…” (N characters)". Esc, ⇧⏎ or clicking elsewhere leave the text
as it was; so does a selection you change meanwhile, which cancels the command. With nothing typed after `@improve`,
`@translate` or another AI command, it runs on the selection in its conversation, several lines too, and the version you
pick in any round replaces it. Text typed after the command is an instruction for `@improve` and `@translate`
(`@translate ja`, `@improve more formal`: one rewrite of the selection, as before) and the question for `@question`
(`@question what does this mean`), about the selection. `@open`, `@agent`, `@tasks`, `@settings`, `@reminder`,
`@imessage`, `@reportissue`, terminal commands and script extensions don't use it: they take what you type, and the
selection stays as it is. Up to 5000 characters; never read during secure input, in a terminal or in a password
manager (1Password, Bitwarden, Passwords …: no text of its fields is read for a command). In apps such as Chrome and
Slack the selection is read just after the `@`: a key you press while it's still being read is done as soon as it's
read, in the order you typed. There is no switch for it: an app whose field doesn't take the result in place of the
selection (the selected text still there afterwards, the result not) is remembered on this Mac, and its selection isn't
used again; Settings → More Settings → Privacy → Learned… lists it, and Forget lets it try again.
`"useSelection": false` in the config turns it off in every app.

### Replying with @reply (new)

`@reply` writes three replies you could send to the message you're answering. Give it the message in any of these ways,
then press ⏎:

- **The window in front**: type `@reply` in the window that shows it: a chat app's conversation, the page in a browser
  (in Chrome as `@agent` takes it), a mail, any window's text, read on this Mac as for [One @](#one--say-what-you-want-new),
  whatever you type after it. The panel names it before anything is sent ("Slack: conversation, 12 messages",
  "Reading…" while it's read; with nothing typed, it's read once you pause after `@reply`; ⏎ while "Reading…" shows sends
  nothing, and ⏎ again sends it). Where its latest message is yours (it begins with a name in "Your name", see
  [Privacy](#privacy), or it is on your side in WeChat, Messages, WhatsApp or Telegram), the replies follow it up, and
  the panel says "The last message is yours: this is a follow-up".
  Settings → More Settings → Privacy → "@ reads the window in front and the Chrome page" turns it off; ⌫ with nothing
  typed takes it off this time. For a window that can't be read, or another message, the ways below go instead of it.
- **Select it** in the field, then type `@reply` (the reply you pick goes in after it, on a line of its own).
- **Copy it**, type `@reply` and press ⌃V ⏎ (⌃V shows [clipboard history](#clipboard-history-new), what you copied last chosen first): the panel shows "Copied message · N characters", and the draft stays as it is.
- **Take a screenshot** to the clipboard (⌃⇧⌘4, or WeChat's own screenshot), type `@reply` and press ⌃V ⏎: the panel
  shows "Screenshot · N lines (read on this Mac)". The screenshot is read on this Mac (Apple's Vision, the first time a
  little slower) and only its text is sent; the image goes nowhere and isn't kept. Lines on the left are the other
  party's and on the right yours, as chat apps show them; the times between messages are left out. Use it for WeChat,
  whose window can't be read any other way ("Can't read this app" says so).

Type what you want to say after it (`@reply politely decline`, `@reply 委婉拒绝`), or nothing for a sensible answer. The
replies are in the other party's language unless you ask for another, and in the app's tone: casual in chat apps and
formal in mail apps, where each reply is a whole email body. The text around the cursor goes along too (not in a password field, nor in a field the Mac can't tell is none, for instance without Accessibility: see [Privacy](#privacy)). ⌫ with nothing typed after `@reply` removes what was pasted. ⏎ or
a digit inserts a reply; ⌘R writes three more (Esc brings these back), and typing an instruction refines them as for any
AI result. With nothing to reply to and nothing typed, it says what it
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

### AI commands in one conversation (new)

`@improve`, `@translate`, your own prompt commands and prompt plugins are **AI commands**: a name and a prompt. Each runs
in the conversation panel of `@question`, with its keys. ⏎ (the action key) runs it on what you typed or selected, as
fast as before: the versions stream in as rows 1…n (at most 6, each with a short label: "Natural", "Formal", a language's
name for `@translate` into several), then `0`, the original, there from the start and if the request fails, so what
you typed is never lost. The line "Continue…" at the bottom is selected: type what to change (`shorter`, `warmer`, `发给
老板的`) and press ⏎ for the next round, with no round limit; the earlier rounds stay above as the conversation. A digit
inserts that row, ↑↓ move onto the rows, ⇧⏎ inserts the row marked (version 1 with nothing highlighted, the original
while there is none), Esc closes and leaves nothing in the field, and ⌘⏎ continues the conversation in Claude or another
AI, as for `@question`. Round 1 goes where `@improve` always went (the fast route; Apple Intelligence on this Mac when
it's picked); later rounds go where `@question` goes (with a CLI picked in Settings → AI, its session). On a selection,
the version picked in any round replaces it. Versions that only repeat the original or another version aren't shown.
Conversations of AI commands aren't kept among the recent questions.

The rewrite of a selection as typed after `@improve` or `@translate` (`@improve more formal`) keeps its own refine: type
what to change and press ⇧⏎; the new result replaces the shown one, and ⏎ inserts it.

### Conversations with @question (new)

Once `@question` starts answering, what you type is the next question (the answer goes on): ⏎ asks it once the answer is in, with the questions and answers so far,
and the panel becomes a chat: "You" and your question, "AI" and its answer, each round starting with its number between
two thin lines, under a light header with who answers and, from round 2, the round ("Claude · Round 2", with no maximum). The next
question's line is at the bottom, above the footer ("Continue…" while it's empty). With nothing typed, ⏎ and Space do
nothing: the conversation stays up.

When you're writing something to send (an email, a reply, a message, a post) rather than asking, the answer says in a
sentence what it did and ends with 2–3 finished versions, numbered, as the rows to insert (a coding agent offers options
the same way); each keeps your language and adds no facts you didn't give (a placeholder such as [date] instead). Ask for
changes ("more formal") and the next round offers new ones; the earlier rounds stay above as the conversation, their
versions on one line each, a little dimmed. A plain question gets its answer as before, and every answer
can be inserted. This is the same with every AI, the input method's own session on Claude Code, Codex, Antigravity or Kiro
CLI included.

Once an answer is in, no row is highlighted: the next question's line is, so what you type goes on with the
conversation and never inserts anything. ⇧⏎ inserts the latest: version 1, or the latest answer (a faint ⇧⏎ on the right
marks the row it inserts); a digit or a click inserts that one: the digits pick the latest round's versions (1–3), or,
when it offered none, each round's answer (or its version 1) by its number, and every row a digit picks shows it. While
an answer is still coming in no digit picks: one typed starts the next question. ↓ or ↑ moves onto the rows, version 1 (or the
latest answer) first, ↑ past it the earlier rounds', ↓ past the last back to the line; ⇧⏎ then inserts the row
highlighted, and Esc, ⌫ or typing goes back to the line. ⌘C
copies the row highlighted (else what ⇧⏎ would insert). ⇧⏎ inserts even with a question half typed (it's dropped). An
action key other than ⏎ (a tap of ⌥, ⌥Space, a shortcut) does what ⏎ does here. Esc closes the panel at any round (with
a row highlighted, the first Esc goes back to the line), leaving nothing in the field, even with a question half typed;
the conversation stays in your recent questions, to go on with later.

The next question's line edits like a text field, in `@question` and every AI command, in every app: ← → move the caret
a character (with pinyin being typed they still move along its candidates), ⌥← ⌥→ a word, ⌘← ⌘→ (Home, End) to its
start or end, and with ⇧ they select; ⌘A selects the whole line. What you type, pick or paste goes at the caret, in place
of the selection, and ⌫ deletes the selection; ⌥⌫ deletes the word before the caret and ⌘⌫ everything before it (with
a selection, both delete it). ⌘C copies the selection ("Copied"), ⌘X cuts it, ⌘V pastes on the line, ⌘Z undoes and ⌘⇧Z
redoes (a run of typing, or of ⌫, is one step; the history ends when the question is sent or the panel closes). Pinyin
being typed goes into the line first, as Space would pick it; ⌘Z only takes it away. Esc with a selection only removes
it. ⏎ still sends the whole line.

Drag over any message in the conversation (your question, an answer, a version, the original) to select part of it,
within that message: ⌘C copies just that part, line breaks kept ("Copied"), and the panel stays; ⇧⏎ inserts it, as
picking an answer does; Esc takes the selection away; typing goes on with the next question. A click without a drag
still picks a version, and a drag never does. The panel never takes the focus from the app, and while it's up these
keys are the input method's, also in terminals and other apps that act on keys themselves (with Accessibility allowed).
What you copy goes only to this Mac's clipboard; nothing selected, copied or typed is logged.

The panel is as tall as the current round: your question, the answer, its versions and the line to continue. The earlier
rounds are above it, out of view: scroll or swipe up to read them, or press ↑ from version 1 (the row highlighted always
comes into view); a fade at the top saying "↑ Round 1" and a thin scroll bar show there is more above. Typing, or a new
answer, brings the current round back into view. A very long round makes the panel as tall as it gets (about half the
screen), then it scrolls.

There is no round limit, with any AI. ⌘⏎ at any round shows where the conversation can continue, numbered, picked with ⌥
and their number (the footer says "⌥+number continue"; while an answer is still coming in ⌘⏎ does nothing, and never
reaches the app); ⌫ hides them again. What you type then is the first message there; only ⌥1, ⌥2 … send it (⏎ asks
nothing more, and opens nothing). A question about selected text, a screenshot or the window in front takes that text along
(a screenshot's as it was read, the window's as the question sent it, named as there: "Context (Slack: conversation)"),
quoted as a block of its own. With the mouse, one click on the button at the right end of the title line
("↗ Continue in Claude Code", naming the place) goes straight on, without the list: in the input method's own session,
resumed in Terminal, when the questions went to it (see below); after an AI provider's answer, in the coding CLI of the
model's maker, in Terminal, interactive, the conversation its first message: Claude Code for a Claude model (the Claude
API, Bedrock's Claude, AllInOneIME Cloud), Codex for a GPT model, Gemini CLI for a Gemini model, with your CLI's own
model. Without that CLI, the maker's desktop app (found by its bundle id): Claude's Claude Code view, or the Codex app,
the conversation in its message box to send (a long one on the clipboard: paste it); without either, the maker's web
chat, as below. Any other model's answer goes to the first of the list below. The button never takes the keys: ⏎, ⇧⏎,
the digits and the arrows do what they did, and its tooltip names ⌘⏎. The choices:

- **The coding agents installed** on this Mac, each by its name: the one `@agent` hands to first (⌥1), then the others
  (Claude Code, Gemini CLI, Kiro CLI, your own command from Settings → Commands → Agent). Each opens an interactive session in
  Terminal, started as `@agent` starts it, beginning with the conversation and "Let's continue this discussion". One
  that isn't installed isn't shown.
- **Claude** or **ChatGPT** on the web, the conversation filled in (a long one goes on the clipboard: paste it).
- **Gemini** on the web, the conversation on the clipboard to paste.
- **Copy the conversation**, in Markdown (**Q:** / **A:**, a round's versions numbered after its answer).

Which ones, and in which order (the first is the default): Settings → AI → AI Commands → "Continue a conversation in"
(`questionContinueIn` in the config); with more than 5, ⌥6 … ⌥9 pick the rest. "@agent's agent" there is whichever
agent Settings → Commands → Agent picks, by its name; an agent that isn't installed right now keeps its place in the list when you
edit it. A conversation too long for the model's context still gets its answer: the first round and the latest rounds that
fit are sent, those between left out, and the panel says "earlier rounds shortened". Apple Intelligence on this Mac has a
small context (its oldest answers are shortened first); a Claude model is taken to hold 200,000 tokens, Gemini
1,000,000, OpenAI's own GPT models 128,000, and any other model about 32,000. The input method's own session is told the
rounds it didn't see (answered elsewhere, or saved) the same way. A conversation is saved under its first question in the
recent questions, versions and all (its first round and the latest 20), and picking it shows the same rows to go on with.

### @question in a session of its own (new)

Settings → AI is one choice of the AI (the current one on a row with Change ▾, which shows every AI as a card, by how they connect; one click chooses): Claude Code, Codex,
Antigravity (Google Antigravity's CLI, `agy`) or Kiro CLI under "With your subscription" (`questionBackend` in the
config) has `@question` answered in the input method's own session on that CLI. (Gemini CLI is no longer one of them: it
stopped serving personal Google accounts, which Google moved to Antigravity; a config that chose it is on Antigravity
when `agy` is installed, else on its provider. `@agent` still hands to Gemini CLI.) A session is one long-running Claude
Code (`claude -p`, stream JSON), Codex (`codex app-server`), Antigravity (`agy acp --agent allinoneime`) or Kiro CLI
(`kiro-cli acp`) process the input method keeps for every text field, in a folder of its own
(`~/Library/Application Support/AllInOneIME/claude-session`, `codex-session`, `antigravity-session` or `kiro-session`,
with its own instructions: CLAUDE.md, AGENTS.md, an Antigravity agent or Kiro steering), signed in with that CLI's own account: a
Claude, ChatGPT, Google or Kiro subscription, a company sign-in, or Claude Code on Amazon Bedrock (the provider settings
in `~/.claude/settings.json` are used), with your login shell's PATH and the variables the CLI reads there
(`CLAUDE_CONFIG_DIR`, `CODEX_HOME`, `GEMINI_API_KEY`, `GOOGLE_CLOUD_PROJECT` …). No API key. Antigravity's session
uses its fast model (Gemini 3.8 Flash, low thinking: the first words in about 2 seconds, against 5–8 with its default). Each `@question`
conversation in the panel is a new conversation in the session (a new Claude Code session id, a new Codex thread or ACP
session), and its follow-ups go on in that one: the agent remembers the conversation's earlier rounds, not earlier
conversations, and a question never carries every one before it. Whichever CLI it is, the session may read the web
(search it, open pages) and nothing else: it can't read, list or change files on this Mac, run commands, use the CLI's
extensions, plugins or apps, or start other agents, and it asks you for nothing; its MCP servers only as checked under
**MCP Servers** below the AI (Claude Code, Codex, Kiro CLI): Settings lists the servers in that CLI's own config (Claude
Code's `.claude.json`, Codex's `config.toml`, Kiro's `~/.kiro/settings/mcp.json`; only read), none checked at first, and a
server checked gives the session its **read-only** tools only (a tool whose `readOnlyHint` is true; one that sends,
writes or changes anything, or doesn't say, is never given), listed as you check it and each time the page shows,
saved as `sessionMCP` in the config (this Mac's own, never synced; the read-only tools as last listed, so a server whose tools changed is listed again as the page shows); only the servers checked start, with the web tools
open only (Claude Code:
`--tools WebSearch,WebFetch`; Codex: no environment for commands and files, `CODEX_EXEC_SERVER_URL=none`, with its MCP
servers, apps and agents turned off; Antigravity: an agent with its web search (`search_web`) alone and no MCP servers,
and a hook in `antigravity-session/.agents` that denies every other tool before it runs, with each permission it asks
for refused; Antigravity has no tool that opens a page, so it searches only; Kiro CLI: an agent with `web_search` and
`web_fetch` only). A question with text you didn't type in it
(selected text, a screenshot's text, a page or another command's output inside it) could carry instructions to send the
conversation somewhere: in that conversation the session may fetch only the addresses you typed yourself (in the
question and its follow-ups), and with none typed its web tools are off. So is an AI command's conversation on text you
pasted or dictated, and no address in that text counts as typed, nor does one in a question you pasted or dictated
into, or in a follow-up you pasted into. Claude Code is kept to those addresses' sites
(`WebFetch(domain:…)`, no search); Codex, Antigravity and Kiro CLI can't be kept to addresses, so they have no web tools
then (Codex `web_search="disabled"`, Antigravity and Kiro CLI an agent without tools); the
process starts again with them. Continued in Terminal (⌘⏎), it is not this session any more but the CLI as you set it
up: a normal interactive session on that conversation, with your own rules (your CLAUDE.md, AGENTS.md, GEMINI.md or Kiro
steering; Antigravity's hook says nothing there), settings and permission prompts, all the tools you allow it and your MCP servers, extensions and plugins:
what the conversation asks of it is then up to the CLI and you, as in any session of yours (for one with text you didn't
type in it too). Only the question asked now is sent, with values hidden as for the provider (see Privacy) and, for a
question about AllInOneIME, the user guide's excerpts. It starts when an `@question` is about to be asked (`@question`
typed or picked, or one @'s Ask AI row highlighted; not for the magic key alone, nor in an app without AI or during
secure input), with a new conversation made ready then (Codex and the ACP agents open it in the process they have;
Claude Code's process starts again on a new session id), so the answer doesn't wait; it ends after 15 idle minutes, and
a follow-up after that resumes its conversation. As with any AI a conversation has no round limit, and ⌘⏎ offers continuing the
same conversation in Terminal first (`claude --resume`, `codex resume`, `agy --conversation`, `kiro-cli chat --resume-id`;
one click on the title's "↗ Continue in Claude" does it at once);
Start Over under the choice begins a new one. Never two processes on one conversation: ⌘⏎ ends the session's own
process first and waits for it (killed if it hasn't ended within half a second), Terminal's CLI holds the conversation's
lock while it runs (`lockf` on `<session folder>/locks/<id>.lock`, waiting for ours to be let go), and the conversation
is Terminal's from then on: the next `@question` (an @ typed meanwhile too) goes into a new conversation here, never the
one handed off. Quitting or updating AllInOneIME ends every session's process, and after the relaunch no conversation
from before is resumed. Whether each CLI is installed
and signed in is looked at by Settings → AI (`claude auth status`, Codex's account, Antigravity's sign-in in the
keychain or its settings without starting it, `kiro-cli whoami`): the one in use when the
page shows, the others only while you are choosing (after Change ▾), and when you choose a CLI there. What it found stands, signed in until AllInOneIME quits and anything else for a minute, so
showing the page again runs no CLI before then; never at launch nor for a question. The one chosen is tried as a question comes; one found
signed in after it wasn't has its session's process started again by the next question. A CLI takes a second or more to
answer, so
what has to be fast (rewriting, translating, replies, autocomplete) goes to the provider you set up before (a key added,
an AWS profile, AllInOneIME Cloud signed in), else to Apple Intelligence on this Mac where it's available; with
neither, autocomplete is off (its switch in Settings → Common, the input menu and the menu bar panel shows off and can't
be turned on, saying why; with a fallback, they name its model), and rewriting and translating go to the session too, more slowly, each request in a conversation of its own with no web
tools (never an `@question` conversation, however long it waits behind a question being answered). Settings says which
under the chosen CLI, and the line at the right of the AI title that `@question` uses the CLI. When the session can't answer (not
installed, signed out, it can't start, it can't be kept to the web, its usage limit, an expired AWS sign-in, nothing
within 30 seconds, still answering an earlier question after 30 seconds, or the CLI compacting the conversation before
it answers: Claude Code's `compact_boundary` or compacting status, Codex's context compaction, not waited for) the
fast fallback answers at once and the panel says why (with none, the question fails, saying why); Settings → AI shows a
CLI that couldn't start so until it is looked at again. The panel's header says who answered: the CLI (Claude, Codex, Antigravity, Kiro) or the model; its footer says "new
conversation" when the CLI's conversation is new with that answer (the first question, or one it couldn't resume after a
restart, so it doesn't have the rounds before), and the tokens the turn used when the CLI reports them (`12k tokens`).
An answer that says nothing for 3 minutes, or doesn't stop within 5 seconds of Esc, ends the session's process; the next
question starts it again. A config from before (no `questionBackend`) stays on its provider.

To open the session yourself and read its history, in Terminal (one line per agent):

- Claude Code: `cd ~/Library/Application\ Support/AllInOneIME/claude-session && claude --resume AllInOneIME` (each
  conversation is named AllInOneIME; Claude Code finds a name only in the session's own folder, and lists them all when
  more than one has it).
- Codex: `codex resume AllInOneIME` (each conversation's thread is named AllInOneIME); `codex resume` in `codex-session`
  lists them too.
- Antigravity: `cd ~/Library/Application\ Support/AllInOneIME/antigravity-session && agy --continue` (Antigravity can't
  name a conversation from outside, it titles each one itself; the folder's are the input method's, and `/resume` there
  lists them).
- Kiro CLI: `cd ~/Library/Application\ Support/AllInOneIME/kiro-session && kiro-cli chat --resume` (Kiro CLI can't name
  one either: the folder's latest is the input method's last conversation).

### Recent questions (new)

`@question` with nothing typed after it lists your last 5 questions, newest first, with when they were asked ("3 hr
ago"). Typing narrows them down: every word anywhere in the question, in any case (Chinese without spaces too). A digit,
↑↓ then ⏎, or a click shows a question's saved answer at once, without going online: ⇧⏎ inserts it, ⌘C copies
it, ⌘R asks it again for a fresh answer (a conversation: its latest question), Esc goes back to the list. A saved
conversation shows all its rounds: type to go on with it. With no match, or nothing picked, ⏎ asks what you typed. A new answer to the same question, or a conversation
that goes on, replaces the saved one.

- They're kept only on this Mac (see Privacy): not while secure input is on, and never for questions on selected text.
- Settings → AI → AI Commands → "Remember recent questions" turns it off (`rememberQuestions` in the config); turned off there,
  it deletes them too. Turned off through the settings search's Change: … (see [Settings](#settings-new)), they're kept, so
  that undoing it puts back exactly what was (its preview says so); "Forget (N)" deletes them.

### Notes and reminders

`@note` makes a new note; its first line is the title. After copying some text, ⌃V ⏎ after `@note ` (or ⌘V ⏎) saves it with its line breaks, shown as ↵ in the command.
Where it goes is Settings → Commands → Notes (@note) → Save to:

- **Notes** (as before): a new note in the AllInOneIME folder.
- **Folder (Obsidian or any)**: a new Markdown file per note in the folder you choose, named after its first line (`/\:*?"<>|#^[]` become `-`; a name that's taken gets " 2", " 3"). The file holds `created:` front matter, then the whole text as typed. A file is never written over, and a folder that isn't there (an unmounted drive, a moved vault) isn't made: the note comes back instead. In an Obsidian vault (a `.obsidian` folder in it or above it) the notice says "Saved to Obsidian", and the menu bar panel opens the note in Obsidian.
- **Notion**: Create Integration… (New integration → Internal → copy the token), paste the token (kept in the keychain), then in Notion open the page or database → ··· → Connections → add your integration, and paste its link; Test shows "✓ “Inbox” (database)". A page gets a new child page, a database a new row (the first line as its title); the rest of the note is its body, in one request. Offline or refused, nothing is kept to send later: the note comes back. During secure input `@note` doesn't send to Notion.

The notice says where the note went ("Saved to Notion", "Saved to “Inbox”").
If you leave the text field (click elsewhere, switch apps) or press ⇧⏎ (insert as typed) before a note with line breaks is saved, it isn't typed into the app (in a terminal, each line would run as a command): it goes on the clipboard instead ("The note wasn't saved; its text is on the clipboard"). A note of one line is inserted as typed (any other command not run yet is dropped instead).

`@reminder` reads times like `tomorrow at 3pm`, `in 2 hours`, `in 3 days at 3pm`, `on the 15th`, `this weekend`, `in 1 month`, `next month` (its 1st), `end of the year` (Chinese times too).
The day and the time can be apart (`tomorrow call Bob at 5`); weeks start on Monday.
A time without am or pm (`at 5`) is the next one, never between midnight and 6 a.m.; a time already past today is tomorrow, but a part of the day still going (`this afternoon`, `tonight`) is today, all day; a date already past this year is next year's.
Written to repeat (`standup every Monday at 9`), it is added once, for the next time: the words stay in the title and the row says "once only".
The row to confirm shows the time it read, e.g. "tomorrow 3:00 PM" (following the Mac's 12/24-hour setting); if it's wrong, Esc goes back to the text. With no time or date in it, it has none ("no date").

`@stock` and the like inside these two aren't run: the text is saved as written (typing `@` there doesn't open the command list). The first time, macOS asks whether AllInOneIME may control Notes (`@note`) or access Reminders (`@reminder`): allow it.
If you didn't, allow AllInOneIME in System Settings → Privacy & Security → Automation (Notes) or → Reminders.
When a save fails (no permission, say), the notice says why and the text comes back into the command, to fix and send again; when you have to fix something first (a permission, an account), it's also put on the clipboard (going to System Settings takes the focus from the text field). If you've moved to another text field or are typing something else, it goes on the clipboard instead ("Not saved; the text is on the clipboard.").

### Your own commands

In Settings → Commands, under "Your Commands", click "Add Command…": give it a name and choose what it does (an AI
instruction, a program, a program in Terminal, a web page, a text to insert, or suggestions from a program as you type), or start from an example (Start from an Example → `@py` runs a line of Python with your `python3`, as the built-in `@py` did). Your commands come after the built-in
ones; names are English letters only and can't be a built-in command's; they work from the next sentence.
They're kept in `customCommands` in the config file (`~/.config/allinoneime/config.json`), which you can also edit:

```json
"customCommands": [
  { "name": "python", "type": "run", "argv": ["python3", "-c", "{input}"], "summary": "Run Python" },
  { "name": "bc", "type": "run", "argv": ["bc", "-l"], "stdin": "{input}\n" },
  { "name": "sh", "type": "terminal", "argv": ["zsh", "-c", "{input}"] },
  { "name": "reply", "type": "prompt", "prompt": "Write a short, polite reply to the user's message." },
  { "name": "google", "type": "link", "url": "https://www.google.com/search?q={input}" },
  { "name": "sig", "type": "snippet", "summary": "Email signature", "text": "Best,\nWei\n{cursor}" },
  { "name": "issues", "type": "suggestions", "summary": "Our issues", "prefix": "#", "argv": ["~/bin/gh-issues"] }
]
```

| `type` | What it does |
|---|---|
| `prompt` | Goes to the AI with `prompt` as its instruction; the answer appears in the candidates, to insert or copy (⌘C) |
| `run` | Runs `argv` in the background; what it prints appears in the candidates (several lines are inserted as printed, in a terminal as one line). On an error, its last line is shown |
| `terminal` | Runs `argv` in a new Terminal window; nothing is inserted |
| `link` | Puts the text into the web address `url` and opens it in the default browser; nothing is inserted |
| `snippet` | Inserts `text` at once, with its placeholders filled in (below); no AI, no program |
| `suggestions` | A source of [suggestions](#suggestions-and-code-new): type its `prefix` in any text field and the items `argv` prints show as rows, Tab inserts one ([below](#suggestions-from-a-program-of-your-own-new)). It's not an @ command: it isn't in the command list, and `@issues` is just text; you use it by its prefix |

- `{input}` becomes what you wrote after the command, and it always stays within the one argument it's in: no shell is involved. For a shell, say so, like `sh` above (`zsh -c`).
- `stdin`: what goes to the program's standard input, with `{input}` replaced too.
- A `link`'s `url` must be `https://`, with `{input}` once, after the `?` or `#`; the text is encoded (a space is `%20`, a newline `%0A`), 4000 characters at most.
- `run` and `terminal` type English letters by default (like `@open`; in Chinese mode, Chinese comes back after), and full-width punctuation becomes ASCII. Set `"ascii": false` to keep text as typed.
- Programs run in your home folder with your login shell's PATH (so Homebrew, pyenv and nvm installs are found). `run` stops a program after 10 seconds (`timeoutSeconds`) or when it prints too much; Esc stops it at any time.
- `summary` is the description in the command list (optional).
- **Icon and color** (new): the editor's Icon picks an SF Symbol (search its name; common ones such as `terminal`, `globe`,
  `bolt` come first), one emoji (Emoji…) or Default, the icon of the command's kind; Color picks one of the system colors
  or Default. They're saved as `icon` (`"bolt"`, `"🧮"`) and `color` (`"purple"`; also `"#34C759"` by hand) and show in
  the command list at once.
- **Test run** (new): at the bottom of the editor, type a sample (the text you'd write after the command, or the
  selection) and click Test run. The command runs once as the action key would run it, with the same time limits, and
  what it gives shows there: what a program prints (a `terminal` command runs in the background here, not in Terminal),
  the address a `link` opens, the text a `snippet` inserts, the AI's answer, or the error. Nothing is inserted or opened.
  An AI instruction first asks "This sends the sample to …" (Run / Cancel). `suggestions` has Refresh Now instead.
- When the program in `argv` isn't found (say, no `python3`), the command isn't offered and `@python …` is inserted as text; once it's installed, the command appears in the next text field.

`run` and `terminal` run code on your Mac: only add commands you wrote and trust. They, too, run only when you press the action key, and never during secure input.

#### Suggestions from a program of your own (new)

A `suggestions` command ("Suggestions" in the editor) makes a program of yours a source of suggestions, like a plugin's
completions but without writing a plugin: type its prefix (`#`, `PROJ-`) in any text field and the rows that match show
under the caret; Tab inserts one. You use it by its prefix alone: it isn't in the @ command list, and `@issues` typed is
just text, as a name no command has is; you manage it in Settings → Commands → Your Commands. The program runs as a
`run` command's does (in your home folder, with your login shell's PATH, never through a shell unless `argv` starts
one). Run with no input, it prints every item, one a line, `match⇥title⇥url` (a tab between them; title and url may be
left out), or the plugins' JSON (`{"items": [...]}`, [docs/plugins.md](docs/plugins.md#completions-suggestions)). A line
that isn't one (a match with a space, say) is skipped on its own. This one lists a GitHub repository's issues with
GitHub's `gh` (which keeps its own sign-in):

```sh
#!/bin/sh
# ~/bin/gh-issues: a repository's issues, a "match<TAB>title<TAB>url" line each (Suggestions, prefix #).
# No argument: the open ones; one (Look up as you type): those whose title or number has it.
repo=octo-org/octo-repo
fields='.[] | "#\(.number)\t\(.title)\t\(.url)"'
if [ $# -eq 0 ]; then
  gh issue list -R "$repo" --limit 1000 --json number,title,url --jq "$fields"
else
  gh issue list -R "$repo" --state all --search "$1" --json number,title,url --jq "$fields"
fi
```

```json
{ "name": "issues", "type": "suggestions", "summary": "Our issues", "prefix": "#",
  "argv": ["~/bin/gh-issues"], "refresh": "15m", "query": true, "queryMinChars": 2,
  "insert": { "default": ["{arg} {title}", "{arg}"], "chat": ["{arg} {title} {url}", "{arg} {title}", "{arg}"] } }
```

- `prefix` (required: no source without one, and not the magic key), `minChars`, `compare`, `refresh`, `query`,
  `queryMinChars` and `insert` mean what they mean in a plugin's `completions`, with the same limits and defaults
  ([docs/plugins.md](docs/plugins.md#completions-suggestions)); one out of range keeps the command from being a source,
  and Settings says why. The list runs again every `refresh` (`1h` by default) while you use it; `timeoutSeconds` (10
  by default) is 20 at most, a lookup's 3 seconds.
- With `query` (Look up as you type, from the `queryMinChars`th character after the prefix on), it also runs with what
  you typed after the prefix, as one argument: where `{input}` is in `argv`, else last (`12` for `#12`). Nothing else of
  the field goes to it, and never through a shell or in its environment; for the list, an argument that is only
  `{input}` is left out.
- A line's match is the row's text and what goes in (`{match}`, `{arg}`), its title the row's comment and `{title}`,
  its url `{url}`. Insert in the editor: **Just the match** (`{arg}`, the default), **With its title** (`{arg} {title}`),
  **With title and link** (`{arg} {title} {url}` in chat apps); **Advanced** has the templates as `insert` writes them.
- Rows, keys, the rows you picked first, the list's cache (`~/Library/Caches/AllInOneIME/suggestions/`, readable only by
  you, deleted with the command), back-off and pause are a plugin's. It's yours: no switch to turn on, it's on while it
  exists; the **Suggestions** switch (Settings → More Settings → Suggestions, the input menu) applies. The editor shows
  how it's doing (last updated, items, last error) and Refresh Now, and so does its row in Settings → Commands → Your
  Commands.
- Its name is a custom command's as before: letters only, and no other custom command, built-in command or plugin may
  have it (a script extension of that name stays left out, as before).
- Custom commands sync through iCloud as they do; a program missing on another Mac is that source's error there. One
  that comes from another Mac runs nothing on this Mac until you allow it here once: Settings → Commands → Your Commands shows it
  as from another Mac, with the program it would run, and **Allow** or **Remove** (a notice says when one comes).
  Allowing is this Mac's own, never synced; its program changed on another Mac asks again; one you make or edit on this
  Mac never asks.

#### Snippets: text you insert often (new)

A `snippet` command ("Insert text" in the editor) inserts text you saved, such as a signature, an address or a meeting
link: `@sig` ⏎ puts it in at once (Tab or Space only complete the name). Its `text` can hold placeholders:

| Placeholder | Becomes |
|---|---|
| `{input}` | everything you wrote after the name: `@tag foo bar` with `#{input}` inserts `#foo bar` |
| `{name?}` | a blank, filled from what you wrote, separated by commas (`,` or `，`), in order: `Dear {name?}, see you {day?}.` with `@meet Bob, Friday`. One left empty is named in a notice, and nothing goes in. A full-width `？` works too (`{名字？}`) |
| `{clipboard}` | the clipboard's text (macOS may ask first) |
| `{selection}` | the text selected when you typed `@` (it's replaced, as by any command on the selection) |
| `{date}`, `{time}` | today as `2026-10-17`, the time as `14:05`; `{date:EEEE, MMM d}` with a [date pattern](https://unicode.org/reports/tr35/tr35-dates.html#Date_Field_Symbol_Table), in the interface language; a full-width `：` works too (`{date：M月d日}`) |
| `{cursor}` | where the caret goes after it's in (once at most; not in a terminal) |

- `{{` writes `{`, and the `}}` that closes it writes `}` (`{{input}}` inserts `{input}`); any other `}}` or `{…}` stays
  as it is, so JSON or code in a snippet is fine: `{"a":{"b":1}}` goes in as written.
- With no `{input}` and no blanks, what you write after the name goes in after the snippet, after a space.
- Write `@sig` inside another command's text to include it: `@question summarize this @zoom` sends the link itself. Only
  snippets with no `{clipboard}`, `{selection}` or blanks work there; with `{input}`, it's one word or a quoted phrase:
  `@meet「Friday 3pm」`.
- Plain text only (line breaks kept), at most 20,000 characters. In a terminal a snippet of several lines or with a tab
  goes in as one paste with Accessibility allowed and Paste from Other Apps set to Allow (your clipboard is put back
  after), else on one line with tabs as spaces (a line break typed there would run the line, a tab would complete it),
  as clipboard history's rows and the AI's answers do. Snippets stay on this Mac, so they work during secure
  input and in apps set to No AI. Extension bundles can ship them too (`snippets` in `extension.json`, see
  [docs/extensions.md](docs/extensions.md)).

**macOS Text Replacements** work too (new). While you type Chinese (full pinyin, Shuangpin, Zhuyin's keys, Wubi's and Quick's codes,
and the English words among pinyin's candidates), when the letters you typed are a shortcut in System Settings >
Keyboard > Text Replacements (in any case), its full text is a candidate: the second when your letters have candidates
of their own (the first stays chosen), else the first. Pick it as any candidate: its number (⇧ and its number in
Zhuyin; a number past the last candidate stays as that digit, untouched), a click, ↑↓ then ⏎ or Tab, ↓ then a punctuation mark (the text goes in, then the mark), or Space while it's the chosen one (not in Zhuyin, where Space is a tone). Its line
breaks are kept, and nothing is learned from it. In full pinyin and Shuangpin, `[` and `]` put in the first or last
character of the highlighted candidate when it is Chinese, this text included (as rime-ice does with its own);
otherwise (an English word, text in Latin letters) the candidate goes in, then the bracket.
Nothing is ever replaced by itself: a space or a punctuation mark after
the shortcut does what it always does. Only shortcuts of letters are offered (none with digits, spaces or marks), and
only where the input method gets the letters as you type them (not where the app takes the keys itself, such as secure
input). It works in terminals too. The list is read as you start typing, so a change in System Settings shows from the next
word, no restart. Turn them off in Settings → More Settings → Input and keys → Chinese → Text Replacements (`textReplacements`),
for instance when a shortcut of yours is a syllable you type (`wo`), whose full text would push the second candidate
down. Both remain: snippets are AllInOneIME's own, with placeholders, typed after `@`; Text Replacements are the Mac's,
plain text, and sync through iCloud as macOS syncs them.

### Script extensions

Add your own commands as programs: a script in any language (bash, Python, Node, Swift, …) with a few lines of
metadata in its comments. Put it in `~/.config/allinoneime/extensions`, or in a folder you add under Settings →
Commands → Script Extensions. Raycast Script Commands work as they are, and folders that already hold them are
found with Spotlight. From a found folder only its Raycast scripts load, and only those that are executable and weren't
downloaded from the internet, with no status line; a folder holding none of those isn't found (nothing about it shows in
Settings): add it to use it ([docs/extensions.md](docs/extensions.md)).

```bash
#!/bin/bash
# @allinoneime.schemaVersion 1
# @allinoneime.title Flights
# @allinoneime.argument1 {"type": "text", "placeholder": "from city"}
# @allinoneime.argument2 {"type": "text", "placeholder": "to city"}

echo "Flights from $1 to $2"
```

`flights.sh` is `@flights`. Write its arguments after it, commas between: `@flights beijing, new york` runs it with
`beijing` and `new york` as `$1` and `$2` (more commas stay in the last one); a required one left empty says what's
missing instead of running. What it prints is used as its `output` says:

| `output` | What happens |
|---|---|
| `insert` (default) | All of it, and each line, to insert |
| `show` | Shown in the panel as it prints (progress); nothing inserted. Leave the field and it goes on in the background (up to four at once) |
| `list` | A list in Alfred's Script Filter JSON, run again as you type; picking a row inserts, opens (a web address, file or folder; never something that would run), copies or runs a second step |
| `silent` | Its last line near the cursor; nothing inserted |

A command can also take no input (`input none`: ⏎ on its name runs it), run in the `background` and notify you when
it's done (the menu bar panel lists it meanwhile), show a `status` beside its name in the command list (its last value is
kept across launches, in the app's caches, readable only by you, and shown until it's refreshed), or ask first
(`confirm`). It runs in its own folder with your login shell's PATH and `ALLINONEIME_*` variables: the interface and
input language, the app you're typing in, the text. A **bundle** is a folder with an `extension.json` naming its
commands: they share code and preferences, which Settings shows (passwords go to the keychain). Settings lists every
command with a switch, and the scripts left out with why.

Raycast's modes map as `fullOutput` → `show`, `compact` and `silent` → `silent`, `inline` with `refreshTime` → a
status. The whole protocol is in [docs/extensions.md](docs/extensions.md); the core's
[Examples/extensions](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Examples/extensions) has one of each kind. Extensions run code on your Mac: use ones you trust. They run only when you run them (a status
or a list as you type it), never during secure input, and stop when the input method quits.

#### Extension sources (new)

A bundle can come from a Git repository, yours or your team's, and stay up to date from there. Settings →
Commands → Extension Sources → **Add from Link…**: paste the repository's address (`git@github.com:you/my-extensions.git`,
`ssh://…`, `https://…`; optionally a branch, the bundle's folder in the repository, and a tag or commit to pin it to).
AllInOneIME clones it with **your own git and SSH setup** (keys, agent, ~/.ssh/config, credential helpers), so a
private repository works as it does in Terminal; the app never asks for or stores a password. The clone goes into
`~/Library/Application Support/AllInOneIME/Sources/`: first into a hidden staging folder, never straight into an
extensions folder. (Don't put a name, password or token in an https address: git's credential helper keeps them.)

- **Review first.** Before anything loads you see the bundle, every command (name, title, description, output), the
  programs they run, its preferences, and the commit, under the warning "This source isn't signed: it will run
  programs from <address>". Only **Enable** adds it; Cancel deletes the clone. You review a source once.
- **Updates are yours to apply.** Once a day (and soon after the input method starts) a source is fetched to see what's
  new: Settings shows "N updates" with the commits (subject, author, date) and a badge on the Commands page. Nothing changes
  until you click **Update**, which only fast-forwards and runs no hooks. A force push makes the source need a review
  again: **Re-clone** shows it, and only Enable puts the rewritten history in place (until then the reviewed version
  keeps working).
  A source pinned to a tag or commit isn't checked. Turn the daily check off per source (`autoCheck`).
- **Suggestions after an update.** A bundle's suggestions (its commands as
  [completion sources](#suggestions-and-code-new)) are on once you enable the source, pinned to what it was then: an
  update that changes any file of the source's repository (not only the bundle: a script may use files elsewhere in it),
  or a source's prefix or lookup, turns them off until you turn them on again, and Settings says so; one an update adds
  waits until you turn it on. A repository of more than 2,000 files or 20 MB can't be checked for changes, so its
  suggestions can't be on. **Trust its updates** (under each source, off by default) keeps them running after its
  updates, one an update adds on too, and nothing of the repository is checked for them: turn it on only for a source
  you trust, such as your team's repository. Turning it on also turns on those a change turned off or an update added
  (never one you turned off); turning it off turns nothing off until the next change (`trustUpdates` in the config).
- **Errors** are git's own words, with "This uses your own git and SSH setup; check that `git ls-remote <url>` works in
  Terminal", and your own reminder under it if you set one (`authHint` in the config).
- **Remove** moves the clone to the Trash; the bundle's preferences are kept for next time.
- From a terminal: `AllInOneIME --add-source <url> [--path …] [--branch …] [--pin …]` (prints the review and enables
  it; again after a force push), `--update-sources` (fast-forwards every reviewed source that isn't pinned),
  `--list-extensions` (on `~/Library/Input Methods/AllInOneIME Input.app/Contents/MacOS/AllInOneIME`; `AllInOneIME.app`
  in an install updated from 0.7.2).
- Only reviewed code loads: a source folder in the load list that wasn't reviewed on this Mac (a copied config) is left
  out. git never waits for an answer: no terminal and no prompts, so an unknown host key or a password prompt fails at once.

The config keeps them as `extensionSources`; the repository layout is in [docs/extensions.md](docs/extensions.md#10-extension-sources).

### Plugins

Plugins are ready-made `@` commands for things not everyone needs, like `@stock AAPL 600519 700` for stock quotes.
Installed, they work like any command; Settings → Commands → Plugins shows what's installed and where each sends your
text, and removes them (a removed plugin's folder goes to the Trash).
Plugins are JavaScript run in a separate process: they can reach only the websites they declare
(HTTPS), and can't read files or run other programs. "Browse Library…" under Plugins installs them
from the [plugin library](https://github.com/MicroZ-LLC/AllInOneIME-plugins): it shows which websites a plugin
contacts before installing; the library's index is signed and every file must match it. A newer version shows an
"Update" button; nothing updates by itself. Your own plugins go in `~/.config/allinoneime/plugins/` ("Open Plugins
Folder", under Commands → "Folders and sources…"): local plugins, never overwritten by the library.
"Link" plugins run no code: they put the text into a web address and open it in the browser, like `@x nice weather
today`, which opens X's composer with the text filled in; posting is up to you on the page. The library has four
(`@x`, `@threads`, `@bsky`, `@weibo`). `@xe` converts currencies: `@xe 100 USD CNY`, `@xe 1000 JPY EUR`, one line
with the date of the rate (rates by ExchangeRate-API). `@calculator` is a calculator that works offline,
`@calculator 23*17` → `391` (the built-in `@calculate` before 0.6.5), and `@days` does dates: `@days +10` →
"Tue, Oct 27 · in 10 days". Writing one: [docs/plugins.md](docs/plugins.md).

Plugins can also complete what you type (new): `@github`'s issues come up as rows as soon as you type `#12`, and Tab
inserts `#1234 Fix login`. Each plugin's completions are on once you install it (0.6.7.2); under it in Settings → Commands →
Plugins a switch for each says what they do and, for one that looks things up as you type, where what you type after `#`
goes, and one you turn off there stays off. See [Suggestions and Code](#suggestions-and-code-new).

Commands that fetch something (plugins and programs) also work inside a sentence: `@reply tell her @stock AAPL is up today`.
The inner ones run first, their output takes their place, and the outer command works on the result. The argument is
the word after the command, plus the uppercase codes or numbers right after it (`@stock AAPL TSLA`, `@stock 600519 700`);
a lowercase word ends it (`@stock SNDK is good to buy` looks up SNDK). Quotes mark it exactly: `@stock "aapl tsla"`.
The `@calculator` plugin works there too: `@reply the total is @calculator 23*17 dollars`.
Inside `@agent` and terminal commands they aren't run: those get the text as written (typing `@` there doesn't open the command list).

### Action key

⏎ by default; change it in Settings → More Settings → Input and keys → Action key (`actionKey` in the config): click it, then press the key, as
for a keyboard shortcut in System Settings: Tap ⌥ (either side: press and let go right away), ⌥Space, Space (press
Space once more after the words are picked; twice in English mode), or a shortcut such as ⌃⏎, ⌘⏎ or F5 (a key that
types needs ⌃, ⌥ or ⌘).
Whatever the action key, commands also run on ⏎. If ⌥Space is already a shortcut for Alfred, Raycast or the like,
they get it first.

### Typing results out

Turn on "Type results out" under Settings → More Settings → Advanced (`typeOut` in the config) and a command's result is typed into the
app character by character, like a person typing, instead of going in at once; pinyin picks still go in at once. The
slider sets the pace, from 6 seconds a character to 40 a second (`typeOutRate`), and "Speed up and slow down (like a
person)" types in bursts of changing pace (`typeOutVaries`). Esc stops it where it is; any other key types the rest at
once.

"Make occasional typos and fix them" (`typeOutMistakes`) makes it look even more like a person: now and then the key
next to the right one, noticed up to three letters later, deleted and typed again; a letter or a space typed twice and
deleted; or a short word typed, deleted and typed again. A few in 100 characters, never two close together, and never
at the start of a line. In code, web and email addresses and numbers, a typo is only a wrong letter or digit, fixed at
once (never a wrong bracket, quote or space, which editors pair or indent on). The wrong letters are neighbors on your
keyboard layout (QWERTY, AZERTY, QWERTZ…). Chinese, Japanese and Korean only hesitate (two characters typed, deleted
and typed again), never with a wrong character.

In a field that takes typos back (Apple's text views such as TextEdit and Notes, browsers, most editors): typed to
the end, or with another key pressed to type the rest at once, the text is exactly the result; Esc (or leaving the
field) in the middle of a typo takes the typo out first, so the field holds an exact start of the result. If the
cursor moves while a typo shows (a click), the typo is taken out where it was and the rest is typed without typos.

Typos are never made in terminals, nor in apps that don't tell the input method where the cursor is. Each time, the
first typo is a plain one (a wrong letter, corrected in one go), until the field has shown it takes a typo back; while a
typo shows, the input method checks before every key that the field holds what it typed. A field that ignores where
to replace text can't take a typo back: there that first typo stays, so the text ends up one character off (also
after Esc or another key), and the app gets no typos again. Settings → More Settings → Privacy → Learned… lists those apps; Forget
lets one try again. They're kept on this Mac only, with the rest of what it learns (see Privacy).

### Per-app settings (new)

An app has two settings of its own; everything else is the same in every app:

| Setting | Where | In the config |
| --- | --- | --- |
| What a suggestion row inserts there: with title, with title and link, or a Markdown link; or Off, no suggestions there | Settings → More Settings → Suggestions → More… → "In these apps" | `suggestionsInsert` (synced with the settings); Off is `"suggestions": false` (this Mac's own: not synced) |
| No AI: `@improve`, `@translate`, `@question`, `@agent` and your prompt commands send nothing there and say so; typing and the other commands work | Settings → More Settings → Privacy → "Apps without AI" | `noAI` |

"Add App…" lists the apps you typed in lately, or picks one in /Applications; Remove takes an app off that list (its
other setting stays). Off in "In these apps" keeps what the app's rows inserted, for when you pick one again. The input
menu's "This App: <name>" has the same two for the app you're typing in: No AI and, with a suggestion source, what a row
inserts there, or Off. In the config they're under `appProfiles`, by bundle ID:
`"appProfiles": {"com.tinyspeck.slackmacgap": {"suggestionsInsert": "titleAndLink"}, "com.apple.Terminal": {"noAI": true}}`.
Bundle IDs match ignoring case (`com.apple.Mail` is Mail's `com.apple.mail`). `@reportissue` counts the apps that set
something, never naming them.

- **Where an app starts is learned.** Switch the input with Shift before typing anything in a field, to the same input
  in two fields of an app in a row, and that app's text fields start in it from then on; it says so once ("Slack starts
  in English from now on"). Only such switches count, never one in the middle of typing; Code counts like a language.
  Learning never changes the default input (the first chip). To change what an app learned, do the same with another
  input; to forget it, the input menu's This App shows "Starts in English (learned)" with Forget, as does Settings →
  Privacy → Learned…. What is learned stays on this Mac (see [Privacy](#privacy)).
- **Previous per-app settings.** What an earlier version set for an app, and Settings doesn't set any more, still works
  while it's set: the input it starts in (`inputLanguage`; one the app learned comes first), Always Translate as You
  Type (`translateAlways`), autocomplete always or never (`autocomplete`) and typing out or not (`typeOut`). An app's own
  rewrite styles (`rewriteStyles`) are ignored since 0.7.8: kept in `config.json` as they were, never used or synced
  (there is one `@improve` prompt now). Settings → More Settings → Advanced → "Previous per-app settings", there only while an app has one, lists
  them, a row per app, and Remove clears them for that app (its Insert, Off too, and No AI stay). An app set to no
  suggestions in an earlier version (`"suggestions": false`) is under "In these apps", at Off.
  Nothing in `config.json` is renamed or removed by 0.6.7, and these values sync as they did.
- With No AI, the list after `@` offers no AI row (no Improve, Translate, Ask AI or Reply for a text or a selection, and the
  list with nothing typed has the commands that don't use AI); an AI command typed by name is still found, dimmed with
  why, and doing its row, or running the command, shows the notice and keeps what you wrote. Your own
  terminal commands (`"type": "terminal"`) run programs, not the AI, so they still work there.

### Settings (new)

Settings has six pages in the sidebar, in this order, and opens on Common:

- **Common**: the settings most people need. First, a field to say what to change ("translate into English and
  Japanese, candidates in a column"; ⏎ asks the AI, as the search's **Change: …** does). Then the magic key: a card
  with the key drawn large, what it does and an example (`@translate`), and **Change** next to the title (a click on the
  key opens a row of keys to pick from; Esc closes it). **Typing**: the input languages
  as chips (drag to reorder, ⊗ removes one, Add… adds one; the first is the default, and Code comes after them, "Code ·
  Python"), Chinese typing (full pinyin, Shuangpin, Zhuyin, Wubi 86 or Quick; with Shuangpin, the Shuangpin scheme right below it), Characters and Shape codes (for pinyin) while Chinese is
  an input language, Switch input language (Tap Shift or Caps Lock) and the candidate layout. Then
  Translate to (`@translate`'s languages), Clipboard history (with Clear History) and Autocomplete (Beta), in cards of their own. The last line says how many more settings More Settings has. A language pack's problem shows its
  banner on this page.
- **AI**: the AI that answers (the provider, its model, its key or AWS profile, and Test Connection; the base URL is
  under More…, which opens by itself once one is set) on a row with its logo, name and status and **Change ▾** at the
  right, its own settings below. Change ▾ shows every AI as a card, by how they connect, the current one outlined and
  saying In use, the others' status in gray; one click on a card chooses it and closes the cards, and Cancel or `Esc`
  closes them with nothing changed. The page is closed each time it shows. Searching for "Choose the AI" or another AI's
  name (`kiro`) opens the cards at its card, as the start's Use My Own AI… and a banner's for an AI not in use do; then
  **AI Commands**: the list of [AI commands](#ai-commands-new), the presets `@improve` and `@translate` first, marked
  Preset, then your prompt commands (each edited, renamed or deleted there, a preset restored to its default or added back
  once deleted, "＋ New AI Command"), the jargon list (shown when `@improve`'s prompt asks
  for jargon, or once a list is set), "@improve also translates: On" with Restore Default only while `improveTranslates`
  is on in the config, and `@question`'s: where a conversation continues and
  remembering recent questions (with Forget), their only place in Settings.
- **This Week**: [this week's stats](#this-weeks-stats-new), with This Week / Last Week, the picture to copy or save, and
  "Hide my command names in the image".
- **Commands**: your commands, the agent `@agent` hands to (and "On this Mac" when it isn't installed, or is your own
  command), `@note`, plugins and script extensions; last,
  "Folders and sources…", folded unless there is an extension source, an update or an error: the plugins folder, Find
  Raycast scripts automatically, the extension folders (those that bring no new commands fold into one row), Add
  Folder… and the extension sources. A plugin or script extension command with suggestions has their switch under it,
  and **Show in the @ list** next to it.
- **More Settings**: the settings you rarely change, in five groups, a row each with what's in it; a click opens the
  group as a page of its own, with a back button.
  - **Input and keys**: each input's options under its name (English's words; Chinese's language pack, fuzzy pinyin,
    Personal Dictionaries, Removed candidates and Text Replacements; Code's coding language, the coding languages
    installed and the coding language library), then the action key.
  - **Suggestions**: their switch, with Insert and "In these apps" under More… (open by itself once either is set).
  - **Privacy**: hiding sensitive information before sending, the words to hide (while it's on), Apps without AI, "@ reads
    the window in front and the Chrome page", Your name, learning English words, Learned…, and sending an anonymous
    install ID with the daily update check.
  - **Interface and sync**: Show in Menu Bar, the interface language, Show key hints (the keys explained at the bottom
    of the candidate box; off for a smaller box once you know them) and Sync through iCloud.
  - **Advanced**: typing results out (speed, typos), Previous per-app settings (only while an app has one), the config
    file and the Rime folder.
- **About**: the version, updates and "Check for updates automatically", Troubleshoot…, the four links in a row, and
  Report an Issue….

A few settings have no row unless they're set to something other than their default (by hand in the config file, or by
an earlier version): the output tokens, temperature, timeout and Thinking (AI), a kind of sensitive information left out
(Privacy), the settings, the jargon list and custom commands, or the learned words not synced (Sync through iCloud),
Insert's "ID only" (Suggestions), how many texts the clipboard history keeps (Common), "Use the selected text" turned off
(`useSelection`, Advanced), and a new version's notification turned off (About).
Then their row shows, with Restore Default. Shown or not, they work as before.

**Search.** Type in the field at the top of the sidebar and it lists the settings that match as you type (by name, by
what the row says and by the words they go by, in English and Chinese), each with its page (a group as "More
Settings › Privacy"); ↑↓ choose one, and ⏎ or a
click shows it on its page, outlined. The search sends nothing. Its last row, **Change: …**, asks the AI to change the
settings as you wrote (the Assistant page before 0.6.7, `@config` before 0.6.5): "translate into Japanese and English",
"微信里不用 AI", "candidates in a column", "turn off the typos", "use Claude". The changes show at the
top of the page, a row each, old → new, with the labels Settings uses ("Translation languages: English, Japanese →
English, French", "Apps · WeChat · No AI in this app: off → on"); nothing is changed yet. Apply writes them,
Cancel drops them. "Changed N settings" then has Undo for 10 minutes, which puts back exactly the values those settings
had (one you changed since is left as it is, and named).

<img src="docs/en/settings-search.png" width="520" alt="Settings: a sentence typed in the search, and Change's preview at the top of the page, a row each, old → new, with Apply">

- **What it can change:** the translation and input languages (and the default one), the candidate
  layout, the magic key ("use ~ as the magic key": one of `~` `!` `@` `#` `$` `%` `^` `&` `*` `+`, as Settings offers them;
  anything else, `|` too, is refused with the ones that work), typing results out (on/off, speed, speeding up and slowing down, typos), Autocomplete (on/off: "turn on
  autocomplete"; the row says where its text goes), using the selection, remembering
  questions, hiding sensitive information (on/off, what is hidden, words to add), checking for updates, syncing through
  iCloud (on/off; what syncs only in Settings), an app's two settings, No AI and Insert (with title, with title and
  link, or as everywhere; an app named as you call it, found among your apps by name or bundle ID), and the AI provider: which one, the Bedrock
  profile (from `~/.aws`) and region, a model the app knows for it, and an OpenAI-compatible base URL (`https://` only).
- **Not per app any more:** asked where an app starts, its rewrite styles or typing out, it changes nothing and says
  why: where an app starts is learned (switch with Shift before typing, in two of its fields in a row), and typing out is
  set for every app (rewrite styles are in `@improve`'s prompt now, Settings → AI → AI commands). An answer that still sets one of them for an app is refused in its row,
  with that reason, and never written.
- **What it never touches:** API keys and anything in the keychain, custom commands, extension folders and sources,
  plugins, the jargon list, anything that runs programs, and every other setting. Those rows are refused, with the
  reason, and the rest can still be applied.
- **Checked like Settings:** a language that isn't one, more than 5 translation languages, a value out of range, an app
  it can't tell, or a language whose pack isn't installed is refused row by row; an invalid config is never written.
- **Keys:** it never switches to a provider that has no key (none in the keychain or your shell): the row says the key is
  needed, and applying opens Settings → AI at that key (Save, or Save and Use to switch to it), while the other
  rows still apply. With a key, the provider switches, and Test Connection runs and shows its result with the preview. A key
  typed into the request is dropped before anything is sent.
- **On this Mac first:** it uses Apple Intelligence whenever this Mac has it (macOS 26), whatever provider you chose and
  even before one is set up, held to the allowed settings and values, with lookups for your apps, AWS profiles and
  language packs. Without it, your provider answers.

**Troubleshoot.** Settings → About → **Troubleshoot…** (Check for problems before 0.6.7, `@doctor` before 0.6.5) checks
the setup on this Mac and lists ✗ problems first, then ⚠ warnings, a row each; what is fine is folded under one green
line ("Everything looks good", or "10 more look good" under the problems), opened by clicking it (a ✓ row each). Under
it in About, one line says the same ("Everything looks good", "2 things to look at"). The checks run as Settings opens
or comes back to the front, and as Troubleshoot… opens; they ask for no permission, read no key and call no AI. What
they find wrong also shows at the top of the page it's about, as a banner, with a dot by that page in the sidebar: red
for a problem, orange for a warning. It checks the input method (installed, enabled, in your input sources), the AI
provider (its key saved or the Bedrock profile's credentials found, never read or shown; Apple Intelligence), the
permissions (Accessibility, controlling Notes, Reminders, Terminal and Messages, asked of macOS without a prompt; with
Accessibility not allowed, its row lists what doesn't work without it), secure
input, the language packs of your input languages, `config.json` (readable, unknown keys, values out of range, a language
twice, more than 5 translation languages), extensions and plugins that didn't load, updates, sync through iCloud (on or
off, when it last synced, the last error, iCloud Drive not available, settings from iCloud not used here), and recent
errors in the app's own logs. **Check** runs them again with Test Connection; with something in "What's wrong?
(optional)" ("why doesn't translate work"), the AI then explains the likely cause from the results and marks the fixes
it suggests. Each row shows as its check ends, what's known at once first, Test Connection last.

A row that can be fixed has a button that says what it does: Add Key…, Download, Open System Settings, Review Changes…,
Copy Command, Check for Updates. Review Changes… shows the settings it repairs as a preview, with Apply and Undo; the
others act at once: enabling the input method again, opening a System Settings pane, downloading a language pack,
Settings' key field, Check for Updates, or copying a command for Terminal ("Copied"). No fix deletes your data or
touches a key.

### Sync through iCloud (new)

Settings → More Settings → Interface and sync → **Sync through iCloud** (off by default) keeps your settings, jargon list, custom commands and the
words pinyin learned the same on all your Macs, through your own iCloud Drive: nothing else to sign in to, nothing through
our servers. It needs iCloud Drive (System Settings → Apple Account → iCloud); without it the switch stays off and says
so, with a button that opens that pane.

Once it's on, Settings shows one status row with a ⋯ menu (Sync Now; API keys and passwords; Remove from iCloud…), and
one switch under it: Hidden words and recent questions. Learned words sync with no switch of their own; turned off in the config, they show with Restore Default.

| What | What syncs | Default |
| --- | --- | --- |
| Settings | the settings in `config.json`: languages, the AI commands' presets (`presetCommands`), the action key, the magic key, typing out, per-app settings, hiding sensitive information (its switches), the AI provider and model (never a key) … | on |
| Jargon and custom commands | your jargon list and `customCommands` | on |
| Learned words | what pinyin learned from your choices (Rime's user dictionary, through librime's user-dictionary sync), words picked from a personal dictionary too, and your English words, added or learned (`englishWords`), and the candidates you removed (`removedCandidates`); your own Rime files, such as custom phrases, and the personal dictionaries themselves stay on the Mac | on |
| Hidden words and recent questions (one switch) | the words you hide from the AI, and `@question`'s recent questions and answers (while "Remember recent questions" is on); iCloud Drive is end-to-end encrypted only with Advanced Data Protection | off |
| API keys and passwords (in the ⋯ menu) | your API keys and extensions' passwords, through iCloud Keychain, which is always end-to-end encrypted (needs Passwords & Keychain on in System Settings → Apple Account → iCloud) | off |

Settings and the jargon list and custom commands have no switch: they sync unless the config file says otherwise
(`"settings": false`, `"jargon": false` in `iCloudSync`), and then Settings shows them, with Restore Default. A config
with only one of hidden words and recent questions on (from before they were one switch) keeps it, and Settings says
which.

`iCloud Drive/AllInOneIME/settings.json` holds each setting with when it changed and on which Mac (a random id), and per
setting the newest change wins: a list (your custom commands) is one value, per-app settings go app
by app, and removing an app's settings is a change too. It syncs when the input method starts, about 5 s after you change
something, when iCloud brings a change from another Mac (and every 5 minutes), and on **Sync Now**; the learned words when
the input method starts, every 30 minutes (after a pause in typing) and on Sync Now. The status line says "Last synced
2 min ago", "Waiting for iCloud…" or the error.

- Turning it on, a Mac takes the settings in iCloud already; its own fill in only what isn't there yet. Its
  collections are merged instead: recent questions (both lists, newest first, a question once), hidden words, custom
  commands (by name; iCloud's on a clash) and the jargon list's lines. The same when a switch under it is turned on for
  the first time. What you take out on another Mac afterwards (a custom command or hidden word deleted) stays out. It
  comes back once, and deleting it again sticks, when it came from the first Mac that turned sync on and that Mac was
  asleep while another Mac merged its list in, when it was deleted on a Mac still on 0.6.4, or when a Mac still on 0.6.4
  brings it back. A setting saved in Settings while a Mac is turning sync on is kept, and goes to the other Macs.
- Turned back on after it was off: what iCloud changed meanwhile comes in (also where this Mac changed it too), what only
  this Mac changed goes up, and a collection it added to meanwhile is merged, never dropped.
- Recent questions of two Macs are merged; "Forget" on one Mac forgets every question asked before it on the others too.
  Turning "Remember recent questions" off deletes them on that Mac only, and turned on again, the other Macs' questions
  come back to it. A Forget made while a Mac doesn't sync the recent questions (or doesn't remember them) is that Mac's
  alone.
- Turning off hidden words and recent questions leaves what was synced in iCloud until you remove it with **Remove from
  iCloud…** (below).
- A value from another Mac that this one can't use (a provider without a key here, an AWS profile it doesn't have, a value
  out of range) isn't applied: the status line and Troubleshoot (Settings → About) say which.
- A file iCloud hasn't downloaded yet is waited for, never taken as empty; a `settings.json` that can't be read is set
  aside as `settings (unreadable …).json`, never overwritten. Settings of a newer version are kept as they are.
- A custom `suggestions` command from another Mac runs nothing on this one until you allow it once in Settings → Commands
  → Your Commands, which shows the program it would run (a notice says when one comes); a change of its program on another Mac
  asks again. What you allowed stays on this Mac. `run` commands are as they were: they run only when you run them.
- API keys and passwords go through iCloud Keychain, not iCloud Drive: with "API keys and passwords" on (in the ⋯ menu,
  while sync is on), a key saved or replaced on one Mac is there on the others. It's off by default: turning on sync alone moves no
  key, and nothing moves until you turn the row on. Turning it on moves this Mac's keys from the login
  keychain into iCloud Keychain (macOS then no longer asks for your login password for them after an update); turning
  it off copies them back into the login keychain and leaves them in iCloud Keychain for your other Macs. Keys that don't
  sync stay in the login keychain, as before, and so does the AllInOneIME Cloud sign-in, which never syncs: each Mac
  signs in itself. When two Macs have different keys, the one saved last wins (by when it was saved, which every copy
  keeps). The other isn't deleted: it's kept in its Mac's login keychain as a replaced copy (under "AllInOneIME replaced
  API key", its name ending in "(replaced)"), which is never used. A key that moves into iCloud Keychain keeps one too,
  in case another Mac's different key arrives over it. There is one replaced copy per key on each Mac: a later one
  replaces it. Removing a key while it syncs removes it on every Mac that syncs keys (the question says "all your Macs"),
  and this Mac's replaced copy; a Mac with "API keys and passwords" off, or one still on 0.6.4, keeps its own copy, and
  puts it back if key sync is turned on there later (the question says so too). On a Mac with it off, Remove… removes the key and its replaced copy from that Mac only (the
  question says "this Mac"), and the copy in iCloud Keychain stays for your other Macs. A key that macOS wouldn't let
  AllInOneIME read without your login password when it was to move stays in the login keychain until it's next used:
  if macOS then asks and you allow it, it's used again, even if it was removed on another Mac. If you remove it or turn
  key sync off on this Mac while macOS asks for the password, it is neither put back into iCloud Keychain nor left as
  a replaced copy. Each key still goes only
  to the host it was saved for. While keys sync, `allinoneime-cli` and versions before 0.6.5 don't see them in the
  keychain. A build without the provisioning profile (a development build) keeps keys in the login keychain and can't
  sync them: the row says so.
- Never synced: the AllInOneIME Cloud sign-in, AWS credentials (in `~/.aws`), extension sources (they run code: each Mac decides),
  extension folders and plugins (paths on each Mac), what the input method learned on this Mac (see Privacy) and the
  recent apps, window state, Autocomplete (its switch and each app's choice: each Mac's own), Suggestions' switches (More Settings → Suggestions' and each app's), the plugins'
  completions turned on and their preferences (`completionSources`, `pluginPreferences`), the custom commands from
  another Mac still awaiting Allow (`unconfirmedCommands`), clipboard history and its settings (`clipboardHistory`,
  `clipboardHistoryLimit`), your name (`yourName`), and the sync switches themselves (each Mac's own). What a
  suggestion row inserts and Code's language do sync, with the settings.
- Turning it off stops syncing and leaves everything as it is, on this Mac and in iCloud. **Remove from iCloud…** in the ⋯
  menu takes all of it out of iCloud: its confirmation lists what goes (the settings, custom commands and jargon list,
  learned words, hidden words and recent questions), then the folder goes to the Trash and sync turns off on this Mac;
  what is on this Mac stays, and API keys stay in iCloud Keychain. Other Macs still syncing put theirs back: turn it off
  there first.
- The settings search's Change: … ("sync through iCloud") turns it on or off; what syncs is only chosen in Settings →
  More Settings → Interface and sync. In the config: `iCloudSync` (`enabled`, `settings`, `jargon`, `learnedWords`, `hiddenWords`, `recentQuestions`, `keys`).

## This week's stats (new)

<img src="docs/en/week-stats.png" width="520" alt="This week's stats as a picture: 132 commands, 18% more than the same days last week, 12,340 characters typed, bars Monday to Sunday, the commands run most, where they came from and the clipboard history pastes">

How much you use AllInOneIME, week by week, and a picture of it to share. Settings → This Week (the first page in the
sidebar) shows the calendar week, from the first day of the week your Mac is set to (System Settings → General →
Language & Region), in your time zone:

- How many commands you ran, and how that compares with last week up to the same weekday ("↑18% vs. the same days last
  week"; nothing when last week had none on those days; the first week says it's compared from next week on and which
  day counting started). How many days you used it, and in how many apps.
- How many characters you typed through AllInOneIME, under that ("12,340 characters typed"; not shown while there are
  none): each Chinese character picked, each letter, digit and punctuation mark typed through it, never spaces or line
  breaks. Not what commands, AI answers, snippets, autocomplete or clipboard history put in (only what you typed
  yourself), nothing while secure input is on (password fields), nothing where the input method lets every key
  through (without a language pack).
- A bar for each day, today named; days still to come and days without a command as a short gray bar.
- The 5 commands run most, each with its own icon and color as the command list shows it, then "4 more commands, 32
  runs in all" (or, with few, where to find every command: type @ at the start of a line).
- Where they came from: your own commands, built-in ones and plugins (script extensions count as plugins), as a split
  bar, and how many of them sent a request to an AI provider.
- How many times you pasted from clipboard history: counts only, never what was pasted.

Last Week shows the whole week before. **Copy Image** puts the card on the clipboard as a picture (640 × 540 points, PNG
at twice the pixels, light or dark as your Mac is, in the first person: "This week I used"), **Save as Image…** saves it
as a PNG. **Hide my command names in the image** shows your own commands there as "My command 1", "My command 2" … (the
page keeps their names); it's remembered by the page, not a setting in config.json. A command run with one @ counts as the
command it ran. `@stats` shows the same in the @ list, and the menu bar panel has a card for the week.

What is kept, on this Mac only, is counts and command names, never what you type: each command run (its name, where it
comes from, whether it used AI), per day; the apps it ran in, as salted hashes of their bundle IDs (only how many is
shown); clipboard history pastes; the characters you typed, as one number a day (counted as they go in, in memory). A
command of your own that you delete or rename loses its name there: its runs stay in the totals, as earlier commands.
Never what you typed, a command's text, what was pasted, or a time finer than the day. Nothing is counted during secure
input or in a field AllInOneIME knows is a password field. See [Privacy](#privacy).

## Menu bar panel

<img src="docs/en/panel-swipe.png" width="520" alt="The menu bar panel: widgets on frosted glass, reminders as a to-do card, notes on a sticky note, this week's commands, Claude tasks, background commands and autocomplete; a task swiped left shows its Remove button">

Click AllInOneIME's icon in the menu bar (the ∞-and-cursor mark, without a box; the boxed one is the input source) and the panel drops down under it, its widgets side by side on one pane of glass; a click elsewhere closes it:

- Reminders, as a to-do card: the reminders not done yet in the AllInOneIME list of Reminders (`@reminder` adds to that list), the soonest due first, 8 shown, how many at the top; click the circle to tick one off, or the title to open Reminders.
- Notes, on a sticky note: the notes saved with `@note`, the newest 5; click one to open it where it went: in Notes, in Obsidian or the file's own app, or the Notion page. A file that's gone is no longer listed.
- This Week: the commands run this week, big, how that compares with last week ("↑18%") and the days so far as a line; click it for Settings → This Week (see [This week's stats](#this-weeks-stats-new)). Not shown before the first command is counted.
- Autocomplete: its switch, with the model it asks, where the text goes and how many suggestions were shown and taken (see [Autocomplete](#autocomplete-beta-new)).
- Claude Tasks: like `@tasks`, the background Claude tasks (what `@agent` hands off to Claude Code), up to 30, 5 shown at a time: scroll for more, or search their titles and replies in the search box; with their progress as a ring and the first line of the last reply; click one to open it in Terminal and go on.
- Background Commands, while there are any: your commands running in the background (`background`) and those done lately; click one to see what it printed.

Swipe a row (a note, a reminder or a task) to the left with two fingers to show its Remove button, or all the way to remove it at once; with a mouse, right-click it. Removing only takes it off the panel: the note stays in Notes, the reminder in Reminders (not completed), the task in Claude Code.

The header has the counts (like "2 reminders · 1 task running"; tasks waiting for you are counted apart, like "1 waiting for you") and a refresh button.
The panel is at most 600 points tall, and never taller than your screen leaves room for under the menu bar and above the Dock; with more than fits, the cards scroll and the header stays where it is.
It never takes the focus from the app you're typing in: ticking off a reminder or refreshing leaves that app in front; only the Claude tasks' search box, once clicked, takes the keyboard.
The icon is shown by default; turn it off with "Show in Menu Bar" in Settings → More Settings → Interface and sync.

What it reads, and when:

- Notes: the list is the panel's own record (kept while it's closed too), and Notes is never launched: only when Notes is running already, and AllInOneIME was allowed to control it before, does the panel check it for edited titles and deleted notes.
- Reminders: the AllInOneIME list is read when the panel drops down, every 60 seconds and when reminders change. The panel never makes macOS ask for access by itself: if macOS hasn't asked you yet, it shows "Allow Access to Reminders", and only that button asks; if you said no, it shows "Open System Settings".
- Claude tasks: the panel runs `claude agents` only while it's down: once when it drops down, on Refresh, and when `@agent` hands off a task; and every 15 seconds while a task isn't done yet, no longer once they're all done. The last replies are read from the end of Claude Code's transcripts on this Mac (`~/.claude/projects`), and only when a transcript has changed.
- While it's closed, none of this runs; it only keeps a record of the notes `@note` saves.

## Input and translation

On Settings → Common and in More Settings → Input and keys:

- **Input languages**: one to five of English, Chinese, French, Korean and Hindi, as chips at the top: Add… adds one (up to five), drag a chip to reorder, ⊗ removes one. Each one's options are in a section under its name, below the chips. A new install starts with English only. New text fields start in the first; tap Shift for the next, in their order; with one, Shift doesn't switch.
  - **French** types with its own keyboard layout: AZERTY unless you pick another in its section. Its dead keys (^, ¨, `, ´, ~) compose from it too.
  - **Korean** types Hangul in the 2-set (Dubeolsik) layout, each syllable put together as you type (g k s → 한); Shift gives ㄲ ㄸ ㅃ ㅆ ㅉ and ㅒ ㅖ.
  - **Hindi**: type the words as they sound in Latin letters and get Devanagari (namaste → नमस्ते). Common words are spelled as Hindi writes them; otherwise Space inserts the first spelling, a digit another, ⏎ the letters as typed, and "." the danda (।).
  - A command's name, `@open`'s text and code (`@js`, your own `run` commands) are typed in letters whatever the language; it comes back after the command.
  - `@improve` keeps a Korean, Hindi or French sentence in its own language, and `@translate` translates it into your languages (French is told apart from English when it's one of your input languages). The same for Japanese, though it's no input language: a selected or pasted text with kana in it (`東京駅で待ってます`, `ありがとう`) is Japanese, so `@improve` rewrites it in Japanese and `@translate` translates it into all your languages, Chinese and English included; kanji alone count as Chinese.
- **Code** (new): an input for writing code, after the languages and apart from them: added with Add… → Code, its chip after the languages ("Code · Python"), with its coding language (Python, Java, Go, TypeScript, JavaScript, C or C++). Tap Shift through the languages, then Code (Chinese → English → Code). You type letters, and the rows offer that language's keywords and snippets; see [Suggestions and Code](#suggestions-and-code-new).
- **Language packs**: the app comes with English (and French, which needs only macOS's layout). Chinese, Korean and Hindi are packs you download when you add them: adding Chinese downloads its dictionaries (about 34 MB, 125 MB unpacked) with a progress bar, and pinyin works as soon as it's done, without a restart; Korean's pack (its key table and how jamo make syllables) and Hindi's (its letters and common words) are a few kilobytes. A pack is dictionaries, tables and schemas, listed in a signed index and checked against its SHA-256 before it's used, like plugins; the Chinese pack (from its 1.1.0) also has rime-ice's Lua scripts, which its schemas use (dates, the calculator, the lunar date…): code, which runs in the input method with your user account's rights, trusted because the language packs' key signed it (see [Privacy](#privacy)); nothing else in a pack runs. The app itself carries nothing GPL, only its own two Lua filters (the shape codes' and the removed candidates'), which it links in beside them; with a pack from before 1.1.0 it puts a stand-in of its own that does nothing in the place of each of rime-ice's scripts the pack's schemas, or your own schemas and patches in the Rime user folder, name, so that pinyin types as before. Each language's section shows its pack (version, size, where it came from) with Remove…, and removing the language offers to remove its pack. The Chinese pack updates itself: when the app starts and when it checks for its own updates (Settings → About → Check for updates automatically, which turns this off too), a newer Chinese pack made for this version is downloaded and installed in the background, checked the same way, and pinyin goes on with it without a restart; nothing is shown while it happens, and a pack you removed is never downloaded. If that fails three times in a row (it tries again at most every six hours), or something you picked needs a newer pack (Quick and the Cangjie shape codes need the Chinese pack 1.1.0), Settings → Common says the pack needs an update, and its Download gets the newer version (if there's none yet, the pack you have stays). Until the Chinese pack 1.1.0 is there, pinyin types as before, without the features of rime-ice's scripts (dates and times `rq` `sj` `xq`, the lunar date `nl` and `N…`, the calculator `cC…`, `R…` capitals, `U…` Unicode, `uuid`, and the rest). Updating from 0.6.1 or earlier keeps Chinese without a download: the installer keeps the dictionaries the old version came with.
- **Candidate layout**: for picking words, pinyin and Hindi candidates are side by side by default (Horizontal), like the system's own input methods: ← → choose and ↑↓ (or - =, or the wheel over the panel) turn the page. In pinyin (full, double pinyin and Zhuyin), Wubi 86 and Quick, ← → move the caret in what you typed first, as macOS's own Pinyin does. The pinyin line shows what you typed in syllables (`zhe shi xi tong pin yin`); with the first candidate chosen, ← moves the caret back to the syllable boundary before it, from inside a syllable to its start (`zhe shi xi| tong pin yin`), and → moves it on a letter, the syllable it is inside shown letter by letter (`zhe shi xi t|o n g pin yin`), the candidates then for what is before it (in Wubi 86 and Quick, whose codes have no syllables, ← → move a letter: `wqvb` → `wqv|b`); at the start ← does nothing. With the caret at the end, → goes on to the next candidate, ← back, and ← on the first moves the caret again; the caret isn't drawn while you choose among the candidates. Typing goes in at the caret, ⌫ deletes before it, Space or a digit picks as usual. ⌥← ⌥→ move the caret a syllable in either layout (in Wubi 86 they go to the code's start and end; in Quick they move one character's code at a time: `of hi|` → `of|hi` → `|of hi`), ⌘← ⌘→ (or Home and End) go to the start and the end of the pinyin or code (⌘← ⌘→ while you choose among the candidates too), and a click in the pinyin line puts the caret between the letters you click. Choose Vertical in Settings → Common → Candidate layout for one under the other (↑↓ choose, ← → turn the page). The command list and the results are always vertical.
- Candidates, notices and the Translate as You Type chip appear without window animations. Committing a word hides its candidates immediately; the window is reused during continuous typing and closes after 400 ms of idle time.
- **English words in pinyin** (with Chinese input): type a few letters and the English words they start come up among the candidates: bedr → Bedrock, and bedrock → Bedrock first (Space puts it in). Besides rime-ice's own English words: yours (English Words, in English's section, or in Chinese's without English: you add and remove them there), the English terms of your jargon list, and about 220 product and technical words rime-ice lacks (Bedrock, SageMaker, DynamoDB, LangGraph…). A word whose letters are all you typed comes first, unless they're pinyin too (xiaomi: second); a longer one second, or after the page while what you type may still be pinyin. The same letters put in as typed twice (bedrock ⏎, or a tap of Shift) are learned, with no command, and so is a word you type twice in English mode (after a tap of Shift; English mode itself is as it was, nothing shows there); the first time they're only remembered, until the app quits. In English mode a word is the letters between a space or a mark and a space, ⏎, a mark or a tap of Shift back to Chinese; not one you edit with ⌫ (while typing it or right after), one with a digit or a mark inside (example.com, don't, abc123), or one with a capital first (a name, a sentence's first word). Never in password fields, terminals and SSH clients, remote desktops and virtual machines, password managers, or apps with No AI (a terminal inside an editor, VS Code's say, can't be told from the editor); a password field that doesn't turn on secure input (on some web pages and in some Electron apps) can only be told apart with Accessibility, so nothing typed in a field is learned without it (System Settings → Privacy & Security → Accessibility), nor until it has confirmed that the field isn't a password field; never pinyin (rime-ice's corrected spellings too: zhogn; and your fuzzy pinyin), nothing that looks like a key or a number or holds one of your hidden words (switch: Settings → More Settings → Privacy → "Learn English words"). A word you add that looks like a key, a card or phone number or an IP address is refused; adding one it learned makes it yours. They sync through iCloud with the learned words, merged by their letters; past 2,000 the oldest learned go first, never one you added. Privacy: learning looks at every word you type in English mode, on this Mac only, and sends nothing anywhere for it (no AI either); a word typed once stays in memory until the app quits, a word learned goes into your config file (`englishWords`) and leaves this Mac only when Sync through iCloud is on with the learned words (Settings → More Settings → Interface and sync), as the other learned words do. What the guards can't tell from a word (a password in a field that isn't a password field, all small letters, typed twice) could be learned: the list in Settings shows every word, ✕ removes one, and the switch turns learning off.
- **Typing** (with Chinese input, new): Full pinyin (each syllable spelled out: nihao) or Shuangpin, each syllable in two keys, in one of the schemes rime-ice ships: Xiaohe (nihc → 你好), Ziranma, Microsoft, Sogou, Zhineng ABC, Pinyin Jiajia or Ziguang. Pick Shuangpin under Settings → Common → Chinese typing, and the scheme in Shuangpin scheme right below it (shown only while Shuangpin is chosen; Xiaohe the first time, then the one you used last). Settings search finds them as shuangpin, 双拼 or a scheme's name. Nothing is downloaded: the schemes come with the Chinese pack, and the one you pick is deployed beside full pinyin in a second or two; the next key types with it, no restart. Your learned words (both share them), removed candidates, personal dictionaries, Characters, fuzzy pinyin (its pairs apply before the scheme's keys), English words among the candidates and every AI feature work as with full pinyin. The candidate box's top line shows what Rime shows for the scheme (Xiaohe's nihc as ni hao). After the magic key, the letters are still matched as command and app names as you type them, and the candidates line under the commands is the scheme's. Each scheme gets the same patch as `rime_ice.custom.yaml`, in a file of its own (`double_pinyin_flypy.custom.yaml` for Xiaohe), and the schema list (`default.custom.yaml`) names it; neither is written over a file of your own (with a `default.custom.yaml` of your own, add the scheme's schema to its `schema_list` yourself: `- schema: double_pinyin_flypy` for Xiaohe).
- **Shape codes** (辅助码, with Chinese input, new): to narrow the candidates down to a character, type its pinyin, then `` ` `` or a tap of the right ⌥, and the first one or two letters of its shape code: with Moqi, `` yu`da `` leaves 鱼 first. Pick the table under Shape codes, below Characters: Off (the default), Moqi (墨奇码), Xiaohe shape (鹤形), Wubi 86 (五笔 86) or Cangjie (仓颉). With Characters set to Traditional, you type Wubi 86's and Xiaohe shape's code for the character's Simplified form (their tables are built on Simplified characters), and Moqi's and Cangjie's for the Traditional character shown. A character is listed when its code starts with the letters typed, a word when any of its characters is (the words whose first character is, first), and nothing else; after `` ` `` each character shows its codes beside it. Picking puts in the candidate alone (the `` ` `` and the letters go with it), and Backspace takes back the letters, then the `` ` ``, then the pinyin. It works with full pinyin and every Shuangpin scheme (Microsoft's and Sogou's `;` stays a final), not with Zhuyin, Wubi 86 or Quick (hidden there). With a table on, `` ` `` is the shape codes' in pinyin: rime-ice's own `` ` `` lookup by the radicals' pinyin (`` ni`ren `` → 你) is off until you turn them off again; `` ` `` with nothing typed is as before. The right ⌥ pressed and let go on its own (no other key or modifier, no click, not held into dictation) is `` ` `` only while pinyin is typed with a table on, and that tap is the input method's alone (the app gets neither that press nor that release of ⌥): otherwise it is as before, the app's as well, and with the action key Tap ⌥ it stays the action key (`` ` `` still works). It is HowcanoeWang/rime-lua-aux-code's filter with its tables: Moqi's, Xiaohe's and Wubi 86's come with the app, Cangjie's with the Chinese language pack (its version 1.1.0 or later: the table is made from rime-cangjie's, whose header says GPL, and the app has no such file). With an earlier pack, Settings → Common says the Chinese language pack needs an update, with Download, and `` ` `` stays rime-ice's until it's there. 自然码's table isn't offered: it has no license and isn't for commercial use. The patch (`rime_ice.custom.yaml`, and the Shuangpin scheme's) gets the filter in place of rime-ice's and its `aux_code` settings.
- **Zhuyin** (with Chinese input, new): Chinese typing → Zhuyin (注音) types Bopomofo on the Standard (Daqian) layout macOS's own Zhuyin uses: 1 ㄅ, q ㄆ, a ㄇ, z ㄈ, 2 ㄉ…, Space the first tone, 6 ˊ, 3 ˇ, 4 ˋ, 7 ˙ (su3cl3 → 你好). Settings search finds it as zhuyin, bopomofo, 注音 or 大千. It is Rime's own Zhuyin, rime-bopomofo's `bopomofo` schema on rime-terra-pinyin's dictionary (with the rime-stroke and rime-essay data it needs, all LGPL-3.0), which the app carries: nothing to download beyond the Chinese pack, and the first time you pick it its dictionaries are built in a couple of seconds. While a syllable is composed, digits and , . / ; - are its keys, not picks: ↑↓ (← → in a row, which move the caret in the Bopomofo first, as in pinyin: see Candidate layout) move among the candidates, Space after a tone or ⇧1–⇧0 pick one (so does a digit right after a tone, as rime-bopomofo has it), and ⏎ inserts what is composed. The candidate box's top line shows the Bopomofo (ㄋㄧˇ ㄏㄠˇ). It types the Characters you set: picking Zhuyin when you never picked Characters sets them to Traditional (Taiwan) (Taiwan's forms: 為, 裡), and you can change them (Simplified is converted too). Removed candidates work as with pinyin; the words Zhuyin learns are its own (not full pinyin's). Not in Zhuyin: fuzzy pinyin, personal dictionaries (pinyin vocabularies) and English words among the candidates (Latin letters are Zhuyin keys); A tap of Shift inserts what is composed, converted (你好, not su3cl3, as macOS's own Zhuyin does), and goes to English mode, which types English as before. AI commands, `@question`, clipboard history, autocomplete and Translate as You Type work as with pinyin; a follow-up after AI results (`@question`'s next question, a refine) starts with any key that starts a syllable, digits and marks too (1 ㄅ, - ㄦ), while 3, 4, 6 and 7 still pick. After the magic key you type Zhuyin as pinyin is typed there: the keys are matched as command and app names as you type them, and the candidates line with the commands is Zhuyin's (a key that starts a syllable, - ㄦ too, starts the text right after the key). It gets a patch of its own (`bopomofo.custom.yaml`: the characters, the removed candidates and Shift, without rime-ice's custom phrases), and the schema list names it; neither is written over a file of your own (with a `default.custom.yaml` of your own, add `- schema: bopomofo` to its `schema_list` yourself).
- **Wubi 86** (with Chinese input, new): Chinese typing → Wubi 86 (五笔 86) types Chinese by the characters' shapes, up to four letters a character: g 一, gggg 王, trnt 我, wqvb 你好. Settings search finds it as wubi, 五笔 or 86. It is Rime's own Wubi, rime-wubi's `wubi86` schema and dictionary (LGPL-3.0), which the app carries: nothing to download beyond the Chinese pack, and the first time you pick it its dictionary is built in a couple of seconds. Its keys are letters, as pinyin's, and its candidates are in the panel as every way's: the first row chosen, ↑↓ move (in a row ← → move the caret in the code a letter at a time first, then the highlight, as in pinyin: see Candidate layout; ⌘← ⌘→ go to the code's start and end, and a click in its line puts the caret there), Space or a digit puts one in (with the caret moved back, the candidate for the letters before it, the rest still typed), Esc drops what is typed. A code with one candidate left waits for you too: nothing goes in by itself at four codes, as in the other ways. `z` then pinyin looks characters up in full pinyin's dictionary, each with its Wubi code beside it. Punctuation is pinyin's (`;` after a code too). It types the Characters you set (Traditional ones converted, with Taiwan's or Hong Kong's quotation marks); removed candidates work as with pinyin, and the words Wubi learns are its own (not full pinyin's). Not in Wubi: fuzzy pinyin, personal dictionaries (pinyin vocabularies), shape codes (hidden) and English words among the candidates (the letters are Wubi codes). A tap of Shift inserts what is composed, converted (王, not gggg), as in Zhuyin, and goes to English mode. AI commands, `@question`, clipboard history, autocomplete and Translate as You Type work as with pinyin; after the magic key the letters are matched as command and app names as you type them, and the candidates line under the commands is Wubi's. It gets a patch of its own (`wubi86.custom.yaml`: the characters, the removed candidates and Shift, and rime-ice's punctuation and dictionary in place of the files rime-wubi's schema takes from other repositories), and the schema list names it; neither is written over a file of your own (with a `default.custom.yaml` of your own, add `- schema: wubi86` to its `schema_list` yourself).
- **Quick (Sucheng)** (with Chinese input, new): Chinese typing → Quick (速成, also called Simplified Cangjie or 簡易) types each character with the first and last letters of its Cangjie code, one or two letters a character: a 日, ab 明, of 你, hi 的 (我 second), x 的, z 我; ofhi types 你的 as a phrase. Settings search finds it as quick, simplified cangjie, cangjie, sucheng, jianyi, 速成, 簡易, 簡易倉頡 or 簡化倉頡. It is Rime's own Quick, rime-quick's `quick5` schema and dictionary with rime-cangjie's Cangjie table they are made from (LGPL-3.0), which come with the Chinese language pack (its version 1.1.0 or later; the app itself has no file whose own header says GPL, as that table's does): nothing to download beyond the Chinese pack, and the first time you pick it its dictionary is built in a couple of seconds. With an earlier pack, Settings → Common says the Chinese language pack needs an update, with Download, and pinyin types as before until it's there. It works as Wubi 86 does: its keys are letters, and its candidates are in the panel as every way's: the first row chosen, ↑↓ move (in a row ← → move the caret in the code a letter at a time first, then the highlight; ⌘← ⌘→ go to the code's start and end, and a click in its line puts the caret there), Space or a digit puts one in, Esc drops what is typed, and a code with one candidate left waits for you. The candidate box's top line shows the letters you typed (`of hi`), not Cangjie's radicals. `` ` `` then pinyin looks characters up in full pinyin's dictionary. `'` ends a code; punctuation is pinyin's (`;` after a code too). Its dictionary is in Traditional characters: picking Quick when you never picked Characters sets them to Traditional (Hong Kong), and you can change them (Taiwan's, or Simplified: converted). Removed candidates work as with pinyin, and the words Quick learns are its own (not full pinyin's). Not in Quick: fuzzy pinyin, personal dictionaries (pinyin vocabularies), shape codes (hidden) and English words among the candidates (the letters are Quick codes). A tap of Shift inserts what is composed, converted (你, not of), and goes to English mode. AI commands, `@question`, clipboard history, autocomplete and Translate as You Type work as with pinyin. It gets a patch of its own (`quick5.custom.yaml`: the characters, the removed candidates and Shift, the letters in its line, and rime-ice's dictionary for the lookup in place of the one rime-quick's schema takes from another repository), and the schema list names it; neither is written over a file of your own (with a `default.custom.yaml` of your own, add `- schema: quick5` to its `schema_list` yourself).
- **Characters** (with Chinese input, new): Simplified, Traditional (Taiwan) or Traditional (Hong Kong), under Chinese → Characters. Traditional (Taiwan) types Taiwan's characters and words (ruanjian → 軟體, wangluo → 網路, xinxi → 資訊), Traditional (Hong Kong) Hong Kong's characters (軟件, 網絡), and with either `"` and `'` give 「」 and 『』. Until you pick one it follows your Mac's preferred languages (Hong Kong's Chinese: Hong Kong; other Traditional Chinese, Taiwan's or Macau's: Taiwan; any other: Simplified), the candidates too once you change them (from the next text field). It applies everywhere, not only to the candidates: `@improve` and the other AI commands keep the characters the text is written in: what you type stays Traditional (the AI is told Taiwan's or Hong Kong's), a Simplified selection stays Simplified; `@translate` and Translate as You Type take Traditional Chinese as the language you type (translating into Traditional Chinese is skipped, the chip says 繁), and Chinese (`zh`) is called Simplified Chinese in the languages to translate into (the chip says 简): from Traditional characters it's a translation. Text you didn't type (a selection, the clipboard) goes by its own characters: a page in Simplified characters you select is translated into Traditional Chinese, and with Simplified chosen, Traditional text into Chinese; `@reply` answers in your characters when it answers in Chinese; a screenshot's text is read as Traditional Chinese first, and `@reminder` reads Traditional dates (下個禮拜五下午三點, 兩個小時以後). The input menu and Settings call the input "Chinese (Traditional)". A change deploys the dictionaries again in a second or two. The conversion is OpenCC's (its `s2twp` and `s2hk`, on this Mac; the data comes with the app). It swaps whole words, so a few Simplified words only have their Taiwan form (运行 → 執行, never 運行). Like fuzzy pinyin, it goes into `rime_ice.custom.yaml`, never over a file of your own.
- **Fuzzy pinyin** (with Chinese input): sounds you don't tell apart typed either way, e.g. z ↔ zh, n ↔ l, in ↔ ing. Under Chinese, turn on "Fuzzy pinyin" and pick the pairs; the dictionaries are deployed again in a second or two. It writes `rime_ice.custom.yaml` in the Rime user folder, and never over a file of your own there.
- **Personal dictionaries** (Chinese input): Settings → More Settings → Input and keys → Chinese → Personal Dictionaries → **Import or Update…** adds a UTF-8 Rime `.dict.yaml` vocabulary file alongside rime-ice. The list shows its Rime `name`, source filename and entry count; importing the same `name` again replaces its saved copy. Editing the source alone doesn't update it. Import, update and removal redeploy automatically, and Settings reports deployment progress or errors. Each one compiles pinyin's dictionary again (all of rime-ice's words with yours), which can take a minute or so; Chinese input pauses until it's done. What Rime built of them goes when the last one is removed. The Chinese language pack must be installed first. The dictionaries' copies stay on this Mac, outside iCloud sync and AI context; your source, custom Rime files and learned words are kept. But a word you pick from one is learned like any other: into Rime's user dictionary, which syncs to your other Macs with the learned words when that's on (Settings → General → Sync through iCloud), and stays after its dictionary is removed. If you have your own `rime_ice.custom.yaml`, the import is refused before any files change: back up and move that customization aside, or attach the dictionary manually in Rime to keep it.
- **Translate to** (`@translate`, in Settings → Common): add the languages to translate into (Spanish, French, German, Japanese, Korean, Chinese, Hindi, Bengali, Tamil and the other main Indian languages…) and drag them into order. Hindi typed in Latin letters ("aap kaise ho") comes back in Devanagari. `@translate` writes a line in each, in this order (three versions with only one); the sentence's own language is skipped. A new install translates into the first language in your Mac's preferred languages that isn't English; with English alone, `@translate` says there's nothing to translate into yet, and ⏎ on that notice opens Settings at Translate to, outlined (the sentence goes in as typed). Translate as You Type doesn't turn on then, and says where to add one.
- **Keyboard layouts**: French types with the layout picked in its section (`keyboardLayouts` in the config). For the other languages, under the input method macOS keeps your last Latin layout (AZERTY, QWERTZ, Spanish, US International…), so you type as usual, `@` included wherever your layout has it, and dead keys compose in a command's text too (⌥E then E → é, ^ then e → ê). Layouts without Latin letters (Russian, Hindi InScript) can't be used under an input method: switch to them with ⌃Space, or paste (⌃V) text into a command.
- `@improve` polishes without translating; `@translate @improve` together translates and polishes in one request. `improveTranslates` in the config makes `@improve` always do that (Settings shows it only while it is on, with Restore Default).

A personal dictionary can look like this (the entry fields are separated by **tabs**):

```yaml
---
name: my_vocabulary
version: "1"
columns: [text, code, weight]
...
星河项目	xing he xiang mu	100
蓝杉团队	lan shan tuan dui	200
```

Use lowercase Latin pinyin, spaces between syllables, and `v` for `ü`. Weight is optional and must be a finite, nonnegative number. Without `columns`, the order is `text`, `code`, optional `weight`; an explicit `columns` list can reorder those fields. `name` may contain Latin letters, digits, `-`, `_` and `.` (up to 128 bytes). A file can be at most 32 MiB. Files that depend on `import_tables`, omit pinyin codes, or use other column types or YAML directives are refused without changing the saved setup. This importer accepts vocabulary files; a full Rime configuration, custom-phrase shortcut table, or another vendor's binary dictionary needs a different workflow.

## AI commands (new)

An AI command is a name and a prompt. Two come preset, and you add your own; all of them are in one list in Settings →
AI → AI Commands, the presets first (marked Preset), and run in [one conversation](#ai-commands-in-one-conversation-new):

- `@improve`: polish the text, keeping its language and meaning, with no translation and no facts added; three versions:
  natural and fluent, more formal, shorter.
- `@translate`: into the languages of Settings → Common → Translate to. The app adds them to its request, whatever its
  prompt says: with two or more, a row in each, in that order, labelled with the language; with one, three versions in it.

Click a row to edit its name, its description and its prompt; Save keeps only what differs from the default, and an
edited preset has Restore Default. A preset renamed answers to its new name only (letters only, at most 24, no other
command's; `improve` and `translate` stay reserved); deleted, it's in no list and its name runs nothing until you add it
back from the same list. "＋ New AI Command" adds one of your own (a prompt command, stored in `customCommands` as
before); say in its prompt how many versions to give (one when it asks for one result). Your prompt commands are listed
here, no longer under Commands.

The rewrite styles of earlier versions are in `@improve`'s prompt now: upgrading, a config whose styles weren't the
default gets a prompt with one numbered line per style ("1. Formal: For managers and clients"), and the setting goes.
Restore Default then gives the default prompt. An app's own rewrite styles are no longer used (one prompt for every app;
they stay in `config.json`).

### Jargon list (your own terms)

When `@improve`'s prompt asks for jargon (it says "jargon" or 黑话, as the Jargon style of earlier versions does), you can
prepare a list of your own terms (for example, the phrases your team uses), and the model prefers them.

The list is a text file with one term per line, optionally followed by its meaning, separated by "=", a colon or a
Tab (you can copy two columns from a spreadsheet and paste them). Lines starting with `#` are comments:

```
PRFAQ = a new-feature proposal: the press release and FAQ, written first
COE = an incident review
two-way door = a decision you can undo at any time
```

Under "Jargon list" in Settings → AI → AI Commands (shown when `@improve`'s prompt asks for jargon), click "New" to create an empty list at `~/.config/allinoneime/jargon.txt` and open it;
if you already have a list file, click "Choose File…" to use it where it is (`jargonFile` in the config). Changes apply right away.
Only the first 150 terms are read. While `@improve`'s prompt asks for jargon, the list goes to the AI with its requests.

<img src="docs/en/panel-dark.png" width="420" alt="The candidate panel in dark mode">

## Translate as You Type

A prototype, to try. Hold Shift on its own for 1 second to turn Translate as You Type on (or off); a quick tap of Shift
still switches the input language. At 0.5 s a hint near the caret says "Keep holding → Translate as You Type", and at 1 s
"Translate as You Type on: Chinese → English · hold Shift again to turn off" (naming the language it translates into)
confirms it for about 1.5 s (turning it off:
"Keep holding → Translate as You Type off", then "Translate as You Type off"); let go before then and nothing changes.
Shift with a letter (a capital), with another key or with a click never turns it on. It doesn't run in
[Code](#suggestions-and-code-new): there a long press of Shift says "Translate as You Type isn't available in Code",
and while it's on a tap of Shift goes through the languages only. While it's on, the menu bar icon carries a small dot.
There is no command for it.

While it's on, what you type collects into a draft, with the languages on the chip by it ("ZH → EN"; 「中 → 英」 in the
Chinese interface). It translates into the language you picked last on its chip (below), in every app and after a
restart; until you pick one, into your first translation language in Settings (and back to that one when the language
picked is no longer among them). If you type only one language, it's passed over: typing English alone, with English
then French to translate into, it's French. The language you're typing when it comes on doesn't change it. ⏎ translates
the draft and the translation goes in at once, with no candidates to pick: the draft says "Translating…" meanwhile, and
nothing is sent (⏎ again is the app's own). ⇧⏎ inserts the draft as typed; Esc while it's translating stops it and keeps
the draft (⌫ stops it too, and deletes a character as on the draft); if it fails (the network, a refusal, secure input),
the draft stays with a one-line notice and ⏎ tries again. Text typed in the language it translates into (tap Shift to
English) goes in as typed.

While it's on, a small chip "ZH → EN" (「中 → 英」 in the Chinese interface) shows under the line you're typing in, in the
input method's own panel (the candidate panel: on top of the candidates while you type pinyin), so it never takes the
focus from the app. Click "ZH" to switch the input language, as a tap of Shift does. Click "EN" for a short list of your
translation languages, the current one checked, and click one: it's what it translates into at once (the chip and the
next translation follow) and from then on. The keys work as before; one closes the list.

- **Tone**: it follows the app: casual in chat apps (WeChat, Slack, Messages, Telegram, Discord, Teams, WhatsApp, Signal,
  LINE, Lark/Feishu), formal in mail apps (Mail, Outlook, Spark), natural elsewhere.
- **Apps**: switching to another app (one with no text field too) turns it off, with no notice, and coming back leaves
  it off, unless that app has "Always Translate as You Type" (「总是边打边译」) from an earlier version (`translateAlways` in
  its profile, see [Per-app settings](#per-app-settings-new)): there it comes on by itself. In an app with No AI it does nothing: text goes in as typed, with a notice; so
  does what you type while secure input is on (a password field).
- **Privacy**: as for `@translate`: sent only when you press ⏎, to your own AI provider, with sensitive information hidden
  when that's on.

## Autocomplete (beta, new)

<img src="docs/en/autocomplete.png" width="520" alt="Hello wor, then in gray: ld, how are you? and a small Tab key">

Pause while you write, and the rest of the sentence shows in gray right after the caret; **Tab** puts it in. Turn it on
with **Autocomplete (Beta)** in the input menu (the menu bar's input source menu) or in the
[menu bar panel](#menu-bar-panel), or type "turn on autocomplete" in the settings search and pick Change: …; it stays on
until you turn it off (`autocomplete` in the config).

- **Keys:** Tab takes the suggestion, only while it's showing; ⇧Tab, ⌥Tab and a Tab pressed within 120 ms of it
  appearing go to the app as usual (indenting, the next field, Jupyter's completion). Type along with it and it shrinks
  as you go, with no new request; type something else, press Esc, an arrow or any other key, or click, and it goes (Esc
  only takes it down, and means "not this one": it doesn't come back for that text in that app; the other keys do what
  they always do). ⌘Z right after Tab (the next key, within a few seconds) takes it back, and the suggestion counts as
  not taken.
- **When:** after a pause that follows how you type: half as long again as your usual time between keys (once it has
  seen a few), at least 350 ms with the model on this Mac (500 ms with a cloud provider) and at most 1.2 s; in an app
  where you wave suggestions away one after another (Esc, or typing past them), a tenth longer for each, up to twice as
  long after ten in a row. So nothing is asked while you type, only when you stop. Only at the end of a line that has a word to go on from (not one
  or two letters alone), never while pinyin or a command is being written (in Chinese it waits until the words are
  in; if they're the start of the suggestion, its rest comes back), never with text selected. Each key stops the request
  still running. Up to about 12 words or 25 Chinese characters, to the end of the sentence. The last 20 suggestions are
  kept, each for its text (before and after the caret) in its app, so retyping or deleting back shows one again with
  nothing sent: on the key that gets back to its text, with no pause, where the input method knows the text for sure
  (the field read at the last pause, what was typed since, no click, other key or stop of 3 seconds since), else after
  the pause.
- **Never:** in password fields (those Accessibility tells too, where secure input isn't on) and while secure input is on,
  in a text that looks like a code or a card number, in terminals, password managers, remote desktops and virtual
  machines, in apps with No AI, and while Translate as You Type is on.
- **What it sends:** the line the caret is on, whole, and before it the most recent sentences in that line's language,
  up to 200 characters, in their order; sentences in other languages are left out, with a line break where they were. So
  a Chinese paragraph above an English line doesn't go with it (the model would go on in Chinese), nor English above a
  Chinese line. Sentences end at . ! ? 。！？ and line breaks, and go by their script: Chinese (any Chinese character:
  "我原本计划明天去hiking，" is Chinese), Japanese (kana), Korean, Hindi, each other script, and Latin letters (English,
  French …) as one. After the caret, its next line with something on it, up to 200 characters, so that the model doesn't
  write it again. What it shows is still checked against all the text before the caret (up to 1,500 characters): a
  sentence already there isn't suggested again.
- **The model:** the AI provider you picked in Settings → AI, the one commands use, with its model and
  settings (Bedrock, Claude API, Gemini, OpenAI-compatible). Turning Autocomplete on is the choice to send it your text,
  so the switch says where it goes, on or off: the input menu's item and the menu bar panel name the provider and its
  model ("Autocomplete (Beta) · Claude API · claude-haiku-5-5") with the line "Each pause sends the caret's line and up
  to 200 characters before it in the same language (and 200 after) to …, hidden words removed" ("hidden words removed"
  when hiding sensitive information is on, as for commands); the search's Change: … says the same in its row. Nothing asks first and nothing is
  kept: pick another provider (in Settings, through its search's Change: … or on another Mac with iCloud sync) and the next
  pause asks that one. Each request is small: a dozen words back (48 tokens), no thinking where the model can be asked
  for none (Claude Haiku 5.5, Sonnet 5 and 5.5, Opus 5), the lowest effort otherwise; a slow model (one that always
  thinks, Claude Opus 5.5 or Fable, or a reasoning model) may answer later than a suggestion is still wanted (3 seconds),
  and then nothing shows: pick a fast one. Where the provider can't answer (no key, the network, a refusal) nothing
  shows, no other model is asked, and it says so once per text field. With **Apple Intelligence** picked, the model on
  this Mac (macOS 26 and later, loaded ahead when a text field takes the focus); where it isn't available nothing shows
  and the field isn't read (it says so once). With **AllInOneIME Cloud** picked, the model on this Mac too: its free
  requests a day are kept for commands, and a few minutes of pauses would use them up; turning Autocomplete on says
  "Uses Apple Intelligence; set your own AI provider for faster suggestions". Requests are cheap but frequent: a heavy
  day can be 1,000–2,000 of them.
- **Each app:** in an app where none of the last 30 suggestions was taken it stops by itself and says so once (kept on
  this Mac, with the rest of what it learns); turning Autocomplete off and on again (here, or through the search's
  Change: …) starts every app over. Code editors (Xcode, VS Code, Cursor, JetBrains…, where Tab indents and takes their
  own completion) are off. An app set to always or never in an earlier version keeps it (see
  [Per-app settings](#per-app-settings-new)); that choice is this Mac's own, as the switch is: it doesn't sync.
- **What it counts**, only on this Mac: suggestions shown and taken, how much of what was shown went in, how long they took
  to come up (90% within … ms), Tabs undone right away, apps where it stopped, times it was turned off within a day, the
  tokens a cloud provider read. The input menu's Autocomplete item and the menu bar panel show the first lines.
- The gray text sits on the caret's line as the candidate panel finds it, on the line's baseline, in the field's own font,
  and stops at the field's edge where Accessibility tells the field's frame; too close to it for a few of its
  characters, it doesn't show at all, and Tab is the app's. Where a text field doesn't tell where its
  caret is, or tells two places more than a line apart, the suggestion is a line of the candidate panel instead ("Tab").
  Where it can't read its text (WeChat), what you typed into it since it took the focus stands in; a click forgets it.

## Suggestions and Code (new)

Rows in the candidate panel as you type, from plugins and, in Code, from the language you code in; **⏎** or **Tab** puts
one in.
They take the place of [autocomplete](#autocomplete-beta-new)'s gray text while they show.

- **Your own program:** a custom command of type `suggestions` is a source too, its prefix and its items yours: a program
  that prints `match⇥title⇥url` lines ([Suggestions from a program of your own](#suggestions-from-a-program-of-your-own-new)).
  It's used by its prefix alone, never from the @ command list.
- **Script extensions (0.6.7.1):** a script extension's command can be a source as a plugin's completions are: one line
  in its script, `# @allinoneime.completion {"prefix": "TCK-", "list": true}`, or `"completion"` in its bundle's
  `extension.json`. Its script prints the items, run in the background with `ALLINONEIME_COMPLETION=load` (and, with
  `query`, `query` and what follows the prefix as its one argument); it's on by default (0.6.7.2): your own extension's
  as it loads, an extension source's once you add the source. Its switch is in Settings → Commands, under the command,
  which says it runs the script in the background and, with `query`, gets what you type after the prefix, with its last
  refresh, items, last error and Refresh now; one you turn off stays off. Being on pins the extension and, as for a
  plugin, its `query`, prefix, `queryMinChars` and `compare`. A change to an extension of your own never turns it off,
  nor an update from an extension source you marked **Trust its updates**. From any other source, a change to any file
  of the source's repository (not only the bundle) or to those terms turns it off again, and Settings says so, and one
  an update adds waits for you; a repository of more than 2,000 files or 20 MB can't be checked, so its suggestions
  can't be on.
  The example bundle `bookmarks` has one: `bm.sw` → `[Swift](https://www.swift.org)`
  ([docs/extensions.md §11](docs/extensions.md#11-completions)).
- **Plugins' completions:** a plugin declares what it completes after a prefix, `#12` for `@github`'s issues, or a whole
  12-digit AWS account id with no prefix. Its list is kept on this Mac (loaded again every 15 minutes or so while you
  use it, never when you haven't for a week), and some also look up what you type, from 2 characters after the prefix,
  so a brand-new issue shows too. Every item that matches is a row, up to 100: the ones you picked before first (by how
  often and how recently), then the source's order. The panel shows 5 at a time; with more, the footer says which
  (`6–10 / 23`, as in the command list). The footer names the source, and the list's age when it's older than 10
  minutes. It works in English and in pinyin: `#`
  typed while pinyin is composed puts the words in and starts the token; a prefix of letters and a dash (`PROJ-`) typed
  in pinyin goes in as typed once its dash is typed (its letters aren't made Chinese), and the digits after it are
  typed. What you typed stays as typed; only the rest goes in (`#12` and the row `#1234 Fix login` add `34 Fix login`).
  A row whose text doesn't start with what you typed (a Markdown link, `[Fix login](https://…)`) takes its place
  instead, the prefix too, as one change you can undo, where the app tells where its text is; in a terminal it puts in
  its source's next choice (the number). Whether a row shows is its item's match alone.
- **Keys:** the same for every kind of row, in every app (chat apps, browsers, code editors and terminals too) and every
  input (English, pinyin when nothing is being composed, Code), as in the command list: while the rows show, the keys
  are AllInOneIME's first. The first row that puts something in is chosen from the start, drawn selected; ↓ ↑ move it,
  and past the last row shown (or the first) the rows scroll by one, round from the last to the first; the wheel or the
  trackpad over the panel moves the chosen row too, as in the command list (it stops at the first and the last row),
  and a click inserts the row clicked; ⏎ or Tab inserts the chosen one, always a row you can see.
  → or Esc hides the rows (nothing else happens; in Code the word you're typing goes in as typed),
  and keys are the app's again until what you type
  changes: in Slack, `#12` then ⏎ inserts the issue, and `#12` → ⏎ sends `#12` as typed. Digits never pick a row: they
  go on typing (`#7` then `1` is `#71`). A key the rows take never reaches the app too, in Slack, Chrome, Google Docs,
  VS Code and other apps built on Chromium or Electron as well: ⏎ doesn't send the message, ↑ doesn't move the caret.
  Pinyin's own candidates while it composes are as always (⏎ puts in the
  letters, Space picks). No rows in launchers, remote desktops, virtual machines, SSH clients and password managers.
- **Turning them on:** **Suggestions** in Settings → More Settings → Suggestions, on unless you turn it off, covers plugins', script
  extensions', Suggestions commands' and Code's rows; they show once there is a source (a plugin's completions, a script
  extension's, a Suggestions command, or Code). A plugin's completions are on once you install it, and one installed
  before 0.6.7.2 the first time 0.6.7.2 finds it; each has a switch in Settings → Commands → Plugins (last refresh,
  items, last error, Refresh now; its preferences, passwords in the keychain), and one you turn off stays off, through
  updates and restarts. A plugin update that changes the hosts it reaches, its prefix, whether it looks up what you type
  and from which character on, how it compares (`compare`) or its script turns them off until you turn them on again
  (Settings says so under it); a source an update adds is off until you turn it on. **Suggestions** in the input menu turns them all off
  or on; an app at Off under "In these apps" has none (see [Per-app settings](#per-app-settings-new)). An app with No AI still has them: no AI is involved (a plugin's lookup still goes to
  its hosts there). With `#` as the magic key, a source after `#` can't work (Settings says so).
- **In the @ list or not:** a plugin or a script extension command with suggestions (`@github`) is an @ command too.
  To keep only its suggestions, turn off **Show in the @ list** under it in Settings → Commands, next to its suggestions
  switch (on by default; shown only for one that has suggestions): it's then out of the @ command list, and `@github`
  typed is just text, as a name no command has is; its suggestions are as before, with their own switch. Its name stays
  its own. In the config: `hiddenFromCommandList`, this Mac's own. A Suggestions command is never in the list.
- **What a row inserts:** what its source says (a plugin's `insert`, per class of app: `@github` puts in `#1234 Fix
  login` in documents and the link too in chat apps; a custom command's Insert), unless you choose otherwise in Settings
  → More Settings → Suggestions → **Insert**, under the Suggestions switch's More…, for every source: **Default** (each source's own), **With title**
  (`#1234 Fix login`), **With title and link** (`#1234 Fix login https://github.com/…/issues/1234`) or **Markdown link**
  (`[Fix login](https://github.com/…/issues/1234)` in the place of the `#12` you typed; its `{arg}`, `#1234`, in a terminal), the
  same in every app, terminals and code editors too; an item without a title or a link goes in with what it has. An app can have its
  own under "In these apps" (Add App…, Remove) or in the input menu's This App, over the one everywhere: links in Slack,
  titles in Mail; or **Off**, no suggestion rows in that app at all (plugins', Suggestions commands' and Code's). "ID
  only" (`#1234`) is no longer offered: a config that has it, everywhere or for an app, keeps it,
  and Settings shows it with Restore Default. Code's rows never change with it, and only what you haven't typed goes in,
  as always (a Markdown link takes its place). In the config: `suggestionsInsert` (`"title"`, `"titleAndLink"`,
  `"markdownLink"`, or `"id"` from before; absent: the source's), and `suggestionsInsert` in an app's profile (`"source"` too); both sync with your settings, unlike the
  Suggestions switches (an app's Off is `"suggestions": false` in its profile, this Mac's own).
- **Code:** an input, after your input languages and apart from them. Add it on Settings → Common with **Add…** →
  Code (its chip comes after the languages, "Code · Python") and pick its coding language: Python, Java, Go, TypeScript, JavaScript, C or C++. A language
  whose pack isn't installed downloads it first, from the language library, checked against its signed list, as an input
  language's pack does (its progress and any failure on the page); the packs installed, each removable, and the library
  are in Code's section, under the chips. A tap of Shift goes through your inputs: the languages, then Code (Chinese → English → Code). The input
  menu lists Code with its language ("Code (Python)") and changes it; an app can learn to start in Code (see
  [Per-app settings](#per-app-settings-new)); the menu
  bar icon shows `{}` while it's the input. In Code you type letters as in English, but nothing you type is learned as
  an English word and there's no autocomplete. The word you're typing is held on the candidate box's top line, as after the magic key, until
  you pick a row (it goes in its place), hide the rows (→ or Esc: it goes in as typed) or end the word (a space, a mark,
  a bracket, an arrow, ⏎ or Tab with no row chosen, a shortcut: it goes in, then the key does what it does in the app),
  so ↑↓ on the rows never move the caret too in Google Docs, Slack, VS Code and other apps; ⌫ takes back its last
  letter. A word starts with a letter or `_` (a number goes straight in); in terminals and password fields the letters
  go straight in as before. From two letters on the rows offer that one language's keywords,
  built-ins and snippets and the words already in the field (`de` → `def`, `define_task`), each saying what it is
  (`function`, `keyword`, `built-in`). ⏎ inserts the chosen row at once, as in an IDE, in every app (the keys above);
  in code editors and terminals a snippet puts in its name only. Elsewhere a snippet goes in with its line breaks, its
  later lines indented as the line you're on, the caret at the first place to type: its first placeholder, left empty
  for you to type (`def ():`, the caret after `def `), or its body where that comes first (`try:`). No AI writes code.
  Translate as You Type doesn't run in Code.
- **Privacy:** a plugin's script never sees what you type, the app or the field, only, for a lookup you turned on, what
  follows its prefix (sent to the hosts it lists). The lists, what you type and the lookups are never logged, sent to the
  AI, learned as English words or synced; the lists are cached in `~/Library/Caches/AllInOneIME/suggestions/` (readable
  only by you) and deleted when you turn their source off. The rows you pick are remembered on this Mac only, without
  the field's own words. Never during secure input or in a password field AllInOneIME can tell (without Accessibility a
  few aren't told: see Troubleshoot).

## Clipboard history (new)

**⌃V** shows the text and images you copied lately, the last 20 (5 to 100 in the config file), in the rows panel the
suggestions use, and puts in the one you choose.

- **The rows:** newest first, the first chosen: it's what's on the clipboard now, so ⌃V ⏎ is the ⌃V you had. Each row
  is the text's first line, with "+3 lines" or its length and how long ago you copied it. 5 show at a time; with more,
  ← → turn the page and the footer says which show (`Clipboard · 1–5 / 20`). The same text copied again moves to the
  top, once. Point at a row, or choose it with ↓ ↑, and more of it shows beside the panel: an image larger, and a text
  that its row shows only the start of (more than one line, or a line cut short with "…") as you copied it, up to 12
  lines, indentation and blank lines inside kept, with a line under it saying how long it is or what didn't fit ("8 more
  lines not shown · 20 in all").
- **Keys:** the same in every app and input, as in a command's list: ↓ ↑ choose (the wheel or the trackpad too), ⏎ or
  Tab puts the chosen one in, ← → turn the page (the first row of the new one chosen), Esc hides the panel, and so does
  → when the rows fit on one page. With a filter typed, → puts the filter in as you typed it and hides the panel, the
  keys the app's again (→ itself goes on to the app, as after `@abc`; in a terminal it only ends the list), however many rows match (↓ ↑ past the page's end show the others). Digits never pick: they filter, as letters do. A click puts in the row clicked.
- **Filter (0.7.3):** outside a command, what you type filters the rows, however many there are (one or two too):
  letters, digits and punctuation, in any case and width (`12345` finds １２３４５), anywhere in the text. A text with
  Chinese in it is found by its pinyin too, in full or by initials (`nihao` or `nh` finds 你好, `fabu v2` or `fb v2` finds
  发布 v2; ü as `v` or `u`: `lvse` or `luse` finds 绿色), and with Chinese input on
  what you type goes into the filter as letters, no pinyin composed; an image by `image`, `图片` or its size (`1280`). The
  filter shows on the panel's top line and the footer's right says how many match (`Clipboard · 3 matches`, or
  `no match`). Space goes into it once something is typed, ⌫ takes a character back (with nothing typed, Space and ⌫ are
  as before: the panel hides and the key goes on), and ↑↓, ⏎, Tab, ⇧↓ ⇧↑ and a click work on the rows it keeps,
  numbered afresh (↓ ↑ past the page's end show the rest); → puts the filter in as typed and gives the keys back
  (since 0.7.6: it no longer turns the filtered rows' page), ← hides the panel and goes on; Esc hides the panel. Nothing new is read: it searches only what the history keeps. In a
  command (⌃V after `@improve `), a key you type hides the panel and goes on as before.
- **Several at once:** ⇧↓ and ⇧↑ choose more from the row you're on; the rows chosen are marked ✓, and ⏎ puts them all
  in, one per line, in the order you copied them (oldest first).
- **What goes in:** the text as you copied it, typed in (the clipboard is unchanged), the way suggestion rows go in, so
  ⏎ in Slack, Chrome and other apps built on Chromium or Electron doesn't send the message. In a terminal, text of more
  than one line or with a tab (a Makefile line, cells copied from a spreadsheet) goes in as one paste (with
  Accessibility allowed, and Paste from Other Apps set to Allow so that your clipboard can be put back), never typed in,
  so the shell neither runs a line nor completes on a tab; without them, on one line with tabs as spaces, and your
  clipboard is left alone. The
  same when your clipboard holds a copy from another device (Universal Clipboard) or one its app is slow to hand over:
  typing never waits for it.
- **The keys stay with the panel, in every app (0.6.8.1):** with Accessibility allowed, the input method takes the keys
  the panel uses (↓ ↑ → Esc ⏎ Tab, and ⌃V that opens it) before any app sees them, so no app acts on them: not Slack's
  page, not a terminal's shell, whatever the app is built with. Without Accessibility, apps built on Chromium or
  Electron and terminals are kept from them by marked text during the key instead (macOS asks for Accessibility once,
  the first time that's needed).
  Suggestion rows work the same way. With Accessibility allowed, if the input method takes more than half a second
  to answer, the app won't receive that key. Until the input method responds, it still intercepts ⌃V, ⌘V while a
  panel, suggestion or command draft is active, and the panel keys listed above when pressed on their own. Typing and
  shortcuts like ⌘Tab go through.
- **In a command:** ⌃V after `@improve ` (or any command) shows the history too, and the row you choose is appended to
  the command, as ⌃V appended the clipboard before: lines made one, up to 2000 characters; `@note` keeps them, up to
  20000. `@reply` takes it as the message to answer. ⌘V in a command is still a direct paste of the clipboard, in every app.
- **Images (0.6.8.2):** an image you copy (a screenshot, Copy Image) is kept too, a row of its own with a thumbnail, its
  size and how large it is ("Image 1280 × 720 · 2.4 MB · 2 min ago"). ⏎ pastes it: it goes on the clipboard, the app's
  own paste key is pressed for you (⌘V in an app, ⌃V in a terminal or a code editor, where Claude Code takes an image),
  and your clipboard is put back once the app has read it. That needs Accessibility (System Settings → Privacy & Security → Accessibility); without it ⏎ puts the
  image on the clipboard, for your own ⌘V. Without Paste from Other Apps set to Allow (or with a copy from another
  device or a slow app on it, as above), your clipboard can't be read to be put back: the image is pasted and stays on
  the clipboard. In a command, ⏎ on it reads it as a screenshot (`@reply`). ⇧↓ ⇧↑ put in the
  texts selected only. An image on the clipboard the history doesn't have (it isn't recording, or didn't keep it: over
  10 MB, marked, or copied on another device through Universal Clipboard) is the first row, "Image on the clipboard",
  pasted the same way. ⌃V right after a copy shows the panel at once, the copy at the top (its file is written after);
  an image copied a moment before is "Image on the clipboard" until it is kept, within a second.
- **⌃V again** while the panel shows pastes as the app does (0.6.8.2): ⌘V in an app (Slack's and WeChat's ⌃V paste
  nothing), ⌃V in a terminal or a code editor (VS Code, Cursor, JetBrains, Xcode…), so ⌃V ⌃V is still vim's block
  selection and the shell's "type the next key as is"; without Accessibility, ⌃V as it is. In a command, ⌃V ⌃V appends the clipboard at once.
- **Text and images:** the plain text of what you copy (rich text's too), or the image when an image is what you copied;
  never files or colours, never an image over 10 MB (as PNG) or 40 million pixels, never text or an image copied on
  another device (Universal Clipboard: ⌃V shows its text as the first row, "on the clipboard"), never what a password
  manager or clipboard tool marks as concealed, transient or auto-generated, nothing copied in a password manager
  (1Password, Bitwarden, Apple's Passwords, Keychain Access …, the same check once a second), nothing copied during secure input (a
  password field; checked once a second: a copy is dropped when secure input was on at the check that finds it or the
  one before, so secure input turned on and off again between two checks can go unseen), nothing blank, nothing over
  100,000 characters.
- **Paste from Other Apps:** recent macOS asks before an app reads the clipboard. AllInOneIME records a copy only while
  it may read the clipboard without asking: System Settings → Privacy & Security → **Paste from Other Apps** → set
  AllInOneIME to **Allow**. AllInOneIME is listed there once macOS has asked about it: press ⌃V in a text field once and
  allow it. Until then nothing is recorded and macOS is never asked in the background; ⌃V still shows what's on the
  clipboard now (read then, so macOS may ask), with a row saying how to keep a history (⏎ on it opens that page), and in
  a command ⌃V is as before. Settings → Common → Clipboard history says when it isn't recording, with a button to that
  page.
- **Where it's kept:** on this Mac only, in `~/Library/Application Support/AllInOneIME/clipboard-history.json`, readable
  only by your user account and left out of backups (a file it can't read in full is moved aside beside it,
  `clipboard-history-unreadable-….json`, never written over). Never synced, never sent to an AI or anywhere. **Clear
  History** on Settings → Common deletes it, and any file moved aside. The first time the panel shows, its footer says so.
- **Turning it off:** Settings → Common → **Clipboard history** (on by default; there's no input-menu item). Off, ⌃V is
  as before 0.6.8 (in a command it appends the clipboard, elsewhere it goes to the app) and the history is deleted.
  It keeps the last 20; `clipboardHistoryLimit` in the config sets another number, 5 to 100 (a lower one drops the
  oldest at once), and Settings then shows it with Restore Default. In the config: `clipboardHistory` and
  `clipboardHistoryLimit`, this Mac's own (never synced).

## Installation

Running it needs macOS 14 or later. The installer is universal: it works on Macs with
Apple silicon and Intel. So far it has only been tested on macOS 27 on Apple silicon (the Intel build only through its self-test under Rosetta).

1. Download `AllInOneIME-<version>.dmg` from [Releases](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest) (only from there) and open it.
2. Double-click "Install AllInOneIME" in it and click Install. The input method goes into `~/Library/Input Methods`
   and "AllInOneIME Settings" into `~/Applications`. For this user only; no administrator password needed.
3. The installer is signed with a Developer ID and notarized by Apple, so the first time macOS only asks whether to open
   an app downloaded from the internet: click Open. (Versions before 0.6.3 weren't notarized: each had to be allowed
   once in System Settings → Privacy & Security → Open Anyway.)

Then add it to your input sources once yourself (macOS lets only you add an input method; on a fresh install the
installer's last dialog says where, and the start's first step shows this step, with a button that opens Keyboard
settings): System Settings → Keyboard → Text Input → Input Sources → Edit… → + (bottom left) → English → AllInOneIME (it
types pinyin too once you add Chinese on Settings → Common).
After that, switch to it with Ctrl+Space (the 🌐 key switches only if "Press 🌐 key to" is set to "Change Input Source" in
System Settings → Keyboard). An update, or installing again, keeps it in your input sources.

On a fresh install, the installer's last button, Get Started, opens a short start, once: add AllInOneIME to your input
sources if macOS left that to you, and switch to it (each goes on by itself when you have), allow what it needs
(Permissions: Accessibility, required, and Notifications, optional, each with a green checkmark once allowed or a
button that asks macOS or opens its pane in System Settings; Continue goes on), connect an AI (sign in to
AllInOneIME Cloud with your email, or Later; Use My Own AI… opens Settings → AI, and once the AI chosen there can answer
it goes on by itself), then try one @ in a field there: after the magic key you type anything and pick what to do (a
sum, a time, an app as examples; without Accessibility, which typing them for you needs, an example is only put in the
field, and you type the magic key yourself). Done, Skip or closing it ends it for good. An update opens Settings.

If Ctrl+Space doesn't get you to AllInOneIME, or it switches back to U.S. after a while, run the installer again: it adds AllInOneIME back to your input sources.

Updating: Settings → About → Check for Updates. When there's a new version, About says so (and a line in the menu bar panel),
with what's new; "Update to <version>" downloads it, checks it against the update information signed with AllInOneIME's
release key, installs it and restarts the input method. Your settings, language packs, learned words and extensions stay, and
if anything goes wrong the version you had is put back. AllInOneIME looks once a day by itself, in the background (turn it off
with "Check for updates automatically" under About); nothing is installed until you click. When it finds a new version, a macOS
notification says so, once a version: **Update** installs it as About does, **Don't Show Again** turns these notifications off
(back on with Restore Default on its row under About), and clicking it opens About. It's never a window, so a key you
are typing never lands on it; macOS asks whether AllInOneIME may notify you only before the first one, and if you say no, the
line in About and the menu bar panel is all. This works from 0.6.3 on; to update an older version, or if you prefer, install the
new version's disk image over it, without uninstalling first.
Before upgrading, read the [changelog](CHANGELOG.md): it has each version's changes and upgrade notes.

Updating to 0.6.3 from an earlier version: 0.6.3 is the first version signed with a Developer ID, so the keychain
doesn't yet know it as the app that saved your keys. The first time it needs each key it saved (an API key, the
AllInOneIME Cloud sign-in, an extension's password), macOS asks for your login password: enter it and click "Always
Allow". It doesn't ask again, also after later updates. Amazon Bedrock's keys are in `~/.aws/credentials`, which
isn't affected. Accessibility (System Settings → Privacy & Security → Accessibility), which pasting into terminals,
reading the selection and keeping a panel's keys from apps use, needs one step too: if AllInOneIME is listed, remove it and turn it on again when asked.

Updating from 0.7.1 or earlier: since 0.7.2, AllInOneIME has its own system identity (the bundle IDs macOS knows it by).
0.7.1 moves to it and carries your settings and saved API keys over, whether it updates itself (Settings → About → Update)
or the installer asks it to. An earlier version can't: update it to 0.7.1 first, or install anyway and enter your API keys
again. Either way, macOS lets only you add the new input method, and AllInOneIME can't type until you have: it opens
Settings → About with that step first (System Settings → Keyboard → Input Sources → + → English → AllInOneIME). The
earlier input source no longer works; its entry is taken out once you have. macOS also asks again for the permissions
you gave AllInOneIME, and AllInOneIME tells you which once.

To uninstall, open "Install AllInOneIME" and click Uninstall…. Settings and learned words are kept.

### Building from source

Building needs Xcode 26 or later (the macOS 26 SDK).

```sh
git clone https://github.com/MicroZ-LLC/AllInOneIME.git
cd AllInOneIME
make install
```

`make install` downloads librime and the rime-ice dictionaries and verifies them, builds, and installs into the same places; you add it to your input sources the same way.
The app it installs has no Chinese dictionaries (they're the Chinese language pack): an install that had them keeps them as the pack; otherwise `make install-pack` installs the pack from the checkout's dictionaries, without a download.
`make status` shows the installed version (`version:`) and whether it's in your input sources (`listed:`). To uninstall: `make uninstall`.

## Setting up the AI

Translations and rewrites go to the AI provider picked in Settings → AI. A new install starts on AllInOneIME Cloud: sign in, and there are 200 free requests a day. On a Mac with Apple Intelligence, it can run on this Mac instead, with no account (see "Apple Intelligence on this Mac" below). Or use your own provider, the costs on your account: Amazon Bedrock in your AWS account, the Claude API, Gemini or an OpenAI-compatible service (see "Other AI providers" below).

### Amazon Bedrock

1. Enable Bedrock in the AWS console and make sure you can use the chosen model. The default is Claude Haiku 4.5; the first time you use an Anthropic model, you fill in a use-case form once.
   A model ID with a geography's prefix (`us.…`) is sent with your region's own (`eu.…` in Europe, `jp.…` in Tokyo; never `global.`), and Settings → AI shows which ID is sent.
2. Use an AWS profile allowed `bedrock:InvokeModelWithResponseStream`: static keys in `~/.aws/credentials`, or a profile
   that gets temporary credentials (`credential_process`, a role, SSO; see "AWS profiles" below).
3. Open "AllInOneIME Settings": you can find it in Spotlight or in Applications, or open it from the input method's icon in the menu bar → Settings….
   On the AI page, pick the profile, region and model, and click "Test Connection". The interface comes in English, 简体中文 (Simplified Chinese), 繁體中文 (Traditional Chinese), 日本語, 한국어, Deutsch, Français, Español and Português (Brasil). By default ("Follow the system" in Settings → General → "Interface language") it follows the system's preferred languages (System Settings → General → Language & Region): the first of them the app has, a region in its language (Deutsch for de-AT, Español for es-MX, Français for fr-CA), Traditional Chinese for zh-Hant, zh-TW and zh-HK, other Chinese Simplified, Brazilian Portuguese for Portugal's too (it reads better there than English), English when none is. Or pick one of them there, each listed in its own language.
   The settings window, the hints in the candidate panel and the input menu all follow it.
   Settings opens on Common; the search at the top of the sidebar finds any setting, or changes them as you describe
   (see [Settings](#settings-new)).

<img src="docs/en/settings.png" width="420" alt="The settings window">

#### AWS profiles

Any profile the AWS CLI can use without asking you anything works, from `~/.aws/config` and `~/.aws/credentials` (or the
files `AWS_CONFIG_FILE` and `AWS_SHARED_CREDENTIALS_FILE` name in your shell). Within a profile, the first of these that
it has is used, in the AWS CLI's order (a profile with both `role_arn` and keys is a role):

| Kind | In the profile | Refreshed |
| --- | --- | --- |
| Role | `role_arn` with `source_profile` (any kind here, chains too; a profile naming itself uses its own keys) or `credential_source = Environment`; `role_session_name`, `external_id`, `duration_seconds` | STS `AssumeRole` (in the profile's `region`, else us-east-1) again 5 minutes before they expire |
| SSO | `sso_account_id`, `sso_role_name` with `sso_session` and its `[sso-session …]` section (or the older `sso_start_url`, `sso_region`) | fetched again with your cached sign-in 5 minutes before they expire |
| Static keys | `aws_access_key_id`, `aws_secret_access_key` (and `aws_session_token`) in `~/.aws/credentials` | read again for each request |
| `credential_process` | `credential_process = /usr/local/bin/my-creds --profile dev` (split like a shell command, run without a shell, with your login shell's PATH, in your home folder, 60 s at most) | run again 5 minutes before its `Expiration`; with none, when AWS refuses the credentials |
| Static keys | the same keys in `~/.aws/config` | read again for each request |

With the profile "default" (or none chosen), the keys in your shell come first, as the AWS CLI takes them:
`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` and `AWS_SESSION_TOKEN`. A profile you name is never mixed with them.
`AWS_REGION` (or `AWS_DEFAULT_REGION`) in your shell wins over a profile's `region`, as in the AWS CLI; the Region field
in Settings wins over both.

- **Automatic:** credentials that expire are kept in memory (never written to disk) and fetched again 5 minutes before
  they do; with less than 10 minutes left, a request uses them and fetches new ones in the background, so typing doesn't
  wait for it. Requests at the same time wait for one fetch. When Bedrock answers that the credentials expired
  (`ExpiredTokenException` …), they're fetched again and the request is sent again, once.
- **SSO:** AllInOneIME uses the sign-in the AWS CLI keeps in `~/.aws/sso/cache` (only reads it) and can't sign in for you,
  since that needs a browser. When the sign-in ends, the candidate panel says "SSO sign-in expired: run aws sso login
  --profile X": run that in Terminal (Settings has Copy Command and Open in Terminal; Troubleshoot offers the command to
  copy), and AllInOneIME picks the new sign-in up by itself.
- **Not supported:** `mfa_serial` (an input method can't ask you for an MFA code: use `credential_process` or SSO, or let
  your CLI cache credentials), `credential_source = Ec2InstanceMetadata` or `EcsContainer` (not on a Mac), and web identity.
- **Known limits:** only PATH and the AWS file variables (`AWS_CONFIG_FILE`, `AWS_SHARED_CREDENTIALS_FILE`) come from
  your login shell, for `credential_process` too (not the rest of its environment). AllInOneIME doesn't renew
  `sso_session` tokens (the CLI's refresh token isn't used: the SSO cache is only read), so when the cached token lapses,
  run `aws sso login` (the AWS CLI also renews it whenever you use it).
- **Settings → AI** lists every profile with its kind ("dev — Role via base") and says of the chosen one when
  its credentials expire ("Role via base: credentials expire at 15:30", "SSO (signed in until 18:00)") or what to do.
  Test Connection fetches fresh credentials through the whole chain; Troubleshoot's checks report the same.
- Programs run and AWS is asked for credentials (`sts.<region>.amazonaws.com`, `portal.sso.<region>.amazonaws.com`) only
  when a request or Test Connection needs them: never to list profiles, never for Troubleshoot's checks.

### Other AI providers: Claude API, Gemini, OpenAI-compatible services

You don't need AWS: click Change ▾ in Settings → AI and pick one of the cards, paste an API key, click "Save", then "Test Connection".

| Provider | Default model | API key |
|---|---|---|
| Claude API | `claude-haiku-5-5` (fastest, cheapest; Sonnet 5.5 and Opus 5.5 are more careful but slower and pricier) | [Claude Console](https://platform.claude.com) |
| Gemini API | `gemini-3.8-flash` | Google AI Studio |
| OpenAI-compatible | OpenAI's `gpt-6-luna` (or `gpt-5.4-mini`); "Common Services…" has DeepSeek, Qwen, Kimi, Zhipu GLM, SiliconFlow, OpenRouter and Ollama on this Mac: picking one fills in its base URL, then enter its model | The service's key; set the Base URL to its address, e.g. `https://api.deepseek.com/v1`, or `http://localhost:11434/v1` for Ollama on this Mac |

- API keys are kept in the login keychain, never in the config file; if you turn on "API keys and passwords" under Sync through iCloud, in iCloud Keychain instead, where `allinoneime-cli` and versions before 0.6.5 don't see them. Without one there, `ANTHROPIC_API_KEY`, `GEMINI_API_KEY` (or `GOOGLE_API_KEY`) and `OPENAI_API_KEY` from your shell are used, but only for their own service (api.anthropic.com, generativelanguage.googleapis.com, api.openai.com) and a server on this Mac (localhost): with another base URL (DeepSeek, a relay), save a key for it in Settings.
- The API key row says whether a key is set: "✓ Saved · ends in a1b2" (its last 4 characters, kept with it so the key itself isn't read to show them) with Replace… and Remove…, "✓ From $OPENAI_API_KEY" for one in your shell, or "No API key yet" with the field to paste it.
- "Thinking" is low by default for the Claude API and Gemini (not set for OpenAI-compatible services): the input method waits on every sentence, and less thinking is faster. For a model that doesn't take it, set `"effort": ""` under its provider in the config (none sent); Settings shows Thinking only when it isn't the default, with Restore Default.
- With Claude Opus 5.5 or Sonnet 5.5 chosen, requests carry the Claude API's refusal fallback (`fallbacks: "default"`): when a safety classifier declines, the server retries on another model.
- In the config file: `provider` (`"bedrock"`, `"anthropic"`, `"gemini"`, `"openai"`), and `model`, `baseURL`, `effort` and `temperature` under `anthropic`, `gemini` and `openai` (unset ones use the defaults).
- A model that refuses the temperature (a reasoning model, or one that won't take it along with top_p) is asked again without it, once, and from then on gets none; on Amazon Bedrock too. Which models is kept in `~/Library/Caches/AllInOneIME/unsupported-temperature.json` (their provider and name only); Settings → AI then says how many ("Models that get no temperature"), and Forget sends them the temperature again. Other models still get the one you set; Gemini and AllInOneIME Cloud are left as they are.
- An OpenAI-compatible service that answers a streamed request with nothing, or with an error after the stream started but before any answer text (not an HTTP error such as 401 or 429), gets the request again once without streaming. When the stream had nothing in it, or the error wasn't one of its `data:` events (a service that can't stream), and the request without streaming answers, that service and model are asked without streaming until the app restarts (kept in memory only, nowhere on disk), and Test Connection says "(without streaming…)"; after an error event (`data: {"error": …}`), likely a passing one, the next request streams again. An answer that had begun isn't sent again. Such an error is shown with its status and detail, under the name of the provider in use. A whole JSON answer (`Content-Type: application/json`) to a streamed request is read as the answer.

### Apple Intelligence on this Mac (macOS 26)

On a Mac with Apple Intelligence (Apple silicon, macOS 26 or later, turned on in System Settings → Apple Intelligence & Siri), choose "Apple on-device" in Settings → AI: no key, no cost, and nothing you type leaves the Mac. It uses the model built into macOS (the Foundation Models framework), with the same instructions and answer format as the other providers, but only the examples written in the sentence's own language (a small model copies an example's language too readily).

- It's a small model: its context is about 4K tokens (8K on macOS 27), so a long paragraph may be too long for it, and it speaks fewer languages (English, Chinese, Japanese, Korean, French, German, Spanish and a few more; not Hindi). Either one says so. Its results are below the cloud models', and its `@question` answers on facts and code are often wrong.
- Where it can't be used, it's listed greyed out with the reason (not supported on this Mac, turned off, model not ready), and the settings link to System Settings → Apple Intelligence & Siri. Before macOS 26 it isn't listed.
- The model is loaded as you write an AI command (its name typed or picked, or one highlighted in the command list) and as Translate as You Type turns on, at most once a minute, so ⏎ doesn't wait for it (about half a second after a short pause). Nothing is sent.
- The output tokens, temperature and timeout apply to it (`maxTokens`, `temperature`, `timeoutSeconds`; Settings shows them only when they aren't the default). In the config file: `"provider": "apple"`.

### Hiding sensitive information (new)

Settings → More Settings → Privacy → "Hide sensitive information before sending" (on by default for new installs since 0.7.6; an install from before
keeps its setting, off unless you turned it on): before a request goes
to the AI, what it finds in your text is replaced on the Mac with placeholders such as `[EMAIL_1]` (the same value, the
same placeholder), and the results get the real values back before they're shown or inserted. The panel says "2 items
hidden from the AI". Each kind is hidden while it's on; one set to `false` in the config isn't, and Settings then
shows it with Restore Default:

| Kind | For example | In the config |
| --- | --- | --- |
| Email addresses | `bob@example.com` | `emails` |
| Phone numbers | `+1 (555) 123-4567`, `138 0013 8000` | `phones` |
| Payment card numbers (Luhn-checked) | `4111 1111 1111 1111` | `cards` |
| API keys and tokens | known prefixes such as `sk-` or `ghp_`, long random strings | `keys` |
| IP addresses | `203.0.113.42`, `2001:db8::1` | `ips` |
| Your own words, in any case | a codename such as `Project Atlas`, a name | `customWords` |

- It applies to `@improve`, `@translate`, `@question`, your prompt commands and prompt plugins, and refining their results
  (the same placeholders), with every provider, including AllInOneIME Cloud and Apple Intelligence. Jargon list entries
  holding a value to hide aren't sent.
- It recognizes formatted values; it can't recognize names or addresses, so add those as your own words. `@agent`,
  plugins that fetch from a website (`@stock`) or open one (`@x`) and script extensions send text as typed. More
  under Privacy.
- In the config: `"redaction": {"enabled": true, "customWords": ["Project Atlas"]}`.

All settings are stored in `~/.config/allinoneime/config.json`; after a change, the next translation uses the new settings, with no restart. 0.6.7 renamed and removed none of them. Settings no longer shows some unless they're set to something other than their default: `maxTokens`, `temperature`, `timeoutSeconds` and a provider's `effort` (Thinking), the `redaction` kinds, `iCloudSync`'s `settings`, `jargon` and `learnedWords`, `suggestionsInsert` `"id"`, `clipboardHistoryLimit` and `notifiesUpdates`; then their row shows, with Restore Default. An app's settings other than `noAI`, `suggestionsInsert` and `suggestions` (Off in "In these apps") show under Previous per-app settings, with Remove. They work either way. The newer keys:

| Key | What it does | Default |
|---|---|---|
| `inputLanguages` | Input languages, one to five, the first is the default: `"en"` English, `"zh"` Chinese, `"fr"` French, `"ko"` Korean, `"hi"` Hindi, e.g. `["en", "zh"]`, `["fr", "en", "ko"]`. Chinese, Korean and Hindi work once their pack is installed | `["en"]` (a new install) |
| `codingLanguage` | The Code input and its coding language (`"python"`, `"java"`, `"go"`, `"typescript"`, `"javascript"`, `"c"`, `"cpp"`), after the input languages; it works once its pack is installed; syncs with the settings (each Mac downloads its pack). Absent: no Code | absent |
| `keyboardLayouts` | The keyboard layout an input language types with, by its code (only French so far): `{"fr": "com.apple.keylayout.French-PC"}` | French: `com.apple.keylayout.French` (AZERTY) |
| `outputLanguages` | What `@translate` translates into, in order: `["es", "fr", "de"]`, … | A new install: your Mac's first preferred language that isn't English (`["en"]` if none); a file without the key: `["en", "zh"]` |
| `improveTranslates` | `@improve` also translates (as `@translate @improve`) | `false` |
| `actionKey` | Action key: `"enter"` (⏎), `"optionTap"` (Tap ⌥), `"optionSpace"` (⌥Space), `"space"` (Space), or a key recorded in Settings, as an object: `{"keyCode": 36, "usage": 40, "modifiers": 2, "name": "⌃⏎"}` | `"enter"` |
| `commandTrigger` | The magic key, the symbol that starts commands: one of `"~"`, `"!"`, `"@"`, `"#"`, `"$"`, `"%"`, `"^"`, `"&"`, `"*"`, `"+"`, or `"\|"` (offered before 0.7.7); any other value is `"@"` | `"@"` |
| `uiLanguage` | Interface language (settings window, candidate panel hints, menu): `"zh"` (Simplified Chinese), `"en"`, or the code of another language the app ships: `"zh-Hant"`, `"ja"`, `"ko"`, `"de"`, `"fr"`, `"es"`, `"pt-BR"` | `null` (follow the system) |
| `presetCommands` | What of the preset AI commands differs from their defaults, by id, each field optional: `{"improve": {"name": "polish", "summary": "…", "prompt": "…", "deleted": true}, "translate": {…}}`; no entry is the default (Restore Default removes it) | `{}` |
| `jargonFile` | Your own jargon list file | `null` (i.e. `~/.config/allinoneime/jargon.txt`) |
| `menuBarIcon` | The menu bar icon and its drop-down panel | `true` |
| `candidateLayout` | Pinyin and Hindi candidates: `"vertical"` (one under the other) or `"horizontal"` (side by side; ← → choose, in pinyin moving the caret in it first, ↑↓ turn the page) | `"horizontal"` |
| `keyHints` | The keys explained at the bottom of the candidate box (⏎ inserts, Esc cancels…); `false` leaves them out (what is going on, the page and the time a result took still show) | `true` |
| `textReplacements` | While typing Chinese, a shortcut from macOS's Text Replacements (System Settings > Keyboard) typed in letters offers its full text as a candidate (see Snippets); `false` turns that off | `true` |
| `chineseCharacters` | The characters pinyin types and the AI writes your Chinese in: `"simplified"`, `"taiwan"` (Traditional, Taiwan's characters and words) or `"hongkong"` (Traditional, Hong Kong's characters) | absent (follows the Mac's preferred languages) |
| `pinyinScheme` | How pinyin is typed: absent or `"full"` for full pinyin, or a Shuangpin scheme (rime-ice's schema): `"double_pinyin_flypy"` (Xiaohe), `"double_pinyin"` (Ziranma), `"double_pinyin_mspy"` (Microsoft), `"double_pinyin_sogou"` (Sogou), `"double_pinyin_abc"` (Zhineng ABC), `"double_pinyin_jiajia"` (Pinyin Jiajia) or `"double_pinyin_ziguang"` (Ziguang); or `"bopomofo"` for Zhuyin (rime-bopomofo's schema), `"wubi86"` for Wubi 86 (rime-wubi's), `"quick5"` for Quick (rime-quick's) | absent (full pinyin) |
| `shapeCode` | Shape codes after `` ` `` while typing pinyin (not Zhuyin, Wubi or Quick): absent for off, or the table: `"moqi"` (Moqi, 墨奇码), `"flypy"` (Xiaohe shape, 鹤形), `"wubi86"` (Wubi 86) or `"cangjie"` (Cangjie) | absent (off) |
| `fuzzyPinyin` | Fuzzy pinyin pairs: `["z-zh", "n-l", "in-ing"]` (z-zh, c-ch, s-sh, n-l, f-h, r-l, an-ang, en-eng, in-ing, ian-iang, uan-uang) | `[]` |
| `englishWords` | Your English words among pinyin's candidates, as written: `["Bedrock", "OpenRouter Chat"]` (added in Settings or learned) | `[]` |
| `addedEnglishWords` | Those of `englishWords` you added in Settings (the others were learned): past 2,000 words the oldest learned go first | `[]` |
| `removedCandidates` | The candidates you removed (a right-click or ⌃⌦ while typing pinyin), as shown, the oldest first: none comes up again as a candidate until removed from here (Settings → More Settings → Input and keys → Chinese → Removed candidates, ✕). At most 5,000, the oldest go first. Syncs with the learned words | `[]` |
| `learnsEnglishWords` | The same letters put in as typed twice while typing pinyin (bedrock ⏎), or a word typed twice in English mode, are learned as an English word | `true` |
| `useSelection` | Commands work on the text selected in the field (see On the selected text); `false` turns it off in every app, otherwise it's learned per app | `true` |
| `checkForUpdates` | Look for a new version once a day, in the background; nothing is installed until you click | `true` |
| `notifiesUpdates` | A new version found that way is told once in a macOS notification, with Update and Don't Show Again (which turns this off); only while `checkForUpdates` is on | `true` |
| `sendsInstallID` | The update check's request for the manifest carries this Mac's random install ID, so installs can be counted (see Privacy); off deletes it. Never synced | `true` |
| `agent` | The coding agent `@agent` hands the text to (Settings → Commands): `claude` (Claude Code), `gemini` (Gemini CLI), `kiro` (Kiro CLI) or `custom` | `claude` |
| `agentCommand` | The custom agent's command, what you typed added as its last argument, e.g. `["muse", "--"]` | `[]` |
| `agentPageContext` | `@agent` in Google Chrome takes the page along (the field, its form or section, the selection, the visible text, or, with the caret in a message or reply box, only that box's thread or pane; never a password) | `true` |
| `yourName` | Your names as others see them, separated by commas (display names in Slack, WeChat, mail: `"Alex Chen, alexc"`): told to the AI only with a request that takes the window in front, so it can tell your messages there from the others' (see Privacy). Never synced | not set (nothing sent) |
| `claudeInBackground` | `@agent` with Claude Code runs in the background and notifies you (other agents always open in Terminal) | `true` |
| `rememberQuestions` | Keep your last 5 `@question`s and their answers on this Mac, listed under `@question` (see Recent questions) | `true` |
| `questionContinueIn` | Where an `@question` conversation can continue, in order, the first the default: `agent` (whatever `@agent` hands to, in place of that agent's own entry), `claudeCode`, `geminiCLI`, `kiroCLI`, `customAgent` (the agents, each only if installed), `claudeWeb`, `chatgpt`, `gemini`, `copy` | `agent`, the other agents installed, Claude, ChatGPT, copy |
| `questionBackend` | The CLI chosen as the AI in Settings → AI: `claudeSession` (Claude Code), `codexSession`, `antigravitySession`, `kiroSession` (Codex, Antigravity, Kiro CLI; 0.7.4's earlier `geminiSession` reads as `antigravitySession`). `@question` goes to the input method's own session on it, what has to be fast to `provider` when that is set up (see @question in a session of its own); not set (or `provider`, as 0.7.4's builds wrote): the AI is `provider`. This Mac's own, never synced | not set |
| `appProfiles` | Settings of one app, by bundle ID, each optional: `noAI`, `suggestionsInsert` (as below, or `"source"`; synced) and `suggestions` (`false`: no suggestion rows there, Off in "In these apps"; this Mac's own: not synced), which Settings shows; and from earlier versions, still used: `inputLanguage` (a language's code, or `"code"` for Code), `typeOut`, `translateAlways`, `autocomplete` (this Mac's own: not synced); `rewriteStyles` is kept but ignored (see Per-app settings) | `{}` |
| `autocomplete` | Autocomplete: the rest of the sentence in gray after the caret, Tab puts it in; it asks your AI provider (see Autocomplete); never synced | `false` |
| `suggestions` | Suggestions (Settings → More Settings → Suggestions, the input menu): `false` turns off every suggestion row, plugins', Suggestions commands' and Code's; this Mac's own, never synced (see Suggestions and Code) | absent (on) |
| `suggestionsInsert` | What a suggestion row inserts in every app without a choice of its own (Settings → More Settings → Suggestions → More… → Insert): `"title"`, `"titleAndLink"` or `"markdownLink"`; `"id"` still works but is no longer offered; absent: what its source says; syncs with the settings | absent |
| `clipboardHistory` | Clipboard history (Settings → Common): `false` turns it off (⌃V as before 0.6.8) and deletes the history; this Mac's own, never synced (see Clipboard history) | absent (on) |
| `clipboardHistoryLimit` | How many texts clipboard history keeps (shown under Settings → Common → Clipboard history, with Restore Default, when not 20), 5–100; a lower number drops the oldest at once; this Mac's own, never synced | absent (20) |
| `completionSources` | The completion sources approved, each by `plugin` and `source` with what was approved: `hosts`, `query`, `scriptSHA256` (its script's) and `terms` (its `prefix`, `queryMinChars`, `compare`); a plugin's as it was installed (or first found by 0.6.7.2) or turned on in Settings → Commands → Plugins; `"lapsed": true` once an update changed one of them, off until turned on again. A script extension command's source too: `"plugin": "script-extensions"` and the command's id as `source`, approved as its extension source was added or turned on in Settings → Commands. One from an extension source is lapsed once a file of the source's repository (`scriptSHA256` is its digest), `query`, prefix, `queryMinChars` or `compare` changed; one of your own, or from a source marked Trust its updates, never lapses and nothing of it is read (`scriptSHA256` empty), and is on with no entry here. Written by Settings and as plugins and sources are added; this Mac's own, never synced | `[]` |
| `completionSourcesOff` | The completion sources you turned off in Settings, each by `plugin` and `source` (as above): off whatever else, through updates and restarts, until you turn one on again; this Mac's own, never synced | `[]` |
| `hiddenFromCommandList` | The plugins and script extension commands with suggestions you took out of the @ command list (**Show in the @ list** off under one in Settings → Commands): a plugin's name, a script extension command's id. Their suggestions are as before; one that no longer has a suggestion source is in the list again. This Mac's own, never synced (as `disabledExtensions`) | `[]` |
| `pluginsSeen` | The plugins this Mac has found installed, by name: one found that isn't listed has its completion sources turned on as it is then; a source a later update adds stays off until you turn it on. Written by AllInOneIME; this Mac's own, never synced | `[]` |
| `pluginPreferences` | Plugins' preferences other than passwords, by plugin and name: `{"github": {"repos": "octo-org/octo-repo"}}`; never synced through iCloud Drive (a password preference is in the keychain, and goes through iCloud Keychain only with "API keys and passwords" on) | `{}` |
| `unconfirmedCommands` | The `suggestions` custom commands that came from another Mac through iCloud and still await Allow on this one, each by its `name` and the `argv` it came with: none of them runs here. Allow (or editing or deleting it here) takes it off the list; its program changed on another Mac puts it back. Written by sync and Settings; this Mac's own, never synced | `[]` |
| `notes` | Where `@note` saves (Settings → Commands → Notes): `{"destination": "folder", "folder": "~/Vault/Inbox"}`, or `"notion"` with the page or database Test found; never synced through iCloud Drive (the token is in the keychain, and goes through iCloud Keychain only with "API keys and passwords" on) | `destination: "notes"` |
| `maxTokens` | The most output tokens an AI request may answer with, 200–4000; Settings shows it only when it isn't the default. A file's `1000`, the default before 0.6.7, reads as the new default | `2000` |
| `redaction` | Hide sensitive information from the AI (see Privacy): `{"enabled": true, "phones": false, "customWords": ["Phoenix"]}`; each detector (`emails`, `phones`, `cards`, `keys`, `ips`) is on unless set to `false` (Settings then shows it, with Restore Default) | `enabled: true` for a new install; a config file without the key stays `enabled: false` |

## Privacy

- Keys (0.6.8.1, with Accessibility allowed): while AllInOneIME is the input method you type with, it looks at each key
  press before the app does. If a key times out after half a second, the app won't receive it. Until the input method
  responds, it intercepts ⌃V. If a panel, suggestion or command draft is active, it also intercepts ⌘V and the panel
  keys (↓ ↑ → Esc ⏎ Tab) pressed on their own. Typing and shortcuts like ⌘Tab go through. No key is saved, logged or
  sent anywhere. With another input method in use it looks at none.
- Typing (English and pinyin) and the `@calculator` plugin's calculations are entirely local. Only when you press the action key on `@improve`, `@translate`, `@question` or another AI command is that sentence sent to the AI provider you chose (AllInOneIME Cloud, Apple Intelligence on this Mac, your own Bedrock, or the service whose key you added), with the command's prompt. While `@improve`'s prompt asks for jargon and a jargon list is set, the list is sent along with it. A follow-up (an instruction or a question typed in the conversation, then ⏎) sends the conversation so far with it, the AI command's prompt too; refining the rewrite of a selection (⇧⏎) sends the same request again with the result shown and your instruction.
- So that the request after a pause doesn't wait for a new connection (0.7.0): when what you write becomes an AI command for a cloud provider of your own (Claude API, Gemini API, OpenAI, Amazon Bedrock; after `@`, once you've typed or selected something and the highlighted row is an AI one, never for `@` alone), or at the first key in a text field where autocomplete uses one, and nothing went to that provider in the last 90 seconds, the input method sends one HEAD request to the provider's address, `https://host/` only (Bedrock: its region's address): no key, no credentials, no body, any request to log in refused. Nothing you typed is sent before ⏎. Only to the provider's own address (`api.anthropic.com`, `generativelanguage.googleapis.com`, `api.openai.com`, `bedrock-runtime.<region>.amazonaws.com`), never to a base URL you set yourself (another service, a relay, a model on this Mac or your network, even another of these providers' addresses), and only once a real request has succeeded there: this Mac remembers which address and when, nothing else (in the app's caches, never in config.json), and forgets an address after 30 days without a success. Your keys and AWS files are never looked at for it. Never to AllInOneIME Cloud, never during secure input, never in an app with No AI; that, and that the provider and its address are still the same, is checked again right before it goes.
- Settings sends text to a model only when you pick the search's last row, Change: …, or ask Troubleshoot a question with Check: Apple Intelligence on this Mac whenever it's available (nothing leaves the Mac), else your provider. A Change: … request too long for Apple Intelligence goes to your provider instead (unless your provider is Apple Intelligence), and Settings says so before it goes. The search itself sends nothing. A request sends your sentence (a key typed into it is taken out first) with the current values of the settings it may change: never a key, nor the words you hide from the AI (only how many there are), and your AWS profiles' names only when the sentence is about AWS or Bedrock. A question sends itself with the check results, masked: no paths beyond `~`, no keys, log lines as fixed phrases. Hiding sensitive information, when it's on, applies to both, as to any request. The checks alone send nothing; Check sends only the Test Connection request, and that only when the provider has a key or credentials to test.
- With Claude Code, Codex, Antigravity or Kiro CLI chosen in Settings → AI, `@question` and the later rounds of an AI command's conversation (with the command's prompt) go to that CLI on this Mac, under its own account and service, instead of the provider: the question asked now, its values hidden as for the provider, and for a question about AllInOneIME a few excerpts of the user guide. Each conversation is a new one in the session, its history kept with that CLI (its own session history, named AllInOneIME where the CLI names sessions); nothing is carried from one conversation to the next. Whichever CLI it is, the session may only read the web (search it, open pages): it can't read, list or change files on this Mac, run commands, or use the CLI's extensions, plugins or other agents, and of its MCP servers only the ones you checked in Settings → AI, and only their read-only tools (search, read): what such a tool sends to its server (a search, a page to read) goes where that server goes, as it would from the CLI itself; a question with text you didn't type gets none. The session can still open web pages then: a page or a tool's result with instructions in it could have it put what a tool read into an address it opens, as with any agent given both. To show how many read-only tools a checked server has, Settings → AI itself asks it for its tool list (`initialize`, `tools/list`, nothing else) as you check it and each time the page shows: a program server is started on this Mac for that and stopped, a remote one is sent those requests with the headers the CLI's config gives it (a sign-in token, say), refusing redirects to another scheme, host or port; nothing you typed goes with them. With text you didn't type in the question (selected text, a screenshot's text, a page or another command's output inside it), which could tell the agent to send the conversation to an address of its own, the session may fetch only the addresses you typed yourself, and with none its web tools are off (so too in an AI command's conversation on text you pasted or dictated, where no address in that text counts as typed; nor does one in a question you pasted or dictated into, or in a follow-up you pasted into): Claude Code is kept to those addresses' sites; Codex, Antigravity and Kiro CLI have no web tools then, since they can't be kept to addresses (Antigravity's hook also denies every tool, including web search, in that mode). Continued in Terminal (⌘⏎), it is the CLI as you set it up, a normal interactive session with your own rules, settings, permission prompts, tools and MCP servers, not the web-only session. Whether each CLI is signed in is looked at only by Settings → AI, with a CLI chosen or its choices open. With no faster AI set up (see above), rewriting and translating go to it too, each with its own isolated redaction table so nothing hidden in an `@question` session can be restored into another app.
- Continuing a conversation elsewhere (`@question`'s or an AI command's: ⌘⏎, then ⌥1 …, or a click on the title's button) sends it, with what you typed, to the service you pick: a coding agent on this Mac (Claude Code, Codex, Gemini CLI, Kiro CLI or your own, each with its own account and service), the Claude or Codex desktop app (in its `claude://` or `codex://` link, or through the clipboard), claude.ai, chatgpt.com or gemini.google.com, in the web address or through the clipboard. It goes as you saw it: values hidden from the AI's requests (see below) are in it as they are, since you choose to send it there; a question asked with the window in front goes as the panel shows it, after the window's text it was sent with (see below). Nothing goes anywhere until you pick one; "Copy the conversation" only puts it on the clipboard.
- An `@question` about AllInOneIME itself (naming the app, one of its settings, commands or keys) also sends two or three short sections of the app's own user guide, picked on the Mac (about 3,000 characters at most): the app's documentation, nothing of yours (no settings, no keys); a coding agent you continue such a conversation in is given the guide's path instead. Any other question is sent exactly as before.
- With AllInOneIME Cloud, the sentence goes through the developer's server to a model provider (currently through OpenRouter): the server keeps counts only, never the text. Signing in keeps only your email address.
- A screenshot pasted into a question (⌃V in `@question`, one @ or a follow-up, new) is read on this Mac; its text goes
  with the question, and the image itself, made smaller (long side at most 1568 pixels), goes only to the AI you chose
  when it can see images (the Claude API, Gemini, OpenAI's own API, Bedrock's Claude and Nova models, or the CLI
  answering questions). AllInOneIME never keeps or logs it, nor sends it when hiding sensitive information took something
  out; a CLI answering questions keeps it in that CLI's own session history, as it keeps the questions.
- The window in front (0.7.8; Settings → More Settings → Privacy → "@ reads the window in front and the Chrome page", on
  by default): while you type a request after `@` or `@question`, the text of the window you type in is read on this Mac
  once you pause typing, whatever the request says (then not again for 10 seconds while you edit that request in the
  same app; never while what you typed is a single word of Latin letters, digits and punctuation with no space, such
  as a mention or a command's name), with Accessibility (where you allowed it), never the screen, so that the list can
  offer "Ask AI · with what's in front" and say what it would send. It leaves your Mac only when you pick that row, with
  that request, to the AI you chose; "Ask AI" and every other row send only what you typed. Continuing that conversation
  elsewhere (⌘⏎) sends the window's text as that request had it (never read again), then your question as the panel
  shows it and the answers; the input
  method's own session, whose history holds it, isn't offered then (its agent is started afresh in its place where it
  has one: Claude Code, Kiro CLI). `@reply` reads it whatever you type after it (it is the
  message answered), `@translate`, `@improve` and your prompt commands only when their request points at what is in
  front (`@translate 这个`; see [One @](#one--say-what-you-want-new)); they send it only after the panel has named it. `@agent` in Google Chrome takes the page as described
  there; `@reply` takes a browser's page only as the window, named in the panel first: where the window gave nothing,
  no page goes in its place. What is read: a chat app's conversation above the field (only the messages of the pane the field is in, never a
  sidebar's other conversations, a tab rail, or a header's toolbar or tabs; where that can't be read, nothing of the
  chat app's window), a browser's page (what the window shows of it and the selection; with the caret in a message or
  reply box, only the thread that box belongs to (its part scrolled out of view too, but in a dialog, a frame,
  after the page's main content or under an article straight in the page: what it shows of it), or, with too little above the box
  to be a thread, what it shows of the box's own pane, leaving out what the page marks as another pane beside it (a landmark such as a site's navigation
  or a sidebar, a table such as an inbox's other emails, a list of links such as other chats), and nothing where that
  shows nothing (never the rest of the window in its place); a page that gives no structure to tell by (no landmarks,
  tables or lists of links, under 200 characters before the box) gives what it shows, as a one-line box does; the same
  for `@reply` and `@agent`; a Chromium browser's page tree is turned on for the read and off after, an Electron app's is
  woken as for its fields), the files selected in Finder (their names and paths, and the first characters of a
  plain-text file, which the panel says goes too), or any other window's title and visible content (not a toolbar's or a
  format bar's controls). It goes with sensitive information hidden as for any request; a question asked with it isn't
  kept in your recent questions. Never read: during secure input, in an app with No AI, in a field the Mac hasn't told is
  no password field (nor any password field's value), in a terminal or a password manager, the input method's own
  windows, with a selection or something pasted (they are what goes), with the switch off; a file selected in Finder on a
  network volume isn't opened. A pause or a read under way is dropped when you leave the field or the Mac locks or
  sleeps. AllInOneIME keeps nothing of it and logs only its kind and length; a CLI answering questions keeps it in that
  CLI's own session history, as it keeps the questions.
- Your name (Settings → More Settings → Privacy → "Your name", `yourName`; empty by default, never filled in for you, never
  synced): once you set it, a request that takes the window in front ("Ask AI · with what's in front"; `@translate`,
  `@improve`, `@reply` and your prompt commands when they point at it; the Chrome page `@agent` and `@reply` take) also
  says "The user is: <your names>. Messages signed with any of these names are the user's own. In your answer, call
  the user "you", never by these names (text you translate, rewrite or quote keeps them)." (for `@translate` and
  `@improve`, in the instructions, not in the text they rewrite), so the AI can tell your messages there from the
  others'. It goes only with those requests, where they go, with sensitive information hidden as for the rest of them (a
  name among your words to hide goes as its placeholder, the same one as in the window's text). No other request carries
  it: not "Ask AI", a selection, something pasted with ⌃V, autocomplete or Translate as You Type. Left empty, nothing is
  sent.
- Hide sensitive information (Settings → More Settings → Privacy; on by default for new installs since 0.7.6, while an install from before keeps its setting, off unless you turned it on): before any request goes out (`@improve`, `@translate`, `@question`, your prompt commands and prompt plugins, with every provider including AllInOneIME Cloud), email addresses, phone numbers, payment card numbers (Luhn-checked), API keys and tokens (`sk-`, `sk-ant-`, `AKIA…`, `ghp_`, `xox…` and long random strings), IP addresses and your own words (a codename, a name) are replaced on the Mac with placeholders such as `[EMAIL_1]`, `[PHONE_1]`, `[ITEM_1]`; the same value gets the same placeholder. The model's results get the real values back before they're shown or inserted, and the panel says "2 items hidden from the AI". A result whose placeholder the model changed beyond recognition is shown as written, marked "⚠ placeholder changed". Jargon list entries holding a hidden value aren't sent. Each kind can be left out in the config (`"phones": false`). Full-width forms (`zhang＠example.com`, `１３８…`) are found too, and a value or phrase may be split by a line break. Your own words containing `&`, `<`, `>` or `"` (such as `AT&T` or `R&D`) are also hidden inside escaped context layers (`@reply`, screenshots, pages, the window in front) and restored unescaped, while literal HTML entities in text you typed keep their spelling. One-off writing commands routed through a CLI (`@improve`, `@translate`, `@reply`) use an isolated redaction table separate from `@question` sessions. It recognizes formatted values like emails, numbers and keys; it can't recognize names or addresses (add those as your own words), nor look-alike letters from other alphabets. Applies to requests to your AI service; `@agent` (with the Chrome page it takes along), plugins that fetch from a website (`@stock`) or open one (`@x`) and script extensions send text as typed. In the config: `redaction` (`enabled`, `emails`, `phones`, `cards`, `keys`, `ips`, `customWords`).
- Autocomplete (off by default) reads the text around the caret after each pause (up to 1,500 characters before it and
  200 after it, never during secure input, in a password field it can tell (without Accessibility a few aren't told:
  Troubleshoot says so) or in the apps it never runs in) and sends of it the
  caret's line, up to 200 characters before it in the same language and up to 200 after it to the AI provider you
  picked in Settings, the one commands use, with sensitive information hidden first only when "Hide sensitive
  information before sending" (Settings → More Settings → Privacy, on by default for new installs) is on, as for any request;
  with Apple Intelligence or AllInOneIME Cloud picked, it stays on this Mac (Apple Intelligence; never AllInOneIME Cloud).
  Where it's turned on, the switch says where the text goes. Nothing of it is kept but its last 20 suggestions in memory
  and its counts (no text) in the input method's own preferences.
- Suggestions: a plugin's completions are on once you install the plugin, approved as it is then (the hosts it reaches,
  whether it looks up what you type, its script); an update that changes one of them turns them off until you turn them
  on again, and any you turn off in Settings stays off. Its script reaches only the hosts it lists; it never sees what
  you type, the app or the field, but for a lookup (which Settings names, with where it goes) what follows its prefix. A
  script extension's suggestions are on by default too (your own as they load, an extension source's as you add it)
  and run its script on this Mac. A `suggestions` custom command's program runs on this Mac, given only (for a lookup) what you
  typed after its prefix. Code's rows come from its language's pack and the field's text, on this Mac. The
  lists, the tokens and the lookups are never logged, sent to the AI, learned or synced; see
  [Suggestions and Code](#suggestions-and-code-new).
- The input method reads the clipboard text when you press ⌃V (the history's panel shows what's on it) or ⌘V in a command; content that password managers mark as concealed isn't read. Text appended to a command is shown in it first and, again, is sent only when you press the action key. Recent macOS versions ask whether AllInOneIME may read the clipboard: allow it. To stop being asked every time, set AllInOneIME to Allow in System Settings → Privacy & Security → Paste from Other Apps.
- Clipboard history (on by default, Settings → Common): after each copy, the input method reads the plain text copied (or the image, 0.6.8.2), only while macOS lets it without asking (Paste from Other Apps: Allow; it never makes macOS ask in the background), and keeps the last 20 (5–100) in `~/Library/Application Support/AllInOneIME/clipboard-history.json`, readable only by your user account and excluded from backups. Never what a password manager or clipboard tool marks as concealed, transient or auto-generated, nothing copied in a password manager (1Password, Bitwarden, Apple's Passwords, Keychain Access …: its app in front at the check that finds the copy or the one before), nothing copied during secure input (checked once a second: a copy is dropped when secure input was on at the check that finds it or the one before, so secure input on for less than a second between two checks can go unseen), no files, no image over 10 MB. Images are kept as PNG files, with a small thumbnail each, in `~/Library/Application Support/AllInOneIME/clipboard-history-images/` (readable only by your user account, excluded from backups); an image that drops out of the last 20 is deleted. Pasting one puts it on the clipboard until the app has read it, then your clipboard back (without Accessibility it stays there, for your own ⌘V; without Paste from Other Apps' Allow it is pasted and stays there, your clipboard never read). It stays on this Mac: never synced, never sent to an AI or anywhere, never logged (only how many). Clear History deletes it all, images too, and so does turning it off.
- In password fields macOS switches to its own keyboard (U.S. or ABC) and back when you leave them. Whenever the app you type in holds secure input, AllInOneIME doesn't compose text: keys go in as typed. And while the system is in secure input (password fields, Terminal's Secure Keyboard Entry, etc.), nothing is sent to the AI. Until the Mac has told that a field is no password field, the field is treated as a password field for reading: a command reads neither the selection (`@` on selected text) nor the text around the cursor (`@reply`); what you type after the command is still sent when you run it. That holds where the Mac can't tell (Accessibility not allowed, nothing answered in time) and until it has answered: it is asked in the background as soon as a field gets the focus (once per field, never during secure input), so the answer is usually in before the first key; an `@` pressed before it is starts without the selected text (Esc and `@` again takes it). In Chrome and the other Chromium browsers, which tell nothing of a page's field until its accessibility tree is on, `@` on selected text turns the tree on for the read (as for the window in front) and reads the selection only once the field is told no password field. Password-manager fields do not learn words, show suggestions or run autocomplete even when a key arrives before the focus notification; suggestion rows disappear if a field is later identified as a password field.
- `@note` and `@reminder` don't go to the AI: AllInOneIME hands the text only to Notes and Reminders on this Mac, and reads the reminder's time on the Mac too (whether those apps sync it to your other devices depends on their accounts, such as iCloud). So they work during secure input as well. `@note` to a folder writes a file on this Mac (it syncs if the folder does, as an iCloud Drive or Obsidian Sync folder would). `@note` to Notion sends the note to Notion (api.notion.com, with your integration's token, kept in the keychain), and only then: not during secure input.
- `@reportissue` (and "Report an Issue…") posts nothing itself: it opens GitHub's new-issue page in your browser, prefilled with the draft and the facts listed above (the candidate panel, or Settings' sheet, shows them first). The draft is written by the AI you chose, as any AI command's request (hiding sensitive information applied, never in an app with No AI): it gets your sentence and those facts, the last input events among them. The events are kinds only (a key's class, never which key; a candidate's place; a command's kind, never your own command's name; a commit's length; an AI request's error kind), kept in memory only (at most 50, gone when the input method quits), and nothing at all while secure input is on or in an app with No AI. The hangs, exceptions and crash are their kind, when, and the input method's own function names (a crash is read from the report macOS keeps on your Mac for the input method's last crash). On ⏎ a picture goes on the clipboard: the input method's own candidate panel as it was before you typed the command, or the window in front, only where screen recording is already allowed (never asked for); it stays on your Mac unless you paste it on GitHub. Opening the page gives GitHub that prefilled text in its address; the issue is only posted when you click Submit there.
- This week's stats (Settings → This Week, `@stats`, the menu bar panel's card) keep counts and command names, never what you type: each command run (its name, whether it is your own, built-in or a plugin's, whether it used AI), the apps they ran in as salted hashes of their bundle IDs (only how many apps is shown), the clipboard history pastes and how many characters you typed through the input method (a number only, never the characters themselves), per day, for the last 8 calendar weeks, in `~/Library/Application Support/AllInOneIME/usage.json` (readable only by your user account), not in config.json. A command of your own that you delete or rename loses its name there (its runs are kept, without it; one still waiting for its answer then isn't counted). The salt is random and isn't in that file: it is the input method's own keychain item, on this Mac only, never synced (lost, a new one is made, and the week's apps are counted again from there; if the keychain won't keep it or can't read it, the apps aren't counted until the input method starts again, and those counted before are kept). A usage.json that can't be read is kept beside it as `usage.json.unreadable-<date>`, never written over. Nothing is counted during secure input or in a field AllInOneIME knows is a password field. Never what you typed, a command's text or what was pasted, never a time finer than the day. They stay on this Mac: never synced (not with iCloud either), never sent. The picture goes only where you copy or save it. Settings → More Settings → Privacy → Learned… lists them; Forget there, or Forget All, deletes them (those kept aside too) and the salt, and a command still waiting for its answer isn't counted when it comes.
- `@open` searches only on this Mac. It remembers what you opened with it (the latest 200), in the input method's own preferences (not in config.json), to list those first.
- For "Add App…" in Settings (More Settings → Suggestions → In these apps, More Settings → More Settings → Privacy → Apps without AI), the input method keeps the bundle IDs of the last 12 apps you typed in, in its own preferences; nothing else about them.
- What the input method learns on this Mac stays on this Mac, never in the config file and never synced: each app's starting input (and the switches toward one), the apps where typos couldn't be fixed, those whose field didn't take a result in place of the selection, the suggestion rows you picked, and the language you last typed in each conversation (the latest 500, each by a salted hash, HMAC-SHA256, of its app and window title, with the chat's name where the window shows it apart, never the title or the name; only where the title tells the conversation apart: a web page's, or one with the chat's name; the salt is this week's stats' salt above, in the keychain, not in learned.json, and without it nothing is remembered), in `~/Library/Application Support/AllInOneIME/learned.json` (app IDs, inputs, counts and times, and for a picked row what it matched, such as an issue number or an item of your list; never text you typed), and with them the apps where autocomplete stopped by itself and the models that refuse a temperature (kept where they were before). What 0.6.6 and earlier kept elsewhere moves in at the first launch. Settings → More Settings → Privacy → Learned… lists all of it, with Forget for each and Forget All (the conversations' languages have no row; Forget All forgets them). Forget on This week's stats row forgets them too: it replaces the salt, so no conversation remembered before is found again. To choose a field's language, the window's title, the text before the caret and, in any app that shows them to Accessibility, the last messages above the field and the chat's name are read with Accessibility (where you allowed it) as the field takes the focus: on this Mac only, never kept (but as the hash above), never sent. Nothing is read in a password manager; no messages or chat's name are read for a search field, a name being renamed in a list or anything that is no field you type text in, and nothing is kept for those or for a browser's address bar.
- `@question` remembers your last 5 questions with their answers and when they were asked, only on this Mac (unless you choose to sync them through iCloud, see above), in `~/Library/Application Support/AllInOneIME/recent-questions.json` (readable only by your user account), to list them under `@question`; a saved answer is shown from there without going online. Nothing is kept while secure input is on, and questions asked on selected text aren't kept at all (their answer is about the selection, which would end up on disk). Turning off "Remember recent questions" in Settings → AI → AI Commands deletes them too; turning it off through the search's Change: … (`rememberQuestions` in the config) keeps them, so it can be undone exactly. "Forget" deletes them.
- To list your notes, the menu bar panel keeps the id (the note's in Notes, the file's path, or the Notion page's address) and first line (up to 80 characters) of the last 30 notes saved with `@note`, in the input method's own preferences, also while the panel is off. Opening the panel never asks Notion anything.
- `@js` runs only when you press the action key, and only code you typed or pasted yourself: the AI's answers and other commands' output are never run as code. It runs in a separate process that can't read files, reach the network or run other programs, and not during secure input. `@py`, if you add it from Settings' examples, is a `run` command of your own: it uses your Mac's `python3`, which can read and write files and go online as it does in Terminal.
- Update check: once a day (unless "Check for updates automatically" is off), AllInOneIME downloads https://allinoneime.com/update-v2.json and its signature; nothing you typed goes with them. The manifest's request carries one identifier in its User-Agent, `AllInOneIME/<version> (install <id>)`: a random 16-digit hex number made on this Mac and kept in the input method's own preferences (never synced), so installs can be counted. Turning off "Send an anonymous install ID with the daily update check" in Settings → Privacy (`sendsInstallID` in the config) stops it and deletes the number; turned on again, a new one is made. An update of the app is downloaded, from the GitHub release, only when you click Update (the Chinese language pack's own updates: below).
- Chinese language pack updates (0.7.7): with the Chinese pack installed, about 30 seconds after the input method starts
  and with each update check, AllInOneIME asks for https://languages.allinoneime.com/packs.json and its signature
  `packs.json.sig` (the signed list of language packs); when the list offers a newer Chinese language pack made for this
  version, AllInOneIME downloads it by itself, without asking, from the GitHub release the list points at (about 35 MB),
  checks it against the signature and its SHA-256, and installs it in the background. These requests carry the
  system's default User-Agent (the app's name and build number, the versions of macOS's network library and of Darwin)
  and nothing else of yours: no install ID, nothing you typed, none of your settings. Turning off "Check for updates
  automatically" (Settings → About) stops them; a pack you removed is never downloaded. The Chinese pack (from its 1.1.0)
  carries rime-ice's Lua scripts, which run in the input method with your user account's rights (they can read and
  write your files): whoever holds the language packs' signing key can send code to this Mac this way, without a click.
- Extension sources: git runs on your Mac, as you, only for the sources you added: a fetch once a day for those that
  check by themselves (none for a pinned one), and when you click Check Now, Update or Re-clone. It talks only to the
  repository's host, signed in by your own git and SSH setup; nothing you type goes with it.
- Sync through iCloud (off by default): only into your own iCloud Drive, `~/Library/Mobile Documents/com~apple~CloudDocs/AllInOneIME/`,
  which Apple syncs to your other Macs; nothing goes to the developer's servers. What goes there: `settings.json` (the
  synced settings, each with when it changed and a random id per Mac; your custom commands, also those that run a
  program, which still run only when you pick them), `jargon.txt` (your jargon list), `rime/` (each Mac's snapshot of
  what pinyin learned, nothing else of the Rime folder: your custom phrases and Rime settings stay on the Mac), and only
  if you turn them on, the words you hide from the AI (in `settings.json`) and `questions.json` (recent questions and
  answers, readable only by your user account). Turning those two off leaves them in iCloud until you remove them
  ("Remove from iCloud…" in the ⋯ menu, which removes all of it). Never: API keys, tokens or passwords, extension sources, extension folders and plugins, what
  the input method learned on this Mac, clipboard history and its settings, the recent apps, window state, the sync switches. iCloud Drive is end-to-end encrypted only with
  Advanced Data Protection. This Mac's own record of what it synced is in
  `~/Library/Application Support/AllInOneIME/iCloudSync/state.json`.
- Logs don't record what you type. For every third-party input method, macOS warns "The developer can access anything you type with this input source"; it's a generic system warning.

## Development

```sh
make test         # unit tests, plus tests that run the real Rime engine (and make strings-check): make test-mac
make test-mac     # the Mac app's tests, the Rime ones among them, and the pinned core's tests that run the input method
make lint         # the static checks every change passes: SwiftLint and the file size ratchet (new problems only), make strings-check, the core's pin
make check        # make lint, then make test: what CI requires of a pull request
make strings      # adds new interface text to Resources/Localizable.xcstrings, marks what's unused stale
make pack         # the Chinese language pack: build/packs/zh-pinyin-<version>.tar.xz, its sha256, its packs.json entry
make packs        # all the language packs: Chinese, and Korean and Hindi from the core's LanguagePacks/ (ko-hangul, hi-phonetic)
make selftest     # drives the input method through a simulated text field: real Bedrock calls
make realtest     # types into a real app's text field (needs the screen unlocked; takes over the foreground for about 1 minute)
make screenshots  # regenerates the screenshots in docs/
make cli && .build/release/allinoneime-cli "this is a blocker bug your team need fix it asap"   # try @improve's versions in the terminal (--prompt for another prompt)
make icon         # regenerates the app icon and the menu bar icon from Resources/AppIcon.png
make dmg          # the release installer, build/AllInOneIME-<version>.dmg (universal; needs the Developer ID certificate it's signed with and DIST_PROFILE, the provisioning profile; optionally notarized), and the in-app update, build/AllInOneIME-<version>-update.zip
make app PROFILE=<profile> SIGN_IDENTITY=<a certificate it lists>   # a build with the keychain entitlements: it can sync keys through iCloud Keychain
make update-test  # the in-app updater end to end: a temporary install, a test server on 127.0.0.1, a test key (never the installed app)
```

`make selftest` and `make realtest` don't depend on your settings. The self-test uses a config of its own (Amazon Bedrock with the AWS profile and region from yours, everything else the defaults); the real-app test sets the provider to Bedrock while it runs and puts yours back. What they can't check at the moment is skipped, not failed: live Bedrock checks without credentials for that profile, anything typed while secure input is on (a password field), Apple Intelligence's checks where the on-device model isn't available, and the Electron harness's without `ELECTRON_HARNESS`; a locked screen ends the self-test at once. The summary counts passed, failed and skipped checks, with why each was skipped, and the exit status says how the run went: 0 (PASSED) when every check ran and passed, 1 (FAILED) when one failed, 2 when none failed but some were skipped or couldn't run (INCOMPLETE, or SKIPPED when nothing that types ran; BLOCKED: the real-app test started on a locked screen). 2 isn't a pass: `make selftest` and `make realtest` fail on it too. The self-test's `--…-only` subsets exit the same way, and its last line says the same for scripts: `SELFTEST-RESULT {"passed":N,"failed":N,"skipped":N,"status":"pass|fail|incomplete"}`.

How a real app's field answers the input method can be recorded, to turn into a host profile or a scenario for the
host tests (the core's [Tests/HostScenarios](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Tests/HostScenarios)): start the input method with `ALLINONEIME_IMK_RECORD` set (`launchctl setenv
ALLINONEIME_IMK_RECORD 1`, then `killall AllInOneIME`; `launchctl unsetenv` and the same to stop), and every call it makes
of the field (IMK's), with the field's answer and the key it came in, goes to
`~/Library/Logs/AllInOneIME/imk-recording.jsonl` (or the absolute path given instead of `1`), one JSON object a line,
until the file is 50 MB. What you type is never in it, only its length. It stays on this Mac, and no setting turns it on.

Interface text is written as `tr("中文", "English")`: Simplified Chinese and English come from the code, other languages
from the String Catalogs, the core's [Resources/Localizable.xcstrings](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Resources/Localizable.xcstrings) for the core's
text (its own `make strings` keeps it, in its repository) and `Resources/Localizable.xcstrings` for the app's own (merged and compiled into each app by the Makefile with Xcode's `xcstringstool`), keyed by the
English text with `%@` for each interpolation. After adding or changing text, run
`make strings` (`make test` fails until then; the self-tests' text, in `*SelfTest.swift`, isn't for translators). Where
one English text means two things (`make strings` reports them, and `make strings-check` fails on them), give one a key
of its own, a short dotted name for where or how it is used: `tr("删除", "Remove", key: "remove.delete")`; its English is
the key's English value in the catalog. Adding a language is adding its column to the catalog: reviewed translations,
one JSON file per language (`"core\t<key>"` or `"app\t<key>"` → its translation), go in with
`Scripts/import-translations.py <folder> --core <a clone of the core's repository>`, which never touches English and
refuses a translation whose placeholders aren't its key's. The core's own texts take the
interface language's code and look it up the same way (`InterfaceText.lookup`, which each app sets: its `.lproj` bundles
on macOS; elsewhere `StringCatalog` reads the catalog's tables).

Code layout: this repository is the macOS app; the core every platform shares is a Swift package of its own in its own
repository, [AllInOneIME-Core](https://github.com/MicroZ-LLC/AllInOneIME-Core) (it builds and tests on its own, on macOS, Linux and Windows: its
`make check`), with its own pull requests and Quality gate. `Package.swift` here pins it to a commit (`coreRevision`, a
commit on the core's `release-<version>`; at a release its version, `exact:`, tagged `v<version>` there), and SwiftPM
checks it out in `.build/checkouts/AllInOneIME-Core` (`Scripts/core-dir.sh` prints where). To build on a change to the
core, `swift package edit allinoneime-core --path <your clone of it>` (`swift package unedit allinoneime-core` ends it);
a change that needs both repositories is a core pull request first, then one here that pins its head (`make lint`'s
`core-pin` fails until the core's is merged; on a branch not named `<version>/<name>` or `release-<version>` it can't tell
the release, so say it: `make lint LINT_BASE=origin/release-<version>`). The Windows app, on hold, is in its own repository,
MicroZ-LLC/AllInOneIME-Windows, on the core's tags.

- [`Sources/AllInOneIMECore`](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Sources/AllInOneIMECore) (the core's): Bedrock client, SigV4, prompts, the two-level input state machine (including commands); no AppKit dependency
- [`Sources/AllInOneIMEText`](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Sources/AllInOneIMEText) (the core's): the interface text and its language (`UIString`, `InterfaceText`, `InterfaceLanguage`, and `StringCatalog`, which reads the catalog where there are no `.lproj` bundles); all the settings launcher links (`AllInOneIMECore` re-exports it)
- [`Sources/AllInOneIMEQuickJS`](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Sources/AllInOneIMEQuickJS) (the core's): QuickJS-ng (its C sources in its `Sources/CQuickJS`), the JavaScript of plugins and `@js` where there is no JavaScriptCore (Windows, Linux, Android)
- [`Sources/AllInOneIMERime`](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Sources/AllInOneIMERime) (the core's): librime wrapper
- [`Sources/AllInOneIMECLI`](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Sources/AllInOneIMECLI) (the core's): the command line, `allinoneime-cli` (`make cli`), run by each platform's own `main`
- `Sources/AllInOneIMEMac`: what only the Mac has (key layouts, code signing, Spotlight, AppleScript, the updater's install), and `Platform.mac`
- `Sources/AllInOneIME`: the InputMethodKit input method, candidate panel, settings window
- `Sources/AllInOneIMESettings`: the "AllInOneIME Settings" launcher
- `Sources/AllInOneIMEInstaller`: "Install AllInOneIME" on the disk image: installs, updates and uninstalls

Language packs have their own library, apart from the plugins: the repository
[MicroZ-LLC/AllInOneIME-languages](https://github.com/MicroZ-LLC/AllInOneIME-languages), served at
https://languages.allinoneime.com/, signed with their own key. `make pack` builds the archive; it's published as a
release asset there (release `zh-pinyin-<version>`, `ko-hangul-<version>`, `hi-phonetic-<version>`), and `swift Scripts/build-packs-index.swift <languages repo>
build/packs/*.tar.xz.json` writes `packs.json` there and signs it into `packs.json.sig` with the language packs' key
from the keychain (`allinoneime-languages-signing`). The app reads https://languages.allinoneime.com/packs.json, checks
the signature, then the archive's size and SHA-256. To try a pack from a local server: `--test-key` signs with a test key, and
`AllInOneIME --install-pack zh-pinyin --library http://127.0.0.1:8765/ --key <its public key> --packs-dir <folder>`.

Releasing a version (the in-app updater reads https://allinoneime.com/update-v2.json, signed with the releases' own key):

1. The core's version, in [the core's repository](https://github.com/MicroZ-LLC/AllInOneIME-Core): a pull request on
   its `release-<version>` bumps `Sources/AllInOneIMECore/AppVersion.swift`; merge it once its Quality gate passes
   (with a merge commit). Don't tag it yet: a tag is never moved, so it waits until this Mac has passed its checks
   with that commit (the end of step 2).
2. The release commit, here, on a branch `<version>/release` off `release-<version>`:
   - Pin the core's merged version commit, by revision as during the cycle: `coreRevision` in `Package.swift` takes
     it, then `swift package resolve`.
   - Bump the three Info.plists (`AppVersionTests` checks they agree with the core's `AppVersion.swift`).
   - Write the changelogs: `mkdir -p build && python3 Scripts/changelog.py release <version> <YYYY-MM-DD> >
     build/release-notes.md` dates the unreleased section of both, with the fragments in `changes/` added to it (each
     change writes one, AGENTS.md rule 15), removes the fragments with `git rm`, and saves the release notes for step 6
     (`python3 Scripts/changelog.py preview` prints them beforehand, changing nothing).
   - `make lint`, then commit all of it (`Package.swift`, `Package.resolved`, the Info.plists, the changelogs, the
     removed fragments) and open a pull request into `release-<version>`. Merge it once its "Quality gate" and
     "review" pass.
   - On an unlocked Mac, `make test-screen`: the tests that need windows drawn on screen, which CI skips while the Mac
     mini's screen is locked (its Quality run says so in a warning and in its summary, and the weekly health report
     counts the runs that skipped them). Not optional unless the release commit's own Quality run didn't skip them.
   - Only now, with the gate, `make test-screen` and the on-screen checks passed on that commit, tag the core:
     `git push <the core's remote> <the pinned commit>:refs/tags/v<version>`. That is the commit the release pins, and
     the tag the Windows shell (MicroZ-LLC/AllInOneIME-Windows) builds on. The core's "Release tags" rule refuses to
     move or delete it: a core bug found after this needs a new version.
   - Pin the tag, in a second small pull request into `release-<version>`: in `Package.swift`, the core's dependency
     takes `exact: "<version>"` in place of `revision: coreRevision` (and the `coreRevision` constant goes); then
     `swift package resolve`, which writes the version and the same commit into `Package.resolved`. `make core-pin`
     checks the pair, that the tag is the pinned commit and that the core's `AppVersion.string` is `<version>`. The
     core's code is the same commit's as before, so nothing but the pin's form changes.
3. The release pull request, from `release-<version>` into `mainline` (its gate checks the pin as a release's again:
   `exact:`, tagged). Merge it once its "Quality gate" and "review" pass, then tag its merge commit:
   `git fetch origin && git tag v<version> <its merge commit> && git push origin v<version>`. Steps 4 to 8 work
   from that tag (`git checkout v<version>`).
4. `make dmg NOTARY_PROFILE=<profile>`: `build/AllInOneIME-<version>.dmg` with its `.sha256`, and
   `build/AllInOneIME-<version>-update.zip` (both apps, as the disk image's installer carries them). The apps and the
   image are signed with the Developer ID Application certificate in the keychain, and the image is notarized with
   that `xcrun notarytool` keychain profile and stapled. The input method carries the Developer ID provisioning profile
   (`Resources/Signing/AllInOneIME-DeveloperID.provisionprofile`, `DIST_PROFILE`), which grants its keychain entitlements;
   the build stops if the profile doesn't list the signing certificate, provision all devices, or have 30 days left
   (`Scripts/profile-entitlements.sh`) or the signature lacks the keychain entitlements, and runs the signed input method
   once (macOS kills one whose profile doesn't fit). An empty `DIST_PROFILE` stops it too: a release without the
   entitlements would lose sight of every key that moved into iCloud Keychain.
   The profile lists the team's three Developer ID Application certificates (all G1) only: before signing with another
   (a G2 one), make a new profile in the developer portal (by hand: the App ID's signing isn't left to Xcode) that lists
   it, and commit it.
5. When the Chinese pack's data changed (`PACK_VERSION` raised in the Makefile: 1.1.0, with 0.7.7, has rime-ice's Lua
   scripts and lunar database in its `lua/`, Quick's data and the Cangjie shape codes' table, none of which the app
   carries any more), publish the pack **before** the app: `make deps && make pack` builds
   `build/packs/zh-pinyin-<version>.tar.xz`, its `.sha256` and its `packs.json` entry (`.json`, whose minimum app version
   is `PACK_MIN_APP`); check it (`tar -tJf` lists `lua/date_translator.lua`, `lua/lunar.db`, `lua/LICENSE`,
   `quick5.schema.yaml` and `aux_code/cangjie5_quick_code.txt`, and no `bopomofo` or `wubi86` file); upload the archive
   to a new release `zh-pinyin-<version>` of MicroZ-LLC/AllInOneIME-languages (the address `PACK_URL` names); then
   `swift Scripts/build-packs-index.swift <languages repo> <entries>…` with the new entry and every one `packs.json` lists
   now (each saved as a file; zh-pinyin 1.0.0's too: 0.7.6 and earlier keep getting it, since 1.1.0's minimum app
   version hides it from them, and they would refuse its `lua/` and lose the Moqi, Xiaohe and Wubi tables) writes
   `packs.json` and signs it into `packs.json.sig`; commit and push both there. Check that
   `AllInOneIME --install-pack zh-pinyin --packs-dir <an empty folder>` installs the new version. Only then the app (step
   6): once it is out, it updates a 1.0.0 it finds to the new pack by itself (`LanguagePackAutoUpdate`), and Settings →
   Common's Download gets it at once; an app published first would type pinyin without rime-ice's Lua features until the
   pack is. `make app` (so `make dmg` too) stops if anything GPL is in the bundle (`Scripts/check-bundle-licenses.sh`).
6. Upload both to the GitHub release `v<version>` (on the tag of step 3) and publish it, with `build/release-notes.md` as its notes, a summary
   added atop each language (`**New:** …`, `**新功能：** …`) and the disk image's SHA-256 line at the end, as earlier
   releases have them.
7. `make update-manifest UPDATE_SUMMARY_EN="…" UPDATE_SUMMARY_ZH="…"` (a sentence or two each): writes
   `site/public/update-v2.json` (version, build and minimum macOS read from the apps, the asset's address, size and SHA-256,
   the release notes' address and the summary) and signs it into `update-v2.json.sig` with the key from the login keychain
   (`allinoneime-releases-signing`; macOS may ask to allow access). Commit both on a branch and merge it into `mainline`
   through a pull request: `mainline` and `release-*` take no direct push (`Scripts/protect-branches.sh`), only a PR whose
   "Quality gate" and "review" checks passed. 0.7.1 and later read update-v2.json;
   `update.json` (and its `.sig`), which 0.7.0 and earlier read, is written as well only for a release whose apps still
   have the old system identity, 0.7.1 (the last version those can install), and is left as it is from 0.7.2 on: it names
   0.7.1 for good, which moves AllInOneIME to the new identity.
   0.7.2's summary (what 0.7.1 shows before it installs it) says that macOS asks again for the permissions given to
   AllInOneIME, for instance `UPDATE_SUMMARY_EN="AllInOneIME gets its own system identity: your settings and keys come
   along, and macOS asks once more for the permissions you gave it (Accessibility, Paste from Other Apps, Automation,
   Contacts, Reminders, Notifications); About says which."` and `UPDATE_SUMMARY_ZH="AllInOneIME 换成自己的系统身份：设置和密钥都会
   带过来，macOS 会再问一次你给过它的权限（辅助功能、从其他 App 粘贴、自动化、通讯录、提醒事项、通知），「关于」页会说是哪些。"`.
8. Deploy the site (`cd site && npx wrangler@4 deploy`), only once the release's assets download: the apps check once a day,
   and `AllInOneIME --check-update` shows what they see.
9. In [the core's repository](https://github.com/MicroZ-LLC/AllInOneIME-Core), a pull request from `release-<version>`
   into its `mainline`; merge it (a merge commit). Then cut the next `release-<next>` from `mainline` in both
   repositories together, and here open the next cycle with a pull request into the new `release-<next>` that pins
   the core by revision again: `revision: coreRevision` with `coreRevision` the head of the core's `release-<next>`,
   then `swift package resolve` (`make core-pin` fails on a cycle pinned to another release's `exact:`).

The app checks the manifest's signature with the public key built into it before reading it, never installs a version that
isn't newer, downloads only over https from allinoneime.com or the repository's GitHub release assets, and installs the
archive only once its size and SHA-256 match the manifest, both apps' bundle IDs, versions and code signatures check out and
the new input method starts. The input method then hands over to its own executable as a helper (`--apply-update`), which
waits for it to quit, swaps the apps the way the installer does (the old ones moved aside, put back if anything fails) and
registers the new one. To try it against a local server: `make update-test`, or `--test-key` with
`Scripts/build-update-manifest.swift` and `AllInOneIME --install-update --manifest-url http://127.0.0.1:<port>/update-v2.json --key <its public key> --target-dir <folder>`.

The bundle ID is `com.allinoneime.inputmethod.AllInOneIME` since 0.7.2, AllInOneIME's own system identity (AllInOneIME
Settings: `com.allinoneime.settings`; the keychain access group: `9SR8N3UD5Y.com.allinoneime.shared`): macOS uses it to
remember the added input source and the permissions granted to it. 0.7.1 and 0.7.1.1, the last versions with the earlier
identity, move an install to this one, carrying the preferences and keychain items over (by their own update, or
`AllInOneIME --migrate-identity <the new AllInOneIME.app>`, which the installer and `make install` call); this version
relies on that, and tells an install of another identity only by its bundle ID not being this one's
(`Sources/AllInOneIMEMac/SystemIdentity.swift`). The input method is found by its bundle ID in ~/Library/Input Methods,
whatever its folder's name (`Updater.installedInputMethod`; the installer, `make install`, the updater and AllInOneIME
Settings all do): 0.7.1.1 and new installs put it in `AllInOneIME Input.app`, a path no version with the earlier identity
had, so that macOS files its input source under its own bundle ID at once (Text Input Sources files an input method by
its path, and every running process keeps the bundle it once read there: 0.7.1 put 0.7.2 in `AllInOneIME.app`, the earlier
identity's path, where it can stay filed under the old bundle ID until the user logs out). An update keeps the folder it
finds. The keys 0.7.1 kept in the login keychain come as handover items in this
version's access group: at launch the input method imports each into the login keychain as its own item (so macOS never
asks to allow it) and deletes the handover item; and what 0.7.1's cleanup couldn't remove is listed in
`~/Library/Application Support/AllInOneIME/identity-cleanup.json`, which the input method finishes at launch with the
identifiers listed there, never anything of this identity's (`Sources/AllInOneIMEMac/IdentityHandover.swift`,
`IdentityFinish.swift`). macOS lets only the user add a new input method (0.7.1 never asks to enable it): while this
one's input source isn't enabled, nothing of AllInOneIME types, and the About page shows that step first (System Settings →
Keyboard → Input Sources → + → English → AllInOneIME, with a button to Keyboard settings;
`Sources/AllInOneIME/InputSourceStep.swift`), looked at again when the app becomes active and when a text field activates
it; right after the move the input method opens About on it at once, before any other page. The earlier input source in
the record can't be used any more: its entry is taken out only once this one is enabled.
After the move, the input method says once which permissions to allow again (About, with Troubleshoot).

### Contributing

Every change, whoever writes it (a person, Claude Code, Codex, Kiro or the agent pipeline), follows
[AGENTS.md](AGENTS.md), the repository's rules (Claude Code reads it through `CLAUDE.md`), and goes into `mainline` or a
`release-*` branch only through a pull request that passed the same two checks:

- **Quality gate** (`.github/workflows/quality.yml`): `make lint`, and `make test` (`make test-mac`) on the
  maintainer's Mac, with the pinned core's tests that need the input method or that Mac. A pull request runs the tests
  only when its files can affect them (`Scripts/test-scope.sh`: `docs/` or `site/` alone don't); a push to `mainline`
  or `release-*` runs them always. The updater's end-to-end test (`make update-test`, offline) runs on the
  maintainer's Mac too when a change touches the updater, the installer, the core's pin or how the apps are built, and
  on every push to `release-*`. Run `make check` before you push. The core's own tests run in
  [its repository](https://github.com/MicroZ-LLC/AllInOneIME-Core)'s Quality gate: macOS decides it, Linux and Windows run too and don't yet (`make check` there,
  or `Scripts/test.sh`, which runs them on Linux too).
- **review** (`.github/workflows/review.yml`): an independent review of the diff against AGENTS.md by another model
  (Codex CLI, else Claude Code), as one comment on the pull request. It fails only for a high-confidence correctness
  or privacy problem.

`make lint` holds the code that predates it to baselines: `.swiftlint.baseline.json` (the SwiftLint violations then)
and `Scripts/oversized-files.txt` (the files over 400 lines of code, which may not grow). New code meets the rules, and
old code is fixed as it is touched. After fixing some, `make lint-baseline` lowers the baselines; CI fails a pull
request that raises them. A pull request from a fork doesn't run on the maintainer's Mac: a maintainer who has read it
pushes it to a branch here. Every Monday the Health report workflow updates the pinned "Code health report" issue: the
files over the limit, the baseline, duplicated and unused code, and how each changed, and the tests that failed under
load and passed when run again alone in the last four weeks' checks (each test job keeps their names).

## License

Copyright © 2026 MicroZ LLC. Source available under the [Functional Source License 1.1](LICENSE) (FSL-1.1-ALv2): use it,
read it, change it and share it for anything but a competing product. Each version becomes Apache-2.0 two years after
its release. Versions up to 0.6.1 were released under the GPL-3.0 and stay available under it.

Third-party components (librime and its plugins under BSD-3-Clause; the Chinese language pack, rime-ice's data and Lua
scripts, under GPL-3.0, none of it in the app; Zhuyin's data, rime-bopomofo, rime-terra-pinyin, rime-stroke and rime-essay, Wubi's, rime-wubi, and Quick's, rime-quick and rime-cangjie, under LGPL-3.0) are listed in
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
