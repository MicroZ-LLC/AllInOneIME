[← 返回 README](../../README.zh-CN.md)

# 开发详情

```sh
make test         # 单元测试，加上用真实 Rime 引擎跑的测试（和 make strings-check）：就是 make test-mac
make test-mac     # Mac App 的测试，包括 Rime 的，以及固定版本的核心里要运行输入法的那些测试
make test-pack    # 从一个语言包库安装语言包，再用它打字（PACK_LIBRARY、PACK_KEY、PACK_ID）
make lint         # 每个改动都要过的静态检查：SwiftLint 和文件大小棘轮（只拦新问题）、make strings-check、核心的固定版本
make check        # 先 make lint 再 make test：CI 对每个 pull request 的要求
make strings      # 把新的界面文字加进 Resources/Localizable.xcstrings，不再用的标成 stale
make deps         # 下载编译和测试要用的东西，包括已经发布的中文语言包（给测试用）
make selftest     # 用模拟文本框驱动输入法：真实 Bedrock 调用
make realtest     # 在真实 App 的文本框里打字测试（需要屏幕已解锁，会占用前台约 1 分钟）
make screenshots  # 重新生成 docs/ 里的截图
make cli && .build/release/allinoneime-cli "我今天有点不舒服"   # 在终端里试 @improve 的几种说法（--prompt 换一段提示词）
make icon         # 从 Resources/AppIcon.png 重新生成 App 图标和菜单栏图标
make dmg          # 发布用的安装包 build/AllInOneIME-<版本>.dmg（通用版；需要签名用的 Developer ID 证书和描述文件 DIST_PROFILE，可以顺便公证），和应用内更新用的 build/AllInOneIME-<版本>-update.zip
make release-parts PARTS_DIR=<新文件夹>   # 发布流水线要构建、签名、发布的东西：两个 App、不带它们的安装程序和磁盘映像上的其他文件，ad hoc 签名（先 `swift package resolve`；用完把文件夹删掉）
make app PROFILE=<描述文件> SIGN_IDENTITY=<它列出的证书>   # 带钥匙串权限的版本：可以经过 iCloud 钥匙串同步密钥
make update-test  # 应用内更新的端到端测试：临时的安装目录、127.0.0.1 上的测试服务器、测试密钥（不碰装好的 App）
```

`make selftest` 和 `make realtest` 不受你的设置影响。自测用它自己的配置（Amazon Bedrock，AWS profile 和区域取自你的配置，其余都是默认值）；真实 App 测试运行时把服务商设成 Bedrock，结束后换回你的。当时测不了的会跳过，不算失败：没有这个 profile 的 Bedrock 密钥时的在线检查，安全输入开着时（正在输密码）要打字的检查，本机端侧模型用不了时 Apple Intelligence 的检查，以及没给 `ELECTRON_HARNESS` 时 Electron 测试窗口的检查；屏幕锁着时自测立刻结束。结尾列出通过、失败和跳过的数目和每类跳过的原因，退出码说明结果：0（PASSED）所有检查都跑了而且都通过；1（FAILED）有检查失败；2 没有失败，但有检查跳过了或没法跑（INCOMPLETE；什么打字的都没跑时是 SKIPPED；屏幕锁着时开始的真实 App 测试是 BLOCKED）。2 不算通过：`make selftest` 和 `make realtest` 遇到它也会失败。自测的 `--…-only` 子集退出码一样；最后一行是给脚本读的同样结果：`SELFTEST-RESULT {"passed":N,"failed":N,"skipped":N,"status":"pass|fail|incomplete"}`。

真实 App 的文本框怎么回答输入法可以录下来，再做成宿主测试（核心的 [Tests/HostScenarios](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Tests/HostScenarios)）的宿主配置或场景：启动输入法时设好
`ALLINONEIME_IMK_RECORD`（`launchctl setenv ALLINONEIME_IMK_RECORD 1`，然后 `killall AllInOneIME`；停止就 `launchctl
unsetenv` 再同样重启），它对文本框的每次调用（IMK 的）、文本框的回答和当时的按键都写进
`~/Library/Logs/AllInOneIME/imk-recording.jsonl`（或用绝对路径代替 `1`），每行一个 JSON 对象，到 50 MB 为止。你打的字不会在里面，
只有长度。录下的只留在这台 Mac 上，也没有设置能打开它。

App 里不带调试符号，体积能小大约三分之一：`make app` 把符号移到 `build/symbols`（每个 App 一个 `.dSYM`），`make dmg` 和
`make release-parts` 还会把它们打成 `build/AllInOneIME-<版本>-symbols.zip`。每个发出去的版本都要把这个文件存好：重新编译一次，哪怕是同一个提交，也不一定对得上。这样的版本，日志、
反馈问题里的 “Recent problems” 和 macOS 的崩溃报告只会写出 App 自己的函数在什么位置，例如 `offset:0x1a2b3c`；
`Scripts/symbolicate.py <符号文件夹> <文件>` 会把函数名、文件和行号补回去（Intel Mac 上来的文字加 `--arch x86_64`；别的版本的崩溃报告它会拒绝，除非那个文件夹里的 `shipped-code.txt` 说明它的代码和这份符号的完全一样，见 [releasing.md](releasing.md)）。

界面文字写成 `tr("中文", "English")`：简体中文和英文来自代码，别的语言来自 String Catalog：核心的文字在核心仓库的
[Resources/Localizable.xcstrings](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Resources/Localizable.xcstrings)（由那边自己的 `make strings` 维护），App 自己的在 `Resources/Localizable.xcstrings`（Makefile 把两个合在一起，用 Xcode 的
`xcstringstool` 编译进每个 App），以英文（插值写成 `%@`）为 key。加了或改了文字后运行 `make strings`（否则 `make test` 不通过；自测 `*SelfTest.swift` 里的文字不拿去翻译）。同一句英文有两种意思时（`make strings` 会列出来，`make strings-check` 会不通过），给其中一个单独的
key，用点分隔、写明用在哪里或怎么用：`tr("删除", "Remove", key: "remove.delete")`；catalog 里这个 key 的英文就是这句英文。加一种
语言，就是在 catalog 里加它的一列：审过的译文每种语言一个 JSON 文件（`"core\t<key>"` 或 `"app\t<key>"` → 译文），用
`Scripts/import-translations.py <文件夹> --core <核心仓库的一份 clone>` 合进去；它从不改英文，占位符和 key 对不上的译文不收。核心里的文字也用界面语言的代码，用同一个查找表（`InterfaceText.lookup`，由各个 App 设置：macOS 上是它的
`.lproj`；别的平台用 `StringCatalog` 读 catalog 里的表）。

代码结构：这个仓库是 macOS App；各平台共用的核心是一个独立的 Swift 包，在自己的仓库 [AllInOneIME-Core](https://github.com/MicroZ-LLC/AllInOneIME-Core) 里（能单独在 macOS、Linux 和 Windows 上编译和测试：那边的 `make check`），有自己的 pull request 和 Quality gate。这里的 `Package.swift` 把它固定在一个提交上（`coreRevision`，核心 `release-<版本>` 上的提交；合并到 `mainline` 时要是那边打了 `v<版本>` 标签的那个），SwiftPM 把它 checkout 到 `.build/checkouts/AllInOneIME-Core`（`Scripts/core-dir.sh` 会打印位置）。要在核心的改动上构建：`swift package edit allinoneime-core --path <你的核心 clone>`（`swift package unedit allinoneime-core` 结束）；两个仓库都要改时，先开核心的 pull request，再在这里开一个固定到它的 head 的（核心那个合并之前，`make lint` 的 `core-pin` 不通过；分支名不是 `<版本>/<名字>` 或 `release-<版本>` 时它认不出是哪个版本，要自己说：`make lint LINT_BASE=origin/release-<版本>`）。Windows App 目前暂停开发，在单独的仓库 MicroZ-LLC/AllInOneIME-Windows 里，基于核心的标签。

- 核心的 [`Sources/AllInOneIMECore`](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Sources/AllInOneIMECore)：Bedrock 客户端、SigV4、提示词、两级输入状态机（含命令），不依赖 AppKit
- 核心的 [`Sources/AllInOneIMEText`](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Sources/AllInOneIMEText)：界面文字及其语言（`UIString`、`InterfaceText`、`InterfaceLanguage`，以及在没有 `.lproj` 的平台上直接读 catalog 的 `StringCatalog`）；设置启动器只链接它（`AllInOneIMECore` 重新导出它）
- 核心的 [`Sources/AllInOneIMEQuickJS`](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Sources/AllInOneIMEQuickJS)：QuickJS-ng（C 源码在它的 `Sources/CQuickJS`），没有 JavaScriptCore 的平台（Windows、Linux、Android）上插件和 `@js` 用的 JavaScript
- 核心的 [`Sources/AllInOneIMERime`](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Sources/AllInOneIMERime)：librime 封装
- 核心的 [`Sources/AllInOneIMECLI`](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Sources/AllInOneIMECLI)：命令行 `allinoneime-cli`（`make cli`），由各平台自己的 `main` 运行
- `Sources/AllInOneIMEMac`：只有 Mac 才有的部分（键盘布局、代码签名、Spotlight、AppleScript、更新的安装）和 `Platform.mac`
- `Sources/AllInOneIME`：InputMethodKit 输入法、候选框、设置窗口
- `Sources/AllInOneIMESettings`：「AllInOneIME 设置」启动器
- `Sources/AllInOneIMEInstaller`：DMG 里的「安装 AllInOneIME」：安装、更新和卸载

语言包有自己的库，和插件分开：仓库 [MicroZ-LLC/AllInOneIME-languages](https://github.com/MicroZ-LLC/AllInOneIME-languages)，
地址是 https://languages.allinoneime.com/ ，用自己的密钥签名。语言包在那里编译、测试和发布（做法见它的 README），这个仓库不编译语言包。
Makefile 固定一个已经发布的中文语言包（`PACK_VERSION`、`PACK_SHA256`），`make deps` 下载它给测试用；编译 App 用不到它。App 读
https://languages.allinoneime.com/packs.json ，先核对签名，再核对压缩包的大小和 SHA-256。要用本机的服务器试一个语言包（索引用测试密钥
签名）：`make test-pack`，或者
`AllInOneIME --install-pack zh-pinyin --library http://127.0.0.1:8765/ --key <测试公钥> --packs-dir <文件夹>`。

App 先用内置的公钥核对签名再读 update-v2.json，不会装不比现在新的版本，只通过 https 从 allinoneime.com 或本仓库的 GitHub release 下载
（GitHub 下不来的 release 文件改从 `https://allinoneime.com/download/<文件名>` 下载，前提是发版时把压缩包也放到了那里；发版流程现在还没有这一步）；
压缩包的大小和 SHA-256 都对上、两个 App 的 bundle ID、版本和代码签名都没问题、新输入法能启动，才会安装。之后输入法把活交给
自己的可执行文件（`--apply-update`）：它等输入法退出，像安装程序一样换 App（旧的先挪开，出错就放回去），再注册新的。

更新要不要自己安装，由核心的 `AutomaticUpdate.swift` 里的纯函数决定（分批比例、是否空闲、失败次数、提醒）；`AllInOneIMEMac`
里的 `AutomaticUpdater` 负责下载和安装，`Updates+Automatic.swift` 向它提供各项状态。清单里可选的 `share`（1 到 100）
是自己安装这个版本的 Mac 的百分比；没有它就是全部。`betaUpdates` 打开时，`Updater.latest(beta:)`（核心的
`UpdateChannels.swift`）还会读 update-beta.json，取两者中较新的；beta 的清单没有或坏了，不影响正式版更新。
比的是版本号，所以每个 beta 都要有自己的、比上一个高的版本号。

在本机试：`make update-test`，或者用 `Scripts/build-update-manifest.swift` 的 `--test-key`，再
`AllInOneIME --install-update --manifest-url http://127.0.0.1:<端口>/update-v2.json --key <测试公钥> --target-dir <目录>`。

从 0.7.2 起，Bundle ID 是 `com.allinoneime.inputmethod.AllInOneIME`，AllInOneIME 自己的系统身份（AllInOneIME 设置是
`com.allinoneime.settings`，钥匙串访问组是 `9SR8N3UD5Y.com.allinoneime.shared`）：macOS 按它记住已添加的输入法和给它的权限。
使用之前身份的最后两个版本 0.7.1 和 0.7.1.1 会把安装换到这个身份，把偏好设置和钥匙串项目带过来（通过它自己的更新，或者安装程序和
`make install` 调用的 `AllInOneIME --migrate-identity <新的 AllInOneIME.app>`）；这个版本依靠它做完这件事，只凭 bundle ID
不是自己的来认出另一个身份的安装（`Sources/AllInOneIMEMac/SystemIdentity.swift`）。输入法按 bundle ID 在 ~/Library/Input Methods 里找，
不管文件夹叫什么（`Updater.installedInputMethod`；安装程序、`make install`、更新程序和 AllInOneIME 设置都这样找）：0.7.1.1 和新安装把它放在
`AllInOneIME Input.app`，之前身份的版本从没用过这个路径，所以 macOS 马上把它的输入法记在它自己的 bundle ID 下（文字输入源按路径记输入法，
每个在跑的进程都记着它在那个路径读过的 bundle：0.7.1 把 0.7.2 放在之前身份的路径 `AllInOneIME.app`，那里可能一直被记在旧 bundle ID 下，
直到用户注销）。更新时保留它找到的文件夹。0.7.1 存在登录钥匙串里的密钥，作为交接项放在
这个版本的访问组里：输入法启动时把每个导入登录钥匙串，成为自己的项目（macOS 不会为此询问），再删掉交接项；0.7.1 的清理没删掉的，
列在 `~/Library/Application Support/AllInOneIME/identity-cleanup.json` 里，输入法启动时按里面列的标识删完，从不碰这个身份自己的东西
（`Sources/AllInOneIMEMac/IdentityHandover.swift`、`IdentityFinish.swift`）。新的输入法只能由用户自己添加（0.7.1 不会请求启用它）：
这个输入法的输入源还没启用时，AllInOneIME 打不了字，「通用」页最先列出这一步（系统设置 → 键盘 → 输入法 → + → 英语 → AllInOneIME，
带打开「键盘」设置的按钮；`Sources/AllInOneIME/InputSourceStep.swift`），App 回到前台、文本框启用它时再看一次；刚换过来时输入法会马上
打开「通用」页，先于其他任何页面。记录里之前的输入法已经不能用了，它那一项要等这个启用了才删。
换过来以后，输入法会说一次哪些权限要重新允许（「通用」页，带「排查问题」）。

## 参与开发

每个改动，不管是谁写的（人、Claude Code、Codex、Kiro 或 agent 流水线），都遵守 [AGENTS.md](../../AGENTS.md) 里的仓库规则
（Claude Code 通过 `CLAUDE.md` 读它），而且只能通过 pull request 进入 `mainline` 或 `release-*` 分支，并且通过同样的两项检查：

- **Quality gate**（`.github/workflows/quality.yml`）：`make lint`，以及在维护者的 Mac 上跑的 `make test`（`make test-mac`），
  包括固定版本的核心里要用到输入法或这台 Mac 的那些测试。pull request 只在它改的文件可能影响到测试时才跑
  （`Scripts/test-scope.sh`：只改 docs/ 的不用跑）；推到 `mainline` 或 `release-*` 时也跑，
  除非文件完全相同的 pull request 三天内已经在这台 Mac 上通过（`Scripts/tested-tree.sh`：合并的 pull request 与目标分支同步时就是这样）。改动涉及更新器、
  安装器、核心的固定版本或 App 的构建方式时，以及每次推到 `release-*` 时，GitHub 的 Mac 上还会跑更新器的端到端测试
  （`make update-test`，不联网）；同样的改动和推送，GitHub 的机器还会用发布流水线的 Xcode 构建一遍流水线要构建的东西
  （`make release-parts`），目前只给警告。推送之前先跑 `make check`。核心自己的测试在[它的仓库](https://github.com/MicroZ-LLC/AllInOneIME-Core)的 Quality gate
  里跑，以 macOS 的结果为准，Linux 和 Windows 也跑、暂时不作数（那边的 `make check`，或者 `Scripts/test.sh`，它在 Linux 上也能跑）。
- **review**（单独的工作流 `.github/workflows/review.yml`，在 Mac mini 上，用自己的 runner，与 mac-test 并行；pull request 新开、推送、
  重新打开或标为可审阅时跑，改正文或标签时不跑；草稿和 fork 不跑）：另一个模型（Codex CLI，没有时用 Claude Code；在那台 Mac 上只能读检出的仓库和系统自带的文件；另一个仓库的源码会放进检出的文件夹给它看：`Package.resolved` 锁定的 core，审 core 时则是 App 的同名分支）按 AGENTS.md
  独立审查改动，在 pull request 上留一条评论并设状态 `review`。只有高把握的正确性或隐私问题才会让它失败。同一个工作流也可以手动对某个
  pull request 再跑一次（先检查：未关闭、来自本仓库、不是草稿、目标是 `mainline` 或发布分支）。两者的检出脚本（以及 review 的 `review.py`）都取自目标分支，并固定在运行开始时该分支最新提交的 SHA 上（pull request 的目标分支只能是 `mainline` 或 `release-N.N`，其他名字一律拒绝；推送到受保护分支时用推送的那个提交）。目标分支上还没有 `Scripts/ci-checkout.sh` 时，会在日志里说明，并改用 actions/checkout 检出（不留令牌，完整历史）。review 的令牌（能评论、设状态）
  不会交给 pull request 自己的脚本；mac-test 按设计会运行 pull request 的 Makefile 和测试，但它的令牌只读。pull request 事件运行的是合并提交里的
  工作流文件，所以本仓库内改了 `review.yml` 的 pull request 跑的是它自己的版本，并带着 review 的令牌（review 也许会注意到这类改动，但没有保证）。必需的状态 `review` 还接受任何来源，能向本仓库推分支的人都可以设置它，比如用自己写的工作流。`review` 靠的是谁能向本仓库推送，而不是这个工作流文件；要堵上这一点，需要 GitHub 的设置（必需工作流，或把状态固定给某个 app），不在这个文件里。

`make lint` 用基线管住已有的代码：`.swiftlint.baseline.json`（当时的 SwiftLint 违规）和 `Scripts/oversized-files.txt`
（超过 400 行代码的文件，它们不能再变大）。新代码要符合规则，旧代码在改到时修好。修掉一些之后，`make lint-baseline`
把基线降下来；把基线调高的 pull request 在 CI 里不通过。来自 fork 的 pull request 不在维护者的 Mac 上跑：由读过它的
维护者推到这个仓库的分支上再检查。每周一，Health report 工作流更新置顶的「Code health report」issue：超限的文件、
基线、重复和没用到的代码，以及它们各自的变化；还有最近四周的检查里，在负载下失败、单独重跑又通过的测试（每个测试
job 都会记下它们的名字）。
