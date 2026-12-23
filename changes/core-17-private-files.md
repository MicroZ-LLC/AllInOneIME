---
section: Fixed
---

## en

- Your settings file (`config.json`), your jargon list, iCloud sync's record of your settings and the files
  AllInOneIME gives a Claude Code or Kiro session (they can hold an API key) are readable by your account only, also in
  a folder whose sharing settings pass access on to new files. A file that others can read now becomes readable by
  you alone the next time it is saved; no file is made more open.
- A `config.json` or jargon list that is a link (for example into your dotfiles) stays a link when AllInOneIME saves it:
  the change goes into the file it points to, which keeps its own permissions and access list. Before, a save replaced
  the link with a plain file.
- When the link or a linked profile folder is switched to another profile while Settings is open or iCloud sync is
  running, a change made to the first profile is no longer saved into the other one: the save fails, and Settings says
  so.
- A change another program saves to `config.json` while AllInOneIME is saving it is no longer written over:
  AllInOneIME's save is refused instead.

## zh-CN

- 设置文件（`config.json`）、黑话库、iCloud 同步留下的设置记录，以及 AllInOneIME 交给 Claude Code 或 Kiro 会话的文件（可能含
  API 密钥），现在只有你的账户能读取，即使所在文件夹的共享设置会把权限传给新文件也是如此。原来别人能读的文件，下次保存时改为
  只有你能读；任何文件的权限都不会放宽。
- `config.json` 或黑话库是链接（例如指向你的 dotfiles）时，AllInOneIME 保存后它仍然是链接：修改写进它指向的文件，那个文件保留
  自己的权限和访问控制列表。以前保存会用普通文件替换这个链接。
- 设置窗口开着或 iCloud 同步进行中，链接或链接的配置文件夹被切换到另一个配置时，对原配置的修改不会再存进另一个配置：这次保存
  失败，设置里会说明。
- AllInOneIME 保存 `config.json` 的同时另一个程序也保存了它时，那个程序的修改不再被覆盖：AllInOneIME 的这次保存会被拒绝。
