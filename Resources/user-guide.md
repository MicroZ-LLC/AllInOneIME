# AllInOneIME user guide / 使用指南

Short answers about AllInOneIME's own setup: where a setting is, what it does, how to change it. Each topic in English, then in Chinese. 每个主题先英文，后中文。

## About AllInOneIME and its Settings / 关于 AllInOneIME 和设置
AllInOneIME is a macOS input method: type English, Chinese, French, Korean, Hindi or code, and run @ commands where you type. Open Settings with the "AllInOneIME Settings" app, the input menu's Settings…, the @ panel's gear, or @settings' second row. Pages: Typing (opened first), AI, Commands, Privacy, General. ⓘ beside a name says what it is for. Rarely changed settings (Text Replacements, Insert, In these apps) stay hidden at their default; search shows them. The sidebar's search finds any setting; its last row, Change: …, changes settings from a sentence. All are in ~/.config/allinoneime/config.json too; edits apply at once.

AllInOneIME 是 macOS 输入法：打英文、中文、法语、韩语、印地语或代码，在打字的地方用 @ 命令。打开设置：「AllInOneIME 设置」App、输入法菜单里的「设置…」、@ 面板的齿轮，或 @settings 第二行。页面：打字（打开时在这页）、AI、命令、隐私、通用。名字旁的 ⓘ 说明它的用处。少改的几项（文本替换、插入、在这些 App 里）是默认值时不显示，搜索能找到。侧栏的搜索能找到任何设置，最后一行「修改：…」用一句话改设置。所有设置也在 ~/.config/allinoneime/config.json 里，改了马上生效。

## Setup: add it in Input Sources, under English / 安装：在输入法的「英语」下添加
Run "Install AllInOneIME" from the .dmg (from GitHub Releases or allinoneime.com); no admin password. Then add it yourself, since macOS doesn't let an app do it: System Settings → Keyboard → Text Input → Input Sources → Edit… → + → English → AllInOneIME. It is listed under English, not Chinese. Switch to it with ⌃Space. To type Chinese, add it in Settings → Typing → Add… → Chinese: its language pack downloads (about 34 MB), no restart. Not listed under English: log out and in, then add it again. ⌃Space doesn't reach it: run the installer again. Settings → General shows this step until it's done.

用 .dmg 里的「安装 AllInOneIME」安装（从 GitHub Releases 或 allinoneime.com 下载），不要管理员密码。然后自己添加（macOS 不让 App 代劳）：系统设置 → 键盘 → 文字输入 → 输入法 →「编辑…」→ + →「英语」→ AllInOneIME。它在「英语」下面，不在「中文」下。用 ⌃空格 切换。要打中文：设置 →「打字」→「添加…」→「中文」，会下载语言包（约 34 MB），不用重启。「英语」下找不到它：注销再登录后重新添加；⌃空格 切不到它：重新运行安装程序。

## Accessibility and other permissions / 辅助功能和其他权限
Allow AllInOneIME in System Settings → Privacy & Security → Accessibility. It is needed to keep a panel's keys (↑ ↓ → Esc ⏎ Tab, ⌃V) from the app, to read the selected text, to paste into terminals, to tell password fields apart (learning English words, Autocomplete) and for "@ reads the window in front and the Chrome page". Clipboard history needs Privacy & Security → Paste from Other Apps → Allow. macOS asks once for Terminal (@agent), Notes (@note), Reminders (@reminder) and Contacts (@imessage). Settings → General → Troubleshoot… shows what's missing.

在 系统设置 → 隐私与安全性 →「辅助功能」里允许 AllInOneIME：面板的按键（↑ ↓ → Esc ⏎ Tab、⌃V）不漏给 App、读选中的文字、往终端里粘贴、认出密码框（学英文词、续写），以及「@ 读眼前的窗口和 Chrome 的网页」都要用它。剪贴板历史要在「隐私与安全性」→「从其他 App 粘贴」里选「允许」。终端（@agent）、备忘录（@note）、提醒事项（@reminder）、通讯录（@imessage）第一次用时 macOS 会问。缺了什么，设置 →「通用」→「排查问题…」会列出来。

## Input languages and switching / 输入语言和切换
Settings → Typing → Input languages: your inputs as chips (English, Chinese, French, Korean, Hindi; Code last). Add… adds one (Chinese, Korean and Hindi download a pack), drag to reorder, ⊗ removes. New text fields start in the first. Switch input language: Tap Shift (default) or press Caps Lock for the next input (Chinese → English → Code); with Caps Lock chosen, type capitals with Shift. An app learns where it starts when you switch before typing in two of its fields in a row; forget it in the input menu's This App.

设置 →「打字」→「输入语言」：你的输入（英文、中文、法语、韩语、印地语，代码在最后）。「添加…」添加（中文、韩语、印地语会下载语言包），拖动排序，⊗ 移除。新输入框从第一个开始。单按 Shift（默认）或按大写锁定键换到下一个（中文 → 英文 → 代码），在下面一行选；选了大写锁定键，打大写用 Shift。在一个 App 里连续两个输入框都先换输入再打字，它就记住从那个输入开始；在输入法菜单的「这个 App」或「隐私」→「学到的内容…」里忘掉。

## Candidate rows / 候选排列
Settings → Typing → Candidate layout. Horizontal (default): ← → choose, ↓ opens up to five rows (the footer says ↓ more; long ones wrap, so fewer may show); there ↑↓ change row, ← → move the highlight, a digit picks in the current row, Esc goes back to one row; - = turn the page. Vertical: ↑↓ choose, ← → or - = turn the page. When a Chinese input method is on, or the Mac's first language is Chinese, a first install adds Chinese by itself.

设置 →「打字」→「候选排列」。横排（默认）：← → 选，↓ 展开最多五行（页脚写着 ↓ 更多；候选很长时会换行，显示的行数少一些）；展开后 ↑↓ 换行，← → 移动高亮，数字选当前行的，Esc 收回一行；- = 翻页。竖排：↑↓ 选，← → 或 - = 翻页。第一次安装时，如果开着中文输入法，或系统首选语言是中文，会自动加上中文。

## Language packs / 语言包
Chinese, Korean and Hindi are language packs, downloaded when you add the language (Settings → Typing) and checked against a signed index. They update themselves: at start and with each update check (Check for updates automatically, in General → Software Update), a newer pack for this version installs in the background once nobody has typed for ten minutes, never one you removed; if Chinese does not type then, the earlier pack comes back. Then, or after three failures in a row, Settings → Typing says it needs an update, with Download. Pack 1.1.0 brings rime-ice's scripts: dates (rq, sj, xq), lunar (nl, N20250129), calculator (cC1+2), R123, U62fc, uuid; with an earlier pack pinyin types without them.

中文、韩语、印地语是语言包，加语言时下载（设置 →「打字」），按签名的索引核对。语言包会自己更新：启动时和每次检查更新时（「通用」→「软件更新」里的「自动检查更新」），有给这个版本用的新版，就等十分钟没人打字时在后台装上，你移除的不会装；中文新版打不出字就换回原来的。这时，或者连续三次没装上，「打字」会提示需要更新，可点「下载」。1.1.0 版带来雾凇拼音的脚本：日期（rq、sj、xq）、农历（nl、N20250129）、计算器（cC1+2）、R123、U62fc、uuid；更早的版本照常打拼音，只是没有这些。

## Chinese: characters, fuzzy pinyin, dictionaries / 中文：字形（简体、繁体）、模糊音、词库
On Settings → Typing → Chinese: Characters: Simplified, Traditional (Taiwan) or Traditional (Hong Kong); until you pick, it follows the Mac's preferred languages. Fuzzy pinyin: turn it on and tick the sounds you don't tell apart (z/zh, n/l, in/ing…). Dictionaries → Personal Dictionaries → Import or Update…: a UTF-8 Rime .dict.yaml (up to 32 MiB); Chinese pauses about a minute while it builds. Removed candidates: right-click a candidate while typing pinyin (or ⌃⌦ on the highlighted one) to remove it for good; ✕ in this list brings it back. Your own Rime files are in the Rime user folder (Settings → General).

在 设置 →「打字」→「中文」里：「字形」：简体，或繁体：繁體（台灣）、繁體（香港），没选时跟着 Mac 的首选语言。「模糊音」：打开后勾选分不清的音（z/zh、n/l、in/ing…）。「词库」→「个人词库」→「导入或更新…」：UTF-8 的 Rime .dict.yaml（最大 32 MiB），编译约一分钟，期间中文暂停。「删掉的候选词」：打拼音时右键点候选（或对选中的按 ⌃⌦）就永久删掉，在这个列表里点 ✕ 恢复。自己的 Rime 文件在「Rime 用户目录」（「通用」→「高级」）。

## Shuangpin (double pinyin) / 双拼
Shuangpin types each syllable with two keys. Choose Shuangpin in Settings → Typing → Chinese → Chinese typing, then the scheme in Shuangpin scheme below it: Xiaohe (the first time; then the one you used last), Ziranma, Microsoft, Sogou, Zhineng ABC, Pinyin Jiajia or Ziguang (rime-ice's schemes, in the Chinese pack: nothing to download). With Xiaohe, nihc gives 你好. Picking one deploys it beside full pinyin, a second or two (a moment more the first time); then the next key types with it, in every app, no restart. Learned words, fuzzy pinyin, Characters and English words work as before. It syncs with your other settings (`pinyinScheme` in the config). To go back, pick Full pinyin.

双拼：每个音节打两个键。在 设置 →「打字」→「中文」→「中文输入方式」里选「双拼」，再在下面的「双拼方案」里选：小鹤（第一次；之后是上次用的）、自然码、微软、搜狗、智能ABC、拼音加加、紫光（rime-ice 自带的方案，随中文语言包装好，不用下载）。用小鹤时打 nihc 出「你好」。选了就和全拼一起部署，一两秒（第一次稍久一点），之后下一个键就按它打，所有 App 都一样，不用重启。学过的词、模糊音、字形和英文词照样能用。和别的设置一起同步（配置里的 `pinyinScheme`）。改回全拼：在那里选全拼。

## Shape codes / 辅助码
To pick one of many same-sounding characters, type its pinyin, then `` ` `` (or tap right ⌥) and the first one or two letters of its shape code: only candidates with that character stay (with Moqi, `` yu`da `` puts 鱼 first; words with it stay). Settings → Typing → Chinese → Shape codes: Off (the default), Moqi, Xiaohe shape, Wubi 86 or Cangjie (needs the Chinese pack 1.1.0 or newer: update it in Settings → Typing). Picking puts in the candidate alone; Backspace takes back the letters, then the `` ` ``. Full pinyin and every Shuangpin scheme; not Zhuyin or Wubi. While on, `` ` `` in pinyin is theirs, not rime-ice's radical lookup. Synced as `shapeCode` in the config.

想从同音字里挑出一个：先打拼音，按 `` ` ``（或单击右 ⌥），再打它形码的头一两个字母，候选里就只剩带这个字的（墨奇码打 `` yu`da ``，「鱼」排第一；带这个字的词也留下）。在 设置 →「打字」→「中文」→「辅助码」里选：关闭（默认）、墨奇码、鹤形、五笔 86 或仓颉（要 1.1.0 或更新的中文语言包：在 设置 →「打字」里更新）。选字只上屏候选本身；退格先删字母，再删 `` ` ``。全拼和各种双拼都能用，注音和五笔不行。开着时拼音里的 `` ` `` 归辅助码，不再是 rime-ice 的部首反查。随设置同步（配置里的 `shapeCode`）。

## Zhuyin (Bopomofo) / 注音
Settings → Typing → Chinese → Chinese typing → Zhuyin: the Standard (Daqian) keys macOS's own Zhuyin uses (1 ㄅ, q ㄆ, a ㄇ…; Space is the first tone, 6 ˊ, 3 ˇ, 4 ˋ, 7 ˙): su3cl3 gives 你好. Digits and , . / ; - are Zhuyin keys while you type; ↑↓ (← → in a row) move, Space (after a tone) or ⇧1–⇧0 pick, ⏎ inserts. Picked first, it sets Characters to Traditional (Taiwan); change it any time. No fuzzy pinyin, personal dictionaries or English words in Zhuyin; A tap of Shift inserts what you're typing, converted (你好, not su3cl3), and goes to English; every command works. One @ types Zhuyin too, as pinyin is typed there.

在 设置 →「打字」→「中文」→「中文输入方式」里选「注音」：和 macOS 自带注音一样的大千键位（1 ㄅ、q ㄆ、a ㄇ…；空格是一声，6 ˊ、3 ˇ、4 ˋ、7 ˙），打 su3cl3 出「你好」。打字时数字和 , . / ; - 都是注音键；↑↓（横排 ← →）移动，空格（声调之后）或 ⇧1–⇧0 选字，⏎ 上屏。第一次选注音时字形设为繁體（台灣），随时可改。注音没有模糊音、个人词库和英文词；单按 Shift 把正在打的转换好上屏（你好，不是 su3cl3），再进英文模式；所有命令照常。一个 @ 里也和拼音一样打注音。

## Wubi 86 / 五笔 86
Settings → Typing → Chinese → Chinese typing → Wubi 86 types by the characters' shapes, up to four letters each: g 一, gggg 王, wqvb 你好. Candidates and keys as with pinyin: Space or a digit picks, and a code with one candidate left still waits for you. z then pinyin looks a character up and shows its code. Characters and removed candidates work as before; no fuzzy pinyin, personal dictionaries, shape codes or English words. A tap of Shift inserts what you're typing, converted (王, not gggg); every command works.

在 设置 →「打字」→「中文」→「中文输入方式」里选「五笔 86」：按字形打，每个字最多四个字母：g 一、gggg 王、wqvb 你好。候选和按键和拼音一样：空格或数字选字，只剩一个候选的码也等你选。打 z 再打拼音可以反查一个字，并显示它的五笔码。字形和删掉的候选照常；没有模糊音、个人词库、辅助码和英文词。单按 Shift 把正在打的转换好上屏（王，不是 gggg）；所有命令照常。

## Quick (Sucheng) / 速成
Settings → Typing → Chinese → Chinese typing → Quick (速成, Simplified Cangjie) types each character with the first and last letters of its Cangjie code: a 日, of 你, hi 的; ofhi types 你的. It needs the Chinese pack 1.1.0 or newer (update it in Settings → Typing; until then pinyin types as before). Keys, caret and candidates as with Wubi 86. `` ` `` then pinyin looks a character up. Its dictionary is Traditional: picked when you never chose Characters, it sets them to Traditional (Hong Kong); Taiwan's or Simplified work too. Removed candidates work as before; no fuzzy pinyin, personal dictionaries, shape codes or English words. A tap of Shift inserts what you're typing, converted (你, not of).

在 设置 →「打字」→「中文」→「中文输入方式」里选「速成」（简易、简化仓颉）：每个字打它仓颉码的头尾两码：a 日、of 你、hi 的；ofhi 打出「你的」。要 1.1.0 或更新的中文语言包（在 设置 →「打字」里更新；在那以前照常打拼音）。按键、光标和候选和五笔 86 一样。打 `` ` `` 再打拼音可以反查。码表是繁體字：从没选过字形时，选它会把字形设为繁體（香港）；台湾字形或简体也可以。删掉的候选照常；没有模糊音、个人词库、辅助码和英文词。单按 Shift 把正在打的转换好上屏（你，不是 of）。

## English words / 英文词
With Chinese input, a few letters bring up English words among the candidates (bedr → Bedrock). Your English words (Settings → Typing → Chinese → Dictionaries, or Typing → English without Chinese): type a word and Add, ✕ removes one. Learn English words (Settings → Privacy → Learned…, on by default): letters put in as typed twice (bedrock ⏎), or a word typed twice in English mode, become candidates, kept as `englishWords` in the config; letters such as xswl (full pinyin) from the first time, and first among them from the second in a row, kept on this Mac only. Never in password fields, terminals or apps without AI, and it needs Accessibility.

用中文输入时，打几个字母，候选里就有以它开头的英文词（bedr → Bedrock）。「你的英文词」（设置 →「打字」→「中文」→「词库」；没有中文输入时在「打字」→「英文」）：打一个词点「添加」，✕ 删除。「学习英文词」（设置 →「隐私」→「学到的内容…」，默认开）：打拼音时原样上屏两次的字母（bedrock ⏎），或英文模式下打了两次的词，以后会出现在候选里；用全拼时，xswl 这样的字母一次就出现，连续第二次起排第一，只记在这台 Mac 上。密码框、终端和不用 AI 的 App 里不学，需要辅助功能权限。

## Magic key and action key / 魔法键和执行键
Magic key (Settings → Typing): typed at a line's start, it opens the command list; a combination such as ⌥Space opens it anywhere; ⌥1, ⌥2 … do its rows (digits alone are text). @ by default, or ~ ! # $ % ^ & * +. Elsewhere it types as itself (bob@example.com, 你好！). Action key (Settings → General → Advanced): the key that runs a command, ⏎ by default. Click it, then press the key; Use ⏎ resets it. ⏎ always works, and so does ⌘⏎ (on @note it saves). If Alfred or Raycast takes ⌥Space, pick Tap ⌥. A command is never typed in: a click in the app, a password field or another ⌘ shortcut drops it (one running stops); ⇧⏎ inserts it as typed; ⌘V pastes into it in every app.

「魔法键」（设置 →「打字」）：打在行首就打开命令列表；设一个组合键（如 ⌥空格），在哪里按都能打开；⌥1、⌥2……执行它的行（单按数字是文字）。默认 @，也可选 ~ ! # $ % ^ & * +。在别处就是普通字符（bob@example.com、你好！）。「执行键」（「通用」→「高级」）：执行命令的键，默认 ⏎。点它再按想要的键；「恢复 ⏎」还原。⏎ 始终也能用，⌘⏎ 也一样（在 @note 上就是存笔记）。命令不会原样上屏：点同一个 App、换到密码框或按别的 ⌘ 快捷键会丢掉它（在运行的就停下）；⇧⏎ 才原样上屏；⌘V 在哪个 App 里都贴进命令。

## What you type shows in the panel / 正在打的字显示在面板里
What you're typing (pinyin, a command, a note) shows only on the panel's top line, with its cursor, never in the text field: the field gets text only when you pick, insert or run it. A click in the same app while typing (anywhere), or closing the window, drops the pinyin not yet picked. The focus lost otherwise (a click in another app, a notification or a dialog, ⌘Tab, the page moving it) hides the panel and keeps what you were typing for that field: back in it, it is there again and you go on; typing in another field instead drops it. It comes back only where macOS Accessibility tells it is the same field (else it is dropped on leaving), never in a password field; another input source, the screen locking or sleeping, or ten minutes drop it.

正在打的内容（拼音、命令、笔记）只显示在面板最上面一行，带着光标，从不显示在输入框里：选词、上屏或执行时才进输入框。打字时在同一个 App 里点鼠标，或者关窗口，还没选的拼音就丢掉。因为别的原因失去焦点时（点了别的 App、通知或对话框、⌘Tab、网页移走焦点），面板隐藏，正在打的内容为这个输入框留着：回来时原样还在，接着打；改到别的输入框里打字就丢掉。

## Panels and their keys / 面板和按键
All panels work alike (commands, suggestions, clipboard history): the first row is chosen, ↑↓ move, ⏎ or Tab inserts it, → or Esc close it and give the keys back. A command's list (@open, @tasks, an extension's) and clipboard history: 5 rows a page, ← → turn it. On results, Space or ⏎ inserts the highlighted one (@question: ⇧⏎), a digit that one (0 the original), ⇧⏎ with nothing typed what you typed, ⌘C copies. To refine, type an instruction ("shorter") and press ⇧⏎; Esc steps back. Use the selected text: a command works on the selection, the result replaces it. Type results out: letter by letter, Esc stops. Show key hints off hides the footer keys.

所有面板用法一样：命令列表、建议、剪贴板历史。第一行选中，↑↓ 移动，⏎ 或 Tab 上屏，→ 或 Esc 关掉并把按键还给 App。命令列出的结果（@open、@tasks、扩展的列表）和剪贴板历史一页 5 行，← → 翻页。结果出来后，空格或 ⏎ 上屏选中的（@question 用 ⇧⏎），数字上屏那一条（0 是原文），什么都没打时 ⇧⏎ 原样上屏，⌘C 复制。要改结果：打一句要求（「短一点」）再按 ⇧⏎，Esc 退一步。「使用选中的文字」：命令处理选中的文字，结果替换它。「逐字上屏」逐字打进去，Esc 停下。关掉「显示按键提示」就不显示底部按键。

## Commands / 命令
At the start of a line type the magic key, a command and its text, then ⏎: @improve polishes (three versions); @translate translates into your Translate to languages; @question asks the AI; @reply writes three replies to a message; @agent hands the text to a coding agent; @tasks lists background Claude Code tasks; @open opens files, apps and web addresses; @note saves a note; @reminder adds a reminder; @js runs a line of JavaScript; @imessage sends a message (install it in Plugins first); @settings opens Settings; @reportissue sends us a problem report. Anything else after @: the list says what it can do (plain text: Ask AI first).

在行首打魔法键、命令和文字，按 ⏎：@improve 润色（三种说法）；@translate 翻译成「翻译成」里的语言；@question 问 AI；@reply 给一条消息写三条回复；@agent 交给编程 agent；@tasks 列出后台的 Claude Code 任务；@open 打开文件、App 和网址；@note 存笔记；@reminder 加提醒；@js 运行一行 JavaScript；@imessage 发信息（先在「插件」里安装）；@settings 打开设置；@reportissue 把问题报告发给我们。@ 后面打别的，列表会说能拿它做什么（普通的话：「问 AI」排第一）。

## Pinyin after @ and when the list shows / @ 后面打拼音、什么时候出列表
The list comes up once you stop typing for half a second, or on ↓ (while pinyin isn't picked, ↓ works on its candidates). Pinyin after @ is typed as anywhere else: Space picks; ⏎ on pinyin not picked puts the letters in as typed (an English word without switching), ⏎ again runs, and ⌘⏎ picks and runs at once. When the letters right after @ name a command (@tr), an app or an emoji, ⏎ does that one. A follow-up works the same way.

停下来半秒或按 ↓ 才出列表（拼音没选完时，↓ 是选候选）。@ 后面打拼音和平时一样：空格选词；拼音没选完时按 ⏎，字母原样放进去（中间打英文不用切换），再按 ⏎ 才执行，⌘⏎ 直接选词并执行；@ 后面的字母是命令（@tr）、App 或表情的名字时，⏎ 就做那一个。追问也一样。

## Pinyin typed while in English / 忘了切中文，打成了字母
Typed pinyin while the input was still English? Select the letters (womingtiandao) and press the magic key: the first row, Turn into Chinese, shows 我明天到, and ⏎ replaces them. It works on this Mac with your own dictionary, without AI. English words get no such row. It needs Full pinyin.

选中打成字母的拼音（womingtiandao），按魔法键：第一行就是「转成中文：我明天到」，按 ⏎ 替换。在这台 Mac 上用你自己的词库转换，不经过 AI；英文词不会出现这一行。需要用全拼。

## The last AI result and rewrite marks / 刚才的结果和改写标记
Left the field? Within 10 minutes, type the magic key in the same field, nothing after it: the second row, such as Last @improve · 3 versions, opens the results again without asking the AI. Kept in memory only; a password field, lock, sleep or Forget All clears it.
On @improve's versions and a rewrite as typed, changed words are green (not for case, apostrophes or spaces alone); a changed, missing or new number, date, address or name is orange. When more than half changed, only the orange. A hint: read before you send.

离开了输入框？10 分钟内在同一个输入框里只打魔法键：第二行（如「刚才的 @improve · 3 个版本」）重新打开结果，不再问 AI。只留在内存里；密码框、锁屏、睡眠或「全部忘掉」会清掉。
@improve 的版本和打字改写的结果里，改过的词显示为绿色（只差大小写、撇号或空格的不变色）；变了、少了或多出来的数字、日期、地址、名字标橙色。改动过半时只标橙色。仅供提醒，发送前请看一遍。

## Spaces between Chinese and English / 中英文之间的空格
Learned from you: type a space between Chinese and English by hand three times in a row, and AllInOneIME says so once, then adds it as you pick words in Chinese pinyin. Press ⌫ back over an added space and type the rest again, twice in a row, and it stops; forgetting it in Learned… does too. Not at a line's start, beside punctuation, in terminals, code or password fields.

从你的习惯学：连续三次在中文和英文之间手动打空格，AllInOneIME 提示一次，之后用拼音选词时自动加。连续两次用 ⌫ 删过加上的空格、再把后面的字重打，就停止；在「学到的内容…」里忘掉也行。行首、标点旁、终端、代码和密码框里不加。

## Emoji, amounts and dates by name / 按名字找表情、金额和日期
After the magic key, a name finds an emoji or symbol (@party, @箭头), an amount gives Chinese capitals (@12345.6), a day gives its date in several forms (@today). ⏎ inserts the chosen row.

魔法键后面打名字，找到表情或符号（@箭头、@party）；打金额，给出大写金额（@12345.6）；打日子，给出日期的几种写法（@今天）。⏎ 上屏选中的那一行。

## @question: asking and its keys / @question：提问和按键
Type @question and your question, then ⏎: the answer shows as a chat (You, AI, the round). A follow-up typed on the bottom line, ⏎ asks it; no round limit. Writing a message, it offers 2–3 versions. ⇧⏎ inserts version 1 or the answer; a digit, a click, or ↓↑ then ⇧⏎ another; earlier rounds are above: scroll up, or ↑ from version 1. ⌘C copies; Esc closes. ⌘⏎, then ⌥1–⌥9, continues it in a coding agent, Claude, ChatGPT, Gemini, or copies it: Settings → Commands → AI commands → Continue a conversation in. @question with nothing typed lists your last 5 questions; pick one for its saved answer, ⌘R asks again. Remember recent questions is there too.

打 @question 和问题，按 ⏎，答案以聊天的样子出现（你、AI、第几轮）。在最下面那一行打追问，按 ⏎ 就问；轮数不限。写消息时给出 2–3 个版本。⇧⏎ 上屏版本 1 或答案；按数字、点一下，或 ↓↑ 再 ⇧⏎ 上屏别的；前几轮在上面：往上滑，或在版本 1 上按 ↑。⌘C 复制；Esc 关闭。按 ⌘⏎ 再用 ⌥1–⌥9 到编程 agent、Claude、ChatGPT、Gemini 接着聊，或复制对话：设置 →「命令」→「AI 命令」→「对话接着在哪里聊」。@question 后面不打字时列出最近 5 个问题，选一个看保存的答案，⌘R 重新问。「记住最近的问题」也在那里。

## A screenshot in a question / 问截图
⌃V with a screenshot on the clipboard in @question, after one @'s text (Ask AI goes first), or while typing a follow-up attaches it; ⏎ asks. Its text is read on this Mac and always goes; the image too, made smaller, when the AI can see images (the Claude API, Gemini, OpenAI's own API, Bedrock's Claude and Nova, and every question session's CLI). AllInOneIME Cloud and Apple Intelligence get the text only. ⌫ on an empty follow-up line takes its screenshot away. Such a question isn't kept in the recent questions. Without one, Ask AI · with what's in front can take the window (see The window in front).

在 @question 里、一个 @ 后面打的字里（「问 AI」排第一），或打追问时按 ⌃V，就附上剪贴板里的截图，⏎ 发问。截图在本机识别，认出的文字总会发出；AI 能看图时（Claude API、Gemini、OpenAI 官方 API、Bedrock 上的 Claude 和 Nova，以及回答提问的各个 CLI），缩小后的图片也一起发。AllInOneIME Cloud 和 Apple Intelligence 只收到文字。追问那一行是空的时按 ⌫ 去掉截图。带截图的问题不记进最近的问题。没有截图时，「问 AI · 带上眼前的内容」可以带上窗口（见「眼前的窗口」）。

## The window in front / 眼前的窗口
After @ or @question, Ask AI sends only what you typed; Ask AI · with what's in front adds the window you type in, read on this Mac as you pause (Accessibility, never the screen); its comment says what would go. It leaves the Mac only if you pick that row. Words that point ("summarize this") put it first. One key sends; picked while Reading…, it sends once read. Can't read this app (WeChat): the row is dimmed and sends nothing; paste a screenshot (⌃V). Never read in secure input, password fields, terminals, password managers or No AI apps; only kind and length are logged; a CLI keeps what it's sent. @translate, @improve, @reply and prompt commands take it when the request points.

@ 或 @question 后面，「问 AI」只发你打的字；「问 AI · 带上眼前的内容」连同你正在打字的窗口，停顿时在本机读（辅助功能，从不截屏），备注写明会带什么；不选它就不离开这台 Mac。指着眼前的词（「@ 总结这个」）让它排第一。一个键就发送；「读取中…」时选它，读完就发。读不到当前应用（微信）：这一行变灰，不发送；用 ⌃V 贴截图。安全输入、密码框、终端、密码管理器、不用 AI 的 App 里不读；日志只记类型和长度；CLI 会留下发给它的内容。@translate、@improve、@reply 和提示词命令在请求指着窗口时带上它。

## AI commands / AI 命令
@improve, @translate, your prompt commands and prompt plugins are AI commands: a name and a prompt, listed in Settings → Commands → AI commands, the presets first. Edit a name, description or prompt there; Restore Default undoes an edited preset; a deleted preset can be added back. Rewrite styles are now in @improve's prompt. Each runs in the @question conversation: ⏎ gives versions 1…n and 0 the original; type a change and ⏎ for the next round; a digit or ⇧⏎ inserts; Esc closes. Translate to (on the same page): @translate's languages. @improve also translates: as @translate @improve. Jargon list: terms used when @improve's prompt asks for jargon.

@improve、@translate、你的提示词命令和提示词插件都是 AI 命令：名字加提示词，列在 设置 →「命令」→「AI 命令」（预设在前）。在那里改名字、说明和提示词；「恢复默认」撤销改过的预设；删掉的预设能加回来。「改写风格」现在写在 @improve 的提示词里。都在 @question 的对话里运行：⏎ 给出版本 1…n 和 0 原文；打想怎么改再按 ⏎ 是下一轮；数字或 ⇧⏎ 上屏；Esc 关掉。「翻译成」（在同一页）：@translate 的语言，每种一行。「@improve 同时翻译」：同 @translate @improve。「黑话库」：@improve 的提示词要黑话时用的术语。

## Translate as You Type / 边打边译
Hold Shift alone for 2 seconds to turn it on or off; a quick tap still switches the input. While it's on, what you type collects in a draft beside a chip such as "ZH → EN": ⏎ translates the draft and inserts the translation, ⇧⏎ inserts the draft as typed, Esc stops a translation. Click the target language on the chip to pick another; it's remembered. It uses your AI provider, turns off when you switch apps, and does nothing in Code, apps without AI or password fields. To stop a long press of Shift from doing this, turn off "Translate as You Type (hold Shift 2 seconds)" in Settings → Typing → Input languages.

单独按住 Shift 2 秒打开或关闭；快速按一下还是切换输入。打开后打的字先攒成草稿，旁边有「中 → 英」这样的标签：⏎ 翻译草稿并上屏译文，⇧⏎ 原样上屏草稿，Esc 停止翻译。点标签上的目标语言换一种，会记住。它用你的 AI 服务，换 App 就关掉，在代码输入、不用 AI 的 App 和密码框里不起作用。不想让长按 Shift 打开它，就在 设置 →「打字」→「输入语言」关掉「边打边译（长按 Shift 2 秒）」。

## Autocomplete / 续写（自动补全）
Autocomplete (Beta) is off by default: turn it on in Settings → Typing, the input menu or the menu bar panel. Pause, and the rest shows in violet: Tab takes it, Esc dismisses it, ⌘Z right after Tab undoes it. Whatever AI you chose for commands (Apple Intelligence or your own key too), it always sends the text near the caret to AllInOneIME Cloud: sign in, and turn it on once on each Mac. In chat apps it can read, the last messages go too, other people's included; a switch in Privacy stops that. It stops in an app where you took none of the last 30 (off and on resets it), and never runs in code editors, terminals, password fields, password managers or apps without AI.

「续写（Beta）」默认关：在 设置 →「打字」、输入法菜单或菜单栏面板里打开。停一下就出现浅紫色的后半句：Tab 接受，Esc 不要，接受后马上 ⌘Z 撤回。不管给命令选了哪个 AI（Apple Intelligence、自己的 key 也一样），它总把光标附近的文字发给 AllInOneIME 云：要登录，每台 Mac 上打开一次。在读得到的聊天 App 里还会发最近几条消息，包括别人发的；「隐私」里能关。在一个 App 里最近 30 条都没接受，它就在那里自己停下（关了再开重新开始）；代码编辑器、终端、密码框、密码管理器和不用 AI 的 App 里不运行。

## Answers as you type / 自动补全的答案
With Autocomplete on, these answer themselves at the end of a line: `3+5=`, `5 miles`, `3pm PST`, `in 3 days`, `300 EUR` (into your region's currency; `300 USD to TWD`), `my email is` (the sign-in's), `link:` (the link copied last), `15% of 230`, `480 split 3 ways`, `9am to 5pm`, `days until Christmas`. Tab adds it after what you typed: `3+5=8`. No AI; rates by ExchangeRate-API, downloaded once a day at most. Holidays of other countries: Settings → Typing → Autocomplete → Count down to holidays in Calendar (off by default) reads the holiday calendars subscribed to in the Mac's Calendar app.

打开续写后，在行尾打这些会自己出答案：`3+5=`、`5英里`、`下周三`、`300美元`（换成你所在地区的货币，也可以写 `300美元换成日元`）、`我的邮箱是`（登录的邮箱）、`链接：`（刚复制的链接）、`399 打八折`、`480 三个人分`、`9:30 到 11:15`、`离春节还有`、`3200 元，大写：`。Tab 接在你打的字后面：`3+5=8`。不用 AI；汇率来自 ExchangeRate-API，一天最多下载一次。

## Voice input / 语音输入
Voice input (a trial): Settings → Typing → Voice typing: Hold fn to talk, release to stop (`voiceInputOn`, off by default). Hold fn alone a moment and talk; let go and it goes in. Or press fn and ⌃ together and let go: talk hands-free; do that again, or stay silent 30 seconds, to stop (it also stops after 10 minutes; change that under the switch). Esc cancels. fn with a key or click never starts it. fn must reach macOS. If macOS acts on fn (System Settings → Keyboard), choose "Do Nothing" (⌃Space then switches input sources). If another app listens for fn or fn ⌃ too (WeChat), turn its shortcuts off. Recognized on this Mac, never uploaded. Needs macOS 26 or later.

语音输入（试用）：设置 →「打字」→「语音输入」（`voiceInputOn`，默认关）。单独按住 fn 一会儿再说，松开上屏。或者一起按下 fn 和 ⌃ 再松开：不用按着也能说，再这样按一次或 30 秒不说话就结束（最长 10 分钟，在开关下面改）。Esc 取消。fn 加别的键或点鼠标不会触发。键盘的 fn 要能传到 macOS。如果 macOS 也给 fn 安排了操作（系统设置 →「键盘」），选「不执行任何操作」（之后用 ⌃空格 切换输入法）。别的 App 也在听 fn 或 fn ⌃ 时（如微信），请关掉它的快捷键。在这台 Mac 上识别，不上传。需要 macOS 26 或更新。

## Suggestions and Code / 建议和代码
Suggestions (Settings → Commands → Scripts, Sources and Suggestions, on by default): rows under the caret from plugins, script extensions, your suggestions commands and Code; ⏎ or Tab inserts, ↑↓ move, → or Esc hide them. Search Settings for: Insert, what a row inserts (default, with title, with title and link, Markdown link); In these apps, an app's own choice, or Off for none there. Code is an input for writing code: Settings → Typing → Add… → Code, then the coding language (Python, Java, Go, TypeScript, JavaScript, C, C++); its section has the Installed coding languages and the Coding language library. From two letters on, rows offer keywords and snippets.

「建议」（设置 →「命令」→「脚本、来源和建议」，默认开）：光标下面的几行，来自插件、脚本扩展、你的建议命令和代码输入；⏎ 或 Tab 插入，↑↓ 移动，→ 或 Esc 收起。在设置里搜得到：「插入」，一行插入什么（默认、带标题、带标题和链接、Markdown 链接）；「在这些 App 里」，某个 App 自己的选择，选「关闭」就不显示。代码是写代码用的输入：设置 →「打字」→「添加…」→「代码」，再选编程语言（Python、Java、Go、TypeScript、JavaScript、C、C++）；它那部分有「已安装的编程语言」和「编程语言库」。从第二个字母起给出关键字和代码片段。

## Clipboard history (⌃V) / 剪贴板历史（⌃V）
⌃V shows what you copied, newest first, the first row chosen (⌃V ⏎ is the paste you had): ⏎ or Tab inserts, ↑↓ choose, ⇧↑ ⇧↓ several, ← → turn the page, Esc closes (→ too on one page); ⌃V twice pastes as the app does; in a command it goes after your text. Outside a command, typing filters (Chinese by pinyin or initials); → then puts that in as typed. Settings → Typing → Clipboard history: on by default; Keep the last 20 (config only); Clear History. It records only with Privacy & Security → Paste from Other Apps → Allow. Text, images up to 10 MB; not password manager items or secure input. It stays on this Mac, never synced or sent; off deletes it.

⌃V 显示最近复制的，最新的在前，第一行选中（⌃V ⏎ 就是原来的粘贴）：⏎ 或 Tab 上屏，↑↓ 选，⇧↑ ⇧↓ 多选，← → 翻页，Esc 关掉（只有一页时 → 也关）；连按两次 ⌃V 照 App 的方式粘贴；在命令里接在你打的字后面。不在命令里时打字就筛选（中文也认拼音和首字母），这时 → 把打的字原样上屏。设置 →「打字」→「剪贴板历史」：默认开；保留最近 20 条（只能在配置里改）；「清除历史」。要在「隐私与安全性」→「从其他 App 粘贴」选「允许」才会记录。文字和 10 MB 以内的图片；不记密码管理器隐藏的和安全输入时复制的。只存在这台 Mac 上，不同步、不发送；关掉就删除。

## Pasting clean text / 清理后粘贴
In the ⌃V list, a copied row with Markdown marks, or a link with tracking parameters, has a clean form: tap ⌥ to show it, tap again for the original. ⏎ or a click inserts what shows.

在 ⌃V 列表里，带 Markdown 记号的文字或带跟踪参数的链接有清理过的样子：点一下 ⌥ 显示它，再点回到原文。⏎ 或点按上屏显示的内容。

## AI provider and model / AI 服务和模型
Settings → AI: one choice for every AI feature but Autocomplete; the current AI's row has Change, which shows every AI's card; one click chooses: your subscription (Claude Code, Codex, Antigravity or Kiro CLI on this Mac), an API key (Claude API, OpenAI-compatible with a Base URL for another service, Gemini API; the key kept in the keychain), cloud (Amazon Bedrock: an AWS Profile from ~/.aws and a Region; AllInOneIME Cloud: sign in) or Apple on-device (macOS 26, no key, nothing leaves the Mac). Under it: Model, Thinking, Test Connection. Model Settings (Up to 2000 output tokens, `temperature`, Stop after (seconds)) show once changed.

设置 →「AI」：除了续写，AI 功能共用一个选择；当前 AI 那一行有「更换」，点它显示所有 AI 的卡片，点一下就选：你的订阅（本机的 Claude Code、Codex、Antigravity 或 Kiro CLI）、API Key（Claude API、OpenAI 兼容（别的服务填 Base URL）、Gemini API；key 存在钥匙串里）、云服务（Amazon Bedrock：~/.aws 里的 AWS Profile 和「区域」；AllInOneIME 云：登录即用）或 Apple 本机（macOS 26，不用 key，不出这台 Mac）。下面是「模型」「思考」「测试连接」。「模型参数」改过才显示。

## Questions in a Claude Code, Codex, Antigravity or Kiro CLI session / 用 Claude Code、Codex、Antigravity 或 Kiro CLI 会话回答提问
Choose Claude Code, Codex, Antigravity (`agy`) or Kiro CLI in Settings → AI and @question goes to AllInOneIME's own session of that CLI, with its own account. Each @question conversation is new there; earlier ones aren't remembered. No round limit; ⌘⏎ continues it in Terminal; Start Over begins a new one. The footer says who answered and the tokens used. Fast tasks (rewriting, translating) use the provider set up before, else Apple Intelligence; with neither, they go to the session. Autocomplete always uses AllInOneIME Cloud.

在设置 →「AI」里选 Claude Code、Codex、Antigravity（`agy`）或 Kiro CLI，@question 就发给 AllInOneIME 自己的这个 CLI 会话，用它自己的账号登录。每个 @question 对话在那里都是新的，不记得以前的对话。没有轮数限制；⌘⏎ 在终端里接着聊；「重新开始」开一个新对话。底部写着谁回答的和用了多少 token。要快的（改写、翻译）用之前设置好的 AI 服务，没有就用 Apple Intelligence；两个都没有时交给会话。续写总是用 AllInOneIME 云。

## Opening the AllInOneIME session yourself / 自己打开 AllInOneIME 会话
In Terminal, to read the session's history (its folder is in ~/Library/Application Support/AllInOneIME): Claude Code: `claude --resume AllInOneIME` in claude-session (each conversation is named AllInOneIME). Codex: `codex resume AllInOneIME` (each conversation's thread is named AllInOneIME). Antigravity: `agy --continue` in antigravity-session. Kiro CLI: `kiro-cli chat --resume` in kiro-session. Antigravity and Kiro CLI can't name a session: the ones in that folder are the input method's.

在终端里看会话的记录（文件夹在 ~/Library/Application Support/AllInOneIME 里）：Claude Code：在 claude-session 里 `claude --resume AllInOneIME`（每个对话都叫 AllInOneIME）。Codex：`codex resume AllInOneIME`（每个对话的 thread 都叫 AllInOneIME）。Antigravity：在 antigravity-session 里 `agy --continue`。Kiro CLI：在 kiro-session 里 `kiro-cli chat --resume`。Antigravity 和 Kiro CLI 不能给会话起名：那个文件夹里的都是输入法的。

## Question sessions read the web, not your files / 提问会话只读网页，不碰文件
Whichever CLI answers @question, its session may only read the web: search it and open pages (Antigravity only searches). It can't touch files on this Mac, run commands, use the CLI's extensions or plugins, or start other agents; of its MCP servers, only the read-only tools of those checked in Settings → AI → Model and Connection → MCP Servers. With text you didn't type in the question (a selection, a screenshot's text, a page), it may open only addresses you typed; with none, it has no web tools. Continued in Terminal with ⌘⏎, it is the CLI as you set it up: a normal interactive session with your own rules, permissions, tools and MCP servers.

不管 @question 用哪个 CLI 的会话回答，会话都只能读网页：搜索、打开网页（Antigravity 只能搜索）。它不碰这台 Mac 上的文件，不运行命令，不用那个 CLI 的扩展或插件，也不启动别的 agent；MCP 服务器只用设置 →「AI」→「模型和连接」→「MCP 服务器」里勾上的那些的只读工具。问题里有不是你打的文字（选中的文字、截图的文字、网页）时，只能打开你自己打的网址，一个都没打就没有网页工具。用 ⌘⏎ 在终端里接着聊时，就是你自己设置的那个 CLI：一个普通的交互式会话，用你自己的规则、权限提示、工具和 MCP 服务器。

## Privacy: what is sent / 隐私：什么会发出去
Typing stays on the Mac. Text goes out only with the action key on an AI command (to your AI provider), or with Autocomplete on (a chat's last messages too). Autocomplete's goes to AllInOneIME Cloud. Settings → Privacy: Hide sensitive information before sending replaces emails, numbers, keys and your Words to hide with placeholders such as [EMAIL_1] and puts them back in the results; Apps without AI send nothing to the AI; Learned… lists what was learned, with Forget. Recent questions stay on this Mac (Settings → Commands → AI commands). A question about AllInOneIME also sends a few excerpts of this guide, never your settings or keys.

打字只在这台 Mac 上。只有在 AI 命令上按执行键（发给你的 AI 服务），或开了续写（聊天里最近的消息也发），文字才发出去；续写的发给 AllInOneIME 云。设置 →「隐私」：「发送前隐藏敏感信息」把邮箱、号码、密钥和「要隐藏的词」换成 [EMAIL_1] 这样的占位符，结果里再换回来；「不用 AI 的 App」里什么都不发给 AI；「学到的内容…」列出学到的东西，可以忘掉。最近的问题只存在本机（设置 →「命令」→「AI 命令」）。问 AllInOneIME 本身的问题时，还会带上这份指南的几段，不含你的设置或密钥。

## @agent and @note settings / @agent 和 @note 的设置
Settings → Commands → Hand to agent → Settings…: @agent hands it to Claude Code (default), Gemini CLI, Kiro CLI or your own command; On this Mac shows if it isn't installed. Claude Code runs in the background and notifies me (default): @tasks lists it, the notification leads back to where you asked (see @agent results and @tasks). @ reads the window in front and the Chrome page (Settings → Privacy): in Chrome @agent and @reply also send the page, never a password field; needs Accessibility. Notes (@note) → Save to: Notes (folder "AllInOneIME"), Notion or a Folder (Obsidian or any) of Markdown files.

设置 →「命令」→「交给 Agent」→「设置…」：「@agent 交给」Claude Code（默认）、Gemini CLI、Kiro CLI 或你自己的命令；没装时「在这台 Mac 上」会提示。「Claude Code 在后台运行，做完通知我」（默认开）：@tasks 能看到，点通知回到交代它的地方（见「@agent 的结果」）。「@ 读眼前的窗口和 Chrome 的网页」（设置 →「隐私」）：在 Chrome 里 @agent 和 @reply 还会带上网页，不读密码框，需要辅助功能。「笔记（@note）」→「存到」：备忘录（「AllInOneIME」文件夹）、Notion 或 Markdown 文件夹（Obsidian 等）。

## @agent results and @tasks / @agent 的结果和 @tasks
When Claude Code is done in the background, the result comes back to where you asked. In a Slack message box it goes into that box, only while the box is empty; you read it and send it yourself (over 4,000 characters, or a day after you asked, you get only a notification). In other apps, click the notification or the finished task in the menu bar panel (or ⏎ on it in @tasks): the result shows beside the caret; ⏎ puts it in, Esc closes it. Ask for a text and only that text comes back. Right-click a task in the panel to open it in Terminal; one that stopped at a prompt, such as a permission, opens there.

Claude Code 在后台做完后，结果回到你交代它的地方。在 Slack 的消息框里交代的，框空着时放回那个框，由你看过再自己发送（超过 4,000 字或交代后过了一天，只发通知）。在别的 App 里，点通知或菜单栏面板里做完的任务（或在 @tasks 里按 ⏎）就回到原处，结果显示在光标旁：⏎ 放进去，Esc 收起。要一段文字，回来的就只有那段文字。想在终端里打开，在面板里右键点那条任务；停在权限等提示上的任务也在终端里打开。

## Your own commands / 自己的命令（自定义命令）
Settings → Commands → Add Command… (Custom @ Commands, `customCommands` in the config): a Name, a Description, an Icon (SF Symbol, emoji or Default), a Color and What it does: an AI instruction (to your provider), a program (Command; Standard input), a program in Terminal, a web page (Address), Insert text (a snippet), or suggestions from a program (Prefix; Look up as you type, `query`; Look up from character; Refresh). Test run: a Sample input, run once, nothing inserted; an AI instruction asks first. Type English letters (for code and paths). Programs run on your Mac, never in password fields: add only ones you trust. Start from an Example → @py runs Python (python3).

设置 →「命令」→「添加命令…」：「名字」「说明」「图标」（SF Symbols、表情或默认）「颜色」和「做什么」：「AI 指令」（发给 AI 服务）、程序（「命令」，可选「标准输入」）、终端里的程序、网页（「网址」）、「插入文字」，或程序给的建议（「前缀」「边打边查」「从第几个字开始查」「刷新」）。「试运行」：用「样例输入」运行一次，不上屏，AI 指令先问你。「用英文字母输入（写代码、路径时）」。程序在 Mac 上运行，密码框里不运行：只加信得过的。「从例子开始」→ @py：运行 Python（python3）。

## Plugins and script extensions / 插件和脚本扩展
Settings → Commands. Can be removed: installed plugins (each adds an @ command or suggestions), your own commands, @translate and @improve: point at one, click the red trash can, confirm. Built in, can't be removed: the rest. Available: Install from the Plugin Library, @imessage too. Your own plugins go in ~/.config/allinoneime/plugins/. Script extensions: Raycast-style scripts that run as @ commands. Folders and sources: Open Plugins Folder, Refresh, Find Raycast scripts automatically, Add Folder… (~/.config/allinoneime/extensions by default), and Add from Link…: a Git repository, reviewed before it's added, updated when you choose.

设置 →「命令」。「可以移除」：装了的插件（加 @ 命令或建议）、自己的命令、@translate 和 @improve，鼠标移上去点红色垃圾桶，再确认。「自带，不能移除」：其他自带命令。「可以安装」：插件库里的，包括 @imessage。自己写的插件放在 ~/.config/allinoneime/plugins/。「脚本扩展」：Raycast 风格的脚本，作为 @ 命令运行。「文件夹和来源」：「打开插件文件夹」「刷新」「自动查找 Raycast 脚本」「添加文件夹…」（默认 ~/.config/allinoneime/extensions）、「从链接添加…」：Git 仓库，添加前先审查，你决定什么时候更新。

## Per-app settings / 按 App 设置
Everything works the same way in every app. An app has two settings of its own (Per-App Settings, `appProfiles` in the config): what a suggestion row inserts there, or Off (Settings → Commands → Scripts, Sources and Suggestions → In these apps), and No AI (Settings → Privacy → Apps without AI). The input menu's This App has both for the app you're typing in. Where an app starts is learned (see Input languages). Previous per-app settings (Settings → General, shown only while an app has one) lists what an earlier version set for an app, with Remove.

每个 App 里用法都一样。一个 App 只有两项自己的设置（「按 App 设置」，配置里的 `appProfiles`）：建议行在那里插入什么，或「关闭」（设置 →「命令」→「脚本、来源和建议」→「在这些 App 里」），以及不用 AI（设置 →「隐私」→「不用 AI 的 App」）。输入法菜单里的「这个 App」对你正在打字的 App 有这两项。App 从哪个输入开始是学来的（见「输入语言」）。「以前的按 App 设置」（设置 →「通用」，有才显示）列出旧版本给 App 设的，可以「移除」。

## This week's stats (@stats) / 本周统计（@stats）
Settings → General → This Week shows this week (Monday–Sunday): commands run (vs. last week), days and apps, characters typed, the top 5 commands, yours/built-in/plugins, how many with AI, clipboard history pastes. Last Week: the week before. Copy Image, Save as Image…: a picture to share; "Hide my command names in the image" shows yours as "My command 1". @stats: ⏎ opens it, ⌘C copies the picture; also in the menu bar panel. Counts and command names only, never what you type (characters: a number a day; none in password fields); yours lose their names if deleted or renamed. Kept 8 weeks on this Mac, never synced or sent; Learned… → Forget All deletes them.

设置 →「通用」→「本周」显示这周（周一到周日）用了几次指令、比上周同期多还是少、几天和几个 App、打了多少字、最常用的 5 个指令、来自我的命令/内置/插件、几次用到 AI、剪贴板历史粘贴几次。「上周」看上一周。「复制图片」「存为图片…」生成分享的图；「复制时隐藏我的命令名」让你的命令显示成「我的命令 1」。@stats：⏎ 打开这一页，⌘C 复制图片。菜单栏面板里也有。只记次数和命令名，不记你打的字（打的字每天一个数；密码框里不算）；自己的命令删掉或改名后不留名字。在这台 Mac 上留 8 周，不同步，不上传；「隐私」→「学到的内容…」→「全部忘掉」会删掉。

## Menu bar, interface language and iCloud sync / 菜单栏、界面语言和 iCloud 同步
Settings → General: Show in Menu Bar: the icon whose panel lists your notes, reminders, Claude tasks and the Autocomplete switch. Interface language: the system's, or one you pick. Sync through iCloud (off by default): your settings, custom commands and learned words, the same on all your Macs, through your own iCloud Drive only; hidden words and recent questions only if you turn them on; its ⋯ menu has Sync Now and Remove from iCloud… (all of it). Settings → General → Advanced: Action key, Type results out, Previous per-app settings, Config file and Rime user folder (Open). The selected text is used except in apps learned to fail.

设置 →「通用」：「在菜单栏显示图标」：点图标下拉出笔记、提醒、Claude 任务和续写开关。「界面语言」：跟随系统或自选。「通过 iCloud 同步」（默认关）：设置、自定义命令和学到的词在你所有的 Mac 上都一样，只经过你自己的 iCloud 云盘；隐藏的词和最近的问题要你打开才同步；⋯ 菜单里有「立即同步」和「从 iCloud 移除…」（全部移除）。设置 →「通用」→「高级」：「执行键」「逐字上屏」「以前的按 App 设置」「配置文件」和「Rime 用户目录」（「打开」）。选中的文字照常使用，学到放不回去的 App 除外。

## Lock the keyboard to clean it (@lockkeyboard) / 锁住键盘来擦（@lockkeyboard）
To wipe the keyboard without typing: press the magic key, type "lock keyboard" or "clean keyboard" and ⏎ (the row is Lock Keyboard). Or click the keyboard at the top of the menu bar panel, or Lock Keyboard to Clean It in the input menu. No key does anything until you press and hold the lock in the middle of the screen with the mouse for 3 seconds. It also unlocks after 5 minutes and when the Mac sleeps or the screen locks. The power button still works. While an app waits for a password it can't lock, and says so. Needs Accessibility.

擦键盘又不想按出字：按魔法键，打「锁键盘」或「擦键盘」，选好字后按 ⏎（那一行叫「锁住键盘」）。也可以点菜单栏面板顶上的键盘图标，或输入法菜单里的「锁住键盘（擦键盘用）」。锁住后按什么键都没反应，用鼠标按住屏幕正中的锁 3 秒解锁。满 5 分钟、电脑睡眠或锁屏时也会解锁。电源键不受影响。有 App 在等你输入密码时锁不住，会告诉你。需要「辅助功能」权限。

## Updates / 更新
Settings → General → Software Update: Check for updates automatically (daily, on by default) and Check for Updates. Install updates automatically (on by default): after 10 minutes without typing, nothing open or running, a new version installs and restarts the input method; you're told once, a day ahead. Off: only when you click Update to X. Get beta updates (off): new versions early. Notify me when a new version is out: at once, after 3 days, then weekly; Don't Show Again turns it off. Your data is kept; a failed update rolls back. It sends nothing you typed, only a random install ID made on this Mac (never synced) to count installs. Send an anonymous install ID with the daily update check (same page): off deletes it.

设置 →「通用」→「软件更新」：「自动检查更新」（每天一次，默认开）和「检查更新」。「自动安装更新」（默认开）：10 分钟没打字、没有打开或正在运行的东西时自己安装；第一次会提前一天告诉你。关掉后，点「更新到 X」才装。「有新版本时通知我」：发现时、3 天后、之后每周；「不再提示」关掉。「接收 beta 更新」（默认关）：先用上新版本。数据都保留，失败会退回原版本。检查更新不发送你打的字，只带一个随机的匿名安装 ID（不同步），用来统计安装数。同一页的「每日检查更新时附带匿名安装 ID」：关掉就删掉它。

## Troubleshooting / 排查问题
Settings → General → Something wrong? → Check checks this Mac and offers fixes; describe a problem there and the AI can look at it too. Report an Issue… (General, the input menu, or @reportissue) drafts a report and sends it to us when you confirm; no GitHub account needed. Not under English in Input Sources: log out and in, then add it. A panel's keys reach the app: allow Accessibility. ⌥Space taken by Alfred or Raycast: pick Tap ⌥ as the action key. In terminals ⌘V pastes into a command only with Accessibility allowed; ⌃V always does. Selected text misbehaves in an app: turn off Use the selected text. In password fields (secure input) keys go in as typed and nothing goes to the AI.

设置 →「通用」→「哪里不对？」→「检查」查一遍这台 Mac 上的设置并给出修复；也可以在那里描述问题让 AI 帮你看。「报告问题…」（「通用」、输入法菜单或 @reportissue）写好报告，你确认后发给我们，不用 GitHub 账号。「英语」下没有它：注销再登录后添加。面板的按键漏给了 App：允许辅助功能。⌥空格 被 Alfred 或 Raycast 占用：执行键选单按 ⌥。终端里 ⌘V 要允许辅助功能才贴进命令；⌃V 总是可以。选中文字时某个 App 不正常：关掉「使用选中的文字」。密码框（安全输入）里按键原样输入，什么都不发给 AI。
