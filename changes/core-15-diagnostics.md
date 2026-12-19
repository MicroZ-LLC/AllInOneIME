---
section: Fixed
---

## en

- When an AI service, Notion or AllInOneIME Cloud repeats your API key or sign-in token in an error, the notice, the log
  and the report of `@reportissue` show `***` in its place: however short the key, also when the service writes it
  escaped or percent-encoded, or cuts it off partway.
- The log and the report of `@reportissue` name an AI or Notion error only by a code the service documents (such as
  `rate_limit_error`). Any other text a service sends back in an error, which can repeat what you typed, is written as
  "other", and the system log keeps an error's message private.
- An error that repeats an API key with the word "temperature" in it (such as a proxy's "Invalid API key") no longer
  makes AllInOneIME stop sending the temperature setting to that model.

## zh-CN

- AI 服务、Notion 或 AllInOneIME 云在错误里回显你的 API 密钥或登录令牌时，提示、日志和 `@reportissue` 的报告里用 `***`
  代替它：无论密钥多短，服务用转义或百分号编码写出它，或只写出一部分时也一样。
- 日志和 `@reportissue` 的报告只用服务自己公开的错误代码（例如 `rate_limit_error`）标明 AI 或 Notion 的错误。服务在错误里
  返回的其他文字（可能复述你打的字）一律记为「other」，系统日志里错误的说明也设为私密。
- 错误回显的 API 密钥里含有「temperature」一词时（例如代理返回的「Invalid API key」），AllInOneIME 不再因此停止向该模型发送
  温度设置。
