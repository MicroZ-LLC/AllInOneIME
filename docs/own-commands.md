[← Back to the README](../README.md)

# Your own commands

In Settings → Commands, at the end of "Can be removed", click "Add Command…". For a conversion, a lookup or a bit of formatting, say what you want and give one example, and the AI writes the script (see [Let AI write it](#let-ai-write-it)). For the rest, click "Fill It In Yourself…": give it a name and choose what it does (an AI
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
| `suggestions` | A source of [suggestions](input.md#suggestions-and-code-new): type its `prefix` in any text field and the items `argv` prints show as rows, Tab inserts one ([below](#suggestions-from-a-program-of-your-own-new)). It's not an @ command: it isn't in the command list, and `@issues` is just text; you use it by its prefix |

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

## Let AI write it

"Add Command…" opens with two boxes: what you want, in a sentence, and one example (what you type, what you get). "Let AI
Write It" sends them to the AI you chose, which writes a small script. AllInOneIME runs it on your example and a few other
inputs, and sends a wrong result back to be fixed, at most twice. You then see its name, the results and the code; nothing
is installed until you click "Install". From then on it is a local [plugin](#plugins): it runs on this Mac, without AI.

- A script that needs the network names its sites first. Until you click "Allow and Try It" it neither connects nor runs,
  and it can reach only those sites, over https, to read.
- Once written, the window has two sides. Under "Request" on the left, a sentence makes a new version. Under "Try It" on
  the right, try as many inputs as you like: click ✓ on a right result, or ✗ on a wrong one and type what it should be,
  then let AI fix them together. Each version runs them all again and asks you to look at the ones that changed; click an
  earlier version on the left to go back. The examples you marked are kept with the script on this Mac.
- To change it, choose it in Settings → Commands and click "Change…": the same window opens. Then click "Use This Version".
- It can convert, look up and format text. It can't send messages, control apps, read files or ask an AI.
- Apple Intelligence can't write scripts: pick another AI provider for this.

## Suggestions from a program of your own (new)

A `suggestions` command ("Suggestions" in the editor) makes a program of yours a source of suggestions, like a plugin's
completions but without writing a plugin: type its prefix (`#`, `PROJ-`) in any text field and the rows that match show
under the caret; Tab inserts one. You use it by its prefix alone: it isn't in the @ command list, and `@issues` typed is
just text, as a name no command has is; you manage it in Settings → Commands. The program runs as a
`run` command's does (in your home folder, with your login shell's PATH, never through a shell unless `argv` starts
one). Run with no input, it prints every item, one a line, `match⇥title⇥url` (a tab between them; title and url may be
left out), or the plugins' JSON (`{"items": [...]}`, [docs/plugins.md](plugins.md#completions-suggestions)). A line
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
  ([docs/plugins.md](plugins.md#completions-suggestions)); one out of range keeps the command from being a source,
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
  exists; the **Suggestions** switch (Settings → Commands → Scripts, Sources and Suggestions, the input menu) applies. The editor shows
  how it's doing (last updated, items, last error) and Refresh Now, and so does its row in Settings → Commands →
  Can be removed.
- Its name is a custom command's as before: letters only, and no other custom command, built-in command or plugin may
  have it (a script extension of that name stays left out, as before).
- Custom commands sync through iCloud as they do; a program missing on another Mac is that source's error there. One
  that comes from another Mac runs nothing on this Mac until you allow it here once: Settings → Commands shows it
  as from another Mac, with the program it would run, and **Allow** or **Remove** (a notice says when one comes).
  Allowing is this Mac's own, never synced; its program changed on another Mac asks again; one you make or edit on this
  Mac never asks.

## Snippets: text you insert often (new)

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
  [docs/extensions.md](extensions.md)).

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
word, no restart. Turn them off in Settings → Typing → Chinese → Text Replacements (`textReplacements`; hidden while it is on: search Settings for it),
for instance when a shortcut of yours is a syllable you type (`wo`), whose full text would push the second candidate
down. Both remain: snippets are AllInOneIME's own, with placeholders, typed after `@`; Text Replacements are the Mac's,
plain text, and sync through iCloud as macOS syncs them.

## Script extensions

Add your own commands as programs: a script in any language (bash, Python, Node, Swift, …) with a few lines of
metadata in its comments. Put it in `~/.config/allinoneime/extensions`, or in a folder you add under Settings →
Commands → Script extensions. Raycast Script Commands work as they are, and folders that already hold them are
found with Spotlight. From a found folder only its Raycast scripts load, and only those that are executable and weren't
downloaded from the internet, with no status line; a folder holding none of those isn't found (nothing about it shows in
Settings): add it to use it ([docs/extensions.md](extensions.md)).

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
status. The whole protocol is in [docs/extensions.md](extensions.md); the core's
[Examples/extensions](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Examples/extensions) has one of each kind. Extensions run code on your Mac: use ones you trust. They run only when you run them (a status
or a list as you type it), never during secure input, and stop when the input method quits.

### Extension sources (new)

A bundle can come from a Git repository, yours or your team's, and stay up to date from there. Settings →
Commands → Extension sources → **Add from Link…**: paste the repository's address (`git@github.com:you/my-extensions.git`,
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
  [completion sources](input.md#suggestions-and-code-new)) are on once you enable the source, pinned to what it was then: an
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

The config keeps them as `extensionSources`; the repository layout is in [docs/extensions.md](extensions.md#10-extension-sources).

## Plugins

Plugins are ready-made `@` commands for things not everyone needs, like `@stock AAPL 600519 700` for stock quotes.
Installed, they work like any command.

Settings → Commands shows them all: the installed ones under "Can be removed", the others under "Available". Click one, or move with the arrow
keys, and it is at the top of the page, with where it sends your text, its version and its author:

- Not installed, it plays a short demo; nothing is sent. **Install** starts at once.
- Installed, you try it right there: type after its name and see the result. Nothing is inserted anywhere. A plugin that
  uses no network answers as you type; one that does runs only when you press ⏎; an AI one asks before the text goes to
  your AI provider; a link one only says which page it would open.
- **Update** shows when there is a newer version; nothing updates by itself. **Remove…**, or the red trash can on the tile you point at, asks first, and the plugin's
  folder goes to the Trash. A plugin that didn't load can be removed too. **Settings** has its preferences and the switches of its suggestions.

The search field finds every command there, by name, `@name` and what they
do. The library is fetched only when you click Browse Library…, Refresh Library or Retry; the installed plugins work without it. A
plugin that isn't loaded has a warning mark, and choosing it says why.

`@imessage` is offered there too, as a part of the app: nothing is downloaded, it works offline, and **Install** and
**Remove…** put it in the `@` list and take it out (`addonCommands` in the config file). If you used it before, it stays
installed. See [@imessage](commands.md#commands).

Plugins are JavaScript run in a separate process: they can reach only the websites they declare
(HTTPS), and can't read files or run other programs. They come from the
[plugin library](https://github.com/MicroZ-LLC/AllInOneIME-plugins): its index is signed and every file must match it. Your own plugins go in `~/.config/allinoneime/plugins/` ("Open Plugins
Folder", under Commands → Scripts, Sources and Suggestions → "Folders and sources"): local plugins, marked "your own, not reviewed" and never overwritten by the library.
"Link" plugins run no code: they put the text into a web address and open it in the browser, like `@x nice weather
today`, which opens X's composer with the text filled in; posting is up to you on the page. The library has four
(`@x`, `@threads`, `@bsky`, `@weibo`). `@xe` converts currencies: `@xe 100 USD CNY`, `@xe 1000 JPY EUR`, one line
with the date of the rate (rates by ExchangeRate-API). `@days` does dates: `@days +10` →
"Tue, Oct 27 · in 10 days". Writing one: [docs/plugins.md](plugins.md).

Plugins can also complete what you type (new): `@github`'s issues come up as rows as soon as you type `#12`, and Tab
inserts `#1234 Fix login`. Each plugin's completions are on once you install it (0.6.7.2); in Plugins, under
its Settings, a switch for each says what they do and, for one that looks things up as you type, where what you type after `#`
goes, and one you turn off there stays off. See [Suggestions and Code](input.md#suggestions-and-code-new).

Commands that fetch something (plugins and programs) also work inside a sentence: `@reply tell her @stock AAPL is up today`.
The inner ones run first, their output takes their place, and the outer command works on the result. The argument is
the word after the command, plus the uppercase codes or numbers right after it (`@stock AAPL TSLA`, `@stock 600519 700`);
a lowercase word ends it (`@stock SNDK is good to buy` looks up SNDK). Quotes mark it exactly: `@stock "aapl tsla"`.
For a sum there, use `@js`: `@reply the total is @js 23*17 dollars`.
Inside `@agent` and terminal commands they aren't run: those get the text as written (typing `@` there doesn't open the command list).
