---
section: Added
---

## en

- The Chinese language pack updates itself: when the app starts and when it checks for its own updates, a newer
  Chinese pack made for this version is downloaded and installed in the background, checked as a download is, and
  pinyin goes on with it without a restart; nothing is shown meanwhile, and a pack you removed is never downloaded.
  Turning off Check for updates automatically (Settings → About) turns it off too. If it fails three times in a row (it
  tries again at most every six hours), Settings → Common says the Chinese language pack needs an update, with Download.
  It asks `https://languages.allinoneime.com/packs.json` for the signed list of packs and downloads the pack from its
  GitHub release, with no install ID; the pack's Lua scripts run in the input method (README's Privacy says what that
  means).

## zh-CN

- 中文语言包会自己更新：App 启动时和检查自己的更新时，有给这个版本用的新版中文语言包就在后台下载、像下载时一样核对后装上，
  拼音接着用，不用重启；这期间界面上什么都不显示，你移除了的语言包也不会下载。关掉「自动检查更新」（设置 →「关于」）也就关掉了它。
  连续三次没装上（最多每 6 小时试一次），设置 →「常用」会提示中文语言包需要更新，可以点「下载」。它向
  `https://languages.allinoneime.com/packs.json` 要签过名的语言包列表，从 GitHub release 下载语言包，不带安装 ID；语言包里的
  Lua 脚本在输入法里运行（README 的「隐私」一节说明这意味着什么）。
