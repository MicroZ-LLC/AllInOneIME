---
section: Changed
---

## en

- Chinese input: rime-ice's Lua scripts and its lunar database now come with the Chinese language pack (version 1.1.0)
  instead of the app, which carries nothing GPL any more: only its own two filters (the shape codes' and the removed
  candidates') stay, linked in beside the pack's scripts. With an earlier Chinese pack, pinyin, Shuangpin, the shape
  codes and removed candidates type as before (with a `rime_ice.custom.yaml` of your own too, even one that adds one of
  rime-ice's optional scripts such as `lua_filter@*cn_en_spacer`), the app putting a stand-in that does nothing in the
  place of each missing script, without the features of rime-ice's scripts until the new pack is there:
  dates and times (`rq`, `sj`, `xq`), the lunar date (`nl`, `N20250129`), the calculator (`cC1+2`), capitals (`R123`),
  Unicode (`U62fc`), `uuid`, pinned candidates, longer words first and the radicals' pinyin after `` ` ``.
- The disk image carries the GNU GPL v3's text that the LGPL-3.0 of the Zhuyin and Wubi data asks for
  (`LICENSE-GPL-3.0.txt`) in place of rime-ice's licence.

## zh-CN

- 中文输入：雾凇拼音的 Lua 脚本和农历数据库改为随中文语言包（1.1.0 版）提供，App 不再带任何 GPL 的文件：只留自己的两个
  过滤器（辅助码的和删掉的候选的），装在语言包的脚本旁边。中文语言包是更早的版本时，拼音、双拼、辅助码和删掉的候选照常用
  （有你自己写的 `rime_ice.custom.yaml` 也一样，哪怕里面加了 `lua_filter@*cn_en_spacer` 这类雾凇拼音的可选脚本），App 给每个缺的脚本放一个什么都不做的替身，只是在新语言包装上以前没有雾凇拼音脚本的功能：日期时间（`rq`、`sj`、`xq`）、农历（`nl`、`N20250129`）、计算器
  （`cC1+2`）、大写数字（`R123`）、Unicode（`U62fc`）、`uuid`、置顶候选、长词优先，以及 `` ` `` 后的部件拼音反查。
- 磁盘映像里放的是注音和五笔数据的 LGPL-3.0 要求附带的 GNU GPL v3 文本（`LICENSE-GPL-3.0.txt`），不再放雾凇拼音的许可证。
