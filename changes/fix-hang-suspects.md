---
section: Fixed
---

## en

- More defences against the rare hang where typing froze in every app until the input method was restarted. What
  starts it hasn't been found yet, so these guard the places that could take part in it and add logging to find it
  next time; nothing you see or do changes. The menu bar panel takes a new height for its cards a moment after
  measuring it, not while they are being laid out, and ignores one that isn't a number or is half a point off or less.
  Settings, kept after you close it, reads its files again only when its own window comes to the front, not when
  another AllInOneIME window does. Voice input reads which Chinese characters you type (Simplified or Traditional) as it
  starts, not in the background. The keys Settings draws (the magic key) never get a shape or a line width that isn't a
  finite number. The input method now logs the first time a window's settings or state are changed from a background
  thread, with the code that did it (never a value, nothing you type).

## zh-CN

- 针对那个少见的卡死（所有 App 里都打不了字，直到输入法重启）又加了几道防护。引发它的原因还没找到，所以这些改动守住可能参与其中的地方，
  并加了日志，以便下次查出原因；你看到的和用到的都不变。菜单栏面板量出卡片的新高度后稍等一下再改高度，而不是在排版过程中改，
  高度不是有效数字或变化不超过半个点时不理会；「设置」关闭后仍保留着，现在只在它自己的窗口回到前面时才重新读取文件，
  AllInOneIME 的其他窗口回到前面时不再读；语音输入在开始时就读好你打的是简体还是繁体，不再在后台读；
  「设置」里画的按键（魔法键）的形状和线宽始终是有限的数值。输入法现在会在窗口的设置或状态第一次被后台线程改动时记日志，
  连同改动它的代码（从不记任何值，也不记你打的字）。
