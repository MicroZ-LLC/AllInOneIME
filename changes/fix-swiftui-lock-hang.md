---
section: Added
---

## en

- To help find a rare hang where typing froze in every app until the input method was restarted, the input method
  now logs when its main thread stops answering for more than a second (with what it and the input method's other
  threads are doing), again at 10 and 30 seconds, and when it answers again (a wait of a quarter second or more is
  logged too, without those), and the exceptions raised inside it (with a limit per kind), with the thread and the code
  they came from. It only logs: it stops nothing, and nothing you type is logged.

## zh-CN

- 为了查出一个少见的卡死（所有 App 里都打不了字，直到输入法重启），输入法现在会在主线程超过 1 秒没有响应时记日志（写明它和输入法的其他线程各在做什么），10 秒和 30 秒时再各记一次，恢复响应时再记一条（等了四分之一秒以上的也记一条，不带这些细节），
  输入法里出现的异常（每种有条数上限）也会连同所在线程和出错的代码一起记下来。这些只是日志，不会停掉任何东西，也不会记录你打的字。
