[← Back to the README](../README.md)

# Input and translation

On Settings → Typing, and on the page each input's row there opens:

- **Input languages**: one to five of English, Chinese, French, Korean and Hindi, as chips at the top: Add… adds one (up to five), drag a chip to reorder, ⊗ removes one. Each one's options are in a section under its name, below the chips. A new install adds Chinese when a Chinese input method is on in your Mac's input sources or, with none, when the Mac's first language is Chinese; otherwise it starts with English only. It takes the way of typing and the characters from that input method (Pinyin: full pinyin; Shuangpin, Zhuyin, Wubi and Sucheng/Jianyi: the same), and the start shows it in one line, with Change and the download's progress. It asks you to pick when it can't tell (several ways, Shuangpin's scheme, Cangjie, Stroke, Cantonese, an input method it doesn't know, a Hong Kong or Macau system). Until the download is done, or without a network, English goes on working. The list of input sources is read on your Mac only. Settings you already have never change. New text fields start in the first; tap Shift for the next, in their order; with one, Shift doesn't switch.
  - **French** types with its own keyboard layout: AZERTY unless you pick another in its section. Its dead keys (^, ¨, `, ´, ~) compose from it too.
  - **Korean** types Hangul in the 2-set (Dubeolsik) layout, each syllable put together as you type (g k s → 한); Shift gives ㄲ ㄸ ㅃ ㅆ ㅉ and ㅒ ㅖ. After `@` and in a follow-up question it types Hangul too (`@dusck tlscjd` → 연차 신청); letters that begin a command's name stay letters (`@improve`). A web address (`@github.com`) stays in letters too; for other English after `@`, tap Shift first.
  - **Hindi**: type the words as they sound in Latin letters and get Devanagari (namaste → नमस्ते). Common words are spelled as Hindi writes them; otherwise Space inserts the first spelling, a digit another, ⏎ the letters as typed, and "." the danda (।).
  - A command's name, `@open`'s text and code (`@js`, your own `run` commands) are typed in letters whatever the language; it comes back after the command.
  - `@improve` keeps a Korean, Hindi or French sentence in its own language, and `@translate` translates it into your languages (French is told apart from English when it's one of your input languages). The same for Japanese, though it's no input language: a selected or pasted text with kana in it (`東京駅で待ってます`, `ありがとう`) is Japanese, so `@improve` rewrites it in Japanese and `@translate` translates it into all your languages, Chinese and English included; kanji alone (`会議資料確認`) are Japanese when the interface or your Mac's first language is Japanese and Chinese is not among your input languages, unless a character is one Japanese doesn't use (`你`, `们`, `發`); otherwise they count as Chinese. Japanese can't be typed in AllInOneIME yet: type it with macOS's own Japanese input, switch to AllInOneIME, select the text and use `@improve` or `@translate`.
- **Code** (new): an input for writing code, after the languages and apart from them: added with Add… → Code, its chip after the languages ("Code · Python"), with its coding language (Python, Java, Go, TypeScript, JavaScript, C or C++). Tap Shift through the languages, then Code (Chinese → English → Code). You type letters, and the rows offer that language's keywords and snippets; see [Suggestions and Code](#suggestions-and-code-new).
- **Language packs**: the app comes with English (and French, which needs only macOS's layout). Chinese, Korean and Hindi are packs you download when you add them: adding Chinese downloads its dictionaries (about 34 MB, 125 MB unpacked) with a progress bar, and pinyin works as soon as it's done, without a restart; Korean's pack (its key table and how jamo make syllables) and Hindi's (its letters and common words) are a few kilobytes. A pack is dictionaries, tables and schemas, listed in a signed index and checked against its SHA-256 before it's used, like plugins; the Chinese pack (from its 1.1.0) also has rime-ice's Lua scripts, which its schemas use (dates, the calculator, the lunar date…): code, which runs in the input method with your user account's rights, trusted because the language packs' key signed it (see [Privacy](privacy.md)); nothing else in a pack runs. The app itself carries nothing GPL, only its own two Lua filters (the shape codes' and the removed candidates'), which it links in beside them; with a pack from before 1.1.0 it puts a stand-in of its own that does nothing in the place of each of rime-ice's scripts the pack's schemas, or your own schemas and patches in the Rime user folder, name, so that pinyin types as before. Each language's section shows its pack (version, size, where it came from) with Remove…, and removing the language offers to remove its pack. The packs update themselves (Korean and Hindi from 0.7.9): when the app starts and when it checks for its own updates (Settings → General → Software Update → Check for updates automatically, which turns this off too), a newer version of a pack you have, made for this version of the app, is looked for, and downloaded and installed in the background once nobody has typed for ten minutes, checked the same way. With a new Chinese pack the app then types: if no candidates come, the pack you had is put back, and that version isn't tried again by itself. Pinyin goes on without a restart; nothing is shown while it happens, and a pack you removed is never downloaded. If that version did not type here, or the update failed three times in a row (it tries again at most every six hours), or something you picked needs a newer pack (Quick and the Cangjie shape codes need the Chinese pack 1.1.0), Settings → Typing says the pack needs an update, and its Download tries the newest version again (if there's none yet, or it still doesn't type, the pack you have stays). Until the Chinese pack 1.1.0 is there, pinyin types as before, without the features of rime-ice's scripts (dates and times `rq` `sj` `xq`, the lunar date `nl` and `N…`, the calculator `cC…`, `R…` capitals, `U…` Unicode, `uuid`, and the rest). If AllInOneIME crashes at start twice in a row, the next start builds the Chinese dictionaries again (your learned words stay); after a third crash it leaves Chinese off, so the other languages still type, and says so in Settings → Typing, where Retry builds the dictionaries again and turns Chinese back on. It also tries Chinese again when it next starts a day or more later, or after the app or the pack is updated. Updating from 0.6.1 or earlier keeps Chinese without a download: the installer keeps the dictionaries the old version came with.
- **Candidate layout**: for picking words, pinyin and Hindi candidates are side by side by default (Horizontal), like the system's own input methods: ← → choose, - = (or the wheel over the panel) turn the page, and ↓ opens five rows (on the first page the footer says ↓ more). Where candidates are long, a page wraps and the panel shows five lines in all, but never less than two pages. In those rows ↑ ↓ change row, ← → move the highlight (never the caret), digits and Space pick from the highlighted row, - = turn a page, which is one row, and Esc goes back to one row with the pinyin kept; typing or ⌫ does the same. With only one page, and in Hindi, ↓ turns the page as before and ↑ pages back. In pinyin (full, double pinyin and Zhuyin), Wubi 86 and Quick, ← → move the caret in what you typed first, as macOS's own Pinyin does. The pinyin line shows what you typed in syllables (`zhe shi xi tong pin yin`); with the first candidate chosen, ← moves the caret back to the syllable boundary before it, from inside a syllable to its start (`zhe shi xi| tong pin yin`), and → moves it on a letter, the syllable it is inside shown letter by letter (`zhe shi xi t|o n g pin yin`), the candidates then for what is before it (in Wubi 86 and Quick, whose codes have no syllables, ← → move a letter: `wqvb` → `wqv|b`); at the start ← does nothing. With the caret at the end, → goes on to the next candidate, ← back, and ← on the first moves the caret again; the caret isn't drawn while you choose among the candidates. Typing goes in at the caret, ⌫ deletes before it, Space or a digit picks as usual. ⌥← ⌥→ move the caret a syllable in either layout (in Wubi 86 they go to the code's start and end; in Quick they move one character's code at a time: `of hi|` → `of|hi` → `|of hi`), ⌘← ⌘→ (or Home and End) go to the start and the end of the pinyin or code (⌘← ⌘→ while you choose among the candidates too), and a click in the pinyin line puts the caret between the letters you click. Choose Vertical in Settings → Typing → Candidate layout for one under the other (↑↓ choose, ← → turn the page). The command list and the results are always vertical.
- Candidates, notices and the Translate as You Type chip appear without window animations. Committing a word hides its candidates immediately; the window is reused during continuous typing and closes after 400 ms of idle time. In the candidate, `@` command and clipboard lists the selected row is magnified a little, like the Dock, and the rows next to it, and the ones after them, slightly less (the candidate strip in the `@` list too): the whole row grows as one (icon, number, text, description, action and highlight), easing to its size as the selection moves, the text stays sharp, the row heights do not change, the panel does not change size as the selection moves, and with Reduce Motion on the magnification is shown without animation. Rows too long for one line and conversation rows are not magnified. The action label, the description and the number keycap on the selected row reach at least 4.5:1 contrast.
- **English words in pinyin** (with Chinese input): type a few letters and the English words they start come up among the candidates: bedr → Bedrock, and bedrock → Bedrock first (Space puts it in). Besides rime-ice's own English words: yours (Your English words, in Settings → Typing → Chinese → Dictionaries, or Typing → English without Chinese: you add and remove them there), the English terms of your jargon list, and about 220 product and technical words rime-ice lacks (Bedrock, SageMaker, DynamoDB, LangGraph…). A word whose letters are all you typed comes first, unless they're pinyin too (xiaomi: second); a longer one second, or after the page while what you type may still be pinyin. The same letters put in as typed twice (bedrock ⏎, or a tap of Shift) are learned, with no command, and so is a word you type twice in English mode (after a tap of Shift; English mode itself is as it was, nothing shows there); the first time they're only remembered, until the app quits. A few letters pinyin would read as initials (xswl, wsm, css: two to five letters that are no whole syllables, unlike women or hao) are remembered the first time you put them in as typed, and come up second, after the Chinese; from the second time in a row they come first, and once you pick another word for those letters it is Chinese first again (in full pinyin; double pinyin, Zhuyin, Wubi and Quick stay as they were). Put into a command after the magic key they count too. A right-click on them, or ⌃⌦, removes them, and they aren't offered again (that too is kept on this Mac only; one that is also a word of yours, of your jargon list or of the built-in ones, spelled the same, is removed like any other candidate); Settings → Privacy → Learned… forgets them all. In English mode a word is the letters between a space or a mark and a space, ⏎, a mark or a tap of Shift back to Chinese; not one you edit with ⌫ (while typing it or right after), one with a digit or a mark inside (example.com, don't, abc123), or one with a capital first (a name, a sentence's first word). Never in password fields, terminals and SSH clients, remote desktops and virtual machines, password managers, or apps with No AI (a terminal inside an editor, VS Code's say, can't be told from the editor); a password field that doesn't turn on secure input (on some web pages and in some Electron apps) can only be told apart with Accessibility, so nothing typed in a field is learned without it (System Settings → Privacy & Security → Accessibility), nor until it has confirmed that the field isn't a password field; never whole pinyin (rime-ice's corrected spellings too: zhogn; and your fuzzy pinyin), nothing that looks like a key or a number or holds one of your hidden words (switch: Settings → Privacy → Learned… → "Learn English words"). A word you add that looks like a key, a card or phone number or an IP address is refused; adding one it learned makes it yours. They sync through iCloud with the learned words, merged by their letters; past 2,000 the oldest learned go first, never one you added. Privacy: learning looks at every word you type in English mode, on this Mac only, and sends nothing anywhere for it (no AI either); a word typed once stays in memory until the app quits, a word learned goes into your config file (`englishWords`) and leaves this Mac only when Sync through iCloud is on with the learned words (Settings → General), as the other learned words do. Letters such as xswl put in from pinyin never go there: put in once they stay in memory until the app quits, and only those you put in twice in a row are kept in a file, on this Mac only, never synced (see [Privacy](privacy.md)). What the guards can't tell from a word (a password in a field that isn't a password field, all small letters, typed twice) could be learned: the list in Settings shows every word, ✕ removes one (for two to five letters such as xswl: Forget in Learned…), and the switch turns learning off.
- **Typing** (with Chinese input, new): Full pinyin (each syllable spelled out: nihao) or Shuangpin, each syllable in two keys, in one of the schemes rime-ice ships: Xiaohe (nihc → 你好), Ziranma, Microsoft, Sogou, Zhineng ABC, Pinyin Jiajia or Ziguang. Pick Shuangpin under Settings → Typing → Chinese → Chinese typing, and the scheme in Shuangpin scheme right below it (shown only while Shuangpin is chosen; Xiaohe the first time, then the one you used last). Settings search finds them as shuangpin, 双拼 or a scheme's name. Nothing is downloaded: the schemes come with the Chinese pack, and the one you pick is deployed beside full pinyin in a second or two; the next key types with it, no restart. Your learned words (both share them), removed candidates, personal dictionaries, Characters, fuzzy pinyin (its pairs apply before the scheme's keys), English words among the candidates and every AI feature work as with full pinyin. The candidate box's top line shows what Rime shows for the scheme (Xiaohe's nihc as ni hao). After the magic key, the letters are still matched as command and app names as you type them, and the candidates line under the commands is the scheme's. Each scheme gets the same patch as `rime_ice.custom.yaml`, in a file of its own (`double_pinyin_flypy.custom.yaml` for Xiaohe), and the schema list (`default.custom.yaml`) names it; neither is written over a file of your own (with a `default.custom.yaml` of your own, add the scheme's schema to its `schema_list` yourself: `- schema: double_pinyin_flypy` for Xiaohe).
- **Shape codes** (辅助码, with Chinese input, new): to narrow the candidates down to a character, type its pinyin, then `` ` `` or a tap of the right ⌥, and the first one or two letters of its shape code: with Moqi, `` yu`da `` leaves 鱼 first. Pick the table under Shape codes, below Characters: Off (the default), Moqi (墨奇码), Xiaohe shape (鹤形), Wubi 86 (五笔 86) or Cangjie (仓颉). With Characters set to Traditional, you type Wubi 86's and Xiaohe shape's code for the character's Simplified form (their tables are built on Simplified characters), and Moqi's and Cangjie's for the Traditional character shown. A character is listed when its code starts with the letters typed, a word when any of its characters is (the words whose first character is, first), and nothing else; after `` ` `` each character shows its codes beside it. Picking puts in the candidate alone (the `` ` `` and the letters go with it), and Backspace takes back the letters, then the `` ` ``, then the pinyin. It works with full pinyin and every Shuangpin scheme (Microsoft's and Sogou's `;` stays a final), not with Zhuyin, Wubi 86 or Quick (hidden there). With a table on, `` ` `` is the shape codes' in pinyin: rime-ice's own `` ` `` lookup by the radicals' pinyin (`` ni`ren `` → 你) is off until you turn them off again; `` ` `` with nothing typed is as before. The right ⌥ pressed and let go on its own (no other key or modifier, no click, not held into dictation) is `` ` `` only while pinyin is typed with a table on, and that tap is the input method's alone (the app gets neither that press nor that release of ⌥): otherwise it is as before, the app's as well, and with the action key Tap ⌥ it stays the action key (`` ` `` still works). It is HowcanoeWang/rime-lua-aux-code's filter with its tables: Moqi's, Xiaohe's and Wubi 86's come with the app, Cangjie's with the Chinese language pack (its version 1.1.0 or later: the table is made from rime-cangjie's, whose header says GPL, and the app has no such file). With an earlier pack, Settings → Typing says the Chinese language pack needs an update, with Download, and `` ` `` stays rime-ice's until it's there. 自然码's table isn't offered: it has no license and isn't for commercial use. The patch (`rime_ice.custom.yaml`, and the Shuangpin scheme's) gets the filter in place of rime-ice's and its `aux_code` settings.
- **Characters** (with Chinese input, new): Simplified, Traditional (Taiwan) or Traditional (Hong Kong), under Chinese → Characters. Traditional (Taiwan) types Taiwan's characters and words (ruanjian → 軟體, wangluo → 網路, xinxi → 資訊), Traditional (Hong Kong) Hong Kong's characters (軟件, 網絡), and with either `"` and `'` give 「」 and 『』. Until you pick one it follows your Mac's preferred languages (Hong Kong's Chinese: Hong Kong; other Traditional Chinese, Taiwan's or Macau's: Taiwan; any other: Simplified), the candidates too once you change them (from the next text field). It applies everywhere, not only to the candidates: `@improve` and the other AI commands keep the characters the text is written in: what you type stays Traditional (the AI is told Taiwan's or Hong Kong's), a Simplified selection stays Simplified; `@translate` and Translate as You Type take Traditional Chinese as the language you type (translating into Traditional Chinese is skipped, the chip says 繁), and Chinese (`zh`) is called Simplified Chinese in the languages to translate into (the chip says 简): from Traditional characters it's a translation. Text you didn't type (a selection, the clipboard) goes by its own characters: a page in Simplified characters you select is translated into Traditional Chinese, and with Simplified chosen, Traditional text into Chinese; `@reply` answers in your characters when it answers in Chinese; a screenshot's text is read as Traditional Chinese first, and `@reminder` reads Traditional dates (下個禮拜五下午三點, 兩個小時以後). The input menu and Settings call the input "Chinese (Traditional)". A change deploys the dictionaries again in a second or two. The conversion is OpenCC's (its `s2twp` and `s2hk`, on this Mac; the data comes with the app). It swaps whole words, so a few Simplified words only have their Taiwan form (运行 → 執行, never 運行). Like fuzzy pinyin, it goes into `rime_ice.custom.yaml`, never over a file of your own.
- **Fuzzy pinyin** (with Chinese input): sounds you don't tell apart typed either way, e.g. z ↔ zh, n ↔ l, in ↔ ing. Under Chinese, turn on "Fuzzy pinyin" and pick the pairs; the dictionaries are deployed again in a second or two. It writes `rime_ice.custom.yaml` in the Rime user folder, and never over a file of your own there.
- **Personal dictionaries** (Chinese input): Settings → Typing → Chinese → Dictionaries → Personal Dictionaries → **Import or Update…** adds a UTF-8 Rime `.dict.yaml` vocabulary file alongside rime-ice. The list shows its Rime `name`, source filename and entry count; importing the same `name` again replaces its saved copy. Editing the source alone doesn't update it. Import, update and removal redeploy automatically, and Settings reports deployment progress or errors. Each one compiles pinyin's dictionary again (all of rime-ice's words with yours), which can take a minute or so; Chinese input pauses until it's done. What Rime built of them goes when the last one is removed. The Chinese language pack must be installed first. The dictionaries' copies stay on this Mac, outside iCloud sync and AI context; your source, custom Rime files and learned words are kept. But a word you pick from one is learned like any other: into Rime's user dictionary, which syncs to your other Macs with the learned words when that's on (Settings → General → Sync through iCloud), and stays after its dictionary is removed. If you have your own `rime_ice.custom.yaml`, the import is refused before any files change: back up and move that customization aside, or attach the dictionary manually in Rime to keep it.
- **Translate to** (`@translate`, in Settings → Commands → AI commands): add the languages to translate into (Spanish, French, German, Japanese, Korean, Chinese, Hindi, Bengali, Tamil and the other main Indian languages…) and drag them into order. Hindi typed in Latin letters ("aap kaise ho") comes back in Devanagari. `@translate` writes a line in each, in this order (three versions with only one); the sentence's own language is skipped. A new install translates into the first language in your Mac's preferred languages that isn't English; with English alone, `@translate` says there's nothing to translate into yet, and ⏎ on that notice opens Settings at Translate to, outlined (the sentence goes in as typed). Translate as You Type doesn't turn on then, and says where to add one.
- **Keyboard layouts**: French types with the layout picked in its section (`keyboardLayouts` in the config). For the other languages, under the input method macOS keeps your last Latin layout (AZERTY, QWERTZ, Spanish, US International…), so you type as usual, `@` included wherever your layout has it, and dead keys compose in a command's text too (⌥E then E → é, ^ then e → ê). Layouts without Latin letters (Russian, Hindi InScript) can't be used under an input method: switch to them with ⌃Space, or paste (⌃V) text into a command.
- `@improve` polishes without translating; `@translate @improve` together translates and polishes in one request. `improveTranslates` in the config makes `@improve` always do that (Settings shows it only while it is on, with Restore Default).

A personal dictionary can look like this (the entry fields are separated by **tabs**):

```yaml
---
name: my_vocabulary
version: "1"
columns: [text, code, weight]
...
星河项目	xing he xiang mu	100
蓝杉团队	lan shan tuan dui	200
```

Use lowercase Latin pinyin, spaces between syllables, and `v` for `ü`. Weight is optional and must be a finite, nonnegative number. Without `columns`, the order is `text`, `code`, optional `weight`; an explicit `columns` list can reorder those fields. `name` may contain Latin letters, digits, `-`, `_` and `.` (up to 128 bytes). A file can be at most 32 MiB. Files that depend on `import_tables`, omit pinyin codes, or use other column types or YAML directives are refused without changing the saved setup. This importer accepts vocabulary files; a full Rime configuration, custom-phrase shortcut table, or another vendor's binary dictionary needs a different workflow.

**Spaces between Chinese and English** are learned from your own typing: once you have typed a space between them by hand three times in a row (我们用 Bedrock), AllInOneIME says so once and adds it as you pick words, between Chinese and an English candidate and before the Chinese that follows it. Never at the start of a line, beside a space or punctuation, for addresses, paths, @names or code, in password fields, terminals, remote desktops, password managers, code editors or Code input, and not for letters put in as typed (⏎) or words typed in English mode. Press ⌫ back over an added space and type the rest again, twice in a row, and it stops. While it is on, Learned lists it, and forgetting it there turns it off.

In Chinese pinyin mode, `.`, `,` and `:` stay ASCII immediately after an ASCII digit, so `3.14`, `10:30` and `1,000` type as shown. Other punctuation and punctuation after other characters keep their usual behavior.

## Translate as You Type

A prototype, to try. Hold Shift on its own for 2 seconds to turn Translate as You Type on (or off); a quick tap of Shift
still switches the input language. At 1 s a hint near the caret says "Keep holding → Translate as You Type", and at 2 s
"Translate as You Type on: Chinese → English · hold Shift again to turn off" (naming the language it translates into)
confirms it for about 1.5 s (turning it off:
"Keep holding → Translate as You Type off", then "Translate as You Type off"); let go before then and nothing changes.
Shift with a letter (a capital), with another key or with a click never turns it on. It doesn't run in
[Code](#suggestions-and-code-new): there a long press of Shift says "Translate as You Type isn't available in Code",
and while it's on a tap of Shift goes through the languages only. While it's on, the menu bar icon carries a small dot.
There is no command for it.

If you don't use it, or a long press of Shift gets in your way, turn off "Translate as You Type (hold Shift 2 seconds)" in
Settings → Typing → Input languages (`translateAsYouType`, on by default): holding Shift then does nothing. The ⓘ beside
the switch plays a short demo.

While it's on, what you type collects into a draft, with the languages on the chip by it ("ZH → EN"; 「中 → 英」 in the
Chinese interface). It translates into the language you picked last on its chip (below), in every app and after a
restart; until you pick one, into your first translation language in Settings (and back to that one when the language
picked is no longer among them). If you type only one language, it's passed over: typing English alone, with English
then French to translate into, it's French. The language you're typing when it comes on doesn't change it. ⏎ translates
the draft and the translation goes in at once, with no candidates to pick: the draft says "Translating…" meanwhile, and
nothing is sent (⏎ again is the app's own). ⇧⏎ inserts the draft as typed; Esc while it's translating stops it and keeps
the draft (⌫ stops it too, and deletes a character as on the draft); if it fails (the network, a refusal, secure input),
the draft stays with a one-line notice and ⏎ tries again. Text typed in the language it translates into (tap Shift to
English) goes in as typed.

While it's on, a small chip "ZH → EN" (「中 → 英」 in the Chinese interface) shows under the line you're typing in, in the
input method's own panel (the candidate panel: on top of the candidates while you type pinyin), so it never takes the
focus from the app. Click "ZH" to switch the input language, as a tap of Shift does. Click "EN" for a short list of your
translation languages, the current one checked, and click one: it's what it translates into at once (the chip and the
next translation follow) and from then on. The keys work as before; one closes the list.

- **Tone**: it follows the app: casual in chat apps (WeChat, Slack, Messages, Telegram, Discord, Teams, WhatsApp, Signal,
  LINE, Lark/Feishu), formal in mail apps (Mail, Outlook, Spark), natural elsewhere.
- **Apps**: switching to another app (one with no text field too) turns it off, with no notice, and coming back leaves
  it off, unless that app has "Always Translate as You Type" (「总是边打边译」) from an earlier version (`translateAlways` in
  its profile, see [Per-app settings](settings.md#per-app-settings-new)): there it comes on by itself. In an app with No AI it does nothing: text goes in as typed, with a notice; so
  does what you type while secure input is on (a password field).
- **Privacy**: as for `@translate`: sent only when you press ⏎, to your own AI provider, with sensitive information hidden
  when that's on.

## Autocomplete (beta, new)

<img src="en/autocomplete.png" width="520" alt="Hello wor, then in gray: ld, how are you? and a small Tab key">

Pause while you write, and the rest of the sentence shows in pale violet right after the caret; **Tab** puts it in. Turn it on
with **Autocomplete (Beta)** in the input menu (the menu bar's input source menu) or in the
[menu bar panel](settings.md#menu-bar-panel), or type "turn on autocomplete" in the settings search and pick Change: …; it stays on
until you turn it off (`autocomplete` in the config).

- **Keys:** Tab takes the suggestion, only while it's showing; ⇧Tab, ⌥Tab and a Tab pressed within 120 ms of it
  appearing go to the app as usual (indenting, the next field, Jupyter's completion). Type along with it and it shrinks
  as you go, with no new request; type something else, press Esc, an arrow or any other key, or click, and it goes (Esc
  only takes it down, and means "not this one": it doesn't come back for that text in that app; the other keys do what
  they always do). ⌘Z right after Tab (the next key, within a few seconds) takes it back, and the suggestion counts as
  not taken.
- **When:** after a pause that follows how you type: half as long again as your usual time between keys (once it has
  seen a few), at least 500 ms and at most 1.2 s; in an app
  where you wave suggestions away one after another (Esc, or typing past them), a tenth longer for each, up to twice as
  long after ten in a row. So nothing is asked while you type, only when you stop. Only at the end of a line that has a word to go on from (not one
  or two letters alone), never while pinyin or a command is being written (in Chinese it waits until the words are
  in; if they're the start of the suggestion, its rest comes back), never with text selected. Each key stops the request
  still running. Up to about 12 words or 25 Chinese characters, to the end of the sentence. The last 20 suggestions are
  kept, each for its text (before and after the caret) in its app, so retyping or deleting back shows one again with
  nothing sent: on the key that gets back to its text, with no pause, where the input method knows the text for sure
  (the field read at the last pause, what was typed since, no click, other key or stop of 3 seconds since), else after
  the pause.
  In a chat app whose messages go along, no suggestion is kept (another chat can have the same words before the caret), except one you pressed Esc on. If you click, scroll or use a shortcut before the answer is in, nothing shows.
- **Never:** in password fields (those Accessibility tells too, where secure input isn't on) and while secure input is on,
  in a text that looks like a code or a card number, in terminals, password managers, remote desktops and virtual
  machines, in apps with No AI, and while Translate as You Type is on.
- **What it sends:** the line the caret is on, whole, and before it the most recent sentences in that line's language,
  up to 200 characters, in their order; sentences in other languages are left out, with a line break where they were. So
  a Chinese paragraph above an English line doesn't go with it (the model would go on in Chinese), nor English above a
  Chinese line. Sentences end at . ! ? 。！？ and line breaks, and go by their script: Chinese (any Chinese character:
  "我原本计划明天去hiking，" is Chinese), Japanese (kana), Korean, Hindi, each other script, and Latin letters (English,
  French …) as one. After the caret, its next line with something on it, up to 200 characters, so that the model doesn't
  write it again. What it shows is still checked against all the text before the caret (up to 1,500 characters): a
  sentence already there isn't suggested again.
  In a chat app it can read (Slack, Discord, WhatsApp; by design also Messages, Telegram, Signal and LINE) also the last messages above the field, other people's included, at most 600 characters, the newest last, so that the suggestion fits what you answer. They are read with Accessibility after the pause, for that request only, for at most 0.2 seconds; where that isn't enough, fewer messages go, or none. In Slack and Discord it can tell your messages from the others' only when "Your name" (Settings → Privacy) is filled in. Not in Microsoft Teams and Lark, which would have to be woken for it, not in WeChat, which tells no text, and not in mail apps or on web pages. "@ reads the window in front and the Chrome page", on the same page, turns the messages off. See [Privacy](privacy.md).
- **The model:** always AllInOneIME Cloud, whatever AI you picked in Settings → AI for commands (Apple Intelligence,
  Bedrock, your own key, a CLI such as Claude Code). There is no other choice, and no other AI stands in for it. If you
  picked Apple Intelligence or your own key so that your text stays there, Autocomplete is different: it never uses them.
  It is off by default. Turning it on is the choice to send AllInOneIME Cloud your text, so the switch says where it goes,
  on or off: the input menu's item reads "Autocomplete (Beta) · AllInOneIME Cloud",
  with the lines "Each pause sends the text near the caret to …", "In chat apps it can read, such as Slack and WhatsApp, the last messages go too, other people's included" (only while "@ reads the window in front and the Chrome page" is on) and "Hidden words are removed first" (only when hiding sensitive information is on, as for commands); the search's Change: … says the same in its row.
  An answer that takes longer than 3 seconds isn't shown.
- **Sign-in and turning it on** (since 0.7.9; before, autocomplete used the AI picked for commands, or Apple Intelligence):
  - It needs the AllInOneIME sign-in, for everybody. While nobody is signed in, nothing is sent and no suggestion shows.
    The switch is off and says "Sign in to AllInOneIME to use it". Click the switch or the sign-in button: once you are
    signed in, Autocomplete is on, and the AI for commands stays as it was. Cancel, and it stays off.
  - You turn Autocomplete on once on each Mac. If you had it on before 0.7.9, it is off until you turn it on again
    ("Autocomplete now uses AllInOneIME Cloud; turn it on again"). Changing the AI for commands doesn't turn it on or
    off. Signing in to AllInOneIME anywhere but at Autocomplete's switch doesn't turn it on: if it was on, turn it on
    again. The settings search's Change: … counts as turning it on: its row says where the text goes.
  - Suggestions have their own daily allowance and never use up a command's requests. When it is used up, no more is sent
    until midnight UTC, and the switch says "Today's suggestions are used up". When the service has trouble, nothing
    shows, and it waits at least a minute before it asks again.
- **Each app:** in an app where none of the last 30 suggestions was taken it stops by itself and says so once (kept on
  this Mac, with the rest of what it learns); turning Autocomplete off and on again (here, or through the search's
  Change: …) starts every app over. Code editors (Xcode, VS Code, Cursor, JetBrains…, where Tab indents and takes their
  own completion) are off. An app set to always or never in an earlier version keeps it (see
  [Per-app settings](settings.md#per-app-settings-new)); that choice is this Mac's own, as the switch is: it doesn't sync; with Autocomplete off, an app set to always sends nothing.
- **What it counts**, only on this Mac: suggestions shown and taken, how much of what was shown went in, how long they took
  to come up (90% within … ms), Tabs undone right away, apps where it stopped, times it was turned off within a day, the
  tokens the service read. The input menu's Autocomplete item and the menu bar panel show the first lines.
- The violet text sits on the caret's line as the candidate panel finds it, on the line's baseline, in the field's own font,
  and stops at the field's edge where Accessibility tells the field's frame; too close to it for a few of its
  characters, it doesn't show at all, and Tab is the app's. Where a text field doesn't tell where its
  caret is, or tells two places more than a line apart, the suggestion is a line of the candidate panel instead ("Tab").
  Where it can't read its text (WeChat), what you typed into it since it took the focus stands in; a click forgets it.

### Answers in violet (new)

With Autocomplete on, what you just typed can have an answer of its own. It shows at once, in the same violet, and takes
the same keys: **Tab** puts it in, Esc or typing on leaves it. It is worked out on this Mac: no AI is asked and nothing
you typed is sent. Two things come from the network: the exchange rates, and, if you signed in before this
version, your email, asked once of AllInOneIME Cloud. It runs in the same places as Autocomplete, only at the
end of the line.

| You type | Violet text |
|---|---|
| `3+5=` | `8`. A sum answers only after `=`. In apps with the Mac's own text field (TextEdit, Notes, Mail) macOS answers it, so the input method doesn't. |
| `下周三`, `in 3 days` | The date |
| `3pm PST`, `美西时间下午3点` | The time where you are |
| `5 miles`, `5英里` | Metric: `8 km` |
| `1766448000` | The date and time of a Unix timestamp |
| `300 EUR`, `300美元`, `3万日元` | The amount in the currency of the Mac's region (nothing when it is that one already). `300 USD to TWD`, `300美元换成日元` name another. `$100` and `100元` give nothing |
| `my email is`, `我的邮箱是`, `我的邮箱` | The email you signed in to AllInOneIME with |
| `link:`, `链接：`, `网址：`, `看这里：` | The link you copied last, from clipboard history, for 30 minutes |
| `15% of 230`, `30% off 200`, `2300 的 15%`, `399 打八折` | The result |
| `480 split 3 ways`, `480 三个人分` | What each one pays |
| `9am to 5pm`, `9:30 到 11:15` | How long that is |
| `days until Christmas`, `离春节还有`, `离6月1日还有` | The days left. Mother's Day, Father's Day and Thanksgiving go by the Mac's region (Father's Day is August 8 in Taiwan); where their date isn't known, as Mother's Day in the UK, nothing shows |
| `3200 元，大写：` | The amount in capitals, `叁仟贰佰元整` |

- Tab always adds the answer after what you typed, in every app: `3+5=8`, `5 miles (8 km)`. Nothing you typed is replaced.
- One space typed after it keeps the answer, and no second space is added. The next key takes it down.
- No answer rather than a doubtful one: an amount right after another number gives nothing (`12/29 300 USD`), nor does a
  time where only the end says pm and the start could be either (`1:00-3:00pm`; write `1pm-3pm`).
- **Rates** are by [ExchangeRate-API](https://www.exchangerate-api.com). The table is downloaded when you type an amount
  with a currency, once a day at most (after a failure, again after an hour at the earliest), and is kept on this Mac. A table older than seven days is not used. Bank and card
  rates differ.

- **Holidays of other countries** (new, off by default): turn on **Settings → Typing → Autocomplete → Count down to holidays in Calendar**, and
  the holiday calendars you subscribe to in the Mac's Calendar app count too: `days until Juneteenth`, `离海の日还有`. Add a
  country in Calendar with File → New Holiday Calendar. macOS asks for access as you turn it on, not before.
  - A name works as Calendar shows it, in any letter case, in simplified or traditional characters. Entries for days off
    around a holiday (`国庆节（休）`) are not counted as the holiday.
  - When two countries hold a holiday of the same name on different days, the day of the Mac's region counts; when that
    isn't known, nothing shows.
  - Subscribed calendars whose name says holidays are turned on by themselves. The others are listed under the switch, off.
  - While it is off, or a name isn't in your calendars, the days built in are used.

Ten answers of one kind in a row not taken in an app stop that kind there. Turn Autocomplete off and on to start over.

### A promise offers a reminder (new)

Write what you will do and when, such as `I'll send you the quote tomorrow at 3pm`, and stop for a moment. A label after
the caret offers a reminder. **Tab** adds it to Apple Reminders; your text does not change. Esc or typing on leaves it.
macOS asks for access to Reminders the first time you press Tab. The sentence is read on this Mac only, and is not sent
to an AI for this. Questions, what someone else will do and promises with no time offer nothing.

## Suggestions and Code (new)

Rows in the candidate panel as you type, from plugins and, in Code, from the language you code in; **⏎** or **Tab** puts
one in.
They take the place of [autocomplete](#autocomplete-beta-new)'s violet text while they show.

- **Your own program:** a custom command of type `suggestions` is a source too, its prefix and its items yours: a program
  that prints `match⇥title⇥url` lines ([Suggestions from a program of your own](own-commands.md#suggestions-from-a-program-of-your-own-new)).
  It's used by its prefix alone, never from the @ command list.
- **Script extensions (0.6.7.1):** a script extension's command can be a source as a plugin's completions are: one line
  in its script, `# @allinoneime.completion {"prefix": "TCK-", "list": true}`, or `"completion"` in its bundle's
  `extension.json`. Its script prints the items, run in the background with `ALLINONEIME_COMPLETION=load` (and, with
  `query`, `query` and what follows the prefix as its one argument); it's on by default (0.6.7.2): your own extension's
  as it loads, an extension source's once you add the source. Its switch is in Settings → Commands, under the command,
  which says it runs the script in the background and, with `query`, gets what you type after the prefix, with its last
  refresh, items, last error and Refresh now; one you turn off stays off. Being on pins the extension and, as for a
  plugin, its `query`, prefix, `queryMinChars` and `compare`. A change to an extension of your own never turns it off,
  nor an update from an extension source you marked **Trust its updates**. From any other source, a change to any file
  of the source's repository (not only the bundle) or to those terms turns it off again, and Settings says so, and one
  an update adds waits for you; a repository of more than 2,000 files or 20 MB can't be checked, so its suggestions
  can't be on.
  The example bundle `bookmarks` has one: `bm.sw` → `[Swift](https://www.swift.org)`
  ([docs/extensions.md §11](extensions.md#11-completions)).
- **Plugins' completions:** a plugin declares what it completes after a prefix, `#12` for `@github`'s issues, or a whole
  12-digit AWS account id with no prefix. Its list is kept on this Mac (loaded again every 15 minutes or so while you
  use it, never when you haven't for a week), and some also look up what you type, from 2 characters after the prefix,
  so a brand-new issue shows too. Every item that matches is a row, up to 100: the ones you picked before first (by how
  often and how recently), then the source's order. The panel shows 5 at a time; with more, the footer says which
  (`6–10 / 23`, as in the command list). The footer names the source, and the list's age when it's older than 10
  minutes. It works in English and in pinyin: `#`
  typed while pinyin is composed puts the words in and starts the token; a prefix of letters and a dash (`PROJ-`) typed
  in pinyin goes in as typed once its dash is typed (its letters aren't made Chinese), and the digits after it are
  typed. What you typed stays as typed; only the rest goes in (`#12` and the row `#1234 Fix login` add `34 Fix login`).
  A row whose text doesn't start with what you typed (a Markdown link, `[Fix login](https://…)`) takes its place
  instead, the prefix too, as one change you can undo, where the app tells where its text is; in a terminal it puts in
  its source's next choice (the number). Whether a row shows is its item's match alone.
- **Keys:** the same for every kind of row, in every app (chat apps, browsers, code editors and terminals too) and every
  input (English, pinyin when nothing is being composed, Code), as in the command list: while the rows show, the keys
  are AllInOneIME's first. The first row that puts something in is chosen from the start, drawn selected; ↓ ↑ move it,
  and past the last row shown (or the first) the rows scroll by one, round from the last to the first; the wheel or the
  trackpad over the panel moves the chosen row too, as in the command list (it stops at the first and the last row),
  and a click inserts the row clicked; ⏎ or Tab inserts the chosen one, always a row you can see.
  → or Esc hides the rows (nothing else happens; in Code the word you're typing goes in as typed),
  and keys are the app's again until what you type
  changes: in Slack, `#12` then ⏎ inserts the issue, and `#12` → ⏎ sends `#12` as typed. Digits never pick a row: they
  go on typing (`#7` then `1` is `#71`). A key the rows take never reaches the app too, in Slack, Chrome, Google Docs,
  VS Code and other apps built on Chromium or Electron as well: ⏎ doesn't send the message, ↑ doesn't move the caret.
  Pinyin's own candidates while it composes are as always (⏎ puts in the
  letters, Space picks). No rows in launchers, remote desktops, virtual machines, SSH clients and password managers.
- **Turning them on:** **Suggestions** in Settings → Commands → Scripts, Sources and Suggestions, on unless you turn it off, covers plugins', script
  extensions', Suggestions commands' and Code's rows; they show once there is a source (a plugin's completions, a script
  extension's, a Suggestions command, or Code). A plugin's completions are on once you install it, and one installed
  before 0.6.7.2 the first time 0.6.7.2 finds it; each has a switch in Settings → Commands, under the plugin's Settings (last refresh,
  items, last error, Refresh now; its preferences, passwords in the keychain), and one you turn off stays off, through
  updates and restarts. A plugin update that changes the hosts it reaches, its prefix, whether it looks up what you type
  and from which character on, how it compares (`compare`) or its script turns them off until you turn them on again
  (Settings says so under it); a source an update adds is off until you turn it on. **Suggestions** in the input menu turns them all off
  or on; an app at Off under "In these apps" has none (see [Per-app settings](settings.md#per-app-settings-new)). An app with No AI still has them: no AI is involved (a plugin's lookup still goes to
  its hosts there). With `#` as the magic key, a source after `#` can't work (Settings says so).
- **In the @ list or not:** a plugin or a script extension command with suggestions (`@github`) is an @ command too.
  To keep only its suggestions, turn off **Show in the @ list** under it in Settings → Commands, next to its suggestions
  switch (on by default; shown only for one that has suggestions): it's then out of the @ command list, and `@github`
  typed is just text, as a name no command has is; its suggestions are as before, with their own switch. Its name stays
  its own. In the config: `hiddenFromCommandList`, this Mac's own. A Suggestions command is never in the list.
- **What a row inserts:** what its source says (a plugin's `insert`, per class of app: `@github` puts in `#1234 Fix
  login` in documents and the link too in chat apps; a custom command's Insert), unless you choose otherwise in Settings
  → Commands → Scripts, Sources and Suggestions → **Insert**, under the Suggestions switch (hidden until you change it: search Settings for it), for every source: **Default** (each source's own), **With title**
  (`#1234 Fix login`), **With title and link** (`#1234 Fix login https://github.com/…/issues/1234`) or **Markdown link**
  (`[Fix login](https://github.com/…/issues/1234)` in the place of the `#12` you typed; its `{arg}`, `#1234`, in a terminal), the
  same in every app, terminals and code editors too; an item without a title or a link goes in with what it has. An app can have its
  own under "In these apps" (Add App…, Remove) or in the input menu's This App, over the one everywhere: links in Slack,
  titles in Mail; or **Off**, no suggestion rows in that app at all (plugins', Suggestions commands' and Code's). "ID
  only" (`#1234`) is no longer offered: a config that has it, everywhere or for an app, keeps it,
  and Settings shows it with Restore Default. Code's rows never change with it, and only what you haven't typed goes in,
  as always (a Markdown link takes its place). In the config: `suggestionsInsert` (`"title"`, `"titleAndLink"`,
  `"markdownLink"`, or `"id"` from before; absent: the source's), and `suggestionsInsert` in an app's profile (`"source"` too); both sync with your settings, unlike the
  Suggestions switches (an app's Off is `"suggestions": false` in its profile, this Mac's own).
- **Code:** an input, after your input languages and apart from them. Add it on Settings → Typing with **Add…** →
  Code (its chip comes after the languages, "Code · Python") and pick its coding language: Python, Java, Go, TypeScript, JavaScript, C or C++. A language
  whose pack isn't installed downloads it first, from the language library, checked against its signed list, as an input
  language's pack does (its progress and any failure on the page); the packs installed, each removable, and the library
  are in Code's section, under the chips. A tap of Shift goes through your inputs: the languages, then Code (Chinese → English → Code). The input
  menu lists Code with its language ("Code (Python)") and changes it; an app can learn to start in Code (see
  [Per-app settings](settings.md#per-app-settings-new)); the menu
  bar icon shows `{}` while it's the input. In Code you type letters as in English, but nothing you type is learned as
  an English word and there's no autocomplete. The word you're typing is held on the candidate box's top line, as after the magic key, until
  you pick a row (it goes in its place), hide the rows (→ or Esc: it goes in as typed) or end the word (a space, a mark,
  a bracket, an arrow, ⏎ or Tab with no row chosen, a shortcut: it goes in, then the key does what it does in the app),
  so ↑↓ on the rows never move the caret too in Google Docs, Slack, VS Code and other apps; ⌫ takes back its last
  letter. A word starts with a letter or `_` (a number goes straight in); in terminals and password fields the letters
  go straight in as before. From two letters on the rows offer that one language's keywords,
  built-ins and snippets and the words already in the field (`de` → `def`, `define_task`), each saying what it is
  (`function`, `keyword`, `built-in`). ⏎ inserts the chosen row at once, as in an IDE, in every app (the keys above);
  in code editors and terminals a snippet puts in its name only. Elsewhere a snippet goes in with its line breaks, its
  later lines indented as the line you're on, the caret at the first place to type: its first placeholder, left empty
  for you to type (`def ():`, the caret after `def `), or its body where that comes first (`try:`). No AI writes code.
  Translate as You Type doesn't run in Code.
- **Privacy:** a plugin's script never sees what you type, the app or the field, only, for a lookup you turned on, what
  follows its prefix (sent to the hosts it lists). The lists, what you type and the lookups are never logged, sent to the
  AI, learned as English words or synced; the lists are cached in `~/Library/Caches/AllInOneIME/suggestions/` (readable
  only by you) and deleted when you turn their source off. The rows you pick are remembered on this Mac only, without
  the field's own words. Never during secure input or in a password field AllInOneIME can tell (without Accessibility a
  few aren't told: see Troubleshoot).

## Clipboard history (new)

**⌃V** shows the text and images you copied lately, the last 20 (5 to 100 in the config file), in the rows panel the
suggestions use, and puts in the one you choose.

- **The rows:** newest first, the first chosen: it's what's on the clipboard now, so ⌃V ⏎ is the ⌃V you had. Each row
  is the text's first line, with "+3 lines" or its length and how long ago you copied it. 5 show at a time; with more,
  ← → turn the page and the footer says which show (`Clipboard · 1–5 / 20`). The same text copied again moves to the
  top, once. Point at a row, or choose it with ↓ ↑, and more of it shows beside the panel: an image larger, and a text
  that its row shows only the start of (more than one line, or a line cut short with "…") as you copied it, up to 12
  lines, indentation and blank lines inside kept, with a line under it saying how long it is or what didn't fit ("8 more
  lines not shown · 20 in all").
- **Keys:** the same in every app and input, as in a command's list: ↓ ↑ choose (the wheel or the trackpad too), ⏎ or
  Tab puts the chosen one in, ← → turn the page (the first row of the new one chosen), Esc hides the panel, and so does
  → when the rows fit on one page. With a filter typed, → puts the filter in as you typed it and hides the panel, the
  keys the app's again (→ itself goes on to the app, as after `@abc`; in a terminal it only ends the list), however many rows match (↓ ↑ past the page's end show the others). Digits never pick: they filter, as letters do. A click puts in the row clicked.
- **Filter (0.7.3):** outside a command, what you type filters the rows, however many there are (one or two too):
  letters, digits and punctuation, in any case and width (`12345` finds １２３４５), anywhere in the text. A text with
  Chinese in it is found by its pinyin too, in full or by initials (`nihao` or `nh` finds 你好, `fabu v2` or `fb v2` finds
  发布 v2; ü as `v` or `u`: `lvse` or `luse` finds 绿色), and with Chinese input on
  what you type goes into the filter as letters, no pinyin composed; an image by `image`, `图片` or its size (`1280`). The
  filter shows on the panel's top line and the footer's right says how many match (`Clipboard · 3 matches`, or
  `no match`). Space goes into it once something is typed, ⌫ takes a character back (with nothing typed, Space and ⌫ are
  as before: the panel hides and the key goes on), and ↑↓, ⏎, Tab, ⇧↓ ⇧↑ and a click work on the rows it keeps,
  numbered afresh (↓ ↑ past the page's end show the rest); → puts the filter in as typed and gives the keys back
  (since 0.7.6: it no longer turns the filtered rows' page), ← hides the panel and goes on; Esc hides the panel. Nothing new is read: it searches only what the history keeps. In a
  command (⌃V after `@improve `), a key you type hides the panel and goes on as before.
- **Clean paste:** when a row on the page has Markdown marks or a link with tracking parameters, the footer says
  `⌥ remove formatting` (or `⌥ remove tracking`). Tap ⌥ (press and let go, no other key between) and those rows, and
  the preview beside the panel, show the clean text; ⏎, Tab or a click puts in what shows. Tap ⌥ again for the
  original. Each ⌃V starts with the originals, and neither the clipboard nor the history is changed. Heading, bold,
  italic, strikethrough and code marks go, `[text](link)` becomes `text (link)`, list marks, quotes and tables stay,
  and code is left as it is. Links lose `utm_*`, `fbclid`, `gclid` and a few others of that kind; any parameter not on
  that short list stays. Without Accessibility, apps built on Chromium or Electron and terminals also see the ⌥.
- **Several at once:** ⇧↓ and ⇧↑ choose more from the row you're on; the rows chosen are marked ✓, and ⏎ puts them all
  in, one per line, in the order you copied them (oldest first).
- **What goes in:** the text as you copied it, typed in (the clipboard is unchanged), the way suggestion rows go in, so
  ⏎ in Slack, Chrome and other apps built on Chromium or Electron doesn't send the message. In a terminal, text of more
  than one line or with a tab (a Makefile line, cells copied from a spreadsheet) goes in as one paste (with
  Accessibility allowed, and Paste from Other Apps set to Allow so that your clipboard can be put back), never typed in,
  so the shell neither runs a line nor completes on a tab; without them, on one line with tabs as spaces, and your
  clipboard is left alone. The
  same when your clipboard holds a copy from another device (Universal Clipboard) or one its app is slow to hand over:
  typing never waits for it.
- **The keys stay with the panel, in every app (0.6.8.1):** with Accessibility allowed, the input method takes the keys
  the panel uses (↓ ↑ → Esc ⏎ Tab, and ⌃V that opens it) before any app sees them, so no app acts on them: not Slack's
  page, not a terminal's shell, whatever the app is built with. Without Accessibility, apps built on Chromium or
  Electron and terminals are kept from them by marked text during the key instead (macOS asks for Accessibility once,
  the first time that's needed).
  Suggestion rows work the same way. With Accessibility allowed, if the input method takes more than half a second
  to answer, a letter is still typed, but a panel key or a shortcut doesn't reach the app. Until the input method responds, it still intercepts ⌃V, ⌘V while a
  panel, suggestion or command draft is active, and the panel keys listed above when pressed on their own. Typing and
  shortcuts like ⌘Tab go through.
- **In a command:** ⌃V after `@improve ` (or any command) shows the history too, and the row you choose is appended to
  the command, as ⌃V appended the clipboard before: lines made one, up to 2000 characters; `@note` keeps them, up to
  20000. The list stands beside the command's panel, on its right, so what you typed stays in view: Esc closes the list
  alone, and typing on closes it too. More of a row shows under the list, or at its side. Without room on the right the list is on the
  left, or else under the panel; where a screen has no room for both, it shows alone. `@reply` takes the row as the message to answer. ⌘V in a command is still a direct paste of the clipboard, in every app.
- **Images (0.6.8.2):** an image you copy (a screenshot, Copy Image) is kept too, a row of its own with a thumbnail, its
  size and how large it is ("Image 1280 × 720 · 2.4 MB · 2 min ago"). ⏎ pastes it: it goes on the clipboard, the app's
  own paste key is pressed for you (⌘V in an app, ⌃V in a terminal or a code editor, where Claude Code takes an image),
  and your clipboard is put back once the app has read it. That needs Accessibility (System Settings → Privacy & Security → Accessibility); without it ⏎ puts the
  image on the clipboard, for your own ⌘V. Without Paste from Other Apps set to Allow (or with a copy from another
  device or a slow app on it, as above), your clipboard can't be read to be put back: the image is pasted and stays on
  the clipboard. In a command, ⏎ on it reads it as a screenshot (`@reply`). ⇧↓ ⇧↑ put in the
  texts selected only. An image on the clipboard the history doesn't have (it isn't recording, or didn't keep it: over
  10 MB, marked, or copied on another device through Universal Clipboard) is the first row, "Image on the clipboard",
  pasted the same way. ⌃V right after a copy shows the panel at once, the copy at the top (its file is written after);
  an image copied a moment before is "Image on the clipboard" until it is kept, within a second.
- **⌃V again** while the panel shows pastes as the app does (0.6.8.2): ⌘V in an app (Slack's and WeChat's ⌃V paste
  nothing), ⌃V in a terminal or a code editor (VS Code, Cursor, JetBrains, Xcode…), so ⌃V ⌃V is still vim's block
  selection and the shell's "type the next key as is"; without Accessibility, ⌃V as it is. In a command, ⌃V ⌃V appends the clipboard at once.
- **Text and images:** the plain text of what you copy (rich text's too), or the image when an image is what you copied;
  never files or colours, never an image over 10 MB (as PNG) or 40 million pixels, never text or an image copied on
  another device (Universal Clipboard: ⌃V shows its text as the first row, "on the clipboard"), never what a password
  manager or clipboard tool marks as concealed, transient or auto-generated, nothing copied in a password manager
  (1Password, Bitwarden, Apple's Passwords, Keychain Access …, the same check once a second), nothing copied during secure input (a
  password field; checked once a second: a copy is dropped when secure input was on at the check that finds it or the
  one before, so secure input turned on and off again between two checks can go unseen), nothing blank, nothing over
  100,000 characters.
- **Paste from Other Apps:** recent macOS asks before an app reads the clipboard. AllInOneIME records a copy only while
  it may read the clipboard without asking: System Settings → Privacy & Security → **Paste from Other Apps** → set
  AllInOneIME to **Allow**. AllInOneIME is listed there once macOS has asked about it: press ⌃V in a text field once and
  allow it. Until then nothing is recorded and macOS is never asked in the background; ⌃V still shows what's on the
  clipboard now (read then, so macOS may ask), with a row saying how to keep a history (⏎ on it opens that page), and in
  a command ⌃V is as before. Settings → Typing → Clipboard history says when it isn't recording, with a button to that
  page.
- **Where it's kept:** on this Mac only, in `~/Library/Application Support/AllInOneIME/clipboard-history.json`, readable
  only by your user account and left out of backups (a file it can't read in full is moved aside beside it,
  `clipboard-history-unreadable-….json`, never written over). Never synced, never sent to an AI or anywhere. **Clear
  History** on Settings → Typing deletes it, and any file moved aside. The first time the panel shows, its footer says so.
- **Turning it off:** Settings → Typing → **Clipboard history** (on by default; there's no input-menu item). Off, ⌃V is
  as before 0.6.8 (in a command it appends the clipboard, elsewhere it goes to the app) and the history is deleted.
  It keeps the last 20; `clipboardHistoryLimit` in the config sets another number, 5 to 100 (a lower one drops the
  oldest at once), and Settings then shows it with Restore Default. In the config: `clipboardHistory` and
  `clipboardHistoryLimit`, this Mac's own (never synced).

## Where the text you are typing shows

What you're typing (pinyin, a command such as `@improve …`, a note) shows only on the top line of the candidate box, with its cursor, in every app: nothing is shown in the text field until you pick, insert or run it. A click in the same app while you type (anywhere in it, in the same field too), or closing the window or tab, drops the pinyin not yet picked, so nothing of it is left behind. When the field loses the focus any other way (a click in another app, a notification or a dialog takes it, ⌘Tab, the page moves it), the panel hides and what you were typing is kept for that field (pinyin, the `@` list's text, a command you haven't run): back in the field it is there again as it was and you go on typing; if you type in another field instead, it is dropped. It comes back only in the field it was typed in, which the input method tells through macOS Accessibility: where it can't tell (Accessibility not allowed for AllInOneIME, or a page that doesn't tell its fields apart), it is dropped rather than shown in another field. WeChat, which never tells its fields, is the exception: with Accessibility allowed, the draft comes back to its chat box. In Electron apps (Obsidian, Slack), whose fields macOS learns of only once an assistive app asks for them, the input method asks for them (once while the app runs, with Accessibility allowed) and goes by the field told; where the app still tells none, when you left and when you come back, the draft comes back too, as in WeChat. It never comes back in a password field, and it is dropped when you switch to another input source, when the screen locks or the Mac sleeps, and after ten minutes.
