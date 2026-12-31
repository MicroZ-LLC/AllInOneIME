[← Back to the README](../README.md)

# Settings (new)

Open it with a click on the gear at the bottom right of the command panel (type the magic key, `@` by default) or of the menu
bar panel, with
`@settings` and the second row, **AllInOneIME Settings** (the first is macOS System Settings), from the input menu's
**Settings…**, or with the "AllInOneIME Settings" app.

Every page is a few large blocks, a feature each. Beside a feature's name, a small **ⓘ** says what it is for: point at it, or
click it, and a bubble opens with one sentence. For the magic key, Autocomplete, Voice typing, Clipboard history and Hide
sensitive information it also plays a short demo (a still picture with Reduce motion on). It changes nothing.

Settings has five pages in the sidebar, in this order, and opens on Typing:

- **Typing**: the magic key first, with the key drawn large (a character, or the keys of a key combination), then a block each
  for the input languages, your first input (Chinese, for instance, saying its typing way and characters), the candidate
  layout, Autocomplete (Beta), Voice typing and Clipboard history. A block with an arrow opens a page of its own, with a back
  button. Autocomplete's block says where your text goes, Voice typing's and Clipboard history's that nothing leaves this Mac. A block
  shows one missing step at a time, such as signing in, a download or a permission. A language pack's problem shows its banner here.
  - **Changing the magic key:** click **Change** (a click on the key only plays an animation, which also plays when the key changes: one of three at random, never the same twice in a row, stardust the symbol scatters into and gathers from, waves of coloured light through the row, or a lavender beam from the key; with Reduce Motion on, a ring of light glows instead): it opens a small popover with one field that listens at once ("Press a symbol or a key combination…").
  Press a symbol (`~ ! @ # $ % ^ & * +`) or a combination of one
  modifier (⌘ ⌥ ⌃ ⇧) and one key, or click **Recommended** beside the field (⌥␣; shown only when ⌥␣ is free: not your action key, not taken by an app or macOS, not already your combination or the one in the field).
  It is saved and the popover closes. Esc closes it and changes nothing; a click elsewhere in it stops the listening, and the field shows the magic key you have. Under the field: "A symbol works at line start, a key combination anywhere." Another key, such as a letter, is refused with the reason and **Pick another**. There is only one magic key: a combination replaces the symbol, and a symbol replaces the combination. Some combinations are always refused, whatever this Mac has,
  each with a short reason: Esc, a key without a modifier, two modifiers, ⌥← and other editing keys, ⇧ with a letter, ⌃ with any letter (⌃ with a letter says "⌃A edits text and controls terminals."; ⌃V keeps its clipboard history reason), ⌘Tab
  (it switches apps), ⌘ with a letter, digit or symbol (apps use those for their menu shortcuts), and ⌥ with a letter, digit or symbol (it
  types characters, such as accents). ⌥␣, ⌘␣ and ⌘ or ⌥ with an
  F-key are allowed and checked live. One that another app such as Raycast or Alfred may use (their preferences can be out of date) is mentioned ("Raycast may use ⌥␣."), with **Pick another** and **Use anyway**, and a second line: "In text fields it opens AllInOneIME; elsewhere, the other app." **Use anyway** then saves it at once. Keeping the key from that app needs Accessibility; without it the second line says "Without Accessibility, it opens the other app in text fields too." and **Allow** asks for it. One that macOS takes is named too ("Spotlight uses ⌘␣. “Use anyway” turns that shortcut off."), with **Pick another** and **Use anyway**, which asks before turning it off; a combination macOS reserves outright (not a keyboard shortcut you can turn off) offers only **Pick another**, and when several take it the line names that one, else the app. **Use
  anyway** on a macOS shortcut asks first, then turns that shortcut off, as System Settings → Keyboard → Keyboard Shortcuts
  would, and turns it back on when you choose another magic key or uninstall
  AllInOneIME. If the combination does not arrive at all, the popover says "That key combination didn't arrive. macOS or another app may use it." with **Pick another** (and no **Recommended**: it is not known whether ⌥␣ itself was the problem). If turning a macOS shortcut off fails, the combination is still saved and the popover says "Saved. Spotlight still uses ⌘␣; turn it off in System Settings." with **Open Keyboard Shortcuts**, shown with a warning triangle instead of in red. A long app or shortcut name keeps these lines on one line: a trailing part in parentheses is dropped first, then the name is shortened in the middle with … (at least 16 characters stay), and only then the rest of the line is shortened with … (VoiceOver reads the whole sentence). In text, also in the candidate panel's footer and the weekly tip, ␣ is drawn as an open box as wide as ⌥; the Space key is drawn three keys wide, and the ␣ on it is 1.5× as wide as ⌥. If a saved combination is taken now, the block says so ("Spotlight uses ⌘␣, so the magic key doesn't work. Click Change."; an app that may use it is not shown there).
  - **Input languages:** the inputs as chips (drag to reorder, ⊗ removes one, Add… adds one; the first is the default, and Code
    comes after them, "Code · Python"), a row for each input that has options of its own, Switch input language (Tap Shift
    or Caps Lock), and the switch of [Translate as You Type](input.md#translate-as-you-type) (hold Shift 2 seconds).
  - **Chinese:** Chinese typing (full pinyin, Shuangpin, Zhuyin, Wubi 86 or Quick; with Shuangpin, the Shuangpin scheme right
    below it), Characters, Shape codes (for pinyin), the language pack, fuzzy pinyin, and **Dictionaries**, a page of its own
    with Personal Dictionaries, your English words (under Chinese whether or not English is an input too) and Removed
    candidates. **Code**: the coding language, those installed and the coding language library.
  - **Candidate layout:** horizontal or vertical, and the key hints at the panel's foot.
- **AI**: the AI that answers, with its logo, name and status and **Change**. Change shows every AI as a card, by how they
  connect, the current one outlined and saying In use; one click on a card chooses it and closes the cards, and Cancel or
  `Esc` closes them with nothing changed. **Model and Connection** is a page of its own: the model, its key or AWS profile,
  the base URL, MCP servers and Test Connection. While the AI in use has a problem, these are on the AI page too. Autocomplete always uses
  AllInOneIME Cloud, whichever card is chosen; its switch is on Typing. Searching for "Choose the AI" or another AI's
  name (`kiro`) opens the cards at its card, as the start's Use My Own AI… and a banner's for an AI not in use do.
- **Commands**: every command in one list. **Can be removed** has your own, the installed plugins (see
  [Plugins](own-commands.md#plugins)), `@translate` and `@improve`, with "Add Command…" last; point at one and a red trash can shows at its corner, which asks before it removes.
  **Built in, can't be removed** has the other built-in commands; **Available** has the plugins you can install. The command you
  choose is at the top with an example and what you can do with it. Edit… opens an AI command's prompt on **AI commands**, which
  also has Translate to (`@translate`'s languages); Settings… opens `@question`'s conversations, the agent `@agent` hands to
  (and "On this Mac" when it isn't installed, or is your own command) or where `@note` saves. **Scripts, Sources and
  Suggestions**, at the bottom, has the Suggestions switch, script extensions, folders and sources.
- **Privacy**: Hide sensitive information and the words to hide, apps without AI, reading the window in front and the Chrome
  page, your name, and Learned….
- **General**: the menu bar icon, the interface language, sync through iCloud, **Software Update** (with the anonymous install
  ID), [This Week](#this-weeks-stats-new), **Advanced** (the action key, Type results out, the config file and the Rime
  folder), "Something wrong?" (Report an Issue and Check) and **Version**, with the website, the docs, the changelog and the source.

Three settings that are rarely changed are hidden while they are at their default: Text Replacements (Chinese), and Insert and
"In these apps" (Commands → Scripts, Sources and Suggestions). Search for one
and it shows; once you change it, it stays shown.

A few settings have no row unless they're set to something other than their default (by hand in the config file, or by
an earlier version): the output tokens, temperature, timeout and Thinking (AI → Model and Connection), a kind of sensitive information left out
(Privacy), the settings, the jargon list and custom commands, or the learned words not synced (Sync through iCloud),
Insert's "ID only" (Commands → Scripts, Sources and Suggestions), how many texts the clipboard history keeps (Typing → Clipboard history), "Use the selected text" turned off
(`useSelection`, General → Advanced), and a new version's notification turned off (General → Software Update).
Then their row shows, with Restore Default. Shown or not, they work as before.

**The sidebar.** It is frosted glass: the colors of the desktop, or of the window behind, show through it, in light and in
dark. With Reduce transparency or Increase contrast on (System Settings → Accessibility → Display) it is a solid color.
A click on a page's row also goes back to it from a page inside it: Typing from Chinese, Commands from Agent, Notes or AI commands, General from This Week.

**Icons only.** The sidebar button in the title bar, right of the close, minimize and zoom buttons (or `⌃⌘S`), shrinks
the sidebar to the pages' icons and gives the page the room; the same button or keys show the names again. The window
keeps its size. Point at an icon for its page's name. A page's dot and the number of updates at Commands stay, on the
icon's corner. The search field becomes a magnifying glass: a click on it shows the whole sidebar with the cursor in the
field, and the sidebar goes back to icons once you clear the search, pick a page or a result, or leave the field empty.
The button or `⌃⌘S` during a search ends it. With names, the sidebar can be dragged between 200 and 280 points wide.
The choice is remembered on this Mac only (not in `config.json`, not synced); the names show until you change it.

**Search.** Type in the field at the top of the sidebar and it lists the settings that match as you type (by name, by
what the row says and by the words they go by, in English and Chinese), each with its page (a page inside another as "Typing › Input languages"), also the hidden ones; ↑↓ choose one, and ⏎ or a
click shows it on its page, outlined. The search sends nothing. Its last row, **Change: …**, asks the AI to change the
settings as you wrote (the Assistant page before 0.6.7, `@config` before 0.6.5): "translate into Japanese and English",
"微信里不用 AI", "candidates in a column", "turn off the typos", "use Claude". The changes show at the
top of the page, a row each, old → new, with the labels Settings uses ("Translation languages: English, Japanese →
English, French", "Apps · WeChat · No AI in this app: off → on"); nothing is changed yet. Apply writes them,
Cancel drops them. "Changed N settings" then has Undo for 10 minutes, which puts back exactly the values those settings
had (one you changed since is left as it is, and named).

<img src="en/settings-search.png" width="520" alt="Settings: a sentence typed in the search, and Change's preview at the top of the page, a row each, old → new, with Apply">

- **What it can change:** the translation and input languages (and the default one), the candidate
  layout, the magic key ("use ~ as the magic key": one of `~` `!` `@` `#` `$` `%` `^` `&` `*` `+`; it replaces a key combination, which is set in Settings only;
  anything else, `|` too, is refused with the ones that work), typing results out (on/off, speed, speeding up and slowing down, typos), Autocomplete (on/off: "turn on
  autocomplete"; the row says that its text goes to AllInOneIME Cloud; it asks you to sign in if nobody is), using the selection, remembering
  questions, hiding sensitive information (on/off, what is hidden, words to add), checking for updates, syncing through
  iCloud (on/off; what syncs only in Settings), an app's two settings, No AI and Insert (with title, with title and
  link, or as everywhere; an app named as you call it, found among your apps by name or bundle ID), and the AI provider: which one, the Bedrock
  profile (from `~/.aws`) and region, a model the app knows for it, and an OpenAI-compatible base URL (`https://` only).
- **Not per app any more:** asked where an app starts, its rewrite styles or typing out, it changes nothing and says
  why: where an app starts is learned (switch with Shift before typing, in two of its fields in a row), and typing out is
  set for every app (rewrite styles are in `@improve`'s prompt now, Settings → Commands → AI commands). An answer that still sets one of them for an app is refused in its row,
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

**Troubleshoot.** Settings → General → **Something wrong?** → **Check** (Check for problems before 0.6.7, `@doctor` before 0.6.5) checks
the setup on this Mac and lists ✗ problems first, then ⚠ warnings, a row each; what is fine is folded under one green
line ("Everything looks good", or "10 more look good" under the problems), opened by clicking it (a ✓ row each). Under
it in General, one line says the same ("Everything looks good", "2 things to look at"). The checks run as Settings opens
or comes back to the front, and as Troubleshoot opens; they ask for no permission, read no key and call no AI. What
they find wrong also shows at the top of the page it's about, as a banner, with a dot by that page in the sidebar: red
for a problem, orange for a warning. It checks the input method (installed, enabled, in your input sources), the AI
provider (its key saved or the Bedrock profile's credentials found, never read or shown; Apple Intelligence), the
permissions (Accessibility, controlling Notes, Reminders, Terminal and Messages, asked of macOS without a prompt; with
Accessibility not allowed, its row lists what doesn't work without it), why Autocomplete is off (nobody signed in to AllInOneIME, or not turned on again on this Mac), secure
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

All settings are stored in `~/.config/allinoneime/config.json`; after a change, the next translation uses the new settings, with no restart. 0.6.7 renamed and removed none of them. Settings no longer shows some unless they're set to something other than their default: `maxTokens`, `temperature`, `timeoutSeconds` and a provider's `effort` (Thinking), the `redaction` kinds, `iCloudSync`'s `settings`, `jargon` and `learnedWords`, `suggestionsInsert` `"id"`, `clipboardHistoryLimit` and `notifiesUpdates`; then their row shows, with Restore Default. An app's settings other than `noAI`, `suggestionsInsert` and `suggestions` (Off in "In these apps") show under Previous per-app settings, with Remove. They work either way. The newer keys:

`pinyinScheme` (how pinyin is typed) is in [Typing Chinese](typing-chinese.md).

| Key | What it does | Default |
|---|---|---|
| `inputLanguages` | Input languages, one to five, the first is the default: `"en"` English, `"zh"` Chinese, `"fr"` French, `"ko"` Korean, `"hi"` Hindi, e.g. `["en", "zh"]`, `["fr", "en", "ko"]`. Chinese, Korean and Hindi work once their pack is installed | `["en"]` (a new install) |
| `codingLanguage` | The Code input and its coding language (`"python"`, `"java"`, `"go"`, `"typescript"`, `"javascript"`, `"c"`, `"cpp"`), after the input languages; it works once its pack is installed; syncs with the settings (each Mac downloads its pack). Absent: no Code | absent |
| `keyboardLayouts` | The keyboard layout an input language types with, by its code (only French so far): `{"fr": "com.apple.keylayout.French-PC"}` | French: `com.apple.keylayout.French` (AZERTY) |
| `outputLanguages` | What `@translate` translates into, in order: `["es", "fr", "de"]`, … | A new install: your Mac's first preferred language that isn't English (`["en"]` if none); a file without the key: `["en", "zh"]` |
| `improveTranslates` | `@improve` also translates (as `@translate @improve`) | `false` |
| `actionKey` | Action key: `"enter"` (⏎), `"optionTap"` (Tap ⌥), `"optionSpace"` (⌥Space), `"space"` (Space), or a key recorded in Settings, as an object: `{"keyCode": 36, "usage": 40, "modifiers": 2, "name": "⌃⏎"}` | `"enter"` |
| `commandTrigger` | The magic key as a character, the symbol that opens commands at the start of a line (not used while `magicChord` is set): one of `"~"`, `"!"`, `"@"`, `"#"`, `"$"`, `"%"`, `"^"`, `"&"`, `"*"`, `"+"`, or `"\|"` (offered before 0.7.7); any other value is `"@"` | `"@"` |
| `magicChord` | The magic key as a key combination, one of ⌘ ⌥ ⌃ ⇧ plus one key, set in Settings (it records the key, checks that nothing on this Mac takes it first, and refuses the ones that would block typing: ⌘ with a letter, digit or symbol is refused as the apps' menu shortcut, ⌥ with a letter, digit or symbol is refused because it types characters, ⌃ with any letter (⌃A, ⌃E …) is refused (it edits text in text fields or is a control key in terminals; ⌃V keeps its clipboard history reason), ⌘Tab switches apps, ⌘␣ and ⌘ with an F-key are checked live); pressed anywhere, it opens the commands, and it replaces `commandTrigger`; not synced through iCloud | none |
| `uiLanguage` | Interface language (settings window, candidate panel hints, menu): `"zh"` (Simplified Chinese), `"en"`, or the code of another language the app ships: `"zh-Hant"`, `"ja"`, `"ko"`, `"de"`, `"fr"`, `"es"`, `"pt-BR"` | `null` (follow the system) |
| `presetCommands` | What of the preset AI commands differs from their defaults, by id, each field optional: `{"improve": {"name": "polish", "summary": "…", "prompt": "…", "deleted": true}, "translate": {…}}`; no entry is the default (Restore Default removes it) | `{}` |
| `jargonFile` | Your own jargon list file | `null` (i.e. `~/.config/allinoneime/jargon.txt`) |
| `menuBarIcon` | The menu bar icon and its drop-down panel | `true` |
| `candidateLayout` | Pinyin and Hindi candidates: `"vertical"` (one under the other) or `"horizontal"` (side by side; ← → choose, in pinyin moving the caret in it first, ↓ opens five rows, - = turn the page) | `"horizontal"` |
| `keyHints` | The keys explained at the bottom of the candidate box (⏎ inserts, Esc cancels…); `false` leaves them out (what is going on, the page and the time a result took still show) | `true` |
| `textReplacements` | While typing Chinese, a shortcut from macOS's Text Replacements (System Settings > Keyboard) typed in letters offers its full text as a candidate (see Snippets); `false` turns that off | `true` |
| `translateAsYouType` | Holding Shift for 2 seconds turns Translate as You Type on and off (Settings → Typing → Input languages); `false` takes the feature away: holding Shift does nothing, and it doesn't come on by itself in an app with `translateAlways` | `true` |
| `chineseCharacters` | The characters pinyin types and the AI writes your Chinese in: `"simplified"`, `"taiwan"` (Traditional, Taiwan's characters and words) or `"hongkong"` (Traditional, Hong Kong's characters) | absent (follows the Mac's preferred languages) |
| `shapeCode` | Shape codes after `` ` `` while typing pinyin (not Zhuyin, Wubi or Quick): absent for off, or the table: `"moqi"` (Moqi, 墨奇码), `"flypy"` (Xiaohe shape, 鹤形), `"wubi86"` (Wubi 86) or `"cangjie"` (Cangjie) | absent (off) |
| `fuzzyPinyin` | Fuzzy pinyin pairs: `["z-zh", "n-l", "in-ing"]` (z-zh, c-ch, s-sh, n-l, f-h, r-l, an-ang, en-eng, in-ing, ian-iang, uan-uang) | `[]` |
| `englishWords` | Your English words among pinyin's candidates, as written: `["Bedrock", "OpenRouter Chat"]` (added in Settings or learned) | `[]` |
| `addedEnglishWords` | Those of `englishWords` you added in Settings (the others were learned): past 2,000 words the oldest learned go first | `[]` |
| `removedCandidates` | The candidates you removed (a right-click or ⌃⌦ while typing pinyin), as shown, the oldest first: none comes up again as a candidate until removed from here (Settings → Typing → Chinese → Dictionaries → Removed candidates, ✕). At most 5,000, the oldest go first. Syncs with the learned words | `[]` |
| `learnsEnglishWords` | The same letters put in as typed twice while typing pinyin (bedrock ⏎), or a word typed twice in English mode, are learned as an English word; a few letters such as xswl are remembered the first time, on this Mac only (see [Input](input.md)) | `true` |
| `useSelection` | Commands work on the text selected in the field (see On the selected text); `false` turns it off in every app, otherwise it's learned per app | `true` |
| `checkForUpdates` | Look for a new version once a day, in the background | `true` |
| `installsUpdates` | A new version found that way is installed by itself while you aren't typing ([when](install.md)); off, only when you click Update. Only while `checkForUpdates` is on | `true` |
| `notifiesUpdates` | A macOS notification reminds you of a new version that isn't installed automatically (when found, after 3 days, then weekly), with Update and Don't Show Again (which turns this off); only while `checkForUpdates` is on | `true` |
| `betaUpdates` | New versions come from the beta updates too, before everyone else gets them; off, this Mac stays on its version until a newer stable one is out. Never synced | `false` |
| `sendsInstallID` | The update check's request for the manifest carries this Mac's random install ID, so installs can be counted (see Privacy); off deletes it. Never synced | `true` |
| `agent` | The coding agent `@agent` hands the text to (Settings → Commands → Hand to agent): `claude` (Claude Code), `gemini` (Gemini CLI), `kiro` (Kiro CLI) or `custom` | `claude` |
| `agentCommand` | The custom agent's command, what you typed added as its last argument, e.g. `["muse", "--"]` | `[]` |
| `agentPageContext` | `@agent` in Google Chrome takes the page along (the field, its form or section, the selection, the visible text, or, with the caret in a message or reply box, only that box's thread or pane; never a password); while autocomplete is on, it also lets a chat app's last messages go with each request | `true` |
| `yourName` | Your names as others see them, separated by commas (display names in Slack, WeChat, mail: `"Alex Chen, alexc"`): told to the AI only with a request that takes the window in front, so it can tell your messages there from the others' (see Privacy). Never synced | not set (nothing sent) |
| `claudeInBackground` | `@agent` with Claude Code runs in the background and notifies you (other agents always open in Terminal) | `true` |
| `rememberQuestions` | Keep your last 5 `@question`s and their answers on this Mac, listed under `@question` (see Recent questions) | `true` |
| `questionContinueIn` | Where an `@question` conversation can continue, in order, the first the default: `agent` (whatever `@agent` hands to, in place of that agent's own entry), `claudeCode`, `geminiCLI`, `kiroCLI`, `customAgent` (the agents, each only if installed), `claudeWeb`, `chatgpt`, `gemini`, `copy` | `agent`, the other agents installed, Claude, ChatGPT, copy |
| `questionBackend` | The CLI chosen as the AI in Settings → AI: `claudeSession` (Claude Code), `codexSession`, `antigravitySession`, `kiroSession` (Codex, Antigravity, Kiro CLI; 0.7.4's earlier `geminiSession` reads as `antigravitySession`). `@question` goes to the input method's own session on it, what has to be fast to `provider` when that is set up (see @question in a session of its own); not set (or `provider`, as 0.7.4's builds wrote): the AI is `provider`. This Mac's own, never synced | not set |
| `appProfiles` | Settings of one app, by bundle ID, each optional: `noAI`, `suggestionsInsert` (as below, or `"source"`; synced) and `suggestions` (`false`: no suggestion rows there, Off in "In these apps"; this Mac's own: not synced), which Settings shows; and from earlier versions, still used: `inputLanguage` (a language's code, or `"code"` for Code), `typeOut`, `translateAlways`, `autocomplete` (this Mac's own: not synced); `rewriteStyles` is kept but ignored (see Per-app settings) | `{}` |
| `autocomplete` | Autocomplete: the rest of the sentence in pale violet after the caret, Tab puts it in; it always asks AllInOneIME Cloud, whatever `provider` says, and needs its sign-in and `cloudAutocompleteMac` (see Autocomplete); never synced | `false` |
| `cloudAutocompleteMac` | Written whenever you turn Autocomplete on, whatever your AI is: an ID of this Mac (a hash). Without it, or with another Mac's, autocomplete sends nothing until you turn it on again. Turning Autocomplete off removes it, and so does signing in to AllInOneIME anywhere but at Autocomplete's switch; changing the provider doesn't. When you set `autocomplete` to `false` by hand, remove this line too. This Mac's own, never synced | absent |
| `calendarHolidays` | Count down to holidays in Calendar (Settings → Typing → Autocomplete; only while Autocomplete is on): `days until …` also knows the holidays of the calendars you subscribe to in Calendar; needs macOS's permission, which is asked for as you turn it on there; this Mac's own, never synced | absent (off) |
| `holidayCalendars` | Which subscribed calendars it reads, by the calendar's ID on this Mac: `true` or `false`. One not listed is read when its name says holidays; this Mac's own, never synced | absent |
| `suggestions` | Suggestions (Settings → Commands → Scripts, Sources and Suggestions, the input menu): `false` turns off every suggestion row, plugins', Suggestions commands' and Code's; this Mac's own, never synced (see Suggestions and Code) | absent (on) |
| `suggestionsInsert` | What a suggestion row inserts in every app without a choice of its own (Settings → Commands → Scripts, Sources and Suggestions → Insert): `"title"`, `"titleAndLink"` or `"markdownLink"`; `"id"` still works but is no longer offered; absent: what its source says; syncs with the settings | absent |
| `clipboardHistory` | Clipboard history (Settings → Typing): `false` turns it off (⌃V as before 0.6.8) and deletes the history; this Mac's own, never synced (see Clipboard history) | absent (on) |
| `clipboardHistoryLimit` | How many texts clipboard history keeps (shown under Settings → Typing → Clipboard history, with Restore Default, when not 20), 5–100; a lower number drops the oldest at once; this Mac's own, never synced | absent (20) |
| `completionSources` | The completion sources approved, each by `plugin` and `source` with what was approved: `hosts`, `query`, `scriptSHA256` (its script's) and `terms` (its `prefix`, `queryMinChars`, `compare`); a plugin's as it was installed (or first found by 0.6.7.2) or turned on in Settings → Commands, under its Settings; `"lapsed": true` once an update changed one of them, off until turned on again. A script extension command's source too: `"plugin": "script-extensions"` and the command's id as `source`, approved as its extension source was added or turned on in Settings → Commands. One from an extension source is lapsed once a file of the source's repository (`scriptSHA256` is its digest), `query`, prefix, `queryMinChars` or `compare` changed; one of your own, or from a source marked Trust its updates, never lapses and nothing of it is read (`scriptSHA256` empty), and is on with no entry here. Written by Settings and as plugins and sources are added; this Mac's own, never synced | `[]` |
| `completionSourcesOff` | The completion sources you turned off in Settings, each by `plugin` and `source` (as above): off whatever else, through updates and restarts, until you turn one on again; this Mac's own, never synced | `[]` |
| `addonCommands` | The commands of the app you installed in Settings → Commands, today only `imessage`; one that isn't listed isn't in the `@` list and its name is free. Synced through iCloud with the settings | absent: none |
| `hiddenFromCommandList` | The plugins and script extension commands with suggestions you took out of the @ command list (**Show in the @ list** off under one in Settings → Commands): a plugin's name, a script extension command's id. Their suggestions are as before; one that no longer has a suggestion source is in the list again. This Mac's own, never synced (as `disabledExtensions`) | `[]` |
| `pluginsSeen` | The plugins this Mac has found installed, by name: one found that isn't listed has its completion sources turned on as it is then; a source a later update adds stays off until you turn it on. Written by AllInOneIME; this Mac's own, never synced | `[]` |
| `pluginPreferences` | Plugins' preferences other than passwords, by plugin and name: `{"github": {"repos": "octo-org/octo-repo"}}`; never synced through iCloud Drive (a password preference is in the keychain, and goes through iCloud Keychain only with "API keys and passwords" on) | `{}` |
| `unconfirmedCommands` | The `suggestions` custom commands that came from another Mac through iCloud and still await Allow on this one, each by its `name` and the `argv` it came with: none of them runs here. Allow (or editing or deleting it here) takes it off the list; its program changed on another Mac puts it back. Written by sync and Settings; this Mac's own, never synced | `[]` |
| `notes` | Where `@note` saves (Settings → Commands → Take a note): `{"destination": "folder", "folder": "~/Vault/Inbox"}`, or `"notion"` with the page or database Test found; never synced through iCloud Drive (the token is in the keychain, and goes through iCloud Keychain only with "API keys and passwords" on) | `destination: "notes"` |
| `provider` | The AI service: `"hosted"` (AllInOneIME Cloud), `"anthropic"`, `"gemini"`, `"openai"` (OpenAI and compatible services), `"bedrock"` or `"apple"` (Apple Intelligence on this Mac) | a new install: `"hosted"` |
| `anthropic`, `gemini`, `openai` | Each service's own `model`, `baseURL`, `effort` and `temperature`, all optional: `{"model": "…", "baseURL": "https://…"}` | the service's defaults |
| `awsProfile`, `region`, `modelId` | Amazon Bedrock: the AWS profile, the region (`null`: the profile's) and the model or inference profile ID | `"default"`, `null`, Claude Haiku 4.5 |
| `temperature`, `timeoutSeconds` | The temperature (`null` sends none) and how long to wait for an answer, in seconds | `0.3`, `15` |
| `maxTokens` | The most output tokens an AI request may answer with, 200–4000; Settings shows it only when it isn't the default. A file's `1000`, the default before 0.6.7, reads as the new default | `2000` |
| `redaction` | Hide sensitive information from the AI (see Privacy): `{"enabled": true, "phones": false, "customWords": ["Phoenix"]}`; each detector (`emails`, `phones`, `cards`, `keys`, `ips`) is on unless set to `false` (Settings then shows it, with Restore Default) | `enabled: true` for a new install; a config file without the key stays `enabled: false` |

## Per-app settings (new)

An app has two settings of its own; everything else is the same in every app:

| Setting | Where | In the config |
| --- | --- | --- |
| What a suggestion row inserts there: with title, with title and link, or a Markdown link; or Off, no suggestions there | Settings → Commands → Scripts, Sources and Suggestions → "In these apps" | `suggestionsInsert` (synced with the settings); Off is `"suggestions": false` (this Mac's own: not synced) |
| No AI: `@improve`, `@translate`, `@question`, `@agent` and your prompt commands send nothing there and say so; typing and the other commands work | Settings → Privacy → "Apps without AI" | `noAI` |

"Add App…" lists the apps you typed in lately, or picks one in /Applications; Remove takes an app off that list (its
other setting stays). Off in "In these apps" keeps what the app's rows inserted, for when you pick one again. The input
menu's "This App: <name>" has the same two for the app you're typing in: No AI, always, and what a row inserts there, or
Off. The second shows only once you have a plugin, a script extension or a command of your own that suggests rows: with
Code as the only source it isn't there, since what Code's rows insert never changes. In the config they're under `appProfiles`, by bundle ID:
`"appProfiles": {"com.tinyspeck.slackmacgap": {"suggestionsInsert": "titleAndLink"}, "com.apple.Terminal": {"noAI": true}}`.
Bundle IDs match ignoring case (`com.apple.Mail` is Mail's `com.apple.mail`). `@reportissue` counts the apps that set
something, never naming them.

- **Where an app starts is learned.** Switch the input with Shift before typing anything in a field, to the same input
  in two fields of an app in a row, and that app's text fields start in it from then on; it says so once ("Slack starts
  in English from now on"), until you type on, and not right after the line about a needless Shift.
  Only such switches count, never one in the middle of typing; Code counts like a language. Learning never changes the default input (the first chip). To change what an app learned, do the same with another
  input; to forget it, the input menu's This App shows "Starts in English (learned)" with Forget, as does Settings →
  Privacy → Learned…. What is learned stays on this Mac (see [Privacy](privacy.md)).
- **A needless Shift is told.** When an app starts in another input than the others do (one it learned, or Chinese in
  WeChat) and you tap Shift (or press Caps Lock, where that switches) there before typing anything, the switch works as always, and half a second later a line by
  the caret says that the app starts in that input by itself. It goes away after a few seconds, or as you type. An app
  says it at most three times.
- **Spaces between Chinese and English** are learned the same way, one habit for every app (see [Input](input.md)):
  Learned lists a row while it is on, and forgetting it, or Forget All, turns it off.
- **Previous per-app settings.** What an earlier version set for an app, and Settings doesn't set any more, still works
  while it's set: the input it starts in (`inputLanguage`; one the app learned comes first), Always Translate as You
  Type (`translateAlways`), autocomplete always or never (`autocomplete`) and typing out or not (`typeOut`). An app's own
  rewrite styles (`rewriteStyles`) are ignored since 0.7.8: kept in `config.json` as they were, never used or synced
  (there is one `@improve` prompt now). Settings → General → Advanced → "Previous per-app settings", there only while an app has one, lists
  them, a row per app, and Remove clears them for that app (its Insert, Off too, and No AI stay). An app set to no
  suggestions in an earlier version (`"suggestions": false`) is under "In these apps", at Off.
  Nothing in `config.json` is renamed or removed by 0.6.7, and these values sync as they did.
- With No AI, the list after `@` offers no AI row (no Improve, Translate, Ask AI or Reply for a text or a selection, and the
  list with nothing typed has the commands that don't use AI); an AI command typed by name is still found, dimmed with
  why, and doing its row, or running the command, shows the notice and keeps what you wrote. Your own
  terminal commands (`"type": "terminal"`) run programs, not the AI, so they still work there.

## Sync through iCloud (new)

Settings → General → **Sync through iCloud** (off by default) keeps your settings, jargon list, custom commands and the
words pinyin learned the same on all your Macs, through your own iCloud Drive: nothing else to sign in to, nothing through
our servers. It needs iCloud Drive (System Settings → Apple Account → iCloud); without it the switch stays off and says
so, with a button that opens that pane.

Once it's on, Settings shows one status row with a ⋯ menu (Sync Now; API keys and passwords; Remove from iCloud…), and
one switch under it: Hidden words and recent questions. Learned words sync with no switch of their own; turned off in the config, they show with Restore Default.

| What | What syncs | Default |
| --- | --- | --- |
| Settings | the settings in `config.json`: languages, the AI commands' presets (`presetCommands`), the action key, the magic key's character (a key combination stays on each Mac), typing out, per-app settings, hiding sensitive information (its switches), the AI provider and model (never a key) … | on |
| Jargon and custom commands | your jargon list and `customCommands` | on |
| Learned words | what pinyin learned from your choices (Rime's user dictionary, through librime's user-dictionary sync), words picked from a personal dictionary too, and your English words, added or learned (`englishWords`), and the candidates you removed (`removedCandidates`); your own Rime files, such as custom phrases, and the personal dictionaries themselves stay on the Mac | on |
| Hidden words and recent questions (one switch) | the words you hide from the AI, and `@question`'s recent questions and answers (while "Remember recent questions" is on); iCloud Drive is end-to-end encrypted only with Advanced Data Protection | off |
| API keys and passwords (in the ⋯ menu) | your API keys and extensions' passwords, through iCloud Keychain, which is always end-to-end encrypted (needs Passwords & Keychain on in System Settings → Apple Account → iCloud) | off |

Settings and the jargon list and custom commands have no switch: they sync unless the config file says otherwise
(`"settings": false`, `"jargon": false` in `iCloudSync`), and then Settings shows them, with Restore Default. A config
with only one of hidden words and recent questions on (from before they were one switch) keeps it, and Settings says
which.

`iCloud Drive/AllInOneIME/settings.json` holds each setting with when it changed and on which Mac (a random id); the lists
that merge item by item (your custom commands by name, the English words, and the hidden words when you sync them) also
hold when each item last changed. Per setting the newest change wins; the lists merge item by item (those three by the
time of each item's last change, and also the input and output languages, the removed candidates and the fuzzy pinyin
pairs, which only keep what each Mac added or removed): per-app settings go app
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
- Turned back on after it was off (the whole sync, or only one of its switches): what only this Mac changed goes up and
  what only iCloud changed comes in. A setting that is one value and that both Macs changed takes iCloud's. A list
  (custom commands, English words, hidden words, removed candidates, languages, fuzzy pinyin) is merged item by item: what
  either Mac added stays; an item both Macs edited keeps the newer edit, an edit made while it was off counting as
  made when you made it, not when you turned it back on; an item you removed while it was off stays removed only when
  you removed it after the other Mac's last edit of it, and otherwise comes back with that edit.
- The jargon list is merged line by line: a line added on either Mac stays, a line removed on either Mac goes. Each Mac
  keeps the last versions it agreed on with iCloud in a private file for this; where none fits, both lists are joined, and
  a removed line can come back once. Two lists that are too large together (over 256 KB) stay as they are, and the status
  line says so. A Mac on 0.7.8 or earlier still replaces the whole list with the newer one.
- Recent questions of two Macs are merged; "Forget" on one Mac forgets every question asked before it on the others too.
  Turning "Remember recent questions" off deletes them on that Mac only, and turned on again, the other Macs' questions
  come back to it. A Forget made while a Mac doesn't sync the recent questions (or doesn't remember them) is that Mac's
  alone.
- Turning off hidden words and recent questions leaves what was synced in iCloud until you remove it with **Remove from
  iCloud…** (below).
- A value from another Mac that this one can't use (a provider without a key here, an AWS profile it doesn't have, a value
  out of range) isn't applied: the status line and Troubleshoot (Settings → General) say which.
- A file iCloud hasn't downloaded yet is waited for, never taken as empty; a `settings.json` that can't be read is set
  aside as `settings (unreadable …).json`, never overwritten. Settings of a newer version are kept as they are.
- A custom `suggestions` command from another Mac runs nothing on this one until you allow it once in Settings → Commands,
  which shows the program it would run (a notice says when one comes); a change of its program on another Mac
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
  recent apps, window state, Autocomplete (its switch, that you turned it on on this Mac (`cloudAutocompleteMac`) and each app's choice: each Mac's own), the holidays read from Calendar (`calendarHolidays`, `holidayCalendars`), Suggestions' switches (Commands → Plugins' and each app's), the plugins'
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
  General. In the config: `iCloudSync` (`enabled`, `settings`, `jargon`, `learnedWords`, `hiddenWords`, `recentQuestions`, `keys`).

## This week's stats (new)

<img src="en/week-stats.png" width="520" alt="This week's stats as a picture: 132 commands, 18% more than the same days last week, 12,340 characters typed, bars Monday to Sunday, the commands run most, where they came from and the clipboard history pastes">

How much you use AllInOneIME, week by week, and a picture of it to share. Settings → General → This Week shows the calendar week, from the first day of the week your Mac is set to (System Settings → General →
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
input or in a field AllInOneIME knows is a password field. See [Privacy](privacy.md).

## Menu bar panel

<img src="en/panel-swipe.png" width="520" alt="The menu bar panel: blocks on frosted glass for Claude tasks, reminders, notes, autocomplete, background commands and this week's commands; a task swiped left shows its Remove button">

Click AllInOneIME's icon in the menu bar (the ∞-and-cursor mark, without a box; the boxed one is the input source) and the panel drops down under it, in blocks on one pane of glass, the tasks first; `Esc` or a click elsewhere closes it. The row you point at becomes a solid rounded block, like the chosen candidate:

- Reminders: the reminders not done yet in the AllInOneIME list of Reminders (`@reminder` adds to that list), the soonest due first, 8 shown; click the circle to tick one off, or the title to open Reminders.
- Notes, while there are any (without them Reminders takes the whole row): the notes saved with `@note`, the newest 5; click one to open it where it went: in Notes, in Obsidian or the file's own app, or the Notion page. A file that's gone is no longer listed.
- This Week, in one line: the commands run this week, how that compares with last week ("↑18%") and, where there is room, the days so far as a line; click it for Settings → General → This Week (see [This week's stats](#this-weeks-stats-new)). Not shown before the first command is counted.
- Autocomplete: its switch, that the text goes to AllInOneIME Cloud, why it is off (with **Sign In…** when nobody is signed in) and how many suggestions were shown and taken (see [Autocomplete](input.md#autocomplete-beta-new)).
- Claude Tasks: like `@tasks`, the background Claude tasks (what `@agent` hands off to Claude Code), up to 30, 5 shown at first: click "N more…" to unfold a group in place and "Show less" to fold it again, or search their titles and replies in the search box; one that runs has a turning ring, one that is done a check mark, one that waits for you an orange dot, with the first line of the last reply; click one to go back to where you asked it (the chat in Slack; elsewhere the app, its window, tab and text field, as far as the app lets us; such rows have an arrow), where the result of a finished one shows beside the caret, or Control-click it to open it in Terminal and go on. A task that stopped at a prompt of Claude Code's, such as a permission, that ended without a reply, or that was asked nobody knows where, opens in Terminal; a reply that is a question shows beside the caret like any other. While there is any task, there are two blocks. "Back to the message box", on top in light purple, holds the tasks whose result goes back into the Slack message box they were asked in, a glowing caret before one that runs and a caret without the glow before one that waits for you to come back, with the chat's name instead of the reply; until there is one, it says how to ask for one. The rest are in "Other background tasks". When both are long, each shows its first few, so neither pushes the other out of sight.
- Background Commands, while there are any: your commands running in the background (`background`) and those done lately; click one to see what it printed.

Swipe a row (a note, a reminder or a task) to the left with two fingers to show its Remove button, or all the way to remove it at once; with a mouse, right-click it. Removing only takes it off the panel: the note stays in Notes, the reminder in Reminders (not completed), the task in Claude Code.

The header says how many tasks wait for you and how many run, and has two buttons: the keyboard locks the keyboard while you wipe it (hold the lock in the middle of the screen with the mouse for 3 seconds to unlock; it comes back by itself after 5 minutes, and when the Mac sleeps or the screen locks), and refresh.
The panel is at most 600 points tall, and never taller than your screen leaves room for under the menu bar and above the Dock; with more than fits, the cards scroll and the header stays where it is.
It never takes the focus from the app you're typing in: ticking off a reminder or refreshing leaves that app in front; only the Claude tasks' search box, once clicked, takes the keyboard.
The icon is shown by default; turn it off with "Show in Menu Bar" in Settings → General.

What it reads, and when:

- Notes: the list is the panel's own record (kept while it's closed too), and Notes is never launched: only when Notes is running already, and AllInOneIME was allowed to control it before, does the panel check it for edited titles and deleted notes.
- Reminders: the AllInOneIME list is read when the panel drops down, every 60 seconds and when reminders change. The panel never makes macOS ask for access by itself: if macOS hasn't asked you yet, it shows "Allow Access to Reminders", and only that button asks; if you said no, it shows "Open System Settings".
- Claude tasks: the panel runs `claude agents` only while it's down: once when it drops down, on Refresh, and when `@agent` hands off a task; and every 15 seconds while a task isn't done yet, no longer once they're all done. The last replies are read from the end of Claude Code's transcripts on this Mac (`~/.claude/projects`), and only when a transcript has changed.
- While it's closed, none of this runs; it only keeps a record of the notes `@note` saves.
