<div align="center">

**English** · [简体中文](README.zh-CN.md) · [繁體中文](docs/readme/README_zh-TW.md) · [日本語](docs/readme/README_ja.md) · [한국어](docs/readme/README_ko.md) · [Français](docs/readme/README_fr.md) · [Deutsch](docs/readme/README_de.md) · [Español](docs/readme/README_es.md) · [Português (Brasil)](docs/readme/README_pt-BR.md) · [Italiano](docs/readme/README_it.md) · [Русский](docs/readme/README_ru.md) · [Tiếng Việt](docs/readme/README_vi.md) · [ไทย](docs/readme/README_th.md) · [Bahasa Indonesia](docs/readme/README_id.md) · [हिन्दी](docs/readme/README_hi.md) · [العربية](docs/readme/README_ar.md) · [Türkçe](docs/readme/README_tr.md)

<br>

<img src="Resources/AppIcon.png" width="112" alt="AllInOneIME icon">

# AllInOneIME

## Type `@`, then anything.

A macOS input method with AI in every text field.

**[Download](https://allinoneime.com/download)** · **[User guide](https://allinoneime.com/guide/)** · **[Website](https://allinoneime.com)**

[![Release](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#install)
[![Notarized by Apple](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#install)
[![License: FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](LICENSE)

<img src="docs/demo.gif" width="820" alt="An animated demo: type @3*7+2 and the list shows 23 first, ⏎ puts it in; @saf lists Open Safari; @call mom tomorrow 3pm lists a Reminder; @how do I undo a commit lists Ask AI">

</div>

| You type | ⏎ does |
|---|---|
| `@3*7+2` | puts in **23** |
| `@saf` | opens **Safari** |
| `@call mom tomorrow 3pm` | adds a **reminder** |
| `@how do I undo a commit` | **asks AI**, the answer right there |
| `@` + any sentence | **improves** or **translates** it |

There are no commands to learn: the list says what `⏎` will do, the likeliest first. Without `@`, you type as usual.
`@` works at the start of a line; set a key combination such as ⌥␣ to open the list anywhere.

## What it does

- **[Write](https://allinoneime.com/guide/commands/improve/)**: `@improve` polishes a draft, `@translate` translates it, `@reply` answers a message.
- **[Ask](https://allinoneime.com/guide/commands/question/)**: the answer shows beside the caret, and you can go on asking.
- **[Hand over a task](https://allinoneime.com/guide/commands/agent/)**: `@agent` gives it to Claude Code, Gemini CLI or Kiro CLI.
- **[Selected text](https://allinoneime.com/guide/commands/improve/)**: select it in any app and press the magic key; the result replaces it.
- **[Type in five languages](https://allinoneime.com/guide/features/typing-chinese/)**: English, Chinese (Pinyin, Shuangpin, Zhuyin, Wubi or Quick), French, Korean and Hindi.
- **[Clipboard history](https://allinoneime.com/guide/features/clipboard-history/)**: `⌃V` shows the text and images you copied lately.
- **[Autocomplete](https://allinoneime.com/guide/features/autocomplete/)** (beta, off by default): the rest of the sentence shows after the caret, `Tab` takes it.
- **[Your own commands](https://allinoneime.com/guide/features/plugin-library/)**: a prompt, a script or a plugin.

## New in 0.8.0

- `@agent` in Slack puts the result back into the message box, for you to read and send.
- Chinese after `@` types as it does everywhere else, and `⏎` puts an English word in without switching.
- Typed pinyin in English by mistake? Select it, press the magic key, then `⏎`.
- [Lock the keyboard](https://allinoneime.com/guide/features/clean-keyboard/) from the menu bar panel while you clean it.
- Simpler Settings, and a new look.

[All changes](CHANGELOG.md)

## Install

1. [Download it](https://allinoneime.com/download), open the disk image and double-click **Install AllInOneIME**.
2. In **System Settings → Keyboard → Text Input → Input Sources → Edit…**, click **+**, choose **English**, then **AllInOneIME**.
3. Press `⌃Space` to switch to it, and allow **Accessibility** when it asks.

It needs macOS 14 or later, on Apple silicon or Intel. [Updating, uninstalling and building from source](docs/install.md)

## AI and privacy

Sign in to AllInOneIME Cloud for 200 free requests a day, or use your own: Claude, Gemini, OpenAI-compatible services,
Amazon Bedrock, Apple Intelligence on this Mac, or a CLI you already have, such as Claude Code. [Set up the AI](docs/ai-setup.md)

What you type stays on your Mac. Text goes out only when you run an AI command, or turn on a feature that says it sends
text, such as Autocomplete. [What is sent, and when](https://allinoneime.com/guide/features/privacy/) · [Every detail](docs/privacy.md)

## More

- [User guide](https://allinoneime.com/guide/): how to use each feature
- [Which apps it works in](docs/app-support.md)
- Reference: [commands and keys](docs/commands.md), [typing](docs/input.md), [settings](docs/settings.md), [your own commands](docs/own-commands.md), [script extensions](docs/extensions.md), [plugins](docs/plugins.md)
- [FAQ and troubleshooting](https://github.com/MicroZ-LLC/AllInOneIME/wiki)
- [Development](docs/development.md) and [the rules every change follows](AGENTS.md)
- [Report a problem](https://github.com/MicroZ-LLC/AllInOneIME/issues), or type `@reportissue`

## License

Copyright © 2026 MicroZ LLC. Source available under the [Functional Source License 1.1](LICENSE) (FSL-1.1-ALv2): use it,
change it and share it for anything but a competing product. Each version becomes Apache-2.0 two years after its release.
Versions up to 0.6.1 stay available under the GPL-3.0. [Third-party components](THIRD_PARTY_NOTICES.md)

Made by [Weijian Zhang](https://weijianz.com) at MicroZ LLC.
