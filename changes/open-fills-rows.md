---
section: Fixed
---

## en

- `@open` fills its list with older matching files when few of them were used or changed lately. Before, a file used
  since yesterday counted twice toward the list (it is among the last 30 days' too), so with 2 files used since
  yesterday and 6 in the last 30 days, `@open` listed those 6 and none of the older ones.

## zh-CN

- 最近用过或改过的匹配文件不多时，`@open` 会用更早的匹配文件把列表填满。以前昨天以来用过的文件会被算两次（它也在最近 30 天里），
  所以昨天以来用过 2 个、最近 30 天 6 个时，`@open` 只列出这 6 个，更早的一个也不列。
