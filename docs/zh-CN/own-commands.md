[← 返回 README](../../README.zh-CN.md)

# 自己加命令

在设置 →「命令库」的「我的命令」里点「添加命令…」：起个名字，选它做什么（AI 指令、运行程序、在终端运行、打开网页、插入文字、边打边由程序给出建议），也可以从例子开始（「从例子开始」→ `@py`：用本机的 `python3` 运行一行 Python，和以前内置的 `@py` 一样）。
命令排在内置命令后面，名字只能用英文字母，不能和内置命令重名；保存后下一句就能用。
它们存在配置文件（`~/.config/allinoneime/config.json`）的 `customCommands` 里，也可以直接改：

```json
"customCommands": [
  { "name": "python", "type": "run", "argv": ["python3", "-c", "{input}"], "summary": "运行 Python" },
  { "name": "bc", "type": "run", "argv": ["bc", "-l"], "stdin": "{input}\n" },
  { "name": "sh", "type": "terminal", "argv": ["zsh", "-c", "{input}"] },
  { "name": "reply", "type": "prompt", "prompt": "Write a short, polite reply to the user's message." },
  { "name": "google", "type": "link", "url": "https://www.google.com/search?q={input}" },
  { "name": "sig", "type": "snippet", "summary": "邮件签名", "text": "Best,\nWei\n{cursor}" },
  { "name": "issues", "type": "suggestions", "summary": "我们的 issue", "prefix": "#", "argv": ["~/bin/gh-issues"] }
]
```

| `type` | 做什么 |
|---|---|
| `prompt` | 发给 AI，`prompt` 是给它的指令；回答出现在候选里，可以上屏或 ⌘C 复制 |
| `run` | 在后台运行 `argv`，打印的内容出现在候选里（多行照原样上屏，在终端里合成一行）；出错时显示错误的最后一行 |
| `terminal` | 在新的终端窗口里运行 `argv`，不上屏 |
| `link` | 把内容填进网址 `url`，在默认浏览器里打开，不上屏 |
| `snippet` | 直接插入 `text`，里面的占位符先填好（见下）；不用 AI，不运行程序 |
| `suggestions` | [建议](input.md#建议和代码输入新)的来源：在任何输入框里打它的 `prefix`，`argv` 打印的条目就列成几行，按 Tab 插入（[见下](#自己的程序给出建议新)）。它不是 @ 命令：不在命令列表里，打 `@issues` 只是普通文字；用的时候打它的前缀 |

- `{input}` 换成命令后面写的内容，而且永远只占它所在的那一个参数，不经过 shell。要用 shell 就像上面的 `sh` 那样明确写 `zsh -c`。
- `stdin`：给程序标准输入的内容，`{input}` 同样会被替换。
- `link` 的 `url` 必须是 `https://`，`{input}` 只能出现一次，而且要在 `?` 或 `#` 后面；内容会编码（空格是 `%20`，换行是 `%0A`），最多 4000 字。
- `run` 和 `terminal` 默认用英文字母输入（像 `@open`，用完回到中文），全角标点会转成半角：`print（“牛逼”）` → `print("牛逼")`。不想这样就设 `"ascii": false`。
- 程序在主目录里运行，用你的登录 shell 的 PATH（Homebrew、pyenv、nvm 装的都找得到）；`run` 默认 10 秒超时（`timeoutSeconds`），输出太多也会被停止，Esc 随时停止。
- `summary` 是命令列表里的说明，可以不写。
- **图标和颜色**（新）：编辑器里的「图标」可以选 SF Symbols 里的符号（按名字搜，`terminal`、`globe`、`bolt` 这些常用的排在前面）、
  一个表情符号（「表情符号…」）或「默认」（这类命令本来的图标）；「颜色」选一种系统颜色或「默认」。存成 `icon`（`"bolt"`、`"🧮"`）
  和 `color`（`"purple"`；手写 `"#34C759"` 也行），命令列表里马上就变。
- **试运行**（新）：在编辑器最下面写一段样例（命令后面会写的内容，或者选中的文字），点「试运行」。命令像按执行键时那样运行一次，时限
  也一样，结果显示在那里：程序打印的内容（`terminal` 命令在这里是在后台运行，不开终端）、`link` 要打开的网址、`snippet` 要插入的文字、
  AI 的回答，或者出错的原因。什么都不上屏，也不打开。AI 指令会先问「这会把样例发给…」（运行 / 取消）。`suggestions` 用「立即刷新」。
- 找不到 `argv` 里的程序时（比如没装 `python3`），这个命令不显示，`@python …` 照常当文字上屏；装好后切换一下输入框就会出现。

`run` 和 `terminal` 会在你的 Mac 上执行代码：只放你自己写的、信得过的命令；它们同样只在按执行键时运行，安全输入时不运行。

## 自己的程序给出建议（新）

`suggestions` 命令（编辑器里的「建议」）把你自己的程序变成建议的来源，和插件的补全一样，只是不用写插件：在任何输入框里打它的前缀
（`#`、`PROJ-`），对得上的行就列在光标下面，按 Tab 插入。它只靠前缀来用：不在 @ 命令列表里，打 `@issues` 只是普通文字，和打一个
没有命令叫这个名字时一样；在设置 →「命令库」→「我的命令」里管理它。程序像 `run` 命令那样运行（在主目录里，用登录 shell 的
PATH，除非 `argv` 自己启动 shell，否则不经过 shell）。不带参数运行时，它打印全部条目，一行一条：`匹配⇥标题⇥网址`（中间是 Tab，标题和网址可以不写），
或者插件那样的 JSON（`{"items": [...]}`，见 [docs/plugins.md](../plugins.md#completions-suggestions)）。不像样的一行（比如匹配里有空格）
单独跳过。下面这个用 GitHub 的 `gh`（它自己保存登录）列出一个仓库的 issue：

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
{ "name": "issues", "type": "suggestions", "summary": "我们的 issue", "prefix": "#",
  "argv": ["~/bin/gh-issues"], "refresh": "15m", "query": true, "queryMinChars": 2,
  "insert": { "default": ["{arg} {title}", "{arg}"], "chat": ["{arg} {title} {url}", "{arg} {title}", "{arg}"] } }
```

- `prefix`（必填：没有前缀不能当来源，也不能以魔法键开头）、`minChars`、`compare`、`refresh`、`query`、`queryMinChars` 和 `insert`
  的意思和插件 `completions` 里的一样，限制和默认值也一样（[docs/plugins.md](../plugins.md#completions-suggestions)）；超出范围的话这个命令
  就不当来源，设置里会说明原因。你在用时列表每隔 `refresh`（默认 `1h`）重新运行一次；`timeoutSeconds`（默认 10）最多 20 秒，查询最多 3 秒。
- 打开 `query`（边打边查，前缀后面打满 `queryMinChars` 个字起）时，还会把你在前缀后面打的字作为一个参数再运行它：放在 `argv` 里
  `{input}` 的位置，没写就放在最后（`#12` 给的是 `12`）。输入框里别的什么都不给它，也从不经过 shell、不放进环境变量；拿列表时，只有
  `{input}` 的那个参数会去掉。
- 一行的匹配是这一行显示的字，也是插入的内容（`{match}`、`{arg}`），标题是行的注释和 `{title}`，网址是 `{url}`。编辑器里的「插入」：
  **只插入匹配的部分**（`{arg}`，默认）、**连同标题**（`{arg} {title}`）、**连同标题和链接**（聊天 App 里 `{arg} {title} {url}`）；
  **高级** 里是 `insert` 写法的模板。
- 行、按键、选过的排前面、列表的缓存（`~/Library/Caches/AllInOneIME/suggestions/`，只有你能读，删掉命令就删掉）、退避和暂停都和插件
  的一样。它是你自己的：不用打开开关，存在就生效；设置 →「更多设置」→「建议」和输入法菜单里的 **建议** 开关照样管它。
  编辑器里显示它的状态（上次更新、条数、上次的错误）和「立即刷新」，设置 →「命令库」→「我的命令」里它那一行也有。
- 它的名字照旧是自定义命令的名字：只能用英文字母，不能和别的自定义命令、内置命令或插件重名（同名的脚本扩展照旧不加载）。
- 自定义命令照常通过 iCloud 同步；另一台 Mac 上没有这个程序时，那台 Mac 上这个来源就显示出错。从另一台 Mac 同步来的，要在这台
  Mac 上允许一次才会运行：设置 →「命令库」→「我的命令」里显示它来自另一台 Mac、会运行的程序，以及「**允许**」「**移除**」（来了这样的命令时会
  提示一次）。允许只记在这台 Mac 上，从不同步；在另一台 Mac 上改了它的程序会再问一次；在这台 Mac 上新建或编辑的从来不问。

## 片段：常用的文字（新）

`snippet` 命令（编辑器里的「插入文字」）插入存好的文字，比如签名、地址、会议链接：`@sig` ⏎ 直接上屏（Tab、空格只补全名字）。
`text` 里可以写占位符：

| 占位符 | 换成 |
|---|---|
| `{input}` | 名字后面写的全部内容：`#{input}` 配 `@tag foo bar` 插入 `#foo bar` |
| `{名字?}` | 要填的空，按你写的内容用逗号（`,` 或 `，`）分开依次填：`Dear {name?}, see you {day?}.` 配 `@meet 张三，周五`。少写了会提示缺哪个，不上屏。用全角 `？` 也行（`{名字？}`） |
| `{clipboard}` | 剪贴板里的文字（macOS 可能先问一下） |
| `{selection}` | 打 `@` 时选中的文字（会被替换掉，和别的命令作用在选中文字上一样） |
| `{date}`、`{time}` | 今天 `2026-10-17`，时间 `14:05`；`{date:M月d日 EEEE}` 用[日期格式](https://unicode.org/reports/tr35/tr35-dates.html#Date_Field_Symbol_Table)，按界面语言显示；用全角 `：` 也行（`{date：M月d日}`） |
| `{cursor}` | 插入后光标停在这里（最多一个；终端里不移动） |

- `{{` 写出 `{`，和它配对的 `}}` 写出 `}`（`{{input}}` 插入 `{input}`）；别的 `}}` 和 `{…}` 原样保留，片段里放 JSON 或代码没问题：
  `{"a":{"b":1}}` 照原样插入。
- 没有 `{input}` 也没有空时，名字后面写的内容接在片段后面，中间一个空格。
- 在别的命令的文字里写 `@sig` 也会展开：`@question 总结一下 @zoom` 发出去的是链接本身。只有不含 `{clipboard}`、`{selection}`
  和空的片段能这样用；带 `{input}` 的取一个词或引号里的内容：`@meet「周五 3点」`。
- 只是纯文字（换行保留），最多 20000 字。多行或带 Tab 的片段放进终端时，允许了辅助功能、「从其他App粘贴」也设成「允许」就整段粘贴（之后放回你的剪贴板），否则变成一行、Tab 变成空格（在终端里打出换行会运行这一行，打出 Tab 会触发补全），和剪贴板历史、AI 的回答一样。片段只在这台 Mac 上处理，安全输入时、设成「不用 AI」的 App 里也能用。扩展包也能带片段
  （`extension.json` 里的 `snippets`，见 [docs/extensions.md](../extensions.md)）。

**macOS 的文本替换**也能用（新）。打中文时（全拼、双拼、注音的按键、五笔和速成的码，以及拼音候选里的英文词），打的字母和「系统设置 > 键盘 >
文本替换」里的某个缩写一样（不分大小写）时，它的全文就是一个候选：你打的字母有自己的候选时排第二（仍然默认选中第一个），没有时排第一。
和别的候选一样选：按它的数字（注音里是 ⇧ 加数字；超过最后一个候选的数字键按原数字处理，不会误选前一项）、点它、↑↓ 移到它再按 ⏎ 或 Tab、↓ 移到它再打标点（先上屏全文，再上屏标点），或者它是选中的那个时按空格（注音里空格是声调，不选它）。全文里的换行保留，不会从它学到任何东西。
全拼和双拼里，选中的候选是中文时，`[` 和 `]` 上屏它的第一个或最后一个字（以词定字，文本替换的全文也一样，和 rime-ice 对自己的候选一样）；
不是中文时（英文词、拉丁字母的文字），先上屏候选，再上屏括号。
从不自动替换：缩写后面打空格或标点，和平时一样。只有全是字母的缩写才会出现（带数字、空格或符号的不会），也只在输入法拿到你打的字母的地方
（App 自己接管按键的地方不行，比如安全输入时）。终端里也能用。打字开始时读一次列表，所以在系统设置里改了，下一个词就生效，不用重启。
在设置 →「更多设置」→「输入与按键」→「中文」→「文本替换」里可以关掉（`textReplacements`），比如你的某个缩写正好是常打的音节（`wo`），
它的全文会把原来的第二个候选挤到后面。两者都保留：片段是 AllInOneIME 自己的，可以带占位符，在 `@` 后面打；文本替换是 Mac 的，
纯文字，随 macOS 通过 iCloud 同步。

## 脚本扩展

用程序加自己的命令：任何语言的脚本（bash、Python、Node、Swift……），注释里写几行元数据。放进
`~/.config/allinoneime/extensions`，或者在 设置 →「命令库」→「脚本扩展」里添加的文件夹。Raycast 的脚本命令不用改就能用，
已经放着它们的文件夹会用聚焦（Spotlight）自动找到。自动找到的文件夹里只加载 Raycast 脚本，而且只加载有执行权限、不是从网上下载的，
也不显示状态行；一个这样的脚本都没有的文件夹不会被找到（设置里也不会提到它），要用就添加它（[docs/extensions.md](../extensions.md)）。

```bash
#!/bin/bash
# @allinoneime.schemaVersion 1
# @allinoneime.title Flights
# @allinoneime.argument1 {"type": "text", "placeholder": "from city"}
# @allinoneime.argument2 {"type": "text", "placeholder": "to city"}

echo "Flights from $1 to $2"
```

`flights.sh` 就是 `@flights`。参数写在命令后面，用逗号（`,` 或 `，`）隔开：`@flights beijing, new york` 运行时 `$1` 是
`beijing`，`$2` 是 `new york`（多出来的逗号留在最后一个里）；必填的没写会提示缺什么，不运行。输出按 `output` 处理：

| `output` | 结果 |
|---|---|
| `insert`（默认） | 全部输出和每一行都可以上屏 |
| `show` | 边运行边显示在面板里（进度），不上屏；离开输入框就转到后台继续（最多同时四个） |
| `list` | 输出 Alfred Script Filter 格式的列表，边打字边重新运行；选中一项可以上屏、打开（网址、文件或文件夹；不会打开会运行的东西）、复制或运行下一步 |
| `silent` | 最后一行显示在光标旁边，不上屏 |

命令还可以不要输入（`input none`：在列表里按 ⏎ 就运行）、在后台运行完成后通知你（`background`，期间菜单栏面板里能看到）、
在命令列表里名字旁边显示状态（`status`；最后的值存在 App 的缓存里、只有你能读，重新启动后也马上显示，直到刷新）、运行前先确认（`confirm`）。脚本在自己的文件夹里运行，用你的登录 shell 的 PATH，
还有 `ALLINONEIME_*` 环境变量：界面和输入的语言、正在打字的 App、命令后面的文字。**扩展包**是带 `extension.json` 的文件夹，
列出它的命令：它们共用代码和偏好设置，设置里能填（密码存在钥匙串里）。设置里每个命令都有开关，没加载的脚本会写明原因。

Raycast 的 mode 对应关系：`fullOutput` → `show`，`compact` 和 `silent` → `silent`，带 `refreshTime` 的 `inline` → 状态。
完整的协议见 [docs/extensions.md](../extensions.md)（英文），核心的 [Examples/extensions](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Examples/extensions) 里每种都有例子。
扩展会在你的 Mac 上执行代码，只用信得过的；只在你运行时运行（状态和边打字边出的列表也算），安全输入时不运行，输入法退出时会停止。

### 扩展来源（新）

扩展包可以来自一个 Git 仓库（你自己的或团队的），并从那里更新。设置 →「命令库」→「扩展来源」→ **从链接添加…**：
粘贴仓库地址（`git@github.com:you/my-extensions.git`、`ssh://…`、`https://…`；可以另填分支、扩展包在仓库里的文件夹、
要固定的标签或提交）。AllInOneIME 用**你自己的 git 和 SSH 设置**（密钥、ssh-agent、~/.ssh/config、凭据助手）克隆，
私有仓库和在终端里一样能用；App 从不询问也不保存密码。克隆放在 `~/Library/Application Support/AllInOneIME/Sources/`，
先克隆进一个隐藏的暂存文件夹，不会直接克隆进扩展文件夹。（https 地址里不要写用户名、密码或令牌：交给 git 的凭据助手保存。）

- **先检查。** 加载任何东西之前，你会看到扩展包、每个命令（名字、标题、说明、输出方式）、它们要运行的程序、偏好设置和提交，
  上面是警告「这个来源没有签名：会运行来自 <地址> 的程序」。只有点**启用**才会加上；取消会删掉克隆。每个来源只需检查一次。
- **更新由你决定。** 每天一次（输入法启动后不久也会）拉取一下看有没有新东西：设置里显示「有 N 个更新」和这些提交（标题、作者、时间），
  「命令」页上有角标。点**更新**之前什么都不变；更新只做快进，不运行任何钩子。强制推送之后来源要重新检查：**重新克隆**会再给你看一遍，
  点「启用」才换上改写过的历史（在那之前，检查过的版本照常能用）。固定到标签或提交的来源不检查。
  每个来源都可以关掉每天的检查（`autoCheck`）。
- **更新以后的建议。** 扩展包给的建议（它的命令当[补全来源](input.md#建议和代码输入新)）在你启用来源时就打开，认的是那时的样子：更新改了来源仓库里
  任何一个文件（不只是扩展包里的：脚本可能用到仓库里别处的文件），或者来源的前缀、边打边查，就会关掉，等你再打开一次，设置里会写明；
  更新新加的建议等你自己打开。超过 2,000 个文件或 20 MB 的仓库没法检查改动，它的建议开不了。每个来源下面的 **信任它的更新**（默认关）
  让它的更新以后建议照常运行，更新新加的也开着，也不再为它检查仓库：只对你信任的来源打开，比如你团队的仓库。打开它时，被改动关掉的和
  更新新加的建议也一起打开（你自己关掉的不会）；关掉它不会马上关掉什么，下一次改动才会（配置里是 `trustUpdates`）。
- **出错时**显示 git 自己的话，加上「这里用的是你自己的 git 和 SSH 设置；先在终端里确认 `git ls-remote <地址>` 能用」，
  如果你设了自己的提示（配置里的 `authHint`），也显示在下面。
- **移除**会把克隆移到废纸篓；扩展包的偏好设置会保留，下次加回来还在。
- 只加载检查过的代码：加载列表里有来源的文件夹、但没在这台 Mac 上检查过（比如复制来的配置），就不加载。git 从不等人回答：没有终端也不弹询问，
  遇到不认识的主机密钥或要密码时会立刻失败。
- 在终端里：`AllInOneIME --add-source <地址> [--path …] [--branch …] [--pin …]`（打印检查内容并启用；强制推送之后再运行一次就是重新检查）、
  `--update-sources`（快进每个检查过、没固定的来源）、
  `--list-extensions`（程序是 `~/Library/Input Methods/AllInOneIME Input.app/Contents/MacOS/AllInOneIME`；从 0.7.2
  更新上来的是 `AllInOneIME.app`）。

配置里是 `extensionSources`；仓库的结构见 [docs/extensions.md](../extensions.md#10-extension-sources)（英文）。

## 插件

插件是别人写好的 `@` 命令，不是人人都要的放在这里，比如 `@stock AAPL 600519 700` 查股价。
装好后和其他命令一样用。

设置 →「命令库」→「**插件库**」列出所有插件，已安装的在前。点一个，或用方向键选，它就显示在页面上方，写着你的内容会发到哪里、版本和作者：

- 没装的：播放一段演示，什么都不发送。点「**安装**」马上开始装。
- 装好的：可以直接在那里试，在它的名字后面打字就看到结果，不会插入到别处。不联网的插件边打边出结果；要联网的按 ⏎ 才运行；AI 插件把内容发给你的 AI
  服务以前会先问；链接插件只告诉你会打开哪个网页。
- 有新版本时显示「**更新**」，不会自己更新。「**移除…**」会先问一下，插件的文件夹移到废纸篓。「**设置**」里是它的偏好设置和建议的开关。

搜索框能按名字、`@名字`、用途和分类找插件；自带的命令已经能做的，也会告诉你。只有打开这一页或点「重试」时才联网取插件库；取不到时，装好的插件照样能用。

插件用 JavaScript 写，在单独的进程里运行：只能访问它声明的网站（HTTPS），读不到文件，也不能运行别的程序。
插件来自[插件库](https://github.com/MicroZ-LLC/AllInOneIME-plugins)：它的索引有签名，每个文件都要和索引核对上才装。
自己写的插件放进 `~/.config/allinoneime/plugins/`（设置 →「命令库」→「文件夹和来源…」→「打开插件文件夹」），算本地插件，标着「你自己的，未经审核」，插件库不会覆盖它。
也有不运行代码的「链接」插件：把内容填进网址，在浏览器里打开，比如 `@x 今天天气不错` 打开 X 的发帖框、文字已经填好，发不发由你在网页上决定。
插件库里有 `@x`、`@threads`、`@bsky`、`@weibo` 四个。
还有 `@xe` 换算汇率：`@xe 100 USD CNY`、`@xe 1000 日元 人民币`，一行结果带汇率日期（汇率来自 ExchangeRate-API）。
`@calculator` 是不联网也能用的计算器：`@calculator 23*17` → `391`（0.6.5 以前是内置的 `@calculate`）；`@days` 算日期：`@days +10` → 「周二 10月27日 · 10天后」。
写插件的说明见 [docs/plugins.md](../plugins.md)。

插件也能补全你打的字（新）：装了 `@github`，打 `#12` 就在候选框里列出相关的 issue，按 Tab 插入 `#1234 Fix login`。每个插件的补全装好就开着
（0.6.7.2）；在「插件库」里选中它，「设置」下每个都有开关，写着它做什么，会边打边查的还会写你在 `#` 后面打的字发到哪里，你在那里关掉的
会一直关着。见[建议和代码输入](input.md#建议和代码输入新)。

查数据的命令（插件和「运行程序」）也可以写在句子中间：`@reply 告诉他 @stock AAPL 现在多少钱`。
里面的先运行，结果替换回原文，再交给外面的命令。参数是紧跟的一个代码，后面再跟着的大写代码或数字也算（`@stock AAPL TSLA`、`@stock 600519 700`）；
小写的普通单词会结束参数（`@stock SNDK is good to buy` 只查 SNDK）。要明确圈定就用「」或引号：`@stock「aapl tsla」`。
`@calculator` 插件也能写在句子中间：`@reply 总价是 @calculator 23*17 元`。
`@agent` 和终端命令里写的不会先运行，照原样交给它们（打 `@` 也不弹命令列表）。
