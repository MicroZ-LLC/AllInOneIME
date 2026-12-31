# Changelog

English | [中文](CHANGELOG.zh-CN.md)

## 0.8.1 (2026-12-30)

**New:** More answers as you type: money in your own currency, your email, the link you just copied. Lock the keyboard for cleaning from the magic key, turn Translate as You Type on or off, and see at a glance which commands you can remove. You can also sign out of AllInOneIME Cloud when it can't be reached.

### Added

- More answers as you type, with Autocomplete on: `300 EUR` gives your region's currency, `my email is` the email you
  signed in with, `link:` the link you copied last. `15% of 230`, `480 split 3 ways`, `9am to 5pm` and
  `days until Christmas` work too.
- **A switch for Translate as You Type.** Settings → Typing → Input languages → "Translate as You Type (hold Shift 2
  seconds)", on by default (`translateAsYouType` in `config.json`). Turn it off, and holding Shift does nothing. The ⓘ
  beside it plays a short demo of how it works. It also takes a hold of 2 seconds now, not 1, so it comes on by
  accident less often.
- Lock the keyboard from the magic key too: press it, type `lock keyboard` or `clean keyboard` and press ⏎. `lock` is
  enough; `clean` or `keyboard` alone doesn't lock.

### Changed

- Settings → Commands puts the commands you can remove (plugins, your own, `@translate`, `@improve`) apart from the
  built-in ones you can't. Point at one and a small red trash can shows at its corner; it asks before anything is
  removed, now for `@translate` and `@improve` too. A plugin that didn't load can be removed there as well.
- The switches in Settings' smaller windows, such as **Add Command…**, and the rings around the chosen icon and color there, are violet like the rest of Settings, not the system's blue.

### Fixed

- After an update, the installer no longer says to sign in "the first time": only a new installation does.
- Files left over from an update (about 90 MB each) are deleted within about an hour, not only when AllInOneIME next starts.
- `Esc` closes the menu bar panel right after you open it. Before, you had to click in the panel first.
- **Add App…** in Settings → Privacy lists only apps, no longer the internal names of background helpers.
- Settings → Commands fetches the plugin library's list when you open it, so **Available** shows every plugin, also one you just
  removed. Before, you had to click **Browse Library…** first. Nothing you typed is sent.
- After you install or remove a plugin in Settings → Commands, its tile shows the new state at once, with the red trash can.
- Report Issue's "Recent problems" no longer lists places in the app's code from a crash whose version of the app isn't known.
- You can sign out of AllInOneIME Cloud also when the service can't be reached: Settings shows **Sign Out** for as long as this Mac is signed in. Before, it was missing then.
- In a sandboxed app you had used before AllInOneIME was installed, such as WeChat, switching to AllInOneIME could do
  nothing, and an app could even crash. Installing or updating now clears the outdated list of input sources such an app
  keeps. Reopen an app that was open meanwhile.

## 0.8.0 (2026-12-28)

**New:** Ask Claude Code for something in Slack and the answer comes back into the message box. Chinese typed after the magic key works as it does everywhere else, letters such as xswl are remembered, and you can lock the keyboard to clean it. Settings is simpler and the panels have a new look.

### Added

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
- Typed pinyin while the input was still English? Select the letters (`womingtiandao`) and press the magic key: the first row turns
  them into Chinese (我明天到), and `⏎` replaces them. It works on this Mac with your own dictionary, without AI. English words get no
  such row. It needs Full pinyin.
- Tapped `Shift` in an app that starts in Chinese by itself, and got English? A line by the caret says that `Shift` isn't needed there.
  It goes away after a few seconds or as you type, and each app says it at most three times. The switch itself works as before.
- Changing the magic key in Settings plays one of three animations, picked at random: the symbol scatters into stardust
  and gathers into the new one, waves of coloured light run through the row, or a lavender beam shoots from the key. A key
  combination's keys light one by one. Click the big key to see another (**Change** is now the way to pick another key).
  With macOS's Reduce Motion on, a ring of light glows instead.
- "Get beta updates" in Settings → General → Software Update (off by default, `betaUpdates`): this Mac gets new versions before everyone else. Turned off, it stays on the version it has until a newer stable one is out.
- Lock the keyboard to clean it: click the keyboard at the top of the menu bar panel, or **Lock Keyboard to Clean It** in
  the input menu, and no key does anything. A lock stays in the middle of the screen; press and hold it with the mouse for
  3 seconds to unlock. The keyboard also comes back by itself after 5 minutes, and when the Mac sleeps or the screen locks.

### Changed

- `@improve` shows what it changed in color: changed words are green and bold, where they had a thin gray underline. A number,
  date, time, address or name that is different, missing or new stays orange and underlined, with its short note.
- The sidebar in Settings is frosted glass, with the desktop's colors showing through, plain single-color icons and a white highlight that slides to the page you pick. With Reduce transparency or Increase contrast on, it stays a solid color.
- In Settings, from a page inside another, such as Agent or Notes in Commands, a click on that page in the sidebar goes back to it.
  It did nothing before.
- The command panel and the pinyin line have a new look: a larger line to type in, with a white caret that casts a soft
  lavender light and fine dust to its right, short while you pick words, longest while the AI answers. The panel's glass is
  darker, and the chosen item is a pale block with dark text in every list. With Reduce Motion the light stands still; with
  Increase Contrast or Reduce Transparency there is no light, only the caret.
- `@reportissue` and Report an Issue… send the report to us directly: no GitHub account needed, and it isn't public. You see what is
  sent first, and ⏎ sends it, with no screenshot. If it can't be sent, it stays there to send again or copy. Posting it on GitHub is
  still there, one row down. In Settings you can now write what went wrong.
- Autocomplete's suggestion comes out of the same light after the caret, in a soft lavender gray that fades toward its end.
  The light stays beside it until you take the suggestion or type on.
- The menu bar panel has the look of the command panel: one block for each thing, the
  tasks first. Tasks whose result goes back to a message box are in a light purple block of their own, a
  glowing caret before the ones that run. The row you point at becomes a solid rounded block, and "N more…" unfolds a long
  group in place.
- The settings gear of the command panel has a ring of colored light that flows for a moment when the panel opens; point at
  it and **Settings** slides out. The menu bar panel has the same gear, at the bottom right.
- The icons of commands and plugins match the new look: thin lines in each one's own color,
  on the same small glass tile for all, in the command list, Settings and This Week. On the chosen row the icon is dark on light,
  like its text. In Settings' light look the tile is a neutral grey.
- `⌃V` in a command shows the clipboard history beside the panel, on its right, and what you typed stays in view. `⏎` puts the chosen item into the
  command, `Esc` closes the list alone, and typing on closes it too. A long text or an image shows larger under the list, or at its side. Without room on the right the
  list is on the left, or else under the panel. Where a screen has no room for both, the list shows alone.
- Settings looks different: five pages (Typing, AI, Commands, Privacy and General) of a few large blocks each, instead of six pages and
  More Settings. What you change most is in front; the rest is one click further, on the page it belongs to. Text Replacements, Insert
  and In these apps show once you search for them or have changed them.
- A small ⓘ beside a feature's name says what it is for. The magic key, Autocomplete, Voice typing, Clipboard history and Hide sensitive
  information also play a short demo there.
- Commands is one list: what you have, then what you can install. Scripts, sources and suggestions have a page of their own, and so has the AI's
  model and connection.
- The action key, Type results out, the config file and the Rime folder are in General → Advanced; `@translate`'s languages are in Commands → AI
  commands.
- The search in Settings finds voice typing ("microphone", "dictation") and MCP servers; it found nothing for them before.
- Typing says when macOS also acts on the fn key that voice typing uses, and shows a short example of how French, Korean and Hindi are typed.
- Language packs install and update where GitHub can't be reached, as in mainland China: they come from our own website,
  checked against the same signed size and SHA-256. An app update that GitHub doesn't give is looked for there too; not
  every version is there yet.
- Typing pinyin after the magic key works as it does everywhere else: the candidates are right under what you type,
  ← → move the caret in the pinyin and ↓ opens more candidates (in a column, ↑↓ choose).
- `⏎` while pinyin isn't picked yet puts the letters in as typed, so an English word goes into a Chinese sentence
  without switching; `⏎` again runs the command. A follow-up under an answer works the same way. Letters right after
  the magic key that name a command (`@tr`), an app or an emoji still do that with `⏎`.
- With no pinyin left to pick, the commands are listed once you stop typing for half a second, or press ↓. Until then
  one line says what `⏎` does.
- In full pinyin, letters such as `xswl` or `wsm`, put in as typed with Return, are now remembered the first time and come
  up among the candidates; from the second time in a row they come first. Pick the Chinese once and it is first again. Whole
  pinyin (`women`, `nihao`) stays Chinese first, and a right-click or `⌃⌦` removes them for good. They are kept on this
  Mac only, never in iCloud, and not in password fields, terminals, password managers or apps with No AI.
- AllInOneIME takes about a third less space on disk, and its download is smaller. Nothing in how it works changes.

### Fixed

- `@agent` starts Claude Code in the background again. Newer versions of Claude Code refuse to start in your home folder, so it
  now runs in a folder of its own. The first time, Claude Code may ask in Terminal whether you trust that folder.
- When a background `@agent` task fails or is stopped, the notification now says that Claude didn't finish, not that it is done.
- With text selected and Accessibility not allowed, `@translate`, `@improve` and the other AI commands say that they can't read
  the selected text and where to allow it. They opened an empty box and gave no reason.
- `@improve` tells the AI more clearly how many versions to give (three by default), so that fewer answers come back short.
- Your jargon list works with `@improve`'s default prompt too: it goes to the AI with each request. A prompt of
  your own still gets it only when it says "jargon". The Settings search finds the list once it exists.
- Autocomplete's gray text goes away after a shortcut that only the app sees, such as `⌘Z` right after `Tab` when
  Accessibility isn't allowed.
- When the connection breaks in the middle of an answer, the message says that the connection was lost, no longer "No
  network connection".
- A plugin whose folder you delete while Settings is open leaves the list when you come back to the window.
- **Forget** in the input menu's This App switches the app back right away, or once you've finished what you're
  typing.
- If AllInOneIME crashes at start several times in a row, it no longer keeps crashing at every start because of
  Chinese input: after two crashes it builds the Chinese dictionaries again (your learned words stay), and after a third
  it leaves Chinese off, so the other languages still type, and says so in Settings → Typing, where Retry
  builds the dictionaries again and turns Chinese back on.
- Damaged or hand-edited data can no longer crash AllInOneIME: a usage file (`usage.json`) with huge counts, which
  crashed it at every start; a command with a huge `timeoutSeconds`, when its editor opened; a clipboard item with a
  date far in the past; huge token counts from an AI service in Autocomplete; and a Hindi language pack with parts missing,
  which is now not used.
- In Chrome, Slack and other apps built on Chromium, the text that takes the place of what you selected (`@improve`,
  `@translate`, turning mistyped pinyin into Chinese) is no longer left selected: the caret comes after it, so the next
  letter you type doesn't overwrite it.
- In VS Code and editors like it, pressing the magic key with text selected no longer deletes that text.
- A second click on the menu bar icon closes its panel instead of opening it again, and Esc closes it after a click
  in its search field.
- `@tasks` and `⏎` lists your background tasks at once. You had to type a space before `⏎`.
- A background task that failed or was stopped shows a red cross and "Didn't finish" in `@tasks` and in the menu bar
  panel. It was shown as done.
- `@reportissue` with nothing written no longer makes up a problem: the report has no title, and its steps are
  the kinds of your last actions. **Report an Issue…** in Settings no longer asks the AI, so you can send at once.
- A background task that answers with an emoji alone is shown as done and comes back to its message box. It was shown as
  running for good.
- `@improve` shows a version that only fixes punctuation or capital letters, not just one that adds a full stop. Such a
  version was left out.
- `Page Up` and `Page Down` move through the list of commands. They closed it.
- In VS Code and other Electron apps that have only just started, the magic key knows the text you selected, without
  switching to another app and back first.
- In VS Code and editors like it, one `⌘Z` takes back a result put in place of the selection (`@improve`,
  `@translate`), instead of one word at a time.
- In Slack, a row of clipboard history or a result with several lines leaves the caret at its end.
- In VS Code and editors like it, one line put in by a result, a snippet or clipboard history goes in as it is, without
  a doubled bracket, and one `⌘Z` takes it out.
- After AllInOneIME restarts to install an update, the first key you press reaches it once it's running again: `~agent`
  opens the command instead of going into the field as plain text. This needs the Accessibility permission. A key pressed
  while it is still starting, or the first one after a crash, can still go into the field.
- With Korean input, what you write after `@` and in a follow-up question is Hangul, not the keys' letters
  (`@연차 신청`). A command's name is typed in letters as before; tap Shift for other English.
- `@reminder` reads Korean and Japanese times: `내일 오후 3시 회의`, `明後日15時 歯医者`. They lost the hour or were read
  wrong (`午前9時` as 21:00), and pieces of the time stayed in the title.
- A Japanese text of kanji alone (`会議資料確認`) is taken as Japanese when your Mac or the interface is in Japanese and
  Chinese isn't one of your input languages. The AI was told that it is Chinese.
- Settings says that Japanese can't be typed yet, and how to use `@improve` and `@translate` on Japanese text.
- A letter typed while the candidate box or a suggestion shows is no longer lost when the Mac is so busy that AllInOneIME takes over half a second to answer.
- The result of a background `@agent` task comes within seconds, also while an older task waits for your answer. It could come up to
  five minutes late then.
- Letters typed right after a tap of Shift (or Caps Lock, where that switches) go in the language you switched to, in an app that is slow to hand keys over too.
- Where an app hands your keys to another of its text inputs than the one it opened last, a word typed after a tap of Shift is composed whole.
- The line that says an app starts in another input from now on goes away as you type on.
- In VS Code and editors like it, putting in a row of the command list or an AI's answer no longer deletes selected text
  that the editor hasn't told the input method about, such as right after it starts: it goes in after that text (with
  the Accessibility permission).
- A word you pick, delete and pick again is now remembered and moves up among the candidates, in full pinyin or by its
  initials (`xswl` for 笑死我了); a very common word with the same pinyin can still come before it. Deleting a word right
  after picking it undid its learning every time, so trying it over and over never moved it. Picked once and deleted at
  once, a word is still taken as a mistake and not learned.
- Clicking in another box while the pinyin after the magic key isn't picked yet no longer puts the magic key there.

## 0.7.9 (2026-12-24)

**New:** The magic key can now be a key combination, and its panels are easier to read and use. Updates install themselves while you aren't typing. Many fixes target Microsoft Teams, Lark and iCloud sync.

### Added

- The magic key can also be a key combination: in Settings → Common → Magic key, **Change**, then press
  one modifier (⌘ ⌥ ⌃ ⇧) and one key, or click **Recommended** (⌥␣). Pressed anywhere, even right after a word, it
  opens the commands, and every key is the input method's until the panel closes. Combinations macOS or another app
  takes first (⌘␣ for Spotlight or Raycast, ⌃␣ for input sources …) are named; **Use anyway** turns a macOS shortcut off after you confirm, as System Settings would, and back on when you choose another one, a character, or uninstall. It is offered for an app's combination too: in text fields it opens AllInOneIME, elsewhere the other app while it is running (this needs Accessibility).
  `magicChord` in `config.json`. ⌥ with a letter, digit or symbol is refused, as ⌘ with one is, because it types
  characters (⌥E is an accent); ⌥␣ and ⌥ with an F-key work. ⌃ with a letter is refused too: it edits text in text fields or is a control key in terminals. Space is drawn as ␣, a wide key.
- There is only one magic key: a key combination replaces the character, and a character replaces the key
  combination. With a key combination set, the character is typed as any other, the panel opens with an empty line, and
  commands show by their name alone (`improve`, not `@improve`).
- In clipboard history (`⌃V`), tap `⌥` to see the text without its Markdown formatting, or a link without its tracking
  parameters; `⏎` or a click puts in what shows, and another tap brings the original back.
- `@` finds an emoji or symbol by its name (`@party` 🎉, `@箭头` → ← ↑ ↓), writes an amount in Chinese capitals and with
  separators (`@12345.6`), and gives a date in several forms (`@today`, `@今天`, `@2026-12-22`). Sums, apps, reminders
  and commands come before them.
- A new install on a Chinese Mac types Chinese: it takes the way of typing and the characters from the Chinese input
  method that is on, or else from the system's language, downloads the language pack, and the start shows it in one
  line with `Change`. Where it can't tell, you pick. Settings you already have don't change.
- Spaces between Chinese and English, learned from you: type them yourself three times in a row and AllInOneIME adds
  them as you pick words, saying so once. Delete two in a row and it stops; forget it in Learned.
- The last AI result can be opened again for 10 minutes: type the magic key in the field you asked in, and the second
  row (such as `Last @improve · 3 versions`) shows it, without asking the AI again. Text you already typed or inserted
  is never replaced automatically. Where the input method cannot tell one chat from another (chat apps such as WeChat, and web
  browsers) the row is not shown, and in Slack it shows only in the chat you asked in.
- `@improve` shows what each version changed: changed words are underlined, and a number, date, time, web or email
  address or name that is different, missing or new is orange with a short note such as `3pm → 4pm`. The inserted text
  is unchanged.
- Settings' sidebar can shrink to icons only, which gives the page more room: click the sidebar button in the title bar,
  or press `⌃⌘S`; again shows the names. Point at an icon for its page's name; the magnifying glass opens the search.
  This Mac remembers the choice.
- With Autocomplete on, some answers show in gray by themselves, and `Tab` puts them in: `3+5=` gives `8`, `下周三` its
  date, `3pm PST` the time where you are, `5 miles` kilometers, and `1766448000` its date and time. A sum answers only
  after `=`, and in TextEdit and other apps with the Mac's own text field macOS answers it. They are worked out on this Mac, with no AI request, and typing on ignores them.
- With Autocomplete on, a promise with a time offers a reminder: after `I'll send you the quote tomorrow at 3pm`, press
  `Tab` to add it to Apple Reminders. Your sentence does not change, and nothing is sent to an AI.
- Autocomplete knows what you answer: in Slack, Discord and WhatsApp (by design also in Messages, Telegram, Signal and
  LINE, not tested yet), each pause also sends the last messages above the field (up to 600 characters, other people's
  included) to AllInOneIME Cloud, with sensitive information hidden first when that is turned on. Autocomplete stays off
  by default. Settings → More Settings → Privacy → "@ reads the window in front and the Chrome page" turns the messages
  off.
- Settings → Common → Autocomplete shows how it works: point at the ⓘ beside its name, or click it, for a small example.

### Changed

- Autocomplete now always uses AllInOneIME Cloud and needs the AllInOneIME sign-in, whatever AI you chose for commands.
  Apple Intelligence, Bedrock, your own keys and the other AI services are no longer used for it. If you had autocomplete
  on, it is off until you turn it on again and sign in, once on each Mac. If you chose Apple Intelligence or your own key
  so that your text stays there, leave it off: once it is on, each pause sends the text near the caret (at most 1,500
  characters before it and 200 after it) to AllInOneIME Cloud. Signed out, or before you turn it on, nothing is sent.
  Suggestions have their own daily allowance and never use up a command's requests. The AI for your commands doesn't
  change, and sums and dates in gray stay as they are.
- The keys at the bottom of the panels use one word for each action, the bare verb: `insert`, `close`, `↑↓ choose`,
  `pick`, `as typed`, `back to edit`, `previous`, `ask`, `select more`, `type the filter`, `delete` (clipboard history
  said "⏎ inserts · ↑↓ to pick · Esc hides", suggestions the same; "@" alone now says "⏎ / Tab pick · ↑↓ choose").
  The recent questions of `@question` show keys only: "Digits pick · ↑↓ choose · ⌃V paste · Esc clear", "⏎ ask · ↑↓
  choose · Esc clear". What each key does is unchanged.
- "How long ago" is said one way everywhere: "just now", "5 min ago", "2 hr ago", "1 day ago", "3 days ago". The
  recent questions said "2 hours ago" and "1 week ago", a saved answer "saved 2 hours ago", the suggestions panel "2 h
  ago" and "3 d ago", iCloud's last sync "3 h ago".
- A conversation's header shows no round in round 1 ("Claude Haiku 4.5", "Saved answer", "@weekly"); from round 2 it
  says the round as before ("Claude · Round 2"). The right side of its footer no longer names who answered (the header
  does): "new conversation · 12k tokens · 2.0s", "1.2s".
- Lines that repeated the one beside them are gone: the gray "reply" on each of `@reply`'s three replies, the gray
  "insert" beside a sum's result in the "@" list (`@6*7`), and the "⏎ → ask" line under Ask AI's rows in `@question`.
- In the candidate row, a candidate's gray reading that doesn't fit beside it is left out instead of being cut
  ("[wo shi yi ge zhong guo r…"); the candidate shows in full.
- The other interface languages follow the same rule: one word for each action (French and Spanish said ↑↓'s word with
  their word for "pick" in some footers, German had two words for "pick"). In every interface language the keys at the
  bottom show as keys, as in English: the space bar by its name in that language ("Espace", "スペース", "空白鍵"), two keys
  for one action joined by "/" ("→ / Esc fermer", where it said "→ ou Esc"), and `@reportissue`'s "⏎ opens it in the
  browser once written" with ⏎ first.
- Settings and help texts say only what is true. Notion's messages point to Settings → Commands → Notes, not
  Plugins. Troubleshoot's "Accessibility isn't allowed" names the commands with your Magic key ("~ commands", "~agent and
  ~reply"). This Week and the installer's last dialog say to type @ at the start of a line. "No extensions yet" quotes the
  button: "in a folder under “Folders and sources…”".
- Settings › AI, a CLI's card: the row is "Conversation" (it said "Session: kiro-session"); its line says "Each @question
  starts a new conversation. Start Over begins one now; the old one stays in Kiro CLI's history, as “kiro-session”."
  The help of "Choose the AI" is "Pick the AI your @ commands use".
- Settings › Common: "Translate to" has no "Commands and features" header, and the last line is "41 more settings are
  in More Settings." Removed candidates says its name once, its row "3, the newest first" or "None yet".
- One word for removing: the AI command editor's Delete is Remove, and a removed preset says "Removed"; a Remove that
  asks first ends in "…" (your commands, a command from another Mac or one that can't be read, plugins). Spanish and
  French say it with one word too (Quitar, Retirer).
- Shorter help: "@ reads the window in front and the Chrome page" (Privacy), the text after the move to a new system
  identity (About), the line under the version (About), Your name (Privacy), and Feedback ("The AI drafts an issue from
  the versions and the kinds of keys, events and settings, never your text. You submit it.").
- "@improve also translates" is no longer a switch in Settings › AI › AI Commands or in the input menu: `@translate
  @improve` together does both. `improveTranslates` in the config still works as before; while it is on, Settings shows
  "@improve also translates: On" there with Restore Default.
- Updates may also come from `MicroZ-LLC/AllInOneIME-releases` on GitHub, where releases are published from 0.8.0. The update is still checked against its signed manifest.
- The magic key's setting is one field: click **Change** and press the key you want, a symbol (`~ ! @ # $ % ^ & * +`)
  or a key combination. It is saved at once.
- In the candidate, `@` command and clipboard lists, the selected row is magnified like the Dock and the rows next to it, and the ones after them, slightly less; the whole row grows as one (icon, number, text, description, action and highlight), easing to its size as the selection moves. The text stays sharp and the panel does not change size as the selection moves. The panel is a little wider than before and the first row sits 5 pt lower. The candidate strip shown in the `@` list while you type pinyin is magnified the same way. Rows too long for one line and conversation rows are not magnified. With Reduce Motion on there is no animation.
- The text on the selected row is easier to read: the action label (`Run`, `⏎`), the description and the number keycap now reach at least 4.5:1 contrast in light and dark.
- Updates now install themselves while you aren't typing, after telling you once. To turn that off: Settings → About →
  "Install updates automatically".
- With automatic installing off, a notification reminds you of a new version when it's found, after 3 days, then weekly,
  until you update or choose Don't Show Again.
- The panel the magic key opens has a small gear at its bottom right: a click opens AllInOneIME Settings.
- `@setting`, `@settings` and `@system settings` (and the names in your interface language) now list macOS System
  Settings first, and ⏎ opens it, also from the first three letters (`@set`) and in the list the magic key opens. **AllInOneIME Settings** is the second row: ↓ ⏎ opens it.
- Candidates in a row: ↓ now opens five rows of them; ↑↓ change row, ← → move, digits pick from the highlighted row,
  and Esc goes back to one row. To turn a page without opening them, press - or =. Long candidates keep whole pages
  together: fewer pages show at once (never fewer than two), set apart by a line. While ↓ can open more rows, the
  footer shows `↓ more`.
- The grey text of the candidate panel (comments, numbers, footer, header and earlier rounds) is stronger, so it is
  easier to read over light and dark pages.
- Settings → Commands is one page with three tabs, **Plugins**, **Built-in** and **My Commands**: the command you choose is at
  the top with an example and what you can do with it, the others are tiles below, and one search covers all three. See
  a plugin's demo before you install it, and try an installed one right there without inserting anything. It says where
  your text goes before you install.
- The library no longer offers `@calculator`: type the sum right after the magic key, `@23*17`. An installed one keeps working.
- Command icons are light, with a darker symbol; in dark mode, dim with a light symbol.
- In a conversation with the AI, Esc first clears what you typed in the follow-up line; press it again to close.
- `@reply` with a chat screenshot notices when the last message is yours, and writes a follow-up.
- When a conversation is too long to send whole, what is sent starts after a long pause where the times are known, with at
  least the latest 10 messages that fit.
- `@imessage` is no longer in the `@` list from the start: install it in Settings → Commands → **Plugins**, where nothing is
  downloaded. If you used it in the weeks before the update, it stays as it was; if longer ago, install it once. Removed, it leaves the list and its name is free for a command of your own.
- Autocomplete shows nothing if you clicked, scrolled or used a shortcut before the answer was in.
- Building from source no longer builds the Chinese language pack, and `make install-pack` is gone: add Chinese in
  Settings → Common, which downloads the pack. The packs are now built and published in the repository
  AllInOneIME-languages. If you use the released app, nothing changes.
- The Korean and Hindi language packs now update by themselves too, as the Chinese one does: when nobody has typed for
  ten minutes, and never when "Check for updates automatically" is off.

### Fixed

- Learned words and autocomplete data are kept when their file is damaged: the damaged file is set aside next to it,
  and a file that can't be read is never written over.
- iCloud sync no longer replaces a jargon list on this Mac that it can't read; it tries again next sync.
- Recent questions are no longer written back or uploaded by a sync that was running when "Remember recent questions"
  was turned off or the list was cleared.
- In Microsoft Teams, "@" with a request about what is in front (`@summarize this`, `@reply`) reads the open chat:
  the panel says "with what's in front" and names the conversation. Before, Teams told nothing about its window and
  the request went without it.
- In Microsoft Teams, the magic key opens the list in a field you have just emptied with ⌫, one character at a time.
  Before, Teams kept telling the deleted character, so "@" was typed into the message instead.
- Turning off "Remember recent questions" in Settings forgets them on this Mac for good: from that moment none of them
  is listed, also in a field where `@question` is already open or in a draft kept for its field (what you typed and
  didn't send stays), and an answer still on its way isn't kept, even before the switch is saved or while the config
  file doesn't parse. Settings says "Deleting the saved questions…" until the file is gone, and says so if it couldn't
  be deleted, rather than "No questions saved."; quitting waits for the delete, and one cut short (a crash) or one that
  failed is finished the next time AllInOneIME starts, before the questions are listed or synced. If you turn it on
  again before the file is gone, it stays on, also when AllInOneIME starts again, and the questions you ask from then on are kept. Before,
  they could be listed again, or come back from iCloud, after such a delete.
- `@open` fills its list with older matching files when few of them were used or changed lately. Before, a file used
  since yesterday counted twice toward the list (it is among the last 30 days' too), so with 2 files used since
  yesterday and 6 in the last 30 days, `@open` listed those 6 and none of the older ones.
- A new jargon list, created from Settings, is written in your interface language: the lines that explain how to write it, the hint about `@improve` (with your own Magic key if you changed it) and the examples. In Simplified Chinese it is the same as before.
- A recent-questions file that can't be read for the moment (for example, its permissions changed) is left as it is: it is never moved, written over or deleted, and its questions are used again once it can be read. Clearing your recent questions, or turning off "Remember recent questions", still deletes it.
- iCloud sync: when this Mac's recent-questions file is damaged and can't be moved aside (its folder can't be written), only the recent questions wait, and the iCloud sync status in Settings and the Assistant's checks say why; your settings, custom commands and jargon list keep syncing, and the questions sync again once the file can be moved. A question you ask while a sync is running is no longer lost when the sync moves a damaged questions file aside.
- iCloud sync merges a list item by item when two Macs both changed it between syncs: custom commands, words to hide,
  the English-word lists, removed candidates, input and output languages and fuzzy pinyin. An item added, edited or
  removed on one Mac is no longer lost, or brought back, by the other Mac's sync. When both Macs edited the same item,
  the newer edit wins. For this, iCloud also keeps when each item of these lists last changed.
- When an AI service, Notion or AllInOneIME Cloud repeats your API key or sign-in token in an error, the notice, the log
  and the report of `@reportissue` show `***` in its place: however short the key, also when the service writes it
  escaped or percent-encoded, or cuts it off partway.
- The log and the report of `@reportissue` name an AI or Notion error only by a code the service documents (such as
  `rate_limit_error`). Any other text a service sends back in an error, which can repeat what you typed, is written as
  "other", and the system log keeps an error's message private.
- An error that repeats an API key with the word "temperature" in it (such as a proxy's "Invalid API key") no longer
  makes AllInOneIME stop sending the temperature setting to that model.
- Turning "Remember recent questions" off and quickly on again no longer makes iCloud sync clear the questions on your
  other Macs.
- Your settings file (`config.json`), your jargon list, iCloud sync's record of your settings and the files
  AllInOneIME gives a Claude Code or Kiro session (they can hold an API key) are readable by your account only, also in
  a folder whose sharing settings pass access on to new files. A file that others can read now becomes readable by
  you alone the next time it is saved; no file is made more open.
- A `config.json` or jargon list that is a link (for example into your dotfiles) stays a link when AllInOneIME saves it:
  the change goes into the file it points to, which keeps its own permissions and access list. Before, a save replaced
  the link with a plain file.
- When the link or a linked profile folder is switched to another profile while Settings is open or iCloud sync is
  running, a change made to the first profile is no longer saved into the other one: the save fails, and Settings says
  so.
- A change another program saves to `config.json` while AllInOneIME is saving it is no longer written over:
  AllInOneIME's save is refused instead.
- After ⌫ in an app that is slow to show the deletion or can't tell what is before the cursor (such as Microsoft
  Teams), the magic key and digit punctuation go by the text really before the cursor: the command list opens only in
  an empty field or at the start of a line, and in pinyin a `.` or `,` after a digit stays ASCII.
- For this, AllInOneIME reads up to two characters before the cursor in the background, only in a field it knows is not
  a password field, and never in terminals or password managers.
- Words to hide and API keys that AllInOneIME hides from the AI now stay hidden on every way out: `@agent` (with the web
  page it takes along), custom terminal commands, a conversation handed on to Claude Code, another agent or a web chat
  (with the selection, screenshot or window text it holds), and a follow-up in AllInOneIME's own Claude Code session.
  The notice says how many items were hidden.
- Autocomplete hides them on both sides of the cursor, also a phrase or key the cursor splits, phrases that overlap,
  and a key broken over two lines.
- A hidden phrase in a web address (written with `%20` or `+` between its words, or a Chinese word encoded) is
  hidden too, also in an address inside it, such as a sign-in page's return link.
- `@agent` in a web browser, and `@reply` with the web page, wait until AllInOneIME knows whether the field is a
  password field. In a password field nothing is sent, also when the page was read first.
- While the config file can't be read (for example while you edit it), `@agent`, custom terminal commands and handing
  a conversation on send nothing and say why; what you typed stays, and copying the conversation still works.
- A damaged or hand-edited `config.json` can no longer crash AllInOneIME or Settings. A file nested too deep is treated
  as unreadable and left as it is, and a `typeOutRate` out of range (for example `0`) is used as the nearest speed
  Settings allows; Troubleshoot still reports the value in the file.
- Settings can change a `config.json` saved with a byte-order mark (Windows Notepad adds one), saved as UTF-16 or
  UTF-32, or with a comma after its last setting. The rest of the file (order, layout, other values, exact numbers)
  stays as it was; a UTF-16 or UTF-32 file is written back as UTF-8. Before, such a save failed, or wrote the whole
  file again and could change a large number in it.
- A setting written twice in `config.json` is now changed or restored completely. Before, Restore Default could leave
  the second copy, so nothing seemed to change.
- When a setting can't be changed in place, the change isn't saved and `config.json` is left as it is. It is never
  written again whole.
- These no longer crash AllInOneIME: words to hide made only of invisible characters, such as a zero-width joiner
  (they are ignored); a script extension with a very large `timeout` or `statusRefresh`, such as `1e999` (the longest
  a script can set is one year); an app or field that reports a wrong selection or a very long scroll.
- When `@question` uses Claude Code and its settings file (`settings.json`) can't be read or isn't valid JSON, or the
  gateway it sets can't be passed on to the session, the question stops and says why. It no longer starts the session
  without those settings or goes to your AI provider, so it never goes around the gateway set there. Once the file is
  fixed, the next question uses the session again.
- Changing a setting (in Settings, with the Assistant, through iCloud sync or after an update) keeps the rest of
  `config.json` as it was: entries AllInOneIME doesn't know, such as ones a newer version wrote, stay.
- Very large whole numbers (beyond 9,007,199,254,740,992) and long decimals in `config.json` are kept exactly as written
  when another setting changes. Before, they could be rounded.
- Turning AI back on for an app, or turning off the last setting an app had, no longer removes the app's whole entry
  from `config.json`: what a newer version wrote there stays. Removing the app in Settings still removes all of it.
- Editing, removing or syncing custom commands, and adding an extension source, change only those items: what a newer
  version wrote into each command and source stays.
- A Settings window left open no longer brings back an app's entry that was removed meanwhile (for example by the
  Assistant) when you then change something for that app.
- In Microsoft Teams, the magic key also opens the list in a message box you have emptied with ⌫ after Chinese
  (pinyin) input, after text put in from clipboard history (`⌃V`) or a suggestion row, after one ⌫ more than needed,
  and after switching to another app and back with the keyboard. Before, "@" was typed into the message instead.
- In Microsoft Teams, the magic key also opens the list when you have emptied the message box with ⌫, gone to another
  app, and come back by clicking the Teams window or the box with the mouse. Before, the first `@` was typed into the
  message and only a second one opened the list. Clicking after text that is really in the box still types "@" there.
- Typing no longer freezes in every app after a window error inside the input method (#362): the input method now
  restarts by itself within moments, and you keep typing. Two ways into the same freeze are closed too: one of its
  panels opening while it read the field you type in, and Settings pages updating from the background.
- Sync turned back on (or one of its switches): a custom command or word you edited while it was off counts as edited
  when you edited it, not when you turned sync on, so a newer edit made on another Mac meanwhile wins; one you removed
  while it was off stays removed only if you removed it after the other Mac's last edit of it.
- A jargon list saved in your editor while a sync runs keeps the lines you saved.
- In Lark, the magic key opens the command list in an empty message box, also after you delete what you typed, after
  you switch back from another app and after a click. Before, the magic key was typed into the message.
- In Lark, what you were typing comes back when you switch to another app and back without a click. Before, it was
  dropped.
- AllInOneIME recognizes Lark as an app built on Chromium, like Slack and WeChat, and so other apps built like Chrome
  under a name of their own: without the Accessibility permission, the keys of a panel (↓ ↑ ⏎ Tab Esc) are kept from them.
- Right after the magic key alone, ⌃V and ⌘V belong to the input method: ⌃V opens clipboard history into the request,
  and ⌘V pastes into the request. Before, they went to the app.
- In Lark, "@" with a request about what is in front (`@summarize this`, `@reply`) reads the open chat. Before, the
  request went without it. AllInOneIME turns on Lark's accessibility information for the read, and
  turns it off again after it.
- "@reply" in WhatsApp and other apps reads the conversation again after one Accessibility read of the field failed.
  Before, it showed "their message or a screenshot" until you moved to another field. A password field is still never
  read.
- With `@improve` deleted, rewriting a selection by typing what to change after `@` now works; before, Return did
  nothing.
- The candidate panel's small text (the footer, pinyin, row numbers, keycaps, tags, the marks of a rewrite, and all of it
  in the highlighted row) stays readable over a black or colourful window, in light and dark. The other panels with the
  same background follow. With Increase Contrast or Reduce Transparency on, they look as before.
- "Secure input" no longer stays in the panel's footer after you leave a password field for an ordinary one.
- With Translate as You Type on, the panel is only as wide as its language label once the notice beside it is gone.
- With an external disk connected, pressing the magic key or typing after `@` no longer makes macOS ask for access to
  files on a removable volume. The list after `@` leaves out what is on such a disk until you search with `@open`,
  which looks there as before.
- With an empty window in front, such as a new TextEdit document, the row "Ask AI · with what's in front" says
  "Nothing in this window" instead of "Can't read this app".
- A conversation you continue in Claude Code, Codex or Antigravity in Terminal shows your questions as you typed them,
  without the input method's own long instruction about versions to insert after each one.
- A conversation that you continue in Terminal ("Continue in …") no longer takes over the process number, effort and
  other session variables of the Claude Code or other agent that Terminal was started from. Settings you set yourself, such as
  `CLAUDE_CONFIG_DIR` or `CLAUDE_CODE_USE_BEDROCK`, are kept.
- "Continue in Kiro" opens in a folder of its own, so Kiro asks to trust it once, not every time.
- AllInOneIME no longer loads Apple Intelligence's on-device model just to name it in the input menu.
- VoiceOver can now read the line in the panel that says what `@reply` will send (e.g. "Slack: conversation, 4 messages").
- Typing in an app kept on an external or network disk no longer makes macOS ask for access to files on that volume. The
  input method doesn't look into such an app's files; it knows an app built like Chrome, such as Slack, by the helper
  programs it runs.
- Answers from an AI model that don't quite keep to the expected format are read properly: replies and versions come as
  separate rows, and labels, separators and code fences no longer end up in the text.
- Translate mode keeps every line of a text with more than one line, also one that begins like `NOTE:`.
- Asking about a chat screenshot without dates tells the AI that the dates are unknown.
- Instructions inside selected text, pages or chats are treated as data in question conversations.
- Pasting a saved image from clipboard history now counts as a paste, as text and `⌘V` do, so the magic key pressed right
  after it no longer goes by what was typed before the image.
- In pinyin, a common English word such as `what`, `test` or `for` is the first candidate, before a long Chinese guess
  made from its letters as initials (我还爱他). Pinyin such as `women`, `he` or `can` stays Chinese first.
- In a request or an answer's follow-up line typed in pinyin, English words keep the space between them, the last one
  too while you still type it: `summarize this`. Before, they became `summarizethis`.
- `@reply` always lists its three replies as three rows. In some answers all three were in one row, and ⏎ inserted them
  together.
- When an answer doesn't hold exactly three replies, AllInOneIME asks once more by itself. Text around the replies is
  never a row.
- `@reply` speaks of a screenshot only when one was sent with it.
- Three more replies (⌘R) are always new. After closing the panel and running `@reply` on the same chat again, ⌘R brought
  back the ones it had given before.
- With text selected in Chrome, `⏎` right after the magic key no longer picks a command without the selection, however
  often it is pressed. The panel says "Reading the selection…" while it waits, and then does the highlighted row on the
  selected text. Typing on takes that `⏎` back.
- With text selected in Chrome, a request typed at once after the magic key, spaces included (`make it shorter`), is about
  the selected text, and so is a command (`@improve`, `⏎`). Before, a space typed within about two seconds sent it without
  the selected text. If you leave while the text is still being read, your draft never replaces what you selected.
- Sync through iCloud with three or more Macs no longer loses an item or brings a removed one back. The latest change
  to each custom command, word or language wins on every Mac, whatever order the Macs sync in.
- For this, iCloud keeps a hash of each removed item with the time, never its text. A removal older than 180 days no
  longer counts, so a Mac that was away longer can bring the item back.
- Opening a link, a folder or a System Settings page no longer freezes typing while macOS is slow to answer.
- With the command list open, `⌘⏎` does the highlighted row, as `⏎` does. It typed the command's name and passed the
  key on, which sent it in chat apps.
- Starting voice input while a microphone or headset is plugged in or out no longer risks a crash.
- A `config.json` or jargon file that is a symbolic link is read again after a change.
- Reading an MCP server's tools in Settings no longer leaves a pipe open each time.
- `@reply` and questions about a Slack conversation know on which day each message was sent. Slack shows only the time
  beside a message, so the AI took old messages for today's. In other apps that show only a time, the AI is told not to
  guess the day.
- When the connection to an AI service stops answering, only the requests already on it can time out. The next one opens
  a new connection. Before, every AI request could time out for several minutes.
- Clicking another app with the mouse no longer loses what you were typing: it is there again when you come back, as with `⌘Tab`.
- A card number or an international phone number is hidden from the AI also when the line above or below it holds a date
  or a time, as in a copied chat or a list of orders. Before, such a number could go out as typed.
- A mobile number is hidden from the AI also right behind a name or another number with one mark between (`张三-138…`,
  `José/138…`), behind a closing bracket or `……`, and next to a second number (`138…/139…`). Before, such numbers could be
  sent as they are.
- `@reply` in Gmail reads a long email from its start, also when you have scrolled past it to the reply box. It read only
  the box before.
- When `@reply` finds no conversation, it says so and writes only from what you typed. It listed the AI's request for more
  context as a reply before.
- `@reminder 下午3点一定交报告` is set for 3:00, no longer for 3:01, and keeps its 一定; `看一下周三` is this Wednesday, no longer
  next week's.
- A new Chinese language pack is installed only when nobody has typed for ten minutes. Before, it was changed the
  moment it had arrived, and for some seconds the pinyin you typed went into the text as plain letters.
- After a new Chinese pack is in, the app types with it. If no candidates come, the pack you had is put back.
- When the pinyin engine starts again, the field you type in keeps its language.
- Keys that come very fast (a text expander, a macro) are handled in the order they were pressed: Esc no longer
  overtakes the letter before it, which was then typed over the selected text. In Chrome, Slack and
  other apps built on Chromium the letters of a pinyin syllable typed that fast no longer change places.
- On web pages and in Electron apps, the magic key opens again right after you send a message with Return: the text that
  was just sent no longer counts as still in the box, also when you pressed Backspace first. After a click on a
  Send button it can still type itself on some web pages.
- The gray text of Autocomplete can be read on light and dark pages alike: a white page while macOS is dark, or a dark
  editor while macOS is light, no longer hides it.
- While a second user is logged in to the Mac, Shift-click no longer switches between Chinese and English, and a scroll
  or a click again keeps a gray suggestion from showing at the old place.
- Settings: the places a conversation can continue in go on to a second line instead of being cut at the window's edge,
  and the notes under Personal Dictionaries stand at the left like all others.
- Settings: after a change of the interface language the names in the sidebar change at once with the page. What the
  self-check found is told in the new language too.
- Settings: a sixth language to translate into can no longer be added (before, it was added and then called an error), and
  VoiceOver reads what each "Add…" button adds.
- In Apple's Messages, `@reply` and "Ask AI · with what's in front" read the messages. They read only the labels between
  them ("Delivered", the time) before. The typing language also follows what is written there.
- In WhatsApp, `@reply` tells your messages from theirs in the current version of WhatsApp too, and the first `@reply` after
  the input method starts reads the chat like the later ones. Before, it read nothing.
- In WhatsApp, only what people wrote decides the typing language. Its own words around each message ("Your message",
  "Sent to …") turned the typing to English in a Chinese chat.
- In Messages and WhatsApp, `@reply` writes a follow-up when only you have written so far.
- Sync through iCloud merges the jargon list line by line. Changed on two Macs at the same time, the newer list replaced
  the other one, and the other Mac's lines were gone on both; now a line added on either Mac stays and a line removed on
  either Mac goes. A Mac still on 0.7.8 or earlier replaces the whole list as before, so update every Mac.
- Autocomplete no longer shows what the model writes about its task ("The user is typing …")
  when the text asks for something it can't know, such as `The room code is`.
- Autocomplete works in Lark too, where nothing showed before. The suggestion stands in the panel under the line, because
  Lark has its buttons right behind the text.
- A suggestion is no longer cut at the full stop of a number, a file name or a web address (`3.5 hours` showed only
  `3.`), and suggestions in Korean keep their spaces and end with a whole word.
- The autocomplete card in the menu bar panel says On or Off beside the switch, which looks gray there in both states.
- `@question`: after an answer of AllInOneIME Cloud the button at the title said "Continue in Claude" to everybody. It now
  names an AI that is on your Mac, and copies the conversation when there is none. After an answer of your own
  subscription (Claude Code, Codex, Antigravity, Kiro) or API key it names that company, as before.
- Autocomplete puts a space between two words where one is missing, and none inside a word it finishes.
- What you typed after the magic key and did not send stays when you switch apps with ⌘Tab or ⌘`, or take a screenshot with
  ⇧⌘3 to ⇧⌘6. In WeChat and other apps it was gone when you came back.
- Two commands in one request (`@translate @improve …`) both reach the AI, and the name of the second never stands in the text.
- A term of your own with a capital letter ("Klaviyo") is offered while you type pinyin.
- `@reply` on a web page, such as Gmail: when the latest message is your own, the three texts follow up on it as its
  writer. Before, they could thank you for your own message. With AllInOneIME Cloud, or another AI that answers without
  thinking first, they can still do so.

## 0.7.8 (2026-12-16)

### Added

- `@question` offers finished versions to pick: when you're writing something to send (an email, a reply, a message, a
  post) rather than asking, the answer says in a sentence what it did and ends with 2–3 versions ready to insert, each a
  numbered row (`1`–`3`), in your language and with no facts you didn't give. Ask for changes ("more formal") and the
  next round offers new ones, the earlier rounds staying above as the conversation; ↑ past version 1 reaches them. A
  plain question is answered as before. The same with every AI, the input method's own session on Claude Code, Codex,
  Antigravity or Kiro CLI too. Saved conversations keep their versions, and a copied or handed-off conversation lists
  them.
- Clipboard history (`⌃V`) shows a text beside the panel, where an image's larger picture goes, when its row shows only
  the start of it (a text of more than one line, or a line cut short with "…"): point at the row, or choose it with `↓`
  `↑`. Up to 12 lines show as you copied them, indentation and blank lines inside kept, with a line under them saying
  how long the text is ("10 lines · 116 chars") or what didn't fit ("5 more lines not shown · 17 in all", "Not all
  shown · 2400 chars" for one long paragraph). A short text its row shows whole has none. The keys are unchanged.
- Ask about what is in front of you without copy and paste. Type a request after @ (or after `@question`) and the list
  offers two rows next to each other: "Ask AI" sends only what you typed, "Ask AI · with what's in front" sends it with
  the text of the window you are typing in, read on this Mac through Accessibility, never the screen: a chat app's
  conversation (only the pane you type in), the visible part of the page in Chrome, Edge, Arc, Brave, the other Chromium
  browsers and Safari (with the caret in a message or reply box, only that box's thread or pane), the files selected in
  Finder (a plain-text file's first characters too, which the row says), any other app's visible window text. The row's
  comment says what would go ("Slack: conversation, 12 messages", "Page: …", "Page: … · this thread", "Finder: 2 files",
  "Notes: window text, 8 lines"), "Reading…" until it has been read and again once that read is 10 seconds old
  (picked then, the window is read again first). To say that, the window is read once you pause
  typing, whatever you typed, then not again for 10 seconds while you edit that request in the same app; nothing of it
  leaves your Mac unless you pick that row. Continuing such a conversation elsewhere with ⌘⏎ (copying it, claude.ai,
  ChatGPT, Gemini, a coding agent in Terminal) sends the window's text as that request had it (never read again),
  named as there ("Context (Slack: conversation)"), then your question as the panel shows it and the answers; the input
  method's own session, whose history holds it, isn't offered then.
- Your words only choose which of the two rows comes first: a request that points at what is in front ("@ 总结这个",
  "@ 总结下这个", "@ 这个怎么回", "@ what does this page say", "@ summarize the message above") puts "with what's in
  front" first and highlighted, "Ask AI" right after it; any other keeps the list's order (free text has "Ask AI"
  first, then Translate and Improve; your commands, a sum, an address, an app or a reminder keep their first row, "Ask
  AI" after them), "with what's in front" right after "Ask AI". What the read finds never moves a row, and a key acts on the
  rows as the panel shows them. One key sends either row: ⏎, Tab, the action key, ⌥ and the row's number, or a click;
  picked while "Reading…" shows, it waits for the read and sends then (edit the text, move with ↑↓, end the draft or
  switch to another app while it waits, and nothing is sent).
- Where nothing can be read (WeChat 4 shows Accessibility nothing, a window with no text, a read that takes too long)
  the row stays in its place, dimmed, saying "Can't read this app" (VoiceOver says it is dimmed): it sends nothing, the
  draft stays, and the window isn't read again in that draft; where your request points at the window, or you press a
  key on that row, the panel says "Can't read this app: take a screenshot and press ⌃V to paste it". "Ask AI" still
  sends what you typed.
- There is no second row, and nothing is read, with text selected or a screenshot or text pasted with ⌃V (that is what
  goes, as before); while what you typed is a single word of Latin letters, digits and punctuation (a mention such as
  `@john`, a command's name, `@3*7`; a space, or Chinese, Japanese or Korean text, makes it a request); during secure
  input, in a password field (or one the Mac can't tell apart), a terminal, a password manager or an app with No AI; in
  an `@question` conversation once an answer is in (the next question goes on from what its first round sent, the window
  not read again). Leaving the field, or the Mac locking or going to sleep, drops a read that hasn't started or finished.
- `@reply` always takes the window as the message you're answering, whatever you type after it: what you type says how
  to reply (`@reply 婉拒`, `@reply say I'll be there tomorrow`); text selected, or a message or screenshot pasted with
  ⌃V, goes instead. `@translate`, `@improve` and your prompt commands take it when the request points at it
  ("@translate 这个", "@translate 上面的，翻成日语"). None of them has a second row: the window is named in the panel
  before anything is sent ("Reading…" meanwhile); the action key that brings it (it makes the request point, or
  `@reply` has nothing typed), or comes while "Reading…" shows, sends nothing, and ⏎ again sends it.
- Settings → More Settings → Privacy → "@ reads the window in front and the Chrome page" (`agentPageContext`, on by
  default) turns it all off, the second row too; `@agent` and `@reply` then don't take the Chrome page either.
- To help find a rare hang where typing froze in every app until the input method was restarted, the input method
  now logs when its main thread stops answering for more than a second (with what it and the input method's other
  threads are doing), again at 10 and 30 seconds, and when it answers again (a wait of a quarter second or more is
  logged too, without those), and the exceptions raised inside it (with a limit per kind), with the thread and the code
  they came from. It only logs: it stops nothing, and nothing you type is logged.
- The AI conversation panel (`@question`, `@improve`, `@translate` and every other AI command) works like a normal text
  box, in every app. The next question's line has a caret anywhere in it: ← → move it, ⌥← ⌥→ a word, ⌘← ⌘→ to the
  start or end, ⇧ with them selects, `⌘A` selects the line; `⌥⌫` deletes the word before the caret and `⌘⌫` everything
  before it; `⌘C` copies, `⌘X` cuts, `⌘V` pastes at the caret, `⌘Z` undoes and `⌘⇧Z` redoes, and `Esc` first removes a
  selection. Drag over any message (your question, an answer, a version) to select part of it: `⌘C` copies exactly that
  part, the panel stays, and `⇧⏎` inserts it. A click still picks a version; a drag never does.
- Settings → More Settings → Privacy → "Your name" (`yourName`, empty by default): your names as others see them,
  separated by commas (display names in Slack, WeChat, mail). A request that takes the window in front ("Ask AI · with
  what's in front" after @ or `@question`; `@translate`, `@improve`, `@reply` and your prompt commands when they point
  at it; the Chrome page `@agent` and `@reply` take) then tells the AI which names are yours, so replies and summaries
  don't mix you up with the others in the conversation, and the AI calls you "you" rather than by your name. It goes only with those requests, with sensitive information
  hidden as for the rest; no other request carries it, and left empty nothing is sent. Nothing fills it in for you, and
  it isn't synced.
- An AI conversation (`@question` or an AI command's) has a small button at the right end of its title line, naming
  where it goes: "↗ Continue in Claude Code". One click continues the conversation there, without the list: the input
  method's own Claude Code, Codex, Antigravity or Kiro CLI session resumed in Terminal when it answered. After an AI
  provider's answer, the coding CLI of the model's maker opens in Terminal, interactive, with the whole conversation as
  its first message and your CLI's own model: Claude Code for a Claude model (the Claude API, Bedrock's Claude,
  AllInOneIME Cloud), Codex for a GPT model, Gemini CLI for a Gemini model. Without that CLI, the maker's desktop app
  (the Claude app's Claude Code, or the Codex app), the conversation in its message box; without either, the maker's
  web chat. Another model's answer goes to the first place in "Continue a conversation in" (`questionContinueIn`).
  `⌘⏎` still shows every place; the button is for the mouse only, and `⏎`, `⇧⏎`, the digits and the arrows do what
  they did.

### Changed

- One @: text that is no sum, web address, app, folder, file or reminder time (a question, a sentence, one in another
  language) has Ask AI first, the `@question` conversation, then Translate and Improve; a command's name, a sum, an
  address, an app and a reminder keep their first row, and with text selected the rows are as before.
- In an `@question` conversation, once an answer is in no row is highlighted: the next question's line is, so typing
  goes on with the conversation and never inserts anything. `⇧⏎` inserts the latest (version 1, or the latest answer),
  marked by a faint `⇧⏎` on its row; a digit or a click inserts that one, every row a digit picks showing it (while an
  answer is still coming in, no digit picks: one typed starts the next question); `↓` or `↑` moves onto the rows (`↓`
  past the last one back to the line), and `Esc`, `⌫` or typing goes back to the line. The footer says "⏎ send · ⇧⏎
  insert · 1–n pick · Esc close". VoiceOver says the latest answer and that the next question's line is selected.
- An `@question` conversation looks like a chat: "You" and "AI" before what each said, each round's name, a light header
  with who answers and the round ("Claude · Round 2"), and the next question's line at the bottom ("Continue…"). The
  panel is as tall as the current round; the earlier rounds, never folded, sit above it: scroll or swipe up, or press `↑`
  from version 1, to reach them, a fade with "↑ Round 1" and a thin scroll bar saying they're there. Their versions show
  on one line each, dimmed. Digits pick the latest round's versions; when it offered none, each round's answer (or its
  first version) by the round's number.
- An `@question` conversation has no round limit any more, with every AI: `⌘⏎` at any round offers where to continue it,
  and nothing is offered by itself after 5 rounds. The `questionRounds` setting is gone (a config file that still has it
  loads as before, the key ignored). A conversation too long for the model's context sends its first round and the
  latest rounds that fit, and says "earlier rounds shortened"; a saved one keeps its first round and the latest 20.
- `@improve` and `@translate` are preset AI commands, like your own prompt commands: a name and a prompt, all in one list
  in Settings → AI → AI Commands, the presets first (marked Preset), your prompt commands after them (no longer under
  Commands). Edit a command's name, description and prompt there; an edited preset has Restore Default, and a deleted one
  can be added back from the same list. `presetCommands` in `config.json` keeps only what differs from the defaults.
- Every AI command runs in the conversation of `@question`, with its keys: ⏎ gives versions `1`…`n` as before, as fast,
  then `0` the original (there from the start, and if the request fails); type what to change and ⏎ for the next round,
  with no round limit; a digit or ⇧⏎ inserts, Esc closes and leaves nothing, ⌘⏎ continues it in Claude or another AI.
  With nothing typed on the line, ⏎ inserts as ⇧⏎ does, so a chat app never gets that ⏎ and sends the message.
  `@improve` gives three versions: natural, more formal, shorter. `@translate` into two or more languages gives a row in
  each, labelled with the language; into one, three versions. On a selection, the version picked in any round replaces
  it, several lines too.
- Rewrite styles are gone as a setting: they're in `@improve`'s prompt now. On upgrade, styles other than the default
  become `@improve`'s prompt (one numbered line per style), and `rewriteStyles` leaves `config.json`. Per-app rewrite
  styles are dropped: an app's own styles are no longer used (they stay in `config.json`, unused, and still sync through
  iCloud for Macs on an older version), and Translate as You Type and `@reply` take the tone of the app's kind only.
  The input menu's Rewrite Styles is gone. The jargon list goes with a request only while `@improve`'s prompt asks for
  jargon.
- `@reportissue` drafts the report for you. Write one short sentence after it, in any language, or nothing, and press ⏎:
  with an AI provider set (and AI allowed in the app), the AI writes the issue in English while the candidate panel
  shows it coming in: a title of at most 80 characters and "What happened", "Steps to reproduce" and "What you
  expected", with your own sentence kept under "Reporter's words" when it isn't English. Without the AI (none set, an
  app with No AI, a request that fails or takes more than 20 seconds) the template is the draft: your sentence as the
  title and as what happened, the steps from what you did. Either way ⏎ opens GitHub's new-issue page filled in, and
  nothing is sent until you click Submit there; Esc goes back and opens nothing. The input menu's "Report an Issue…"
  and Settings → About start the same with nothing written (Settings shows the draft in a sheet, and so does the menu
  where no text field is being typed in).
- What goes with it, under "Diagnostics": the last input events (kept in memory only, at most 50, cleared when the input
  method quits): kinds only, such as "letter", "⇧⏎", "candidate picked (2)", "commit (4 chars)", "AI request failed
  (http 429 -)", never what you typed, the candidates or the clipboard, and only "paused" while secure input is on or in
  an app with No AI; the app you started it in (its bundle ID); the hangs and exceptions of the last 24 hours (their
  kind, when, and the input method's own function names on top); and a new diagnostics line, `Input scheme`: pinyin,
  shuangpin with its layout, zhuyin, wubi 86 or quick, and simplified or traditional. The AI gets your sentence and
  these facts through your own provider, with "Hide sensitive info" applied as for any AI command. When the page
  address would be too long, the event list is shortened first, then the diagnostics, then the text.
- On ⏎ a picture goes on the clipboard just before the page opens: the candidate panel as it was before you typed
  `@reportissue`, or, with no panel then, the window in front; the panel's last line says "Screenshot copied: press ⌘V
  on the GitHub page". It replaces the clipboard (what was there stays in clipboard history, ⌃V). Without screen
  recording permission only our own panel is taken, and the line says there is no screenshot; it is never asked for.
- In dark mode the panel has a base of its own color under the glass, so its gray text (the page line of `@reply`, the
  footer, the keys) stays readable over a white page. Light mode is as before.
- The "↗ Continue in …" button of a conversation is a solid pill of the accent color with white words, readable over any
  page in light and dark mode.
- Waiting for an answer is said once, where the answer comes ("Answering…", "Polishing…" …); the footer no longer says it
  again, and `@reply` no longer says "Generating…" for the same wait.
- A conversation's empty line says "Ask a follow-up…" (an AI command's: "Follow up…"), no longer "Continue…" beside the
  "Continue in …" button; its footer says `⏎` ask, as everywhere else in a conversation (no longer "send").
- Every panel's footer shows what Esc does where there is room for it (`@reply` before asking: `Esc` clear).
- A long first candidate in a row (a whole sentence) uses the width of the row before it is cut short with "…".
- A saved answer reopened from the recent questions is titled "Saved answer", no longer with the name of the session
  beside a button that continues somewhere else.
- Settings: shorter help under Hold fn to talk, Chinese typing, Candidate layout and Clipboard history; the speech models
  and the microphone take one line when all are ready; the AI page says once where `~question` and the fast features go.

### Fixed

- `@open` now reveals non-executable scripts, Java archives (`.jar`, `.py`, `.zsh`, `.bash`, `.pl`, `.rb`), and files
  registered to a terminal or launcher (such as `.fish` in kitty) in Finder on APFS instead of opening and running them.
- Window reading (`FrontWindowWalk`) now fails closed when a text field's subrole cannot be read and never descends
  into elements whose role could not be read.
- The detached update helper now closes inherited file descriptors (`POSIX_SPAWN_CLOEXEC_DEFAULT`) and resets ignored
  signals (`SIGTERM`, `SIGPIPE`) back to defaults.
- Reading the login shell's `PATH` and API keys now uses `${VAR:-}` so shells with `set -u` / `setopt nounset` no
  longer fail and lose `PATH`.
- Settings search now finds **Chinese typing** when searching "simplified cangjie" (along with other common alternative
  names for Chinese typing ways and input languages), while keeping "simplified" ranked first on **Characters**.
- Writing commands routed through a CLI session (`@improve`, `@translate`, `@reply`) now use an isolated redaction
  table so secrets hidden in an unrelated `@question` session can never be restored into another app.
- Custom redaction words containing `&`, `<`, `>` or `"` (such as `AT&T` or `R&D`) are now hidden even inside
  XML-escaped prompt context layers (`@reply`, screenshots, pages) and restored unescaped.
- Antigravity's offline `PreToolUse` hook now denies `search_web` when web tools are off for untrusted input.
- MCP tool discovery redirects no longer follow HTTPS-to-HTTP downgrades or cross-port redirects with auth headers,
  and Amazon Bedrock streaming requests refuse HTTP redirects.
- More defences against the rare hang where typing froze in every app until the input method was restarted. What
  starts it hasn't been found yet, so these guard the places that could take part in it and add logging to find it
  next time; nothing you see or do changes. The menu bar panel takes a new height for its cards a moment after
  measuring it, not while they are being laid out, and ignores one that isn't a number or is half a point off or less.
  Settings, kept after you close it, reads its files again only when its own window comes to the front, not when
  another AllInOneIME window does. Voice input reads which Chinese characters you type (Simplified or Traditional) as it
  starts, not in the background. The keys Settings draws (the magic key) never get a shape or a line width that isn't a
  finite number. The input method now logs the first time a window's settings or state are changed from a background
  thread, with the code that did it (never a value, nothing you type).
- Pressing a number key past the last candidate while a Text Replacements phrase is shown no longer inserts the
  wrong decremented digit.
- An API key left in the login keychain when key sync was turned on: if you remove it while macOS asks for the
  password to read it, it is no longer put back into iCloud Keychain or kept as a replaced copy; if you turn key sync
  off then, it is no longer uploaded.
- Script and `run` commands that flood output while ignoring `SIGTERM` no longer buffer or stream past `maxOutput`
  during the stop grace window.
- QuickJS value conversion (`toArray`, `toDictionary`) now enforces a total node budget, respects the script time
  limit, and stops on cyclic `Proxy` prototype chains.
- Wire protocol trust checks now classify every `Composer.Effect` exhaustively, blocking untrusted or background
  clients from triggering foreground window reads or screenshot OCR.
- Traditional Chinese (`zh-Hant`) interface: completed missing translations and aligned wording to Taiwan usage.
- A word in Settings → Privacy → Words to hide written with a full-width `＆`, `＜` or `＞` (`AT＆T`) is hidden in
  `@reply`'s message, a screenshot's text and a page too, not only in what you type.
- A phrase to hide that a screenshot breaks over two lines (`AT&T Research`) is put back in the answer as the screenshot
  shows it, without `&amp;`.
- An answer kept from a question about a screenshot, or from `@reply` to a message, is no longer reused for the same text
  typed as it is (which put back `AT&T` where you typed `AT&amp;T`), nor the other way round.
- When a CLI session is told the earlier rounds of an `@question` conversation, a screenshot's text and the same text
  typed in another round each come back in the answer as they were.
- With Zhuyin (Bopomofo) as the Typing, the text after `@` is typed in Zhuyin, as pinyin is there (#298): `5j4up`
  composes ㄓㄨˋ ㄧㄣ, its candidates (注音, 註音…) on their line above the rows, picked with the same keys, and the rows
  act on the text; a key that starts a syllable (`-` ㄦ, `,` ㄝ) starts it right after `@` too, and letters still find
  a command by its name (`@im` finds `@improve`). Before, the keys went in as typed (`@5j4up`), with no candidates.
- In an `@question` conversation, a character typed with ⌥ (`ą` on Polish Pro, `@` with ⌥L on a German layout) goes on
  the next question's line like any other character, instead of closing the conversation and dropping what was typed.
- In a conversation kept to the web addresses you typed (a question with text you didn't type in it, an AI command on
  text you pasted or dictated), an address in a follow-up you pasted something into is no longer one the session may
  fetch, even one you pasted only part of; nor is one in such a question with text pasted or dictated into it.
- A saved `@question` conversation asked again with `⌘R` that fails, then is sent again with `⏎`, no longer lets the
  session fetch the addresses in its latest question: as when it was asked with `⌘R`, only the addresses you type are
  fetched.
- Typing in the input method's own AI window no longer freezes it. The input method never reads its own windows through
  Accessibility (the conversation read, the password-field check, the panel's caret, the selection read for `@`).
- Quitting the input method (an update, Quit, logging out) ends it within about two seconds, even while Chinese input
  is still deploying or syncing the learned words, or saving what it has to save hangs. Before, it could wait for them
  with no limit, and typing in every app waited with it. A slow Settings save no longer holds up stopping script
  extensions or question sessions.
- Chinese input prepares a session as soon as it is ready after launch, a sync of learned words or a redeploy, so
  the first key can use it right away.
- Cancel during a language pack's download, or Remove while the Chinese pack updates itself, also stops unpacking.
  Cancel no longer waits for the download's write to disk or for a missing exit notification from the unpacker.
- An AI answer ends as soon as its last part has come, even when the server or a proxy keeps the connection open after
  it. The request closes after the answer, and an error sent with the last part still appears.
- Settings → AI → MCP Servers lists the tools of a server that answers over Streamable HTTP and keeps its event stream
  open, even when one event spans several lines. Before, the list timed out.
- The update check gives up on a server that sends the update's details very slowly: after a minute for the details,
  and another for their signature, instead of waiting up to an hour.
- A large screenshot pasted into a draft is read within the read's time limit: making it smaller for the AI no longer
  runs before that limit, for as long as it takes.
- Updating an extension source from git no longer waits five seconds when git leaves a helper running in the
  background (a credential cache). The update keeps what git printed and releases the buffered output even on timeout.
- If the input method stalls for half a second while handling a key, the app won't receive that key. You can keep
  typing and shortcuts like `⌘Tab` still work. Until the input method responds, it intercepts `⌃V`. With a panel,
  suggestion or command draft active, it also intercepts `⌘V` and `↓` `↑` `→` `Esc` `Return` and `Tab` pressed on
  their own. This keeps `Return` on a suggestion from sending a message or running a shell command, and keeps `⌘V` in
  an unfinished command from pasting into the app. Switching fields drops pending panel keys.
- When the system catches an error inside the input method that could leave it stuck, the input method now quits with a
  crash report (macOS starts it again) instead of running on and freezing typing in every app. `@reportissue` lists
  the last crash among the problems of the last 24 hours, even if macOS writes the report shortly after relaunch.
  It includes the time, the kind of crash and the input method's own function names.
- Several crashes that took typing down in every app are fixed:
  - An AI result put in after selected text whose characters are stored in another Unicode form than the result's
    (a file name copied from Finder, Korean) replaces the selection instead of crashing.
  - A script extension's list that asks to run again after a huge time (`rerun`), or whose `queryDelay` is huge, waits
    a day at most instead of crashing.
  - Suggestions from a source whose list says it was made absurdly long ago (`fetchedAt`) show without an age instead of
    crashing.
  - A `timeoutSeconds` or `maxTokens` in `config.json` too large, or too far below 0, for the app to count with is
    held to a day, or to 2,147,483,647 tokens, on its side of 0 (Doctor still reports one not above 0), instead of
    crashing Settings, an AI request or a follow-up question.
  - An app that tells the input method a selection or caret range that doesn't add up (a negative length, a position
    past or near the end of what a number holds) is treated as telling none instead of crashing.
  - A Rime schema of your own whose id is 256 bytes or longer, first in your schema list (`default.custom.yaml`), no
    longer crashes the input method; its id is read cut to 255 bytes.
- A question to the CLI chosen as the AI (Claude Code, Codex, Antigravity, Kiro CLI) no longer freezes typing or
  Settings when its agent is stuck: a long question (a screenshot, a long text) sent to an agent that stopped reading
  is written in the background, so `Esc`, quitting and changing the AI return at once and end it; a Kiro CLI or
  Antigravity question sent as the agent opens its session while it prints a lot is answered instead of hanging both
  sides; and Settings → AI no longer waits up to 10 seconds while the agent starts (reading your shell's setup, its MCP
  servers, its provider settings).
- An answer whose agent stalls while it goes on printing lines that aren't about the question (log lines, another
  session's updates) now fails after 3 minutes as any stalled answer does, instead of showing as answering forever.
- Listing an MCP server's tools in Settings → AI stops at its time limit and ends the server even when the server
  stops reading what it is sent; before, the list never finished and the server was left running.
- An agent's process that ended no longer leaves a thread and its pipes open for as long as something it started in
  the background runs.
- The notice that a background `@agent` task is done reads its last reply from the end of the task's transcript, not
  the whole file (transcripts grow to many megabytes).
- Typing no longer freezes while the input method waits for files, the clipboard or the audio hardware. Clipboard
  history and `⌃V` read the clipboard in the background, so a copy from Excel, a remote desktop or a very large image
  no longer holds up every app; one that takes longer than a few seconds isn't recorded. Pasting an image kept in
  clipboard history reads it in the background too, also into a command such as `@reply`, and a key typed after `⏎`
  in a long history's filter waits half a second at most for its rows: if they aren't in by then, that `⏎` puts
  nothing in, and the rows show once they are.
- A multi-line answer pasted into a terminal puts back what was on the clipboard only when all of it could be read;
  otherwise the answer goes in on one line and the clipboard is left as it was, never put back with part of it
  missing.
- Voice input starts and stops the microphone in the background: switching to a Bluetooth headset's microphone no
  longer freezes typing.
- Your jargon list's file is checked in the background, at most every 2 seconds, instead of on every key (it may be
  on a network volume); a change shows within 2 seconds. A `config.json` larger than 64 KB that you edited is read in
  the background too, the settings as they were kept until it is in.
- Whether an agent's program is installed is looked up in the background: `@agent`'s settings and the `@question`
  hand-off show it a moment later instead of making you wait.
- iCloud sync of learned words starts Rime's sync only once the other Macs' files have finished downloading, so
  Chinese input no longer stops while iCloud downloads them; it tries again every minute until they're in.
- The Assistant's fix that turns AllInOneIME on in Input Sources no longer freezes everything for up to 4 seconds.
- Settings → Input shows a language pack's size once it is measured in the background (`…` until then), and removing
  a pack returns at once, its files deleted after. Old update copies and interrupted extension downloads are deleted
  in the background at launch.
- Importing a large personal dictionary no longer holds up switching to another text field while its table is
  written.
- In Google Chrome and the other Chromium browsers (Edge, Brave, Arc, Vivaldi, Opera), a request typed after one @ in
  a page's field (`@ what does this post say`) now lists "Ask AI · with what's in front", first where the request
  points at the page, as in Slack and other apps. The page is read once you pause or pick that row: the browser's
  accessibility tree is turned on for the read and back off after it, and nothing is read where the field you type in
  is a password field. Without Accessibility permission, "Ask AI" stays first and `⏎` sends only what you typed.
- With the caret in a reply box that a mail page puts inside the latest message (Gmail's reply under the last message
  of a conversation), `@reply`, `@agent` and "Ask AI · with what's in front" take the whole conversation again, its
  latest part kept, instead of the last message alone: the message being answered goes with it, and when the
  conversation is too long, its oldest messages are what's left out.
- Clipboard history keeps recording while an app that owns the clipboard is frozen and doesn't hand over what was
  copied: a copy made in another app meanwhile is recorded at once, and a paste of ours puts your clipboard back after
  it, instead of both waiting up to a minute for macOS to give up on the frozen app.
- In ⌃V's panel with a long history, a key pressed after ⏎ while the filter's rows are still being found (⏎ again, ⌫, an
  arrow) no longer holds typing up for up to half a second: it goes on at once (that ⏎ puts nothing in, as when its rows
  took too long before), and the rows show as soon as they're found.
- An AI agent's session started just after you change Claude Code's `settings.json` gets the new provider settings:
  two starts at the same moment could leave the ones from before the change for every start after.
- `@reply` with nothing typed after it reads the window in front once you pause, so one `⏎` sends the replies with it
  (it took two). A message pasted with `⌃V` meanwhile still goes instead of the window.
- `@reply` follows up your own message when the latest message in the window in front is yours (it begins with a name
  in Settings → More Settings → Privacy → "Your name", `yourName`, or it is on your side in WeChat, Messages, WhatsApp
  or Telegram), instead of answering the message before it again; the panel says "The last message is yours: this is a
  follow-up".
- In Chrome and the other Chromium browsers, `@` on selected text takes the selection: the page's accessibility tree is
  turned on for the read, as for the window in front, and the selection is read once the field is told no password
  field (nothing was read before). Editors that show themselves as a group (content-editable boxes) are read as fields
  there too.
- Settings → More Settings → Privacy → "Your name" is saved when you press `⏎` or leave the field, not on every key.
- The window in front is checked again after its text is read: where the focus moved to a password field or secure
  input started meanwhile, nothing of it goes. Where reading it for "Ask AI · with what's in front" was refused, `@reply`
  in the same draft doesn't take Chrome's page instead.
- `@reply` with text typed after it, and "Ask AI · with what's in front", read the conversation in Slack and the other
  Electron apps again where the app couldn't say at once whether the field you type in is a password field: the read
  itself checks the field, and nothing is read in a password field.
- Where the window in front can't be read for `@reply` (the app couldn't tell the field apart from a password field),
  `⏎` now says "Nothing readable in this window" and sends only what you typed, instead of skipping the window without a
  word.
- In Chrome and the other Chromium browsers, `@reply` no longer sends the web page when no chip in the panel named it
  (the window's read gave nothing, or wasn't allowed): it sends only what you typed then. The page goes only with the
  window's chip, shown before the `⏎` that sends it.
- With AllInOneIME Cloud, a request the AI's content filter refused now says "The AI declined this request" instead of
  an error that pointed at signing in.
- With Terminal not running yet, `@agent` and continuing a conversation in a coding agent (`⌘⏎`, or the
  "↗ Continue in Claude Code" button) bring Terminal to the front with its new window, as they do when it's running;
  before, Terminal started hidden behind the app you were typing in, so nothing seemed to happen.
- If the input method stalls while you paste from clipboard history with the app's own paste key (`⌃V` again, or an
  image) and you switch apps with `⌘Tab` meanwhile, nothing is pasted into the app you switched to.
- `⌘V` pressed while the input method stalls is no longer lost: once it responds, it pastes into the conversation or
  command that takes it, or else into the app (with an autocomplete suggestion showing, for one).
- A key pressed while the input method stalls is no longer applied in another field of the same app that has the focus
  by the time it responds.
- Moving between fields no longer waits on macOS to turn the input method's key interception on or off, so typing
  can't freeze there.
- `@reportissue` right after the input method restarted from a crash lists that crash at once, not seconds later.
- An error an OpenAI-compatible server sends after the answer's last part, without a line break after it, is shown
  instead of disappearing.
- Quitting the input method (an update, logging out) while you type Chinese, and a sync of learned words or a redeploy
  right as Chinese input prepares its session, can no longer crash it.
- The conversation's continue button goes on where the answers came from: when the AI provider answered in place of the
  input method's own session (the session unavailable, or failing before it answered), it opens the provider's model's
  maker's CLI with the whole conversation, no longer an empty session (Kiro CLI opened with an empty chat). `⌘⏎` no
  longer lists that session then either.
- `@reply` writes in the language of the message you reply to: a page or window read no longer makes it guess a
  language from the page's menus and names (replies came out in Dutch).
- With Kiro CLI as the input method's own session, questions with text you didn't type (the window in front, a saved
  conversation) are answered by Kiro again: Kiro CLI 3.11 rewrote its no-tools agent file, so the provider had
  answered them in its place. The conversation's continue button opens Kiro CLI with the whole conversation as its
  first message, since Kiro's chat resumes without showing the rounds before; Kiro CLI no longer opens with an empty
  chat when the input method starts it with a first message (Kiro CLI 3.11 dropped a first message after "--"). A
  saved conversation picked again from the recent questions goes on elsewhere with its rounds as shown, never in the
  session's current conversation.
- Going on in Claude Code (or another agent) from a conversation no longer opens an empty session when Terminal was
  itself started from inside Claude Code: the input method drops Claude Code's session variables before it starts the
  agent.
- In a conversation, a punctuation mark or symbol typed first on the empty next-question line (as in "-5 °C in °F")
  starts the next question; it no longer went back to the first question's draft with the conversation gone.
- `@reply` no longer writes replies that claim what the message and the window don't say (a check done, a room
  booked, a fact the user never gave); where something isn't known, the reply leaves it open or asks.
- This Week names commands with your command trigger (`~question` when it is `~`), in the list, the picture's example
  and the hint.
- `@settings` (and its row in the `@` list) brings the Settings window to the front, active, as the menu does; it no
  longer opens behind the app you typed in with its controls grey. Shown by itself (at launch) it still leaves the app
  in front as it is.
- The `@` list shows one row per app: copies of an installed app elsewhere on the Mac (old builds, a download) are no
  longer listed again; installed apps keep their own rows (Xcode and Xcode-beta). AllInOneIME's own Settings row opens
  the settings of the input method that is running.
- Settings → Commands: a plugin's description writes its commands with your command trigger (`~days +10` where the
  trigger is `~`) and shows in full, wrapped, no longer cut with "…".
- The footer says what Esc does in the typed `@question`, the `@` list, `@reply`'s answers and clipboard history (`⌃V`,
  on one page or more), as in the other panels.
- A conversation (`@question`) and `@reply` no longer jump when the answer lands: the panel keeps its width and its left
  edge from the wait to the answer.
- VoiceOver says "Answering…" once, no longer again at the start of the footer.
- In an AI conversation (`@question`, an AI command such as `@improve`, or a saved conversation reopened), ⌃V on the
  follow-up line opens clipboard history, as it does on the question line before the first answer, instead of pasting
  the latest copied item at once. The row you pick goes onto the follow-up line at the caret; Esc goes back to the line
  as it was, and the conversation stays.
- An AI answer that is nothing but a control tag (such as `<reasoning_effort>10</reasoning_effort>`) is no longer shown
  or inserted: the request is asked again once, of the same AI; a second such answer shows "No result", and `Space`
  tries again as after any failure. This holds for every AI and every conversation (`@question`, AI commands,
  `@reply`). Tags among words, an answer wrapped in a tag (`<answer>…</answer>`) and HTML are an answer as before.
- With the caret in the reply box under a long email (Gmail in Chrome, scrolled to its end), "Ask AI · with what's in
  front", `@reply` and `@agent` take the email from its start again, not only the part on screen: the part of the
  thread scrolled out of view is read too. An email too long to go whole keeps its start and its end next to the reply
  box, with "…" between them.

## 0.7.7 (2026-12-07)

### Added

- The start (Get Started on a fresh install) has four steps now, with a Permissions step after switching to
  AllInOneIME: a card with Accessibility (Required: reading the selected text for commands, putting results in its
  place, keeping a panel's keys from the app and placing the panel at the caret) and Notifications (Optional: a note
  when an agent or a script finishes). Each row shows a green checkmark once allowed, as you allow it, else a button:
  Allow shows macOS's prompt and opens Privacy & Security → Accessibility, Turn On asks for notifications (or opens
  Notifications in System Settings if you turned them down). Continue goes on to connecting an AI; it never goes on by
  itself, and an AI that is ready already doesn't skip it. What other features need (Automation for Terminal, Notes
  and Messages, Contacts, Reminders, the microphone) macOS still asks for the first time you use them.
- Voice input is back (trial), with two ways to talk: hold `fn` on its own for about half a second, speak, and let go;
  or press `fn` and `⌃` together and let go to talk without holding a key, then do that again to stop (it also stops by itself after 30 seconds without a new word recognized, and after 10 minutes in all even if others keep talking or a TV is on: what was heard goes in, nothing is sent; nothing heard at all ends like `Esc`; holding `fn` never stops on its own; set the 10 minutes under the switch in Settings → Typing, "Hands-free talking stops after": 1, 5, 10, 30 or 60 minutes, or 1 to 60 as `voiceLimitMinutes` in the config file). What was heard
  goes into the field or the draft. Speech is recognized on this Mac and never uploaded. It is off until you turn it on
  in Settings → Typing ("Hold fn to talk, release to stop", `voiceInputOn` in the config file; a config from an earlier
  version doesn't turn it on); the first use asks for the microphone. `Esc` cancels; with a command typed, ⏎ (or your
  action key) stops and runs it once the words are recognized. `fn` with another key or a click never starts it: a key,
  a click or the pointer moved before it starts, and a key or a click while you hold it, and nothing is recorded or put
  in; `fn` `⌃` with a third key (`fn` `⌃` `←`, or the other `⌃`) is the system's or the app's. While you talk hands-free,
  a click or leaving the field drops the recording, and any other key stops it and puts in what was recognized so far
  before the key does what it does (`⌃V` then opens clipboard history). Locking the screen or the Mac going to sleep drops
  a recording, held or hands-free, as leaving the field does. Starting again while the last one is still being
  recognized puts in what was recognized of it first. Neither way starts while clipboard history is open; with the `@`
  list open, the command highlighted takes the words. A quick tap of `fn` says "Hold fn to talk" only where macOS does nothing on `fn`, so a tap that switches
  the input source or opens Emoji & Symbols says nothing. It needs a keyboard with an `fn` key that macOS sees. If macOS
  has its own action for `fn` (System Settings → Keyboard), the switch's note and Troubleshoot… say to set what pressing
  `fn` does to "Do Nothing" (Troubleshoot… opens the Keyboard settings); where `fn` changed the input source, `⌃Space`
  does that then. If another app also listens for `fn` held or `fn` `⌃` (WeChat's voice input does by default), both
  record: the switch's note says to turn that app's shortcuts off.
- A text field picks its input language from what is around it (a trial): the text already before the caret, else the
  language you last typed in that conversation (Slack's channel, a browser tab, a chat: remembered by a salted hash of
  the window's title without its unread count and, where the window shows it apart (WhatsApp, Messages), the chat's
  name; never the title or the name; only where the title tells the conversation apart: a web page's, or one with the
  chat's name), else the last messages above the field in any app that shows them to Accessibility (Slack, browsers,
  Notion, WhatsApp, Messages, LINE …; WeChat shows none), without the times, dates and senders' names over them, else
  the app's starting input as before. It switches only before you type, shows the switch as a tap of `Shift` does, and
  never undoes your own `Shift` in that conversation. A browser's address bar or a search field is no conversation: only
  its own text tells. Never in password fields, password managers, terminals, remote desktops or fields that start in
  Code. Privacy → Learned… → Forget All forgets the conversations' languages, and so does Forget on This week's stats
  row there (it replaces the salt they are hashed with).
- In the Chinese input (full pinyin), letters that are no pinyin and an English word (`hello`, `github`, `kubectl`) have
  the word first, so `Space` puts it in; after an English word and a space with no Chinese just before it (`I `, not
  `这个 bug `), letters that are pinyin too (`can`, `he`, `long`) offer the English word first. An English word picked right after a Latin letter or a digit goes in after a
  space.
- WeChat starts in Chinese where Chinese is one of your input languages (it tells nothing of its chats, so nothing is
  remembered or read there); its own starting input in Settings, or the one learned there, comes first.
- The settings search's Change: … (and Settings → Common's field to say what to change) changes the magic key too:
  "use ~ as the magic key" or "把魔法键换成 #" shows its row, `Magic key: @ → ~`, and Apply sets it at once (the magic key
  card shows the new one), with Undo as for the other settings. It takes only the symbols Settings offers, `~` `!` `@`
  `#` `$` `%` `^` `&` `*` `+`; anything else, `|` too (a config file that has it keeps it), is refused, saying which ones
  work. In `config.json` it is `commandTrigger`.
- macOS Text Replacements come up among the candidates (#249). While you type Chinese (full pinyin, Shuangpin, Zhuyin,
  Wubi, and the English words among pinyin's candidates), letters that are a shortcut in System Settings > Keyboard >
  Text Replacements (in any case) offer its full text as a candidate: the second when they have candidates of their
  own (the first stays chosen), else the first. Pick it as any candidate (its number, a click, ↑↓ then ⏎ or Tab, Space
  while it's chosen): the whole text goes in, line breaks kept, and nothing is learned from it. Moved onto it (↓, or →
  in a row), a punctuation mark puts it in, then the mark, as with any candidate you move onto (`[` and `]`: see their entry). Nothing is
  replaced by itself: a space or a punctuation mark right after the shortcut does what it did. Only shortcuts of letters
  are offered. A change in System Settings shows from the next word, no restart. Settings → More Settings → Input and
  keys → Chinese → Text Replacements turns it off (`textReplacements`), and searching Settings for "Text Replacements"
  finds it. Snippets (`@sig`) stay as they are.
- Quick (速成, Simplified Cangjie, #234): Settings → Common → Chinese typing → Quick types each character with the first
  and last letters of its Cangjie code (`a` 日, `of` 你, `hi` 的, `x` 的, `z` 我; `ofhi` 你的 as a phrase) with Rime's own
  Quick (rime-quick and rime-cangjie's table, which come with the Chinese language pack, version 1.1.0: with an earlier
  pack, Settings → Common says the Chinese language pack needs an update, and Download gets it; pinyin types until
  then). It works as Wubi 86 does: the candidates are in the panel as every way's, the first row chosen, Space or a
  digit puts one in, a code with one candidate still waits for you, ← → move the caret in the code a letter at a time, and the panel's line shows the letters you typed (`of hi`),
  not Cangjie's radicals. `` ` `` then pinyin looks a character up; `'` ends a code, `;` is punctuation. Its dictionary
  is in Traditional characters: picking Quick when you never picked Characters sets them to Traditional (Hong Kong);
  Taiwan's and Simplified ones work too, converted. Removed candidates and a tap of Shift work as with Wubi; fuzzy
  pinyin, personal dictionaries, shape codes and English words don't apply to it, and the words it learns stay in
  Quick's own. Settings search finds it as quick, sucheng, jianyi, 速成 or 簡易; in `config.json`,
  `"pinyinScheme": "quick5"`.
- The Chinese language pack updates itself: when the app starts and when it checks for its own updates, a newer
  Chinese pack made for this version is downloaded and installed in the background, checked as a download is, and
  pinyin goes on with it without a restart; nothing is shown meanwhile, and a pack you removed is never downloaded.
  Turning off Check for updates automatically (Settings → About) turns it off too. If it fails three times in a row (it
  tries again at most every six hours), Settings → Common says the Chinese language pack needs an update, with Download.
  It asks `https://languages.allinoneime.com/packs.json` for the signed list of packs and downloads the pack from its
  GitHub release, with no install ID; the pack's Lua scripts run in the input method (README's Privacy says what that
  means).

### Changed

- Long lists in Settings collapse: Settings → AI's MCP Servers and Settings → Commands' Your Commands, Script
  Extensions and Plugins show all their rows up to 3; with 4 or more, the page starts with a short list and a row
  "Show all 12 servers ▸" (commands, extensions, plugins) under it, and "Show less ▴" folds it again. Collapsed, MCP
  Servers shows the servers checked (those the AI chat may use) and the other lists their first 3; a command from
  another Mac that awaits Allow, or one with a built-in command's name, always shows. A click, `Space` or `Return` on
  the row opens or folds the list; each page shows them folded again, nothing is saved. Searching Settings for one of
  these lists opens it. No new setting.
- Settings → Common shows the magic key right under the field to say what to change: the key in use drawn as one large
  Mac key with only its symbol on it, centered (`@`, or the one you picked), what it does ("Typed at the start of a
  line, it opens the commands") and an example such as `@` → command panel · e.g. `@translate`. The other symbols
  stay out of the way until you want them: click the key or Change (or press `Space` or `Return` on it) and the Mac
  keyboard's number row opens under it, inline and as wide as the card, its keys printed as on the keyboard (`~` over
  `` ` ``, `!` over `1` … `+` over `=`), the symbols it can be among them: `~` `!` `@` `#` `$` `%` `^` `&` `*` `+`
  (`!`, `$` and `^` are new; `|` isn't offered any more, but a config file that has it keeps it). `(`, `)` and `_` are
  there, dimmed: they can't be picked. Pick `!`, `$` or `^` and, typed anywhere but at the start, it gives `！`, `¥` or
  `……` as usual (`你好！`), as any magic key is the key it is there (see the magic key's own entry). The one in use is
  ringed and printed in the accent color
  and sits a little lower,
  `@` is marked default. Click a key to pick it: it presses down and is saved at once; its lower symbol is wiped away as
  its symbol slides to the middle and grows, then it flies up into the big key's place as the row closes, in about
  0.3 s. `Esc` (wherever the focus is on the card), Cancel or the big key again close the row with nothing changed. The
  keyboard focus goes to the row as it opens: `←` `→` move along it, over the dimmed keys, and `Space` or `Return`
  picks; VoiceOver reads the big key as a button ("Magic key, tilde") and the row as a group of radio buttons, the one
  in use selected, the dimmed ones "not available". With Reduce Motion the row and the new symbol simply fade. In
  `config.json` it is still `commandTrigger`. Commands and features keeps Translate to.
- While you hold fn to talk, the candidate box's status line starts with red sound bars instead of the 🎙
  emoji, moving with how loud you speak (still, with Reduce Motion), and says "Listening…"; once you let go, the bars
  stay low and gray while it says "Recognizing…". What you said shows once, in the input line on top, no longer a
  second time in the status line.
- Typing pinyin with the candidates in a row (the default), ← → move the caret in the pinyin, as macOS's own Pinyin
  does: with the first candidate chosen, ← moves the caret back a syllable (`zhe shi xi tong|` → `zhe shi xi| tong`), → one letter on (`xi t|o n g`), the candidates
  then for what is before it, and → moves it on; at the start ← does nothing. With the caret at the end, → goes on to the
  next candidate and ← back; on the first, ← moves the caret again. The caret isn't drawn while you choose among the
  candidates. Full pinyin, double pinyin and Zhuyin; in a column ← → still turn the page.
- ⌘← ⌘→ go to the start and the end of the pinyin being typed (they went to the app), as Home and End do.
- A click in the pinyin line of the candidate panel puts the caret between the letters clicked (after the last: at the
  end); the candidates follow it, and the app keeps the focus.
- Wubi 86 moves its caret as pinyin does: with the candidates in a row (the default) and the first one chosen, ← moves
  the caret back a letter of the code (`wqvb` → `wqv|b`), the candidates then for the letters before it, and → moves it
  on; at the start ← does nothing. With the caret at the end, → goes on to the next candidate and ← back; the caret
  isn't drawn while you choose among the candidates. Space or a digit picks for the letters before the caret, the rest
  still typed. ⌘← ⌘→ go to the code's start and end (they went to the app), and a click in the code's line in the
  candidate panel puts the caret between the letters clicked. In a column ← → still turn the page.
- ⌘← ⌘→ go to the start and end of the pinyin or code while you choose among the candidates too (⌘← only took the
  highlight back to the first candidate).
- In terminals and code editors a plugin's suggestion rows put in what its `insert.terminal` says (`"{arg}"`,
  `["{arg} {title}", "{arg}"]`), as `default` and `chat` do in their apps, while Insert is the source's own; a plugin
  without `terminal` still puts in `{match}` there, `null` still shows no rows, and a template that replaces the token
  is skipped in terminals, which don't tell their text (code editors that do tell it replace the token).
- Typing pinyin, the pinyin line shows what you typed in syllables wherever the caret is, as macOS's own Pinyin does:
  `zhe shi xi| tong pin yin` with the caret between two syllables, and the syllable the caret is inside letter by
  letter, `zhe shi xi t|o n g pin yin` (the part after the caret no longer runs together, `zhe shi xi t|ongpinyin`). ←
  goes to the syllable boundary before the caret (from inside a syllable to its start, from a boundary a syllable back)
  and → a letter on; ⌥← ⌥→ go a syllable at a time. A click in the line puts the caret between the letters clicked, as
  they are shown. Full pinyin, double pinyin and Zhuyin; Wubi 86's codes keep their letters.
- The magic key (`@`, or the one you picked) opens the commands only at the start: in an empty field, at the start of a
  line, or where nothing is known of what is before the caret (a terminal after a click, a field that tells nothing,
  with nothing typed there yet). Anywhere else it is the key it is, as where it isn't the magic key: after a word, a
  digit, a space, punctuation or Chinese, `@` is just text (`hello@`, `hi @`, `谢谢@张三`), and in Chinese input `!`, `$`
  and `^` give `！`, `¥` and `……` (`你好！`, `hello！`). With text selected it opens the commands for the selection, as
  before. Where the app doesn't tell what is before the caret (a terminal, WeChat), what you typed or AllInOneIME put in
  there last counts, a candidate clicked in the panel too. Settings → Common's magic key card says so: "Typed at the
  start of a line, it opens the commands."
- The menu bar panel is now a set of widgets side by side on one pane of glass: reminders as a to-do card with round
  check circles and how many at the top, the notes saved with `@note` on a yellow sticky note, this week's commands in
  big type with the change from last week and the days so far as a line, Claude tasks and background commands with their
  progress as rings, and autocomplete's switch. Clicking a row, ticking off a reminder, removing a row with a right-click
  or a two-finger swipe, Refresh and the notices work as before; a row swiped open stays inside its card, its text ending
  in "…", its Remove button beside it.
- In full pinyin and Shuangpin, `[` and `]` do the same with every highlighted candidate: when it is Chinese, they put in
  its first or last character alone (as rime-ice does with its own candidates), a Text Replacement in Chinese included;
  when it isn't (an English word among the candidates, rime-ice's own included, a Text Replacement in Latin letters),
  the candidate goes in, then the bracket (`【` `】`, or `[` `]` with English punctuation), as with any punctuation mark.
  An English word highlighted no longer swallows the key or puts in only its first or last letter, and with rime-ice's
  English punctuation (中英标点) on, the mark typed after an English word or a Text Replacement is no longer lost. In
  Microsoft, Sogou and Ziguang Shuangpin `;` is always the final it types (`ing`), an English word highlighted too, while
  `⇧;` stays punctuation. Wubi, Quick and Zhuyin keep what they did.
- Shape codes: the Cangjie table now comes with the Chinese language pack (version 1.1.0) instead of the app, as Quick's
  data does: what it is made from says GPL in its header, and the app carries no such file. With an earlier Chinese
  pack, Settings → Common says the Chinese language pack needs an update, and Download gets the new one; until then
  Cangjie leaves `` ` `` as rime-ice's, and Moqi, Xiaohe shape and Wubi 86 work as before.
- Chinese input: rime-ice's Lua scripts and its lunar database now come with the Chinese language pack (version 1.1.0)
  instead of the app, which carries nothing GPL any more: only its own two filters (the shape codes' and the removed
  candidates') stay, linked in beside the pack's scripts. With an earlier Chinese pack, pinyin, Shuangpin, the shape
  codes and removed candidates type as before (with a `rime_ice.custom.yaml` of your own too, even one that adds one of
  rime-ice's optional scripts such as `lua_filter@*cn_en_spacer`), the app putting a stand-in that does nothing in the
  place of each missing script, without the features of rime-ice's scripts until the new pack is there:
  dates and times (`rq`, `sj`, `xq`), the lunar date (`nl`, `N20250129`), the calculator (`cC1+2`), capitals (`R123`),
  Unicode (`U62fc`), `uuid`, pinned candidates, longer words first and the radicals' pinyin after `` ` ``.
- The disk image carries the GNU GPL v3's text that the LGPL-3.0 of the Zhuyin and Wubi data asks for
  (`LICENSE-GPL-3.0.txt`) in place of rime-ice's licence.
- WhatsApp, Signal, LINE and Lark/Feishu are chat apps now, as WeChat, Slack and Telegram are: Translate as You Type
  and `@reply` write casually there, each of `@reply`'s replies one short chat message; with text selected, `@` lists
  Reply first; and in LINE and Lark/Feishu a suggestion row puts in what it puts in in chat apps (`@github`'s link too).

### Fixed

- With suggestion rows showing, a key you type counts once in Slack and other apps: typing `CR-` after `CR` no longer
  asks the plugin for `CR--`, and the row you pick then goes in instead of nothing. Two quick presses of the same key
  (`--`) are still two.
- A suggestion row that can't put anything in says why in the log, never just "a row put in (0 characters)".
- An extension source's own daily check that fails (an ssh source without a key loaded: "Permission denied") is no
  longer logged as an error; its row in Settings still shows it, and Check Now still reports it.
- A field's language is no longer chosen from text that isn't a conversation's (with Finder in front, file and folder
  names switched it to English). The messages above a field are read only in a field you type text in, never in a
  search field, a name being renamed in a list or a toolbar's field; outside a web page, only what looks like a chat
  counts (several pieces of text in the field's own pane, no form's fields among them), so a note, a document or a mail
  you write keeps the app's last language.
- An OpenAI-compatible service that answers a streamed request with nothing, or with an error after the stream started
  but before any answer text, now gets the request again once without streaming. Before, the answer was empty. When the
  stream had nothing in it, or the error wasn't one of its `data:` events (a service that can't stream), that service
  and model are then asked without streaming until the app restarts: rewrites, translations and Test Connection work
  with it, and Test Connection says "(without streaming…)". After an error event, likely a passing one, the next
  request streams again. A service that answers a streamed request with one whole JSON answer (`application/json`) has
  it read as the answer. An error such a service sends partway is shown with its status and detail instead of being
  skipped, and errors name the provider in use: Test Connection with the Claude API, Gemini or an OpenAI-compatible
  service no longer says "Couldn't read the Bedrock response: no result".
- This Week (Settings → This Week, `@stats`, the picture and the menu bar panel's card) starts on the first day of the
  week your Mac is set to (System Settings → General → Language & Region), instead of always on Monday; the weekday
  names under the bars and in "through Friday" follow it. Every day already counted is kept and counted in its week.
- The menu bar panel: its header with the refresh button stays put while the cards scroll under it; it's never taller
  than the screen leaves room for above the Dock, and it drops down at its full height at once.
- `@agent` and `@reply` in Google Chrome no longer take the page around a reply box: with the caret in a message or
  reply box (a multi-line one), they take only the thread that box belongs to, its latest part, or, with too little
  above the box to be a thread (a new chat, a short email, a compose form), the box's own pane, leaving out what the
  page marks as another pane beside it (navigation, banner, sidebar, footer, the inbox beside an open email, lists of
  links such as other chats or folders). A reply box in a dialog takes the dialog, a box in a frame at most its frame;
  where that shows nothing, nothing is read, never the rest of the page. A one-line box, or a page with no structure to
  tell by and under 200 characters before the box, takes the visible page as before.
- With Traditional characters (Taiwan or Hong Kong) chosen under Characters, Wubi 86 and Xiaohe shape codes no longer
  empty the candidates: `` yu`qg `` lists 魚 with Wubi 86, as `` yu`da `` does with Xiaohe shape. (thanks [@zerolovesea](https://github.com/zerolovesea), #182)

## 0.7.6 (2026-11-28)

### Added

- Shape codes (辅助码): a tap of the right ⌥ after the pinyin works as `` ` ``, so `yu`, a tap of right ⌥, then `da`
  narrows the candidates as `` yu`da `` does. Only while pinyin is typed with Shape codes on: with nothing typed, or
  Shape codes off, the right ⌥ is as before. A press with another key (⌥1 picks a row) or modifier, the left ⌥, a
  ⌥-click or a hold (dictation) isn't a tap. The tap that types `` ` `` is the input method's alone: while
  pinyin is typed with Shape codes on, the app gets neither the press nor the release of the right ⌥ on its own (a key
  or click with it still carries ⌥; every other press of ⌥ reaches the app as before). With the action key set to Tap ⌥ the tap stays
  the action key; `` ` `` still works there and everywhere. No new setting.
- Wubi 86: Settings → Input → Chinese → Typing → Wubi 86 types Chinese by the characters' shapes (`g` 一, `gggg` 王,
  `wqvb` 你好) with Rime's own Wubi (rime-wubi, which the app carries). Its candidates are in the panel as every way's:
  the first row chosen, Space or a digit puts one in, and a code left with one candidate still waits for you (nothing
  goes in by itself at four codes). `z` then pinyin looks a character up and shows its code. Your characters
  (Simplified or Traditional), removed candidates and a tap of Shift (it puts in what is composed) work as with Zhuyin,
  punctuation as with pinyin; fuzzy pinyin, personal dictionaries, shape codes and English words don't apply to it,
  and the words it learns stay in Wubi's own. `@` commands, clipboard history and the AI's features work as with
  pinyin. Settings search finds it as wubi, 五笔 or 86; in `config.json`, `"pinyinScheme": "wubi86"`.

### Changed

- A fresh install opens the start even when macOS leaves adding the input source to you: the installer's last button, Get Started, opens it, and its first step says where to add AllInOneIME, with Open Keyboard Settings, and goes on by itself once it's added. An update whose input source isn't added still says how in the installer.
- Settings → AI: with a CLI chosen, the line at the right of the AI title no longer says every AI feature uses it; it says `@question` does and that what has to be fast may go to a faster AI, and the chosen CLI's rows under it say which. Autocomplete with a CLI chosen and no faster AI: its switch in Settings → Common, the input menu and the menu bar panel shows off and can't be turned on, the reason under it (your setting is kept for when there is one); with a faster AI, the input menu and the panel name its model, not the provider set before.
- In an app with No AI, or in a password field, an AI command typed by its name after the magic key (`@que` → `question`) is still listed, but dimmed, with why: "No AI in this app" or "No AI in a password field". ⏎, its number or a click on it only says so, and the list stays; Tab still writes the command, which is refused when run, as before.
- Settings → AI shows the current AI on one row again, as in 0.7.4: its logo, name and status, with **Change ▾** on the
  right and its own settings below. The other AIs' cards appear only while choosing: Change ▾ shows every AI as a card,
  by how it connects, the current one outlined; one click on a card chooses it and closes the cards, and Cancel or
  `Esc` closes them with nothing changed. Leaving the page and coming back shows it closed. Searching Settings for
  "Choose the AI" or another AI's name (`kiro`, `bedrock`) opens the cards at that card, as do the start's Use My Own
  AI… and the Troubleshoot banners' buttons for an AI not in use. The other CLIs' sign-ins are looked at only while
  choosing.
- Until the Mac has told that a field is no password field, commands no longer read the field, as in a password field:
  `@` doesn't take the selected text and `@reply` doesn't take the text around the cursor. That holds where the Mac can't
  tell (Accessibility not allowed, or no answer in time) and until it has answered: the Mac is now asked in the
  background as soon as a field gets the focus (once per field, never during secure input), so the answer is usually
  in before the first key and `@` takes the selected text as before; an `@` pressed before the answer is in starts
  without it (Esc and `@` again takes it). What you type after a command is still sent when you run it. An answer for the field you just left doesn't count for the next one, a field left or a key in another app starts unknown again, and a tap of Option that runs `@reply` (`actionKey` set to `"optionTap"`) follows the same rule as ⏎.
- New installs hide sensitive information from the AI by default: email addresses, phone numbers, payment card numbers, API keys and tokens, and IP addresses are replaced on the Mac with placeholders such as `[EMAIL_1]` before a request is sent, and the answer gets the real values back before it's shown or inserted. An existing install keeps its setting (off unless you turned it on): Settings → More Settings → Privacy → "Hide sensitive information before sending", `redaction.enabled` in the config.
- `→` follows one rule: on a list longer than a page it turns the page (`←` back), and on one page it gives the keys back, as before; in a list you narrow by typing (the `@` list after the magic key, clipboard history's filter), once you've typed something it puts what you typed in, exactly as typed, closes the list and gives the keys back to the app (`→` itself goes on to the app after the text; in a terminal it only closes the list). A command's own list (`@open`'s results, the recipients) still turns its pages with `→` and the wheel. So in clipboard history (`⌃V`) with a filter typed, `→` now puts the filter in as typed instead of turning the filtered rows' page or only hiding them, as it puts `@abc` in after the magic key; `↓` `↑` past the page's end show the other rows, and the footer says `→ types the filter`.
- Settings → Common → Chinese typing now offers four ways: Full pinyin, Shuangpin, Zhuyin and Wubi 86. With Shuangpin
  chosen, the Shuangpin scheme row right below it picks the scheme (Xiaohe, Ziranma, Microsoft, Sogou, Zhineng ABC,
  Pinyin Jiajia or Ziguang); it is hidden otherwise. Choosing Shuangpin again picks the scheme you used last (Xiaohe
  the first time). The saved setting is the same `pinyinScheme` as before, and Settings search still finds each scheme
  by name (xiaohe, 小鹤, ziranma, 自然码…).

### Fixed

- What you're typing (pinyin not yet picked, the text typed in the `@` list, a command you haven't run) no longer
  follows the focus into another field of the same page or window when the focus moves there without a click (the page
  moves it, or another program does, as in Chrome): it is dropped as a click drops it, nothing of it put in, and the
  panel goes, so `Space` or `⏎` no longer puts it into that other field. Where macOS can't tell the fields apart
  (WeChat, Accessibility not allowed) nothing changes.
- A draft kept when the focus is lost (`⌘Tab` and back) now comes back in WeChat too: its Accessibility tells no field, so the draft was dropped as you left; it now stays for the chat box and shows again when you return to it (a key typed in another app, another input source, a locked screen or ten minutes still drop it).
- A draft kept when the focus is lost (`⌘Tab` and back) no longer shows again in another field where the Mac can't tell which field has the focus (Accessibility not allowed, a web page whose focus isn't on a text field): it is dropped as you come back. In WeChat, which never tells its field, it still comes back, with Accessibility allowed. A `@reply` draft run with a tap of Option (`actionKey` set to `"optionTap"`) is no longer dropped when you let go of `⌘` after `⌘Tab` back to it.
- In Obsidian (and other Electron apps), a draft kept when you switch apps (`⌘Tab` to another app and back) shows again when you come back: Obsidian tells Accessibility nothing of its fields until an assistive app asks, so the draft was dropped; with Accessibility allowed the input method now asks, and the draft comes back in the field it was typed in (another field of the app, a key typed elsewhere, another input source, a locked screen or ten minutes still drop it).
- In WeChat, `@` (or the magic key you set, such as `~`) with text selected takes the selection, as in other apps,
  and Esc leaves the selected text as it is: WeChat's Accessibility tells no field, so the Mac can never say whether
  it is a password field, and the key listed only the commands and replaced the selected text. The key itself no
  longer reaches WeChat either, which typed it over the selection (`~` in place of `hello`): the selected text stays
  as it is, the cursor right after it, and the command still works on it. The result you pick then replaces the
  selected text: with Accessibility allowed, WeChat is made to select it again (as `⇧←` does) and the result goes in
  its place; before, it went in after it (`hello wroldHello, world.`). With secure input on, or in a field the Mac
  tells is a password field, the selection is still not read.
- In Obsidian (and other Electron apps), a snippet or another command on selected text no longer deletes the text: `~bold` on a selected `hello` left `****` in its place. With Accessibility allowed the selection is now read there (the panel says "On the selection" and the result is `**hello**`), and where it still can't be read the result goes in after the selected text, nothing of it removed.
- In Chinese mode, `.` `,` and `:` read only the character before the caret to tell whether they follow a digit, no
  longer the text around it: in a slow page (a busy web app, an Electron app) these keys no longer wait on it for many
  reads.
- Clipboard history reads its file off the main thread at launch, so a long history no longer holds up typing; a copy
  made while it is read is kept above the older ones, and the file is never written with only part of the list.
- Suggestions show no rows and look nothing up in password managers (1Password, Bitwarden and others), as autocomplete
  and learning already leave them alone. Keys received there before its field is activated no longer learn words, show
  suggestions or start autocomplete, and when a field is later identified as a password field its suggestion rows
  disappear and the typed suggestion token is forgotten.
- `@open`: after Tab goes into a folder, ⏎ without moving the highlight opens the folder itself, listed first above
  what is in it. A script or program (a `.command`, `.tool`, `.sh` or `.terminal` file, or one with an execute bit) is
  shown in Finder instead of run, and its row says "Show in Finder". File names with control or bidi characters show
  without them.
- `@open` shows Finder aliases to scripts and executable files in Finder instead of opening what they point to.
- `@open` lists app bundles ending in `.APP` or `.App` as apps, not folders.
- After using Tab to enter an `@open` folder and pressing Esc, typing that path again lists its contents first.
- An `@open` folder named like a script, such as `foo.command`, now opens as its row says.
- `@open` recognizes web addresses with uppercase `LOCALHOST` and opens them in the browser.
- VoiceOver reads the candidate box: a list of its rows ("1 你好"), the highlighted one selected, its status and footer,
  and says the highlighted row once as ↑↓ move it or results stream in. With Increase contrast the footer is drawn in
  the label color too, as the comments are.
- The candidate box could stay hidden after waking the Mac (closing and opening the lid) or a display change: it is
  checked and brought back again after each wake or display change, and a caret remembered on a display that is gone
  is no longer used to place it.
- `@agent`, `@imessage`, `@note` and `@open` no longer hang when what they ask doesn't answer: Terminal, Messages and
  Notes get 30 seconds (a Terminal tab with a long scrollback is read whole), the Contacts prompt a minute (left
  unanswered, `@imessage` goes on without the address book and asks again the next time), and the Spotlight search
  behind `@open` is stopped at the search's time limit even when it ignores the request to stop. Unpacking a language
  pack stops after 5 minutes, and a step of an update or of the installer that hangs is stopped, instead of waiting
  forever.
- The input menu's Translate to → Add or Reorder Languages… opens Settings → Common at Translate to; it opened Settings → AI, which no longer has that row.
- The start's step 2 no longer offers Sign in with Google, which AllInOneIME Cloud doesn't have yet: Sign in / Sign up with Email is its default button. "Already have your own AI?" is one button, Use My Own AI…, which opens Settings → AI with the AIs' cards shown, and once the AI chosen there can answer (a CLI signed in, an API key added, Apple Intelligence, an AWS profile), the start goes on to trying one @ by itself, not only after signing in to AllInOneIME Cloud.
- Typing no longer stalls in an app that is slow to answer: the first key in a field no longer waits for macOS to say
  whether it is a password field (suggestions show once it has said, none until then), and the candidate box and
  autocomplete's gray text show at once and move to the caret when the app tells where it is.
- `⌃V` opens clipboard history at once: an image copied just before is no longer waited for, its row with its thumbnail
  comes in as soon as it is ready; the history is written to disk without holding up typing.
- Typing no longer stalls while a result being typed out stops, while iCloud sync moves keys or writes the config, or
  on the first key that offers English words among the pinyin candidates; a keyboard layout set for a language is no
  longer looked up again with every key.
- Coming back to the start window, and opening Settings (also on an AI's card or a key's field: the start's "Use My
  Own AI…", the Doctor's, the Assistant's), no longer read `config.json` while your keys wait: it is read in the
  background, as it is when something else changes it while Settings is open.
- ⌘C, ⌘V, ⌘X, ⌘A and ⌘Z work in the text field of the start window's step 3 before Settings has ever been opened.
- An API key removed in Settings right after the input method starts, with "API keys and passwords" sync turned off,
  no longer comes back from iCloud Keychain a moment later (the copy-back that was still waiting to run leaves it out,
  also when iCloud Keychain couldn't be listed the first time and it runs again later, for a key removed or saved in
  between too).
- Turning "API keys and passwords" sync off takes effect at once, also while a sync is still running: a key saved or
  removed (Remove…) right after stays on this Mac, never written into or deleted from iCloud Keychain (your other Macs
  keep theirs), and a key removed while the keys are being copied back from iCloud Keychain is no longer copied back.
  Turned off while the keys are still moving into iCloud Keychain, the move stops: the keys not moved yet stay on this
  Mac.
- `@agent` (and continuing a conversation in Terminal): when Terminal doesn't answer in time whether its new window is
  ready, the command is opened with Terminal directly instead of being dropped with nothing run.
- With a CLI chosen as the AI, the autocomplete switch in the input menu and the menu bar panel names the fast fallback
  you just changed to at once, not the one before; and a slow earlier look (a keychain item slow to answer) no longer
  replaces the newer answer, not even after you changed back to the same fallback. Until the new fallback has been
  checked (a key for it, Apple Intelligence available), the switch is shown off and can't be turned on.
- With a CLI chosen and autocomplete off, no API key is read at launch or when the input menu opens (only whether one is
  saved): macOS no longer asks for the login password there after an update.
- Settings no longer shows a saved API key as set, or its provider as the fast fallback, when the Base URL now points at
  another host than the one the key was saved for: requests already refused to send it there. The Settings Assistant,
  Check for problems, iCloud sync and `--status` count it the same way.
- Leaving a text field (another field, another app) just after a click stopped an answer being typed out (Type results
  out) no longer puts the rest of the answer into the field you left: a typo still there is taken out, and nothing more
  is typed. The same when the app cancels what is being typed at that moment.
- Clipboard history (⌃V): when a copy comes in while the panel is open (an image that took a moment to keep) and the
  page shown moves down to keep your row on it, a click on a row puts that row in, not the one above it that isn't shown.
- Clipboard history: an image pushed out at once by the limit (older than everything kept) no longer leaves its picture
  and thumbnail files on disk.
- Keys typed while an answer being typed out stops are no longer followed by a marked space left in Chrome, Slack, VS
  Code and other Chromium apps until the next key.
- The first English word learned after launch no longer reads the 2.4 MB word list while your keys wait: it is read in
  the background at launch.
- What you're typing is no longer lost, or typed into the field, when the field loses the focus without a click (a
  notification or a dialog takes it, `⌘Tab`, the page moves it): the panel hides and the draft is kept for that field
  (pinyin not yet picked, the text typed in the `@` list, a command you haven't run), the same in every app. Back in
  the field, the panel and the draft are there again as they were and you go on typing (`⏎`, `Space` as before);
  another field taking the focus instead drops it and starts clean, but merely switching to another app doesn't: in
  apps with no text field (Calculator, Finder) it stays kept until a field there takes the focus or you type there.
  It comes back only in the field it was typed in,
  told through macOS Accessibility: where the field can't be told again (Accessibility not allowed, a page that
  doesn't tell its fields apart) it is dropped as you leave, never shown in another field, and never in a password
  field. It is also dropped by a key pressed before it shows again (`Shift`, `Caps Lock` and the action key too: they
  act on nothing of it), when another input source is selected, when the screen locks or the Mac sleeps, and after
  ten minutes. A click still leaves as before; `@note` still goes in as typed. Before, `@q` was typed into the field in some
  apps and lost in others (Chrome, Electron apps, Safari), and pinyin was dropped everywhere. The system's "input source changed" signal that comes with an app switch no longer throws a draft away while AllInOneIME is still the selected input source.
- While macOS doesn't list AllInOneIME's input source yet (right after an install, or the update that moved it to its
  new identity), starting it, coming back to its Settings window or switching to it in a text field no longer freezes
  typing and Settings for up to 2 seconds: whether it's added is looked at in the background, and Settings → About
  shows the step to add it once that look answers.
- Pinyin starts when two programs set up Rime's folder at the same moment (on a first install, for example, the
  installer's registration and the input method macOS starts for it): one of them could fail to start Rime, and pinyin
  stayed off until the input method restarted. Within the input method Rime starts one caller at a time. The Rime logs
  folder keeps `rime-start-<pid>.txt`, the steps of each running process's start (one file a process, so two starting
  at once never write over each other), so that a crash in one shows where it stopped (the next start says so in the
  log).
- Settings no longer goes back to older values when the config file changes twice in quick succession, or when a
  switch is flipped while Settings is reading the file again: what was saved last stays shown.
- With a config file that can't be read, searching Settings for an AI (`kiro`) or a pointer from the start or the
  Doctor no longer opens Settings → AI's choices on a disabled page whose Cancel and `Esc` don't work.
- In WeChat for Mac, typing Chinese no longer leaves the first pinyin letter in the message box: `ceshi` and `Space`
  put in 测试, not c测试 (GitHub #193, #197).
- The start guide's last step opens the @ list again: the magic key shown in its field, and an example clicked, are
  typed into the field as keys, so AllInOneIME sees them as it sees your typing; an example clicked while the @ list is
  open replaces what was typed there instead of going on after it, and the keys come out right on keyboard layouts
  other than U.S.; Return there no longer closes the guide (Done is a click) (#198).
- The `@` list works right in Slack's empty message field. Slack tells an empty field as one line break, all of it
  selected, and `@` took that for selected text: `@3*7` listed what to do with "the selection" instead of `= 21`, and
  Esc after `@tr` put nothing in the field. A selection of nothing but spaces, tabs and line breaks is now no selection,
  in every app; one with anything else in it is worked on as before.
- With Accessibility not allowed, ⏎ that puts a command's result in place of the selected text, or after it (a result
  that starts with the selected text, such as a reply below it), in WeChat, Slack or another Chromium app no longer
  reaches the app: WeChat and Slack sent the message (with Type results out on, before the result was typed, the
  selected text unchanged). The result goes in as before (with Type results out on, typed in place of the selection;
  in WeChat, after it), and `Esc` still leaves the selected text as it is.
- An app whose field puts a command's result after the selected text instead of in its place is now learned: the
  selection isn't used there any more, and Settings → Privacy → Learned… lists it ("Selection not used in …"). Before,
  no app was learned, and the result went in after the selected text each time. WeChat is never learned.
- In WeChat, a click in the field, `Esc`, another key or leaving the field while a result waits for WeChat to select
  the text again gives the result up: nothing is put in or typed out, and the selected text stays. A snippet's
  `{cursor}` there puts the cursor in its place once the result is in; it stayed at the end.
- `@open` opens documents on exFAT and FAT drives and on server shares: those volumes show every file as executable,
  and ⏎ only showed a PDF or a text file there in Finder. A program there (a file with no extension, which Terminal
  would run) and a script are still shown in Finder.
- Settings → AI: **Save and Use** in the key sheet (as when the Assistant asks for another AI's key) now closes
  the AI choices, as clicking a card does, so Test Connection's result shows under the AI now in use; the choices
  stayed open and hid it.
- After a fresh install whose input source you have to add yourself, the installer's last dialog says where again
  (System Settings → Keyboard → Text Input → Input Sources → Edit… → + → English → AllInOneIME → Add), so Done no
  longer leaves you without the steps; Get Started still takes you there. The start guide's last step types the magic
  key into its field also when the step comes up behind Settings (after Use My Own AI…): once you are back in the
  guide. Without Accessibility, which typing for you there needs, an example clicked is put into the field instead of
  leaving it empty, and the step says to type `@` yourself or allow Accessibility.

## 0.7.5 (2026-11-25)

### Added

- Settings → AI → **MCP Servers** (with Claude Code, Codex or Kiro CLI as the AI): the MCP servers in that CLI's own config are listed, none checked at first. Check one and the AI chat may use its read-only tools (search, read), never one that sends, writes or changes anything; only checked servers start, and a question with text you didn't type gets none. Saved as `sessionMCP` in the config, this Mac's own.

- A question about a screenshot: ⌃V in `@question`, after one @'s text (Ask AI goes first) or while typing a follow-up attaches it, and the image itself (made smaller) goes with its text to an AI that can see images (the Claude API, Gemini, OpenAI, Bedrock's Claude and Nova, Claude Code, Codex, Antigravity, Kiro CLI); others get its text as before. A screenshot without text can be asked about when the AI sees images.
- Each row of the list after the magic key is numbered (1, 2 …), and ⌥ with the number does it: ⌥1 the first row shown, ⌥2 the second, and so on (as a click on the row, or ⏎ on it); the key hints at the bottom say it once ("⌥+number pick"), and the numbers go with Show key hints. It goes by the key, whatever your keyboard layout types with ⌥ (¡, ™ …), and only while the list is up: elsewhere ⌥ and a digit type as before. Digits alone are still text there (`@3*7+2`, `@base64`) or pick a pinyin word, whatever the magic key; after scrolling, ⌥1 is the top row shown. On Windows, Alt+1 ….
- Settings → More Settings → Interface and sync → **Show key hints**: turn it off and the candidate box leaves out the keys explained at its bottom (⏎ inserts, Esc cancels…) and "Space picks a word" after the pinyin line, a smaller box once you know them. What is going on ("… is writing"), the page and the time a result took still show, and so do the rows' own keys. On by default; `"keyHints": false` in the config, synced through iCloud with the other settings.

- Shape codes (辅助码) for pinyin: in Settings → Common, under Shape codes (below Characters), pick Moqi (墨奇码),
  Xiaohe shape (鹤形), Wubi 86 or Cangjie (Off by default). Then type the pinyin, `` ` `` and the first one or two
  letters of a character's shape code to list only the candidates with it (`` yu`da `` → 鱼 with Moqi); words with the
  character stay, those it starts first. Picking puts in the candidate alone; Backspace takes back the letters, then the `` ` ``. Full pinyin and
  every Shuangpin scheme, not Zhuyin. While it is on, `` ` `` is the shape codes' instead of rime-ice's radical lookup.
  The filter and its tables come with the app (HowcanoeWang/rime-lua-aux-code); nothing is downloaded. Config:
  `shapeCode`.

### Changed

- A fresh install no longer tells you to type `@improve`: the installer's last button opens a short start, once, that ends with trying one @. Switch to AllInOneIME (it goes on by itself when you have), connect an AI (sign in to AllInOneIME Cloud, or Later; your own AI is one click away on Settings → AI), then type after the magic key in a field there, or tap one of the examples (a sum, a time, an app), and pick what to do. Done, Skip or closing it ends it for good; an update opens Settings as before. The installer's text says the same: after @, type anything and pick.

- Settings → AI shows every AI as a card, always: one click changes the AI, with no Change ▾ to open and no Cancel. The one in use is outlined and says In use; the others' status is in gray (most aren't set up on a new Mac, which isn't an error); the AI in use still turns orange when it can't answer. Each CLI's sign-in is looked at as the page shows, as last found unless that's older than a minute (signed in: until AllInOneIME quits); never at launch or while you type.

- Settings opens on **Common**, with the settings most people need: the input languages, Chinese typing and Characters, Switch input language, the candidate layout, the magic key, Translate to, Clipboard history and Autocomplete, and at the top a field to say what to change (⏎ asks the AI, as the search's Change: … does). The rest is in **More Settings**, in five groups, each a short page of its own with a back button: Input and keys (fuzzy pinyin, personal dictionaries, removed candidates, your English words, Code, the action key), Suggestions, Privacy, Interface and sync (Show in Menu Bar, the interface language, Show key hints, Sync through iCloud) and Advanced. The sidebar is Common, AI, This Week, Commands, More Settings and About; General and Input are gone. Every setting works and is saved as before, the search finds each where it is now, and the texts that named a page name the new one.

- Where an `@question` conversation can go on is picked with ⌥1, ⌥2 … (Alt+1 … on Windows), as the list's rows are: ⌘1 … reached an app's own menus first in some apps (a browser's first tab). The choices are numbered (1, 2 …) and the footer says "⌥+number continue". ⌘⏎ still shows the choices.

- What you're typing (pinyin, a command such as `@improve …` or `@question …`, an `@note`, Code's word) shows only on the top line of the candidate box, with its cursor, in every app, as Squirrel's `inline_preedit: false` does; nothing is shown in the text field until you pick, insert or run it. The candidate box sits at the cursor.

- Japanese is its own language: a selected or pasted text with kana in it (`東京駅で待ってます`, `ありがとう`) is no longer taken for Chinese or English. `@translate` translates it into your languages, Chinese and English included (before, a Chinese user's `@translate` never gave Chinese); `@improve` rewrites it in Japanese (before, it came back in Chinese); one @ on it puts Translate first; the line under the command says so (`translate to English, Chinese`). Kanji alone still count as Chinese.
- One @ tells questions better: `@过几天再说`, `@没过几天就忘了`, `@我几乎忘了`, `@没什么`, `@哪怕下雨也去` are no longer taken for questions (Improve first, not Ask AI), and `@what's the capital of Peru`, `@how's it going`, `@did you see my email` are, without a `?`, and so are `@你学过几年中文` and `@你去过几次北京`.
- Korean pasted on several lines into a command (⌘V, ⌃V) gets a space between the lines, as English does; Chinese and Japanese lines are still joined without one. The same for a screenshot's message lines in `@reply`.
- The wheel or the trackpad over the candidate panel turns the page in every list shown a page at a time: pinyin's candidates, a command's list (`@open`'s results, `@tasks`, a script extension's rows, `@imessage`'s recipients), as ← → or Page Up/Down do; one page per turn of the wheel. The command list, one @, clipboard history and suggestions still move a row.
- Settings is lighter, and the options of the AI commands are in one place. Settings → AI shows the AI first (as in 0.7.4), then **AI Commands**: `@improve`'s rewrite styles, "@improve also translates" and the jargon list, `@translate`'s languages (Translate to), and `@question`'s: where a conversation continues, and "Remember recent questions" with Forget; then Model Settings. They moved there from General and Commands, and the recent questions from Privacy: they're in that one place now, and the settings search finds each of them there. Commands keeps your commands, `@agent`, `@note`, plugins and script extensions. The config keys are as before.
- Sync through iCloud's ⋯ menu has one **Remove from iCloud…**, which takes everything synced out of iCloud (your settings, custom commands and jargon list, learned words, hidden words and recent questions) after a confirmation that lists it; Remove Hidden Words from iCloud… and Remove Recent Questions from iCloud… are gone.
- "Use the selected text" has no switch any more: the input method learns it per app, as it learns the apps that can't take a typo back. An app whose field doesn't take a command's result in place of the selection (the selected text still there afterwards, the result not) is remembered on this Mac, and the selection isn't used there again; Settings → Privacy → Learned… lists it ("Selection not used in …"), with Forget. `"useSelection": false` in the config still turns it off everywhere, and Settings → Advanced then shows it with Restore Default.
- In a password manager (1Password, Bitwarden, Apple's Passwords, Keychain Access, KeePassXC …; on Windows by their programs), commands treat every field as a terminal's, whatever the field says of itself: "@" never reads the selection (the command starts with nothing selected, as in a terminal), and nothing of the field is read to be sent anywhere: not the text around the cursor (`@reply`), nor a web page. Before, in a field there that wasn't a password field (a note, say), a paragraph selected and `@improve` sent that paragraph to the AI. What you type or paste after a command is sent as before (`@translate hello`, `@question …`), and the commands stay available. Typing is as it was; autocomplete and learning English words stay off there, as before. Nothing changes elsewhere, nor in password fields.
- The longest help texts in Settings are one short sentence each: the pinyin typing schemes, Characters, clipboard history (and why it isn't recording), Suggestions' Insert, the note under a CLI chosen as the AI, personal dictionaries, English words and learning them, what `@agent` and `@reply` take from Chrome, `@question`'s Continue a conversation in, Hindi, Apple's on-device model, script extensions, extension sources, API keys through iCloud Keychain, and the Accessibility warning on Privacy (Troubleshoot… still lists what doesn't work without Accessibility).
- `@search` and `@read`, off for several releases, are deleted, with Settings' web search key: a web address typed after the magic key still opens through `@open`. A Brave Search key saved for `@search` is left in the keychain as it is, and `BRAVE_API_KEY` is no longer read. Your own command may now be named `search` or `read`.
- `@py` is no longer built in. To keep it, add it in Settings → Commands → Your Commands → Add Command… → Start from an Example → `@py`: your own command, working as before (inside other commands' text too, not offered without `python3`); an error shows Python's last line, without "(line N)". Until then `@py` is text, and your own command may be named `py`. In your own run commands' text, "@" no longer opens the command list: nothing in it ran anyway.
- AllInOneIME Cloud gives 200 free requests a day (was 20); the installer and Settings → AI say so.
- The website's privacy policy now says, as the README does, that Autocomplete (off by default) sends the text around the caret at a pause, and that Settings sends what you type into the search's Change: … or Troubleshoot's question; the site's home page says 200 free requests a day.

### Fixed

- Leaving a text field while pinyin is still being typed leaves nothing of it there, in every app: clicking anywhere (into another field, elsewhere in the same field, another app), switching apps, or closing the window or tab drops the pinyin not yet picked, and the candidate box goes. Before, the first candidate went in, and Brave, Chrome, Slack and other Chromium apps, and single-line fields, put the pinyin in as shown ("ni hao") themselves (GitHub #116, #115). A click also drops a command being written (`@improve …`), nothing of it put in.

- In an `@question` conversation, Space with nothing typed no longer inserts the answer and ends the conversation: with the line empty, Space and ⏎ do nothing, and only ⇧⏎ (or the answer's digit, or a click) inserts. Esc closes the panel at any round and leaves nothing in the field, even with a question half typed, instead of going back a round; the conversation stays in the recent questions.

- In an `@question` conversation, typing while the first answer is still coming in starts the next question, as from the second answer on: the answer goes on, the pinyin is typed on the "question 2" line, and ⏎ asks it once the answer is in. It used to cancel the answer and add what you typed to the first question.

- In Chinese pinyin mode, typing `.`, `,` or `:` immediately after an ASCII digit keeps it ASCII: `3.14`, `10:30` and `1,000` type as shown. A click, caret move, selection or paste ends that digit context when the field cannot be read.

- Autocomplete no longer suggests from text that's gone: in a field its app cleared (a chat app's, once your message was sent), what you typed before stood in for the field's text, so the next suggestion went on from the message already sent. An empty field now reads as empty. In Chrome, Brave, Slack and other Chromium apps, autocomplete now reads the text before the caret instead of going by what was typed since the field took the focus.

- Amazon Bedrock answers again with an AWS profile outside the US (Ireland, Frankfurt, Tokyo, Sydney, Mumbai …): the default model and the suggested ones are US inference profiles (`us.…`), which Bedrock refuses in another region, so every request failed with "The provided model identifier is invalid." A model ID that starts with a geography's prefix (`us.`, `eu.`, `jp.`, `au.`, `in.`, `apac.`) now goes out with the prefix of the region it is sent to (the Region in Settings → AI, else the profile's): `us.anthropic.claude-haiku-4-5-20251001-v1:0` is sent to `eu-west-1` as `eu.anthropic.…` and to `ap-northeast-1` as `jp.anthropic.…`. Your text stays in your region's geography: the ID is never changed to `global.`. Settings → AI says under the model which ID is sent when it isn't the one set; `modelId` in the config stays as you set it. Where Bedrock still doesn't have the model in that region (São Paulo, say, or a model without that geography's profile), the error names the model and the region and says to choose another model or region in Settings → AI.

- A command you haven't run is no longer typed into the app as it is: in Slack, Teams, Discord or Messages, ⌘⏎ (send) on `@question what is rust` typed `@question what is rust` into the field and sent it. ⌘⏎ now runs the command, as ⏎ does (on `@note` it saves the note). Leaving the text field, the app ending what you're typing (a click elsewhere in it), a password field taking over or another ⌘ shortcut (⌘A, ⌘S …) drops the command, nothing typed in, and the shortcut goes on to the app; ⌘V pastes into it in every app (terminals and Notes pasted into the app instead); ⌘← ⌘→ move in its text, pinyin you're typing picked first. It's the same with Chinese text (where ⌘⏎ went on to the app and the command stayed). A command that has run (results up or still coming in) no longer goes into the field as typed when you leave it: it stops and the panel goes. ⇧⏎ still inserts a command as typed, and `@note` keeps what you wrote, as before.

- The candidate box is never taller than the screen: a long list (`@improve` on a pasted paragraph, seven rows of a few lines each) went off the bottom of a small screen, its last rows and its footer with it. Its rows now scroll between the title and the footer, which stay in view, and ↑↓ (or the wheel) brings the highlighted row into view; a list that fits looks as before.

- Clipboard history no longer keeps what you copy in a password manager: Keychain Access's Copy Password, and Bitwarden's, Enpass's and others' that don't mark the copy as concealed, were kept as plain text in the history's file and shown by ⌃V. A copy found while a password manager (1Password, Bitwarden, Apple's Passwords, Keychain Access …) is the app in front, or was at the check a second before, isn't kept.

- Clipboard history no longer loses everything when one entry in its file can't be read: the history was emptied, and the next copy deleted every image kept. Entries that can't be read are skipped and the rest kept; the file as it was is kept aside beside it (`clipboard-history-unreadable-….json`) instead of written over, with every image it had, until Clear History.

- The candidate box, when it stops showing, is now put back on every desktop (Space), not only ordered in again; its log line says whether it was on the current desktop, for GitHub #61, which we couldn't reproduce.

- With Caps Lock as the switch key, a press of it switches the input language again in Brave's web page fields: the page handed the press over a second time, which switched straight back, so a field that started in English stayed in English (the address bar was fine).
  It also holds when the Mac is busy and the press reaches the input method late (50 ms or more): the page's second copy of it no longer switches back.

- With a CLI chosen as the AI (Claude Code, Codex, Antigravity, Kiro CLI), autocomplete goes by the faster AI the note under the CLI names: with no faster AI it's off, as that note says, and no longer reads the text field at each pause and asks; with Apple Intelligence as the faster AI it waits Apple Intelligence's shorter pause.

- An `@question` asked while iCloud sync merged the recent questions could be missing from them afterwards: the merge wrote the list it had read over the one with the new question. The two now take turns, and the merge keeps what was asked meanwhile.

- The first text field after AllInOneIME starts (after a login or an update) no longer freezes while your login shell starts: with a `.zshrc` that takes seconds, focusing the field and every key typed then waited for it (up to 10 seconds for a shell that hangs). Until the shell has answered, the input method looks for programs on the standard PATH, then looks again on your shell's: the `@question` hand-off's agents and Settings → Commands → `@agent` show what is installed a moment later, and `@agent` or a `terminal` command started meanwhile still runs with your shell's PATH.

- An update no longer leaves a crash report behind when it quits AllInOneIME while Rime is still compiling its dictionaries (after a language pack, a personal dictionary change, or right after a start): the input method now waits for Rime to finish before it quits, and logs how long it waited.

- An AI result that starts and ends with a quotation mark but has more than one quotation in it keeps its marks: `“我不去，”他说，“你自己去吧。”` and `"Yes," he said, "I will."` from `@improve` or `@translate` lost their first and last marks. A result wrapped in one pair of quotes still has them taken off (‘…’ too now), whatever apostrophes it has (`'I'm ready.'`).

- In a script extension's second step, ↑↓, Tab, Page Up/Down and ← → no longer stop on a list's rows of information (`"valid": false`), where ⏎ did nothing; they skip them, as the list does while you type.

- The clipboard history filter finds ü typed as `v` (`lvse` finds 绿色, `lu` still does) and full-width letters and digits by their usual forms (`12345` finds 订单１２３４５).

- In `@note` with pasted lines, the caret and the pinyin being typed show where they are when you move back before a line break; they showed two characters later for each line break after the caret.

- Snippet placeholders written with Chinese punctuation work: `{名字？}` is a blank and `{date：MM月dd日}` a date, like `{名字?}` and `{date:MM月dd日}`; before, they were inserted as written.

- Translate as You Type: the words picked show on the candidate box's input line under the 「中 → 英」 chip. Since what
  is typed is no longer shown in the field, the draft was shown nowhere once its pinyin was picked.

- `@translate` with no language to translate into says ⏎ opens Settings → Common, where "Translate to" is now (it said AI).

- After the magic key, a row moved to with ↓ while the input method was still reading the selected text stays
  highlighted when nothing turns out to be selected; it went back to the first row.

- Translate as You Type: after ⏎, the candidate box says "Translating…" under the 「中 → 英」 chip, with the draft on its
  input line, until the translation goes in, as other commands show their wait; its footer says ⇧⏎ inserts the draft as
  typed and Esc stops, the draft kept. Nothing showed meanwhile.

- After the magic key, apps and files no longer fail to show when Spotlight stops answering: their last-used dates are
  waited for a moment at most, and without them the list is ranked as if Spotlight knew none.

## 0.7.4 (2026-11-14)

### Added

- The input language can switch on Caps Lock instead of Shift: Settings → Input → Switch input language, Tap Shift (the default, as before) or Caps Lock (`switchKey` in the config, synced through iCloud with the other settings). With Caps Lock chosen, each press of it on its own does what a tap of Shift does, the same switch, notice and per-field memory, and what you're typing is handled as Shift handles it; the input method turns the lock off again at once, so capitals never stay on and the light goes off. Caps Lock then no longer locks capitals: type them with Shift. A tap of Shift switches nothing then, and holding Shift still turns Translate as You Type on or off. Caps Lock with another modifier held, in password fields and under secure input is left to macOS. Settings, the input menu and Code's description name the key chosen. AllInOneIME stays listed under English in Input Sources.
- `@question` can be answered by a session of its own: Claude Code, Codex, Antigravity (Google Antigravity's CLI, `agy`) or Kiro CLI chosen in Settings → AI (`questionBackend`, this Mac's own, never synced; see Changed). A session is one long-running Claude Code, Codex (`codex app-server`), Antigravity (`agy acp`, on its fast model: the first words in about 2 seconds) or Kiro CLI the input method keeps, in its own folder under `~/Library/Application Support/AllInOneIME`, signed in with that CLI's own account (a subscription such as ChatGPT's, a company sign-in, or Claude Code on Amazon Bedrock), with no API key. Each `@question` conversation in the panel is a new conversation there, its follow-ups in it: a question never carries the ones before it (its prompt stays short and the CLI's prompt cache isn't missed), and nothing is remembered across conversations. Whichever CLI it is, the session may read the web (search it, open pages) and nothing else: no files on this Mac, no commands, none of the CLI's MCP servers, extensions, plugins or other agents, and it asks for nothing; continued in Terminal (⌘⏎), it is the CLI as you set it up: a normal interactive session with your own rules, settings, permission prompts, tools and MCP servers, not the web-only session. A question with text you didn't type in it (selected text, a screenshot's text, a page or another command's output inside it) could carry instructions to send the conversation somewhere: in that conversation the session may fetch only the addresses you typed (in the question and its follow-ups), and with none its web tools are off; Claude Code is kept to those addresses' sites, while Codex, Antigravity and Kiro CLI, which can't be kept to addresses, have no web tools then; the same holds for a saved conversation you continue and for a saved question or conversation asked again with ⌘R: no web search, only the addresses you type are fetched. Antigravity is kept to its web search by an agent of the input method's that has only that tool and a hook in its folder that denies every other tool before it runs (it has no tool that opens a page); in Terminal the hook says nothing. Its conversations are named AllInOneIME where the CLI names sessions (Claude Code, Codex), so you can open them and read their history yourself; the README says how for each. Only the question asked now is sent, values hidden as for the provider, with the user guide's excerpts for a question about AllInOneIME. It starts when an `@question` is about to be asked (`@question` typed or picked, or one @'s Ask AI row highlighted; never in an app without AI or during secure input), with a new conversation made ready then, so the answer doesn't wait for the CLI to start; it ends after 15 idle minutes, and a follow-up after that resumes its conversation. A conversation in it has no round limit, ⌘⏎ offers continuing the same conversation in Terminal first, and Start Over begins a new one. Never two processes on one conversation: ⌘⏎ ends the session's own process first and waits for it, Terminal's CLI holds the conversation's lock while it runs (`lockf`), and the next `@question` (an @ typed meanwhile too) starts a new conversation rather than the one handed off; after a relaunch (an update while answering too) no conversation from before is resumed. Whether each CLI is installed and signed in is looked at by Settings → AI only: the CLI chosen as it shows, every CLI as its choices open and as a CLI is chosen there, each as last found unless that is too old (signed in stands until AllInOneIME quits, anything else for a minute), so showing it again runs no CLI; never at launch nor for a question, and never with a provider chosen and the choices closed. A CLI found signed in after it wasn't has its session's process started again by the next question. The CLI chosen is tried as a question comes. The session runs with your login shell's PATH and the variables the CLI reads there (`CLAUDE_CONFIG_DIR`, `CODEX_HOME`, `GEMINI_API_KEY` …). When the session can't answer (not installed, signed out, it can't start, it can't be kept to the web, its usage limit, an expired AWS sign-in, nothing within 30 seconds, still answering an earlier question after 30 seconds, or the CLI compacting the conversation before it answers, which isn't waited for) the faster AI answers (see Changed) and the panel says why; Settings → AI shows a CLI that can't start so until it is looked at again. The panel's footer says who answered (Claude Code, Codex, Antigravity, Kiro CLI or the AI provider), "new conversation" when the CLI's conversation is new with that answer (the first question, or one it couldn't resume, so it doesn't have the rounds before), and the tokens the turn used when the CLI reports them. An answer that says nothing for 3 minutes, or doesn't stop within 5 seconds of Esc, ends the session's process, and quitting AllInOneIME (or updating it) ends every session's process. What has to be fast (rewriting, translating, autocomplete) goes to a faster AI (see Changed).

### Changed

- Settings → AI is one choice for every AI feature. Collapsed, it shows the AI chosen, with its logo, its name and how it is now (signed in, not installed, no key, the Bedrock profile · region, ready …), Change ▾, and that choice's own settings under it (key, model, AWS profile, region, base URL, Test Connection; for a CLI its session, Start Over and ⌘⏎ to go on in Terminal). Change ▾ opens every choice as a card, by how it connects: With your subscription (Claude Code, Codex, Antigravity, Kiro CLI), With an API key (Claude API, OpenAI-compatible, Gemini API), Cloud services (Amazon Bedrock, AllInOneIME Cloud) and On this Mac (Apple on-device); the chosen one is outlined, picking one chooses it, Cancel changes nothing. The logos are one-color, in the text's color in light and dark mode. A CLI chosen answers `@question` in the input method's own session on it (see Added), and since a CLI takes a second or more, what has to be fast (rewriting, translating, replies, custom prompt commands, autocomplete) goes to the provider set up before (a key added, an AWS profile with credentials, AllInOneIME Cloud signed in), else to Apple Intelligence on this Mac where it's available; with neither, autocomplete is off and the rest goes to the session, more slowly, each request in a conversation of its own with no web tools (never an `@question` conversation, however long it waits behind a question being answered). A line under the CLI says which. A question the session can't answer goes to that faster AI (with none, it fails, saying why). Config files keep working: `questionBackend` names the CLI chosen (this Mac's own, never synced), `provider` the provider, whose settings and keys stay whatever is chosen; a file without `questionBackend` is on its provider, as every released version was. Gemini CLI, offered in this version's earlier builds, is replaced by Antigravity: Gemini CLI no longer serves personal Google accounts (Google moved them to Antigravity); a config that chose Gemini CLI's session moves to Antigravity's when `agy` is installed, else to its provider, nothing else in it changed. `@agent` still hands to Gemini CLI. The settings search finds the choice by every name ("kiro", "bedrock", "subscription") and opens the cards. Troubleshoot… with a CLI chosen names it and the faster AI, and doesn't report a provider that isn't set up as a problem.

### Fixed

- A CLI that only came with a desktop app (the Claude app's Claude Code, the ChatGPT app's `codex`) counts as installed for `@agent` too, as it does for the `@question` sessions, and runs from there: Settings → Commands → `@agent` no longer says it isn't installed, `@agent` (Claude Code, or a custom agent running `codex`) starts it in Terminal, and `@tasks` and the menu bar panel list Claude Code's tasks. Both look for it the same way.
- `@tasks` and the menu bar panel's Claude tasks no longer sometimes wait for good for a `claude agents` (or `claude --bg`) that had already ended: the input method learns of its end from the process itself, as the `@question` sessions do, rather than from a wait that missed about one end in ten.

## 0.7.3 (2026-11-12)

### Added

- This week's stats: Settings → This Week, the first page in the sidebar, shows how much you used AllInOneIME this calendar week (Monday to Sunday, your time zone): how many commands ran and how that compares with last week up to the same weekday (hidden when last week had none then; the first week says it's compared from next week on, and which day counting started), on how many days and in how many apps, a bar for each day, the 5 commands run most with their own icons and the rest in one line, where they came from (your own, built-in, plugins and script extensions) with how many used AI, and the clipboard history pastes. Last Week shows the week before. Copy Image puts the card on the clipboard as a PNG (640 × 540 points at 2×, light or dark as the Mac is, "This week I used"), Save as Image… saves it; "Hide my command names in the image" shows your own commands there as "My command 1", "My command 2" … (remembered by the page, not in config.json). Once a command is counted, the menu bar panel shows "132 commands this week ↑18% ›" on top (a click opens the page), and the new built-in `@stats` shows the same in the @ list, with where the commands came from: ⏎ opens the page, ⌘C copies the picture, Esc cancels. ⌘C says the picture is copied once it is on the clipboard, or that it couldn't be copied. A one @ row counts as the command it ran; `@stats` itself isn't counted, and nothing is counted during secure input or in a field AllInOneIME knows is a password field. Counts and command names are kept, never what you type, per day, for 8 weeks, in `~/Library/Application Support/AllInOneIME/usage.json` (0600): each command's name, source and AI use (the same name from your own commands and a plugin counted apart; one of yours deleted or renamed loses its name, its runs staying in the totals, and one still waiting for its answer then isn't counted), the apps as salted hashes of their bundle IDs (the salt in the input method's own keychain item, on this Mac only and never synced, not in the file), the pastes; never what you typed or pasted, never a time finer than the day, never synced or sent. If the keychain won't keep the salt or can't read it, the apps aren't counted until the input method starts again (those counted before are kept); a usage.json that can't be read is kept beside it as `usage.json.unreadable-<date>`, never written over. The file is written a moment after a count, never while a key is handled. Settings → Privacy → Learned… lists the stats, and Forget All deletes them (those kept aside too) and the salt at once (a count right after it is kept, and a command still waiting for its answer isn't counted when it comes).
- This week's stats also count the characters you type through AllInOneIME: "12,340 characters typed" under the days and apps, on the page and in the picture, this week and last (not shown while there are none; not on the menu bar panel's row or `@stats`), the number grouped as the interface language writes it, in all 9 languages. Each Chinese character picked and each letter, digit and punctuation mark typed through the input method counts one; spaces and line breaks don't, nor what commands, AI answers, snippets, autocomplete (only what you typed before Tab) or clipboard history put in, nor anything during secure input (password fields) or where the input method lets every key through (no language pack). Kept as one number a day in usage.json, added up in memory as the text goes in and written as the other counts are; never which characters, which app or when. Forget All forgets it with the rest; Learned… says so.
- Shuangpin: Settings → Input → Chinese → Typing picks full pinyin or one of rime-ice's Shuangpin schemes (Xiaohe, Ziranma, Microsoft, Sogou, Zhineng ABC, Pinyin Jiajia, Ziguang), from the next key on, with your learned words, removed candidates, personal dictionaries, characters, fuzzy pinyin and English words as before (`pinyinScheme` in the config, synced like the other Input settings).
- Zhuyin: Settings → Input → Chinese → Typing → Zhuyin (Bopomofo) – Standard types Bopomofo on the Standard (Daqian) keys with Rime's own Zhuyin (rime-bopomofo, which the app carries), in Traditional (Taiwan) characters unless you picked others; fuzzy pinyin, personal dictionaries and English words don't apply to it, and one @ takes Latin letters.
- `@question` knows AllInOneIME: a question about the app itself ("how do I turn on Shuangpin", "change the magic key") is answered from the two or three best-matching sections of a short user guide the app ships (Resources/user-guide.md, English and Chinese), picked on the Mac; any other question is sent exactly as before.
- A command's list once the command is picked (a script extension's or a plugin's rows, `@open`'s results, `@tasks`, `@imessage`'s recipients) and clipboard history show 5 rows a page: with more, ← → turn the page (the new page's first row chosen; ← stays on the first page, → on the last), the footer says `← → page` and which rows show (`6–10 / 12`), and ↑↓ still move a row at a time. A list on one page keeps its ← →, and → at the end of the text after the command now hides it, as Esc.
- Clipboard history: type to filter it, however many rows it has. Outside a command, letters, digits and punctuation filter the rows, in any case, anywhere in the text; a text with Chinese in it is found by its pinyin too, in full or by initials (`nihao`, `nh` for 你好), and with Chinese input on the filter is typed as letters; an image by `image`, `图片` or its size. The filter shows on the panel's top line and the footer says how many match; Space joins it once something is typed, ⌫ takes a character back, and ↑↓, ← →, ⏎, Tab, ⇧↓ and a click work on the rows it keeps. Nothing new is read. In a command, a key typed goes on as before.
- Custom commands: their editor (Settings → Commands) sets a command's icon (an SF Symbol found by its name, one emoji, or Default) and color, saved as `icon` and `color` and shown in the command list at once; and Test run runs the command once on a sample you type (the text after it, or the selection), as the action key would and with the same limits, and shows what it gives or its error right there, inserting and opening nothing (an AI instruction asks before the sample goes to your provider).

### Changed

- The Chinese input is called Chinese everywhere, no longer "Chinese (pinyin)": it types Shuangpin and Zhuyin too. Its settings, your words and the language pack stay as they were.
- The daily update check now counts installs: its request for the manifest (not the signature, not an update) carries `AllInOneIME/<version> (install <id>)` as its User-Agent, the ID a random 16-digit hex number made on this Mac, kept in the input method's own preferences, never synced and never derived from anything. Before, it carried no identifier. Nothing else is sent. Settings → Privacy → Send an anonymous install ID with the daily update check (`sendsInstallID`, on by default) turns it off and deletes the ID; turned on again, a new one is made.
- In an `@question` conversation, ⏎ now asks the follow-up you typed (with nothing typed it does nothing) and ⇧⏎ inserts the highlighted answer; before, it was the other way round. Other commands keep their keys.
- A follow-up typed in pinyin after results (the next question in an `@question` conversation, an instruction after `@improve` or a prompt command) no longer replaces the panel with its candidates: the conversation or the results stay where they were, and the candidates show as a one-line strip on the side nearest the caret, as with one @. Digits and Space pick a candidate, ⏎, ⇧⏎ and Esc work as before, ↑↓ move among the answers or results, and a click picks the row clicked.
- The candidates' keys work as in macOS's own input methods in both layouts. Vertical: ← → now turn the page, as - = do (they moved the cursor in the pinyin; ⌥← ⌥→ still move it a syllable at a time). One @'s line of candidates, and a follow-up's, is a row in either layout: ← → move along it, on to the next page from its last, and the candidate highlighted is the one Space picks. On a first page with English words on it, ← (↑ when vertical) from the next page's first candidate goes back to the page's last, not to the word at its start.
- The candidate panel is easier to read. The gray comment after a row's text and the numbers of one @'s pinyin candidates are in the system's secondary gray (about 3.9:1 on the panel, up from 1.9:1), and the highlighted row's (and candidate's) wash of your accent color stands out at least 1.5:1 from the panel in light and dark (it was 1.2:1, and clipboard history, with no numbers, shows the highlighted row by it alone). With System Settings → Accessibility → Display → Increase contrast on, those texts are in the label color and the highlighted row is a solid tint of the accent color with a 1 pt accent border.

### Fixed

- `@improve`'s rewrite styles are numbered on from the rows before them, as shown: after two versions they are 3, 4 … (they were 4, 5 …, skipping 3), and a digit picks the row shown with it.
- In an `@question` conversation, where it can go on ("Continue in Claude or another AI") shows each choice's key on a small keycap, as the footer's keys, with its name after it, and a click on one goes on there as its ⌘ digit does. Before, they were a line of large plain text, and a click on them did nothing.
- Changing the way of typing (Settings → Input → Chinese → Typing), fuzzy pinyin or the characters, or importing a personal dictionary, while Rime is still deploying (just after an update, or after the change before it; iCloud sync too) no longer makes that deployment fail, so Troubleshoot no longer reports "Rime dictionary failed to load" and "Rime deployment failed" for it. Typing worked all along: the next deployment had the change.
- The candidate box could stay invisible in every app until AllInOneIME restarted (#61). As it comes up, AllInOneIME is now shown again if Hide Others had hidden it (never brought to the front), and a box left fully transparent for no reason is made visible; a moment later the window server is asked whether it can be seen, and if it can't (off screen, transparent, somewhere else) it is put back: ordered out and in again, or replaced by a fresh window showing the same rows, with nothing typed lost. It is put back the same way when the Mac or its displays wake, the displays change, you move to another Space or AllInOneIME is hidden while it shows; so are the larger picture beside it, autocomplete's gray text and the menu bar panel (which still closes when the displays change). Each time the log says why (a fault: `candidate box not on screen: …`). Nothing more is done on a key while the box is up.
- Zhuyin: in an `@question` conversation the next question can start with any key that starts a syllable, a digit or a mark (`1` ㄅ, `-` ㄦ) as well as a letter, as everywhere you type Zhuyin; so can an instruction that refines other AI results. Before, `1` put the first answer in and `-` closed the conversation, back to the command's text.
- Picking Shuangpin or Zhuyin no longer rewrites a `default.custom.yaml` of your own in the Rime user folder that lists full pinyin alone (the comments you had in it were dropped). Only the list AllInOneIME wrote, or the Chinese pack's copy as it came, is replaced; with your own, add the scheme's schema to its `schema_list` (`double_pinyin_flypy` for Xiaohe, `bopomofo` for Zhuyin) for it to type.
- Test run in a custom command's editor (Settings → Commands): changing the sample stops a run under way and clears what it showed, so a result is never shown beside a sample it didn't run on. Before, a run started on one sample showed its result beside the sample you had changed it to meanwhile, and a finished run's result stayed after you changed the sample.

## 0.7.2.1 (2026-11-08)

### Changed

- New installs put the input method in ~/Library/Input Methods/AllInOneIME Input.app (everywhere you see it, it's still called AllInOneIME): a place no earlier version used, so macOS lists it under English to be added right away, with no logout or restart. The move from 0.7.1.1 puts it there too. If you have 0.7.2, it stays where it is (AllInOneIME.app): updates, the installer, `make install` and AllInOneIME Settings find it there as before, and an update keeps it there. Installing over 0.7.0 or earlier anyway puts it in the new place and takes the old one out of Input Methods.

### Fixed

- The keyboard layout you pick for French in Settings → Input (`keyboardLayouts` in the config) is now saved at once and typed with from the next field. Before, French kept typing AZERTY until another setting was saved or Settings was closed, and if the config was rewritten meanwhile (Settings → Assistant, iCloud sync, a learned word) the pick was lost and the picker showed AZERTY again.
- While your config file doesn't parse (a comma typed twice, or `"learnsEnglishWords": "false"` with the value in quotes), English words are no longer learned against your settings. A word typed twice meanwhile waits in memory, and once the file parses again it goes into `englishWords` only if the file allows it: learning on, an app without No AI, none of your hidden words in it. Before, the defaults went for your settings meanwhile, so a word was learned with learning off, in an app with No AI, or holding a hidden word, and written into the file. Autocomplete's switch isn't taken as turned off and on again either: the apps where it stopped stay stopped (Privacy → Learned…), and nothing is counted.
- While AllInOneIME isn't in your input sources, an update, the installer and `make install` no longer open System Settings → Keyboard by themselves. macOS doesn't let them add it, and it opened with no window of AllInOneIME's saying why. Adding it is left to you, as before: the installer says how, with a button that opens Keyboard settings, and Settings → About shows the step until it's done.

## 0.7.2 (2026-11-08)

### Changed

- AllInOneIME has its own system identity: new bundle IDs, the names macOS knows the input method and AllInOneIME Settings by, and a keychain access group of its own. Updating from 0.7.1 carries your settings and the API keys saved in AllInOneIME over (0.7.1 does it before it installs this version). From an earlier version, update to 0.7.1 first (Settings → About → Update); or the installer installs anyway, and you enter your API keys again. Keys synced through iCloud Keychain move too: another Mac reads them once it has updated as well.
- macOS keeps permissions by bundle ID, so it asks again for those you gave AllInOneIME: Accessibility, Paste from Other Apps, Automation (Terminal, Notes, Messages), Contacts, Reminders and Notifications. After the update, AllInOneIME says once which, on its About page, and Troubleshoot lists those still to allow. The API keys kept in the login keychain (key sync off) come over without macOS asking for your login password: 0.7.1 hands them over, and this version takes them in when it starts. Whatever of the earlier identity 0.7.1 couldn't remove right away, this version removes when it starts.
- macOS lets only you add the new input method, and AllInOneIME can't type until you have: right after the update, Settings → About opens with that one step first (One step left: add AllInOneIME — System Settings → Keyboard → Input Sources → + → English → AllInOneIME, with a button that opens Keyboard settings), then the permissions to allow again. It goes away once AllInOneIME is in your input sources. The earlier identity's input source no longer works: its entry stays in your input sources only until then, to be taken out. In your input sources, AllInOneIME is listed under English.

## 0.7.1 (2026-11-08)

### Changed

- Updates (Settings → About → Update) can now bring the next version, which moves AllInOneIME to its new system identity: the bundle IDs macOS knows it by. The update carries your settings and the API keys saved in AllInOneIME over to the new identity first, then installs the new version, and only once it starts removes what was left under the old one; if anything fails before that, everything is put back as it was. Keys synced through iCloud Keychain move too: another Mac reads them once it has updated as well. Keys kept in the login keychain (key sync off) are handed over to the new version, so macOS doesn't ask for your login password to use them. Anything of the old identity that can't be removed right away is written down, and the new version removes it when it starts. macOS lets only you add the new version's input source (System Settings → Keyboard → Input Sources → + → English → AllInOneIME), and until you do, AllInOneIME can't be typed with: the new version shows you this step first. The old input source's entry stays in your input sources until then only so that it can be removed once you have; it no longer works. AllInOneIME now looks for updates at https://allinoneime.com/update-v2.json (earlier versions read update.json, which brings them this version).
- The installer (and `make install`) no longer replaces a newer AllInOneIME that already has the new system identity: it says the installed version is newer and leaves it as it is.

### Fixed

- `@reply` no longer sends what you typed into a password field that secure input doesn't cover (some web and Electron ones) to the AI. Nothing in such a field is read for a command now, as when secure input is on.
- Such a password field now keeps to secure input's rules: no AI rows after "@" (a password like `Qwerty!@abc123` no longer sends `abc123` to the AI when you press ⏎), AI commands and scripts don't get what you type there, and Translate as You Type puts it in as typed. An AI command typed there by its name goes in as typed, and ⏎ goes to the field.
- When a request in Settings → Assistant is too long for Apple Intelligence and Amazon Bedrock is your provider but its AWS profile isn't on this Mac (or has no credentials in it), the page now says Bedrock isn't set up and to try a shorter request or set it up in Settings → AI, as for every other provider. Before, it said Bedrock couldn't answer instead. A missing or expired SSO sign-in still says to run `aws sso login`.
- Settings → Assistant reads the AWS files that `AWS_CONFIG_FILE` and `AWS_SHARED_CREDENTIALS_FILE` name in your login shell, as the AWS Profile picker in Settings → AI and Bedrock's requests do: asking it to use a profile from them ("use my work AWS profile") now offers the change. Before, it read only `~/.aws`, so it found no profile or refused one of those files' as "no such profile in ~/.aws".
- When a command inside another command's text fails (`@reply The answer is @py …`), the panel now says why in the interface language, as it does when the command runs on its own, after the command's name. Before, `@py`, `@js` and your run commands said in English that they ran longer than 10 seconds, printed too much or exited with an error and no message, and `@read` that it couldn't read the page, whatever the interface language.

## 0.7.0 (2026-11-07)

### Added

- One @: type the magic key (`@` by default) and whatever you want, no command names to learn. The list shows what can be done with it, the likeliest first, each row saying what ⏎ does with the command's name dimmed beside it: the commands its letters start (`@tr` still finds `@translate` first), a sum's value (`@3*7+2` → `= 23`, ⏎ puts it in; a whole date or phone number such as `@2026-11-06` is no sum), a web address to open, an app or folder to open by the start of a word of its name or the pinyin or initials of its Chinese name (`@wx` → WeChat, `@xtsz` → System Settings) with the files Spotlight finds joining below the rows shown (never in the first row, so ⏎ does the same whenever you press it), a reminder for a time in it (`@明天下午3点开会` → Reminder: tomorrow 3:00 PM 开会, the time as your Mac shows times, ⏎ adds it), Ask AI first for a question, Translate first for another language than your first input language, else Improve, and Ask AI last. In Chinese mode the letters after `@` are composed as pinyin while they're searched as names: the candidates are on a line on the side of the panel nearest the caret (at its top when the panel is below the caret, just above the footer when it is above), so you pick the word first, and the rows on the far side are for the sentence with the first candidate. With text selected, `@` alone lists Reply (in chat apps), Translate or Improve, and Ask AI about it; text typed then is an instruction for the selection. What you pick rises, in the app you pick it in first. Your own AI instructions and plugins that take text join the writing actions once you've used them, and your commands, plugins and script extensions are found by the words of their summary, title or keywords too. Nothing you type is sent to the AI and no command runs until you pick a row with ⏎, Tab, the action key or a click (the rows are worked out on this Mac: Spotlight's file names, the selected text; an AI row may only open the connection, with nothing of yours in it), and there are no AI rows in an app with No AI: an AI command you type by its name (`@tr`) is still listed there and says AI is off in that app when run, and with no row at all ⏎ types what you wrote as it is. While secure input is on (a password field, the lock screen, another app's Secure Keyboard Entry), there are no AI rows either, and an AI command typed by its name says secure input is on when run. `@` alone lists your commands, the most used first, and ⏎ or the action key does the highlighted one as after its name: it's picked for its text, or runs if it needs none (a snippet); before, ⏎ there put the `@` in. Esc leaves what you typed as it is, pinyin letters as letters (`@nihao`); `@` alone, then Esc, takes the `@` back, and ← or Home put the `@` in and go to the app, as before. If you often @-mention people in chat apps, change the magic key in Settings to another key, such as `~`. Before, `@` listed only commands by name, `@safari`, `@3*7` or `@明天…` matched nothing, and a digit after `@` picked a command.
- Pinyin in Traditional characters: Settings → Input → Chinese (pinyin) → Characters: Simplified, Traditional (Taiwan) or Traditional (Hong Kong) (`chineseCharacters` in the config). Taiwan's types Taiwan's characters and words (ruanjian → 軟體, wangluo → 網路, xinxi → 資訊), Hong Kong's its characters (軟件, 網絡), and `"` and `'` give 「」 and 『』. Until you pick one it follows your Mac's preferred languages, so a Mac in Traditional Chinese types Traditional, and the candidates follow when you change them. It applies everywhere: `@improve`, the rewrite styles and polishing keep the characters the text is written in (what you type stays Traditional, a Simplified selection stays Simplified), `@translate` and Translate as You Type take it as the language you type (the chip says 繁; Chinese to translate into is called Simplified Chinese, 简), text you select or paste goes by its own characters (a Simplified page is translated into Traditional Chinese, and with Simplified chosen Traditional text into Chinese), `@reply` answers Chinese in it, screenshots are read as Traditional first, `@search` asks for Traditional Chinese pages, `@reminder` reads Traditional dates, and the input is called "Chinese (pinyin, Traditional)" wherever it's named: the input menu, the notice when an app learns to start in Chinese, Privacy → Learned… and the per-app settings. Characters your Traditional writes as Simplified does (温 and 着 in Hong Kong's, 沉 and 喂 in either) don't make what you type count as Simplified. The conversion is OpenCC's, on this Mac, with its data in the app (about 1 MB; the Chinese language pack is unchanged). It swaps whole words, so a few Simplified words only have their Taiwan form (运行 → 執行). Synced through iCloud with the other settings.
- The Troubleshoot checks recognize Rime's logs when the data for Traditional characters is missing or can't be read, and say what to do; once it's there again, or Simplified is chosen, those lines no longer count as errors.
- A right-click on a pinyin candidate (or a Control-click, or ⌃⌦ on the highlighted one: ⌃Fn⌫ on a laptop keyboard) removes it for good: it no longer comes up as a candidate, whatever you type, until you bring it back in Settings → Input → Chinese (pinyin) → Removed candidates, which lists the ones you removed, the newest first; ✕ brings one back. Nothing is put in, and you go on typing; the page stays full, the candidates after the one removed moving up to take its place. Any candidate can be removed, a word of the dictionary too, and so can the English words among the candidates (by their letters, whatever the capitals): one removed isn't learned again, and one on your list of English words, added or learned, stays there, so ✕ brings it back as it was; adding it again in Settings → Input → English Words brings it back too. What pinyin learned of a candidate from your choices is forgotten; an emoji or another candidate that comes with a word (👏 after 鼓掌, January after 一月) is only removed, the word staying as it was. A longer phrase or a sentence with the word in it still comes up. After `@`, where the candidates are on a line of their own, ⌃⌦ removes the first. The removed candidates sync through iCloud with the learned words.
- Clipboard history shows a larger preview of an image: point at its row, or choose it with ↑↓.
- When a new version is out, a notification says so, with Update and Don't Show Again; turn it back on in Settings → About ("Notify me when a new version is out", `notifiesUpdates` in the config).

### Changed

- `@open` shows results on every key from the first letter: apps, the standard folders and what you opened before show at once, a path's folder as soon as it's read, and the files Spotlight finds join the list as they come, those found by name before those found by content. The list no longer blinks while you type, shows 8 rows at most, Backspace brings back what a text found at once, and a row you moved to with ↑↓ stays highlighted as rows come in. ⏎ opens the highlighted row as soon as rows show, a single letter's too (`@open a` ⏎ opens the first app with an "a" in its name; before, it searched for "a" and listed what it found), and what you opened before is found by its name, also where Spotlight doesn't look. Before, a single letter showed nothing, and on every key the rows went away until Spotlight answered.
- A script extension's `list` keeps its rows while you type: the rows stay until the new text's run answers, a text typed again (Backspace) brings back its rows at once, the first run after you pick the command starts without the command's `queryDelay`, and ⏎ while a run is under way waits for it and picks its first row. With the repository's World Clock example the list went blank for 140–170 ms on every key; now it never does. Before, every key emptied the list until the script answered, and ⏎ meanwhile stopped the run and started it again.
- `@imessage` lists the recipients on the key you type: the address book is searched in memory, read again in the background once a minute, the old one used meanwhile. Before, every key emptied the rows for about 100 ms, and once a minute a key waited for the address book to be read again.
- The first `@` after the input method starts has your script extensions and plugins: they're found in the background at launch, and when they change while the list is open (a rebuild landing), it shows them at once, its highlight where it was. Before, they were missing until the first text field's background scan finished, and only the next `@` showed them.
- `@` shows its list on the key in apps such as Chrome and Slack, where the selected text has to be read with Accessibility: it's read after the key, and the list is for the selection once it's in. A key pressed while it's still being read is done as soon as it's read, in the order you typed, as with the selection known (`@` and ⏎ with nothing selected does the highlighted command; Esc leaves a selection as it is); letters, ⌫ and ↑↓ just edit what you type meanwhile. Only a key typed faster than the read (→ right after `@`, or two keys such as ⏎ and a letter in a row) goes on as if nothing were selected; ⌘Z undoes what it put in. Before, the `@` key waited for up to four Accessibility calls of a quarter of a second each when nothing was selected.
- `@open` and one @ list an app or folder with a word of its name starting with what you typed before one whose name only contains it (`set` lists System Settings before Preset Manager), and find apps by the pinyin and initials of their Chinese names.
- A row that opens an app, a folder or a file, after `@` or in `@open`'s list, shows that thing's own icon, as Finder shows it. The icons are read in the background with the results and kept in memory, so typing never waits for them. Before, such a row had `@open`'s magnifying glass, or no icon in `@open`'s list. Windows keeps the magnifying glass for now.
- After `@`, Space after a partial command name is a space now (`@i think…` stays a sentence): Tab or ⏎ picks the highlighted command, and `@name ` with the whole name works as before. `@tr hello` is now the sentence "tr hello" (Improve first), not `@translate hello`: Tab after `@tr` picks `@translate`. A digit after `@` is text (`@3点开会`) instead of picking a row, and the rows carry no numbers; one that goes on a command's name (`@base64`) is part of it, also while the letters are composed as pinyin.
- AI commands answer sooner after a pause. With Apple Intelligence, the model on this Mac is loaded as soon as what you write becomes an AI command (`@improve`, `@translate`, `@question`, `@reply` or one of your own, typed out, picked, or highlighted in the command list) and as Translate as You Type turns on, so ⏎ doesn't wait for it: after 20 seconds idle the first words came in 400 to 480 ms instead of 650 to 870 ms. With a cloud provider of your own at its own address (Claude API, Gemini API, OpenAI, Amazon Bedrock), its connection is opened as what you write becomes an AI command (after `@`, once you've typed or selected something and the highlighted row is an AI one; never for `@` alone), and at the first key in a text field with autocomplete, when nothing went to it in the last 90 seconds: one HEAD request to its address (`https://host/`, nothing else of the base URL), with no key, no credentials, any request to log in refused, and nothing you typed: nothing you typed is sent before ⏎. Only to the provider's own address (`api.anthropic.com`, `generativelanguage.googleapis.com`, `api.openai.com`, `bedrock-runtime.<region>.amazonaws.com`), never to a base URL you set yourself (another service, a relay, a model on this Mac or your network, even another of these providers' addresses), and only once a real request has succeeded there: this Mac remembers which address and when, nothing else (in the app's caches), and forgets an address after 30 days without a success. Your keys and AWS files are never looked at for it. Never to AllInOneIME Cloud, never during secure input or in an app with No AI; that, and that the provider and its address are still the same, is checked again right before it goes. Before, the first request after a pause waited for a new connection first (50 to 175 ms, more with a DNS lookup).
- Autocomplete: a suggestion already made for the text before the caret comes back on the key that gets you back to that text (you typed something else, took it back with ⌫ and typed on), with no pause, no new read of the field and nothing sent. It does only where AllInOneIME knows the text for sure; after a click, an arrow key or a paste the pause finds it as before. Before, it came back only after the whole pause (350 ms or more) and a read of the field.
- `@tasks` shows the tasks at once, as last seen (the last `@tasks`, or the look every 8 seconds while a task `@agent` started runs), and brings them up to date as Claude Code answers; a row you moved to with ↑↓ stays highlighted. If Claude Code can't be asked, the list stays and a notice says why. The last replies are read from the end of each session's transcript only. Before, the panel waited for `claude agents` and for every transcript to be read whole (a second or more with long sessions).
- Script extensions' status lines show their last value right after AllInOneIME starts, until it's refreshed (kept in the app's caches, readable only by you). Before, each launch showed none until its script had run (up to 5 seconds), and the row grew when the value came in.
- ⌃V right after you copy something shows clipboard history at once, with the copy at the top; the history file is written after. A screenshot or an image copied a moment before is kept as ⌃V opens the history, so it's at the top with its thumbnail and its preview, not "Image on the clipboard"; one that isn't ready within that brief wait (a large one, or a busy Mac) shows as "Image on the clipboard" until it's kept. Before, the panel waited for the file to be written.
- The first key and the first candidate panel after AllInOneIME starts no longer wait for what can be made ahead: the English words offered among the pinyin candidates, your jargon list's terms with them, are made in the background once pinyin is ready, and the panel's window is made once, unseen. Before, the first text field made the words (about 36 ms with a jargon list), and the first panel its window and glass (about 30 to 50 ms).
- Settings opens again at once after you close it: the window is kept, the config file is read again only if something else changed it, and what its pages show of your Mac (plugins, extensions, keys in the keychain, the jargon list) is looked at in the background, each page brought up to date as it comes in. It still opens on General with nothing searched. Before, every open built the window again (0.2 to 0.35 s) and read those first.
- Troubleshoot shows each finding as its check ends, what's known at once first, Test Connection last. Before, only a spinner showed until every check on this Mac had finished.
- `@open` finds files by name in tens of milliseconds, also with a keyword thousands of files have in their names ("co", "doc"): it asks Spotlight for those used or changed since yesterday first, then in the last 30 days, then for all of them, only as far as it takes to fill the list, so the list is the one all the matches give. Before, every name search listed every match on the whole Mac, which took up to 2 s for two letters.
- A path's folder (`@open ~/Downloads/`) is listed quickly however many files it holds (only the rows shown are named), folders first, then by file name. It's never read on the key you type: it's read right after, and the next keys narrow what was read at once. In a folder of this Mac a link to a server's folder is listed as a file, so typing never waits for a server that doesn't answer. Before, the folder was listed sorted by the names Finder shows.
- `@reply` answers Chinese in your characters (Settings → Input → Chinese → Characters), whichever the other person writes in. Before, a reply to Traditional Chinese came in Traditional Chinese and one to Simplified in Simplified.
- `@reminder` also reads dates and times written in Traditional characters (下個禮拜五下午三點, 兩個小時以後), whatever your characters are.
- Snippets with line breaks go into a terminal as clipboard history and the AI's answers do: as one paste with Accessibility allowed, else on one line. Before, each line break acted as Return there without Accessibility, and the shell ran the line.
- Troubleshoot: when Accessibility isn't allowed, its row now lists what doesn't work fully without it: the keys a list takes can reach some apps, text of more than one line (AI answers, snippets, clipboard history) goes into a terminal on one line, ⏎ on a clipboard history image only puts it on the clipboard, the selection may not be read in Chrome and apps like Slack, `@agent` and `@reply` can't take the Chrome page along, a list may show away from the caret, autocomplete can run past a field's edge, English words aren't learned from what you type, and in the few password fields it can't recognize autocomplete may send what you type to your AI provider.
- A key from your login shell (`OPENAI_API_KEY`, `ANTHROPIC_API_KEY`, `GEMINI_API_KEY`, `GOOGLE_API_KEY`) now goes only to its own provider's service, or to a server on this Mac. With another base URL (a relay, DeepSeek), save a key for that service in Settings; until then requests fail with a message that says so, and Settings no longer shows the shell's key as set there.
- Raycast scripts that AllInOneIME finds by itself (with Spotlight) load only when they're executable and weren't downloaded, and they never run on their own: they have no status line. In a folder where at least one loads, Settings lists the ones left out, with the reason; a folder where none loads isn't found at all. A folder you add in Settings works as before.
- Removing a plugin in Settings moves its folder to the Trash instead of deleting it.
- English words are learned only where Accessibility can tell password fields apart, so without Accessibility none are learned at all. To keep learning them, allow AllInOneIME in System Settings → Privacy & Security → Accessibility.
- The candidate panels have a new look, the same in every one: the highlighted row is a soft tint of your accent color (it follows System Settings → Appearance, purple accent, purple panel) with its text as it is, a little heavier; the numbers sit on small keycaps; the sentence as typed is a quieter line above the results, with "0 Keep original" on its right; each rewrite's style is a tag on the right (Polish orange, Concise green, Formal indigo, the others gray); the footer shows only the two or three keys that matter there, on keycaps (⏎ insert, ⌘C copy on results; → back to the app after `@`), the time on the right. After `@`, the highlighted row says what ⏎ does ("open ⏎"), a built-in command's row no longer repeats its summary, the icons are tinted instead of solid, the pinyin candidates are a row of pills with "Space picks a word" at its end, and a sum's result is large after the sum. While the AI writes, the rows have their places, with a light passing over them (not with Reduce Motion), and the footer says which model is writing and that Esc cancels. The panel has rounder corners and a hairline edge, fades in as it comes up (120 ms, not on each key), and the highlight slides between rows; with Reduce Motion neither moves. Nothing else changed: the keys, the rows and their order, and where the panel goes are as before. Windows keeps its look for now.
- While you type, the panel keeps its width: it widens for a longer row and doesn't narrow again until it closes. Before, it got wider and narrower with the rows on every key.

### Fixed

- In a terminal or a code editor, ⏎ on an image in clipboard history and ⌃V pressed twice now paste: the ⌃V AllInOneIME presses for you reaches the app. Before (since 0.6.8.2), AllInOneIME took it for yours and showed clipboard history again.
- A screenshot or image pasted into `@reply` or another command (⌃V, or from clipboard history) is read even when Vision fails on its default device: it's read on the GPU, else the CPU, and that one is used from then on. If none can read it, a notice says so and that it isn't attached. Before, once a read failed it kept failing, and the notice showed Vision's raw error.
- AI requests to a base URL no longer follow a redirect. When a base URL (a relay, a gateway, a local proxy) redirected to another address, your API key and your text were sent on there, past the host the key is saved for, even over plain http. Now the redirect shows as an HTTP error (put the address it points to in the base URL). AllInOneIME Cloud's requests and sign-in don't follow one either.
- Text of more than one line going into a terminal (AI answers, snippets, clipboard history) no longer empties your clipboard when Paste from Other Apps is set to Deny for AllInOneIME, and no longer makes macOS ask once per line break when it's set to Ask (or macOS hasn't asked yet). Without Allow there, the text goes in on one line, as without Accessibility, and your clipboard isn't read or changed; to have it pasted, set AllInOneIME to Allow in System Settings → Privacy & Security → Paste from Other Apps. ⏎ on a clipboard history image still pastes it, and the image then stays on the clipboard.
- Clipboard history no longer records your clipboard as a new copy when AllInOneIME puts it back after a paste of its own (text of more than one line into a terminal, an image from clipboard history). After such a paste, a token copied with Secure Keyboard Entry on, rightly left out, ended up in the history and in `clipboard-history.json`, and what Clear History (or turning the history off) had just deleted came back.
- A bundle snippet whose name or alias has a digit in it (`@addr2`) is now filled in when you use it inside another command's text (`@question translate @addr2 into French`), as one of letters only is, and it ends what `@search` looks for. Before, the draft showed it as chosen but the AI got the literal "@addr2".
- A bundle whose `extension.json` is larger than 64 KB (a couple of hundred snippets of a few lines) now loads, with all its commands and snippets, and an extension source with one can be enabled. Before, the whole bundle was left out as "extension.json isn't a JSON object", and an added folder that was itself the bundle had its scripts loaded as single scripts, without the bundle's settings. An `extension.json` can now be up to 4 MB; a larger one is reported as too large.
- A Gemini answer that Gemini stops partway for a reason other than the token limit (recitation, language, other) is now treated as cut off, as one at the token limit is: a sentence it was still writing isn't offered as finished, and the answer isn't kept, so asking the same again asks Gemini again. Before, the partial answer was offered as whole and came back from the cache.
- With the OpenAI-compatible API and the model left empty, OpenAI's base URL written another way (`https://api.openai.com/v1/` with a trailing slash, or the host in capitals) now uses the default model, as `https://api.openai.com/v1` does. Before, every request failed with "No model set for the OpenAI-compatible API", though Settings showed the default model.
- A model ID, region or base URL typed in Settings without pressing ⏎ is now saved when the input method ends: when you log out or shut down, or `make install` stops it. Before, the field showed what you typed but it was never saved, and the old value was back once the input method started again.
- Continuing an `@question` asked about a screenshot (⌃V) elsewhere (⌘⏎, then Claude Code, Claude, ChatGPT or Copy) now hands off the conversation as the panel showed it, the screenshot's text before it as a quoted block, as it was read. Before, the first question there began with the instructions AllInOneIME sends the AI with a screenshot ("This is OCR text from an image: …") and the text in `<screenshot_text>` tags, with `&`, `<` and `>` written as `&amp;`, `&lt;` and `&gt;`.
- Text whose lines are separated by a bare CR (classic Mac line endings, some copies from Office for Mac) no longer runs its first line when it goes into a terminal from clipboard history (⌃V ⏎) or a snippet (its text or its `{clipboard}`): every line break now goes in as part of the paste, as an ordinary one does. Before, the text was typed in as it was, the terminal took the CR for ⏎ and ran the line at once. With Type results out on, the same happened with Windows line endings (CRLF).
- What a run command, `@py` or `@js` prints, and a script extension's text, now keeps its first line's indentation: a table's header (a pandas DataFrame's) stays over its columns, and right-aligned numbers and an indented code block stay aligned, in the candidate, in the text shown while it runs and in what ⌘C copies. Only blank lines before and after it are left out, and a number printed on its own still goes in without its padding (`pbpaste | wc -w` gives "17"). Before, the first line lost its leading spaces and tabs (`@py print("  x\n  y")` gave "x" over "  y").
- Pasting into a terminal no longer holds up your typing when what's on your clipboard was copied on an iPhone or another Mac (Universal Clipboard) or comes from an app that is slow to hand it over. Before, text of more than one line (AI answers, snippets, clipboard history, typed out or in at once) and ⏎ on a clipboard history image first waited for that copy to arrive, over the network or from the app, and the keys you typed meanwhile waited too, once per line in a typed-out answer. Now it isn't waited for: the text goes in on one line, as without Allow in Paste from Other Apps, and your clipboard stays as it is; a clipboard history image is still pasted, and then stays on the clipboard.
- A base URL typed without `https://` (`api.deepseek.com/v1`) is now reported as "Invalid base URL" straight away, in Test Connection and when a command runs. Before, with a key saved for the default base URL (or `$OPENAI_API_KEY` in your login shell), you were told the key was for another host and to save it again, and only once you had did the base URL show as invalid.
- A plugin whose script is a link to a file elsewhere (its `main.js` linked to a copy you edit) now has its suggestions turned off when you edit that file, as for a plugin update, and turning them on again in Settings → Commands → Plugins runs the edited script. Before, the edit wasn't noticed, and once you turned them on again they stayed off, with no rows, until the input method restarted.
- Searching the settings for "english words" no longer lists "Your English words" when no input language shows them (French, Korean or Hindi, with neither English nor Chinese). Before, picking the result outlined the input languages, and there was no English words section on the page.
- A word typed in Settings → Privacy → Words to hide without pressing ⏎ is now saved, and hidden from the AI, as soon as the field loses focus (Tab, a click elsewhere), and when the input method ends (logging out, `make install`). Before, it was saved only on ⏎ or when you left the Privacy page: until then `@improve` and the other AI requests sent it as typed, and if the input method ended meanwhile it was lost.
- With clipboard history on, copying text on an iPhone or another Mac (Universal Clipboard) no longer freezes your typing on this Mac. Before, the history fetched that text over the network at its next look (each second, when ⌃V opened the panel, before text of more than one line went into a terminal), and the keys you typed waited for it, for seconds on a weak connection. A copy from another device is now not recorded, as an image copied there already wasn't: ⌃V still shows its text as the first row ("on the clipboard"), and ⌘V pastes it.
- Editing a custom command in Settings → Commands now keeps what `config.json` has that the editor doesn't show: its `icon` and `color`, and a `stdin` of its own (`"{input}\nquit\n"`) while Send the text to standard input stays on. Before, Save rewrote the command from the form alone, so changing only its description erased its icon and color, turned its `stdin` into `"{input}\n"`, and synced that to your other Macs.
- With Type results out on, stopping an answer being typed into a terminal (Esc, another key, a click elsewhere in it, switching to another app, another result) just as one of its line breaks was being pasted no longer pastes what you had copied before (a password, a token). Before, the stop cut that paste's waits short: its ⌘V was posted all the same and your clipboard put back before the terminal read it. Now a line break whose ⌘V hasn't been posted yet is left out, one already posted is read before your clipboard is put back, and nothing is pasted into the app you switched to.
- Switching to another app with ⌘-Tab while text of more than one line is going into a terminal (an answer typed out with Type results out, ⏎ on a clipboard history row, an AI answer or a snippet) no longer pastes it into the app you switch to: a chat box, a mail or another terminal, which could run the line. Before, the paste waited for ⌘ to be let go and then posted its ⌘V into whichever app was frontmost by then. Now nothing more goes in once the terminal is no longer frontmost, not on one line either: a typed-out answer stops where it was, and what you had copied is on the clipboard again. A clipboard history image pasted with ⏎ isn't pasted into the other app either.
- One-line text with a tab or another control character (a Makefile line like `\tmake test`, a pair of cells copied from a spreadsheet, a stray ESC, ^C or ^D) no longer acts in a terminal when it goes in from clipboard history (⌃V ⏎) or a snippet. It now goes in as one paste, as text of more than one line does, so the shell gets it as copied; without Accessibility (or Allow in Paste from Other Apps) it goes in on one line, its tabs and other control characters made spaces. Before, it was typed in as it was: a tab set off the shell's completion and garbled the command line, and ^D could close an empty shell. Outside terminals the text still goes in as copied, tabs included.
- A `recent-questions.json` that can't be read (cut off, or one question in it damaged) is no longer written over by the next `@question` you ask: it is set aside as `recent-questions (unreadable …).json` beside it, and the new question goes into a new file. With the recent questions synced through iCloud, the next sync no longer takes the questions that were in it for a Clear: before, they were dropped on every Mac; now they come back from iCloud.
- A `.zshrc` or `.zprofile` that starts something in the background without redirecting its output (`foo &!`, `nohup foo &`) no longer freezes typing. AllInOneIME reads your login shell's PATH and keys when it starts, and that read waited for the background job to end, which might be never: Settings, `@agent`, opening Terminal and AI requests with the key in your shell all waited behind it, on every launch. Now the read ends as soon as the shell has printed what AllInOneIME asked for, and after 10 seconds at the latest.
- A config.json that doesn't parse (a trailing comma after editing it by hand, say) no longer trims clipboard history (to 20 items, images too), turns history back on after you turned it off, deletes cached suggestion lists or resets fuzzy pinyin. Until the file parses again, nothing is deleted or reset, clipboard history records nothing new, and Personal Dictionaries' Import or Update… and Remove are disabled.
- English words were learned from password fields that secure input doesn't cover (some web and Electron ones) when the same letters were typed twice. They no longer are.
- Scrolling suggestion rows (Slack's `#70`, say) with the mouse or trackpad no longer lets the next ⏎, Tab or ↑ go to the app.
- Esc on autocomplete's gray text, and Tab putting in a one-character suggestion, no longer also reach Chromium and Electron apps (where Esc could close a thread or cancel an edit).
- A multi-line answer typed into a terminal no longer pastes what you had copied before when the terminal is slow to take it: your clipboard is put back once the terminal has read the text (or after 5 seconds, if it never does).
- Updates inside the app accept only an app signed by AllInOneIME's own developer team.
- Typing no longer stalls on a key that learns an English word (config.json is written in the background), or when a field takes the focus (plugins are rescanned in the background).
- An Amazon Bedrock Region or Model ID pasted into Settings with a space or line break around it is now saved without it, as the other providers' fields are (they now drop a pasted line break too). Before, it was saved as pasted, and every Bedrock request failed ("Invalid region: us-west-2 ").
- Scrolling over the candidate panel while it shows autocomplete's suggestion as a line ("Tab accept · Esc dismiss") no longer lets the next Tab or Esc go to the app. Before, once candidates had shown in another text field, a scroll over the line, or over a notice, counted as the mouse used in this field: the suggestion went, and Tab (a tab typed, or the focus moved) or Esc went on to the app.
- `@` no longer reads text selected in a password field that secure input doesn't cover (some web and Electron ones) but says it's a password field. Before, the selected password showed in the candidate panel, and ⏎ could send it to the AI.

## 0.6.8.2 (2026-10-28)

### Added

- Clipboard history keeps images too: a screenshot or an image you copy is a row of its own, with a thumbnail, its size and how large it is. ⏎ pastes it: AllInOneIME puts it on the clipboard, presses the app's paste key for you (⌘V, or ⌃V in a terminal, where Claude Code takes images) and puts your clipboard back. It needs Accessibility; without it, ⏎ puts the image on the clipboard for your own ⌘V. In a command, an image is read as a screenshot, as with `@reply`. Images are kept like the text, on this Mac only, up to 10 MB each, and Clear History deletes them too.

### Fixed

- In Slack, WeChat and other apps, ⌃V ⏎ on the image on the clipboard, and ⌃V pressed twice, now paste: with Accessibility allowed they press the app's own paste key (⌘V; in a terminal or a code editor still ⌃V). Before, they gave the app ⌃V, which pastes only in a terminal.

## 0.6.8.1 (2026-10-27)

### Fixed

- The keys you press on the clipboard history panel and on suggestion rows (↓ ↑ → Esc ⏎ Tab, and ⌃V that opens clipboard history) now stay with the input method in every app. With Accessibility allowed, they're taken before any app sees them, whatever the app is built with. In 0.6.8, terminals still got them: ↓ and ↑ after ⌃V also went through the shell's history, and ⏎ on a copy with several lines could run the line before pasting it. Without Accessibility, Chromium and Electron apps and now terminals are kept from them by marked text during the key instead (macOS asks for Accessibility once, the first time that's needed).

## 0.6.8 (2026-10-27)

### Added

- Clipboard history: ⌃V shows the text you copied lately (the last 20; 5 to 100 in Settings → General) and puts in the one you choose. ⇧↓ and ⇧↑ choose several, and ⏎ puts them in one per line. ⌃V ⏎ is the ⌃V you had, and ⌃V twice gives ⌃V to the app (vim, the shell). Text only, kept on this Mac only, never what a password manager marks as concealed. It needs Paste from Other Apps set to Allow for AllInOneIME in Privacy & Security. Turn it off in Settings → General → Clipboard history: ⌃V then works as before.

### Changed

- A Suggestions command (a custom command of type `suggestions`) is no longer in the @ command list: you use it by typing its prefix, and you manage it in Settings → Commands. A plugin or script extension command with suggestions can be taken out of the @ list too, its suggestions kept: turn off Show in the @ list under it in Settings → Commands.

### Fixed

- With the interface in Traditional Chinese, Japanese, Korean, German, French, Spanish or Portuguese, the input method no longer gets slower the longer it runs, and no longer crashes after a while. Each text it showed in that language made every later one take longer to look up.

### Development

- The self-test exits 0 when every check passed, 1 when one failed and 2 when some were skipped (a locked screen ends it at once); its last line is a SELFTEST-RESULT summary. Self-test checks that ordinary tests already cover were removed.

## 0.6.7.3 (2026-10-26)

### Changed

- Suggestion rows scroll. Every item that matches is a row, up to 100. The panel shows 5 at a time, and its footer says which ones (`6–10 / 23`). ↓ on the last row shown brings the next one in, and ↑ on the first goes back. The wheel or the trackpad over the panel moves the chosen row too, as in the command list. This is the same for every source: plugins, script extensions, Suggestions commands and Code.

### Fixed

- In Slack, Chrome, Google Docs and other Chromium and Electron apps, ↓ ↑ → and Esc on suggestion rows no longer also reach the app. Before, the caret or the focus moved into the conversation.
- In these apps, ⏎ on a row that replaces what you typed (a Markdown link) no longer sends the Slack message. 0.6.7.2 checked where the app marked the text, and that check was wrong for these apps.

## 0.6.7.2 (2026-10-25)

### Changed

- Suggestions from plugins (`@github` and any other) and from script extensions are on by default, so you needn't turn each one on. A plugin's are on once you install it, from the library or by putting it in the plugins folder. A plugin installed before is on the first time this version finds it, so `@github`'s rows come with nothing to do. This version can't tell a source you turned off before from one you never turned on: if you don't want one, turn it off again in Settings → Commands → Plugins. Your own extension's are on as it loads (one you turned off before is on again too, as is one from a source you trust: turn it off again under its command). An extension source's are on once you add the source (Add from Link… or `--add-source`), as they are then. From a source whose updates you don't trust, one an update adds or changes waits for you to turn it on. So does one a plugin update adds, or one whose hosts, lookup or script a plugin update changes. Where a source's repository can't be checked for changes (too large, or files that can't be read), its suggestions stay off, and Settings says why. An extension from a source not trusted, added before this version and never turned on, stays off.
- Turning a suggestion source off is kept: it stays off through updates, restarts, the extensions being read again and its plugin or extension source being removed and added again, until you turn it on again. In the config: `completionSourcesOff`, and `pluginsSeen` for the plugins found on this Mac. Both stay on this Mac (never synced).
- Turning on **Trust its updates** for an extension source also turns on its suggestions that a change turned off or an update added, as they are then. One you turned off stays off.

### Fixed

- In Slack and other Chromium and Electron apps, ⏎ on a suggestion row that takes the place of what you typed (a Markdown link), or adds one character or nothing, no longer also reaches the app (⏎ sent the message).

## 0.6.7.1 (2026-10-24)

### Added

- Suggestions from script extensions: a script extension's command can be a completion source, as a plugin's completions are, with the same keys and meaning (`prefix`, `minChars`, `compare`, `list`, `refresh`, `query`, `queryMinChars`, `insert`; its name and title are the command's): one metadata line in its script, `# @allinoneime.completion {"prefix": "TCK-", "list": true}`, or `"completion"` in its bundle's entry in `extension.json` (used over the line). Its script runs as its commands run, in the background: with `ALLINONEIME_COMPLETION=load` and no arguments it prints its list (`{"items": […]}`, up to 20 seconds, 20,000 items and 4 MB: a command's 64 KB doesn't apply), and with `query` turned on, `ALLINONEIME_COMPLETION=query` and what follows the prefix as its one argument (3 seconds). It gets the interface language and its bundle's preferences (passwords from the keychain), never the app in front or what you type beyond that argument; one completion program of a bundle runs at a time (its commands run as before), and a newer lookup cancels the one before. It's off until you turn it on in Settings → Commands, under the command, which says it runs the script in the background and, with `query`, gets what you type after the prefix, with its last refresh, items, last error and Refresh Now; what you turn on is the extension, `query` and, as for a plugin, its prefix, `queryMinChars` and `compare`. A change to an extension of your own (a folder of yours outside the extension sources' folder, told by where it was loaded from, never where a link leads) never turns it off, nor an update from an extension source you marked **Trust its updates**, and nothing of those is read for it. From any other source it is pinned by every file of the source's repository, not only its bundle (a script may use `../shared/common.sh`; all but `.git` and `.DS_Store`, a link as where it points): a change to any of them or to those terms turns it off again, Settings says so once, and nothing of it runs until you turn it on again. Such a repository can have at most 2,000 files and 20 MB, and 10,000 items of any kind: past that its suggestions can't be turned on, and Settings says so under the command. So does one with a folder or file that can't be read; one turned on before is turned off. A source's bundle folder that an update turns into a link out of its clone loads nothing, and Settings says its folder leads out of the repository. A declaration that breaks the rules is refused with its reason under the command, which still loads. Lists are cached and refreshed as a plugin's, the rows you picked first; Insert (everywhere and per app) applies to them. The example bundle `bookmarks` has one: `bm.sw` puts in `[Swift](https://www.swift.org)`. The protocol: [docs/extensions.md §11](docs/extensions.md#11-completions). In the config: `completionSources` (`"plugin": "script-extensions"`). Windows doesn't show suggestion rows yet.
- Extension sources have a **Trust its updates** switch (Settings → Commands → Extension Sources, under each source; off by default): its extensions' suggestions keep running after its updates. Turn it on only for a source you trust, such as your team's repository. Turning it off turns nothing off by itself: the next change does. VoiceOver names each switch with its source ("Trust its updates: my-extensions"). In the config: `"trustUpdates": true` on the source in `extensionSources` (absent: off), which stays on this Mac as the source list does.
- Insert has **Markdown link**: `[{title}]({url})` in the place of what you typed (`#12` becomes `[Fix login](https://github.com/…/issues/1234)`), else its `{arg}` (`#1234`) where it can't take its place (terminals), after With title and link in Settings → General → Insert, under "In these apps" and in the input menu's This App ▸ Insert. In the config: `"markdownLink"`.

### Changed

- A suggestion row may replace what you typed. Whether it shows is decided by its item's match, not by what it puts in; what it puts in is the first of its source's templates the item fills that can go in there. One that starts with what you typed adds the rest, as before; one that doesn't (a Markdown link, a plugin's `"Fixes #1234"`) takes its place, the prefix too, as one change the app can undo as one, where the app tells where its text is (and only where the field still holds what you typed there when it goes in: after a click elsewhere, Tab, Return and the arrows are the app's), and in terminals (and the few fields that don't tell) the next template in the list goes in instead: `["[{title}]({url})", "{arg}"]` is a link in a document and the number in a terminal; a row none of whose templates can go in there (only `[{title}]({url})`, in a terminal) isn't shown. Such rows weren't offered before.

### Fixed

- A `null` for any key in a bundle's `extension.json` (`"completion": null`, `"title": null`) no longer stops the input method each time it reads the extensions: it's taken as not there.
- After a click elsewhere in the text, Tab, Return and the arrows go to the app while suggestion rows are still up, and the rows go; before, the row went in at the old place.
- An extension source whose clone would go in the folder of a source already added (two addresses can share the folder's short hash) is refused, in Settings and by `--add-source`, with the reason; before, its clone replaced the other one's.

## 0.6.7 (2026-10-24)

### Added

- Personal pinyin dictionaries: import or update UTF-8 Rime `.dict.yaml` vocabulary in Settings → Input → Chinese (pinyin), see each file's name and entry count, and remove it. Dictionaries supplement rime-ice, redeploy automatically, and stay on this Mac (words picked from them are learned, and sync with the learned words when that's on). Source files, existing Rime customizations, learned words and fuzzy-pinyin settings are preserved; unsupported files are refused before changes.
- English words in pinyin learn from English mode too: a word you type twice in English mode (after a tap of Shift) comes up among pinyin's candidates from then on, with nothing to do. English mode itself is as it was: the keys go straight to the app and nothing is shown there. A word is the letters between a space or a mark and a space, ⏎, a mark or a tap of Shift back to Chinese; one you edit with ⌫ (while typing it or right after), one with a digit or a mark inside (example.com, don't, abc123), or one with a capital first (a name) isn't learned. The same guards and the same second time as letters put in as typed while typing pinyin: never in password fields, terminals and SSH clients, remote desktops and virtual machines, password managers (a password shown in a plain field there), or apps with No AI; never pinyin, a word rime-ice has, anything that looks like a key or a number or holds one of your hidden words; the first time only remembered in memory. Privacy: every word typed in English mode is now looked at, on this Mac only, and nothing is sent anywhere for it; a word learned is kept in `englishWords` in your config file, and leaves this Mac only when Sync through iCloud is on with the learned words. The switch Settings → Privacy → "Learn English words" turns it off with the rest. Windows doesn't learn from English mode yet.
- Autocomplete (beta): pause while you write and the rest of the sentence shows in gray after the caret; Tab puts it in (only while it shows: ⇧Tab, ⌥Tab and a Tab within 120 ms of it appearing go to the app). Typing along with it shrinks it with no new request; Esc or any other key takes it down (Esc means "not this one": it doesn't come back for that text in that app); ⌘Z right after Tab takes it back, counted as not taken. One switch, Autocomplete (Beta), in Settings → General, the input menu and the menu bar panel (also in a sentence through the settings search's "Change: …", in the interface's languages: "turn on autocomplete", "我要把 auto complete 关闭"; one that only turns it on or off is done as it says without asking a model), off by default. It asks the AI provider picked in Settings → AI, the one commands use, with its model and settings (Bedrock, Claude API, Gemini, OpenAI-compatible); nothing asks first and nothing is kept: the switch says where the text goes, on or off ("Autocomplete (Beta) · Claude API · claude-haiku-5-5", and "Each pause sends the caret's line and up to 200 characters before it in the same language (and 200 after) to …, hidden words removed", sensitive information hidden as for commands), and so does Change's row. A pause sends the caret's line whole and, before it, the most recent sentences in that line's language, up to 200 characters, in their order: sentences end at . ! ? 。！？ and line breaks and go by their script (Chinese with any Chinese character, so "我原本计划明天去hiking，" is Chinese; Japanese; Korean; Hindi; each other script; Latin letters as one), sentences in other languages are left out (a line break where they were), so a Chinese paragraph above an English line no longer has the model go on in Chinese. What it shows is still checked against all the text before the caret, up to 1,500 characters. A small, fast request: 48 tokens back, no thinking where the model can be asked for none (Claude Haiku 5.5, Sonnet 5 and 5.5, Opus 5), the lowest effort otherwise (a model that always thinks, or a reasoning model, may answer too late to show). Where the provider can't answer (no key, the network, a refusal) nothing shows, no other model is asked, and it says so once per text field. With Apple Intelligence picked, the model on this Mac (loaded ahead as a text field takes the focus; where it isn't available nothing shows and nothing is read). Never AllInOneIME Cloud, whose free requests a day are kept for commands: with it picked, the model on this Mac, and turning it on says "Uses Apple Intelligence; set your own AI provider for faster suggestions". After a pause that follows how you type (half as long again as your usual time between keys, at least 350 ms on this Mac, 500 ms with a cloud provider, at most 1.2 s; up to twice as long in an app where you wave suggestions away one after another), only once the line has a word to go on from, only at the end of a line, never while pinyin or a command is being written, in password fields (those Accessibility tells too), terminals, password managers, remote desktops, apps with No AI or while Translate as You Type is on; code editors (Xcode, VS Code, Cursor, JetBrains…) are off. About a dozen words or 25 Chinese characters at most, to the end of the sentence; the last 20 kept, each for its text before and after the caret in its app. In an app where none of the last 30 suggestions was taken it stops by itself and says so once, kept on that Mac only; turning Autocomplete off and on again starts every app over. The gray text stops at the field's edge where Accessibility tells it. What it shows and what you take is counted on this Mac only. In the config: `autocomplete`.
- Suggestions: plugins can complete what you type, as rows in the candidate panel, and ⏎ or Tab puts one in. `@github` (in the plugin library) lists your repositories' issues and PRs after `#`: `#12` shows `#1234 Fix login…`, ⏎ adds `34 Fix login`; in chat apps it adds the issue's address too, and in terminals and code editors it puts in the number alone. A plugin keeps its list on this Mac (refreshed while you use it, every 15 minutes for `@github`) and may also look up what you type after its prefix, from 2 characters on (`@github`: numbers only). `@github <words>` searches the titles in the repositories you set, with your token. Up to 5 rows, the ones you picked before first (by how often and how recently); only what you haven't typed goes in, as you typed the rest. In English and in pinyin (`#` while pinyin is composed puts the words in first; a prefix of letters and a dash, `PROJ-`, typed in pinyin goes in as typed when its dash is typed, and the digits after it are typed). The same keys in every app, chat apps, browsers, code editors and terminals too, and in every input (English, pinyin when nothing is being composed, Code), as in the command list: the first row that puts something in is chosen from the start, drawn selected; ↓ ↑ move it; ⏎ or Tab inserts it; → or Esc hides the rows, and the keys are the app's again until what you type changes (in Slack, `#12` ⏎ inserts the issue, `#12` → ⏎ sends `#12`); digits never pick a row; no rows in launchers, remote desktops and virtual machines. The footer says so everywhere: "Tab or ⏎ inserts · ↑↓ to pick · → or Esc hides". Apps with No AI have them too: no AI is involved. Rows take the place of autocomplete's gray text. What a row inserts is the source's (the plugin's per class of app; a custom command's Insert) unless you choose in Settings → General → Insert (under the Suggestions switch), for plugins' rows and your Suggestions commands' alike (never Code's): with title (`#1234 Fix login`) or with title and link (`#1234 Fix login https://github.com/…/issues/1234`), in every app, terminals and code editors too, less where an item lacks a title or link; an app can have its own under "In these apps" there or in the input menu's This App, over the one everywhere, or Off: no suggestion rows in that app at all. Each plugin's completions are off until you turn them on in Settings → Commands → Plugins, which says what each does and where a lookup sends what you type, with its last refresh, items, last error and Refresh now; a plugin update that changes its hosts, its prefix, its lookup (or when it starts), how it compares (`compare`) or its script turns them off again. Plugins' own preferences (texts, and passwords in the keychain) are there too. Off everywhere with **Suggestions** in Settings → General or the input menu (Code's rows too; on by default, rows showing once there is a source). Failures keep the old list and back off (1 min, 5 min, 30 min, 2 h); five in a row pause the source until Refresh now, an update or a day later. Never in password fields; the lists, what you type and the lookups are never logged, sent to the AI, learned as English words or synced; the lists are cached in `~/Library/Caches/AllInOneIME/suggestions/`, readable only by you, and deleted when their source is turned off or its plugin removed (removing a plugin forgets what you turned on of it: installed again, it asks again; so does an update that changes what you approved). Writing one: `completions` and `preferences` in plugin.json, `load(ctx)` and `query(text, ctx)` in its script ([docs/plugins.md](docs/plugins.md)). In the config: `completionSources`, `pluginPreferences`, `suggestions`, `suggestionsInsert`, and `suggestionsInsert` in an app's profile (both `suggestionsInsert` sync with the settings; the switch, `completionSources` and `pluginPreferences` don't). A program of your own can be a source too, with no plugin to write: a custom command of type **Suggestions** (Settings → Commands → Your Commands) with a prefix (`#`, `PROJ-`) and a program that prints the items, `match⇥title⇥url` lines or the plugins' JSON; run as a `run` command's is, with no input for its list and, with Look up as you type, what follows the prefix as one argument (never through a shell or in its environment). It's yours: no approval, on while it exists, with a plugin source's rows, keys, cache, back-off and pause, and the Suggestions switch; the editor offers Insert as the match, with its title, or with title and link in chat apps (Advanced: the templates), and shows its last update, items, last error and Refresh Now. Typed as a command (`@issues`), it only says what it is. One that comes from another Mac through iCloud runs nothing on a Mac until you allow it there once: Settings → Commands → Your Commands shows it as from another Mac, with the program it would run, and Allow or Remove, and a notice says when one comes; until then it's listed in that Mac's config, in `unconfirmedCommands` (the commands awaiting Allow there, never synced), and Allow takes it off, for that Mac alone; a change of its program on another Mac asks again, and one you make or edit on a Mac never asks there. In the config: `"type": "suggestions"` with `prefix`, `argv`, `query`, `queryMinChars`, `refresh`, `insert` ([README](README.md#suggestions-from-a-program-of-your-own-new)). Windows keeps the settings but shows no rows yet.
- Code, an input for writing code: add it in Settings → Input with Add… → Code, its chip after the input languages ("Code · Python"; never one of them), and pick its language: Python, Java, Go, TypeScript, JavaScript, C or C++. One whose pack isn't installed downloads it first, from the language library and checked against its signed list, as adding an input language downloads its pack (its progress, Cancel and any failure with Retry in Settings); the packs installed (each removable: removing the pack of Code's language removes Code) and the library are in Code's chip. A tap of Shift goes through your inputs: the languages in their order, then Code (Chinese → English → Code), "Code (Python)" said as it comes. The input menu lists Code with its language and changes it there; an app can learn to start in Code (below); the menu bar icon shows `{}` while it's the input. In Code you type letters as in English, with nothing learned as an English word and no autocomplete, and from two letters on the rows offer that one language's keywords and snippets and the words already in the field (`de` → `def`, `define_task`), each saying what it is (`function`, `keyword`); ⏎ or Tab inserts the chosen row at once, as in an IDE, with the same keys as every row (above) in every app, a snippet with its line breaks, its later lines indented as the line you're on, and the caret at the first place to type, in reading order: its first placeholder, left empty for you to type (`def` → `def ():` with the caret after `def `), or its body where that comes first (`try` → the caret in the try block, `except Exception` kept); the other placeholders keep their text; where the app doesn't tell where its caret is, every placeholder's text goes in and the caret stays at the end; in code editors and terminals a snippet puts in its name only. No AI writes code. Translate as You Type doesn't run in Code: a long press of Shift there says so, and while it's on, a tap of Shift goes through the languages only. In the config: `codingLanguage`; Code syncs through iCloud as the input languages do (each Mac downloads its pack). Windows keeps the setting but doesn't type in Code yet.
- The magic key, the symbol commands start with, can be changed in Settings → General from `@` to another symbol: `#`, `%`, `&`, `*`, `+`, `|` or `~` (picked from a menu; symbols that typing needs aren't in it). Command suggestions, nested commands, and custom or plugin commands use the chosen symbol; `@` becomes ordinary text when another symbol is selected. Existing settings keep `@`. The text that names commands follows it too: the panel and notices, Settings, the input menu, the menu bar panel and the installer. It syncs through iCloud with the other settings (a symbol this version refuses never comes in).
- An app's text fields start in the input you keep switching to there: switch with Shift before typing anything in a field, to the same input in two fields of the app in a row, and its fields start in that input from then on, said once ("Slack starts in English from now on"). Only such switches count (never one in the middle of typing); Code counts like a language; learning never changes the default input (the first); to change what an app learned, switch the same way to another input; an app's own starting input from an earlier version (Previous per-app settings, below) still applies until the app learns another. What is learned stays on this Mac (in Application Support, never in the config file, never synced), with what else it learns (the apps where autocomplete stopped or typos couldn't be fixed, the suggestion rows picked, the models that refuse a temperature); what was kept elsewhere before (the apps without typos, the rows picked) moves in, nothing lost.

### Changed

- Voice input is turned off for now; your setting is kept.
- Settings has seven pages and opens on General: General, Input, AI, Privacy, Commands, Advanced and About; the Assistant and Apps pages are gone. Input: the input languages as chips (drag to reorder, ⊗ to remove, "Add…"; the first is the default; Code shows as "Code · Python"), and under them each input's options under its name (Chinese's fuzzy pinyin and personal dictionaries, English's words, Code's coding language and packs; Move Left and Move Right in a chip's context menu). General, from the top: the magic key, picked from a menu of the symbols it can be, and the action key, set as macOS sets a keyboard shortcut (click it, then press the key), both rows like System Settings' own; the menu bar icon and the interface language; Translate to, the rewrite styles, "@improve also translates" and the jargon list (shown with the Jargon style or a list set); Autocomplete (Beta); Suggestions, with Insert and "In these apps"; Sync through iCloud as one status row with a ⋯ menu (Sync Now, API keys and passwords, Remove from iCloud…), the learned words' switch and one switch for hidden words and recent questions. AI: the provider, model, key or AWS profile and Test Connection, the base URL under "More…" (open by itself when one is set). Privacy (new): hiding sensitive information before sending, the words to hide, Apps without AI, what `@agent` takes from Chrome, recent questions (Forget), learning English words, and Learned… (what the input method learned on this Mac, each with Forget, and Forget All). Commands: your commands, `@agent`'s agent, where an `@question` conversation continues, `@note` and `@search`, plugins, script extensions (folders that bring no new commands fold into one row) and extension sources; its icon in the sidebar is no longer "@", the magic key being yours to choose. Advanced: typing out (speed, typos), the candidate layout, "Use the selected text", the config file and the Rime folder. About: the version, updates and checking automatically, Troubleshoot…, Report an Issue… and links.
- The sidebar's search field finds settings as you type, sending nothing, and shows the one picked on its page, outlined. Its last row, "Change: …", asks the AI to change the settings as you wrote, with the preview, Apply and Undo the Assistant page had; nothing is sent until you pick it.
- Check for problems is now About → Troubleshoot…: one green line when nothing is wrong, the checks that passed folded until you click it; problems and warnings still have a row each, above it. What the checks find wrong also shows as a banner at the top of the page it's about, with a dot by that page in the sidebar (red for a problem, orange for a warning), and each button says what it does instead of "Fix" ("Add Key…", "Download", "Open System Settings", "Review Changes…", "Copy Command").
- An app keeps two settings of its own: Insert (General → Suggestions → "In these apps") and No AI (Privacy → Apps without AI), and the input menu's This App has those two. Insert offers Default (each source's own), With title and With title and link, and an app's own can also be Off (no suggestions there; what it inserted is kept for when you pick one again); an "ID only" already set is still used and shown with Restore Default. Where an app starts is learned instead (above). The settings search's "Change: …" sets those two only: asked where an app starts, its rewrite styles or typing out, it changes nothing and says that where an app starts is learned (switch with Shift before typing, in two of its fields in a row) and that rewrite styles and typing out are set for every app; an answer that still sets one of them for an app is refused in its row, with that reason, and never written. The other per-app settings set before (where an app starts, Translate as You Type always on, autocomplete always or never, typing out, rewrite styles) keep working and are listed under General → "Previous per-app settings" (there only while an app has one), where Remove clears them for that app; an app whose suggestions were turned off is under "In these apps", at Off. Nothing in `config.json` is renamed or removed by the update, and those values sync as they did.
- Settings no longer shown keep working: max output tokens, temperature, timeout and Thinking, the kinds of sensitive information hidden, and whether the settings and the jargon list and custom commands sync through iCloud. One set to something other than its default shows its row with Restore Default.
- The command list shows each command by its name alone ("improve"), without the magic key before it.
- The default for the most output tokens is now 2000 (1000 before; a config that had the old default gets the new one).

### Fixed

- ⌘V, ⌘C, ⌘X, ⌘A and ⌘Z work in Settings' text fields (an API key, a token, a command); before, pasting took the context menu.
- Candidates appear and disappear without window animations, including notices and the Translate as You Type chip. Committing a word hides the panel immediately; continuous typing reuses its window, which closes after 400 ms of idle time. This avoids repeated window transitions while typing in apps such as Slack and Notes. An unchanged panel frame no longer triggers another resize or shadow update.
- The input menu reuses the cached config instead of parsing `config.json` for every request. A broken file still shows an error and disables choices that would overwrite it; repairing the file refreshes the menu.
- A choice in the input menu (a rewrite style, the translation language, the default input, Code's language, @improve's translating, Autocomplete, Suggestions, This App's settings) writes only what it changes into `config.json`, as Settings does. It used to write the whole file again, which dropped the keys and per-app fields a later version (or you) had added, and filled in this version's defaults; those now stay as they are, and so do custom commands this version can't read.
- Pinyin's lunar date (`nl` and `NYYYYMMDD`) finds its bundled database in a fresh Rime user folder, copied again when a language pack or app update brings a new one. An existing database of your own is kept, and a copy that can't be made only leaves the lunar dates out: pinyin starts all the same.
- Troubleshoot (Check for problems before) names the error librime logged while the lunar date's database was missing ("Rime: a file it needs is missing: lua/lunar.db (the lunar date)") instead of "error in Rime" three times, and lists each event in the logs once, with how many times it came up in the last week. Once the file is in place (this version puts it there), those lines show as an earlier error that is resolved, not as a warning.
- Troubleshoot's "Accessibility isn't allowed" now says what to do when System Settings → Privacy & Security → Accessibility already shows AllInOneIME on: after an update macOS can keep the permission for the previous version, so turn it off and on again there (Open System Settings opens that pane). The check is the running input method's own permission.
- Models that refuse the temperature no longer fail: reasoning models, and Claude models on Bedrock that won't take it along with top_p ("`temperature` and `top_p` cannot both be specified for this model"). On Amazon Bedrock, the Claude API and OpenAI-compatible services, such a request is sent again once without it, and the model is remembered (in `~/Library/Caches/AllInOneIME/unsupported-temperature.json`, never `config.json`), so its next requests leave it out from the start; Settings → Privacy → Learned… lists them, and Forget sends it to one again. The same for the settings search's "Change: …" and Troubleshoot: on Bedrock they ask with a temperature of 0; with the Claude API and OpenAI-compatible services they send the one set for the provider, if any (as every request there does). Other models still get the temperature you set.
- The settings search's "Change: …" says "Already set that way" only when what is already so is what you asked for. An answer that turns a switch the other way than your sentence says ("turn on typing out" answered with it off, as it is), or only keeps settings your sentence isn't about as they are, now says what wasn't understood: "Couldn't tell whether to turn Type results out on or off", "Couldn't tell which setting that is about". An answer that changes nothing and gives its reason (where an app starts is learned, say) shows that reason instead of "Couldn't turn that into a setting".
- A custom command with a value of the wrong kind in the config (`"minChars": "two"`, `"argv": "ls"`) no longer keeps the whole config from loading: that command alone is refused, Settings → Commands → Your Commands lists it with the reason ("This command isn't used: “minChars” should be a whole number") and Remove, and the rest of the config loads.
- A key press that reaches the input method twice (the same key event handed over again) is typed once on the Mac: the copy gets the first one's answer and nothing else sees it. After "#1" showed GitHub rows, "7" could leave none, the field showing "#17" while the input method had taken "#117".
- The candidate panel no longer jumps to the top-left corner of the page in Google Docs and other Chrome pages: where the page tells the corner instead of the caret, the panel goes where it was last in that field (or that app, or under the pointer) and moves to the caret as soon as the page tells it. Google Docs itself still tells the wrong place after scrolling, for every input method.
- In Code the word you're typing is held underlined, as after the magic key, until you pick a row or end the word, so ↑↓ on the rows never move the caret too in Google Docs, Slack, VS Code and other Chromium and Electron apps: ⏎ or Tab puts the chosen row in its place, → or Esc puts the word in as typed, and a space, a mark, an arrow or a shortcut puts it in and then does what it does in the app. In terminals and password fields the letters go straight in as before.

## 0.6.6 (2026-10-20)

### Added

- English words in pinyin: type a few letters and the English words they start come up among the candidates (bedr → Bedrock; bedrock → Bedrock first). Besides rime-ice's own: yours, the English terms of your jargon list, and about 220 product and technical words rime-ice lacks (Bedrock, SageMaker, DynamoDB, LangGraph…). The same letters put in as typed twice while typing pinyin (bedrock ⏎, or a tap of Shift) are learned, with no command (the first time they're only remembered, until the app quits): never in password fields, terminals and SSH clients, remote desktops and virtual machines, or apps with No AI, never pinyin (rime-ice's corrected spellings and your fuzzy pinyin too), nothing that looks like a key or a number or holds one of your hidden words. Settings → Input → Chinese (pinyin) → English Words lists yours, to add (what looks like a key, a card or phone number or an IP address is refused; one it learned becomes yours) and remove, with the switch "Learn the English words you type". They sync through iCloud with the learned words, merged by their letters; past 2,000 the oldest learned go first, never one you added. A Mac updated from 0.6.5 takes the words and the switch your other Macs have, never puts its defaults over them. Nothing is deployed again for a word added. In the config: `englishWords`, `addedEnglishWords`, `learnsEnglishWords`.

### Fixed

- Slack and other apps built on Electron or Chromium: holding Shift turns Translate as You Type on and off there too, a tap of Shift switches the input language once (it could switch twice when the page was busy), and a tap of ⌥ runs the action key. These apps hand each press of a modifier key to the input method twice; the copy is now told apart (tested with an Electron app built like Slack's).
- Settings → Assistant on Apple Intelligence: no more "context too long" error. The request is fitted to the on-device model's context (only the settings the sentence is about when the whole doesn't fit); when even that doesn't fit, your own AI provider answers instead and the page says so before sending, or the page says what to do. When you ask for a provider by name ("use Bedrock") and the on-device model answers with another, that change isn't offered. An AWS account number in a Bedrock model or profile name is not sent to other providers.
- Apple Intelligence's "too long" message in every interface language.
- `@translate` with nothing to translate into but the sentence's own language (English alone, as on a new Mac with no other language): Settings no longer opens by itself. Opened from the key, the window either took the focus at once, which hid the notice and put `@translate …` into your text as typed, or, where macOS kept the focus in your text, came up without it, with nothing on the notice saying so. Now the notice stays and names the page: "No language to translate into yet: ⏎ opens Settings → Translate & Rewrite to add one". ⏎ (or Space) on it puts the sentence in as typed and opens that page with its Add… outlined; a language picked there works at once. While no language other than the ones you type is added, the page says so under Languages.
- Translate as You Type with only the languages you type to translate into (English alone): it no longer turns on and then does nothing, but says there's no language to translate into, and where to add one. With one added after English (French), it translates into that one at once, not into English: until you pick a language on its chip, the language you type is passed over when it's the only one. The same when the language it translates into is removed in Settings while it's on: the first one left that what you type can be translated into, else it turns off and says where to add one (it stayed on into English, doing nothing).

## 0.6.5 (2026-10-18)

### Added

- `@reply` writes three replies to the message you're answering, in their language, in the tone of the app: `@reply politely decline`. Give it the message by selecting it, copying it, or taking a screenshot (⌃⇧⌘4, or WeChat's own) and pressing ⌃V in the draft. The screenshot is read on this Mac and only its text is sent. ⌘R gives three more. A screenshot pasted into any other command works too: `@translate` ⌃V translates it. Your own `@reply`, if you had one, is now `@myreply`.
- Snippets: a custom command can now insert text you saved, such as a signature, an address or a meeting link: `@sig` ⏎. Placeholders: `{input}`, `{name?}` blanks filled from what you type (separated by commas), `{clipboard}`, `{selection}`, `{date}`, `{time}` (with `{date:FORMAT}`), and `{cursor}` for where the caret ends up. Write `@sig` inside another command's text to include it. Create them in Settings → Custom Commands → Insert text. Extension sources can ship them (`snippets` in `extension.json`). A custom command of a type this version doesn't know is now kept in the config file as it is, and its name stays taken. **Update every Mac that syncs through iCloud:** 0.6.4 can't read the custom commands once one is a snippet, and if you then add, edit or delete a custom command on a 0.6.4 Mac, its list replaces the one in iCloud and the snippets are gone from your other Macs too.
- API keys and passwords can sync through iCloud Keychain, end-to-end encrypted: Settings → General → Sync through iCloud → "API keys and passwords" (off by default, `iCloudSync.keys`: turning on sync alone moves no key). Turning it on moves this Mac's keys from the login keychain into iCloud Keychain, so macOS no longer asks for the login password for them after updates; turning it off copies them back into the login keychain and leaves them in iCloud Keychain for your other Macs. Keys that don't sync stay in the login keychain, as before. When two Macs have different keys, the one saved last wins; the other is kept in its Mac's login keychain as a replaced copy that is never used ("AllInOneIME replaced API key", named "… (replaced)"; one per key, a later one replacing it), and Remove… on that Mac deletes it. Removing a key while syncing removes it on every Mac that syncs keys; a Mac with key sync off, or one still on 0.6.4, keeps its own copy and puts it back if it turns key sync on later (the question says so). On a Mac with key sync off, Remove… removes it only on that Mac. A key that needed your login password when it was to move stays in the login keychain, and can come back if you allow it when macOS asks. The AllInOneIME Cloud sign-in stays in each Mac's login keychain. While keys sync, older versions and `allinoneime-cli` don't see them in the keychain; shell variables still work.
- Translate as You Type (a prototype to try): hold Shift on its own for 1 s to turn it on or off (a hint at 0.5 s; a
  tap of Shift still switches the input language), with a notice near the caret for about 1.5 s naming the language it
  translates into ("Translate as You Type on: Chinese → English · hold Shift again to turn off"); while it's on, the
  menu bar icon carries a small dot. What you type collects into a draft, and ⏎ translates it and inserts the
  translation at once, with no candidates and without sending it: into the language picked last on its chip, in every
  app and after a restart (until you pick one, or once that one is no longer a translation language: your first
  translation language; the language you type has no say). The chip, "ZH → EN" (「中 → 英」 in the Chinese interface),
  shows near the caret while it's on, in the candidate panel (it never takes the focus): click "ZH" to switch the
  input language as a tap of Shift does, "EN" for a list of your translation languages to pick another at once. ⇧⏎
  inserts the draft as typed, Esc while it's translating keeps the draft (⌫ deletes a character from it), and a
  failure keeps it with a notice (⏎ tries again). The tone follows the app: its first rewrite style, else casual in
  chat apps, formal in mail apps, natural elsewhere. There is no command for it. Switching apps (to one with no text
  field too) turns it off, with no notice, unless the app has "Always Translate as You Type" in Settings → Apps
  (`translateAlways`). In an app with No AI or during secure input, text goes in as typed. Its request is one of its
  own: every other prompt is unchanged.
- Script plugins get the input method's language: the app calls `run(input, {language})`, `language` being `"zh"` or `"en"` as its own interface shows (config `uiLanguage`, else the system's). Plugins with `run(input)` work as before; nothing else is passed.
- `@agent` in Google Chrome takes the page along, so you can ask about what's in front of you: `@agent why is this blocked` on a pipeline page, `@agent why doesn't this work` in a sign-in form. After what you typed, the agent gets the address and title, the field you typed in (its label, whether it's marked invalid) with its form or section, ★ marking where you are, the selected text, and what's visible in the window; with the focus in the address bar, the section under the mouse pointer. Never a password field, never the whole page: the agent decides whether the question is about that spot or the page, and can open the address in your browser for more. It needs Accessibility; Chrome builds its page tree for it only while `@agent` is being written there (its accessibility is turned back off after). The notice says "with the page “…”". Settings → Agent → "@agent and @reply take the Chrome page along" (`agentPageContext`, on). `AllInOneIME --page-context` prints what it would take along from the Chrome page in front.
- Sync through iCloud: Settings → General → "Sync through iCloud" (off by default) keeps your settings, jargon list, custom commands and the words pinyin learned the same on all your Macs, through your own iCloud Drive (`AllInOneIME/` there): no other sign-in, nothing through our servers. Each part has its own switch: Settings, Jargon and custom commands, Learned words (Rime's user dictionary, through librime's own sync) on; Hidden words (iCloud Drive is end-to-end encrypted only with Advanced Data Protection) and Recent questions off. Each setting carries when it changed and on which Mac, and the newest change wins setting by setting (per-app settings app by app; removing one is a change too); a Mac turning sync on takes the settings in iCloud already and merges its collections with iCloud's (recent questions, hidden words, custom commands by name, jargon lines), and one turned back on after a while off takes what iCloud changed meanwhile and sends only what it changed itself; a Clear of the recent questions clears them on every Mac. It syncs when the input method starts, about 5 s after a change, when iCloud brings one from another Mac and on Sync Now (the learned words every 30 minutes, after a pause in typing); the status line says "Last synced 2 min ago", "Waiting for iCloud…" or the error. A value this Mac can't use (a provider without a key here, a value out of range) isn't applied, and Settings → Assistant's Check for problems says which; a file iCloud hasn't downloaded yet is waited for, never taken as empty; an unreadable `settings.json` is set aside, never overwritten; settings of a newer version are kept. Never synced: keys and passwords, extension sources, extension folders and plugins, window state, the sync switches. Without iCloud Drive the switch says to turn it on in System Settings → Apple Account → iCloud, with a button there. "Remove from iCloud…" (asked first) moves the folder to the Trash. Settings → Assistant can turn sync on or off (the opt-ins only in Settings → General), and its Check for problems checks it. In the config: `iCloudSync`.
- The interface in seven more languages: 繁體中文 (Traditional Chinese), 日本語, 한국어, Deutsch, Français, Español and Português (Brasil). It follows the system's preferred languages (a region in its language: de-AT is Deutsch; zh-TW and zh-HK are Traditional Chinese; Portugal gets Brazilian Portuguese), or the language picked in Settings → General, where each is listed in its own language.
- @note can save elsewhere: Settings → Plugins → Notes (@note) → Save to: Notes (as before), Notion (an integration token kept in the keychain, and the link of a page or database; Test checks both), or a folder of Markdown files (an Obsidian vault or any folder; a file per note, named after its first line). The notice says where the note went, and the menu bar panel opens it there. During secure input, @note doesn't send to Notion. In the config: `notes`.

### Changed

- A recorded action key is now also saved by its place on the keyboard, so it is the same key on any keyboard or system; older versions still read it.
- The interface is ready for more languages (its text goes through a String Catalog). Its language is the one picked in Settings → General, else it follows the system's preferred languages (System Settings → General → Language & Region): the first of them the app has.
- Change settings in a sentence and Check for problems moved to Settings → Assistant, the page Settings now opens on (it no longer comes back to the page shown last). Write what you want ("translate into Japanese and English", "candidates in a column") and press Preview (or ⌘⏎): each change shows old → new, Apply writes them and Undo puts them back within 10 minutes. The checks run as the page appears; Check runs them again with Test Connection, and with something in "What's wrong? (optional)" the AI explains the likely cause. A row that can be fixed has a Fix button: settings changes go through the preview above, the rest act at once. The same checks, rules and privacy as before. The input menu's "Add Languages…" items open the page with the languages.

### Removed

- `@config` and `@doctor`: use Settings → Assistant. Typed, they are now unknown commands, and a custom command, a plugin or a script extension may take the names.
- The built-in `@calculate` is removed: the calculator is now the `@calculator` plugin in the plugin library (Settings → Plugins → Browse Library…). It works offline, with the same rules as before. Inside a sentence, write the expression without spaces or quote it: `@reply the total is @calculator 23*17 dollars`, `@calculator「2 * pi」`.

### Fixed

- Web pages read for the AI no longer keep runs of blank space: spaces, tabs and no-break spaces in a row inside a line become one space.
- Stricter checks of the script an extension bundle (`extension.json`'s `"script"`) or a plugin (`plugin.json`'s `"script"`) names: a path that starts with a drive letter (`C:x`) or a backslash (`\x`, `\\server\x`) is refused, like one that starts with `/` or climbs out with `..`: a script must be a file inside its bundle's folder as written. An extension source's bundle path that climbs out of the repository with `..` loads nothing, as before (other paths, `/x` too, are folders of the repository), and now so does one with a NUL character in it. A language pack with a Windows program or script in it (`.exe`, `.dll`, `.bat`, `.ps1`, …) is refused as code, like one with a `.sh`. Extensions, plugins and packs that worked before still do.
- An extension bundle's commands keep their other paths inside the bundle too, from the script's folder as written: an `icon` image, a `status` program given as a path (`./left.sh`) and a `currentDirectoryPath` that isn't `~/…` or absolute. One that leads out (`../icon.png`, `/usr/bin/pmset`) is a bad value: the command doesn't load, and Settings says why. A `status` program named alone (`date`) is still looked for in the script's folder, then on the PATH. The review before Enable now also shows what each command's status line runs. Your own single scripts and Raycast scripts are unchanged.
- Sync through iCloud no longer loses a change while a Mac is turning sync on, or back on: another Mac's newer edit, a setting you save in Settings meanwhile (or right after), and custom commands or hidden words added on either Mac are all kept. A custom command or hidden word deleted on one Mac stays deleted on the others, also after more edits on top. (In three cases a deleted one comes back once, and deleting it again sticks: it came from the first Mac to turn sync on, and that Mac was asleep while another Mac merged its list in; it was deleted on a Mac still on 0.6.4; or a Mac still on 0.6.4 brings it back.)
- Settings: saving a custom command whose name another Mac took meanwhile keeps the editor open and says the name is taken, instead of closing with your command lost. Editing the hidden words no longer brings back a word another Mac deleted while the field showed it. Of two custom commands with the same name (a config edited by hand), Delete and Edit act only on the one you clicked.

## 0.6.4 (2026-10-16)

### Added

- Amazon Bedrock with every common kind of AWS profile, refreshed by itself, in the AWS CLI's order within a profile (a role, SSO, the credentials file's keys, `credential_process`, the config file's keys): static keys as before, `credential_process` (`credential_process = /usr/local/bin/my-creds --profile dev`: split like a shell command and run without a shell, with your login shell's PATH, in your home folder, 60 s at most), a role (`role_arn` with `source_profile`, chains too, a profile naming itself with its own keys, or `credential_source = Environment`; `role_session_name`, `external_id`, `duration_seconds`; STS in the profile's region), SSO (`sso_session` or the older `sso_start_url`, with the sign-in the AWS CLI cached, only read), and for the profile "default" (or none) the keys in your shell's environment first, as the AWS CLI takes them (never for a profile you name); `AWS_CONFIG_FILE` and `AWS_SHARED_CREDENTIALS_FILE` are followed. Credentials that expire are kept in memory only and fetched again 5 minutes before they do, in the background when a request comes with less than 10 minutes left; requests at the same time wait for one fetch; Bedrock answering that they expired gets them fetched again and the request sent again, once. Settings → AI Provider lists each profile with its kind ("dev — Role via base") and says of the chosen one when its credentials expire ("Role via base: credentials expire at 15:30", "SSO (signed in until 18:00)"); Test Connection fetches fresh ones through the whole chain; `@doctor` reports the kind, the expiry and a failed refresh. An SSO sign-in that ended says "SSO sign-in expired: run aws sso login --profile X" (Copy Command and Open in Terminal in Settings, the command to copy in `@doctor`); a profile with `mfa_serial` says to use `credential_process` or SSO instead, since an input method can't ask for an MFA code; `credential_source = Ec2InstanceMetadata` or `EcsContainer` says why it can't work on a Mac. Programs run and AWS is asked only when a request or Test Connection needs credentials, never to list profiles or for `@config`; nothing secret is logged or shown.
- `@config`: change settings by describing them (`@config output languages English and French`, `@config 微信里用中文，邮件里语气正式一点`, `@config candidates in a column`, `@config use Claude`). ⏎ shows the changes in the candidate panel, a row each, old → new, with the labels Settings uses; ⏎ (or 1) applies them, Esc cancels, typing more and ⇧⏎ refines them, and ⌘Z on the confirmation or `@config undo` within 10 minutes puts back exactly what changed. Only an allowlist can change: the languages, rewrite styles, candidate layout, typing out, the selection, recent questions, hiding sensitive information (words only added), updates, per-app settings (apps found by name) and the provider's non-secret settings (provider, Bedrock profile and region, a known model, an `https://` base URL); keys, custom commands, extensions, plugins and anything that runs programs are refused with the reason (a value that looks like a key is never shown, nor the model's note with one), and every change is checked as Settings checks it (a language pack that isn't installed points to Settings). A provider without a key (none in the keychain or the shell) isn't switched to: its row says the key is needed and applying opens Settings at its key field (choose it there once the key is saved); with a key it switches and Test Connection runs. A key typed into the sentence is never sent. It runs on Apple Intelligence whenever this Mac has it (held to the allowed settings, with lookups for your apps, AWS profiles and language packs), else on your provider; the request holds only the allowed settings' current values.
- `@doctor`: checks the setup on this Mac and fixes what it safely can. ⏎ lists the results, ✗ problems first, then ⚠ and ✓, a row each with a short fix: the input method, the AI provider (key saved or Bedrock credentials found, never read; Test Connection; Apple Intelligence), permissions (asked of macOS without a prompt), secure input, language packs, `config.json`, extensions and plugins, updates, and recent errors in the app's logs. A digit previews that row's fix in `@config`'s preview and ⏎ applies it; ⏎ on the list fixes the safe ones (settings repaired, the input method enabled again); settings changes undo like `@config`'s, and nothing deletes your data or touches a key. In an app with no AI the checks still run and only the question is refused. `@doctor <question>` then has the AI explain the likely cause and suggest fixes, on Apple Intelligence when available (the checks are its tools), sending only the check results (paths as ~, keys removed) and the question; ⏎ still applies only the safe fixes.
- `@question` conversations: once an answer is in, type the next question and press ⇧⏎. The panel grows into the conversation, earlier rounds dimmed as Q / A rows and the next question's line on top with its round ("question 2/5 › …"); it grows to about half the screen, then scrolls. Every round's answer can be inserted (its digit 1–5, ↑↓ then ⏎, a click; the latest is selected) and ⌘C copies the selected one; Esc clears what you typed, then goes back one round. Each follow-up is sent as a normal conversation (the questions and answers so far, then the new question); the first question is sent exactly as before. With Apple Intelligence on this Mac a long conversation is fitted into its small context (older answers shortened, then the oldest rounds left out) and the panel says "earlier rounds shortened". Up to 5 rounds (`questionRounds` in the config, 2–10).
- Continue an `@question` conversation in Claude or another AI: after the last round the next question's line becomes "5 rounds in: continue in Claude or another AI", and ⌘⏎ shows the same choices at any round. ⌘1, ⌘2 … pick a coding agent installed on this Mac (the one `@agent` hands to first, then Claude Code, Gemini CLI, Kiro CLI or your own command, each an interactive session in Terminal started as `@agent` starts it; one that isn't installed isn't shown), Claude or ChatGPT on the web (the conversation filled in, or on the clipboard when it's long), Gemini on the web (on the clipboard), or copying the conversation as Markdown; what you type then is the first message there (only ⌘1–⌘9 send it; ⇧⏎ there opens nothing). A question about selected text takes that text along as a quoted block of its own. Which ones and in which order: Settings → General → "Continue a conversation in" (`questionContinueIn`); its "@agent's agent" (`agent`) follows the agent picked for `@agent`, and an agent not installed right now keeps its place when you edit the list. The conversation goes, as shown, only to the service you pick.
- Recent questions keep a whole conversation under its first question, and picking it shows its rounds to go on with; files from 0.6.3 load as before.
- Extension sources: install a script-extension bundle from a Git repository and keep it up to date from there. Settings → Custom Commands → Extension Sources → "Add from Link…" takes an `ssh://`, `git@host:`, `https://` or `file://` address (optionally a branch, the bundle's folder in the repository, a tag or commit to pin to), clones it shallow with your own git and SSH setup (keys, agent, ~/.ssh/config, your own ssh command; no terminal and no prompts, 60 s a call) into a staging folder under `~/Library/Application Support/AllInOneIME/Sources/`, and shows what the bundle holds before anything loads: its commands with what they output and the programs they run, its preferences, the commit, under "This source isn't signed: it will run programs from <address>". Only Enable puts it in place and adds it to the extensions; Cancel deletes the staged clone. Only reviewed code loads: a source folder in a copied config isn't loaded until it's reviewed here. Sources are checked once a day (and about 30 s after the input method starts) unless turned off (`autoCheck`) or pinned: "N updates" with the new commits and a badge on the page, and nothing changes until you click Update, which fast-forwards with hooks off (a force push needs the review again: Re-clone shows it). Errors show git's own words, a hint to try `git ls-remote` in Terminal, and your own `authHint`. Remove moves the clone to the Trash and keeps the bundle's preferences. From a terminal: `--add-source`, `--update-sources`, `--list-extensions`. In the config: `extensionSources` (`url`, `path`, `branch`, `pin`, `autoCheck`, `authHint`). An added folder that is itself a bundle (has an `extension.json`) now loads as that bundle.

### Changed

- `@claude` is now `@agent`, and it hands the text to the coding agent you pick in Settings → Agent, a page of its own: Claude Code (the default, as before), Gemini CLI, Kiro CLI, or a command of your own (`agentCommand`, what you typed added as its last argument). Claude Code still runs in the background if you like (`@tasks` lists those tasks); the other agents open in Terminal with what you typed as their first message. An agent that isn't installed isn't offered; the page shows whether each one is, how it starts, Claude Code's background tasks and the custom command. The prompt always reaches the agent whole, however long. `@claude` is no longer a command (a command of your own may use the name); how often you used it carries over to `@agent` in the command list. An `@question` conversation can go on in each agent installed, this one first (⌘1). In the config: `agent`, `agentCommand`. A command of your own or a plugin named `agent` is now hidden by it (as with every built-in name): rename it.
- ⇧⏎ sends a follow-up or a refine; ⏎ always inserts. After AI results, what you type goes into a follow-up line (the next question after `@question`, an instruction after `@improve`, a prompt command or the rewrite of a selection), and ⇧⏎ sends it; ⏎ inserts the selected result, also with a follow-up half typed. With nothing typed, ⇧⏎ inserts what you typed as is, as everywhere.
- A saved answer of `@question` is asked again with ⌘R (it was R), so a follow-up on it can start with any letter; on a saved conversation ⌘R asks its latest question again.
- In `@question` results, 0 no longer inserts the question: the digits pick the conversation's answers.
- `@translate` no longer refines: type to edit the text and translate again (letters after its results continue the sentence, ⏎ translates it).
- `@question` no longer makes up live information: asked about the weather, news, prices, scores or anything "today", it says it can't check live data and gives what general guidance it can.
- Custom commands named `config` or `doctor` are now hidden by the built-in `@config` and `@doctor` (Settings → Custom Commands says so): rename them to keep using them.
- Removing a saved key is a choice of its own: "Remove…" asks first, with Cancel as the default (⏎); a key field left empty, submitted, closed or filled with spaces never removes a key. Saving and removing a key are logged (which key, never the key itself).
- Every key row (AI provider keys, the web search key, extension passwords) says whether a key is set, in the row: "✓ Saved · ends in a1b2" (its last 4 characters, kept with it when saved, so showing them never reads the key; keys saved before show "✓ Saved") with Replace… and Remove…, "✓ From $OPENAI_API_KEY" for a key in your shell, or "No API key yet" in orange with the field to paste one. With a key saved, the paste field appears only after Replace…, so an empty field never stands for a saved key.
- A key asked for another provider than the one in use (`@config`, `@doctor`) opens a small sheet on Settings → AI Provider: paste it, then Save, or Save and Use to switch to that provider (Test Connection follows); Cancel and Esc change nothing. Nothing about another provider is drawn on the current provider's page any more. `@config`'s row for a provider without a key now ends "you can switch to it there".
- Settings writes `config.json` only when a setting changes: a provider's default base URL or model is the field's placeholder, so entering the field, pressing ⏎ on it or closing the window no longer writes the default into the file as if you had set it.
- Words added to hide (`@config also hide …`, or a hand edit) while Settings → AI Provider shows the list are no longer dropped when you leave the page or close the window: the list follows the file until you edit it, and an edit there keeps words added elsewhere meanwhile. An extension's text setting follows the same rule.
- A save from Settings writes only what was changed in the window, down to one app's settings and one switch of hiding sensitive information: something `@config` (or a hand edit) wrote while Settings was open and hadn't read yet is no longer put back, and Settings then shows it.

### Fixed

- The installer's last step no longer says to set up Amazon Bedrock first: a new install starts on AllInOneIME Cloud (sign in; 20 free requests a day), or Apple Intelligence on a Mac that has it, with no account. Signed out of AllInOneIME Cloud, or out of requests for the day, the message suggests `@config use Apple Intelligence` only where Apple Intelligence runs; elsewhere, signing in or a key of your own.
- Bedrock with a role, SSO or `credential_process` profile no longer needs temporary keys copied into `~/.aws/credentials` and refreshed by hand: such profiles were refused before ("only static access keys are supported"), and now their credentials are fetched and renewed automatically.
- `@` typed right after a letter, a digit, `.`, `_` or `-` is just text: `bob@example.com` and `ssh user@host` type as usual, with no command list, in every app, terminals included.
- In a terminal (Ghostty), → or ← on a lone `@` no longer makes it vanish, and `.`, `:`, Space or a letter typed after it is no longer lost: the `@` stays as typed and the list closes (the arrow then only closes the list).
- A digit after `@` that numbers none of the five rows shown (0, 6–9) goes in as typed instead of picking a command that isn't shown.

## 0.6.3 (2026-10-15)

### Fixed

- Opening Settings no longer asks the keychain ("AllInOneIME wants to use your confidential information…") for the keys of services you don't use: whether a key is saved is told without reading it, a key is read only when a request needs it, and once allowed it isn't asked for again until the input method restarts or the key changes.
- Settings → Custom Commands no longer fills with orange "the name is taken" and "Another bundle with this name is loaded" warnings when several copies of a folder are on the Mac (git worktrees, a copied repository): from a folder Spotlight found, only its Raycast Script Commands are loaded now (not its `@allinoneime` scripts or bundles; add the folder to use all of it), byte-identical copies of a script or bundle are skipped with one grey line ("Skipped N identical copies"), and found folders since removed drop out of the list.

### Changed

- AllInOneIME is signed with a Developer ID (MicroZ LLC) and notarized by Apple: the installer opens like any app downloaded from the internet (macOS asks once whether to open it), with no more allowing it in System Settings → Privacy & Security → Open Anyway. The disk image is notarized and stapled, and the apps in it and in the in-app update are signed with the same Developer ID.
- Pinyin and Hindi candidates are side by side by default now (Horizontal), like the system's own input methods: ← → choose, ↑↓ (or - =) turn the page. This also applies after updating, unless you choose otherwise: for the column as before, choose Vertical under Settings → Input → "Candidate layout" (`"candidateLayout": "vertical"` in the config).
- In the @ command list, a command whose name is exactly what you typed comes first: `@rep` lists your own `@rep` before `@reportissue` and `@reply`, however often those are used.

### Added

- Refine the results: while the results of `@improve`, `@translate`, `@question`, a prompt command or the rewrite of a selection are up, type a follow-up instruction (`shorter`, `warmer`, `more formal`, `add a joke`, `in Japanese`, `用更口语的说法`; pinyin works, Shift switches languages) and press ⏎: the AI gets the original request, the results shown and your instruction, and the new results replace them in the same panel, in the same rows. Refine again and again; the panel's top line lists the steps ("Refined: shorter · more formal"), and a row can be picked at any time as usual. A letter starts the instruction ("refine › …" at the top of the panel) once the results are complete (typing while the first results stream in continues the sentence, as before); with none typed, digits, Space and ⏎ pick as before. While a refine runs, the next instruction can already be typed: the refine goes on, and ⏎ runs the next one once its results are in. Esc clears the instruction, then goes back one step to the results before the last refine (during a refine, it stops it), then to the sentence; ⌫ on an empty line steps back the same way. On selected text the pick still replaces exactly the selection, untouched until then. A refine that fails, or is refused during secure input, leaves the results as they were with the instruction ready to try again; the same refine of the same results comes from the cache. The requests for everything else are unchanged.
- Commands on the selected text: select text in any app, type `@improve`, `@translate`, `@question` (or another command that takes text) and ⏎, and the command works on the selection; the result you pick replaces exactly it. The selection stays as it is, still selected, while you type: the command is written in the candidate panel instead of the text field, its first line what you type (pinyin too) and the next what it works on ("On the selection: “…” (N characters)"). Esc, ⇧⏎, clicking elsewhere or secure input turning on leave the text as it was, with no `@improve` typed over it; changing the selection meanwhile cancels the command. Text typed after `@improve` / `@translate` is an instruction (`@translate ja`, `@improve more formal`), answered as one rewrite that keeps the text's paragraphs (as is a selection of several lines); after `@question` it's the question about the selection. `@open`, `@claude`, `@tasks`, `@settings`, `@reminder`, `@imessage` and script extensions don't use it. Read through the text input system, or with the Accessibility permission where an app doesn't tell it (only if AllInOneIME already has it; it never asks); up to 5000 characters; never during secure input or in a terminal; only how it was read and its length are logged. On by default: Settings → General → "Use the selected text" (`useSelection` in the config).
- Updates from inside the app: Settings → About → Check for Updates, and "Check for Updates…" in the input menu. When a new version is out, About says so with what's new (and one quiet line in the menu bar panel; never a dialog); "Update to <version>" downloads it, checks it, installs it and restarts the input method, keeping your settings, language packs, learned words and extensions. AllInOneIME looks once a day by itself, in the background, and never goes online because of a key you press ("Check for updates automatically" under About, `checkForUpdates` in the config, on by default); nothing is installed until you click.
  - The update information (https://allinoneime.com/update.json) is signed with a key of its own, for releases only, and checked with the public key built into the app before it's read; the download comes only over https from allinoneime.com or the GitHub release, and is installed only once its size and SHA-256 match, both apps' bundle IDs, versions and code signatures check out, and the new input method starts. An older or the same version is never installed.
  - The old apps are moved aside, not deleted, until the new ones work: if anything goes wrong on the way, the version you had is put back and registered again, and About says what happened.
- `@reportissue`: report a problem without leaving the keyboard. It opens GitHub's page for a new issue in your browser, what you typed after it as the title, with "What happened / What you expected" to fill in and the details that help: the app and macOS versions, the Mac's architecture, the interface and input languages, the language packs installed, the kind of AI provider (and the model, if it's a public one), the action key, and how many custom commands, plugins and extensions you have (never their names, your text, paths or keys). ⏎ shows all of it in the candidate panel first, ⏎ again opens the page, Esc goes back; you submit it on GitHub. Also "Report an Issue…" in the input menu and in Settings → About. (thanks [@jiwenwumc](https://github.com/jiwenwumc))
- "Candidate layout: Vertical / Horizontal" on the Input page of the settings, under the input languages (`candidateLayout` in the config). Horizontal, the default, puts pinyin and Hindi candidates in a row, the highlighted one in a pill; Vertical is the column of 0.6.2 and earlier. The @ command list and the results are always vertical. (thanks [@jiwenwumc](https://github.com/jiwenwumc))
- "Make occasional typos and fix them" under "Type results out" in Settings → General (`typeOutMistakes` in the config, off by default): a result typed out now and then hits the key next to the right one on your keyboard layout and notices a few letters later, types a letter or a space twice, or takes a short word back and types it again, each deleted at once and typed right. A few in 100 characters, never two close together, never at the start of a line; in code, web and email addresses and numbers only a wrong letter or digit, fixed at once; Chinese, Japanese and Korean only hesitate, never with a wrong character. In a field that takes typos back (Apple's text views, browsers, most editors), typed to the end (or the rest at once with another key) the text is exactly the result; Esc or leaving the field mid-typo takes the typo out first, leaving an exact start of it; a cursor moved mid-typo gets the typo taken out where it was. Never in terminals, nor in apps that don't tell the input method where the cursor is; the first typo each time is a plain one (a wrong letter, corrected in one go) until the field has taken one back, and while a typo shows, the field is checked before every key. A field that ignores where to replace text keeps that first typo (the text one character off, also after Esc or another key), and its app gets no typos again, until "Forget apps where typos couldn't be fixed" under the switch.
- Per-app settings: Settings → Apps gives an app its own starting input language (Slack in English, WeChat in pinyin), its own rewrite styles for `@improve` (Mail formal, Slack casual), typing results out on or off, and "No AI in this app", where `@improve`, `@translate`, `@question`, `@claude` and prompt commands send nothing and say so, while typing and the other commands work. Each is optional and follows the setting for every app when unset. "Add App…" lists the apps typed in lately or picks one in /Applications; the input menu has "This App: <name>" with No AI, Type Results Out and the starting language. In the config: `appProfiles`, by bundle ID; `@reportissue` counts them, never naming the apps.
- Click a row of the candidate panel to pick it, as its digit would: a pinyin or Hindi word, a command in the @ list, a result, a file `@open` found (as you type too), a recipient, a row an extension listed. The row under the pointer is highlighted, and the text field keeps the focus. (thanks [@jiwenwumc](https://github.com/jiwenwumc))
- `@question` lists your recent questions: with nothing typed after it, the candidate panel shows the last 5 you asked, newest first, and typing narrows them down (words anywhere in the question, any case, Chinese too). A digit, ↑↓ then ⏎, or a click shows a question's saved answer at once, without going online, to insert (⏎, Space) or copy (⌘C) as any answer; R there asks it again for a fresh answer, which takes the old one's place. With no match, or nothing picked, ⏎ asks what you typed, as before. The questions, answers and times are kept only on this Mac, in `~/Library/Application Support/AllInOneIME/recent-questions.json` (readable only by you), 5 at most; nothing is kept during secure input, and questions asked on selected text aren't kept (their answer is about the selection). Settings → General → "Remember recent questions" (`rememberQuestions` in the config, on by default) turns it off and deletes them; "Clear" deletes them.
- Apple Intelligence on this Mac as an AI provider (macOS 26 and later): choose "Apple Intelligence (on this Mac)" under Settings → AI Provider and `@improve`, `@translate` and `@question` run on the model built into macOS, with no key, no cost, and nothing leaving the Mac (`"provider": "apple"` in the config). It gets the same prompts as the other providers, with only the examples in the sentence's own language. The model is small (about 4K tokens of context, 8K on macOS 27; fewer languages): a text too long for it or a language it doesn't speak says so, and its results are below the cloud models'. On a Mac where it can't be used it is greyed out with the reason (not supported, turned off, model not ready) and a button to System Settings → Apple Intelligence & Siri; before macOS 26 it isn't listed. Test Connection works with it, and `@reportissue` reports the provider as "apple".
- Hide sensitive information from the AI (Settings → AI Provider → Privacy, off by default): before any request goes out, with every provider including AllInOneIME Cloud, email addresses, phone numbers, payment card numbers (Luhn-checked), API keys and tokens (`sk-`, `sk-ant-`, `AKIA…`, `ghp_`, `xox…`, long random strings), IP addresses and words you list (a codename, a name) are replaced on the Mac with placeholders such as `[EMAIL_1]`; the results get the real values back before they're shown or inserted, and the panel says "2 items hidden from the AI". A result whose placeholder the model changed beyond recognition is marked "⚠ placeholder changed". Each kind has its own switch; names and addresses aren't recognized (list them as your own words). Applies to requests to your AI service (prompt commands and prompt plugins included); `@claude`, plugins that fetch from a website (`@stock`) or open one (`@x`) and script extensions send text as typed. `@reportissue` says only whether it's on. In the config: `redaction`.

### Upgrading

- 0.6.3 is signed differently from earlier versions (with a Developer ID instead of ad hoc), so the keychain doesn't yet know it as the app that saved your keys: the first time it needs each one (an API key, the AllInOneIME Cloud sign-in, an extension's password), macOS asks for your login password. Enter it and click "Always Allow"; it isn't asked again, also after later updates. Amazon Bedrock's keys in `~/.aws/credentials` aren't affected.
- For the same reason macOS may ask once more for permissions you gave the earlier version (the microphone, controlling Notes, Terminal or Messages, Reminders, Contacts): allow them again.
- Accessibility (System Settings → Privacy & Security → Accessibility), which pasting into terminals and reading the selection use: if AllInOneIME is listed, remove it and turn it on again when asked.
- Install 0.6.3 from its disk image (over the old version, without uninstalling); updates after it can come from Settings → About.

## 0.6.2 (2026-10-14)

### Fixed

- Dead keys work under the input method: ⌥E then E (US), ^ then e (AZERTY), ' then a (US International) typed only "e" (or "´e" in a command's text), since macOS doesn't compose them for an input method. They are composed from your keyboard layout now, with the accent shown while it waits, outside commands in English mode and in a command's text (`@translate où est la gare`, `@improve Übermorgen`). Pinyin is unchanged.
- Switching the interface language in the settings window left some controls (the action key's name, the language chips) in the old language until the page was opened again; the page redraws at once now.

### Added

- Script extensions: @ commands that are programs outside the app, in any language, with a few lines of metadata in their comments (docs/extensions.md, protocol 1). Put them in `~/.config/allinoneime/extensions` or a folder you add under Settings → Custom Commands, and `flights.sh` is `@flights`; arguments go after it, commas between them (`@flights beijing, new york`).
  - What they print can be inserted (`insert`), shown as it comes with nothing inserted (`show`, a progress), offered as a list to pick from as you type (`list`, Alfred's Script Filter JSON: picking a row inserts, opens, copies or runs a second step), or said near the cursor (`silent`); a JSON `summary` with a `detail` shows both.
  - A command can take no input (⏎ on its name runs it), run in the background and notify you when it's done (the menu bar panel lists it; a `show` left running when you leave the field goes on too), show a status beside its name in the command list, or ask first.
  - Scripts get `ALLINONEIME_*` environment variables: the interface and input language, the app you're typing in, the text.
  - Bundles: a folder with `extension.json` holds several commands that share code and preferences; Settings shows the preferences (passwords go to the keychain).
  - Raycast Script Commands work as they are, and folders holding them are found with Spotlight (on by default; hide the ones you don't want).
  - Settings lists the folders, the bundles, every command with a switch, and the scripts left out with why (a protocol newer than the app's among them). Examples of each kind are in Examples/extensions.
- French, Korean and Hindi as input languages, next to English and Chinese: add them under Input → +.
  - French types with its own keyboard layout: AZERTY unless you pick another on its card (`keyboardLayouts` in the config), its dead keys (^, ¨, `, ´, ~) too. The other languages keep the layout you use in the system.
  - Korean types Hangul in the 2-set (Dubeolsik) layout, putting each syllable together as you type (g k s → 한); Shift gives ㄲ ㄸ ㅃ ㅆ ㅉ and ㅒ ㅖ. It works in a command's text too.
  - Hindi: type the words as they sound in Latin letters and get Devanagari (namaste → नमस्ते). Common words are spelled as Hindi writes them (karna → करना, nahi → नहीं); otherwise pick a spelling: Space inserts the first and a space, a digit another, ⏎ the letters as typed, and "." types the danda (।).
  - Dictation (hold right ⌥) listens in the language you're typing.
  - `@improve` keeps a Korean, Hindi or French sentence in its own language, and `@translate` translates it into each of your languages but its own (English and Chinese both, with those two). (French is told apart from English when French is one of your input languages.)
- Hindi, Bengali, Telugu, Marathi, Tamil, Gujarati, Kannada, Malayalam, Punjabi and Urdu as translation languages. Hindi typed in Latin letters ("aap kaise ho") is translated into Devanagari, each in its own script; a Mac set to one of them (hi-IN …) translates into it from the start.
- ← → move the cursor in a command's text (`@question …`), as in any text field: type, pinyin, ⌫, a paste or speech go in where it is. ⌘← ⌘→ (or Home, End) go to the start or end of the text, ⌥← ⌥→ a word at a time, fn⌫ deletes after the cursor. The cursor never goes into the command itself; ⏎ runs the whole text.

### Changed

- Korean and Hindi are language packs, like Chinese: adding either downloads its small pack (Korean's key table and how jamo make syllables; Hindi's letters and common words), data only, signed and checked like the Chinese pack. Their cards show the pack with Delete…. French needs no pack: its layout is macOS's.
- A tap of Shift goes through your input languages in their order (English → French → Korean → …, then back to the first), as they're ordered under Input; with one, Shift doesn't switch.
- One to five input languages: the + under Input is always shown, its menu ending with "More input languages are coming", and greyed out once there are five.
- The model's settings (output tokens, temperature, timeout) are a Model Settings card on the AI Provider page now, no longer under Advanced; "Send temperature" shows only for Bedrock, the one provider it applies to. Advanced keeps the config file and the Rime user folder.
- License: from this version on, AllInOneIME is source available under the Functional Source License 1.1 (FSL-1.1-ALv2) instead of the GPL-3.0. It's still free, and you can read, change and share the source for anything but a competing product; each version becomes Apache-2.0 two years after its release. 0.6.1 and earlier stay available under the GPL-3.0. rime-ice's Lua scripts and the Chinese pack are still GPL-3.0, with their license.
- Chinese (pinyin) is a language pack now: the app comes with English only (about 120 MB smaller), and adding Chinese (pinyin) under Input → + downloads its dictionaries with a progress bar; pinyin works when it's done, without a restart. The pack is data only, listed in a signed index and checked against its SHA-256, like plugins. Its card under Input shows the pack (version, size, where it came from) with Delete…; removing Chinese also offers to delete the pack. Updating keeps Chinese without a download: the installer keeps the dictionaries the previous version came with (if it can't, the input method downloads them once by itself).
- AllInOneIME is now an English input source: to add it by hand, it's under English (no longer Chinese, Simplified) in System Settings → Keyboard → Input Sources → +. Installing the update changes it in place: it stays in your input sources and nothing needs to be added again. Password fields still switch to the system's keyboard (U.S. or ABC) and back, as before.
- A new install starts with English as its input language; add Chinese (pinyin) with + under Input. Existing settings don't change. The settings window's language follows the system until you pick one.
- A new install translates into the first of the Mac's preferred languages that isn't English (Chinese, Japanese, French…). With English alone, `@translate` on an English sentence sends nothing: it says so and opens the settings on Translate & Rewrite to add a language.
- ⏎ on a command with nothing after it no longer takes the clipboard's text: it only says to write something. Paste into a command with ⌃V (or ⌘V outside terminals), as before. A stray ⏎ no longer puts whatever was copied into the command.
- The README is in 17 languages now: English and Chinese, plus Traditional Chinese, Japanese, Korean, Hindi, French, German, Spanish, Italian, Portuguese (Brazil), Russian, Turkish, Arabic, Vietnamese, Thai and Indonesian (`docs/readme/`), with a new header (languages, badges, links). The Say Aloud example (`Examples/extensions/say.sh`) speaks Chinese, Korean, Japanese and Hindi text in a voice of that language.

## 0.6.1 (2026-10-12)

### Added

- Fuzzy pinyin: on the Input page, pick Chinese (pinyin) in the bar of input languages, turn on "Fuzzy pinyin" and pick the pairs you don't tell apart (z ↔ zh, c ↔ ch, s ↔ sh, n ↔ l, f ↔ h, r ↔ l, an ↔ ang, en ↔ eng, in ↔ ing, ian ↔ iang, uan ↔ uang): either spelling then finds the word. Applied in a second or two; a `rime_ice.custom.yaml` of your own in the Rime user folder is never written over.

### Changed

- The candidate panel and the menu bar panel use the system's own glass, as its menus do: Liquid Glass on macOS 26 and later (Clear or Tinted, as set in System Settings → Appearance), a frosted material before; both turn solid with Reduce Transparency (Accessibility → Display).
- The settings window is laid out like System Settings: a sidebar with a search field and pages (General, Input, Translate & Rewrite, Custom Commands, Plugins, Voice Input, AI Provider, Advanced, About), each page's settings in grouped cards. It opens on the page you had last.
- The plugin library comes from `plugins.allinoneime.com` (the same signed files as before), and the settings window and the DMG's read-me link to allinoneime.com.
- The English README and its screenshots are in English throughout: typing English, translating into Spanish, French and German.

### Fixed

- `@imessage` still ran `@py`, `@js` and custom run commands inside pasted or dictated text; they stay text there now, as everywhere else, with a notice.
- With `@translate @improve` (or "@improve also translates") into languages such as Spanish, French and German, the rewrites came back translated: the Polish style even in the Polish language. They're in the language you wrote again.
- With English as the only input language, the settings window no longer calls itself a pinyin input method, and Test Connection tries an English sentence.
- In an English interface, the Jargon line's note on your terms uses plain punctuation ("bandwidth = time and energy").

## 0.6.0 (2026-10-12)

### Added

- "Type results out" in the settings (off by default): a command's result (a translation, a polish, an answer…) is typed into the app character by character, like a person typing, at a speed set with a slider, from 6 seconds a character to 40 a second (16 a second by default), optionally speeding up and slowing down in short bursts like a person, with breaks after punctuation; pinyin picks still go in at once. Esc stops it; any other key types the rest at once and then goes on as usual; moving to another field stops it.
- The menu bar panel is frosted glass: what's behind it shows through blurred, in light and dark mode; notes, reminders and tasks each sit on a card of their own, and rows light up under the pointer.
- Swipe a row of the menu bar panel to the left with two fingers to show its Remove button, or swipe it all the way to remove it at once; with a mouse, right-click it. Removing only takes it off the panel: the note stays in Notes, the reminder in Reminders (not completed), the task in Claude Code.

### Changed

- An API key goes only to the service it was saved for: switching a provider's base URL to another service (a relay) no longer sends it the key saved for the one before; save the key again for the new one. A key saved before this version is tied to the first service it's used with. A base URL over plain `http://` is refused unless it's this Mac or the local network (Ollama, LM Studio).
- Commands that run code (`@py`, `@js`, custom run commands) inside pasted, dictated or given-back text stay text, with a notice: copying a web page with `@py …` in it no longer runs it. `@calculate` and plugin commands still run.

### Fixed

- `@question` (and custom AI commands) put every answer on one line, so code lost its line breaks and indentation; answers keep their lines now (code as plain lines, no Markdown fences). In a terminal (Ghostty, iTerm2, Terminal…) the answer goes in as a paste, so the shell or Claude Code takes the line breaks as text instead of running or sending each line; typed out, the characters are typed and each line break is pasted. This posts ⌘V, which needs the Accessibility permission (macOS asks the first time); without it the answer still goes in on one line there.
- `@translate` into several languages highlighted the original (row 0), so ⏎ at once inserted the untranslated sentence; the first translation is highlighted now.
- Tapping Shift with text selected deleted the selection in some apps; a Shift-click or ⌥-click that extends a selection switched between Chinese and English. Both leave the text alone now.
- Holding ⏎ or Space ran the command and then, with the key's repeat, inserted the result or sent the message `@imessage` showed; repeats are ignored now while a draft or result is up.
- ⏎ in an empty API key field removed the saved key; it does nothing now, and Remove asks first.
- `@reminder` hung on a long run of spaces after a number, and read a span (`3-4点`, `三到四点`) as the end time; it's due at the start now.
- In Chinese mode, `@` and a name in pinyin (`@lisi`) typed "@l" and the rest as letters; it types `@李四` now.
- The settings window undid a change made from the input method's menu meanwhile; it reads the settings again, and fields saved on ⏎ are also saved when the window closes.
- A background Claude task that failed was looked at every 8 seconds for good; failed tasks count as done, and tasks only waiting for you are looked at less often.

## 0.5.0 (2026-10-11)

### Added

- `@translate`: translates into every language you added, in the order dragged in the settings, a line each (three versions when there is only one); the sentence's own language is skipped. `@translate @improve …` together (either order) translates and rewrites in one request; to make `@improve` always do that, turn on "@improve also translates" in the settings or the menu.
- The menu bar panel: click AllInOneIME's icon in the menu bar (the ∞-and-cursor mark) for the notes saved with `@note`, the reminders not done yet in the AllInOneIME list of Reminders (click the circle to tick one off) and the background Claude tasks (5 shown at a time, with scrolling and a search box when there are more); click a row to open it, a click elsewhere closes it. It never takes the focus from the app you're typing in (only its search box, once clicked, takes the keyboard); Notes is never launched; access to Reminders is asked for only from its "Allow Access to Reminders" button; `claude agents` runs only while it's down. The icon is shown by default and can be turned off in the settings.
- Languages are added, not fixed: `@translate` can translate into Japanese, Korean, French, German, Spanish, Traditional Chinese and more, and input languages are added the same way: Chinese (pinyin) only, English only, or both. Drag them into order under "Input" and "Translate" in the settings: new text fields start in the first input language, and translations come in that order; with two input languages Shift switches, with one it doesn't. A new user starts with one of each: Chinese in, English out.
- `@note` saves the text to the Notes app, in a folder named AllInOneIME (made when missing); nothing is inserted. Pasted text keeps its line breaks, up to 20000 characters.
- `@reminder` adds a reminder to the Reminders app, in a list named AllInOneIME, with the time written in the text and read on the Mac (`明天下午3点`, `明晚7点`, `3点半`, `30分钟后`, `下周一 9:30`, `15号`, `下个月`, `年底`, `tomorrow at 3pm`, `in 2 hours`, `next month`). A row shows what was read; ⏎ or Space adds it, with an alarm at its time, or all day for a date alone. Neither `@note` nor `@reminder` goes to the AI; when a save fails, the text comes back into the command (onto the clipboard if you've moved to another text field), so nothing is lost.
- `@open` searches by keywords: several words, separated by spaces; apps by their Chinese names too (计算器, 系统设置), and Finder and the standard folders (访达, 下载, 桌面, 文稿; `下载 pdf` finds the PDFs in Downloads), shown that way in a Chinese interface; what you opened with `@open` and recently used files first; and when the names find hardly anything, the contents of the files in your home folder, marked "content" (with only those, ⏎ lists them to pick from).
- `@open` with a web address (`github.com`, `localhost:3000`, `https://…`, `www.…`): the first result opens it in the default browser, after a file named exactly that (`MANIFEST.in`).
- `@imessage` sends an iMessage. Type a name, its pinyin (in full or the initials), a phone number or an email and pick the recipient in the candidate panel (the ones you messaged lately come first), write the message and press ⏎: the panel shows what will be sent, and ⏎ again sends it (Esc goes back to editing). Nothing is typed into the text field. Commands inside the message such as `@stock AAPL` run first. The first time, macOS asks for two permissions: access to Contacts (only names, phone numbers and emails are read) and control of Messages to send.
- A new plugin type, `link`: no code; the text after the command goes into a web address that opens in the default browser, and nothing is inserted. Commands inside the text (`@stock …`) run first and their output goes in; it doesn't run during secure input; 4000 characters at most.
- Custom commands can open a web page too (`"type": "link"` with a `url` containing `{input}`), say `@google` to search.
- `Plugins/` in the repository: `@x`, `@threads`, `@bsky` and `@weibo` open each site's composer with the text filled in. They aren't installed with the app: install them from the plugin library.
- The `@xe` plugin converts currencies: `@xe 100 USD CNY` gives `100 USD = 670.69 CNY (1 USD = 6.7069 CNY · 2026-10-11)`. No amount means 1; codes in any case, and `100usd`, `100 USD to CNY`, `100美元 人民币`, `$`, `€`, `¥` work too; one currency converts to CNY (CNY to USD); several targets at once. Rates by ExchangeRate-API (daily), or the ECB's through Frankfurter when it can't be reached. Also in `Plugins/`, installed from the library.
- The plugin library: "Browse Library…" under Plugins in the settings lists the plugins of the [plugin library](https://github.com/MicroZ-LLC/AllInOneIME-plugins) (icon, summary, version, the websites each contacts) and installs them in one click. The library's index is signed (Ed25519, the public key built into the app) and read only once the signature checks out; a plugin is installed only when every file matches its sha256, downloaded to a temporary folder first, so a failure changes nothing. A newer version shows "Update", updated by hand; the network is used only when the library is opened or refreshed. Local plugins in the plugins folder are never overwritten.
- `@calculate <expression>`: calculates on this Mac and offers the result to insert, e.g. `@calculate 23*17` → `391`. `+ - * /` (also `× ÷`), `^` or `**` for powers, parentheses, `50%`, the functions `sqrt`, `abs`, `round`, `floor`, `ceil`, `ln`, `log`, `exp`, `sin`, `cos`, `tan`, `min`, `max` and `pow`, the constants `pi` (`π`) and `e`, and full-width digits and signs; arithmetic is exact in decimal (`0.1+0.2` is `0.3`). It also works inside a sentence: `@reply 总价是 @calculate 23*17 元`. Nothing goes online and no other program runs.
- `@py` and `@js`: run a line of Python or JavaScript and insert the result. When the code ends with an expression, its value is inserted (`@py 2**100`, `@js [1, 2, 3].map(x => x * 2)`), otherwise what it printed; on an error, the error's first line is shown. The code runs in a separate process (10-second timeout, Esc stops it), only when you press the action key and only as you typed or pasted it; it works inside a sentence too: `@reply 答案是 @py 2**100`. `@py` uses the Mac's `python3` and isn't offered without one (without Xcode's command line tools, `/usr/bin/python3` only offers to install them, so it doesn't count; the same goes for `python3`, `git` and the like in custom commands); `@js` uses macOS's built-in JavaScriptCore and can't read files, reach the network or run other programs.

### Changed

- The action key is Return by default; "Record…" in the settings takes the key you press next (⌃⏎, ⌘⏎, F5, a tap of ⌥…), "Use ⏎" goes back.
- The settings regrouped: Input, Translate (@translate, "Languages"), Rewrite Styles (@improve) and the jargon list each have a section; the interface language is at the bottom, following the system by default.
- Rewrite styles are a list like the languages: "Add…" to add, ⓧ to remove, drag to reorder (the candidates follow that order); the jargon list has its own section.
- A shorter input menu: rewrite styles, output languages and input languages are submenus whose titles show what's set (e.g. "Rewrite Styles: Polish, Concise, Formal").

### Removed

- `@read` (a web page's text) is gone for now: `@open` with a web address opens it in the browser.
- Sentence mode is gone (the flow where, without `@`, a sentence went into a draft and the action key produced the results). To translate or polish, start the sentence with `@improve` (`@i` ⏎). ⇧Space no longer toggles anything; it's now the same as Space. "Sentence mode (⇧Space)" in the settings window ("Sentence Mode (⇧Space)" in the input menu), "Sentence mode: English too" in the settings, and `englishAI` in the config are gone too; leaving that key in an old config.json does no harm.

### Fixed

- In a terminal (Ghostty, Terminal, iTerm2 and others), a command's output with several lines (custom `run` commands, plugins, `@read`) used to go in as printed, and the terminal ran every line but the last; now it goes in as one line, for `@py` and `@js` too. Other apps still get the lines as printed.

### Upgrading

- `@improve` now polishes and rewrites only, without translating: Chinese stays Chinese. Use `@translate` to translate, or `@translate @improve` for both as before.
- Sentence mode is gone: without `@`, ⏎ is a plain Return and picked words go straight in; to translate or polish, start the sentence with `@improve` (`@i` ⏎). If you had sentence mode on, there's nothing to do: the setting is cleared.
- Existing settings stay as they were: both input languages remain, and the translation languages are English and Chinese (Chinese is translated into English, English into Chinese); remove one under "Input" or "Translate" in the settings to keep just one.
- The first time, `@note` makes macOS ask whether AllInOneIME may control Notes, and `@reminder` whether it may access Reminders: allow them. If you didn't, allow AllInOneIME in System Settings → Privacy & Security → Automation, or → Reminders.
- The new built-in commands `translate`, `note`, `reminder`, `imessage`, `calculate`, `py` and `js` hide a custom command or plugin with the same name (such as `@py` added from the examples in the settings), so yours no longer shows up: "Custom @ Commands" in the settings marks a custom command hidden this way ("Same name as a built-in command: rename it to use it"); rename it there to keep using it.

## 0.4.0 (2026-10-09)

### Added

- `@claude` runs in the background by default (a Claude Code background session) instead of opening Terminal, with a notification when it's done; click it to open the session in Terminal. The new `@tasks` shows the background tasks' progress and replies. The settings switch it back to Terminal.
- Icons in the command list: a colored square with an SF Symbol for each command (like iOS Settings), and in `@tasks` for done / working / waiting for you. Custom commands and plugins can set their own with `icon` (an SF Symbol name) and `color`.
- `@settings` opens the settings window.

### Changed

- The command list has every command, 5 shown at a time: ↑↓, the wheel or the trackpad scroll it (the position shows on the right), digits pick among the rows shown, and a click picks one.

### Fixed

- Opening Claude Code or a command in Terminal did nothing when the login shell starts a wrapper first (such as the Kiro CLI's `kiro-cli-term`): the command was dropped, leaving an empty prompt. The command is now typed once the shell is ready (asking once for permission to control Terminal).
- `@tasks` opens a task whose process has ended with `claude --resume`.

### Upgrading

- `@claude` now runs in the background and notifies you when it's done; to open Terminal as before, turn off "@claude runs in the background and notifies me" in the settings.
- The first time a Terminal window is opened (`@claude` in Terminal mode, a notification, `@tasks`, "run in Terminal" commands), macOS asks whether AllInOneIME may control Terminal: click OK. Without it things still work, except that a shell which starts a wrapper first (like the Kiro CLI's) may not run the command.

## 0.3.0 (2026-10-09)

### Added

- An installer: download `AllInOneIME-<version>.dmg` from [Releases](https://github.com/MicroZ-LLC/AllInOneIME/releases) and double-click "Install AllInOneIME" in it to install, update or uninstall; no more building with Xcode. Universal: it works on Macs with Apple silicon and Intel. It installs for the current user only, with no administrator password. The installer isn't notarized by Apple yet: the first time, click Open Anyway in System Settings → Privacy & Security; download it only from Releases.
- `@read <address>`: a web page's title and text (web pages, plain text, PDFs) as context for the AI inside a sentence, e.g. `@question 用一句话总结 @read https://…`.
- Commands that fetch something work inside a sentence: `@reply 告诉他 @stock AAPL 现在多少钱` runs @stock first and puts its output in place.
- Plugins: ready-made `@` commands (JavaScript in a separate process that can reach only the sites it declares); the first is `@stock` for stock quotes. A "Plugins" section in the settings.
- The command list shows at most 5, the most used lately first; type letters for the others.
- AllInOneIME Cloud: sign up with an email for 20 free requests a day, or subscribe for 3000 a month at $3 (Stripe), without an AWS account or API key of your own. The service is run by the developer (not in this repository).
- Besides Amazon Bedrock: the Claude API, the Gemini API and OpenAI-compatible services (DeepSeek, Qwen, Ollama, …), chosen under "AI Provider" in the settings; API keys are kept in the keychain.
- Your own `@` commands, added under "Custom @ Commands" in the settings (or in the config's `customCommands`), of three types: `prompt` (goes to the AI with your instruction), `run` (runs a program in the background, e.g. `python3 -c`; its output can be inserted) and `terminal` (runs in Terminal). See "Your own commands" in the README.
- ⌃V in a command (or in a sentence-mode draft) appends the clipboard text after what you've typed, in any app, terminals included. In terminals (Ghostty etc.) and Notes, the app takes ⌘V and pastes it itself; use ⌃V there.
- Development: `make dmg` builds the release installer (signed if there's a Developer ID certificate, and notarized too if `NOTARY_PROFILE` is set).

### Changed

- The input method carries its licenses (`LICENSE`, `THIRD_PARTY_NOTICES.md`). `THIRD_PARTY_NOTICES.md` now has the full license texts of the libraries compiled into librime (Boost, glog, LevelDB, yaml-cpp, OpenCC, Lua and others).

### Fixed

- In Slack and similar apps, an @ command being typed ("@improve …") was taken into a mention and then shown again, doubled. Commands being typed are now shown without their `@` (`improve › 你好`; any other `@` in a draft full-width), and a composition the app takes starts over instead of doubling; what runs and what is inserted are unchanged.
- An `@claude` prompt starting with `-` (like `--dangerously-skip-permissions`) was read by Claude Code as an option; it's always the first message now.
- A very long row in the candidate panel (such as a long `@question` answer) could lose its last line; it is shown in full now.
- The settings window explains `@improve` more clearly: "Chinese → translate to English / rewrite; English → polish the English / rewrite".

### Upgrade notes

- A copy installed from source (`make install`) can be updated with the installer, and the other way round: the bundle ID hasn't changed, so settings, learned words and the entry in your input sources are kept.
- The apps in the installer are ad-hoc signed: after switching to the installer, and after each update, macOS may ask for the microphone permission again.

## 0.2.0 (2026-10-09)

### Added

- `@` commands: type `@` at the start of a sentence for the command list (type letters to filter), and press the action key (⏎ by default) when done to run the command. When `@` isn't followed by a command (e.g. `@张三`, a name), it's inserted as usual.
  - `@improve`: translates or polishes, plus a few rewrites (Amazon Bedrock); what every sentence used to get.
  - `@question`: asks a question. The answer appears in the candidate panel; when inserted, it's joined into one line with control characters removed, so it's safe in a terminal too.
  - `@claude`: opens Claude Code in Terminal with what you wrote as the first message (needs the `claude` command installed on the Mac).
  - `@open`: lists matching files, folders and apps as you type (Spotlight); text starting with `~/` or `/` is listed as a path, Tab completes, ⏎ opens.
- Once the results are up, ⌘C copies the highlighted one (for `@open`, the path).
- ⌘V in a command (or in a sentence-mode draft) appends the clipboard text, up to 2000 characters at a time; ⏎ after a command with nothing written yet uses the clipboard text (this works in terminals too). Content that password managers mark as concealed isn't read.
- The version number is shown at the bottom of the settings window, in `make status` and by `allinoneime-cli --version`.

### Changed

- Without `@`, it's a regular pinyin input method: picking a word inserts it, ⏎ is Return, in English mode letters are typed directly, what you say while holding right ⌥ is inserted directly too, and nothing goes online.
- "Translate key" is now "Action key": ⏎ (the new default), Tap ⌥, ⌥Space or Space; it only applies to `@` commands and sentence mode. ⇧⏎ inserts as typed.
- The old behavior, where every sentence went into a draft and a key press produced the results, is now "Sentence mode", off by default. Turn it on in the settings, or toggle it with ⇧Space in Chinese mode (⇧Space used to turn the AI on and off).

### Fixed

- AllInOneIME had no name in the input source list in System Settings; it now shows AllInOneIME. The microphone and speech recognition permission prompts also follow the system language (Chinese / English).
- Ctrl+Space didn't get to AllInOneIME, or it switched back to U.S. after a while: `make install` now adds AllInOneIME to your input sources (only this one; other input sources are left alone), `make uninstall` removes only this one, and the `listed:` line of `make status` shows whether it's in the list.

### Upgrade notes

- To upgrade, run `make install` as usual, without uninstalling first; it adds AllInOneIME to your input sources, so you usually don't need to add it by hand.
- `translateKey` in the config is no longer read; `actionKey` replaces it, ⏎ by default. If you used Tap ⌥, ⌥Space or Space, choose it again under "Action key" in the settings.
- The old "AI translation and rewrites" switch (`aiEnabled`) is no longer read, and sentence mode (`sentenceMode`) is off by default: after upgrading, you get no results without `@`. For the old behavior, turn on sentence mode.
- Upgrading from a version with the app's first name: `make install` removes the old app and its settings launcher; the added input source and the microphone permission are kept. On first launch, settings, the jargon list and learned words move to `~/.config/allinoneime` and `~/Library/Application Support/AllInOneIME`, logs to `~/Library/Logs/AllInOneIME`, and each old folder is left as a link to the new one.

## 0.1.0

All versions before 0.2.0 are labeled 0.1.0; the app had another name at first.

- A local pinyin input method based on librime 1.16.1 and rime-ice (雾凇拼音); typing never goes online.
- Finish a sentence and press the "Translate key": it goes to Amazon Bedrock in your own AWS account (Claude Haiku 4.5 by default), which gives three English versions and several Chinese rewrites (Polish, Concise, Formal, Casual, Tactful).
- A settings window, and a launcher that opens it.
- Nothing is sent during secure input (password fields and the like).
- "Default input" (Chinese pinyin / English) and "Output" (English / Chinese): text in the other language is translated, text in the same language is polished, and rewrites are in the language you typed. English typed in English mode also goes into the draft (`englishAI` turns this off).
- The "Jargon" rewrite style: big-tech jargon in Chinese, Amazon-speak in English. It can use your own term list, and the candidate panel notes what the terms it used mean.
- Voice input: hold right ⌥ and talk; speech is recognized on the Mac (macOS 26 and later).
- The "Translate key" (`translateKey`) can be Tap ⌥ (default), ⌥Space or Space (at first, only Space).
- "Language" (`uiLanguage`): 中文, English or System; the settings window, the candidate panel hints and the input menu all follow it.
- Renamed to AllInOneIME, with a new icon; the launcher is now "AllInOneIME Settings" ("AllInOneIME 设置" on a Chinese system).
