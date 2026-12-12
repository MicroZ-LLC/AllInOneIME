---
section: Fixed
---

## en

- Script and `run` commands that flood output while ignoring `SIGTERM` no longer buffer or stream past `maxOutput`
  during the stop grace window.
- QuickJS value conversion (`toArray`, `toDictionary`) now enforces a total node budget, respects the script time
  limit, and stops on cyclic `Proxy` prototype chains.
- Wire protocol trust checks now classify every `Composer.Effect` exhaustively, blocking untrusted or background
  clients from triggering foreground window reads or screenshot OCR.

## zh-CN

- 忽略 `SIGTERM` 且持续大量输出的脚本或 `run` 命令，在停止宽限期内不再突破 `maxOutput` 上限持续占用内存。
- QuickJS 结果转换（`toArray`、`toDictionary`）新增总节点数上限、超时检查及循环 `Proxy` 原型链防护。
- Wire 协议权限校验改为穷举所有 `Composer.Effect`，阻止不受信任或后台客户端触发前台窗口读取与截图 OCR。
