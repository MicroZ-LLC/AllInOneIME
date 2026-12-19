---
section: Fixed
---

## en

- If a window error is raised off the main thread (the freeze reported in #362: typing stopped in every app until the input method was restarted), the input method now logs it and restarts by itself instead of freezing. It also never reads its own windows through Accessibility, even when one of its panels takes the keyboard focus during a read.

## zh-CN

- 如果在主线程之外出现窗口方面的错误（#362 报告的卡死：所有应用里都无法输入，直到重启输入法），输入法现在会先记录日志，然后自动重启，不再卡死。输入法也不会再通过辅助功能读取自己的窗口，即使读取过程中它的某个面板拿到了键盘焦点。
