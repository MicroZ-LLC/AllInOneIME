---
section: Fixed
---

## en

- Pressing a number key past the last candidate while a Text Replacements phrase is shown no longer inserts the
  wrong decremented digit.
- Updating a compact single-key `config.json` by removing its only key while adding another no longer writes invalid
  JSON with a leading comma.
- Reading an API key left in the login keychain while key sync is on no longer resurrects a key deleted during the
  prompt or uploads it after key sync is turned off.

## zh-CN

- 候选栏包含系统文本替换短语时，按超出候选数量的数字键不再把数字减 1 错打成前一个数字。
- 对紧凑写法的单键 `config.json` 同时删除原键并新增其他键时，不再写出带前导逗号的非法 JSON。
- 开启密钥同步后首次读取登录钥匙串中的旧 API 密钥期间，如果用户删除该密钥或关闭同步，不再把已删密钥复活回 iCloud 钥匙串。
