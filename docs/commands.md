[← Back to the README](../README.md)

# Commands

Commands start with the magic key, `@` by default; with another one picked in Settings → Typing → Magic key, the
commands below start with it (`~improve`), and so does the app's own text that names them.

The magic key, the symbol commands start with, is `@` by default. In Settings → Typing → Magic key, click **Change** and type another symbol (a click on the big key only plays its animation): `~`, `!`, `@`, `#`, `$`, `%`, `^`, `&`, `*` or `+`; commands then start with it (for example, `~translate`), and the old one types normally. Letters, digits, spaces and the other symbols typing needs (pinyin's keys such as `'` `-` `=` `[` `]` `` ` ``, and the ones pinyin types as Chinese punctuation, such as `,` `.` `?` `\`) can't be the magic key: typing one there is refused, with the reason. Whichever it is, the magic key opens the commands only at the start of a line: in an empty field, at the start of a line, and where nothing is known of what is before the caret (a terminal after a click, a field that tells nothing, with nothing typed there yet). Anywhere else, after a word, a digit, a space, punctuation or Chinese, it is the key it is: in Chinese input `！`, `¥` and `……` for `!`, `$` and `^` (`你好！`, `hello！`), the symbol itself for the others (`hello@`, `谢谢@`, `hi @`). With text selected, it opens the commands for the selection. There is only one magic key: a key combination (below) opens the commands anywhere and replaces the character, which then types normally; a symbol replaces the key combination. A config file with `|`, offered before, keeps it. You can also set it in the config file, where it's called the command trigger: `"commandTrigger": "~"`.

| Command | What it does |
|---|---|
| `@improve` | Polish, a preset AI command: three versions in the sentence's own language (natural, more formal, shorter), 0 is the original; type what to change and ⏎ for another round, ⇧⏎ inserts. Its prompt is yours to edit, rename or remove in Settings → Commands → AI commands. No translation: `@translate @improve` together does both. See [AI commands](#ai-commands-new) |
| `@translate` | Translate, a preset AI command, into the languages you added (Settings → Commands → AI commands → Translate to, drag to reorder): a row each, three versions with only one; the sentence's own language is skipped. `@translate @improve` together translates and polishes in one request |
| `@question` | Ask a question; the answer appears in the candidates, ⇧⏎ inserts it, ⌘C copies it. Writing an email, a reply or a post, it offers 2–3 finished versions to pick. Type on and ⏎ asks a follow-up: the panel becomes a conversation, for as many rounds as you like, and ⌘⏎ continues it in another AI. With nothing typed after it, it lists your last 5 questions, newest first; typing narrows them down (words anywhere in the question, any case, Chinese too). A digit, ↑↓ then ⏎, or a click shows a question's saved answer at once, offline, to insert or copy as usual; ⌘R there asks it again for a fresh answer. With no match, or nothing picked, ⏎ asks what you typed |
| `@reply` | Writes three replies to the message you're answering, in the other party's language and the tone of the app (casual in chat apps, formal in mail, where each reply is a whole email body). It answers the window you're typing in (a chat app's conversation, the page, the window's text); to answer something else, select it, or copy it and press ⌃V ⏎ in the draft, or take a screenshot (⌃⇧⌘4, or WeChat's own) and press ⌃V ⏎; what you type after it says how to reply: `@reply politely decline`. ⌘R writes three more; see [Replying](reply.md#replying-with-reply-new) |
| `@agent` | Hands the task to a coding agent on your Mac, picked in Settings → Commands → Hand to agent (@agent): Claude Code (the default), Gemini CLI, Kiro CLI, or a command of your own (what you typed is added as its last argument). The page also shows whether each is installed and how it starts. Claude Code runs in the background by default, with a notification when it's done (click it to go back to where you asked, with the result beside the caret), or see `@tasks`; asked in a Slack message box, its result goes back into that box when it's empty, for you to send; asked in an email you are writing in Outlook for Mac, it goes back into that email where the cursor stood, unless you changed the email meanwhile. After what you typed, the input method adds a fixed paragraph: if you asked for text to put in, only that text is to come back, plain and without remarks (a question or a change is answered as usual); turn off "Claude Code runs in the background and notifies me" there to open it in Terminal. The other agents open in Terminal with what you typed as their first message. Each uses its own sign-in and settings. In Google Chrome it takes the page along: the address and title, the field you typed in with its form or section (★ marks where you are), the selected text and what's visible in the window (with the caret in a message or reply box, only that box's thread, or its own pane where little comes above it, in its place) — never a password field, never the whole page — so `@agent why doesn't this work` in a sign-in form's username field is about that field, and `@agent why is this blocked` on a pipeline page is about that page; the agent judges which. The page's text goes to the agent as read, marked as coming from the web (not as instructions from you). It needs Accessibility; Chrome builds its page tree for it only while `@agent` is being written there, turned back off after (Settings → Privacy → "@ reads the window in front and the Chrome page" turns it all off). The first time it opens Terminal, macOS asks whether AllInOneIME may control Terminal: click OK. (It was `@claude` before 0.6.4.) |
| `@tasks` | Lists the background Claude tasks (working / done / not finished, when it failed or was stopped / waiting for you) with their last replies; ⏎ goes back to where you asked one (in Terminal when it stopped at a prompt of Claude Code's, such as a permission, ended without a reply, or was asked nobody knows where) and shows its result beside the caret once it is done (⏎ puts it in, Esc closes it), ⌘C copies the reply. Tasks whose result goes back into the Slack message box or the Outlook email they were asked in come first, and say where that is, whether the result waits for you there, or that it's back. The list shows at once as last seen and is brought up to date as Claude Code answers |
| `@settings` | `@setting`, `@settings` and `@system settings` list macOS System Settings first (⏎ opens it) and **AllInOneIME Settings** second (↓ ⏎), from the first three letters on. In the list the magic key alone opens, the row is System Settings too. The gear at the bottom right of the command panel opens AllInOneIME Settings with a click |
| `@stats` | This week's stats in one row: how many commands you ran this week and how that compares with the same days last week, where they came from on a second line. ⏎ opens Settings → General → This Week, ⌘C copies the picture (as Copy Image there), Esc cancels; see [This week's stats](settings.md#this-weeks-stats-new) |
| `@lockkeyboard` | **Lock Keyboard** in the list: no key does anything while you wipe the keyboard. Type `@lock keyboard` (`@lock` is enough), `@clean keyboard` or `@锁键盘` and ⏎; press and hold the lock in the middle of the screen with the mouse for 3 seconds to unlock. It comes back by itself after 5 minutes, and when the Mac sleeps or the screen locks. `@clean` or `@keyboard` alone isn't enough: ⏎ doesn't lock then, and the voice key never locks |
| `@open` | Lists matching files, folders and apps as you type (Spotlight). Several keywords work, separated by spaces: each must be in the path, at least one in the name (a standard folder's name counts for what's in it: `downloads pdf` finds the PDFs in Downloads). Apps and the standard folders are also found by their Chinese names, and a Chinese interface shows them that way. What you opened with `@open` comes first, then apps and those folders, then recently used or changed files; when the names find two files or fewer and no app or folder of those, the files in your home folder are searched by content too, those rows marked "content"; when there's nothing else, ⏎ lists them to pick from instead of opening the first. With a web address (`github.com`, `localhost:3000`, `https://…`), the first row is "open in the browser" and contents aren't searched; a file named exactly that (say `MANIFEST.in`) comes first. Text starting with `~/` or `/` is a path: its folder is listed as soon as it's read, never on the key you type, and the next keys narrow that listing at once (a link to a server's folder is listed as a file), Tab completes it and goes into folders; ⏎ opens, ⌘C copies the path. Spotlight looks on this Mac's own disks and external ones, not on a server's volumes; the list after `@` alone leaves external disks out until `@open` has searched once since the input method started, so that macOS asks for access to one only when you look for a file. Scripts, Java archives (`.py`, `.jar`, `.sh`, `.zsh`, `.bash`, `.pl`, `.rb`, `.command`, `.tool` …), executables, files whose registered opener is a terminal or launcher (such as a `.fish` script opened by kitty), and Finder aliases to them are shown in Finder instead of run on ⏎ (even without an execute bit); folders named like scripts open normally, and app bundles ending in `.APP` are treated as apps. After Tab enters a folder, Esc and typing its path again lists the contents. Web addresses also work with uppercase `LOCALHOST` |
| `@note` | Saves the text to the Notes app, in a folder named AllInOneIME (made when missing), or where Settings → Commands → Take a note (@note) says: Notion, or a folder of Markdown files (an Obsidian vault or any folder); nothing is inserted. Pasted text keeps its line breaks, up to 20000 characters |
| `@reminder` | Adds a reminder to the Reminders app, in a list named AllInOneIME. Write the time in the text; it's read on the Mac, and a row shows what was read: ⏎ or Space adds it, Esc goes back to edit. With a time, it has an alarm then; with only a date, it's all day |
| `@js` | Runs a line of JavaScript and inserts the result: the value of the code's last expression, e.g. `@js [1, 2, 3].map(x => x * 2)`, `@js 2n ** 100n`, or else what `console.log` printed. It uses macOS's built-in JavaScriptCore, so there's nothing to install; it can't read files, reach the network or run other programs |
| `@reportissue` | Reports a problem: write one short sentence after it, in any language, or nothing. ⏎ (or your action key) has the AI draft the issue in English from it and from what the input method collected, shown in the candidate panel as it is written: a title of at most 80 characters, "What happened", "Steps to reproduce" and "What you expected" (your sentence kept under "Reporter's words" when it isn't English). With nothing written the AI's draft isn't used, since it could only guess what went wrong: there is no title, and your last input events are the steps. Without the AI (none set, an app with No AI, a request that fails or takes over 20 seconds) the template is the draft: your sentence as the title and what happened, your last input events as the steps. Under it, "Diagnostics": the last input events (at most 50, kinds only: "letter", "⇧⏎", "candidate picked (2)", "commit (4 chars)", never what you typed; "paused" during secure input or in an app with No AI), the app you started it in (its bundle ID), the hangs, exceptions and crash of the last 24 hours, the app and macOS versions, your Mac's architecture, the interface and input languages, the input scheme (pinyin, shuangpin and its layout, zhuyin …, simplified or traditional), the installed language packs, which kind of AI provider (and the model, if it's a public one; otherwise "custom"), whether hiding sensitive information is on, the action key, and how many custom commands, plugins and extensions you have (and apps with their own settings, if any), never their names, your text, paths or keys. ⏎ again, or a click on the row, sends it to us: no account needed, not public, no picture. If it can't be sent it stays in the panel, to send again or copy. ↓ then ⏎ posts it on GitHub instead: a picture goes on the clipboard (the panel as it was before you typed the command, else the window in front) and GitHub's new-issue page opens, where you paste it with ⌘V, read it all and click Submit (with your GitHub account); Esc goes back. Also in the input menu ("Report an Issue…"), with nothing written, and in Settings → General, where you can write what went wrong |
| `@imessage` | Install it first: Settings → Commands (it stays installed if you used it in the weeks before you updated to 0.7.9). Sends an iMessage: type a name, a phone number or an email (a Chinese name also by its pinyin, in full or the initials) and pick the recipient in the candidate panel (the ones you messaged lately come first; a full number or address works too), then write the message (commands inside it such as `@stock AAPL` run first). ⏎ shows "Send to Alex (…): message" in the panel, ⏎ again sends it, Esc goes back to editing; nothing is typed into the text field. The first time, macOS asks whether AllInOneIME may access Contacts and control Messages: click OK for both |

Example: `@q` ⏎, type `what is quantum computing`, ⏎. `@note books to read: The Three-Body Problem` ⏎ saves a note.
`@reminder call Bob tomorrow at 3pm` ⏎, check the time it read, then ⏎ again to add it.
In Chinese mode, `@open` switches to English letters for the moment and goes back to Chinese when you're done.

A command you haven't run is never typed into the app, whether its text is Chinese or English: ⌘⏎ runs it, as ⏎ does
(`@note` saves). A click in the same app (another field, or elsewhere in the same one), a password field
taking over, or any other ⌘ shortcut (⌘A, ⌘S …) drops it, nothing typed in, and the shortcut goes on to the app; a
click in another app, or the focus lost without a click, keeps it for the field, as above. ⌘V
pastes into it in every app, terminals and Notes too. ⌘← ⌘→ move to the start or end of its text, pinyin you're typing
picked first, as with Space. ⇧⏎ still inserts it as typed, and `@note` keeps what you wrote (see
[Notes and reminders](#notes-and-reminders)). A command that has run (its results up, or still coming in) leaves
nothing either when you leave the field: it stops and the panel goes. A finished AI result is kept in memory for 10
minutes, though: type the magic key in the same field and the second row, such as **Last @improve · 3 versions**, opens
it again without asking the AI again. A password field, a locked or sleeping Mac, or "Forget All" clears it. To swap a
version you already inserted, select it first (not in WeChat).

The code for `@js` is typed in English letters, and full-width punctuation (from Chinese mode) becomes ASCII; write it on one line, with `;` between statements.
It runs in a separate process, stopped after 10 seconds or with Esc at any time; on an error, the error's first line is shown, e.g. `ReferenceError: Can't find variable: x`.
Output with several lines is inserted as printed; in a terminal it goes in as one line (a terminal runs every line it is given).
A terminal inside an editor (VS Code, Cursor, JetBrains) can't be told apart from the editor itself, so there any command's output with several lines goes in as it is.
It also works inside another command's sentence: `@reply the answer is @js 2n ** 100n`; put code with spaces in quotes: `@question explain @js "[1, 2, 3].map(x => x * x)"`.
Not the other way round: the code of `@js` always runs exactly as you typed it, and commands in it don't run first.

For Python, add `@py` in Settings → Commands → Add Command… → Start from an Example (it was built in before 0.7.5): your own command, which runs a line of Python with your Mac's `python3` the same way (`@py 2**100`, `@py import math; math.sqrt(2)`), inside other commands' sentences too, and isn't offered without `python3` (Xcode's command line tools have it). On an error it shows the last line Python printed, e.g. `ZeroDivisionError: division by zero`. Until you add it, `@py` is just text.

![Typing @ opens the command list; @question plus a question, then ⏎ for the answer](en/commands.png)

![@open finds apps as you type; starting with /, it's a path: the folder is listed, Tab completes](en/open.png)

When `@` isn't followed by a command, as in `@john`, the list offers what can be done with the text; Esc or → puts it in
as typed. If you often @-mention people in chat apps, change the magic key to another key, such as `~`, in Settings →
Typing → Magic key.
Typed anywhere but at the start of a line, as in `bob@example.com`, `ssh user@host`, `hi @` or `谢谢@张三`, `@` is just
text: no list opens, in every app, terminals included. With a key combination as the magic key instead (Settings → Typing → Magic key:
one of ⌘ ⌥ ⌃ ⇧ plus one key, such as ⌥␣), pressing it anywhere opens the list, even right after a word or
a space; Esc then leaves what you typed, without the `@`. It is the same in every app and input mode; in a password field
the key goes to the app. A key combination that macOS takes first (⌘␣ is Spotlight's) is named with its
reason, and **Use anyway** turns that macOS shortcut off, after you confirm, before saving it. **Use anyway** is offered for one an app such as Raycast may use too: in text fields it opens AllInOneIME, elsewhere the other app while it is running (this needs Accessibility). Right after `@`, a space or a mark (`.`, `:`, `/`) closes the list and
leaves the `@` as it is; in a terminal ← → on a lone `@` only close the list.

## Keys

| Key | What it does |
|---|---|
| Type pinyin, Space / digits | In Chinese mode: pick words, as in any pinyin input method. After `@` too: ← → move the caret in the pinyin and choose, ↓ opens more candidates (with the candidates in a column, ↑↓ choose) |
| The magic key (`@` by default), at the start of a line, or the key combination set instead of it, anywhere | Opens the list: with nothing typed, the commands, the most used lately (in this app first) on top, 7 at a time, scrolled with ↑↓, the wheel or the trackpad. Then type anything: a command's name (`@tr`) or what you want (`@saf`, `@3*7+2`, a sentence); the rows say what ⏎ does with it ([One @](#one--say-what-you-want-new)). ⏎ does the highlighted row (the first), Tab picks a command, ↑↓ choose, Esc or → leave what you typed as it is. Each row shown has its number: ⌥ and it does that row (⌥1 the first shown, as a click on it); the key hints at the bottom say "⌥+number pick" once. While only one row shows, ⌥1 does it and any other of its numbers lists the rest first. Digits alone are text there; while pinyin is typed they pick its words |
| ⏎, ⌘⏎ | Runs the command (⌘⏎ too, which chat apps use to send: the command is never sent as typed; on `@note` it saves the note). While pinyin isn't picked yet, ⏎ puts the letters into the sentence as typed, as in normal typing, and runs nothing (that's how to write an English word without switching); ⏎ again runs it, and ⌘⏎ picks the words and runs at once. Where the first letters name a command (`@tr`), an app or an emoji, ⏎ does that |
| Space, ⏎ / digits | Once the results are up: insert the highlighted / numbered one; 0 is the original. ⏎ inserts even with a refine half typed (it's dropped); while it has pinyin not picked yet, ⏎ puts the letters in first. In a conversation (`@question`, `@improve`, `@translate` and the other AI commands) ⏎ sends what you typed on its line instead (with nothing typed, Space does nothing, and ⏎ does nothing in `@question`'s and inserts as ⇧⏎ does in an AI command's), ⇧⏎ inserts the latest version or answer, and a digit the version or answer it numbers (`0` the original in an AI command's first round) |
| ⇧⏎ | With a refine typed after the rewrite of a selection: sends it (while it has pinyin not picked yet, ⌘⏎ does too). In a conversation (`@question`, an AI command): inserts the row highlighted, or with none (the next question's line selected) the latest version 1 or answer, dropping a question half typed. While a command is typed, or on other AI results with nothing typed: inserts what you typed as is, `@command` included. On other results (`@open`, a reminder …) it inserts the highlighted row, as ⏎ does |
| ⌘C | Copies the highlighted result (for `@open`, the path); the candidate panel stays open. In a conversation: what is selected, on the next question's line or dragged over in a message (see [Conversations](question.md#conversations-with-question-new)), else the row ⇧⏎ would insert |
| ⌃V | Shows [clipboard history](input.md#clipboard-history-new), the text and images you copied lately, newest first: ⏎ or Tab puts in the one chosen, a tap of ⌥ switches between the originals and the text without formatting or tracking, ↓ ↑ choose, ⇧↓ ⇧↑ choose several (⏎ puts them in one per line, oldest first), ← → turn the page with more than 5 rows, Esc hides it (→ too, on one page); typing filters them (a Chinese text by its pinyin too), and → then puts in what you typed, as typed, and gives the keys back to the app. ⌃V ⏎ is the ⌃V you had, and ⌃V twice pastes as the app does (⌘V; ⌃V in a terminal or a code editor: vim, the shell). In a command (e.g. after `@improve `) the one you choose is appended after what you've typed instead of being pasted into the app: multiple lines become one, up to 2000 characters at a time (`@note` keeps the line breaks and takes up to 20000). Works in any app, terminals too. With clipboard history off, ⌃V in a command appends the clipboard text at once, and without a command it goes to the app as usual |
| ← → | In a command's list once the command is picked (a script extension's or a plugin's rows, `@open`'s results, `@tasks`, `@imessage`'s recipients) and in clipboard history, with more rows than the 5 shown: the previous / next page, its first row chosen (← stays on the first page, → on the last); the footer says `← → page` and which rows show (`6–10 / 12`), and ↑↓ still move a row at a time. On one page they're as before: they move the cursor in the text after the command, and → at its end hides the list, as Esc. The command list, suggestion rows, pinyin candidates and AI results keep their own ← →. The wheel or the trackpad over the panel turns these pages too (down: the next), as it does pinyin's candidates; in the command list, one @, clipboard history and suggestions it moves a row. Page Up and Page Down move the command list by the rows it shows |
| ⌘V | The app's Paste. Right after the magic key alone (the request still empty), ⌃V and ⌘V already belong to the input method: ⌃V opens clipboard history into the request, ⌘V pastes into it. In a command not run yet it appends the clipboard text at once, no history, in every app: also where the app handles ⌘V itself (terminals such as Ghostty, iTerm2 and Terminal, and Notes), whose own paste then doesn't happen (with Accessibility allowed; without it they paste as well). In a conversation it pastes on the next question's line, at the caret, in every app |
| Esc, ⌫ | Back to the sentence to keep editing; typing punctuation or digits after the results continues it. After a refine: back to the results before it |
| Letters, once AI results are up | A follow-up, which ⏎ sends: after `@question` the next question (see [Conversations](question.md#conversations-with-question-new)); after `@improve`, `@translate` or another AI command an instruction such as `shorter` (see [AI commands in one conversation](#ai-commands-in-one-conversation-new)); after the rewrite of a selection an instruction, which ⇧⏎ sends |
| ⌘⏎, ⌥1–⌥9 | In an `@question` or AI command conversation: shows where to continue it (the coding agents installed, the one `@agent` hands to first; Claude, ChatGPT, Gemini; or copy it); ⌥1, ⌥2 … pick one. While a follow-up has pinyin not picked yet, ⌘⏎ picks its words and asks instead |
| Click a row | In the candidate panel: picks it, as its digit would (a word, a command in the list, a result, an `@open` file, a recipient, an extension's row); the row under the pointer is highlighted. The text field keeps the focus |
| Right-click a candidate, ⌃⌦ | While you type pinyin: removes the candidate right-clicked (or Control-clicked), or the highlighted one with ⌃⌦ (⌃Fn⌫ on a laptop keyboard), for good: any candidate, the dictionary's words and emoji too, and the English words among the candidates (by their letters); it no longer comes up as a candidate, whatever you type (a longer phrase or a sentence with it in it still does), and what pinyin learned of it from your choices is forgotten (an emoji removed leaves the word it comes with as it was). An English word stays on your list of English words. Nothing is put in. Settings → Typing → Chinese → Dictionaries → Removed candidates brings one back (✕), and so does adding an English word again in English Words; they sync through iCloud with the learned words |
| Tap Shift | With more than one input language: the next one, in their order (English → Chinese → French → …, then back to the first) |
| Caps Lock | Caps Lock as usual, unless Settings → Typing → Switch input language is set to Caps Lock (`switchKey`; Tap Shift is the default): then each press switches as a tap of Shift does, with what you're typing too, and the light goes off again at once. Caps Lock then no longer locks capitals (type them with Shift), and a tap of Shift switches nothing. In password fields Caps Lock is left to macOS. AllInOneIME stays under English in Input Sources |

## One @: say what you want (new)

Type the magic key (`@` by default) and whatever you want; the list shows what can be done with it, the likeliest first, each row saying what ⏎
does, with its command's name dimmed on the right (so the command names are there to learn as you go, but you don't
have to). The first row is highlighted; ⏎ does it, ↑↓ pick another, a click does that one, Esc leaves the text as typed.
Write it without a space after the magic key: a space right after it types both as ordinary text.
Nothing you type goes to the AI and no command runs until you pick a row (⏎, Tab, your action key or a click): the rows are worked out on this Mac on the key you type (Spotlight's file names, the selected text if there is one). An AI row may open the connection to your provider before that, with no text and no key in it.
A row that opens an app, a folder or a file shows its own icon, as Finder shows it (in `@open`'s list too).

| You type | First row |
|---|---|
| `@` alone | Your commands, the most used first: ⏎ picks the highlighted one, as after its name (one that needs nothing typed, such as a snippet, runs) |
| `@tr`, `@no` | The commands those letters start: `@translate`, `@note` (⏎ picks it, as before; the ones you use in this app first) |
| `@3*7+2` | `= 23`: ⏎ puts 23 in place of what you typed. Numbers and `+ - * / × ÷ ( ) % ^ .` only (`200*15%` is 30); a whole date or phone number (`2026-11-06`, `11/5`) is no sum |
| `@party`, `@箭头`, `@rocket` | The emoji or symbol of that name: ⏎ puts 🎉, → or 🚀 in (the arrows: → ← ↑ ↓). Names and keywords in English and Chinese (Unicode's); an English name also matches when one of its words starts with a keyword you typed (party: party popper, partying face). When a name matches, keyword-only ones are left out; otherwise they stand after Ask AI. At most four. Used ones come first |
| `@12345.6` | The amount in Chinese capitals (壹万贰仟叁佰肆拾伍元陆角) and with commas (12,345.60): a whole number of 3 to 7 digits, or with decimals, commas, `¥` or `元` |
| `@today`, `@明天`, `@2026-12-22` | That day in four forms: 2026-12-22, December 22, 2026, Tuesday, December 22, 2026, Dec 22, 2026 (Chinese for Chinese words). Typed as pinyin (`@mingtian`), pick the word first: until then ⏎ puts the letters in |
| `@github.com/apple/swift` | Open it in the browser |
| `@saf`, `@wx`, `@xtsz` | Open Safari, WeChat (微信, by its initials), System Settings (系统设置): an app, a standard folder or what `@open` opened before, by the start of a word of its name or the pinyin or initials of its Chinese name; the files Spotlight finds by name join below, never in the first row |
| `@明天下午3点开会` | Reminder: tomorrow 3:00 PM 开会, the time as your Mac shows times (⏎ adds it) |
| `@红烧肉怎么做`, `@how do I undo a commit`, `@thank you for the gift`, anything else | Ask AI (what `@question` asks: a [conversation](question.md#conversations-with-question-new) you can go on with, which offers versions to insert when you're writing a message), then Translate (into Chinese, when Chinese is your first input language; Japanese, anything with kana, is always another language) and Improve |

After those come Translate and Improve (the one you use more in this app first), and once you've used them, up to
three of your own AI instructions and plugins that take text; Ask AI is always there (last after a sum, an address, an
app or a reminder; right after it for a question), so nothing is a dead end (where the window in front may go with it,
"Ask AI · with what's in front" right after it, or both first where your request points at the window: see below).

While you type a sentence after `@`, the list folds to one line, which says what ⏎ does now. Stop for half a second, or
press ↓, and everything you can do with it is listed; typing on folds it again. In Chinese mode the panel is the one of
normal typing while pinyin is typed: the candidates right under the text, no commands, and the footer says what ⏎ does.
Where the first letters after `@` name a command (`@tr`), an app or an emoji, the footer says so, ⏎ does it, and ↓ lists
what matches.

With text selected, `@` alone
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
your words only choose which comes first. A request that points at what is in front (`@总结这个`, `@总结下这个`,
`@这个怎么回`, `@what does this page say`, `@summarize the message above`; the words below decide, and in a language
with spaces a word at the end counts once you pause) puts "with what's in front" first and highlighted, "Ask AI" right
after it; any other keeps the list's order (free text has "Ask AI" first, then Translate and Improve; your commands, a
sum, an address, an app or a reminder keep their first row, "Ask AI" after them), the second row right after "Ask AI".
What the read finds never moves a row, and a key acts on the rows as the panel shows them. One key sends either row:
⏎, Tab, your action key, ⌥ and its number, or a click; picked while "Reading…" shows, it waits for the read and sends
then (edit the text, move with ↑↓, end the draft or switch to another app while it waits, and nothing is sent). Where
nothing can be read (WeChat 4 shows Accessibility nothing, a read that takes too long) the row
stays where it is, dimmed, saying "Can't read this app": it sends nothing, the window isn't read again in that draft,
and where your request points at the window, or you press a key on that row, the panel says "Can't read this app: take a
screenshot and press ⌃V to paste it" (for a window that was read and holds no text, the row and the panel say "Nothing
in this window" instead); "Ask AI" still sends what you typed. There is no second row, and nothing is read:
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
type saying how to reply ([Replying](reply.md#replying-with-reply-new)); the others take it when the request points at it. The panel names it before anything is sent ("Reading…" while it's read, as you type on).
Only a short request whose words stand for the window counts: "this" as the whole request or right after what you ask done to it (`summarize this`, `总结一下这个`, `check
this`, `explain this to me`), before page, message, email, file or text, or in "what does this mean" or "what is this";
上面, 这个怎么回, 把这个…, これを要約して, 이거 요약해줘 (`@I love this` and `@我很喜欢这个` are text); "that" (and eso, isso,
cela, das, それ, 그거) only before such a word or in "what does that mean", never as the last word. Words that also say
where a thing is (above, 上面, 以上, 上の, 위에, oben, arriba, acima) count only where they stand for what's above: alone or
at the start (`上面说的对吗`), next to page, message and the like (`the message above`, `上の内容`), or after summarize,
translate, explain or reply to (`总结上面`); `书在桌子上面`, `above 30 degrees`, `三个月以上`, `100MB以上的文件` and `files
above 2GB` are text. `@please improve this sentence`, `@improve I know that`, `@这个方案我觉得可以`, and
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
password manager; Settings → Privacy → "@ reads the window in front and the Chrome page" turns it all
off (the second row too). See [Privacy](privacy.md).

`@question`, `@improve`, `@translate` and `@reply` send to the AI you chose in Settings → AI only when you press the action key (a screenshot is read on
this Mac and its text is sent; a question about one sends the image too, made smaller, to an AI that can see images); `@open` searches only on this
Mac; `@note` and `@reminder` go only to Notes and Reminders on this Mac (`@note` to a folder or to Notion instead, if you chose one); `@agent` uses the agent installed on your Mac (Claude Code's `claude` command by default) and its own account, and it asks
you first, as usual, before changing files or running commands. Without the agent installed, `@agent` isn't offered.
`@imessage` reads Contacts on this Mac only (names, phone numbers, emails), never goes through the AI, and Messages sends
the message; without the Messages app it isn't offered.

## On the selected text (new)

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
Slack the selection is read just after the `@`: type on meanwhile, spaces too, and ⏎ waits until it's read. There is no
switch for it: an app whose field doesn't take the result in place of the
selection (the selected text still there afterwards, the result not) is remembered on this Mac, and its selection isn't
used again; Settings → Privacy → Learned… lists it, and Forget lets it try again.
`"useSelection": false` in the config turns it off in every app.

Pinyin typed while the input was still English turns back into Chinese the same way: select the letters
(`womingtiandao`) and press the magic key. The first row says "Turn into Chinese: 我明天到"; ⏎ replaces the letters, Esc
leaves them, and typing goes on to today's rows. It is worked out on this Mac with your Chinese dictionary, never sent to
an AI, so the row is there in apps with No AI too, and Rime learns nothing from it. The row shows only when the whole
selection is full pinyin of two or more syllables, at most 100 letters, with single spaces or `'` between syllables if you
like, and isn't English words (`banana`, `women`): anything else in it, such as a digit, punctuation or a capital after
the first letter, and there is no such row. It needs Chinese among the input languages with Full pinyin.

## AI commands in one conversation (new)

`@improve`, `@translate`, your own prompt commands and prompt plugins are **AI commands**: a name and a prompt. Each runs
in the conversation panel of `@question`, with its keys. ⏎ (the action key) runs it on what you typed or selected, as
fast as before: the versions stream in as rows 1…n (at most 6, each with a short label: "Natural", "Formal", a language's
name for `@translate` into several), then `0`, the original, there from the start and if the request fails, so what
you typed is never lost. The line "Continue…" at the bottom is selected: type what to change (`shorter`, `warmer`, `发给
老板的`) and press ⏎ for the next round, with no round limit; the earlier rounds stay above as the conversation. A digit
inserts that row, ↑↓ move onto the rows, ⇧⏎ inserts the row marked (version 1 with nothing highlighted, the original
while there is none), Esc closes and leaves nothing in the field, and ⌘⏎ continues the conversation in another
AI, as for `@question`. Round 1 goes where `@improve` always went (the fast route; Apple Intelligence on this Mac when
it's picked); later rounds go where `@question` goes (with a CLI picked in Settings → AI, its session). On a selection,
the version picked in any round replaces it. Versions that only repeat the original or another version aren't shown.
Conversations of AI commands aren't kept among the recent questions.

The rewrite of a selection as typed after `@improve` or `@translate` (`@improve more formal`) keeps its own refine: type
what to change and press ⇧⏎; the new result replaces the shown one, and ⏎ inserts it.

## AI commands (new)

An AI command is a name and a prompt. Two come preset, and you add your own; all of them are in one list in Settings →
Commands → AI commands, the presets first (marked Preset), and run in [one conversation](#ai-commands-in-one-conversation-new):

- `@improve`: polish the text, keeping its language and meaning, with no translation and no facts added; three versions:
  natural and fluent, more formal, shorter.
- `@translate`: into the languages of Settings → Commands → AI commands → Translate to. The app adds them to its request, whatever its
  prompt says: with two or more, a row in each, in that order, labelled with the language; with one, three versions in it.

`@improve`'s versions show what changed against what you typed: changed words are green and bold (a word that differs only in case, apostrophes, punctuation or spaces, lets → Let's, isn't). A number, amount, date,
time, address or name that is different, missing or new is orange, bold and underlined, with a short note such as `3pm → 4pm`, and VoiceOver
says it. The marks are worked out on your Mac, with no extra request, and the inserted text is the plain version. They
are a hint, not a guarantee: read before you send. No other command has them.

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

You can prepare a list of your own terms (for example, the phrases your team uses) for `@improve`. With its default
prompt, it names a thing the text speaks of as your list does. When its prompt asks for jargon (it says "jargon" or 黑话, as the Jargon style of earlier
versions does), it uses your terms wherever they fit.

The list is a text file with one term per line, optionally followed by its meaning, separated by "=", a colon or a
Tab (you can copy two columns from a spreadsheet and paste them). Lines starting with `#` are comments:

```
PRFAQ = a new-feature proposal: the press release and FAQ, written first
COE = an incident review
two-way door = a decision you can undo at any time
```

Under "Jargon list" in Settings → Commands → AI commands (shown when `@improve`'s prompt asks for jargon, or once the list exists), click "New" to create an empty list at `~/.config/allinoneime/jargon.txt` and open it. With the default prompt, make that file yourself; the row then shows, with "Open";
if you already have a list file, click "Choose File…" to use it where it is (`jargonFile` in the config). Changes apply right away.
Only the first 150 terms are read. The list goes to the AI with each `@improve` request whose prompt is the default one or asks for jargon; an empty or missing list sends nothing.

<img src="en/panel-dark.png" width="420" alt="The candidate panel in dark mode">

## Notes and reminders

`@note` makes a new note; its first line is the title. After copying some text, ⌃V ⏎ after `@note ` (or ⌘V ⏎) saves it with its line breaks, shown as ↵ in the command.
Where it goes is Settings → Commands → Take a note (@note) → Save to:

- **Notes** (as before): a new note in the AllInOneIME folder.
- **Folder (Obsidian or any)**: a new Markdown file per note in the folder you choose, named after its first line (`/\:*?"<>|#^[]` become `-`; a name that's taken gets " 2", " 3"). The file holds `created:` front matter, then the whole text as typed. A file is never written over, and a folder that isn't there (an unmounted drive, a moved vault) isn't made: the note comes back instead. In an Obsidian vault (a `.obsidian` folder in it or above it) the notice says "Saved to Obsidian", and the menu bar panel opens the note in Obsidian.
- **Notion**: Create Integration… (New integration → Internal → copy the token), paste the token (kept in the keychain), then in Notion open the page or database → ··· → Connections → add your integration, and paste its link; Test shows "✓ “Inbox” (database)". A page gets a new child page, a database a new row (the first line as its title); the rest of the note is its body, in one request. Offline or refused, nothing is kept to send later: the note comes back. During secure input `@note` doesn't send to Notion.

The notice says where the note went ("Saved to Notion", "Saved to “Inbox”").
If you leave the text field (click elsewhere, switch apps) or press ⇧⏎ (insert as typed) before a note with line breaks is saved, it isn't typed into the app (in a terminal, each line would run as a command): it goes on the clipboard instead ("The note wasn't saved; its text is on the clipboard"). A note of one line is inserted as typed (any other command not run yet is dropped instead).

`@reminder` reads times like `tomorrow at 3pm`, `in 2 hours`, `in 3 days at 3pm`, `on the 15th`, `this weekend`, `in 1 month`, `next month` (its 1st), `end of the year` (Chinese times too), and Korean and Japanese ones: `내일 오후 3시 회의`, `다음 주 월요일 10시`, `明日の午後3時に会議`, `30分後に電話`.
The day and the time can be apart (`tomorrow call Bob at 5`); weeks start on Monday.
A time without am or pm (`at 5`) is the next one, never between midnight and 6 a.m.; a time already past today is tomorrow, but a part of the day still going (`this afternoon`, `tonight`) is today, all day; a date already past this year is next year's.
Written to repeat (`standup every Monday at 9`), it is added once, for the next time: the words stay in the title and the row says "once only".
The row to confirm shows the time it read, e.g. "tomorrow 3:00 PM" (following the Mac's 12/24-hour setting); if it's wrong, Esc goes back to the text. With no time or date in it, it has none ("no date").

`@stock` and the like inside these two aren't run: the text is saved as written (typing `@` there doesn't open the command list). The first time, macOS asks whether AllInOneIME may control Notes (`@note`) or access Reminders (`@reminder`): allow it.
If you didn't, allow AllInOneIME in System Settings → Privacy & Security → Automation (Notes) or → Reminders.
When a save fails (no permission, say), the notice says why and the text comes back into the command, to fix and send again; when you have to fix something first (a permission, an account), it's also put on the clipboard (going to System Settings takes the focus from the text field). If you've moved to another text field or are typing something else, it goes on the clipboard instead ("Not saved; the text is on the clipboard.").

## Action key

⏎ by default; change it in Settings → General → Advanced → Action key (`actionKey` in the config; hidden while it is ⏎: search Settings for "action key"): click it, then press the key, as
for a keyboard shortcut in System Settings: Tap ⌥ (either side: press and let go right away), ⌥Space, Space (press
Space once more after the words are picked; twice in English mode), or a shortcut such as ⌃⏎, ⌘⏎ or F5 (a key that
types needs ⌃, ⌥ or ⌘).
Whatever the action key, commands also run on ⏎. If ⌥Space is already a shortcut for Alfred, Raycast or the like,
they get it first.

## Typing results out

Turn on "Type results out" under Settings → General → Advanced (`typeOut` in the config; hidden while it is off: search Settings for it) and a command's result is typed into the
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
cursor moves while a typo shows (a click), the typo is taken out where it was. A click stops the typing: a moment later
(or as soon as you type) the rest goes in where it was, without typos, if the field is still the same one; in another field, a password field
above all, or where the app doesn't tell, it isn't typed. The same goes for a click before the first character, and for
a chat's Send button: let the typing end, or press any key, before you click Send.

Typos are never made in terminals, nor in apps that don't tell the input method where the cursor is. Each time, the
first typo is a plain one (a wrong letter, corrected in one go), until the field has shown it takes a typo back; while a
typo shows, the input method checks before every key that the field holds what it typed. A field that ignores where
to replace text can't take a typo back: there that first typo stays, so the text ends up one character off (also
after Esc or another key), and the app gets no typos again. Settings → Privacy → Learned… lists those apps; Forget
lets one try again. They're kept on this Mac only, with the rest of what it learns (see Privacy).
