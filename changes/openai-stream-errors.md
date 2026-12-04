---
section: Fixed
---

## en

- An OpenAI-compatible service that answers a streamed request with nothing, or with an error after the stream started
  but before any answer text, now gets the request again once without streaming, and that service and model are then
  asked without streaming until the app restarts: rewrites, translations and Test Connection work with it, and Test
  Connection says "(without streaming…)". Before, the answer was empty. An error such a service sends partway is shown
  with its status and detail instead of being skipped, and errors name the provider in use: Test Connection with the
  Claude API, Gemini or an OpenAI-compatible service no longer says "Couldn't read the Bedrock response: no result".

## zh-CN

- 兼容 OpenAI 的服务对流式请求什么都没回答，或者流式开始后、还没输出任何回答文字就返回错误时，现在会不用流式再发一次，之后直到 App
  重新启动都不用流式问这个服务和模型：改写、翻译和「测试连接」都能用，「测试连接」会注明「没有用流式」。以前结果是空的。这种服务
  中途返回的错误会显示状态码和详情，不再被跳过；错误里写的是正在用的服务：用 Claude API、Gemini 或兼容 OpenAI 的服务时，「测试连接」
  不再显示「Bedrock 响应无法解析：没有返回结果」。
