---
section: Fixed
---

## en

- With suggestion rows showing, a key you type counts once in Slack and other apps: typing `CR-` after `CR` no longer
  asks the plugin for `CR--`, and the row you pick then goes in instead of nothing. Two quick presses of the same key
  (`--`) are still two.
- A suggestion row that can't put anything in says why in the log, never just "a row put in (0 characters)".
- An extension source's own daily check that fails (an ssh source without a key loaded: "Permission denied") is no
  longer logged as an error; its row in Settings still shows it, and Check Now still reports it.

## zh-CN

- 建议行显示时，在 Slack 等 App 里打的键只算一次：打了 `CR` 再打 `-`，不会再用 `CR--` 去问插件，之后选的行能正常插入，而不是什么都没插。
  同一个键连按两下（`--`）仍是两下。
- 建议行插不进任何内容时，日志里会写明原因，不再只是「a row put in (0 characters)」。
- 扩展源每天自己做的检查失败时（ssh 源在后台没有可用的密钥：「Permission denied」）不再记成错误；设置里这个源那一行照样显示，
  「立即检查」照样报告。
