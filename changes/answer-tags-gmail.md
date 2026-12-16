---
section: Fixed
---

## en

- An AI answer that is nothing but a control tag (such as `<reasoning_effort>10</reasoning_effort>`) is no longer shown
  or inserted: the request is asked again once, of the same AI; a second such answer shows "No result", and `Space`
  tries again as after any failure. This holds for every AI and every conversation (`@question`, AI commands,
  `@reply`). Tags among words, an answer wrapped in a tag (`<answer>…</answer>`) and HTML are an answer as before.

## zh-CN

- AI 的回答只有控制标签（比如 `<reasoning_effort>10</reasoning_effort>`）时，不再显示或插入：自动向同一个 AI 再问一次；
  第二次还是这样就显示「没有得到结果」，和其他失败一样按 `空格` 重试。所有 AI、所有对话（`@question`、AI 命令、`@reply`）都这样。
  夹在文字里的标签、用标签包着的回答（`<answer>…</answer>`）和 HTML 照常算回答。
