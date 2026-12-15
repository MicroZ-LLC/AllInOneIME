---
section: Fixed
---

## en

- Several crashes that took typing down in every app are fixed:
  - An AI result put in after selected text whose characters are stored in another Unicode form than the result's
    (a file name copied from Finder, Korean) replaces the selection instead of crashing.
  - A script extension's list that asks to run again after a huge time (`rerun`), or whose `queryDelay` is huge, waits
    a day at most instead of crashing.
  - Suggestions from a source whose list says it was made absurdly long ago (`fetchedAt`) show without an age instead of
    crashing.
  - A `timeoutSeconds` or `maxTokens` in `config.json` too large, or too far below 0, for the app to count with is
    held to a day, or to 2,147,483,647 tokens, on its side of 0 (Doctor still reports one not above 0), instead of
    crashing Settings, an AI request or a follow-up question.
  - An app that tells the input method a selection or caret range that doesn't add up (a negative length, a position
    past or near the end of what a number holds) is treated as telling none instead of crashing.
  - A Rime schema of your own whose id is 256 bytes or longer, first in your schema list (`default.custom.yaml`), no
    longer crashes the input method; its id is read cut to 255 bytes.

## zh-CN

- 修好了几处会让所有 App 都打不了字的崩溃：
  - 选中的文字和 AI 结果的字符用的是不同的 Unicode 存储形式时（从 Finder 复制的文件名、韩文），把结果放到选中文字后面不再崩溃，
    改为替换选中的文字。
  - 脚本扩展的列表要求隔很久再运行（`rerun`），或 `queryDelay` 极大时，最多等一天，不再崩溃。
  - 补全来源的列表说它是极久以前生成的（`fetchedAt`）时，照常显示、不标时间，不再崩溃。
  - `config.json` 里的 `timeoutSeconds` 或 `maxTokens` 大到、或比 0 小到程序算不了时，按正负一天或正负
    2,147,483,647 个 token 处理（不大于 0 的照样由诊断报出），不再让「设置」、AI 请求或追问崩溃。
  - App 告诉输入法的选中范围或光标位置不成立时（长度为负、位置超出或接近数字能表示的上限），当作没有告诉，不再崩溃。
  - 你自己的 Rime 方案 id 长达 256 字节或以上、排在方案列表（`default.custom.yaml`）第一位时，输入法不再崩溃；
    读到的 id 截到 255 字节。
