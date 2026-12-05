---
section: Fixed
---

## en

- An OpenAI-compatible service that answers a streamed request with nothing, or with an error after the stream started
  but before any answer text, now gets the request again once without streaming. Before, the answer was empty. When the
  stream had nothing in it, or the error wasn't one of its `data:` events (a service that can't stream), that service
  and model are then asked without streaming until the app restarts: rewrites, translations and Test Connection work
  with it, and Test Connection says "(without streaming…)". After an error event, likely a passing one, the next
  request streams again. A service that answers a streamed request with one whole JSON answer (`application/json`) has
  it read as the answer. An error such a service sends partway is shown with its status and detail instead of being
  skipped, and errors name the provider in use: Test Connection with the Claude API, Gemini or an OpenAI-compatible
  service no longer says "Couldn't read the Bedrock response: no result".

## zh-CN

- 兼容 OpenAI 的服务对流式请求什么都没回答，或者流式开始后、还没输出任何回答文字就返回错误时，现在会不用流式再发一次。以前结果是
  空的。流里什么都没有，或者错误不是流里的 `data:` 事件（不能流式的服务）时，之后直到 App 重新启动都不用流式问这个服务和模型：改写、
  翻译和「测试连接」都能用，「测试连接」会注明「没有用流式」。流里的错误事件多半是一时的，下一次请求仍然用流式。服务对流式请求直接
  回一整段 JSON 回答（`application/json`）时，读作回答。这种服务中途返回的错误会显示状态码和详情，不再被跳过；错误里写的是正在用的
  服务：用 Claude API、Gemini 或兼容 OpenAI 的服务时，「测试连接」不再显示「Bedrock 响应无法解析：没有返回结果」。
