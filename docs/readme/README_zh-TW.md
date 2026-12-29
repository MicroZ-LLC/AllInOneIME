<div align="center">

[English](../../README.md) · [简体中文](../../README.zh-CN.md) · **繁體中文** · [日本語](README_ja.md) · [한국어](README_ko.md) · [Français](README_fr.md) · [Deutsch](README_de.md) · [Español](README_es.md) · [Português (Brasil)](README_pt-BR.md) · [Italiano](README_it.md) · [Русский](README_ru.md) · [Tiếng Việt](README_vi.md) · [ไทย](README_th.md) · [Bahasa Indonesia](README_id.md) · [हिन्दी](README_hi.md) · [العربية](README_ar.md) · [Türkçe](README_tr.md)

*這是英文 README 的翻譯；兩者有出入時，以[英文版](../../README.md)為準。*

<br>

<img src="../../Resources/AppIcon.png" width="112" alt="AllInOneIME 圖示">

# AllInOneIME

## 輸入 `@`，再打任何內容。

**在任何 App 中，輸入 `@` 和你手邊的任何內容。清單會建議可以怎麼處理，最可能的排在最前面。按 ⏎ 就完成了。**

**[下載](https://allinoneime.com/download)** · **[使用指南](https://allinoneime.com/guide/)** · **[網站](https://allinoneime.com)**

[![版本](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#安裝)
[![已通過 Apple 公證](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#安裝)
[![授權：FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](../../LICENSE)

<img src="../media/agent-slack-zh.webp" width="100%" alt="在 Slack 裡輸入 @agent 交代一件事，去忙別的，結果自己回到訊息框。">

**在 Slack 裡輸入 `@agent` 交代一件事，去忙別的，結果自己回到訊息框。**

</div>

## 一個 `@`，什麼都行

<img src="../media/anything-zh.webp" width="100%" alt="一個 @，什麼都行">

算數、打開 App、加提醒、問 AI。不必背指令：清單會寫明按 `⏎` 會做什麼。

## 隨手打一句，挑一句好的

<img src="../media/improve-zh.webp" width="100%" alt="隨手打一句，挑一句好的">

`@improve` 潤飾，`@translate` 翻譯，`@reply` 幫你回訊息。也可以先選取現有的文字，再按魔法鍵。

## 中文裡夾英文，不用切換

<img src="../media/chinese-zh.webp" width="100%" alt="中文裡夾英文，不用切換">

中文支援全拼、雙拼、注音、五筆和速成，也能打英文、法文、韓文和印地文。

## 還有

- **[剪貼簿歷史](../input.md#clipboard-history-new)**：⌃V 顯示你最近拷貝的文字和影像，並填入你選的那一項。
- **[續寫](../input.md#autocomplete-beta-new)**：句子的後續部分以灰色顯示在游標後，按 Tab 填入（測試版）。
- **[自訂指令](../own-commands.md)**：在設定中新增指令：一段 AI 指示、一個程式、一個網頁、一段文字，或來自程式的建議。

## 0.8.0 新功能

- **[在 Slack 裡用 `@agent`](../guide/commands/agent.md)**：Claude Code 在背景完成後，把結果放回訊息框，由你看過再傳送。在其他 App 裡，點一下完成的工作就會回到當初交代它的地方，結果顯示在游標旁。
- **[按魔法鍵後打中文](../guide/features/typing-chinese.md)**，和平常打字一樣；按 ⏎ 會把字母原樣放進去，中文句子裡打英文不用切換。像 `xswl` 這樣按 ⏎ 送出的字母會被記住。
- **忘了切到中文、打成一串拼音字母**：選取它們，按魔法鍵，再按 ⏎ 就轉成中文，在這台 Mac 上完成，不經過 AI。
- **[鎖住鍵盤](../guide/features/clean-keyboard.md)**（在選單列面板頂端點鍵盤圖像），放心擦；用滑鼠按住螢幕上的鎖 3 秒就解開。
- **[設定](../settings.md)**變成五頁，每頁更精簡，小 ⓘ 說明每個功能的用途。
- **新外觀**：指令面板、選單列面板和設定都換了樣子，游標會投出一束柔和的光。

[全部更新](../../CHANGELOG.zh-CN.md)

## 安裝

1. [下載](https://allinoneime.com/download)並打開，按兩下 **Install AllInOneIME**。需要 macOS 14 以上，Apple 晶片和 Intel 都可以。
2. 接著把 AllInOneIME 加入輸入方式一次（系統設定 → 鍵盤 → 文字輸入 → 輸入方式 → 編輯⋯ → + → **英文** → AllInOneIME），再用 Ctrl+Space 切換到它。第一次啟動會要求它所需的「輔助使用」權限。加入輸入方式、第一次啟動、更新、解除安裝和從原始碼建置：[安裝詳情](../install.md)。

## 設定 AI

登入 AllInOneIME Cloud，每天免費 200 次。也可以用你自己的：Claude、Gemini、OpenAI 相容服務、Amazon Bedrock、這台 Mac 上的 Apple Intelligence，或你已經在用的 CLI，例如 Claude Code。[設定 AI](../ai-setup.md)

## 隱私

打字都在本機完成。只有在你刻意送出時（對指令按執行鍵），或透過你開啟且明說會傳送文字的功能（例如續寫）時，文字才會傳出，而且只傳給為它指定的 AI 供應商或服務。記錄檔不記下你打的內容。[隱私](../privacy.md)

## 更多

- [使用指南](https://allinoneime.com/guide/)
- [哪些 App 可以使用](../app-support.md)
- [詳細參考（英文）](../README.md)
- [常見問題與疑難排解](https://github.com/MicroZ-LLC/AllInOneIME/wiki)
- 如何建置、測試和修改 AllInOneIME：[開發詳情](../development.md)，以及 [AGENTS.md](../../AGENTS.md)（每項變更都遵守的規則）。

## 授權

Copyright © 2026 MicroZ LLC。原始碼依 [Functional Source License 1.1](../../LICENSE)（FSL-1.1-ALv2）公開：除了用於競爭產品之外，可以使用、閱讀、修改和分享。每個版本在發佈兩年後轉為 Apache-2.0。0.6.1 及之前的版本以 GPL-3.0 發佈，仍可依該授權取得。

第三方元件（librime 及其外掛採 BSD-3-Clause；中文語言套件中 rime-ice 的資料和 Lua 腳本採 GPL-3.0，速成的資料採 LGPL-3.0，這些都不在 App 中；注音的資料 rime-bopomofo、rime-terra-pinyin、rime-stroke 和 rime-essay，以及五筆的 rime-wubi，採 LGPL-3.0）列於 [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md)。
