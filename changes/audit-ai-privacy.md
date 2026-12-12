---
section: Fixed
---

## en

- Writing commands routed through a CLI session (`@improve`, `@translate`, `@reply`) now use an isolated redaction
  table so secrets hidden in an unrelated `@question` session can never be restored into another app.
- Custom redaction words containing `&`, `<`, `>` or `"` (such as `AT&T` or `R&D`) are now hidden even inside
  XML-escaped prompt context layers (`@reply`, screenshots, pages) and restored unescaped.
- Antigravity's offline `PreToolUse` hook now denies `search_web` when web tools are off for untrusted input.
- MCP tool discovery redirects no longer follow HTTPS-to-HTTP downgrades or cross-port redirects with auth headers,
  and Amazon Bedrock streaming requests refuse HTTP redirects.

## zh-CN

- 经由 CLI 会话执行的写作命令（`@improve`、`@translate`、`@reply`）改为使用独立脱敏表，避免无关 `@question`
  会话里隐藏的敏感信息被还原到其他应用的输入框。
- 包含 `&`、`<`、`>` 或 `"` 的自定义脱敏词（如 `AT&T`、`R&D`）在经过 XML 转义的上下文（`@reply`、截图、网页）里也能被正确隐藏并按原文还原。
- Antigravity 离线模式的 `PreToolUse` 钩子现已禁止 `search_web`，防止不可信输入场景下联网外泄。
- MCP 工具列表请求的重定向不再允许 HTTPS 降级为 HTTP 或跨端口透传鉴权头，Amazon Bedrock 流式请求也已禁止 HTTP 重定向。
