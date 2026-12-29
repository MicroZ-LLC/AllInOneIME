<div align="center">

[English](README.md) · **简体中文** · [繁體中文](docs/readme/README_zh-TW.md) · [日本語](docs/readme/README_ja.md) · [한국어](docs/readme/README_ko.md) · [Français](docs/readme/README_fr.md) · [Deutsch](docs/readme/README_de.md) · [Español](docs/readme/README_es.md) · [Português (Brasil)](docs/readme/README_pt-BR.md) · [Italiano](docs/readme/README_it.md) · [Русский](docs/readme/README_ru.md) · [Tiếng Việt](docs/readme/README_vi.md) · [ไทย](docs/readme/README_th.md) · [Bahasa Indonesia](docs/readme/README_id.md) · [हिन्दी](docs/readme/README_hi.md) · [العربية](docs/readme/README_ar.md) · [Türkçe](docs/readme/README_tr.md)

<br>

<img src="Resources/AppIcon.png" width="112" alt="AllInOneIME 图标">

# AllInOneIME

## 打 `@`，再打任何字。

**在任何 App 里打 `@`，接着打你手上的内容。列表按内容提示能拿它做什么，最可能的排第一，按 ⏎ 就完成。**

| 你打 | ⏎ 做什么 |
|---|---|
| `@3*7+2` | 上屏 **23** |
| `@saf` | 打开 **Safari** |
| `@明天下午3点开会` · `@call mom tomorrow 3pm` | 加一条**提醒事项** |
| `@红烧肉怎么做` | **问 AI**，答案就在原地 |
| `@` + 任何一句话 | **润色**或**翻译** |

不用记命令，不用切换 App。用你自己的 AI 服务和 key。

[![Release](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#安装)
[![已通过 Apple 公证](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#安装)
[![Apple 芯片和 Intel](https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-universal-555)](#安装)
[![许可证：FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](LICENSE)
[![下载次数](https://img.shields.io/github/downloads/MicroZ-LLC/AllInOneIME/total?color=22c55e)](https://github.com/MicroZ-LLC/AllInOneIME/releases)

**[下载](https://allinoneime.com/download)** · **[官网](https://allinoneime.com/zh/)** · **[文档](https://github.com/MicroZ-LLC/AllInOneIME/wiki/首页)** · **[扩展](docs/extensions.md)**

[怎么用](#怎么用) · [命令](docs/zh-CN/commands.md#命令) · [自己加命令](docs/zh-CN/own-commands.md#自己加命令) · [输入语言](docs/zh-CN/input.md#输入和翻译) · [安装](#安装) · [隐私](#隐私)

<br>

<img src="docs/demo.gif" width="820" alt="动图演示：输入 @3*7+2，列表第一行是 23，按 ⏎ 就写进文本；@saf 列出“打开 Safari”；@call mom tomorrow 3pm 列出“提醒”；@how do I undo a commit 列出“问 AI”">

</div>

> [!NOTE]
> 从 0.6.3 起，AllInOneIME 用 Developer ID 签名并经过 Apple 公证：不用再去 系统设置 → 隐私与安全性 里放行。
> 从旧版本更新后，AllInOneIME 存在钥匙串里的每个 key，macOS 都会问一次登录密码：输入后点「始终允许」。只从
> [GitHub Releases](https://github.com/MicroZ-LLC/AllInOneIME/releases) 或 [allinoneime.com](https://allinoneime.com/zh/) 下载。

一个 macOS 输入法。句子开头打 `@` 就是命令，写完按 ⏎ 执行：`@improve` 让 AI 润色、给几种说法，`@translate` 翻译成你选的语言，`@question` 提问，`@agent` 交给 Claude Code、Gemini CLI、Kiro CLI 等编程 agent，`@open` 找文件、App 或打开网址。不用记命令名：打魔法键（默认是 `@`，在行首；也可以设一个组合键，如 ⌥␣，在哪里按都能打开命令）再打你想要的（`@saf`、`@3*7+2`、`@明天下午3点开会`、一句话），列表就列出能拿它做什么，最可能的在前面（[一个 @](docs/zh-CN/commands.md#一个-想做什么直接说新)）。不打 `@` 时，按键照常交给 App。它还能打中文（拼音，基于 Rime 和雾凇拼音）、法语、韩语（韩文）和印地语（用拉丁字母打出天城文），也能把你自己的脚本变成命令。

![@improve 加拼音，按 ⏎：原文语言的润色和改写](docs/improve.png)

![@improve 加英文：英文润色（含黑话）；加中文：中文润色和改写](docs/english.png)

更详细的说明（每个命令和设置、安装排查、隐私）见 [Wiki](https://github.com/MicroZ-LLC/AllInOneIME/wiki/首页)。作者：[Weijian Zhang](https://weijianz.com)，MicroZ LLC。

## 安装

运行需要 macOS 14 以上。安装包是通用版，Apple 芯片和 Intel 的 Mac 都能用；
目前只在 macOS 27、Apple 芯片上测试过（Intel 版只在 Rosetta 下跑过自测）。

1. 从 [Releases](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest) 或 [allinoneime.com](https://allinoneime.com/download) 下载 `AllInOneIME-<版本>.dmg`（不要从别处下载），双击打开。
2. 双击里面的「安装 AllInOneIME」，点「安装」。输入法装到 `~/Library/Input Methods`，
   「AllInOneIME 设置」装到 `~/Applications`（英文系统里叫 AllInOneIME Settings）。只装给当前用户，不需要管理员密码。
3. 安装程序用 Developer ID 签名并经过 Apple 公证，第一次打开时 macOS 只会问要不要打开这个从互联网下载的 App：点「打开」。
   （0.6.3 以前的版本没有公证，每个版本都要在 系统设置 → 隐私与安全性 里点「仍要打开」放行一次。）

然后自己把 AllInOneIME 加到输入法里一次（系统设置 → 键盘 → 文字输入 › 输入法「编辑…」→ 左下角 + → **英语** → AllInOneIME），按 Ctrl+空格切换到它。第一次启动会请求「辅助功能」权限，这是必需的。怎么加、第一次启动、更新、卸载和从源码编译：[安装详情](docs/zh-CN/install.md)。

## 怎么用

不打 `@` 的时候，它和别的拼音输入法一样：选词直接上屏，⏎ 就是回车，英文模式下字母直接上屏。你打的字不会离开这台 Mac，除非你打开了说明会发送文字的功能，比如续写。

正在打的内容（拼音、`@improve …` 这样的命令、笔记）在所有 App 里都只显示在候选框最上面一行，带着光标；选词、上屏或执行之前，输入框里什么都不显示。打字时在同一个 App 里点鼠标（点任何地方，包括同一个输入框里），或者关掉窗口或标签页，还没选的拼音就丢掉，输入框里什么都不留下。因为别的原因失去焦点时（点了别的 App、通知或对话框抢走了焦点、⌘Tab、网页自己移走了焦点），面板隐藏，正在打的内容（拼音、`@` 列表里打的字、还没执行的命令）为这个输入框留着：回到这个输入框，它和面板原样回来，接着打；改到别的输入框里打字，就丢掉。它只回到原来打字的那个输入框，输入法靠 macOS 的辅助功能认出它：认不出来的时候（没有给 AllInOneIME 辅助功能权限，或者网页没有区分它的输入框），就丢掉，不会出现在别的输入框里。微信从不告诉是哪个输入框，是例外：允许了辅助功能时，草稿会回到它的聊天输入框。基于 Electron 的 App（Obsidian、Slack）要等辅助功能 App 来要，macOS 才知道它的输入框：输入法会去要（App 运行期间一次，需允许辅助功能），按告诉的输入框来认；离开和回来时都还是什么都不告诉的话，草稿也会回来，和微信一样。它不会回到密码框；换到别的输入法、屏幕锁定或 Mac 睡眠时丢掉，留了十分钟以后也丢掉。

所有按键的表：[按键](docs/zh-CN/commands.md#按键)。

## 功能

### 0.8.0 新功能

- **[在 Slack 里用 `@agent`](docs/zh-CN/guide/commands/agent.md)**：Claude Code 在后台做完，把结果放回消息框，由你看过再发送。在别的 App 里，点做完的任务就回到当初交代它的地方，结果显示在光标旁。
- **[按魔法键后打中文](docs/zh-CN/guide/features/typing-chinese.md)**，和平时打字一样；按 ⏎ 字母原样放进去，中文句子里打英文不用切换。`xswl` 这样按 ⏎ 上屏的字母会记住。
- **忘了切到中文、打成了一串字母**：选中它们，按魔法键，再按 ⏎ 就转成中文，在这台 Mac 上完成，不经过 AI。
- **[锁住键盘](docs/zh-CN/guide/features/clean-keyboard.md)**（在菜单栏面板顶上点键盘图标），放心擦；用鼠标按住屏幕上的锁 3 秒就解开。
- **[设置](docs/zh-CN/settings.md)**变成五页，每页更少，小 ⓘ 说明每个功能是做什么的。
- **新样子**：命令面板、菜单栏面板和设置都换了，光标会投出一束柔和的光。

| 功能 | 做什么 |
|---|---|
| [一个 @](docs/zh-CN/commands.md#一个-想做什么直接说新) | 打魔法键再打任何字，列表告诉你按 ⏎ 会做什么，最可能的排在最前面。 |
| [命令](docs/zh-CN/commands.md#命令) | 内置的命令，比如 `@improve`、`@translate`、`@question`、`@open` 和 `@agent`，以及按键。 |
| [对选中的文字用命令](docs/zh-CN/commands.md#对选中的文字用命令新) | 命令对任何 App 里选中的文字起作用，结果替换选中的文字。 |
| [AI 命令](docs/zh-CN/commands.md#ai-命令新) | 一个名字加一段提示词，预设的或你自己的，在一个可以接着聊的对话里运行。 |
| [备忘录和提醒事项](docs/zh-CN/commands.md#备忘录和提醒事项) | 在任何输入框里，`@note` 存一条笔记，`@reminder` 加一个提醒。 |
| [执行键](docs/zh-CN/commands.md#执行键) | 运行命令的键：默认是 ⏎，也可以是单击 ⌥、⌥空格、空格或你录的键。 |
| [逐字上屏](docs/zh-CN/commands.md#逐字上屏) | 命令的结果一个字一个字地打进 App，而不是一下子上屏。 |
| [@reply](docs/zh-CN/reply.md) | 给你要回的那条消息写三条可以直接发的回复。 |
| [@question](docs/zh-CN/question.md) | 提问，答案显示在候选框里；可以接着问，变成一个对话。 |
| [最近的问题](docs/zh-CN/question.md#最近的问题新) | 最近 5 个问题和答案，不联网就能再看。 |
| <a id="自己的程序给出建议新"></a>[自己加命令](docs/zh-CN/own-commands.md) | 在设置里加命令：一条 AI 指令、一个程序、一个网页、一段文字，或程序给出的建议。 |
| [片段](docs/zh-CN/own-commands.md#片段常用的文字新) | 常用的文字，比如签名或会议链接，打它的名字就插入。 |
| [脚本扩展和插件](docs/zh-CN/own-commands.md#脚本扩展) | 任何语言写的脚本（也包括 Raycast Script Commands）和现成的插件都能当命令用。 |
| [输入和翻译](docs/zh-CN/input.md) | 打英文、中文、法文、韩文和印地文，并选 `@translate` 翻译成哪些语言。 |
| [边打边译](docs/zh-CN/input.md#边打边译) | 按住 Shift 1 秒，打的字边打边翻译（原型）。 |
| [续写](docs/zh-CN/input.md#续写beta新) | 句子剩下的部分以灰字显示在光标后面，按 Tab 插入（Beta）。 |
| [建议和代码输入](docs/zh-CN/input.md#建议和代码输入新) | 打字时列出插件给的建议，以及你写代码用的语言给的建议。 |
| [剪贴板历史](docs/zh-CN/input.md#剪贴板历史新) | ⌃V 列出最近复制的文字和图片，插入你选的那条。 |
| [设置](docs/zh-CN/settings.md) | 五个页面、一个说要改什么的输入框，以及配置文件。 |
| [按 App 设置](docs/zh-CN/settings.md#按-app-设置新) | 某个 App 里不用 AI，以及建议在那里插入什么。 |
| [通过 iCloud 同步](docs/zh-CN/settings.md#通过-icloud-同步新) | 设置、黑话库、命令和学到的词在你所有的 Mac 上保持一致。 |
| [本周统计](docs/zh-CN/settings.md#本周统计新) | 这周用了 AllInOneIME 多少，还有一张可以分享的图。 |
| [菜单栏面板](docs/zh-CN/settings.md#菜单栏面板) | 菜单栏图标下面的提醒事项、笔记、本周和后台任务。 |
| [锁键盘](docs/zh-CN/guide/features/clean-keyboard.md) | 擦键盘时按什么键都没反应；用鼠标按住屏幕上的锁 3 秒解锁。 |

### 打中文：注音、五笔 86 和速成

全拼和双拼在[输入和翻译](docs/zh-CN/input.md)里，和其他语言在一起。另外三种打中文的方式：

- **注音**（中文输入时，新）：「中文输入方式」→「注音」按 macOS 自带注音的标准（大千）键位打注音符号：1 ㄅ、q ㄆ、a ㄇ、z ㄈ、2 ㄉ…，空格是一声，6 ˊ、3 ˇ、4 ˋ、7 ˙（su3cl3 → 你好）。设置里搜 zhuyin、bopomofo、注音或大千都能找到。用的是 Rime 自己的注音：rime-bopomofo 的 `bopomofo` 方案，配 rime-terra-pinyin 的词典（以及它需要的 rime-stroke、rime-essay 数据，都是 LGPL-3.0），随 App 一起带着：除了中文语言包不用再下载，第一次选它时词典编译一两秒。打一个音节的过程中，数字和 , . / ; - 是注音键，不是选字：↑↓（横排 ← →，和拼音一样先在注音里移动光标，见「候选排列」）在候选里移动，声调之后按空格或 ⇧1–⇧0 选字（声调后马上按数字也会选，和 rime-bopomofo 一样），⏎ 上屏。候选框最上面一行显示注音符号（ㄋㄧˇ ㄏㄠˇ）。字形照「字形」的设置：从没选过字形时，第一次选注音会把字形设为繁體（台灣）（台湾字形：為、裡），之后可以改（选简体也会转换）。删掉的候选词和拼音一样；注音学到的词是它自己的（不和全拼共用）。注音没有：模糊音、个人词库（拼音词库）和候选里的英文词（拉丁字母是注音键）；单按 Shift 把正在打的转换好上屏（你好，不是 su3cl3，和 macOS 自带注音一样），再进英文模式，照样打英文。AI 命令、`@question`、剪贴板历史、续写和边打边译都和拼音一样；AI 结果出来后的追问或修改（`@question` 的下一个问题、改写指令）可以用任何开始一个音节的键开头，数字和符号也行（1 ㄅ、- ㄦ），3、4、6、7 还是选结果。魔法键后面和拼音一样打注音：照旧按打的键匹配命令名和 App 名，命令旁边的候选行是注音的（能开始一个音节的键，- ㄦ 也是，紧跟在魔法键后面就开始打字）。它有自己的补丁（`bopomofo.custom.yaml`：字形、删掉的候选词和 Shift，不带 rime-ice 的自定义短语），方案列表里列上它；你自己的这两个文件都不会被覆盖（`default.custom.yaml` 是你自己的，就自己在它的 `schema_list` 里加上 `- schema: bopomofo`）。
- **五笔 86**（中文输入时，新）：「中文输入方式」→「五笔 86」按字形打中文，一个字最多四个字母：g 一、gggg 王、trnt 我、wqvb 你好。设置里搜 wubi、五笔或 86 都能找到。用的是 Rime 自己的五笔：rime-wubi 的 `wubi86` 方案和码表（LGPL-3.0），随 App 一起带着：除了中文语言包不用再下载，第一次选它时码表编译一两秒。它的键是字母，和拼音一样；候选和其他输入方式一样在候选框里：默认选中第一行，↑↓ 移动（横排时 ← → 先在码里一个字母一个字母地移动光标，再移动选中的候选，和拼音一样，见「候选排列」；⌘← ⌘→ 移到码的开头和末尾，在那一行上点一下光标就放到那里），空格或数字上屏（光标往回移过时，上屏的是光标前面那几个字母的候选，后面的接着打），Esc 清掉打的字母。一个码只剩一个候选时也等你选：四码不会自动上屏，和其他输入方式一样。打 `z` 再打拼音，用全拼的词典反查，每个字旁边显示它的五笔码。标点和拼音一样（码后面的 `;` 也是标点）。字形照「字形」的设置（繁体会转换，用台湾或香港的引号）；删掉的候选词和拼音一样，五笔学到的词是它自己的（不和全拼共用）。五笔没有：模糊音、个人词库（拼音词库）、辅助码（不显示）和候选里的英文词（字母是五笔码）。单按 Shift 把正在打的转换好上屏（王，不是 gggg），和注音一样，再进英文模式。AI 命令、`@question`、剪贴板历史、续写和边打边译都和拼音一样；魔法键后面照旧按打的字母匹配命令名和 App 名，命令下面的候选行是五笔的。它有自己的补丁（`wubi86.custom.yaml`：字形、删掉的候选词和 Shift，另外用 rime-ice 的标点和词典代替 rime-wubi 方案从别的仓库取的文件），方案列表里列上它；你自己的这两个文件都不会被覆盖（`default.custom.yaml` 是你自己的，就自己在它的 `schema_list` 里加上 `- schema: wubi86`）。
- **速成**（中文输入时，新）：「中文输入方式」→「速成」（也叫简易、简化仓颉）用每个字仓颉码的头尾两码打中文，一个字一到两个字母：a 日、ab 明、of 你、hi 的（我排第二）、x 的、z 我；ofhi 连打成词「你的」。设置里搜 quick、simplified cangjie、cangjie、sucheng、jianyi、速成、簡易、簡易倉頡或简化仓颉都能找到。用的是 Rime 自己的速成：rime-quick 的 `quick5` 方案和码表，以及它所依据的 rime-cangjie 仓颉码表（LGPL-3.0），在中文语言包里（1.1.0 及以后的版本；仓颉码表的文件头写着 GPL，App 本身不带这样的文件）：除了中文语言包不用再下载，第一次选它时码表编译一两秒。语言包是更早的版本时，设置 →「打字」会提示中文语言包需要更新，点「下载」就行，更新好以前照常打拼音。用法和五笔 86 一样：它的键是字母，候选和其他输入方式一样在候选框里：默认选中第一行，↑↓ 移动（横排时 ← → 先在码里一个字母一个字母地移动光标，再移动选中的候选；⌘← ⌘→ 移到码的开头和末尾，在那一行上点一下光标就放到那里），空格或数字上屏，Esc 清掉打的字母，一个码只剩一个候选时也等你选。候选框最上面一行显示你打的字母（`of hi`），不是仓颉字根。打 `` ` `` 再打拼音，用全拼的词典反查。`'` 隔开两个码；标点和拼音一样（码后面的 `;` 也是标点）。速成的码表是繁体字：从没选过字形时，第一次选速成会把字形设为繁體（香港），之后可以改（台湾字形，或简体：都会转换）。删掉的候选词和拼音一样，速成学到的词是它自己的（不和全拼共用）。速成没有：模糊音、个人词库（拼音词库）、辅助码（不显示）和候选里的英文词（字母是速成码）。单按 Shift 把正在打的转换好上屏（你，不是 of），再进英文模式。AI 命令、`@question`、剪贴板历史、续写和边打边译都和拼音一样。它有自己的补丁（`quick5.custom.yaml`：字形、删掉的候选词和 Shift，那一行显示字母，反查用 rime-ice 的词典代替 rime-quick 方案从别的仓库取的词典），方案列表里列上它；你自己的这两个文件都不会被覆盖（`default.custom.yaml` 是你自己的，就自己在它的 `schema_list` 里加上 `- schema: quick5`）。

| 键 | 作用 | 默认 |
|---|---|---|
| `pinyinScheme` | 拼音怎么打：不写或 `"full"` 是全拼，双拼写方案（rime-ice 的方案名）：`"double_pinyin_flypy"`（小鹤）、`"double_pinyin"`（自然码）、`"double_pinyin_mspy"`（微软）、`"double_pinyin_sogou"`（搜狗）、`"double_pinyin_abc"`（智能ABC）、`"double_pinyin_jiajia"`（拼音加加）或 `"double_pinyin_ziguang"`（紫光）；注音写 `"bopomofo"`（rime-bopomofo 的方案），五笔 86 写 `"wubi86"`（rime-wubi 的），速成写 `"quick5"`（rime-quick 的） | 不写（全拼） |

## 在哪些 App 里能用

AllInOneIME 是输入法，macOS 里能打字的地方它都能打：Mac App、任何浏览器里的网页、聊天 App、终端和代码编辑器。它的按键和候选框在每个 App 里都一样。各个 App 能让输入法读到的东西不一样，比如选中的文字或眼前的窗口。在密码框里 macOS 会切到它自己的键盘。逐个 App 的列表：[在哪些 App 里能用](docs/zh-CN/app-support.md)。

## 配置 AI

新装默认用 AllInOneIME 云：登录就行，每天 200 次免费。也可以用你自己的 AI 服务（Amazon Bedrock、Claude API、Gemini 或兼容 OpenAI 的服务）或本机的 Apple Intelligence，还可以让你已经在用的 CLI（Claude Code、Codex、Antigravity 或 Kiro CLI）回答 `@question`。续写是例外：不管你选哪个 AI，它总是用 AllInOneIME 云，默认关闭。请求发出去之前，可以先隐藏邮箱地址、API key 这样的敏感信息。每一种怎么配置：[配置 AI](docs/zh-CN/ai-setup.md)。

### @question 用输入法自己的会话（新）

设置 →「AI」里选用哪个 AI（当前的 AI 显示在一行里，点「更换 ▾」显示所有 AI 的卡片，按连接方式分组，点一下就选）：在「用你的订阅」里选 Claude Code、Codex、Antigravity（Google Antigravity 的 CLI，`agy`）或 Kiro CLI（配置里的 `questionBackend`），`@question` 就在输入法自己的这个 CLI 会话里回答。
（Gemini CLI 不再是其中之一：它不再支持个人 Google 账号，Google 让个人用户改用 Antigravity；选过它的配置在装了 `agy` 时改用 Antigravity，没装时用它的 AI 服务。`@agent` 照样可以交给 Gemini CLI。）
会话是输入法为所有输入框留着的一个长期运行的 Claude Code（`claude -p`，stream JSON）、Codex（`codex app-server`）、Antigravity（`agy acp --agent allinoneime`）或 Kiro CLI（`kiro-cli acp`）进程，
在它自己的文件夹里（`~/Library/Application Support/AllInOneIME/claude-session`、`codex-session`、`antigravity-session` 或 `kiro-session`，有它自己的说明：CLAUDE.md、AGENTS.md、Antigravity 的 agent 或 Kiro 的 steering），
用那个 CLI 自己的账号登录：Claude、ChatGPT、Google 或 Kiro 订阅、公司账号，或者 Amazon Bedrock 上的 Claude Code（用 `~/.claude/settings.json` 里的服务设置），
用登录 shell 的 PATH 和那个 CLI 要读的变量（`CLAUDE_CONFIG_DIR`、`CODEX_HOME`、`GEMINI_API_KEY`、`GOOGLE_CLOUD_PROJECT` 等）。不用 API key。Antigravity 的会话用它的快速模型（Gemini 3.8 Flash，低思考：大约 2 秒出第一个字，用它默认的模型要 5–8 秒）。候选框里的每个 `@question` 对话在会话里都是一个新对话（新的 Claude Code session id、新的 Codex thread 或 ACP session），追问接着这个对话：agent 记得这个对话前面几轮，不记得以前的对话，一个问题也不会带上以前所有的问题。不管是哪个 CLI，会话都只能读网页（搜索；那个 CLI 有打开网页的工具时，也能打开网页），此外只有你勾上的 MCP 服务器提供的读取：不能读、列出或改动这台 Mac 上的文件，不能运行命令，
不能用那个 CLI 的扩展、插件或 App，也不能启动别的 agent，什么都不请求你批准；MCP 服务器只用你在 AI 的「模型和连接」→「MCP 服务器」里勾上的（Claude Code、Codex、Kiro CLI）：设置里列出那个 CLI 自己配置里的服务器（Claude Code 的 `.claude.json`、Codex 的 `config.toml`、Kiro 的 `~/.kiro/settings/mcp.json`，只读不写），默认都不勾；勾上的服务器只把它的**只读**工具交给会话（`readOnlyHint` 为 true 的工具；会发送、写入、修改东西的，或者没说明的，一律不给），勾上时和每次打开这一页时列出，存在配置的 `sessionMCP` 里（只属于这台 Mac，不同步；存的是上次列出的只读工具，服务器的工具变了，下次打开这一页时重新列出）；只有勾上的服务器会启动，而且只在网页工具开着时（Claude Code：`--tools WebSearch,WebFetch`；
Codex：不给它运行命令和读写文件的环境，`CODEX_EXEC_SERVER_URL=none`，并关掉它的 MCP 服务器、App 和 agent；Antigravity：一个只有网页搜索（`search_web`）、没有 MCP 服务器的 agent，
加上 `antigravity-session/.agents` 里的一个 hook，在别的工具运行前就拒绝它，它请求的每个权限也都拒绝；Antigravity 没有打开网页的工具，所以只能搜索；Kiro CLI：一个只有 `web_search` 和 `web_fetch` 的 agent）。
问题里有不是你打的文字（选中的文字、截图里的文字、问题里别的命令输出的网页或内容）时，那些文字可能让 agent 把对话发到别处：
这个对话里会话只能打开你自己打的网址（问题和追问里的），一个都没打就关掉网页工具。对粘贴或听写进来的文字运行的 AI 命令，
它的对话也是这样，那段文字里的网址不算你打的；粘贴或听写过内容的问题、粘贴过内容的追问，里面的网址也不算。Claude Code 只能打开那些网址所在的网站
（`WebFetch(domain:…)`，不能搜索）；Codex、Antigravity 和 Kiro CLI 没法只开指定网址，这时就没有网页工具
（Codex `web_search="disabled"`，Antigravity 和 Kiro CLI 用一个没有工具的 agent），进程会换上这样的设置重新启动。在终端里接着聊（⌘⏎）时，就不再是这个会话，而是你自己设置的那个 CLI：
在那个对话上的一个普通的交互式会话，用你自己的规则（你的 CLAUDE.md、AGENTS.md、GEMINI.md 或 Kiro steering；Antigravity 的 hook 在那里不起作用）、设置和权限提示，
你允许它用的所有工具，以及你的 MCP 服务器、扩展和插件：对话里要它做什么，就和你自己的任何会话一样由那个 CLI 和你决定（问题里有不是你打的文字时也一样）。只发现在问的这个问题，像发给 AI 服务时一样隐藏敏感信息（见「隐私」），
问 AllInOneIME 本身的问题时再带上使用指南的几段。要问 `@question` 时才启动（打了或选了 `@question`，或单个 @ 里高亮的是「问 AI」那一行；只打魔法键不启动，
不用 AI 的 App 里和安全输入时也不启动），那时就准备好一个新对话（Codex 和 ACP agent 在已有的进程里开，Claude Code 用新的 session id 重新启动进程），回答不用等；闲置 15 分钟后结束，之后的追问接着它的对话。
和用别的 AI 一样，对话没有轮数限制，⌘⏎ 最先列出在终端里接着同一个对话聊（`claude --resume`、`codex resume`、`agy --conversation`、`kiro-cli chat --resume-id`；点一下标题上的「↗ 在 Claude 中继续」直接就去）；选项下面的「重新开始」开一个新对话。一个对话从不同时有两个进程：⌘⏎ 先结束会话自己的进程并等它结束（半秒还没结束就强制结束），终端里的 CLI 运行时拿着这个对话的锁（`<会话文件夹>/locks/<id>.lock` 上的 `lockf`，等输入法的锁放开才开始），从此这个对话归终端：下一个 `@question`（交接时打的 @ 也一样）在这里开新对话，不会接着交出去的那个。退出或更新 AllInOneIME 时所有会话的进程都会结束，重新启动后也不会接着以前的对话。
各个 CLI 装没装、登没登录，由设置 →「AI」检查（`claude auth status`、Codex 的账号、Antigravity 在钥匙串里的登录或它的设置——不为此启动它、`kiro-cli whoami`）：页面显示时查正在用的那个，别的只在选择时（点了「更换 ▾」以后）查，在那里选 CLI 时也查；查到的结果会留着，已登录的留到退出 AllInOneIME，别的留一分钟，在这之前再显示这一页也不会再运行 CLI；启动时和问问题时都不查。选中的那个有问题来时直接用；原来没登录、后来查到已登录的，下一个问题会重新启动它的会话进程。
CLI 回答要 1 秒以上，所以要快的（改写、翻译、回复）用你之前设置好的 AI 服务（填了 key、有 AWS profile、登录了 AllInOneIME 云），没有就用这台 Mac 上的 Apple Intelligence（能用时）；
两个都没有时，改写和翻译也交给会话，会慢一些，每个请求都是单独的一个对话，没有网页工具（排在正在回答的问题后面等多久都不会进 `@question` 的对话）。续写不跟着这个选择走：不管选了哪个 AI，它总是用 AllInOneIME 云，要登录；没登录时续写关闭，也没有别的 AI 顶替它。设置里在选中的 CLI 下面写着用的是哪个，「AI」标题右边那行写着 `@question` 用 CLI。
会话回答不了时（没装、没登录、启动不了、没法只读网页、用量到上限、AWS 登录过期、30 秒内没反应、30 秒后还在回答之前的问题，或 CLI 回答之前先压缩对话：Claude Code 的 `compact_boundary` 或 compacting 状态、Codex 的上下文压缩，不等它），马上由这个更快的 AI 回答，候选框里写着原因（没有的话问题失败，写着原因）；
启动不了的 CLI，在重新检查之前设置 →「AI」都这样显示。候选框顶上的标题写着是谁回答的：那个 CLI（Claude、Codex、Antigravity、Kiro）或模型；底部在 CLI 的对话从这个回答开始是新的（第一个问题，或重启后没能接上原来的对话，它不知道前面几轮）时写「新对话」；CLI 报告了用量时写这一轮用的 token 数（`12k tokens`）。回答 3 分钟没有动静，或按 Esc 后 5 秒还没停，会话的进程就结束，下一个问题重新启动它。
以前的配置（没有 `questionBackend`）还是用它原来的 AI 服务。

自己打开这个会话、看它的记录（在终端里，每个 agent 一行）：

- Claude Code：`cd ~/Library/Application\ Support/AllInOneIME/claude-session && claude --resume AllInOneIME`（每个对话都叫 AllInOneIME；Claude Code 只在会话自己的文件夹里按名字找，同名的不止一个时会列出来让你选）。
- Codex：`codex resume AllInOneIME`（它的 thread 名叫 AllInOneIME）；在 `codex-session` 里运行 `codex resume` 也列得出来。
- Antigravity：`cd ~/Library/Application\ Support/AllInOneIME/antigravity-session && agy --continue`（Antigravity 不能从外面给对话起名，它自己给每个对话起标题；这个文件夹里的就是输入法的，在那里 `/resume` 能列出来）。
- Kiro CLI：`cd ~/Library/Application\ Support/AllInOneIME/kiro-session && kiro-cli chat --resume`（Kiro CLI 也不能起名：这个文件夹里最近的那个就是）。

## 隐私

打字在本地完成。只有你特意发送时（对命令按执行键），或者你打开了说明会发送文字的功能（比如续写），文字才会发出去，而且只发给为它指定的 AI 服务或网站。日志不记录输入内容。下面列了三项；其余每一项发到哪里、用哪个开关关掉：[隐私详情](docs/zh-CN/privacy.md)。

- 在设置 →「AI」里选了 Claude Code、Codex、Antigravity 或 Kiro CLI 时，`@question` 和 AI 命令对话的后几轮（带着命令的提示词）发给本机的那个 CLI，用它自己的账号和服务，而不是 AI 服务：发的是现在问的问题，像发给 AI 服务时一样隐藏敏感信息，问 AllInOneIME 本身的问题时还有使用指南的几段。每个对话在会话里都是新的，记录留在那个 CLI 那里（它自己的会话历史，CLI 能给会话起名的就叫 AllInOneIME）；一个对话的内容不会带到下一个。不管是哪个 CLI，会话都只能读网页（搜索；那个 CLI 有打开网页的工具时，也能打开网页）：不能读、列出或改动这台 Mac 上的文件，不能运行命令，也不能用那个 CLI 的扩展、插件或别的 agent；MCP 服务器只用你在设置 →「AI」→「模型和连接」里勾上的，而且只用它们的只读工具（搜索、读取）：这种工具发给它服务器的内容（一次搜索、要读的页面）去往那个服务器去的地方，和在 CLI 里直接用时一样；问题里有不是你打的文字时一个都不给。这时会话照样能打开网页：网页或工具结果里如果带着指令，可能让它把工具读到的内容放进它打开的网址里，同时给了这两样的任何 agent 都是这样。为了显示勾上的服务器有几个只读工具，设置 →「AI」→「模型和连接」自己会向它要工具列表（只发 `initialize` 和 `tools/list`），在你勾上时和每次打开这一页时：本机程序形式的服务器为此启动一下再关掉，远程的服务器会收到这两个请求，带着 CLI 配置里给它的请求头（比如登录令牌），且拒绝跨协议、跨主机或跨端口的重定向；你打的任何内容都不会带上。问题里有不是你打的文字（选中的文字、截图里的文字、问题里别的命令输出的网页或内容）时，那些文字可能让 agent 把对话发到别人的地址：这时会话只能打开你自己打的网址，一个都没打就关掉网页工具（对粘贴或听写进来的文字运行的 AI 命令，它的对话也是这样，那段文字里的网址不算你打的；粘贴或听写过内容的问题、粘贴过内容的追问，里面的网址也不算）。Claude Code 只能打开那些网址所在的网站；Codex、Antigravity 和 Kiro CLI 没法只开指定网址，这时就没有网页工具（Antigravity 的钩子在该模式下也会拒绝包括网页搜索在内的所有工具）。在终端里接着聊（⌘⏎）时，就是你自己设置的那个 CLI：一个普通的交互式会话，用你自己的规则、设置、权限提示、工具和 MCP 服务器，不再是只读网页的会话。各个 CLI 登没登录，只由设置 →「AI」在选了 CLI 或打开选项时检查。没有设置更快的 AI 时（见上），改写和翻译也发给它，并各自使用独立的脱敏表，避免无关 `@question` 会话里隐藏的敏感信息被还原到其他应用。
- 语言包的更新（中文 0.7.7 起，韩语和印地语 0.7.9 起）：装了其中任何一个时，输入法启动约 30 秒后，以及每次检查更新时，AllInOneIME 会请求
  https://languages.allinoneime.com/packs.json 和它的签名 `packs.json.sig`（签过名的语言包列表）；列表里有给这个版本用的
  新版、而你又装了那个语言包时，就自动从列表给的地址下载，在我们自己的网站（https://allinoneime.com/download/）或 GitHub release 上，连不上那个 release 或者太慢时自动改从我们自己的网站下载（中文约 35 MB，另外两个几 KB），不用你点，核对签名和 SHA-256 后在后台装上。这些请求
  只带系统默认的 User-Agent（App 的名字和构建号、macOS 网络库和 Darwin 的版本），此外不带你的任何东西：不带安装 ID，不带你打的字，
  也不带你的设置。关掉「自动检查更新」（设置 →「通用」→「软件更新」）就不再请求；你移除了的语言包也不会再下载。中文语言包（1.1.0 起）带着
  雾凇拼音的 Lua 脚本，它们在输入法里以你的用户权限运行（能读写你的文件）：掌握语言包签名密钥的人可以借此把代码送到这台 Mac
  上，不用你点。

### 本周统计：记下什么

- 本周统计（设置 →「通用」→「本周」、`@stats`、菜单栏面板里的卡片）只记次数和命令名，不记你打的字。按天记：每次执行的指令（名字、是我的命令、内置还是插件、有没有用到 AI）、在哪些 App 里用的（bundle ID 加盐后的散列；只显示有几个 App），从剪贴板历史粘贴的次数，以及用输入法打了多少字（只是一个数字，从不记打的是哪些字），保留最近 8 个自然周，存在 `~/Library/Application Support/AllInOneIME/usage.json`（只有你的用户能读），不在 config.json 里。你删掉或改名的自己的命令，名字就从里面去掉（次数留着，不带名字；那时还在等回答的不再算）。盐是随机的，不在这个文件里：存在输入法自己的钥匙串项里，只在这台 Mac 上，不同步（丢了就新生成一个，这周的 App 数从那时重新算；钥匙串存不下或读不出盐时，直到输入法重新启动都不再算 App，之前算过的照样留着）。读不了的 usage.json 会改名留在旁边（`usage.json.unreadable-<日期>`），不会被覆盖。安全输入时、以及 AllInOneIME 认得出的密码框里什么都不算。从不记你打的字、命令后面的内容或粘贴了什么，也不记比「哪一天」更细的时间。只留在这台 Mac 上：不同步（也不通过 iCloud），不上传。图片只去你复制或保存到的地方。设置 →「隐私」→「学到的内容…」里列着它，在那里「忘掉」或「全部忘掉」会删掉统计（连同留在旁边的）和盐，还在等回答的指令回答来了也不再算。

## 开发

怎么编译、测试和修改 AllInOneIME：[开发详情](docs/zh-CN/development.md)，以及每个改动都要遵守的规则 [AGENTS.md](AGENTS.md)。

发布新版本。发布流水线 [AllInOneIME-release](https://github.com/MicroZ-LLC/AllInOneIME-release) 从这里的一个提交构建、签名、公证并
发布；所有者要做的事、某个任务失败时怎么办，都写在它的 README 里。应用内更新读 https://allinoneime.com/update-v2.json，用发布
专用的密钥签名。核心从头到尾都按 `revision:` 固定：流水线不接受 `exact:`。

1. 核心的版本号，在[核心的仓库](https://github.com/MicroZ-LLC/AllInOneIME-Core)里：开一个 pull request，在它的 `release-<版本>`
   上改 `Sources/AllInOneIMECore/AppVersion.swift`，Quality gate 通过后合并（用 merge commit）。这个提交（分支的最新提交）就是这次
   发布用的核心。先不要打标签：标签打了就不再移动，所以要等发布出去以后再打（第 8 步）。
2. App 需要新的中文语言包时，**先**发布语言包，再发布 App：在
   [MicroZ-LLC/AllInOneIME-languages](https://github.com/MicroZ-LLC/AllInOneIME-languages) 里发布（做法见它的 README：编译、测试、
   发布和给 `packs.json` 签名都在那里）。然后在这里改固定的版本：Makefile 里的 `PACK_VERSION` 和 `PACK_SHA256`，对应已经发布的
   `zh-pinyin-<版本>.tar.xz`。`make deps` 会下载它，测试用它打字；它用的雾凇拼音版本不一样时，`make deps` 会停下，并说明怎么更新
   `Scripts/rime-ice-files.sha256`。流水线会检查固定的语言包的 release 在不在。App 发布以后，遇到旧的语言包会自己更新
   （`LanguagePackAutoUpdate`）；要是先发布 App，在语言包发布以前就没有新语言包带来的功能。
3. 发布提交，在这个仓库里，从 `release-<版本>` 开一个分支 `<版本>/release`：
   - 把核心固定到第 1 步的那个提交，和平时一样按 revision 固定：`Package.swift` 里的 `coreRevision` 改成它，再
     `swift package resolve`。
   - 改三个 Info.plist：版本号（`AppVersionTests` 会检查它们和核心的 `AppVersion.swift` 一致），和同一个 build 号，要比上一次
     发布的大。
   - 写更新日志：`mkdir -p build && python3 Scripts/changelog.py release <版本> <YYYY-MM-DD> --summary-en "…" --summary-zh "…" >
     build/release-notes.md` 把两份更新日志里未发布的那一节标上日期，把 `changes/` 里的片段加进去（每个改动写一个，见 AGENTS.md
     第 15 条），再用 `git rm` 删掉这些片段。两句摘要（各一两句，10 到 300 个字符，纯文字，不带链接）是每一节的第一行
     （`**New:** …`、`**新功能：** …`）：流水线从这里取更新窗口里的文字，发布说明用的就是这两节。
     `python3 Scripts/changelog.py preview` 可以事先看，什么都不改。
   - `make lint`，然后全部提交（`Package.swift`、`Package.resolved`、Info.plist、更新日志、删掉的片段），开一个合并到
     `release-<版本>` 的 pull request，等它的「Quality gate」和「review」都通过后合并。分支的最新提交就是发布提交。
   - 等两次推送的 Quality 运行都通过：这里 `release-<版本>` 在这个提交上的，和核心仓库在固定的那个提交上的。发布出去以前，
     两个分支都不要再合并别的：流水线只接受它们的最新提交。
   - 在没锁屏的 Mac 上跑 `make test-screen`：需要真的在屏幕上画窗口的测试，Mac mini 锁屏时 CI 会跳过它们（Quality 的运行会
     给出警告并写进摘要，每周的健康报告也会统计）。除非发布提交自己的 Quality 运行没有跳过它们，这一步不能省。
4. 用这个提交启动流水线：`gh workflow run release.yml -R MicroZ-LLC/AllInOneIME-release -f version=<版本> -f commit=<发布提交>`。
   它的第一个任务会检查上面这些，还有没有打开着的 `release-blocker` issue；在那个仓库的 checkout 里运行
   `python3 tools/release.py status <版本>`，可以事先列出它会拒绝什么。它用 `make release-parts` 构建，但不保存调试符号；
   没有符号，这一版的崩溃报告里就没有函数名。发布提交的 Quality 运行会在同样的文件夹里再构建一次，符号保存 90 天（`release-parts` 的附件
   `symbols-…`），日志里有各个 App 的 UUID。第二次点击前，先核对候选版的 UUID（`dwarfdump --uuid`）和它一样，再把符号另存到能长期保留的地方。它签名的东西都固定在它的
   `pins.json` 里：描述文件、entitlements、App 里的二进制文件或磁盘映像上的文件有变化时，要先在那边开 pull request。
5. 第一次点击，大约 50 分钟以后，由所有者来：在 GitHub Mobile 上批准 `1-sign-rc`。流水线给两个 App、安装程序和磁盘映像签名、公证，
   再检查一遍。
6. 装上这个候选版本：在流水线的 checkout 里运行 `python3 tools/onscreen.py install <版本> --run <运行的 ID>`，做真机检查，把它
   打印的运行编号告诉所有者。第二次点击也由所有者来，试用以后，只批准这个编号的 `2-ship-to-all-users`。流水线随后发布 GitHub 的
   `v<版本>` release，这会在这里的发布提交上打上 `v<版本>` 标签，带着发布说明、磁盘映像的 SHA-256 和签过名的更新清单。
7. 官网，要等那个任务成功以后（失败了就别动官网，怎么办看流水线的 README）：由启动发布的人在 MicroZ-LLC/AllInOneIME-site 开一个
   pull request，把 release 里的 `update-v2.json` 和 `update-v2.json.sig` 原样（一个字节都不差）放进 `public/`。合并后自动部署
   （它的 `Deploy` 工作流）。确认线上的两个文件都对；App 每天看一次，`AllInOneIME --check-update` 能看到它们看到的。0.7.0 及以前读的
   `update.json`（和它的 `.sig`）不动：它一直指向 0.7.1。
8. 给核心打标签：`git push <核心的 remote> <固定的那个提交>:refs/tags/v<版本>`。Windows 版（MicroZ-LLC/AllInOneIME-Windows）
   基于这个标签；核心仓库的「Release tags」规则不允许移动或删除它：打完标签之后才发现的核心问题，只能发新版本。
9. 然后才是发布的 pull request，从 `release-<版本>` 合并到 `mainline`：它的 gate 里的 `make core-pin` 要求固定的提交就是核心的
   `v<版本>` 标签（像发布时那样写 `revision:`，或者写 `exact:`，都行）。「Quality gate」和「review」都通过后，用 merge commit
   合并，这样打了标签的发布提交就在 `mainline` 上；合并提交不打标签。
10. 在[核心的仓库](https://github.com/MicroZ-LLC/AllInOneIME-Core)里，开一个从 `release-<版本>` 合并到它的 `mainline` 的
    pull request，合并（用 merge commit）。然后两个仓库一起从 `mainline` 开下一个 `release-<下一版>`；在这个仓库里，下一个周期的
    第一个 pull request（合并到新的 `release-<下一版>`）把核心固定到它的 `release-<下一版>` 的 head（`coreRevision`，再
    `swift package resolve`）。

**流水线用不了时手动发布**（GitHub Actions 停了好几天，又等不了），要在钥匙串里有 Developer ID 证书和发布密钥的 Mac 上做。第 1 到
3 步一样；然后在发布提交上（`git checkout <它>`）：

- `make dmg NOTARY_PROFILE=<profile>`：生成 `build/AllInOneIME-<版本>.dmg` 和 `.sha256`，以及 `build/AllInOneIME-<版本>-update.zip`（两个 App，和安装程序里的一样），
  还有 `build/AllInOneIME-<版本>-symbols.zip`：不发布，但要自己存好，只有它能还原这一版崩溃报告里的函数名（`docs/zh-CN/development.md`）。
  App 和磁盘映像用钥匙串里的 Developer ID Application 证书签名，磁盘映像再用这个 `xcrun notarytool` 钥匙串配置公证并装订（staple）。
  输入法带着 Developer ID 描述文件（`Resources/Signing/AllInOneIME-DeveloperID.provisionprofile`，`DIST_PROFILE`），钥匙串权限来自它；
  描述文件没列出签名用的证书、不是所有设备都能用、或剩下不到 30 天时，构建会停下（`Scripts/profile-entitlements.sh`），签名里没有钥匙串权限也会停下，
  签好后还会运行一次输入法（描述文件不对的话 macOS 会直接杀掉它）。`DIST_PROFILE` 为空也会停下：没有这些权限的版本，会看不到所有已经移进 iCloud 钥匙串的密钥。
  App 里有任何 GPL 的文件也会停下（`Scripts/check-bundle-licenses.sh`）。描述文件只列了团队的三张 Developer ID Application 证书（都是 G1）：
  换用别的证书（G2 的）签名前，先在开发者网站上手动做一个列出它的新描述文件（这个 App ID 的签名不要再交给 Xcode 自动管理），提交进来。
- `make update-manifest UPDATE_SUMMARY_EN="…" UPDATE_SUMMARY_ZH="…"`，用更新日志里的那两句摘要（分批发布再加 `UPDATE_SHARE=25`，即自己安装它的
  Mac 的百分比：以后换更大的数再运行一次就是扩大，不写就是所有人）：写出官网仓库 MicroZ-LLC/AllInOneIME-site 里的 `public/update-v2.json`
  （那个仓库检出在本仓库旁边的 `../AllInOneIME-site`，或 `SITE_DIR` 指定的位置）（版本、build 号和最低 macOS 从 App 里读，下载地址、大小、SHA-256、
  更新说明的地址和摘要），再用登录钥匙串里的密钥（`allinoneime-releases-signing`，macOS 可能会问是否允许）签名成 `update-v2.json.sig`。
  两个文件都提交到官网仓库，先不要推送。
- 想先发 beta，就在同一条命令里加 `UPDATE_BETA=1`：写出的是 `update-beta.json` 和它的 `.sig`，只有打开了「接收 beta 更新」的 Mac 会读；
  GitHub 的 release 不要设成 “Latest”，下载链接指向的是它。用着没问题了，`make update-promote` 把这两个文件原样盖到 `update-v2.json` 和它的
  `.sig` 上：同一个包推给所有人，再把它的 GitHub release 设成 “Latest”。beta 有问题就发下一个，版本号要更高。
- GitHub 的 `v<版本>` release，先在发布提交上建成草稿：放进磁盘映像、它的 `.sha256` 和更新压缩包，发布说明用 `build/release-notes.md`，最后加上
  磁盘映像的 SHA-256 那一行。发布它就会打上标签，要由所有者来做（这个仓库里只有管理员和流水线的 App 能打标签）；发布以后里面的东西就不能再改，
  所以文件要先放齐。如果改在 MicroZ-LLC/AllInOneIME-releases 发布，`make update-manifest` 要加上
  `RELEASE_REPOSITORY=MicroZ-LLC/AllInOneIME-releases`。
- 文件能下载以后，把官网的提交推到它的 `main`，推送会自动部署。然后是第 8 到 10 步。

## 许可证

Copyright © 2026 MicroZ LLC。源码公开，采用 [Functional Source License 1.1](LICENSE)（FSL-1.1-ALv2）：
除了做竞品，怎么用、读、改、分享都行。每个版本发布满两年后转为 Apache-2.0。0.6.1 及以前的版本以 GPL-3.0 发布，仍可按 GPL-3.0 使用。

用到的第三方组件（librime 及插件为 BSD-3-Clause；中文语言包里，雾凇拼音的数据和 Lua 脚本为 GPL-3.0，速成的数据为 LGPL-3.0，App 里一样都没有；注音的数据 rime-bopomofo、rime-terra-pinyin、rime-stroke 和 rime-essay，以及五笔的 rime-wubi，为 LGPL-3.0）见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
