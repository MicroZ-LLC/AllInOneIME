---
section: Fixed
---

## en

- `@open` now reveals non-executable `.jar`, `.py`, `.zsh`, `.bash`, `.pl` and `.rb` files in Finder on APFS instead
  of opening and running them.
- Window reading (`FrontWindowWalk`) now fails closed when a text field's subrole cannot be read and never descends
  into elements whose role could not be read.
- The detached update helper now closes inherited file descriptors (`POSIX_SPAWN_CLOEXEC_DEFAULT`) and resets ignored
  signals (`SIGTERM`, `SIGPIPE`) back to defaults.
- Reading the login shell's `PATH` and API keys now uses `${VAR:-}` so shells with `set -u` / `setopt nounset` no
  longer fail and lose `PATH`.
- Weekly app statistics resume counting apps once a later Keychain write succeeds after a transient Keychain error.

## zh-CN

- `@open` 在 APFS 上遇到无 `+x` 权限的 `.jar`、`.py`、`.zsh`、`.bash`、`.pl`、`.rb` 文件时改为在 Finder
  中定位显示，不再直接运行。
- 前台窗口读取（`FrontWindowWalk`）在无法读出文本框 `subrole` 时改为保守跳过，且不再进入无法读出 `role`
  的节点，避免密码框超时漏读。
- 后台更新辅助进程启动时设置 `POSIX_SPAWN_CLOEXEC_DEFAULT` 并重置被忽略的信号（`SIGTERM`、`SIGPIPE`），避免继承父进程句柄与信号屏蔽。
- 读取登录 Shell 的 `PATH` 和环境变量改用 `${VAR:-}`，修复启用 `set -u` / `setopt nounset` 时丢失 `PATH` 的问题。
- 每周应用统计在遭遇临时钥匙串写入失败后，后续重试写入成功时会自动恢复统计应用数量。
