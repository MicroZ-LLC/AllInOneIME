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

[How to use](#how-to-use) · [Commands](docs/commands.md#commands) · [Your own commands](docs/own-commands.md#your-own-commands) · [Languages](docs/input.md#input-and-translation) · [Installation](#installation) · [Privacy](#privacy)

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
address. There's nothing else to learn: type the magic key (`@` by default, at the start of a line; or set a key combination such as ⌥␣ to open the commands anywhere) and whatever you want (`@saf`, `@3*7+2`, `@明天下午3点开会`, a sentence),
and the list says what can be done with it, the likeliest first ([One @](docs/commands.md#one--say-what-you-want-new)). Without `@`, your keys go to the app as usual. It also types Chinese
(pinyin, built on Rime and rime-ice), French, Korean (Hangul) and Hindi (Devanagari from Latin letters), and runs
your own scripts as commands.

![@improve and a rough sentence, then ⏎: polished versions, plus rewrites](docs/en/improve.png)

For more detail, each feature has a page under [docs/](docs/) (the table under [Features](#features) links to them), and
[Which apps it works in](docs/app-support.md) says where each one works. See also the
[Wiki](https://github.com/MicroZ-LLC/AllInOneIME/wiki). Made by [Weijian Zhang](https://weijianz.com) at MicroZ LLC.

## Installation

Running it needs macOS 14 or later. The installer is universal: it works on Macs with
Apple silicon and Intel. So far it has only been tested on macOS 27 on Apple silicon (the Intel build only through its self-test under Rosetta).

1. Download `AllInOneIME-<version>.dmg` from [Releases](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest) or [allinoneime.com](https://allinoneime.com/download) (nowhere else) and open it.
2. Double-click "Install AllInOneIME" in it and click Install. The input method goes into `~/Library/Input Methods`
   and "AllInOneIME Settings" into `~/Applications`. For this user only; no administrator password needed.
3. The installer is signed with a Developer ID and notarized by Apple, so the first time macOS only asks whether to open
   an app downloaded from the internet: click Open. (Versions before 0.6.3 weren't notarized: each had to be allowed
   once in System Settings → Privacy & Security → Open Anyway.)

Then add AllInOneIME to your input sources once (System Settings → Keyboard → Text Input → Input Sources → Edit… → + → **English** → AllInOneIME), and switch to it with Ctrl+Space. The first start asks for Accessibility, which it needs. Adding it, the first start, updating, uninstalling and building from source: [Installation details](docs/install.md).

## How to use

Without `@`, it stays out of the way: in English, letters are typed directly and ⏎ is Return. What you type stays on this Mac unless you turn on a feature that says it sends text, such as Autocomplete.
A new install writes English; to type Chinese, French, Korean or Hindi too, add it in the settings (see [Input and translation](docs/input.md#input-and-translation)).

What you're typing (pinyin, a command such as `@improve …`, a note) shows only on the top line of the candidate box, with its cursor, in every app: nothing is shown in the text field until you pick, insert or run it. A click in the same app while you type (anywhere in it, in the same field too), or closing the window or tab, drops the pinyin not yet picked, so nothing of it is left behind. When the field loses the focus any other way (a click in another app, a notification or a dialog takes it, ⌘Tab, the page moves it), the panel hides and what you were typing is kept for that field (pinyin, the `@` list's text, a command you haven't run): back in the field it is there again as it was and you go on typing; if you type in another field instead, it is dropped. It comes back only in the field it was typed in, which the input method tells through macOS Accessibility: where it can't tell (Accessibility not allowed for AllInOneIME, or a page that doesn't tell its fields apart), it is dropped rather than shown in another field. WeChat, which never tells its fields, is the exception: with Accessibility allowed, the draft comes back to its chat box. In Electron apps (Obsidian, Slack), whose fields macOS learns of only once an assistive app asks for them, the input method asks for them (once while the app runs, with Accessibility allowed) and goes by the field told; where the app still tells none, when you left and when you come back, the draft comes back too, as in WeChat. It never comes back in a password field, and it is dropped when you switch to another input source, when the screen locks or the Mac sleeps, and after ten minutes.

Every key, in a table: [Keys](docs/commands.md#keys).

## Features

### New in 0.8.0

- **[`@agent` in Slack](docs/guide/commands/agent.md)**: Claude Code works in the background and puts its answer back into the message box, for you to read and send. In other apps, click the finished task to go back to where you asked, and the answer shows beside the caret.
- **[Chinese after the magic key](docs/guide/features/typing-chinese.md)** is typed as everywhere else, and ⏎ puts letters in as they are, so an English word fits into a Chinese sentence without switching. Letters such as `xswl` that you put in with ⏎ are remembered.
- **Pinyin typed by mistake in English**: select the letters, press the magic key, and ⏎ turns them into Chinese, on this Mac, without AI.
- **[Lock the keyboard](docs/guide/features/clean-keyboard.md)** (from the menu bar panel) to clean it, and hold the lock on the screen for 3 seconds to unlock.
- **[Settings](docs/settings.md)** is five pages with less on each, and a small ⓘ says what a feature is for.
- **A new look** for the command panel, the menu bar panel and Settings, with a caret that casts a soft light.

| Feature | What it does |
|---|---|
| [One @](docs/commands.md#one--say-what-you-want-new) | Type the magic key and anything; the list says what ⏎ does with it, the likeliest first. |
| [Commands](docs/commands.md#commands) | The built-in commands, such as `@improve`, `@translate`, `@question`, `@open` and `@agent`, and the keys. |
| [On the selected text](docs/commands.md#on-the-selected-text-new) | A command works on the text selected in any app, and the result replaces it. |
| [AI commands](docs/commands.md#ai-commands-new) | A name and a prompt, preset or your own, run in one conversation you can go on with. |
| [Notes and reminders](docs/commands.md#notes-and-reminders) | `@note` saves a note and `@reminder` adds a reminder, from any text field. |
| [Action key](docs/commands.md#action-key) | The key that runs a command: ⏎ by default, or Tap ⌥, ⌥Space, Space or a key you record. |
| [Typing results out](docs/commands.md#typing-results-out) | A command's result is typed into the app character by character, instead of at once. |
| [@reply](docs/reply.md) | Three replies you could send to the message you're answering. |
| [@question](docs/question.md) | Ask a question and get the answer in the panel; go on with it as a conversation. |
| [Recent questions](docs/question.md#recent-questions-new) | Your last 5 questions and their answers, shown again without going online. |
| <a id="suggestions-from-a-program-of-your-own-new"></a>[Your own commands](docs/own-commands.md) | Add commands in Settings: an AI instruction, a program, a web page, a text, or suggestions from a program. |
| [Snippets](docs/own-commands.md#snippets-text-you-insert-often-new) | Text you insert often, such as a signature or a meeting link, by its name. |
| [Script extensions and plugins](docs/own-commands.md#script-extensions) | Scripts in any language (Raycast Script Commands too) and ready-made plugins work as commands. |
| [Input and translation](docs/input.md) | Type English, Chinese, French, Korean and Hindi, and choose what `@translate` translates into. |
| [Translate as You Type](docs/input.md#translate-as-you-type) | Hold Shift for 1 second, and what you type is translated as you type it (a prototype). |
| [Autocomplete](docs/input.md#autocomplete-beta-new) | The rest of the sentence shows in gray after the caret, and Tab puts it in (beta). |
| [Suggestions and Code](docs/input.md#suggestions-and-code-new) | Rows from plugins, and from the language you code in, as you type. |
| [Clipboard history](docs/input.md#clipboard-history-new) | ⌃V shows the text and images you copied lately and puts in the one you choose. |
| [Settings](docs/settings.md) | Five pages, a field to say what to change, and the config file. |
| [Per-app settings](docs/settings.md#per-app-settings-new) | No AI in an app, and what a suggestion row inserts there. |
| [Sync through iCloud](docs/settings.md#sync-through-icloud-new) | Your settings, jargon list, commands and learned words the same on all your Macs. |
| [This week's stats](docs/settings.md#this-weeks-stats-new) | How much you used AllInOneIME this week, and a picture of it to share. |
| [Menu bar panel](docs/settings.md#menu-bar-panel) | Reminders, notes, the week and your background tasks under the menu bar icon. |
| [Keyboard lock](docs/guide/features/clean-keyboard.md) | No key does anything while you clean the keyboard; hold the lock on the screen for 3 seconds to unlock. |

### Typing Chinese: Zhuyin, Wubi 86 and Quick

Pinyin and Shuangpin are in [Input and translation](docs/input.md), with the other languages. Three more ways to type Chinese:

- **Zhuyin** (with Chinese input, new): Chinese typing → Zhuyin (注音) types Bopomofo on the Standard (Daqian) layout macOS's own Zhuyin uses: 1 ㄅ, q ㄆ, a ㄇ, z ㄈ, 2 ㄉ…, Space the first tone, 6 ˊ, 3 ˇ, 4 ˋ, 7 ˙ (su3cl3 → 你好). Settings search finds it as zhuyin, bopomofo, 注音 or 大千. It is Rime's own Zhuyin, rime-bopomofo's `bopomofo` schema on rime-terra-pinyin's dictionary (with the rime-stroke and rime-essay data it needs, all LGPL-3.0), which the app carries: nothing to download beyond the Chinese pack, and the first time you pick it its dictionaries are built in a couple of seconds. While a syllable is composed, digits and , . / ; - are its keys, not picks: ↑↓ (← → in a row, which move the caret in the Bopomofo first, as in pinyin: see Candidate layout) move among the candidates, Space after a tone or ⇧1–⇧0 pick one (so does a digit right after a tone, as rime-bopomofo has it), and ⏎ inserts what is composed. The candidate box's top line shows the Bopomofo (ㄋㄧˇ ㄏㄠˇ). It types the Characters you set: picking Zhuyin when you never picked Characters sets them to Traditional (Taiwan) (Taiwan's forms: 為, 裡), and you can change them (Simplified is converted too). Removed candidates work as with pinyin; the words Zhuyin learns are its own (not full pinyin's). Not in Zhuyin: fuzzy pinyin, personal dictionaries (pinyin vocabularies) and English words among the candidates (Latin letters are Zhuyin keys). A tap of Shift inserts what is composed, converted (你好, not su3cl3, as macOS's own Zhuyin does), and goes to English mode, which types English as before. AI commands, `@question`, clipboard history, autocomplete and Translate as You Type work as with pinyin; a follow-up after AI results (`@question`'s next question, a refine) starts with any key that starts a syllable, digits and marks too (1 ㄅ, - ㄦ), while 3, 4, 6 and 7 still pick. After the magic key you type Zhuyin as pinyin is typed there: the keys are matched as command and app names as you type them, and the candidates line with the commands is Zhuyin's (a key that starts a syllable, - ㄦ too, starts the text right after the magic key). It gets a patch of its own (`bopomofo.custom.yaml`: the characters, the removed candidates and Shift, without rime-ice's custom phrases), and the schema list names it; neither is written over a file of your own (with a `default.custom.yaml` of your own, add `- schema: bopomofo` to its `schema_list` yourself).
- **Wubi 86** (with Chinese input, new): Chinese typing → Wubi 86 (五笔 86) types Chinese by the characters' shapes, up to four letters a character: g 一, gggg 王, trnt 我, wqvb 你好. Settings search finds it as wubi, 五笔 or 86. It is Rime's own Wubi, rime-wubi's `wubi86` schema and dictionary (LGPL-3.0), which the app carries: nothing to download beyond the Chinese pack, and the first time you pick it its dictionary is built in a couple of seconds. Its keys are letters, as pinyin's, and its candidates are in the panel as every way's: the first row chosen, ↑↓ move (in a row ← → move the caret in the code a letter at a time first, then the highlight, as in pinyin: see Candidate layout; ⌘← ⌘→ go to the code's start and end, and a click in its line puts the caret there), Space or a digit puts one in (with the caret moved back, the candidate for the letters before it, the rest still typed), Esc drops what is typed. A code with one candidate left waits for you too: nothing goes in by itself at four letters, as in the other ways. `z` then pinyin looks characters up in full pinyin's dictionary, each with its Wubi code beside it. Punctuation is pinyin's (`;` after a code too). It types the Characters you set (Traditional ones converted, with Taiwan's or Hong Kong's quotation marks); removed candidates work as with pinyin, and the words Wubi learns are its own (not full pinyin's). Not in Wubi: fuzzy pinyin, personal dictionaries (pinyin vocabularies), shape codes (hidden) and English words among the candidates (the letters are Wubi codes). A tap of Shift inserts what is composed, converted (王, not gggg), as in Zhuyin, and goes to English mode. AI commands, `@question`, clipboard history, autocomplete and Translate as You Type work as with pinyin; after the magic key the letters are matched as command and app names as you type them, and the candidates line under the commands is Wubi's. It gets a patch of its own (`wubi86.custom.yaml`: the characters, the removed candidates and Shift, and rime-ice's punctuation and dictionary in place of the files rime-wubi's schema takes from other repositories), and the schema list names it; neither is written over a file of your own (with a `default.custom.yaml` of your own, add `- schema: wubi86` to its `schema_list` yourself).
- **Quick (Sucheng)** (with Chinese input, new): Chinese typing → Quick (速成, also called Simplified Cangjie or 簡易) types each character with the first and last letters of its Cangjie code, one or two letters a character: a 日, ab 明, of 你, hi 的 (我 second), x 的, z 我; ofhi types 你的 as a phrase. Settings search finds it as quick, simplified cangjie, cangjie, sucheng, jianyi, 速成, 簡易, 簡易倉頡 or 簡化倉頡. It is Rime's own Quick, rime-quick's `quick5` schema and dictionary with rime-cangjie's Cangjie table they are made from (LGPL-3.0 by their projects' licence files), which come with the Chinese language pack (its version 1.1.0 or later) and not with the app, because the Cangjie table's own header still says GPL: nothing to download beyond the Chinese pack, and the first time you pick it its dictionary is built in a couple of seconds. With an earlier pack, Settings → Typing says the Chinese language pack needs an update, with Download, and pinyin types as before until it's there. It works as Wubi 86 does: its keys are letters, and its candidates are in the panel as every way's: the first row chosen, ↑↓ move (in a row ← → move the caret in the code a letter at a time first, then the highlight; ⌘← ⌘→ go to the code's start and end, and a click in its line puts the caret there), Space or a digit puts one in, Esc drops what is typed, and a code with one candidate left waits for you. The candidate box's top line shows the letters you typed (`of hi`), not Cangjie's radicals. `` ` `` then pinyin looks characters up in full pinyin's dictionary. `'` ends a code; punctuation is pinyin's (`;` after a code too). Its dictionary is in Traditional characters: picking Quick when you never picked Characters sets them to Traditional (Hong Kong), and you can change them (Taiwan's, or Simplified: converted). Removed candidates work as with pinyin, and the words Quick learns are its own (not full pinyin's). Not in Quick: fuzzy pinyin, personal dictionaries (pinyin vocabularies), shape codes (hidden) and English words among the candidates (the letters are Quick codes). A tap of Shift inserts what is composed, converted (你, not of), and goes to English mode. AI commands, `@question`, clipboard history, autocomplete and Translate as You Type work as with pinyin. It gets a patch of its own (`quick5.custom.yaml`: the characters, the removed candidates and Shift, the letters in its line, and rime-ice's dictionary for the lookup in place of the one rime-quick's schema takes from another repository), and the schema list names it; neither is written over a file of your own (with a `default.custom.yaml` of your own, add `- schema: quick5` to its `schema_list` yourself).

| Key | What it does | Default |
|---|---|---|
| `pinyinScheme` | How pinyin is typed: absent or `"full"` for full pinyin, or a Shuangpin scheme (rime-ice's schema): `"double_pinyin_flypy"` (Xiaohe), `"double_pinyin"` (Ziranma), `"double_pinyin_mspy"` (Microsoft), `"double_pinyin_sogou"` (Sogou), `"double_pinyin_abc"` (Zhineng ABC), `"double_pinyin_jiajia"` (Pinyin Jiajia) or `"double_pinyin_ziguang"` (Ziguang); or `"bopomofo"` for Zhuyin (rime-bopomofo's schema), `"wubi86"` for Wubi 86 (rime-wubi's), `"quick5"` for Quick (rime-quick's) | absent (full pinyin) |

## Which apps it works in

AllInOneIME is an input method, so it types wherever macOS lets you type: Mac apps, web pages in any browser, chat apps, terminals and code editors. Its keys and panels work the same way in every app. Apps differ in what the input method can read from them, such as the selected text or the window in front. In password fields macOS switches to its own keyboard. The list, app by app: [Which apps it works in](docs/app-support.md).

## Setting up the AI

A new install starts on AllInOneIME Cloud: sign in, and there are 200 free requests a day. You can also use your own provider (Amazon Bedrock, Claude API, Gemini or an OpenAI-compatible service) or Apple Intelligence on this Mac, and a CLI you already use (Claude Code, Codex, Antigravity or Kiro CLI) can answer `@question`. Autocomplete is the exception: it always uses AllInOneIME Cloud, whichever AI you pick. It is off by default. Before a request goes out, sensitive information such as email addresses and API keys can be hidden. How to set up each one: [Setting up the AI](docs/ai-setup.md).

### @question in a session of its own (new)

Settings → AI is where you choose the one AI (the current one on a row with Change ▾, which shows every AI as a card, by how they connect; one click chooses). Choosing Claude Code, Codex,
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
(search it and, where the CLI has a tool for it, open pages), and beyond that only what the MCP servers you checked
offer to read: it can't read, list or change files on this Mac, run commands, use the CLI's
extensions, plugins or apps, or start other agents, and it asks you for nothing; its MCP servers only as checked under
**MCP Servers** in the AI's Model and Connection (Claude Code, Codex, Kiro CLI): Settings lists the servers in that CLI's own config (Claude
Code's `.claude.json`, Codex's `config.toml`, Kiro's `~/.kiro/settings/mcp.json`; only read), none checked at first, and a
server checked gives the session its **read-only** tools only (a tool whose `readOnlyHint` is true; one that sends,
writes or changes anything, or doesn't say, is never given), listed as you check it and each time the page shows,
saved as `sessionMCP` in the config (this Mac's own, never synced; the read-only tools as last listed, so a server whose tools changed is listed again as the page shows); only the servers checked start, and of the CLI's own
tools only the web tools are open (Claude Code:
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
typed or picked, or the Ask AI row of the @ list highlighted; not for the magic key alone, nor in an app without AI or during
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
what has to be fast (rewriting, translating, replies) goes to the provider you set up before (a key added,
an AWS profile, AllInOneIME Cloud signed in), else to Apple Intelligence on this Mac where it's available; with
neither, rewriting and translating go to the session too, more slowly, each request in a conversation of its own with no web
tools (never an `@question` conversation, however long it waits behind a question being answered). Autocomplete doesn't
follow this choice: it always uses AllInOneIME Cloud and needs its sign-in, whatever AI is chosen. Signed out, it is off,
and nothing stands in for it. Settings says which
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

## Privacy

Typing is local. Text goes out when you send it on purpose (the action key on a command), or with a feature you turned on that says it sends text, such as Autocomplete, and only to the AI provider or service named for it. Logs don't record what you type. Three items follow, the last one under its own heading; every other item, with where it goes and the switch that turns it off: [Privacy in detail](docs/privacy.md).

- With Claude Code, Codex, Antigravity or Kiro CLI chosen in Settings → AI, `@question` and the later rounds of an AI command's conversation (with the command's prompt) go to that CLI on this Mac, under its own account and service, instead of the provider: the question asked now, its values hidden as for the provider, and for a question about AllInOneIME a few excerpts of the user guide. Each conversation is a new one in the session, its history kept with that CLI (its own session history, named AllInOneIME where the CLI names sessions); nothing is carried from one conversation to the next. Whichever CLI it is, the session may only read the web (search it and, where the CLI has a tool for it, open pages): it can't read, list or change files on this Mac, run commands, or use the CLI's extensions, plugins or other agents, and of its MCP servers only the ones you checked in Settings → AI, and only their read-only tools (search, read): what such a tool sends to its server (a search, a page to read) goes where that server goes, as it would from the CLI itself; a question with text you didn't type gets none. With such a server checked, the session can still open web pages: a page or a tool's result with instructions in it could have it put what a tool read into an address it opens, as with any agent given both. To show how many read-only tools a checked server has, Settings → AI → Model and Connection itself asks it for its tool list (`initialize`, `tools/list`, nothing else) as you check it and each time the page shows: a program server is started on this Mac for that and stopped, a remote one is sent those requests with the headers the CLI's config gives it (a sign-in token, say), refusing redirects to another scheme, host or port; nothing you typed goes with them. With text you didn't type in the question (selected text, a screenshot's text, a page or another command's output inside it), which could tell the agent to send the conversation to an address of its own, the session may fetch only the addresses you typed yourself, and with none its web tools are off (so too in an AI command's conversation on text you pasted or dictated, where no address in that text counts as typed; nor does one in a question you pasted or dictated into, or in a follow-up you pasted into): Claude Code is kept to those addresses' sites; Codex, Antigravity and Kiro CLI have no web tools then, since they can't be kept to addresses (Antigravity's hook also denies every tool, including web search, in that mode). Continued in Terminal (⌘⏎), it is the CLI as you set it up, a normal interactive session with your own rules, settings, permission prompts, tools and MCP servers, not the web-only session. Whether each CLI is signed in is looked at only by Settings → AI, with a CLI chosen or its choices open. With no faster AI set up (see above), rewriting and translating go to it too, each with its own isolated redaction table so nothing hidden in an `@question` session can be restored into another app.
- Language pack updates (Chinese 0.7.7, Korean and Hindi 0.7.9): with one of these packs installed, about 30 seconds after the input method starts
  and with each update check, AllInOneIME asks for https://languages.allinoneime.com/packs.json and its signature
  `packs.json.sig` (the signed list of language packs); when the list offers a newer version of a pack you have, made for this
  version, AllInOneIME downloads it by itself, without asking, from the address the list gives, on our own site (https://allinoneime.com/download/) or a GitHub release, and when that release can't be reached or is very slow, from our own site by itself (Chinese about 35 MB, the others a few KB),
  checks it against the signature and its SHA-256, and installs it in the background. These requests carry the
  system's default User-Agent (the app's name and build number, the versions of macOS's network library and of Darwin)
  and nothing else of yours: no install ID, nothing you typed, none of your settings. Turning off "Check for updates
  automatically" (Settings → General) stops them; a pack you removed is never downloaded. The Chinese pack (from its 1.1.0)
  carries rime-ice's Lua scripts, which run in the input method with your user account's rights (they can read and
  write your files): whoever holds the language packs' signing key can send code to this Mac this way, without a click.

### This week's stats: what is kept

- This week's stats (Settings → General → This Week, `@stats`, the menu bar panel's card) keep counts and command names, never what you type: each command run (its name, whether it is your own, built-in or a plugin's, whether it used AI), the apps they ran in as salted hashes of their bundle IDs (only how many apps is shown), the clipboard history pastes and how many characters you typed through the input method (a number only, never the characters themselves), per day, for the last 8 calendar weeks, in `~/Library/Application Support/AllInOneIME/usage.json` (readable only by your user account), not in config.json. A command of your own that you delete or rename loses its name there (its runs are kept, without it; one still waiting for its answer then isn't counted). The salt is random and isn't in that file: it is the input method's own keychain item, on this Mac only, never synced (lost, a new one is made, and the week's apps are counted again from there; if the keychain won't keep it or can't read it, the apps aren't counted until the input method starts again, and those counted before are kept). A usage.json that can't be read is kept beside it as `usage.json.unreadable-<date>`, never written over. Nothing is counted during secure input or in a field AllInOneIME knows is a password field. Never what you typed, a command's text or what was pasted, never a time finer than the day. They stay on this Mac: never synced (not with iCloud either), never sent. The picture goes only where you copy or save it. Settings → Privacy → Learned… lists them; Forget there, or Forget All, deletes them (those kept aside too) and the salt, and a command still waiting for its answer isn't counted when it comes.

## Development

How to build, test and change AllInOneIME: [Development details](docs/development.md), and [AGENTS.md](AGENTS.md), the rules every change follows.

Releasing a version. The release pipeline, [AllInOneIME-release](https://github.com/MicroZ-LLC/AllInOneIME-release), builds,
signs, notarizes and publishes it from one commit here; its README has the owner's part and what to do when a job fails.
The in-app updater reads https://allinoneime.com/update-v2.json, signed with the releases' own key. The core stays pinned
by `revision:` to the end: the pipeline refuses `exact:`.

1. The core's version, in [the core's repository](https://github.com/MicroZ-LLC/AllInOneIME-Core): a pull request on
   its `release-<version>` bumps `Sources/AllInOneIMECore/AppVersion.swift`; merge it once its Quality gate passes
   (with a merge commit). That commit, the branch's tip, is the core the release ships. Don't tag it yet: a tag is never
   moved, so it waits until the release is out (step 8).
2. When the app needs a newer Chinese pack, publish the pack **before** the app, in
   [MicroZ-LLC/AllInOneIME-languages](https://github.com/MicroZ-LLC/AllInOneIME-languages) (its README says how: it builds,
   tests and publishes the pack and signs `packs.json`). Then raise the pin here: `PACK_VERSION` and `PACK_SHA256` in the Makefile, for
   the published `zh-pinyin-<version>.tar.xz`. `make deps` downloads it and the tests type with it; if it is made from
   another rime-ice release, `make deps` stops and says how to renew `Scripts/rime-ice-files.sha256`. The pipeline checks
   that the pinned pack's release is there. Once the app is out, it updates an older pack it finds by itself
   (`LanguagePackAutoUpdate`); an app published first would lack what the new pack brings until the pack is.
3. The release commit, here, on a branch `<version>/release` off `release-<version>`:
   - Pin the core's commit of step 1, by revision as during the cycle: `coreRevision` in `Package.swift` takes it, then
     `swift package resolve`.
   - Bump the three Info.plists: the version (`AppVersionTests` checks they agree with the core's `AppVersion.swift`) and
     one build number, higher than the last release's.
   - Write the changelogs: `mkdir -p build && python3 Scripts/changelog.py release <version> <YYYY-MM-DD>
     --summary-en "…" --summary-zh "…" > build/release-notes.md` dates the unreleased section of both, with the fragments
     in `changes/` added to it (each change writes one, AGENTS.md rule 15), and removes the fragments with `git rm`. The
     summaries (a sentence or two each, 10 to 300 characters, plain text without links) become each section's first line,
     `**New:** …` and `**新功能：** …`: the pipeline takes the update window's text from there, and the release's notes
     from the two sections. `python3 Scripts/changelog.py preview` prints them beforehand, changing nothing.
   - `make lint`, then commit all of it (`Package.swift`, `Package.resolved`, the Info.plists, the changelogs, the
     removed fragments) and open a pull request into `release-<version>`. Merge it once its "Quality gate" and
     "review" pass. The branch's tip is now the release commit.
   - Wait until the Quality runs of the two pushes, `release-<version>`'s here on that commit and in the core's repository
     on the commit pinned, have finished green. Merge nothing more into either branch until the release is out: the
     pipeline takes only their tips.
   - On an unlocked Mac, `make test-screen`: the tests that need windows drawn on screen, which CI skips while the Mac
     mini's screen is locked (its Quality run says so in a warning and in its summary, and the weekly health report
     counts the runs that skipped them). Not optional unless the release commit's own Quality run didn't skip them.
4. Start the pipeline for that commit: `gh workflow run release.yml -R MicroZ-LLC/AllInOneIME-release -f version=<version>
   -f commit=<the release commit>`. Its first job checks all of the above and that no issue labelled `release-blocker` is
   open; `python3 tools/release.py status <version>`, in a checkout of that repository, lists beforehand what it would
   refuse. It builds with `make release-parts` and keeps no debug
   symbols, without which that build's crash reports name no functions. The Quality run of the release commit builds the same in the
   same folder and keeps its symbols for 90 days (`release-parts`, the artifact `symbols-…`), and its log has the apps' UUIDs. Before
   the second click, check that the candidate's (`dwarfdump --uuid`) are the same, and keep the symbols elsewhere for good. What it signs is pinned in its `pins.json`: a change of the provisioning
   profile, the entitlements, the apps' binaries or the disk image's files needs a pull request there first.
5. The first click, about 50 minutes later, is the owner's: approve `1-sign-rc` on GitHub Mobile. The pipeline signs and
   notarizes the apps and the disk image, and checks them.
6. Install that candidate, `python3 tools/onscreen.py install <version> --run <the run's ID>` (in the pipeline's
   checkout), run the on-screen checks and tell the owner the run number it prints. The second click is the owner's too,
   after trying it: approve `2-ship-to-all-users` for that run number. The pipeline then publishes the GitHub release
   `v<version>`, which makes the tag `v<version>` here on the release commit, with its notes, the disk image's SHA-256
   and the signed update manifest.
7. The website, only once that job is green (if it failed, leave the website as it is: the pipeline's README says what to
   do): whoever started the release opens a pull request in MicroZ-LLC/AllInOneIME-site that puts the release's
   `update-v2.json` and `update-v2.json.sig`, byte for byte, into `public/`. Merging it deploys the site (its `Deploy`
   workflow). Check both files live; the apps check once a day, and `AllInOneIME --check-update` shows what they see.
   `update.json` (and its `.sig`), which 0.7.0 and earlier read, stays as it is: it names 0.7.1 for good.
8. Tag the core: `git push <the core's remote> <the pinned commit>:refs/tags/v<version>`. The Windows shell
   (MicroZ-LLC/AllInOneIME-Windows) builds on that tag, and the core's "Release tags" rule refuses to move or delete it: a
   core bug found after this needs a new version.
9. Only then the release pull request, from `release-<version>` into `mainline`: its gate's `make core-pin` wants the
   pinned commit to be the core's tag `v<version>` (as `revision:`, the way it was released, or as `exact:`). Merge it
   with a merge commit once its "Quality gate" and "review" pass, so that the tagged release commit is on `mainline`; the
   merge commit gets no tag.
10. In [the core's repository](https://github.com/MicroZ-LLC/AllInOneIME-Core), a pull request from `release-<version>`
    into its `mainline`; merge it (a merge commit). Then cut the next `release-<next>` from `mainline` in both
    repositories together, and here open the next cycle with a pull request into the new `release-<next>` that pins
    the head of the core's `release-<next>` (`coreRevision`, then `swift package resolve`).

**By hand, if the pipeline can't be used** (GitHub Actions is down for days, and the release can't wait), on a Mac that has
the Developer ID certificate and the releases' key in its keychain. Steps 1 to 3 are the same; then, from the release
commit (`git checkout <it>`):

- `make dmg NOTARY_PROFILE=<profile>`: `build/AllInOneIME-<version>.dmg` with its `.sha256`,
  `build/AllInOneIME-<version>-update.zip` (both apps, as the disk image's installer carries them), and
  `build/AllInOneIME-<version>-symbols.zip`: keep that one, not published, since only it names the functions in that
  build's crash reports (`docs/development.md`). The apps and the
  image are signed with the Developer ID Application certificate in the keychain, and the image is notarized with
  that `xcrun notarytool` keychain profile and stapled. The input method carries the Developer ID provisioning profile
  (`Resources/Signing/AllInOneIME-DeveloperID.provisionprofile`, `DIST_PROFILE`), which grants its keychain entitlements;
  the build stops if the profile doesn't list the signing certificate, provision all devices, or have 30 days left
  (`Scripts/profile-entitlements.sh`) or the signature lacks the keychain entitlements, and runs the signed input method
  once (macOS kills one whose profile doesn't fit). An empty `DIST_PROFILE` stops it too: a release without the
  entitlements would lose sight of every key that moved into iCloud Keychain. It stops as well if anything GPL is in the
  app (`Scripts/check-bundle-licenses.sh`).
  The profile lists the team's three Developer ID Application certificates (all G1) only: before signing with another
  (a G2 one), make a new profile in the developer portal (by hand: the App ID's signing isn't left to Xcode) that lists
  it, and commit it.
- `make update-manifest UPDATE_SUMMARY_EN="…" UPDATE_SUMMARY_ZH="…"`, with the changelogs' summaries (for a staged release
  also `UPDATE_SHARE=25`, the percentage of Macs that install it by themselves: run it again with a larger number to raise
  it, and leave it out for everyone): writes `public/update-v2.json` in the website's repository,
  MicroZ-LLC/AllInOneIME-site, checked out beside this one (`../AllInOneIME-site`, or where `SITE_DIR` says) (version,
  build and minimum macOS read from the apps, the asset's address, size and SHA-256, the release notes' address and the
  summary) and signs it into `update-v2.json.sig` with the key from the login keychain (`allinoneime-releases-signing`;
  macOS may ask to allow access). Commit both there, and don't push them yet.
- For a beta first, the same with `UPDATE_BETA=1`: it writes `update-beta.json` and its `.sig`, which only the Macs with
  "Get beta updates" on read, and leave the GitHub release out of "Latest", which the download links follow. Once it has held
  up, `make update-promote` copies those two files over `update-v2.json` and its `.sig`: the same build, for everyone, and
  its GitHub release becomes "Latest". A beta with a problem is replaced by the next one, under a higher version.
- The GitHub release `v<version>`, as a draft on the release commit: the disk image, its `.sha256` and the update archive,
  with `build/release-notes.md` as its notes and the disk image's SHA-256 line at the end. Publishing it makes the tag,
  and is the owner's to do (only an admin and the pipeline's App may make tags here); nothing in it can be changed after
  that, so every file goes in first. When it is published in MicroZ-LLC/AllInOneIME-releases instead, add
  `RELEASE_REPOSITORY=MicroZ-LLC/AllInOneIME-releases` to `make update-manifest`.
- Once its files download, push the website's commit to its `main`, which deploys it. Then steps 8 to 10.

## License

Copyright © 2026 MicroZ LLC. Source available under the [Functional Source License 1.1](LICENSE) (FSL-1.1-ALv2): use it,
read it, change it and share it for anything but a competing product. Each version becomes Apache-2.0 two years after
its release. Versions up to 0.6.1 were released under the GPL-3.0 and stay available under it.

Third-party components (librime and its plugins under BSD-3-Clause; the Chinese language pack, rime-ice's data and Lua
scripts under GPL-3.0 and Quick's data under LGPL-3.0, none of it in the app; Zhuyin's data, rime-bopomofo, rime-terra-pinyin, rime-stroke and rime-essay, and Wubi's, rime-wubi, under LGPL-3.0) are listed in
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
