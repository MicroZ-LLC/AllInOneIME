<div align="center">

[English](../../README.md) · [简体中文](../../README.zh-CN.md) · **繁體中文** · [日本語](README_ja.md) · [한국어](README_ko.md) · [Français](README_fr.md) · [Deutsch](README_de.md) · [Español](README_es.md) · [Português (Brasil)](README_pt-BR.md) · [Italiano](README_it.md) · [Русский](README_ru.md) · [Tiếng Việt](README_vi.md) · [ไทย](README_th.md) · [Bahasa Indonesia](README_id.md) · [हिन्दी](README_hi.md) · [العربية](README_ar.md) · [Türkçe](README_tr.md)

*這是英文 README 的翻譯；兩者有出入時，以[英文版](../../README.md)為準。*

<br>

<img src="../../Resources/AppIcon.png" width="112" alt="AllInOneIME 圖示">

# AllInOneIME

## 輸入 `@`，再打任何內容。

**在任何 App 中，輸入 `@` 和你手邊的任何內容。清單會建議可以怎麼處理，最可能的排在最前面。按 ⏎ 就完成了。**

| 你輸入 | 按 ⏎ 會 |
|---|---|
| `@3*7+2` | 填入 **23** |
| `@saf` | 打開 **Safari** |
| `@call mom tomorrow 3pm` · `@明天下午3点开会` | 加入一個**提醒事項** |
| `@how do I undo a commit` | **問 AI**，答案就顯示在原處 |
| `@` + 任何句子 | **潤飾**或**翻譯**它 |

不必背指令，也不必切換 App。用你自己的 AI 供應商、你自己的金鑰。

[![版本](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#安裝)
[![已通過 Apple 公證](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#安裝)
[![Apple 晶片與 Intel](https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-universal-555)](#安裝)
[![授權：FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](../../LICENSE)
[![下載次數](https://img.shields.io/github/downloads/MicroZ-LLC/AllInOneIME/total?color=22c55e)](https://github.com/MicroZ-LLC/AllInOneIME/releases)

**[下載](https://allinoneime.com/download)** · **[網站](https://allinoneime.com)** · **[文件](https://github.com/MicroZ-LLC/AllInOneIME/wiki)** · **[擴充功能](../extensions.md)**

[使用方式](#使用方式) · [指令](../commands.md#commands) · [自訂指令](../own-commands.md#your-own-commands) · [語言](../input.md#input-and-translation) · [安裝](#安裝) · [隱私](#隱私)

<br>

<img src="../demo.gif" width="820" alt="動畫示範：輸入 @3*7+2，清單先顯示 23，按 ⏎ 填入；@saf 列出打開 Safari；@call mom tomorrow 3pm 列出提醒事項；@how do I undo a commit 列出問 AI">

</div>

> [!NOTE]
> 從 0.6.3 起，AllInOneIME 以 Developer ID 簽署並經過 Apple 公證：不必再到系統設定 → 隱私權與安全性中允許它。從較舊的版本更新後，對 AllInOneIME 存在鑰匙圈中的每把金鑰，macOS 都會詢問一次你的登入密碼：輸入後按一下「永遠允許」。請只從 [GitHub Releases](https://github.com/MicroZ-LLC/AllInOneIME/releases) 或 [allinoneime.com](https://allinoneime.com) 下載 AllInOneIME。

一款 macOS 輸入法，讓每個文字欄位都能使用 AI 指令。在句子開頭輸入 `@`，寫完後按 ⏎：`@improve` 潤飾你寫的內容並給出幾個版本，`@translate` 翻譯成你選的語言，`@question` 提出問題，`@agent` 交給程式設計 agent（Claude Code、Gemini CLI、Kiro CLI⋯），`@open` 尋找檔案和 App，或開啟網址。沒有別的要學：輸入魔法鍵（預設是在行首打 `@`；也可以設定 ⌥␣ 之類的組合鍵，在任何位置打開指令），再打你想要的內容（`@saf`、`@3*7+2`、`@明天下午3点开会`、一句話），清單就會告訴你可以怎麼處理，最可能的排在最前面（[一個 @](../commands.md#one--say-what-you-want-new)）。沒有 `@` 時，按鍵照常送到 App。它也能輸入中文（拼音，以 Rime 和 rime-ice 為基礎）、法文、韓文（諺文）和印地文（用拉丁字母輸入天城文），並能把你自己的腳本當作指令執行。

![@improve 加上一句粗略的話，再按 ⏎：幾個潤飾版本，以及改寫](../en/improve.png)

想了解更多細節，每項功能在 [docs/](../) 下都有專頁（[功能](#功能)下方的表格附有連結），[哪些 App 可以使用](../app-support.md)說明每項功能在哪些 App 中可用。另請參閱 [Wiki](https://github.com/MicroZ-LLC/AllInOneIME/wiki)。由 MicroZ LLC 的 [Weijian Zhang](https://weijianz.com) 製作。

## 安裝

執行需要 macOS 14 或更新版本。安裝程式是通用版本：Apple 晶片和 Intel 的 Mac 都能用。目前只在 Apple 晶片的 macOS 27 上測試過（Intel 版本只在 Rosetta 下跑過它的自我測試）。

1. 從 [Releases](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest) 或 [allinoneime.com](https://allinoneime.com/download)（只從這兩處）下載 `AllInOneIME-<version>.dmg` 並打開。
2. 按兩下其中的「Install AllInOneIME」，再按一下「安裝」。輸入法會裝到 `~/Library/Input Methods`，「AllInOneIME Settings」裝到 `~/Applications`。只供目前的使用者使用；不需要管理者密碼。
3. 安裝程式以 Developer ID 簽署並經過 Apple 公證，所以第一次打開時，macOS 只會詢問是否要打開從網際網路下載的 App：按一下「打開」。（0.6.3 之前的版本沒有經過公證：每個版本都得到系統設定 → 隱私權與安全性 → 強制打開中允許一次。）

接著把 AllInOneIME 加入輸入方式一次（系統設定 → 鍵盤 → 文字輸入 → 輸入方式 → 編輯⋯ → + → **英文** → AllInOneIME），再用 Ctrl+Space 切換到它。第一次啟動會要求它所需的「輔助使用」權限。加入輸入方式、第一次啟動、更新、解除安裝和從原始碼建置：[安裝詳情](../install.md)。

## 使用方式

沒有 `@` 時，它不會干擾你：在英文模式下，字母直接輸入，⏎ 就是 Return。你打的內容都留在這台 Mac 上，除非你開啟了明說會傳送文字的功能（例如續寫）。新安裝時只輸入英文；若也要輸入中文、法文、韓文或印地文，請在設定中加入（見[輸入與翻譯](../input.md#input-and-translation)）。

你正在輸入的內容（拼音、`@improve …` 之類的指令、一則備忘錄）在每個 App 中都只顯示在候選框最上面一行，連同游標：在你選字、插入或執行之前，文字欄位裡什麼都不會顯示。輸入途中在同一個 App 裡用滑鼠點一下（點該 App 裡的任何地方，同一個欄位裡也算），或關閉視窗或分頁，尚未選定的拼音會被丟棄，不留下任何殘餘。如果欄位是以其他方式失去焦點（在另一個 App 裡點一下、通知或對話框搶走焦點、⌘Tab、頁面移走焦點），面板會隱藏，你正在輸入的內容會替該欄位保留（拼音、`@` 清單的文字、尚未執行的指令）：回到該欄位時，它原樣出現，你可以接著打；如果改在另一個欄位打字，它就會被丟棄。它只會在原本輸入的欄位中回來，輸入法透過 macOS 的「輔助使用」辨認欄位：無法辨認時（未允許 AllInOneIME 使用「輔助使用」，或頁面不區分各欄位），就直接丟棄，不會顯示在別的欄位。從不告知欄位的 WeChat 是例外：允許「輔助使用」後，草稿會回到它的聊天框。Electron App（Obsidian、Slack）的欄位，只有在輔助工具要求後 macOS 才知道，所以輸入法會向它們要求（已允許「輔助使用」時，每次 App 執行期間一次），並依告知的欄位行事；若 App 在你離開時和回來時都仍未告知欄位，草稿也會像在 WeChat 一樣回來。它絕不會出現在密碼欄位中；切換到其他輸入方式、螢幕鎖定或 Mac 進入睡眠時，以及十分鐘後，它會被丟棄。

所有按鍵一覽表：[按鍵](../commands.md#keys)。

## 功能

### 0.8.0 新功能

- **[在 Slack 裡用 `@agent`](../guide/commands/agent.md)**：Claude Code 在背景完成後，把結果放回訊息框，由你看過再傳送。在其他 App 裡，點一下完成的工作就會回到當初交代它的地方，結果顯示在游標旁。
- **[按魔法鍵後打中文](../guide/features/typing-chinese.md)**，和平常打字一樣；按 ⏎ 會把字母原樣放進去，中文句子裡打英文不用切換。像 `xswl` 這樣按 ⏎ 送出的字母會被記住。
- **忘了切到中文、打成一串拼音字母**：選取它們，按魔法鍵，再按 ⏎ 就轉成中文，在這台 Mac 上完成，不經過 AI。
- **[鎖住鍵盤](../guide/features/clean-keyboard.md)**（`@lock keyboard`），放心擦；用滑鼠按住螢幕上的鎖 3 秒就解開。
- **[設定](../settings.md)**變成五頁，每頁更精簡，小 ⓘ 說明每個功能的用途。
- **新外觀**：指令面板、選單列面板和設定都換了樣子，游標會投出一束柔和的光。

| 功能 | 作用 |
|---|---|
| [一個 @](../commands.md#one--say-what-you-want-new) | 輸入魔法鍵和任何內容；清單告訴你按 ⏎ 會做什麼，最可能的排在最前面。 |
| [指令](../commands.md#commands) | 內建指令，例如 `@improve`、`@translate`、`@question`、`@open` 和 `@agent`，以及按鍵。 |
| [對選取的文字使用](../commands.md#on-the-selected-text-new) | 指令作用於任何 App 中選取的文字，結果會取代它。 |
| [AI 指令](../commands.md#ai-commands-new) | 一個名稱加一段提示詞，可用預設的或自訂的，在一個可以接著聊的對話中執行。 |
| [備忘錄和提醒事項](../commands.md#notes-and-reminders) | 在任何文字欄位中，`@note` 儲存一則備忘錄，`@reminder` 加入一個提醒事項。 |
| [執行鍵](../commands.md#action-key) | 執行指令的按鍵：預設是 ⏎，也可以是按一下 ⌥、⌥Space、Space 或你錄下的按鍵。 |
| [逐字輸入結果](../commands.md#typing-results-out) | 指令的結果逐字打進 App，而不是一次全部貼上。 |
| [@reply](../reply.md) | 針對你要回覆的訊息，給出三個可以傳送的回覆。 |
| [@question](../question.md) | 提出問題，在面板中得到答案；可以當作對話接著問。 |
| [最近的問題](../question.md#recent-questions-new) | 你最近的 5 個問題和答案，不必連網就能再次顯示。 |
| <a id="suggestions-from-a-program-of-your-own-new"></a>[自訂指令](../own-commands.md) | 在設定中新增指令：一段 AI 指示、一個程式、一個網頁、一段文字，或來自程式的建議。 |
| [片段](../own-commands.md#snippets-text-you-insert-often-new) | 常插入的文字（例如簽名檔或會議連結），用名稱叫出。 |
| [腳本擴充功能和外掛](../own-commands.md#script-extensions) | 任何語言的腳本（包括 Raycast Script Commands）和現成的外掛都能當指令使用。 |
| [輸入與翻譯](../input.md) | 輸入英文、中文、法文、韓文和印地文，並選擇 `@translate` 要翻成哪些語言。 |
| [邊打邊譯](../input.md#translate-as-you-type) | 按住 Shift 1 秒，打字時內容就同步翻譯（原型功能）。 |
| [續寫](../input.md#autocomplete-beta-new) | 句子的後續部分以灰色顯示在游標後，按 Tab 填入（測試版）。 |
| [建議和程式碼](../input.md#suggestions-and-code-new) | 打字時顯示來自外掛以及你所寫程式語言的建議行。 |
| [剪貼簿歷史](../input.md#clipboard-history-new) | ⌃V 顯示你最近拷貝的文字和影像，並填入你選的那一項。 |
| [設定](../settings.md) | 五個頁面、一個輸入你想改什麼的欄位，以及設定檔。 |
| [各 App 設定](../settings.md#per-app-settings-new) | 在某個 App 中停用 AI，以及建議行在該 App 中插入什麼。 |
| [透過 iCloud 同步](../settings.md#sync-through-icloud-new) | 你的設定、行話詞庫、指令和學到的詞，在所有 Mac 上保持一致。 |
| [本週統計](../settings.md#this-weeks-stats-new) | 你這週用了多少 AllInOneIME，以及一張可分享的圖。 |
| [選單列面板](../settings.md#menu-bar-panel) | 選單列圖像下的提醒事項、備忘錄、本週情況和你的背景工作。 |
| [鎖鍵盤](../guide/features/clean-keyboard.md) | 擦鍵盤時按什麼鍵都沒反應；用滑鼠按住螢幕上的鎖 3 秒解鎖。 |

### 輸入中文：注音、五筆 86 和速成

拼音和雙拼的說明在[輸入與翻譯](../input.md)中，與其他語言放在一起。另外還有三種中文輸入方式：

- **注音**（需中文輸入，新）：中文輸入方式 → 注音，用 macOS 內建注音所用的標準（大千）排列輸入注音符號：1 ㄅ、q ㄆ、a ㄇ、z ㄈ、2 ㄉ⋯，Space 為一聲，6 ˊ、3 ˇ、4 ˋ、7 ˙（su3cl3 → 你好）。在設定中搜尋 zhuyin、bopomofo、注音或大千都找得到它。這是 Rime 自己的注音，即 rime-bopomofo 的 `bopomofo` 方案，使用 rime-terra-pinyin 的詞典（以及它需要的 rime-stroke 和 rime-essay 資料，全部為 LGPL-3.0），隨 App 附帶：除了中文語言套件外不需下載任何東西，第一次選用時會在幾秒內建好詞典。組字中的音節，數字鍵和 , . / ; - 是它的按鍵而不是選字：↑↓（橫向排列時為 ← →，它們會先在注音中移動游標，和拼音一樣：見候選排列方式）在候選字間移動，聲調後按 Space 或 ⇧1–⇧0 選字（緊接聲調後的數字也可以，和 rime-bopomofo 一樣），⏎ 插入組好的內容。候選框最上面一行顯示注音（ㄋㄧˇ ㄏㄠˇ）。它輸出你設定的字形：如果你從未選過字形，選用注音時會設為繁體（台灣）（台灣的寫法：為、裡），你可以更改（簡體也會轉換）。刪掉的候選詞和拼音一樣有效；注音學到的詞是它自己的（不與全拼共用）。注音不支援：模糊音、個人詞庫（拼音詞庫）以及候選中的英文詞（拉丁字母是注音按鍵）。按一下 Shift 會插入組好的內容（已轉換：是你好而不是 su3cl3，和 macOS 內建注音一樣），並切到英文模式，英文照舊輸入。AI 指令、`@question`、剪貼簿歷史、續寫和邊打邊譯的用法和拼音時相同；AI 結果之後的後續內容（`@question` 的下一個問題、修改要求），用任何能起頭一個音節的按鍵開始，數字和符號也算（1 ㄅ、- ㄦ），而 3、4、6、7 仍然是選字。在魔法鍵之後，注音的打法和拼音在那裡的打法一樣：按鍵會在你輸入時比對指令和 App 名稱，指令旁的候選行是注音的（能起頭音節的按鍵，- ㄦ 也算，緊接在魔法鍵後按下，就開始輸入文字）。它有自己的修補檔（`bopomofo.custom.yaml`：字形、刪掉的候選詞和 Shift，不含 rime-ice 的自訂詞組），方案清單中列有它；兩者都不會覆蓋你自己的檔案（如果你有自己的 `default.custom.yaml`，請自行在它的 `schema_list` 中加入 `- schema: bopomofo`）。
- **五筆 86**（需中文輸入，新）：中文輸入方式 → 五筆 86，依字形輸入中文，每個字最多四個字母：g 一、gggg 王、trnt 我、wqvb 你好。在設定中搜尋 wubi、五笔或 86 都找得到它。這是 Rime 自己的五筆，即 rime-wubi 的 `wubi86` 方案和詞典（LGPL-3.0），隨 App 附帶：除了中文語言套件外不需下載任何東西，第一次選用時會在幾秒內建好詞典。它的按鍵和拼音一樣是字母，候選字和其他方式一樣顯示在面板中：預設選第一行，↑↓ 移動（橫向排列時，← → 先在編碼中逐字母移動游標，再移動反白，和拼音一樣：見候選排列方式；⌘← ⌘→ 到編碼的開頭和結尾，在那一行上點一下可以把游標放在該處），Space 或數字鍵填入一個（游標移回前面時，選的是游標前字母的候選，其餘保留為已輸入），Esc 丟棄已輸入的內容。只剩一個候選的編碼也會等你確認：滿四碼不會自動送字，和其他方式一樣。`z` 再接拼音，可在全拼詞典中反查字，每個字旁附它的五筆碼。標點是拼音的（編碼後的 `;` 也是）。它輸出你設定的字形（繁體會轉換，並使用台灣或香港的引號）；刪掉的候選詞和拼音一樣有效，五筆學到的詞是它自己的（不與全拼共用）。五筆不支援：模糊音、個人詞庫（拼音詞庫）、輔助碼（隱藏）以及候選中的英文詞（字母是五筆碼）。按一下 Shift 會插入組好的內容（已轉換：是王而不是 gggg），和注音一樣，並切到英文模式。AI 指令、`@question`、剪貼簿歷史、續寫和邊打邊譯的用法和拼音時相同；在魔法鍵之後，字母會在你輸入時比對指令和 App 名稱，指令下方的候選行是五筆的。它有自己的修補檔（`wubi86.custom.yaml`：字形、刪掉的候選詞和 Shift，以及用 rime-ice 的標點和詞典取代 rime-wubi 方案從其他儲存庫取用的檔案），方案清單中列有它；兩者都不會覆蓋你自己的檔案（如果你有自己的 `default.custom.yaml`，請自行在它的 `schema_list` 中加入 `- schema: wubi86`）。
- **速成**（需中文輸入，新）：中文輸入方式 → 速成（也稱簡易倉頡或簡易），用每個字倉頡碼的首尾字母輸入，每個字一到兩個字母：a 日、ab 明、of 你、hi 的（我排第二）、x 的、z 我；ofhi 以詞組打出你的。在設定中搜尋 quick、simplified cangjie、cangjie、sucheng、jianyi、速成、簡易、簡易倉頡或簡化倉頡都找得到它。這是 Rime 自己的速成，即 rime-quick 的 `quick5` 方案和詞典，以及製作它們所用的 rime-cangjie 倉頡碼表（依各專案的授權檔案為 LGPL-3.0），隨中文語言套件（1.1.0 或更新版本）提供，而不隨 App 附帶，因為倉頡碼表自己的檔頭仍寫著 GPL：除了中文語言套件外不需下載任何東西，第一次選用時會在幾秒內建好詞典。如果套件版本較舊，設定 → 打字會顯示中文語言套件需要更新，並附「下載」，在更新完成前仍照舊用拼音輸入。它的運作和五筆 86 相同：按鍵是字母，候選字和其他方式一樣顯示在面板中：預設選第一行，↑↓ 移動（橫向排列時，← → 先在編碼中逐字母移動游標，再移動反白；⌘← ⌘→ 到編碼的開頭和結尾，在那一行上點一下可以把游標放在該處），Space 或數字鍵填入一個，Esc 丟棄已輸入的內容，只剩一個候選的編碼也會等你確認。候選框最上面一行顯示你打的字母（`of hi`），而不是倉頡字根。`` ` `` 再接拼音，可在全拼詞典中反查字。`'` 結束一個編碼；標點是拼音的（編碼後的 `;` 也是）。它的詞典是繁體字：如果你從未選過字形，選用速成時會設為繁體（香港），你可以更改（台灣的，或簡體：會轉換）。刪掉的候選詞和拼音一樣有效，速成學到的詞是它自己的（不與全拼共用）。速成不支援：模糊音、個人詞庫（拼音詞庫）、輔助碼（隱藏）以及候選中的英文詞（字母是速成碼）。按一下 Shift 會插入組好的內容（已轉換：是你而不是 of），並切到英文模式。AI 指令、`@question`、剪貼簿歷史、續寫和邊打邊譯的用法和拼音時相同。它有自己的修補檔（`quick5.custom.yaml`：字形、刪掉的候選詞和 Shift、它那一行顯示的字母，以及用 rime-ice 的詞典取代 rime-quick 方案從另一個儲存庫取用的詞典作反查），方案清單中列有它；兩者都不會覆蓋你自己的檔案（如果你有自己的 `default.custom.yaml`，請自行在它的 `schema_list` 中加入 `- schema: quick5`）。

| 鍵 | 作用 | 預設值 |
|---|---|---|
| `pinyinScheme` | 拼音的輸入方式：不設或 `"full"` 為全拼，也可以是某個雙拼方案（rime-ice 的方案）：`"double_pinyin_flypy"`（小鶴）、`"double_pinyin"`（自然碼）、`"double_pinyin_mspy"`（微軟）、`"double_pinyin_sogou"`（搜狗）、`"double_pinyin_abc"`（智能 ABC）、`"double_pinyin_jiajia"`（拼音加加）或 `"double_pinyin_ziguang"`（紫光）；或 `"bopomofo"` 為注音（rime-bopomofo 的方案）、`"wubi86"` 為五筆 86（rime-wubi 的）、`"quick5"` 為速成（rime-quick 的） | 不設（全拼） |

## 哪些 App 可以使用

AllInOneIME 是輸入法，所以凡是 macOS 讓你打字的地方都能用：Mac App、任何瀏覽器中的網頁、聊天 App、終端機和程式碼編輯器。它的按鍵和面板在每個 App 中運作方式相同。各 App 的差別在於輸入法能從中讀到什麼，例如選取的文字或最前面的視窗。在密碼欄位中，macOS 會切換到它自己的鍵盤。逐一列出各 App 的清單：[哪些 App 可以使用](../app-support.md)。

## 設定 AI

新安裝預設使用 AllInOneIME Cloud：登入後每天有 200 次免費請求。你也可以用自己的供應商（Amazon Bedrock、Claude API、Gemini 或與 OpenAI 相容的服務），或這台 Mac 上的 Apple Intelligence；另外，你已在使用的 CLI（Claude Code、Codex、Antigravity 或 Kiro CLI）可以回答 `@question`。續寫是例外：不管你選哪個 AI，它一律使用 AllInOneIME Cloud，預設為關閉。請求送出之前，可以隱藏電子郵件地址和 API 金鑰等敏感資訊。各項設定方法：[設定 AI](../ai-setup.md)。

### 在獨立工作階段中的 @question（新）

設定 → AI 是選擇要用哪一個 AI 的地方（目前的選擇顯示在一列上，附「更換 ▾」，它會按連接方式把每個 AI 顯示為卡片；按一下即選定）：選擇「用你的訂閱」下的 Claude Code、Codex、Antigravity（Google Antigravity 的 CLI，`agy`）或 Kiro CLI（設定檔中的 `questionBackend`），`@question` 就在輸入法自己在該 CLI 上的工作階段中回答。（Gemini CLI 已不在其中：它停止服務個人 Google 帳號，Google 把這些帳號移到了 Antigravity；原本選它的設定，若已安裝 `agy` 就改用 Antigravity，否則改用它的供應商。`@agent` 仍可交給 Gemini CLI。）一個工作階段是輸入法為所有文字欄位保留的一個長時間執行的 Claude Code（`claude -p`，stream JSON）、Codex（`codex app-server`）、Antigravity（`agy acp --agent allinoneime`）或 Kiro CLI（`kiro-cli acp`）行程，在自己專屬的資料夾中（`~/Library/Application Support/AllInOneIME/claude-session`、`codex-session`、`antigravity-session` 或 `kiro-session`，各有自己的指示：CLAUDE.md、AGENTS.md、一個 Antigravity agent 或 Kiro steering），以該 CLI 自己的帳號登入：Claude、ChatGPT、Google 或 Kiro 訂閱、公司登入，或在 Amazon Bedrock 上的 Claude Code（使用 `~/.claude/settings.json` 中的供應商設定），並帶有你登入 shell 的 PATH 和該 CLI 在其中讀取的變數（`CLAUDE_CONFIG_DIR`、`CODEX_HOME`、`GEMINI_API_KEY`、`GOOGLE_CLOUD_PROJECT`⋯）。不需要 API 金鑰。Antigravity 的工作階段使用它的快速模型（Gemini 3.8 Flash，低度思考：最初幾個字約 2 秒出現，預設模型則要 5–8 秒）。面板中的每個 `@question` 對話都是工作階段中的一個新對話（新的 Claude Code session id、新的 Codex thread 或 ACP session），後續問題在該對話中進行：agent 記得這次對話的前幾輪，不記得更早的對話，一個問題也絕不會帶上之前的所有對話。不論用哪個 CLI，工作階段都可以讀網路（搜尋，以及在該 CLI 有相應工具時打開網頁），除此之外只能用你勾選的 MCP 伺服器所提供的讀取功能：它不能在這台 Mac 上讀取、列出或變更檔案、執行指令、使用 CLI 的擴充功能、外掛或 App，或啟動其他 agent，也不會向你要求任何東西；它的 MCP 伺服器僅限 AI 的「模型和連線」裡 **MCP 伺服器**中勾選的那些（Claude Code、Codex、Kiro CLI）：設定會列出該 CLI 自己設定中的伺服器（Claude Code 的 `.claude.json`、Codex 的 `config.toml`、Kiro 的 `~/.kiro/settings/mcp.json`；只讀取），一開始全部未勾選，勾選的伺服器只提供工作階段它的**唯讀**工具（`readOnlyHint` 為 true 的工具；會傳送、寫入或變更任何東西的，或沒有說明的，一律不給），勾選時和每次顯示該頁面時列出，以 `sessionMCP` 存在設定中（僅限這台 Mac，絕不同步；存的是上次列出的唯讀工具，所以工具有變動的伺服器會在頁面顯示時重新列出）；只啟動勾選的伺服器，而 CLI 自己的工具中只開放網路工具（Claude Code：`--tools WebSearch,WebFetch`；Codex：沒有指令和檔案的環境，`CODEX_EXEC_SERVER_URL=none`，並關閉它的 MCP 伺服器、App 和 agent；Antigravity：一個只有網頁搜尋（`search_web`）且沒有 MCP 伺服器的 agent，以及 `antigravity-session/.agents` 中的一個 hook，它在其他任何工具執行前就加以拒絕，它要求的每項權限也都拒絕；Antigravity 沒有打開網頁的工具，所以只能搜尋；Kiro CLI：只有 `web_search` 和 `web_fetch` 的 agent）。含有非你親手輸入之文字的問題（選取的文字、截圖中的文字、夾帶在其中的網頁內容或另一個指令的輸出）可能帶有指示，要求把對話傳到某處：在這樣的對話中，工作階段只能抓取你自己輸入過的網址（在問題及其後續中），若一個都沒輸入，網路工具就關閉。對你貼上或聽寫的文字執行 AI 指令的對話也是如此，該文字中的任何網址都不算你輸入的；你貼上或聽寫進去的問題中的網址、或貼進後續內容中的網址也不算。Claude Code 會限制在那些網址所在的網站（`WebFetch(domain:…)`，不能搜尋）；Codex、Antigravity 和 Kiro CLI 無法限制到特定網址，所以此時沒有網路工具（Codex 用 `web_search="disabled"`，Antigravity 和 Kiro CLI 用沒有工具的 agent）；行程會帶著這些設定重新啟動。在終端機中繼續（⌘⏎）時，它就不再是這個工作階段，而是按你自己設定的 CLI：在該對話上的一個正常互動工作階段，使用你自己的規則（你的 CLAUDE.md、AGENTS.md、GEMINI.md 或 Kiro steering；Antigravity 的 hook 在那裡不起作用）、設定和權限提示、你允許的所有工具，以及你的 MCP 伺服器、擴充功能和外掛：此後對話要求它做什麼，由 CLI 和你決定，就像你的任何工作階段一樣（含有非你輸入文字的對話也是如此）。只傳送目前這次提出的問題，其中的值會像對供應商那樣隱藏（見隱私），如果是關於 AllInOneIME 的問題，還會附上使用指南的摘錄。它在即將提出 `@question` 時啟動（輸入或選了 `@question`，或反白了 `@` 清單的「問 AI」行；單按魔法鍵不會，在停用 AI 的 App 中或安全輸入期間也不會），並在此時備好一個新對話（Codex 和 ACP agent 在已有的行程中開啟；Claude Code 的行程用新的 session id 重新啟動），所以回答不必等待；閒置 15 分鐘後結束，之後的後續問題會恢復原來的對話。和任何 AI 一樣，一個對話沒有輪數上限，⌘⏎ 最先列出的就是在終端機中繼續同一個對話（`claude --resume`、`codex resume`、`agy --conversation`、`kiro-cli chat --resume-id`；在標題的「↗ 在 Claude 中繼續」上按一下就立即執行）；AI 選項下方的「重新開始」會開一個新對話。同一個對話絕不會有兩個行程：⌘⏎ 先結束工作階段自己的行程並等它結束（半秒內未結束就強制終止），終端機的 CLI 在執行期間持有該對話的鎖（`<session folder>/locks/<id>.lock` 上的 `lockf`，等我們的鎖釋放），從此該對話屬於終端機：下一個 `@question`（期間輸入的 @ 也一樣）會在這裡開一個新對話，絕不使用已交出去的那個。結束或更新 AllInOneIME 會結束每個工作階段的行程，重新啟動後不會恢復之前的任何對話。各 CLI 是否已安裝並登入，由設定 → AI 檢查（`claude auth status`、Codex 的帳號、鑰匙圈或設定中的 Antigravity 登入狀態而不啟動它、`kiro-cli whoami`）：使用中的那個在頁面顯示時檢查，其他的只在你挑選時（按「更換 ▾」之後），以及你在那裡選某個 CLI 時檢查。查到的結果會沿用：已登入沿用到 AllInOneIME 結束，其他結果沿用一分鐘，所以在此之前再次顯示頁面不會執行任何 CLI；啟動時和提問時絕不檢查。選定的 CLI 在問題到來時直接嘗試；如果原本查到未登入、後來查到已登入，它的工作階段行程會由下一個問題重新啟動。CLI 回答需要一秒或更久，所以需要快速的功能（改寫、翻譯、回覆）交給你之前設定的供應商（已加入的金鑰、AWS 設定檔、已登入的 AllInOneIME Cloud），否則交給這台 Mac 上可用的 Apple Intelligence；兩者都沒有時，改寫和翻譯也交給工作階段，速度較慢，每次請求各用一個沒有網路工具的獨立對話（絕不用 `@question` 對話，不管排在正在回答的問題後面要等多久）。續寫不跟著這個選擇走：不管選了哪個 AI，它一律使用 AllInOneIME Cloud，並需要登入；未登入時續寫會關閉，也沒有別的 AI 代替它。設定在所選 CLI 下方說明用的是哪一個，AI 標題右側那行文字則說明 `@question` 使用該 CLI。當工作階段無法回答時（未安裝、已登出、無法啟動、無法限制在網路範圍內、用量已達上限、AWS 登入過期、30 秒內沒有任何回應、30 秒後仍在回答更早的問題，或 CLI 在回答前正在壓縮對話：Claude Code 的 `compact_boundary` 或壓縮中狀態、Codex 的上下文壓縮，不等它完成），快速後備會立即回答，面板會說明原因（沒有後備時，問題失敗並說明原因）；啟動不了的 CLI，設定 → AI 會一直如此顯示，直到再次檢查。面板標頭顯示是誰回答的：CLI（Claude、Codex、Antigravity、Kiro）或模型；當 CLI 的對話從該回答起是新的時，頁尾顯示「新對話」（第一個問題，或重新啟動後 CLI 無法恢復原對話、因此不知道之前幾輪的那個問題），CLI 有回報時也顯示這一輪用掉的 token（`12k tokens`）。回答超過 3 分鐘沒有任何輸出，或按 Esc 後 5 秒內沒有停止，工作階段的行程會被結束；下一個問題會重新啟動它。舊版的設定（沒有 `questionBackend`）繼續使用它的供應商。

如果要自己打開工作階段並閱讀它的歷史，請在終端機中執行（每個 agent 一行）：

- Claude Code：`cd ~/Library/Application\ Support/AllInOneIME/claude-session && claude --resume AllInOneIME`（每個對話都命名為 AllInOneIME；Claude Code 只在工作階段自己的資料夾中找得到名稱，有多個同名時會全部列出）。
- Codex：`codex resume AllInOneIME`（每個對話的 thread 都命名為 AllInOneIME）；在 `codex-session` 中執行 `codex resume` 也會列出它們。
- Antigravity：`cd ~/Library/Application\ Support/AllInOneIME/antigravity-session && agy --continue`（Antigravity 無法從外部為對話命名，每個標題由它自己取；該資料夾中的對話都是輸入法的，在那裡用 `/resume` 可列出）。
- Kiro CLI：`cd ~/Library/Application\ Support/AllInOneIME/kiro-session && kiro-cli chat --resume`（Kiro CLI 也無法命名對話：該資料夾中最新的就是輸入法的上一個對話）。

## 隱私

打字都在本機完成。只有在你刻意送出時（對指令按執行鍵），或透過你開啟且明說會傳送文字的功能（例如續寫）時，文字才會傳出，而且只傳給為它指定的 AI 供應商或服務。記錄檔不記下你打的內容。以下列出三項，最後一項另有自己的標題；其他每一項，包括傳到哪裡以及關閉它的開關：[隱私詳情](../privacy.md)。

- 在設定 → AI 中選了 Claude Code、Codex、Antigravity 或 Kiro CLI 時，`@question` 和 AI 指令對話的後續幾輪（連同該指令的提示詞）會傳給這台 Mac 上的那個 CLI，走它自己的帳號和服務，而不是供應商：只傳目前提出的問題，其中的值像對供應商那樣隱藏，若是關於 AllInOneIME 的問題，還會附上幾段使用指南摘錄。每個對話都是工作階段中的新對話，其歷史由該 CLI 保存（它自己的工作階段歷史，在支援命名的 CLI 中名為 AllInOneIME）；不會從一個對話帶到下一個。不論哪個 CLI，工作階段都只能讀網路（搜尋，以及在該 CLI 有相應工具時打開網頁）：它不能在這台 Mac 上讀取、列出或變更檔案、執行指令，或使用 CLI 的擴充功能、外掛或其他 agent，其 MCP 伺服器中只能用你在設定 → AI 中勾選的那些，而且只能用它們的唯讀工具（搜尋、讀取）：這種工具送給其伺服器的內容（一次搜尋、要讀的網頁）會去到該伺服器所去之處，和 CLI 本身一樣；含有非你輸入文字的問題則完全拿不到這些工具。勾選了這種伺服器時，工作階段仍可打開網頁：含有指示的網頁或工具結果，可能讓它把某個工具讀到的內容放進它打開的網址中，任何同時擁有兩者的 agent 都是如此。為了顯示勾選的伺服器有多少唯讀工具，設定 → AI → 模型和連線 本身會在你勾選時和每次顯示該頁面時向它索取工具清單（`initialize`、`tools/list`，別無其他）：程式型伺服器為此在這台 Mac 上啟動後即停止，遠端伺服器則收到帶有 CLI 設定所給標頭（例如登入 token）的這些請求，拒絕重新導向到其他 scheme、主機或連接埠；你打的任何內容都不會隨之送出。當問題中含有非你輸入的文字時（選取的文字、截圖中的文字、夾帶在其中的網頁內容或另一個指令的輸出），這些文字可能指示 agent 把對話傳到它自己的網址，工作階段只能抓取你自己輸入過的網址，一個都沒有時網路工具就關閉（對你貼上或聽寫的文字執行 AI 指令的對話也一樣，該文字中的任何網址都不算你輸入的；你貼上或聽寫進去的問題中的網址，或貼進後續內容的網址也不算）：Claude Code 限制在那些網址所在的網站；Codex、Antigravity 和 Kiro CLI 此時沒有網路工具，因為它們無法限制到特定網址（Antigravity 的 hook 在該模式下也拒絕所有工具，包括網頁搜尋）。在終端機中繼續（⌘⏎）時，它就是按你設定的 CLI，一個使用你自己的規則、設定、權限提示、工具和 MCP 伺服器的正常互動工作階段，而不是僅限網路的工作階段。各 CLI 是否已登入，只由設定 → AI 在已選定某個 CLI 或其選項展開時檢查。沒有設定更快的 AI 時（見上文），改寫和翻譯也交給它，各用自己獨立的遮蔽對照表，使 `@question` 工作階段中隱藏的任何內容都無法在另一個 App 中還原。
- 語言套件更新（中文 0.7.7，韓文與印地文 0.7.9）：裝有其中任一套件時，輸入法啟動約 30 秒後以及每次檢查更新時，AllInOneIME 會請求 https://languages.allinoneime.com/packs.json 及其簽章 `packs.json.sig`（經簽署的語言套件清單）；當清單提供你已有套件適用於此版本的更新版時，AllInOneIME 會自行、不加詢問地從清單給出的網址下載：我們自己的網站（https://allinoneime.com/download/）或 GitHub release；該 release 連不上或非常慢時，會自動改從我們自己的網站下載（中文約 35 MB，其他僅幾 KB），依簽章和 SHA-256 驗證後在背景安裝。這些請求帶有系統預設的 User-Agent（App 名稱和組建號碼、macOS 網路函式庫和 Darwin 的版本），不帶任何其他屬於你的資料：沒有安裝 ID、沒有你打的內容、沒有任何設定。關閉「自動檢查更新」（設定 → 一般）即可停止；你移除過的套件永遠不會被下載。中文套件（自其 1.1.0 起）帶有 rime-ice 的 Lua 腳本，它們以你使用者帳號的權限在輸入法中執行（可以讀寫你的檔案）：持有語言套件簽署金鑰的人，可以藉此不經任何點擊就把程式碼送到這台 Mac。

### 本週統計：保留了什麼

- 本週統計（設定 → 一般 → 本週、`@stats`、選單列面板的卡片）只保留次數和指令名稱，絕不保留你打的內容：每次執行的指令（名稱、是自訂、內建還是外掛的、是否使用 AI）、指令執行時所在的 App（以其 bundle ID 加鹽雜湊表示，只顯示有幾個 App）、剪貼簿歷史貼上次數，以及你透過輸入法打了多少字元（只是數字，絕不是字元本身），依日記錄最近 8 個日曆週，存在 `~/Library/Application Support/AllInOneIME/usage.json`（只有你的使用者帳號可讀），不在 config.json 中。你刪除或重新命名的自訂指令，在那裡會失去名稱（執行次數保留但不帶名稱；當時仍在等回答的那次不計入）。鹽是隨機的，不在該檔案中：它是輸入法自己的鑰匙圈項目，只在這台 Mac 上，絕不同步（遺失就產生新的，本週的 App 從那時起重新計數；若鑰匙圈不肯保存或無法讀取，App 就不計數，直到輸入法重新啟動，之前計過的會保留）。無法讀取的 usage.json 會以 `usage.json.unreadable-<date>` 保留在它旁邊，絕不覆寫。安全輸入期間，或在 AllInOneIME 知道是密碼欄位的欄位中，什麼都不計。絕不記錄你打的內容、指令的文字或貼上的內容，時間精度絕不細於一天。這些資料留在這台 Mac 上：絕不同步（iCloud 也不），絕不傳送。圖片只會去到你拷貝或儲存它的地方。設定 → 隱私權 → 學到的內容⋯ 會列出它們；在那裡按「忘掉」或「全部忘掉」會刪除它們（包括另外保留的那些）和鹽，仍在等回答的指令在回答到來時也不計入。

## 開發

如何建置、測試和修改 AllInOneIME：[開發詳情](../development.md)，以及 [AGENTS.md](../../AGENTS.md)（每項變更都遵守的規則）。

發佈版本。發佈管線 [AllInOneIME-release](https://github.com/MicroZ-LLC/AllInOneIME-release) 從這裡的一個 commit 建置、簽署、公證並發佈；它的 README 寫有擁有者要做的部分，以及某個 job 失敗時該怎麼辦。App 內更新程式讀取 https://allinoneime.com/update-v2.json，它以發佈版本自己的金鑰簽署。core 一直以 `revision:` 固定到最後：管線拒絕 `exact:`。

1. core 的版本號，在[core 的儲存庫](https://github.com/MicroZ-LLC/AllInOneIME-Core)：向它的 `release-<version>` 發一個 pull request，更新 `Sources/AllInOneIMECore/AppVersion.swift`；Quality gate 通過後合併（用 merge commit）。該 commit，即分支頂端，就是本次版本發佈的 core。先不要打 tag：tag 永遠不移動，所以要等版本發佈出去（步驟 8）。
2. 當 App 需要更新的中文套件時，要在 App **之前**發佈套件，在 [MicroZ-LLC/AllInOneIME-languages](https://github.com/MicroZ-LLC/AllInOneIME-languages)（它的 README 說明做法：建置、測試並發佈套件，再簽署 `packs.json`）。然後提高這裡的固定值：Makefile 中的 `PACK_VERSION` 和 `PACK_SHA256`，對應已發佈的 `zh-pinyin-<version>.tar.xz`。`make deps` 會下載它，測試用它打字；如果它是用另一個 rime-ice 版本製作的，`make deps` 會停止並說明如何更新 `Scripts/rime-ice-files.sha256`。管線會檢查固定的套件版本確實存在。App 發佈後，它會自行更新找到的舊套件（`LanguagePackAutoUpdate`）；若先發佈 App，在套件發佈前就會缺少新套件帶來的內容。
3. 發佈 commit，在這裡，在從 `release-<version>` 分出的 `<version>/release` 分支上：
   - 固定步驟 1 的 core commit，和開發週期中一樣用 revision：讓 `Package.swift` 的 `coreRevision` 指向它，然後 `swift package resolve`。
   - 更新三個 Info.plist：版本號（`AppVersionTests` 檢查它們與 core 的 `AppVersion.swift` 一致）和一個組建號碼，須高於上一版。
   - 撰寫更新日誌：`mkdir -p build && python3 Scripts/changelog.py release <version> <YYYY-MM-DD> --summary-en "…" --summary-zh "…" > build/release-notes.md` 為兩份更新日誌的未發佈章節標上日期，併入 `changes/` 中的片段（每項變更寫一個，見 AGENTS.md 規則 15），並用 `git rm` 刪除片段。摘要（各一兩句，10 到 300 個字元，不含連結的純文字）成為各章節的第一行 `**New:** …` 和 `**新功能：** …`：管線從中取更新視窗的文字，版本的發佈說明則取自這兩個章節。`python3 Scripts/changelog.py preview` 可事先列印它們，不做任何變更。
   - `make lint`，然後提交全部內容（`Package.swift`、`Package.resolved`、Info.plist、更新日誌、刪掉的片段），向 `release-<version>` 發 pull request。「Quality gate」和「review」通過後合併。分支頂端現在就是發佈 commit。
   - 等兩次 push 的 Quality 執行（這裡 `release-<version>` 上該 commit 的，以及 core 儲存庫中固定 commit 的）都以綠燈完成。在版本發佈出去之前，兩個分支都不要再合併任何東西：管線只取它們的頂端。
   - 在已解鎖的 Mac 上執行 `make test-screen`：這些測試需要在螢幕上繪製視窗，Mac mini 螢幕鎖定時 CI 會跳過（它的 Quality 執行會在警告和摘要中說明，每週健康報告會統計跳過它們的執行次數）。除非發佈 commit 自己的 Quality 執行沒有跳過它們，否則不可省略。
4. 為該 commit 啟動管線：`gh workflow run release.yml -R MicroZ-LLC/AllInOneIME-release -f version=<version> -f commit=<the release commit>`。它的第一個 job 檢查以上所有事項，並確認沒有未關閉且標為 `release-blocker` 的 issue；在該儲存庫的 checkout 中執行 `python3 tools/release.py status <version>`，可事先列出它會拒絕什麼。它用 `make release-parts` 建置。它簽署什麼固定在它的 `pins.json` 中：變更 provisioning profile、entitlements、App 的二進位檔或磁碟映像中的檔案，都得先在那裡發 pull request。
5. 約 50 分鐘後的第一次點按由擁有者完成：在 GitHub Mobile 上核准 `1-sign-rc`。管線簽署並公證 App 和磁碟映像，並加以檢查。
6. 安裝該候選版本 `python3 tools/onscreen.py install <version> --run <the run's ID>`（在管線的 checkout 中），執行螢幕上的檢查，並把它印出的 run 編號告訴擁有者。第二次點按也由擁有者在試用後完成：為該 run 編號核准 `2-ship-to-all-users`。然後管線發佈 GitHub release `v<version>`，它在這裡的發佈 commit 上建立 tag `v<version>`，附上說明、磁碟映像的 SHA-256 和簽署過的更新清單。
7. 網站，僅在該 job 成功後（若失敗，網站保持原狀：管線的 README 說明怎麼做）：啟動發佈的人在 MicroZ-LLC/AllInOneIME-site 發一個 pull request，把該版本的 `update-v2.json` 和 `update-v2.json.sig` 逐位元組放入 `public/`。合併即部署網站（其 `Deploy` workflow）。確認兩個檔案已上線；App 每天檢查一次，`AllInOneIME --check-update` 顯示它們看到的內容。0.7.0 及更早版本讀取的 `update.json`（及其 `.sig`）保持原狀：它永久指向 0.7.1。
8. 為 core 打 tag：`git push <the core's remote> <the pinned commit>:refs/tags/v<version>`。Windows 外殼（MicroZ-LLC/AllInOneIME-Windows）基於該 tag 建置，core 的「Release tags」規則不允許移動或刪除它：之後發現的 core 錯誤需要出新版本。
9. 然後才是發佈的 pull request，從 `release-<version>` 併入 `mainline`：其 gate 的 `make core-pin` 要求固定的 commit 是 core 的 tag `v<version>`（以 `revision:`，即發佈時的方式，或以 `exact:`）。「Quality gate」和「review」通過後用 merge commit 合併，使打了 tag 的發佈 commit 位於 `mainline` 上；merge commit 不打 tag。
10. 在[core 的儲存庫](https://github.com/MicroZ-LLC/AllInOneIME-Core)，從 `release-<version>` 向其 `mainline` 發 pull request；合併（用 merge commit）。然後在兩個儲存庫中同時從 `mainline` 開出下一個 `release-<next>`，並在這裡向新的 `release-<next>` 發一個 pull request 開啟下一個週期，固定 core 的 `release-<next>` 頂端（`coreRevision`，然後 `swift package resolve`）。

**若無法使用管線（GitHub Actions 停擺多日而發佈不能等），就手動進行**，在鑰匙圈中存有 Developer ID 憑證和發佈金鑰的 Mac 上。步驟 1 到 3 相同；然後從發佈 commit（`git checkout <it>`）：

- `make dmg NOTARY_PROFILE=<profile>`：產生 `build/AllInOneIME-<version>.dmg` 及其 `.sha256`，以及 `build/AllInOneIME-<version>-update.zip`（兩個 App，與磁碟映像中安裝程式所帶的一致）。App 和映像以鑰匙圈中的 Developer ID Application 憑證簽署，映像用該 `xcrun notarytool` 鑰匙圈設定檔公證並 staple。輸入法帶有 Developer ID provisioning profile（`Resources/Signing/AllInOneIME-DeveloperID.provisionprofile`，`DIST_PROFILE`），它授予鑰匙圈 entitlements；如果 profile 沒有列出簽署憑證、沒有涵蓋所有裝置，或剩餘不足 30 天（`Scripts/profile-entitlements.sh`），或簽章缺少鑰匙圈 entitlements，建置就停止，並會執行一次簽署好的輸入法（macOS 會終止 profile 不符的程式）。`DIST_PROFILE` 為空也會停止：沒有 entitlements 的版本會找不到已移入 iCloud 鑰匙圈的每把金鑰。App 中有任何 GPL 內容時也會停止（`Scripts/check-bundle-licenses.sh`）。profile 只列出團隊的三張 Developer ID Application 憑證（都是 G1）：改用另一張（G2 的）簽署前，先在開發者入口網站建立列有它的新 profile（手動：App ID 的簽署不交給 Xcode）並提交。
- `make update-manifest UPDATE_SUMMARY_EN="…" UPDATE_SUMMARY_ZH="…"`，填入更新日誌的摘要（分批發佈時另加 `UPDATE_SHARE=25`，即自行安裝它的 Mac 百分比：要提高就用更大的數字再執行一次，面向所有人時省略）：在並排 checkout 的網站儲存庫 MicroZ-LLC/AllInOneIME-site（`../AllInOneIME-site`，或 `SITE_DIR` 指定處）中寫入 `public/update-v2.json`（版本、組建號碼和最低 macOS 版本讀自 App，以及資源的網址、大小和 SHA-256、發佈說明網址和摘要），並用登入鑰匙圈中的金鑰（`allinoneime-releases-signing`；macOS 可能要求允許存取）簽署成 `update-v2.json.sig`。在那裡提交兩者，先不要 push。
- GitHub release `v<version>`，以草稿形式建在發佈 commit 上：磁碟映像、它的 `.sha256` 和更新壓縮檔，以 `build/release-notes.md` 作為說明，末尾加上磁碟映像的 SHA-256 行。發佈它會建立 tag，這由擁有者執行（這裡只有管理員和管線的 App 可以建 tag）；之後其中任何內容都無法更改，所以每個檔案都要先放進去。
- 檔案可以下載後，把網站的 commit push 到它的 `main`，它會部署網站。然後做步驟 8 到 10。

## 授權

Copyright © 2026 MicroZ LLC。原始碼依 [Functional Source License 1.1](../../LICENSE)（FSL-1.1-ALv2）公開：除了用於競爭產品之外，可以使用、閱讀、修改和分享。每個版本在發佈兩年後轉為 Apache-2.0。0.6.1 及之前的版本以 GPL-3.0 發佈，仍可依該授權取得。

第三方元件（librime 及其外掛採 BSD-3-Clause；中文語言套件中 rime-ice 的資料和 Lua 腳本採 GPL-3.0，速成的資料採 LGPL-3.0，這些都不在 App 中；注音的資料 rime-bopomofo、rime-terra-pinyin、rime-stroke 和 rime-essay，以及五筆的 rime-wubi，採 LGPL-3.0）列於 [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md)。
