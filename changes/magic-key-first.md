---
section: Changed
---

## en

- Settings → Common shows the magic key right under the field to say what to change: the key in use drawn as one large
  Mac key with only its symbol on it, centered (`@`, or the one you picked), what it does ("Typed at the start of a
  sentence, it opens the commands") and an example such as `@` → command panel · e.g. `@translate`. The other symbols
  stay out of the way until you want them: click the key or Change (or press `Space` or `Return` on it) and the Mac
  keyboard's number row opens under it, inline and as wide as the card, its keys printed as on the keyboard (`~` over
  `` ` ``, `!` over `1` … `+` over `=`), the symbols it can be among them: `~` `!` `@` `#` `$` `%` `^` `&` `*` `+`
  (`!`, `$` and `^` are new; `|` isn't offered any more, but a config file that has it keeps it). `(`, `)` and `_` are
  there, dimmed: they can't be picked. Pick `!`, `$` or `^` and typing it right after Chinese gives `！`, `¥` or `……`
  as usual (`你好！`); at the start of a sentence, after a space or after a line break it opens the commands; right
  after a Latin letter or a digit it stays text; where the app doesn't tell what is before the caret (a terminal, for
  one) it gives the punctuation too right after Chinese AllInOneIME itself put in (a candidate, a voice result, its
  punctuation), unless you clicked, pressed an arrow, `Return`, `⌫` or a shortcut, or switched field or app since, and
  otherwise opens the commands (a shortcut the app's menu takes, such as `⌘V` or `⌘Z`, never reaches AllInOneIME, so
  in a terminal `!` right after a paste may still give `！`). The one in use is ringed and printed in the accent color
  and sits a little lower,
  `@` is marked default. Click a key to pick it: it presses down and is saved at once; its lower symbol is wiped away as
  its symbol slides to the middle and grows, then it flies up into the big key's place as the row closes, in about
  0.3 s. `Esc` (wherever the focus is on the card), Cancel or the big key again close the row with nothing changed. The
  keyboard focus goes to the row as it opens: `←` `→` move along it, over the dimmed keys, and `Space` or `Return`
  picks; VoiceOver reads the big key as a button ("Magic key, tilde") and the row as a group of radio buttons, the one
  in use selected, the dimmed ones "not available". With Reduce Motion the row and the new symbol simply fade. In
  `config.json` it is still `commandTrigger`. Commands and features keeps Translate to.

## zh-CN

- 设置 →「常用」在「想改什么，直接说」下面就是魔法键：正在用的那个键画成一个大大的 Mac 键，上面只印它的符号，居中（`@`，或你选的那个），
  旁边是它做什么（「句首打它，打开命令。」）和一个例子：`@` → 命令面板 · 例如 `@translate`。别的符号平时不出现：点这个键或「更换」
  （或在它上面按 `空格`、`Return`），下面就地展开 Mac 键盘的数字行，和卡片一样宽，每个键像键盘上那样印着两个符号（`~` 在 `` ` `` 上面，
  `!` 在 `1` 上面……`+` 在 `=` 上面），它能用的符号都在里面：`~` `!` `@` `#` `$` `%` `^` `&` `*` `+`（`!`、`$`、`^` 是新加的；`|` 不再提供，
  但配置文件里已经是 `|` 的照旧能用）。`(`、`)`、`_` 也在，是灰的，不能选。选了 `!`、`$` 或 `^`，紧跟在中文后面打它，照常打出
  `！`、`¥`、`……`（`你好！`）；在句首、空格后或换行后打它，打开命令；紧跟在英文字母或数字后面打，仍是这个符号本身；应用不告诉光标前
  是什么的地方（如终端），紧跟在 AllInOneIME 自己打进去的中文（候选、语音结果、它打的标点）后面也打出标点（之后点过鼠标、按过方向键、
  `Return`、`⌫` 或快捷键，或换过输入框、App 的除外），其他情况打开命令（App 菜单自己接走的快捷键，如 `⌘V`、`⌘Z`，AllInOneIME 收不到，
  所以在终端里刚粘贴完打 `!`，仍可能打出 `！`）。正在用的那个围着强调色的圈、字也是强调色、比别的低一点，`@` 下标着
  「默认」。点一个键就选定它：它按下去，立即保存；下面的符号被擦掉，上面的符号移到中间变大，接着它飞上去落到大键的位置，这一排同时收起，前后约
  0.3 秒。按 `Esc`（焦点在卡片上任何地方都行）、点「取消」或再点一下大键，收起这一排、什么都不改。这一排一展开，键盘焦点就在它上面：`←` `→`
  在里面移动（跳过灰的键），`空格` 或 `Return` 选定；旁白把大键读作按钮（「魔法键，波浪号」），把这一排读作一组单选按钮，正在用的那个为选中，
  灰的读作「不可用」。开了「减弱动态效果」时，这一排和新符号只是淡入淡出。在 `config.json` 里仍是 `commandTrigger`。
  「命令与功能」里还有「翻译成」。
