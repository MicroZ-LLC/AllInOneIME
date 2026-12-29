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

<img src="docs/media/agent-slack-en.webp" width="100%" alt="Animation: @agent in a Slack message box asks Claude Code to sum up a file; you write something else, and the result is in the message box when you come back, for you to send">

**Hand a task to `@agent` in Slack, carry on, and the result comes back to the message box.**

</div>

## One `@` for anything

<img src="docs/media/anything-en.webp" width="100%" alt="Animation: @3*7+2 gives 23, @saf opens Safari, @call Bob tomorrow at 3pm adds a reminder, and a question gets its answer right there">

Sums, apps, reminders, questions for AI. There are no commands to learn: the list says what `⏎` will do.
`@` works at the start of a line; set a key combination such as ⌥␣ to open the list anywhere.

## Type it rough, pick a better one

<img src="docs/media/improve-en.webp" width="100%" alt="Animation: a rough sentence comes back in three versions with the changes in green, and ⏎ puts one in">

[`@improve`](https://allinoneime.com/guide/commands/improve/) polishes, [`@translate`](https://allinoneime.com/guide/commands/translate/) translates and [`@reply`](https://allinoneime.com/guide/commands/reply/) answers a message. Or select text you already have and press the magic key.

## Chinese and English in one line

<img src="docs/media/chinese-en.webp" width="100%" alt="Animation: typing Chinese after @, with an English word in the middle put in as it is by ⏎">

[Chinese](https://allinoneime.com/guide/features/typing-chinese/) in Pinyin, Shuangpin, Zhuyin, Wubi or Quick; English, French, Korean and Hindi too.

## And also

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
text, such as Autocomplete. Logs never record it. [What is sent, and when](https://allinoneime.com/guide/features/privacy/) · [Every detail](docs/privacy.md)

## More

- [User guide](https://allinoneime.com/guide/): how to use each feature
- [Which apps it works in](docs/app-support.md)
- [Reference](docs/README.md): every detail of commands, keys, typing, settings, plugins and extensions
- [FAQ and troubleshooting](https://github.com/MicroZ-LLC/AllInOneIME/wiki)
- [Development](docs/development.md) and [the rules every change follows](AGENTS.md)
- [Report a problem](https://github.com/MicroZ-LLC/AllInOneIME/issues), or type `@reportissue`

## License

Copyright © 2026 MicroZ LLC. Source available under the [Functional Source License 1.1](LICENSE) (FSL-1.1-ALv2): use it,
change it and share it for anything but a competing product. Each version becomes Apache-2.0 two years after its release.
Versions up to 0.6.1 stay available under the GPL-3.0. [Third-party components](THIRD_PARTY_NOTICES.md)

Made by [Weijian Zhang](https://weijianz.com) at MicroZ LLC.
