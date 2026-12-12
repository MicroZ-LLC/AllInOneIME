---
section: Added
---

## en

- To help find a rare freeze where typing lagged in every app until the input method was restarted, the input method
  now logs when its main thread stops answering for more than 2 seconds (with what it is waiting on) and when it
  answers again, and every exception raised inside it, with the thread and the code it came from. It only logs: it
  stops nothing, and nothing you type is logged.

## zh-CN

- 为了查出一个少见的卡顿（所有 App 里打字都变慢，直到输入法重启），输入法现在会在主线程超过 2 秒没有响应时记日志（写明它卡在哪里），恢复响应时再记一条，
  输入法里出现的每个异常也会连同所在线程和出错的代码一起记下来。这些只是日志，不会停掉任何东西，也不会记录你打的字。
