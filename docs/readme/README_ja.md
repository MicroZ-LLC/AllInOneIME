<div align="center">

[English](../../README.md) · [简体中文](../../README.zh-CN.md) · [繁體中文](README_zh-TW.md) · **日本語** · [한국어](README_ko.md) · [Français](README_fr.md) · [Deutsch](README_de.md) · [Español](README_es.md) · [Português (Brasil)](README_pt-BR.md) · [Italiano](README_it.md) · [Русский](README_ru.md) · [Tiếng Việt](README_vi.md) · [ไทย](README_th.md) · [Bahasa Indonesia](README_id.md) · [हिन्दी](README_hi.md) · [العربية](README_ar.md) · [Türkçe](README_tr.md)

*これは英語版 README の翻訳です。内容に違いがある場合は、[英語版](../../README.md)が正しいものとします。*

<br>

<img src="../../Resources/AppIcon.png" width="112" alt="AllInOneIME のアイコン">

# AllInOneIME

## `@` に続けて、何でも入力。

**どの App でも、`@` と手元の内容を入力してください。できることがリストに、可能性の高い順に並びます。⏎ を押せば完了です。**

**[ダウンロード](https://allinoneime.com/download)** · **[ユーザガイド](https://allinoneime.com/guide/)** · **[Web サイト](https://allinoneime.com)**

[![リリース](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#インストール)
[![Apple の公証済み](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#インストール)
[![ライセンス：FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](../../LICENSE)

<img src="../media/agent-slack-en.webp" width="100%" alt="Slack で @agent に頼んで別のことをしていれば、結果がメッセージ欄に戻ってきます。">

**Slack で `@agent` に頼んで別のことをしていれば、結果がメッセージ欄に戻ってきます。**

</div>

> [!NOTE]
> 日本語入力にはまだ対応していません。macOS 標準の日本語入力で入力し、その文を選択してから `@improve` や `@translate` を使ってください。

## ひとつの `@` で何でも

<img src="../media/anything-en.webp" width="100%" alt="ひとつの @ で何でも">

計算、App を開く、リマインダー、AI への質問。覚えるコマンドはありません。`⏎` で何が起こるかはリストに書かれています。

## ざっと書いて、いいものを選ぶ

<img src="../media/improve-en.webp" width="100%" alt="ざっと書いて、いいものを選ぶ">

`@improve` で推敲、`@translate` で翻訳、`@reply` で返信。すでにある文を選択してマジックキーを押しても使えます。

## 中国語と英語を切り替えなしで

<img src="../media/chinese-en.webp" width="100%" alt="中国語と英語を切り替えなしで">

入力できるのは英語、中国語（ピンイン、双拼、注音、五筆、速成）、フランス語、韓国語、ヒンディー語です。

## ほかにも

- **[クリップボード履歴](../input.md#clipboard-history-new)**：⌃V で最近コピーしたテキストと画像を表示し、選んだものを入力します。
- **[オートコンプリート](../input.md#autocomplete-beta-new)**：文の続きがカーソルの後ろに灰色で表示され、Tab で入力します（ベータ版）。
- **[自分のコマンド](../own-commands.md)**：設定でコマンドを追加：AI への指示、プログラム、Web ページ、テキスト、プログラムからの候補。

## 0.8.0 の新機能

- **[Slack での `@agent`](../guide/commands/agent.md)**：Claude Code がバックグラウンドで作業し、答えをメッセージ欄に戻します。確認して送信するのはあなたです。ほかの App では、完了したタスクをクリックすると依頼した場所に戻り、答えがカーソルの横に表示されます。
- **[マジックキーのあとの中国語入力](../guide/features/typing-chinese.md)**が、ふだんの入力と同じになりました。⏎ を押すと文字がそのまま入るので、中国語の文に英単語を切り替えなしで入れられます。`xswl` のように ⏎ で入れた文字は記憶されます。
- **英語のまま打ってしまったピンイン**：文字を選択してマジックキーを押し、⏎ で中国語に変換します。この Mac の中だけで行われ、AI は使いません。
- **[キーボードのロック](../guide/features/clean-keyboard.md)**（メニューバーパネル上部のキーボードのアイコンから）：掃除のあいだキーを効かなくし、画面の錠を 3 秒押し続けると解除します。
- **[設定](../settings.md)**は 5 ページになり、各ページがすっきりしました。小さな ⓘ が機能の用途を説明します。
- **新しい外観**：コマンドパネル、メニューバーパネル、設定が新しくなり、カーソルがやわらかな光を放ちます。

[すべての変更](../../CHANGELOG.md)

## インストール

1. [ダウンロード](https://allinoneime.com/download)して開き、**Install AllInOneIME** をダブルクリックします。macOS 14 以降が必要です（Apple シリコン、Intel）。
2. 次に、AllInOneIME を入力ソースに一度追加し（システム設定 → キーボード → テキスト入力 → 入力ソース → 編集… → + → **英語** → AllInOneIME）、Ctrl+Space で切り替えます。初回起動時には、必要な「アクセシビリティ」の許可を求められます。追加、初回起動、アップデート、アンインストール、ソースからのビルドについては：[インストールの詳細](../install.md)。

## AI の設定

AllInOneIME Cloud にサインインすると、1 日 200 回まで無料です。Claude、Gemini、OpenAI 互換サービス、Amazon Bedrock、この Mac の Apple Intelligence、すでに使っている CLI（Claude Code など）も使えます。[AI の設定](../ai-setup.md)

## プライバシー

入力はローカルで処理されます。テキストが外に送られるのは、意図して送ったとき（コマンドで実行キーを押す）か、テキストを送ると明記された、あなたがオンにした機能（オートコンプリートなど）を使うときだけで、送り先はその機能で指定された AI プロバイダやサービスのみです。ログには入力内容は記録されません。[プライバシー](../privacy.md)

## その他

- [ユーザガイド](https://allinoneime.com/guide/)
- [使える App](../app-support.md)
- [詳しいリファレンス（英語）](../README.md)
- [よくある質問とトラブルシューティング](https://github.com/MicroZ-LLC/AllInOneIME/wiki)
- AllInOneIME のビルド、テスト、変更の方法：[開発の詳細](../development.md)と、すべての変更が従うルール [AGENTS.md](../../AGENTS.md)。

## ライセンス

Copyright © 2026 MicroZ LLC。ソースは [Functional Source License 1.1](../../LICENSE)（FSL-1.1-ALv2）の下で公開しています。競合製品を除くあらゆる目的で、利用、閲覧、変更、共有できます。各バージョンは、リリースの 2 年後に Apache-2.0 になります。0.6.1 までのバージョンは GPL-3.0 でリリースされ、引き続きそのライセンスで入手できます。

サードパーティのコンポーネント（librime とそのプラグインは BSD-3-Clause。中国語の言語パックの rime-ice のデータと Lua スクリプトは GPL-3.0、速成のデータは LGPL-3.0 で、いずれも App には含まれません。注音のデータ（rime-bopomofo、rime-terra-pinyin、rime-stroke、rime-essay）と五筆の rime-wubi は LGPL-3.0）は、[THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md) に記載しています。
