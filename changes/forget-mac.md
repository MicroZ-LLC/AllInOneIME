---
section: Fixed
---

## en

- Turning off "Remember recent questions" in Settings forgets them on this Mac for good: from that moment none of them
  is listed, also in a field where `@question` is already open or in a draft kept for its field (what you typed and
  didn't send stays), and an answer still on its way isn't kept, even before the switch is saved or while the config
  file doesn't parse. Settings says "Deleting the saved questions…" until the file is gone, and says so if it couldn't
  be deleted, rather than "No questions saved."; quitting waits for the delete, and one cut short (a crash) or one that
  failed is finished the next time AllInOneIME starts, before the questions are listed or synced. If you turn it on
  again before the file is gone, it stays on, also when AllInOneIME starts again, and the questions you ask from then on are kept. Before,
  they could be listed again, or come back from iCloud, after such a delete.

## zh-CN

- 在设置里关掉「记住最近的问题」会把这台 Mac 上保存的问题删得彻底：从那一刻起一个都不再列出，正在打 `@question` 的输入框、
  为输入框留着的草稿里也一样（你打了没发的字还在），还在路上的答案也不会存下，开关还没保存或配置文件读不了时也是如此。文件删掉
  之前，设置里显示「正在删除保存的问题…」，没删成时也会说明，而不是「没有保存的问题。」；退出时会等它删完，中途被打断（比如崩溃）
  或者没删成的，AllInOneIME 下次启动时会先删完，再列出或同步问题。在那之前又打开的话，它就保持打开，AllInOneIME 重新启动后也一样，
  之后问的问题照常保存。以前遇到这些情况，问题可能又被列出来，或者从 iCloud 回来。
