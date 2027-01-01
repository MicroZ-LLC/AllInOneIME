<div align="center">

[English](README.md) · **简体中文** · [繁體中文](docs/readme/README_zh-TW.md) · [日本語](docs/readme/README_ja.md) · [한국어](docs/readme/README_ko.md) · [Français](docs/readme/README_fr.md) · [Deutsch](docs/readme/README_de.md) · [Español](docs/readme/README_es.md) · [Português (Brasil)](docs/readme/README_pt-BR.md) · [Italiano](docs/readme/README_it.md) · [Русский](docs/readme/README_ru.md) · [Tiếng Việt](docs/readme/README_vi.md) · [ไทย](docs/readme/README_th.md) · [Bahasa Indonesia](docs/readme/README_id.md) · [हिन्दी](docs/readme/README_hi.md) · [العربية](docs/readme/README_ar.md) · [Türkçe](docs/readme/README_tr.md)

<br>

<img src="Resources/AppIcon.png" width="112" alt="AllInOneIME 图标">

# AllInOneIME

## 在哪打字，就在哪点亮 AI。

一个 macOS 输入法，在每个输入框里都能用 AI。

**[下载](https://allinoneime.com/download)** · **[使用指南](https://allinoneime.com/guide/zh-cn/)** · **[官网](https://allinoneime.com/zh/)**

[![Release](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#安装)
[![已通过 Apple 公证](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#安装)
[![许可证：FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](LICENSE)

<img src="docs/media/agent-slack-zh.webp" width="100%" alt="动画：在 Slack 的消息框里打 @agent，让 Claude Code 总结一个文件；去写别的，回来时结果已经在消息框里，由你发送">

**在 Slack 里打 `@agent` 交代一件事，去忙别的，结果自己回到消息框。**

</div>

## 能做什么

- **[自动补全](https://allinoneime.com/guide/zh-cn/features/autocomplete/)，直接打就行**：打 `3+5=` 出 `8`，`5 miles` 出公里，`3pm PST` 出你这边的时间，按 `Tab` 放进去。写“我明天下午3点把报价发给你”，按 `Tab` 就加一条提醒。后半句也能帮你续上。登录后在设置里打开“续写（Beta）”就有。
- **粗略打一句，挑一句好的**：[`@improve`](https://allinoneime.com/guide/zh-cn/commands/improve/) 润色，[`@translate`](https://allinoneime.com/guide/zh-cn/commands/translate/) 翻译，[`@reply`](https://allinoneime.com/guide/zh-cn/commands/reply/) 帮你回消息。选中已有的文字也能改。
- **要它做事，打 `@`**：[问问题](https://allinoneime.com/guide/zh-cn/commands/question/)，[打开 App](https://allinoneime.com/guide/zh-cn/commands/open/)，或[把活交给 Claude Code](https://allinoneime.com/guide/zh-cn/commands/agent/)。不用记命令，列表会写明按 `⏎` 会做什么。
- **中文里夹英文，不用切换**：[中文](https://allinoneime.com/guide/zh-cn/features/typing-chinese/)支持全拼、双拼、注音、五笔和速成，还能打英文、法语、韩语和印地语。
- <a id="自己的程序给出建议新"></a>**还有**：按 `⌃V` 打开[剪贴板历史](https://allinoneime.com/guide/zh-cn/features/clipboard-history/)，也可以[自己加命令](https://allinoneime.com/guide/zh-cn/features/plugin-library/)。

`@` 打在行首才有用；也可以设一个组合键，如 ⌥␣，在哪里按都能打开列表。

## 0.8.0 新功能

- 在 Slack 里用 `@agent`，做完后结果放回消息框，由你看过再发送。
- 在 `@` 后面打中文和平时一样；中间要打英文，按 `⏎` 就原样放进去，不用切换。
- 忘了切中文，打成一串字母？选中它们，打 `@`，再按 `⏎` 就变成中文。
- 想擦键盘，先从菜单栏面板[把键盘锁住](https://allinoneime.com/guide/zh-cn/features/clean-keyboard/)。
- 设置更简单，界面换了新样子。

[全部更新](CHANGELOG.zh-CN.md)

## 安装

1. [下载](https://allinoneime.com/download)并打开，双击**安装 AllInOneIME**。
2. 点**开始使用**，再把它加进输入法：打开**系统设置 → 键盘 → 文字输入 → 输入法 → 编辑…**，点 **+**，选**英语**，再选 **AllInOneIME**。
3. 加好以后会自己切过去。它请求**辅助功能**权限时，点允许。

需要 macOS 14 以上，Apple 芯片和 Intel 都行。[更新、卸载和从源码编译](docs/zh-CN/install.md)

## AI 和隐私

登录 AllInOneIME 云，每天免费 200 次。也可以用你自己的：Claude、Gemini、兼容 OpenAI 的服务、Amazon Bedrock、
本机的 Apple Intelligence，或你已经在用的 CLI，比如 Claude Code。[怎么配置](docs/zh-CN/ai-setup.md)

你打的字留在这台 Mac 上。只有你主动发送（比如执行 AI 命令、反馈问题），或打开了写明会发送文字的功能，文字才会发出去，而且只发给写明的 AI 或服务。续写不管你选了哪个 AI，都发给 AllInOneIME Cloud。日志不记录你打的字。
[什么时候发什么](https://allinoneime.com/guide/zh-cn/features/privacy/) · [隐私详情](docs/zh-CN/privacy.md)

## 更多

- [使用指南](https://allinoneime.com/guide/zh-cn/)：每个功能怎么用
- [在哪些 App 里能用](docs/zh-CN/app-support.md)
- [详细参考](docs/zh-CN/README.md)：命令、按键、输入、设置、插件和扩展的全部细节
- [常见问题和排查](https://github.com/MicroZ-LLC/AllInOneIME/wiki/首页)
- [开发](docs/zh-CN/development.md)，以及[每个改动都要遵守的规则](AGENTS.md)
- [报告问题](https://github.com/MicroZ-LLC/AllInOneIME/issues)，或者打 `@reportissue`

## 许可证

Copyright © 2026 MicroZ LLC。源码公开，采用 [Functional Source License 1.1](LICENSE)（FSL-1.1-ALv2）：除了做竞品，
怎么用、改、分享都行。每个版本发布满两年后转为 Apache-2.0。0.6.1 及以前的版本仍可按 GPL-3.0 使用。[第三方组件](THIRD_PARTY_NOTICES.md)

作者：[Weijian Zhang](https://weijianz.com)，MicroZ LLC。
