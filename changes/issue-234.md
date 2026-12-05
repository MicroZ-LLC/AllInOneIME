---
section: Added
---

## en

- Quick (速成, Simplified Cangjie, #234): Settings → Common → Chinese typing → Quick types each character with the first
  and last letters of its Cangjie code (`a` 日, `of` 你, `hi` 的, `x` 的, `z` 我; `ofhi` 你的 as a phrase) with Rime's own
  Quick (rime-quick and rime-cangjie's table, which come with the Chinese language pack, version 1.1.0: with an earlier
  pack, Settings → Common says the Chinese language pack needs an update, and Download gets it; pinyin types until
  then). It works as Wubi 86 does: the candidates are in the panel as every way's, the first row chosen, Space or a
  digit puts one in, a code with one candidate still waits for you, ← → move the caret in the code a letter at a time, and the panel's line shows the letters you typed (`of hi`),
  not Cangjie's radicals. `` ` `` then pinyin looks a character up; `'` ends a code, `;` is punctuation. Its dictionary
  is in Traditional characters: picking Quick when you never picked Characters sets them to Traditional (Hong Kong);
  Taiwan's and Simplified ones work too, converted. Removed candidates and a tap of Shift work as with Wubi; fuzzy
  pinyin, personal dictionaries, shape codes and English words don't apply to it, and the words it learns stay in
  Quick's own. Settings search finds it as quick, sucheng, jianyi, 速成 or 簡易; in `config.json`,
  `"pinyinScheme": "quick5"`.

## zh-CN

- 速成（简易、简化仓颉，#234）：设置 →「常用」→「中文输入方式」→「速成」，每个字打它仓颉码的头尾两码（`a` 日、`of` 你、
  `hi` 的、`x` 的、`z` 我；`ofhi` 连打成词「你的」），用的是 Rime 自己的速成（rime-quick 和 rime-cangjie 的码表，在中文语言包
  1.1.0 版里：语言包是更早的版本时，设置 →「常用」会提示中文语言包需要更新，点「下载」装上；在那以前照常打拼音）。
  用法和五笔 86 一样：候选和其他输入方式一样在候选框里，默认选中第一行，空格或数字上屏，只剩一个候选的码也等你选，
  ← → 在码里一个字母一个字母地移动光标，候选框那一行显示你打的字母（`of hi`），不是仓颉字根。打 `` ` `` 再打拼音可以反查；
  `'` 隔开两个码，`;` 是标点。速成的码表是繁体字：从没选过字形时，选速成会把字形设为繁體（香港）；台湾字形和简体也可以，
  会转换。删掉的候选词和单按 Shift 和五笔一样；模糊音、个人词库、辅助码和英文词不用于速成，速成学到的词是它自己的。
  设置里搜 quick、sucheng、jianyi、速成或簡易都能找到；在 `config.json` 里写 `"pinyinScheme": "quick5"`。
