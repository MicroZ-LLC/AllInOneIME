---
section: Fixed
---

## en

- In an `@question` conversation, a character typed with ⌥ (`ą` on Polish Pro, `@` with ⌥L on a German layout) goes on
  the next question's line like any other character, instead of closing the conversation and dropping what was typed.
- In a conversation kept to the web addresses you typed (a question with text you didn't type in it, an AI command on
  text you pasted or dictated), an address in a follow-up you pasted something into is no longer one the session may
  fetch, even one you pasted only part of; nor is one in such a question with text pasted or dictated into it.
- A saved `@question` conversation asked again with `⌘R` that fails, then is sent again with `⏎`, no longer lets the
  session fetch the addresses in its latest question: as when it was asked with `⌘R`, only the addresses you type are
  fetched.

## zh-CN

- 在 `@question` 的对话里，用 ⌥ 打出的字符（Polish Pro 布局的 `ą`，德语布局用 ⌥L 打的 `@`）和别的字符一样打在下一个问题那一行，
  不再关掉对话、丢掉已经打的内容。
- 只能打开你自己打的网址的对话里（问题里有不是你打的文字，或对粘贴、听写进来的文字运行的 AI 命令），粘贴过内容的追问里的
  网址不再算你打的，哪怕只粘贴了其中一部分，会话不会去打开；这样的问题里粘贴或听写了内容时，里面的网址也一样。
- 保存的 `@question` 对话用 `⌘R` 重新问失败后，按 `⏎` 再发一次时，会话不再能打开最后一个问题里的网址：和用 `⌘R` 问时一样，
  只打开你自己打的网址。
