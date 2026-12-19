---
section: Fixed
---

## en

- Words to hide and API keys that AllInOneIME hides from the AI now stay hidden on every way out: `@agent` (with the web
  page it takes along), custom terminal commands, a conversation handed on to Claude Code, another agent or a web chat
  (with the selection, screenshot or window text it holds), and a follow-up in AllInOneIME's own Claude Code session.
  The notice says how many items were hidden.
- Autocomplete hides them on both sides of the cursor, also a phrase or key the cursor splits, phrases that overlap,
  and a key broken over two lines.
- A hidden phrase in a web page's address (written with `%20` or `+` between its words, or a Chinese word encoded) is
  hidden too, also in an address inside it, such as a sign-in page's return link.
- `@agent` in a web browser, and `@reply` with the web page, wait until AllInOneIME knows whether the field is a
  password field. In a password field nothing is sent, also when the page was read first.
- While the config file can't be read (for example while you edit it), `@agent`, custom terminal commands and handing
  a conversation on send nothing and say why; what you typed stays, and copying the conversation still works.

## zh-CN

- 要隐藏的词和 AllInOneIME 对 AI 隐藏的 API 密钥，现在从任何出口出去都保持隐藏：`@agent`（连同它带上的网页）、自定义终端命令、
  把对话转给 Claude Code、其他智能体或网页聊天（连同其中的选中文字、截图和窗口文字），以及在 AllInOneIME 自己的 Claude Code
  会话里接着问。提示里会说隐藏了几项。
- 自动补全会隐藏光标两侧的这些内容，被光标隔开的短语或密钥、互相重叠的短语、折成两行的密钥也一样。
- 网页地址里的隐藏短语（词之间写成 `%20` 或 `+`，或编码后的中文词）也会被隐藏，嵌在其中的地址（例如登录页的返回链接）里也一样。
- 网页里的 `@agent`，以及带网页的 `@reply`，会等 AllInOneIME 确认输入框是不是密码框后再发。在密码框里什么都不发，即使网页已经
  先读好了。
- 配置文件读不了的时候（例如你正在编辑它），`@agent`、自定义终端命令和转交对话什么都不发，并说明原因；你打的字还在，复制对话
  照常可用。
