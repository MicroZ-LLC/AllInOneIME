[← 返回 README](../../README.zh-CN.md)

# 配置 AI：各种服务

翻译和改写发给你在设置 →「AI」里选的服务。新装默认是 AllInOneIME 云：登录就行，每天 200 次免费。续写不跟着这个选择走：不管你在这里选什么，它总是用 AllInOneIME 云。它默认关闭，要登录 AllInOneIME，有自己的每日额度，不占用这些次数。支持 Apple Intelligence 的 Mac 也可以在本机运行 AI，不用账号（见下面的「本机的 Apple Intelligence」）。也可以用你自己的 AI 服务，费用记在你的账号上：AWS 账号里的 Amazon Bedrock、Claude API、Gemini 或兼容 OpenAI 的服务（见下面的「其他 AI 服务」）。

## Amazon Bedrock

1. 在 AWS 控制台开通 Bedrock，确认能用所选的模型。默认是 Claude Haiku 4.5，第一次用 Anthropic 模型要填一次用途说明。
   带地理前缀的模型 ID（`us.…`）发送时换成你所在区域的前缀（欧洲是 `eu.…`，东京是 `jp.…`；从不换成 `global.`），设置 → AI 会写出实际发送的 ID。
2. 用一个有 `bedrock:InvokeModelWithResponseStream` 权限的 AWS profile：`~/.aws/credentials` 里的固定密钥，或者能拿到临时凭证的
   profile（`credential_process`、角色、SSO；见下面的「AWS profile」）。
3. 打开「AllInOneIME 设置」，在聚焦搜索或「应用程序」里都能找到，也可以从菜单栏的输入法图标 → 设置… 打开。
   在「AI」页选好 profile、区域和模型，点「测试连接」。界面有简体中文、繁體中文、English、日本語、한국어、Deutsch、Français、Español 和 Português (Brasil)。默认（设置 →「更多设置」→「界面与同步」→「界面语言」里的「跟随系统」）跟随系统的首选语言（系统设置 → 通用 → 语言与地区）：用其中排在最前、App 带有的那一种，带地区的用它的语言（de-AT 用德语，es-MX 用西班牙语，fr-CA 用法语），zh-Hant、zh-TW 和 zh-HK 用繁体中文，别的中文用简体中文，葡萄牙的葡萄牙语也用巴西葡萄牙语（比英文好读），都没有时显示英文。也可以在那里直接选一种，每种都用它自己的语言写。
   设置窗口、候选框里的提示和输入法菜单都跟着它。
   设置打开时在「常用」；侧边栏顶上的搜索能找到任何设置，也能照你说的改设置（见[设置](settings.md#设置新)）。

<img src="../settings.png" width="420" alt="设置窗口">

### AWS profile

AWS CLI 不用问你就能用的 profile 都可以，来自 `~/.aws/config` 和 `~/.aws/credentials`（或者 shell 里 `AWS_CONFIG_FILE`、
`AWS_SHARED_CREDENTIALS_FILE` 指定的文件）。一个 profile 里按 AWS CLI 的顺序，用它有的第一种（同时有 `role_arn` 和密钥的 profile 算角色）：

| 种类 | profile 里写的 | 怎么刷新 |
| --- | --- | --- |
| 角色 | `role_arn` 加 `source_profile`（这里任何一种都行，也可以串起来；指向自己的 profile 用它自己的密钥）或 `credential_source = Environment`；`role_session_name`、`external_id`、`duration_seconds` | 到期前 5 分钟再调用 STS `AssumeRole`（在 profile 的 `region`，没有就 us-east-1） |
| SSO | `sso_account_id`、`sso_role_name` 加 `sso_session` 和它的 `[sso-session …]`（或者老的 `sso_start_url`、`sso_region`） | 到期前 5 分钟用缓存的登录再取一次 |
| 固定密钥 | `~/.aws/credentials` 里的 `aws_access_key_id`、`aws_secret_access_key`（还有 `aws_session_token`） | 每次请求都重新读 |
| `credential_process` | `credential_process = /usr/local/bin/my-creds --profile dev`（像 shell 命令一样拆开，但不经过 shell 运行；用登录 shell 的 PATH，在主目录里，最多 60 秒） | 在它给的 `Expiration` 前 5 分钟再运行；没有 `Expiration` 时，等 AWS 不接受了再运行 |
| 固定密钥 | `~/.aws/config` 里的同样几个密钥 | 每次请求都重新读 |

profile 是「default」（或者没选）时，和 AWS CLI 一样先用 shell 里的密钥：`AWS_ACCESS_KEY_ID`、`AWS_SECRET_ACCESS_KEY`、
`AWS_SESSION_TOKEN`。选了别的 profile 时从不用它们。shell 里的 `AWS_REGION`（或 `AWS_DEFAULT_REGION`）和 AWS CLI 一样优先于
profile 的 `region`；设置里填的「区域」又优先于这两者。

- **自动：** 会过期的凭证只放在内存里（从不写到磁盘），到期前 5 分钟重新取；剩不到 10 分钟时，请求先用现有的，同时在后台取新的，
  打字不用等。同时来的请求只等同一次刷新。Bedrock 回答凭证过期（`ExpiredTokenException` 等）时，重新取一次凭证，请求再发一次。
- **SSO：** AllInOneIME 用 AWS CLI 存在 `~/.aws/sso/cache` 里的登录（只读不写），没法替你登录，因为那要用浏览器。登录过期时，
  候选框里会说「SSO 登录已过期：运行 aws sso login --profile X」：在终端里运行它（设置里有「复制命令」和「在终端里打开」，
  「排查问题」也可以把命令复制下来），登录好后 AllInOneIME 自己会用上新的登录。
- **不支持：** `mfa_serial`（输入法没法问你要 MFA 验证码：请改用 `credential_process` 或 SSO，或者先用 AWS CLI 缓存好凭证）、
  `credential_source = Ec2InstanceMetadata` 或 `EcsContainer`（Mac 上没有），以及 web identity。
- **已知限制：** 从登录 shell 只取 PATH 和 AWS 文件的变量（`AWS_CONFIG_FILE`、`AWS_SHARED_CREDENTIALS_FILE`），`credential_process`
  也一样（不带 shell 里的其他环境变量）。AllInOneIME 不会续期 `sso_session` 的令牌（不用 AWS CLI 的 refresh token：SSO 缓存只读不写），
  所以缓存的令牌过期后要运行 `aws sso login`（平时用 AWS CLI 时它也会自己续期）。
- **设置 →「AI」** 列出每个 profile 和它的种类（「dev — 通过 base 的角色」），并说明选中的那个的凭证什么时候到期（「通过 base 的角色：
  凭证 15:30 到期」「SSO（登录有效至 18:00）」）或者该怎么做。「测试连接」会顺着整条链重新取凭证；「排查问题」的检查也会报告同样的内容。
- 只有请求或「测试连接」需要凭证时，才会运行程序、向 AWS 要凭证（`sts.<区域>.amazonaws.com`、`portal.sso.<区域>.amazonaws.com`）：
  列出 profile 时不会，「排查问题」的检查也不会。

## 其他 AI 服务：Claude API、Gemini、兼容 OpenAI 的服务

不用 AWS 也可以：在设置 →「AI」里点「更换 ▾」，在卡片里选一个，粘贴 API key 点「保存」，再点「测试连接」。你自己的 key 是给命令用的：续写（默认关闭）从不用它，总是用 AllInOneIME 云。

| 服务 | 默认模型 | API key |
|---|---|---|
| Claude API | `claude-haiku-5-5`（最快最便宜；也可选 Sonnet 5.5、Opus 5.5，更用心但更慢更贵） | [Claude Console](https://platform.claude.com) |
| Gemini API | `gemini-3.8-flash` | Google AI Studio |
| 兼容 OpenAI 的服务 | OpenAI 的 `gpt-6-luna`（也可选 `gpt-5.4-mini`）；「常用服务…」里有 DeepSeek、通义千问、Kimi、智谱 GLM、硅基流动、OpenRouter、本机 Ollama，选了会填好 Base URL，再填它的模型 | 那个服务的 key；Base URL 填它的地址，比如 `https://api.deepseek.com/v1`，本机 Ollama 填 `http://localhost:11434/v1` |

- API key 存在登录钥匙串里，不写进配置文件；在「通过 iCloud 同步」里打开「API 密钥和密码」的话，改存在 iCloud 钥匙串里，`allinoneime-cli` 和 0.6.5 以前的版本读不到。钥匙串里没有时，也会用 shell 里设的 `ANTHROPIC_API_KEY`、`GEMINI_API_KEY`（或 `GOOGLE_API_KEY`）、`OPENAI_API_KEY`，但只发给它们自己的服务（api.anthropic.com、generativelanguage.googleapis.com、api.openai.com）和这台 Mac 上的服务器（localhost）：Base URL 换成别的服务（DeepSeek、中转）时，在设置里为它保存 key。
- API key 那一行直接写有没有 key：「✓ 已保存 · 结尾 a1b2」（最后 4 位，存 key 时一起记下，显示时不用读 key 本身），旁边是「替换…」「移除…」；用 shell 里的写「✓ 来自 $OPENAI_API_KEY」；没有就写「还没有 API key」，直接给出粘贴框。
- 「思考」在 Claude API 和 Gemini 上默认是 low（兼容 OpenAI 的服务默认不设置）：输入法每句话都在等，思考越少越快。模型不支持这个参数时，在配置里它的服务下写 `"effort": ""`（不发）；设置里只在它不是默认值时才显示「思考」，带「恢复默认」。
- 选 Claude Opus 5.5、Sonnet 5.5 时会带上 Claude API 的拒答兜底（`fallbacks: "default"`）：安全分类器拒绝时，服务端自动换一个模型重试。
- 配置文件里对应 `provider`（`"bedrock"`、`"anthropic"`、`"gemini"`、`"openai"`），以及 `anthropic`、`gemini`、`openai` 各自的 `model`、`baseURL`、`effort`、`temperature`（不填就用默认值）。
- 模型不接受 temperature 时（推理模型，或不能和 top_p 一起设的模型），会去掉它再发一次，之后就不再发给这个模型；Amazon Bedrock 也一样。哪些模型记在 `~/Library/Caches/AllInOneIME/unsupported-temperature.json` 里（只有服务和模型的名字）；设置 →「AI」里会写有几个（「不发 temperature 的模型」），点「忘掉」就会重新发。别的模型照样用你设的值；Gemini 和 AllInOneIME Cloud 不变。
- 兼容 OpenAI 的服务对流式请求什么都没回答，或者流式开始后、还没输出任何回答文字就返回错误（不是 401、429 这类 HTTP 错误）时，会不用流式再发一次。流里什么都没有，或者错误不是流里的 `data:` 事件（不能流式的服务），而不用流式的这次有回答的话，这个服务和模型之后都不用流式，直到 App 重新启动（只记在内存里，不写到磁盘上），「测试连接」也会注明「没有用流式」；流里的错误事件（`data: {"error": …}`）多半是一时的，下一次请求仍然用流式。已经开始输出的回答不会重发。这种错误会显示状态码和详情，前面是正在用的服务的名字。对流式请求直接回一整段 JSON 回答（`Content-Type: application/json`）的，读作回答。

## 本机的 Apple Intelligence（macOS 26）

Mac 支持 Apple Intelligence（Apple 芯片、macOS 26 或更新，并在 系统设置 → Apple 智能与 Siri 里打开了）时，在设置 →「AI」里选「Apple 本机」：不用 key，不花钱，用命令发给它的字不离开这台 Mac。续写不同：它从不用这个模型。续写默认关闭；打开以后，每次停顿会把光标附近的文字发给 AllInOneIME 云（见[续写](input.md#续写beta新)）。用的是 macOS 自带的模型（Foundation Models 框架），指令和回答格式和其他服务一样，但只带和这句话同一种语言的示例（小模型容易照着示例的语言回答）。

- 模型较小：上下文约 4K tokens（macOS 27 上 8K），太长的段落可能放不下；支持的语言也少一些（英文、中文、日文、韩文、法文、德文、西班牙文等，不支持印地语）。遇到这两种情况会直接说明。效果不如云端模型，`@question` 回答事实和代码问题常常出错。
- 用不了时，它在列表里是灰的，后面写着原因（这台 Mac 不支持、未打开、模型还没准备好），设置里有按钮打开 系统设置 → Apple 智能与 Siri。macOS 26 以前不显示。
- 写 AI 命令时（打完或选了命令名，或命令列表里高亮的是 AI 命令）和打开边打边译时就把模型载入，最多一分钟一次，按 ⏎ 时不用等它（停一会儿后约半秒）。什么都不发。
- 输出 tokens、temperature、超时都对它有效（`maxTokens`、`temperature`、`timeoutSeconds`；不是默认值时设置里才显示）。配置文件里是 `"provider": "apple"`。

## 隐藏敏感信息（新）

设置 →「更多设置」→「隐私」→「发送前隐藏敏感信息」（0.7.6 起新安装默认开；之前装的保持原来的设置，没打开过就还是关）：请求发给 AI 之前，在你的文字里找到的内容先在本机换成 `[EMAIL_1]` 这样的占位符
（同一个值用同一个占位符），结果在显示和上屏前换回真实内容。候选框里说一句「已对 AI 隐藏 2 项」。开关打开时每一类都隐藏；配置里设成 `false` 的那一类不隐藏，
设置里会显示出来，带「恢复默认」：

| 类别 | 比如 | 配置里 |
| --- | --- | --- |
| 邮箱地址 | `bob@example.com` | `emails` |
| 电话号码 | `+1 (555) 123-4567`、`138 0013 8000` | `phones` |
| 银行卡号（做 Luhn 校验） | `4111 1111 1111 1111` | `cards` |
| API 密钥和令牌 | `sk-`、`ghp_` 这类已知前缀，长串随机字符 | `keys` |
| IP 地址 | `203.0.113.42`、`2001:db8::1` | `ips` |
| 你自己加的词，不分大小写 | 项目代号（比如 `Project Atlas`）、名字 | `customWords` |

- 用于 `@improve`、`@translate`、`@question`、你的 prompt 命令和 prompt 插件，以及修改它们的结果（用同样的占位符），所有 AI 服务都一样，
  包括 AllInOneIME 云和 Apple Intelligence。黑话库里含要隐藏内容的词条不发。
- 它能认出有固定格式的内容；认不出人名和地址，这些请加到自己的词里。`@agent`、从网站取数据（`@stock`）或打开网站（`@x`）的插件和脚本扩展照原样发送文字。详见「隐私」。
- 配置文件里是 `"redaction": {"enabled": true, "customWords": ["Project Atlas"]}`。
