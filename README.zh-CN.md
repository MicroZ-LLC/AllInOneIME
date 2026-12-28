<div align="center">

[English](README.md) · **简体中文** · [繁體中文](docs/readme/README_zh-TW.md) · [日本語](docs/readme/README_ja.md) · [한국어](docs/readme/README_ko.md) · [Français](docs/readme/README_fr.md) · [Deutsch](docs/readme/README_de.md) · [Español](docs/readme/README_es.md) · [Português (Brasil)](docs/readme/README_pt-BR.md) · [Italiano](docs/readme/README_it.md) · [Русский](docs/readme/README_ru.md) · [Tiếng Việt](docs/readme/README_vi.md) · [ไทย](docs/readme/README_th.md) · [Bahasa Indonesia](docs/readme/README_id.md) · [हिन्दी](docs/readme/README_hi.md) · [العربية](docs/readme/README_ar.md) · [Türkçe](docs/readme/README_tr.md)

<br>

<img src="Resources/AppIcon.png" width="112" alt="AllInOneIME 图标">

# AllInOneIME

## 打 `@`，再打任何字。

一个 macOS 输入法，在每个输入框里都能用 AI。

**[下载](https://allinoneime.com/download)** · **[使用指南](https://allinoneime.com/guide/zh-cn/)** · **[官网](https://allinoneime.com/zh/)**

[![Release](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#安装)
[![已通过 Apple 公证](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#安装)
[![许可证：FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](LICENSE)

<img src="docs/demo.gif" width="820" alt="动图演示：输入 @3*7+2，列表第一行是 23，按 ⏎ 就写进文本；@saf 列出“打开 Safari”；@call mom tomorrow 3pm 列出“提醒”；@how do I undo a commit 列出“问 AI”">

</div>

| 你打 | ⏎ 做什么 |
|---|---|
| `@3*7+2` | 上屏 **23** |
| `@saf` | 打开 **Safari** |
| `@明天下午3点开会` | 加一条**提醒事项** |
| `@红烧肉怎么做` | **问 AI**，答案就在原地 |
| `@` + 任何一句话 | **润色**或**翻译** |

不用记命令：列表会写明按 `⏎` 会做什么，最可能的排第一。不打 `@` 时，照常打字。
`@` 打在行首才有用；也可以设一个组合键，如 ⌥␣，在哪里按都能打开列表。

## 能做什么

- **[写](https://allinoneime.com/guide/zh-cn/commands/improve/)**：`@improve` 润色草稿，`@translate` 翻译，`@reply` 帮你回消息。
- **[问](https://allinoneime.com/guide/zh-cn/commands/question/)**：答案显示在光标旁，可以接着问。
- **[交代任务](https://allinoneime.com/guide/zh-cn/commands/agent/)**：`@agent` 交给 Claude Code、Gemini CLI 或 Kiro CLI 去做。
- **[改选中的文字](https://allinoneime.com/guide/zh-cn/commands/improve/)**：在任何 App 里选中文字，按魔法键，结果直接替换。
- **[打五种语言](https://allinoneime.com/guide/zh-cn/features/typing-chinese/)**：中文（全拼、双拼、注音、五笔、速成）、英文、法语、韩语和印地语。
- **[剪贴板历史](https://allinoneime.com/guide/zh-cn/features/clipboard-history/)**：按 `⌃V`，列出最近复制的文字和图片。
- **[续写](https://allinoneime.com/guide/zh-cn/features/autocomplete/)**（Beta，默认关）：后半句显示在光标后面，按 `Tab` 接受。
- **[自己加命令](https://allinoneime.com/guide/zh-cn/features/plugin-library/)**：一段提示词、一个脚本或一个插件都行。

## 0.8.0 新功能

- 在 Slack 里用 `@agent`，做完后结果放回消息框，由你看过再发送。
- 在 `@` 后面打中文和平时一样；中间要打英文，按 `⏎` 就原样放进去，不用切换。
- 忘了切中文，打成一串字母？选中它们，按魔法键，再按 `⏎` 就变成中文。
- 想擦键盘，先从菜单栏面板[把键盘锁住](https://allinoneime.com/guide/zh-cn/features/clean-keyboard/)。
- 设置更简单，界面换了新样子。

[全部更新](CHANGELOG.zh-CN.md)

## 安装

1. [下载](https://allinoneime.com/download)并打开，双击**安装 AllInOneIME**。
2. 打开**系统设置 → 键盘 → 文字输入 → 输入法 → 编辑…**，点 **+**，选**英语**，再选 **AllInOneIME**。
3. 按 `⌃空格` 切换到它。它请求**辅助功能**权限时，点允许。

需要 macOS 14 以上，Apple 芯片和 Intel 都行。[更新、卸载和从源码编译](docs/zh-CN/install.md)

## AI 和隐私

登录 AllInOneIME 云，每天免费 200 次。也可以用你自己的：Claude、Gemini、兼容 OpenAI 的服务、Amazon Bedrock、
本机的 Apple Intelligence，或你已经在用的 CLI，比如 Claude Code。[怎么配置](docs/zh-CN/ai-setup.md)

你打的字留在这台 Mac 上。只有执行 AI 命令，或打开了写明会发送文字的功能（比如续写），文字才会发出去。
[什么时候发什么](https://allinoneime.com/guide/zh-cn/features/privacy/) · [隐私详情](docs/zh-CN/privacy.md)

## 更多

- [使用指南](https://allinoneime.com/guide/zh-cn/)：每个功能怎么用
- [在哪些 App 里能用](docs/zh-CN/app-support.md)
- 详细参考：[命令和按键](docs/zh-CN/commands.md)、[输入](docs/zh-CN/input.md)、[设置](docs/zh-CN/settings.md)、[自己加命令](docs/zh-CN/own-commands.md)、[脚本扩展](docs/extensions.md)、[插件](docs/plugins.md)
- [常见问题和排查](https://github.com/MicroZ-LLC/AllInOneIME/wiki/首页)
- [开发](docs/zh-CN/development.md)，以及[每个改动都要遵守的规则](AGENTS.md)
- [报告问题](https://github.com/MicroZ-LLC/AllInOneIME/issues)，或者打 `@reportissue`

## 许可证

Copyright © 2026 MicroZ LLC。源码公开，采用 [Functional Source License 1.1](LICENSE)（FSL-1.1-ALv2）：除了做竞品，
怎么用、改、分享都行。每个版本发布满两年后转为 Apache-2.0。0.6.1 及以前的版本仍可按 GPL-3.0 使用。[第三方组件](THIRD_PARTY_NOTICES.md)

作者：[Weijian Zhang](https://weijianz.com)，MicroZ LLC。
