[← 返回 README](../../README.zh-CN.md)

# 发布新版本

发布流水线 [AllInOneIME-release](https://github.com/MicroZ-LLC/AllInOneIME-release) 从这里的一个提交构建、签名、公证并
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
   `symbols-…`）。同一个提交编两次，UUID 也不同，所以第二次点击前要核对代码是不是一样：
   对候选版三个 App（输入法、设置和安装程序）的可执行文件运行 `Scripts/code-hashes.py`，打印的哈希值要和各自 `.dSYM` 里的 `code.txt` 一样。把它打印的内容存成 `.dSYM`
   旁边的 `shipped-code.txt`，`Scripts/symbolicate.py` 才会接受公开那一版的崩溃报告；再把整个文件夹另存到能长期保留的地方。它签名的东西都固定在它的
   `pins.json` 里：描述文件、entitlements、App 里的二进制文件或磁盘映像上的文件有变化时，要先在那边开 pull request。
5. 第一次点击，大约 50 分钟以后，由所有者来：在 GitHub Mobile 上批准 `1-sign-rc`。流水线给两个 App、安装程序和磁盘映像签名、公证，
   再检查一遍。
6. 装上这个候选版本：在流水线的 checkout 里运行 `python3 tools/onscreen.py install <版本> --run <运行的 ID>`，做真机检查，把它
   打印的运行编号告诉所有者。第二次点击也由所有者来，试用以后，只批准这个编号的 `2-ship-to-all-users`。流水线随后发布 GitHub 的
   `v<版本>` release，这会在这里的发布提交上打上 `v<版本>` 标签，带着发布说明、磁盘映像的 SHA-256 和签过名的更新清单。
7. 官网，要等那个任务成功以后（失败了就别动官网，怎么办看流水线的 README）：由启动发布的人分两次推到
   MicroZ-LLC/AllInOneIME-site，因为大陆连不上 GitHub。先放文件：在那里运行 `./add-release.sh <版本>`，把 release 的磁盘映像和
   更新包放到官网（放好以前，`/download` 去 GitHub）。等 `https://allinoneime.com/download/AllInOneIME-<版本>-update.zip`
   能下载了，再开一个 pull request，把 `update-v2.json` 和 `update-v2.json.sig` 放进 `public/`，清单里的 `url` 要写这个地址：0.7.9
   和更早的版本只从这个地址下载，不会自己从 GitHub 换到官网。流水线的清单现在写的还是 GitHub release，所以在它改好以前，要在有发布密钥的
   Mac 上用 `Scripts/build-update-manifest.swift` 另签一份（更新包、发布说明的地址和摘要都不变）。合并后自动部署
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
- `make update-manifest RELEASE_DOWNLOADS=https://allinoneime.com/download UPDATE_SUMMARY_EN="…" UPDATE_SUMMARY_ZH="…"`，用更新日志里的那两句摘要（分批发布再加 `UPDATE_SHARE=25`，即自己安装它的
  Mac 的百分比：以后换更大的数再运行一次就是扩大，不写就是所有人）：写出官网仓库 MicroZ-LLC/AllInOneIME-site 里的 `public/update-v2.json`
  （那个仓库检出在本仓库旁边的 `../AllInOneIME-site`，或 `SITE_DIR` 指定的位置）（版本、build 号和最低 macOS 从 App 里读，下载地址、大小、SHA-256、
  更新说明的地址和摘要），再用登录钥匙串里的密钥（`allinoneime-releases-signing`，macOS 可能会问是否允许）签名成 `update-v2.json.sig`。
  两个文件先不要提交。
- 想先发 beta，就在同一条命令里加 `UPDATE_BETA=1`：写出的是 `update-beta.json` 和它的 `.sig`，只有打开了「接收 beta 更新」的 Mac 会读；
  GitHub 的 release 不要设成 “Latest”，下载链接指向的是它。用着没问题了，`make update-promote` 把这两个文件原样盖到 `update-v2.json` 和它的
  `.sig` 上：同一个包推给所有人，再把它的 GitHub release 设成 “Latest”。beta 有问题就发下一个，版本号要更高。
- GitHub 的 `v<版本>` release，先在发布提交上建成草稿：放进磁盘映像、它的 `.sha256` 和更新压缩包，发布说明用 `build/release-notes.md`，最后加上
  磁盘映像的 SHA-256 那一行。发布它就会打上标签，要由所有者来做（这个仓库里只有管理员和流水线的 App 能打标签）；发布以后里面的东西就不能再改，
  所以文件要先放齐。如果改在 MicroZ-LLC/AllInOneIME-releases 发布，`make update-manifest` 要加上
  `RELEASE_REPOSITORY=MicroZ-LLC/AllInOneIME-releases`。
- 文件能下载以后，在官网仓库运行 `./add-release.sh <版本>`（见第 7 步），只提交它改的（`worker.js` 和 `public/packs/`），推到 `main`。
  从官网也能下载更新包了，再提交 `make update-manifest` 写出的清单（`update-v2.json`，beta 则是
  `update-beta.json`）和它的 `.sig` 并推送；每次推送都会自动部署。然后是第 8 到 10 步。
