<div align="center">

[English](../../README.md) · [简体中文](../../README.zh-CN.md) · [繁體中文](README_zh-TW.md) · **日本語** · [한국어](README_ko.md) · [Français](README_fr.md) · [Deutsch](README_de.md) · [Español](README_es.md) · [Português (Brasil)](README_pt-BR.md) · [Italiano](README_it.md) · [Русский](README_ru.md) · [Tiếng Việt](README_vi.md) · [ไทย](README_th.md) · [Bahasa Indonesia](README_id.md) · [हिन्दी](README_hi.md) · [العربية](README_ar.md) · [Türkçe](README_tr.md)

*これは英語版 README の翻訳です。内容に違いがある場合は、[英語版](../../README.md)が正しいものとします。*

<br>

<img src="../../Resources/AppIcon.png" width="112" alt="AllInOneIME のアイコン">

# AllInOneIME

## `@` に続けて、何でも入力。

**どの App でも、`@` と手元の内容を入力してください。できることがリストに、可能性の高い順に並びます。⏎ を押せば完了です。**

| 入力 | ⏎ を押すと |
|---|---|
| `@3*7+2` | **23** を入力 |
| `@saf` | **Safari** を開く |
| `@call mom tomorrow 3pm` · `@明天下午3点开会` | **リマインダー**を追加 |
| `@how do I undo a commit` | **AI に聞き**、答えはその場に表示 |
| `@` + 好きな文 | 文を**推敲**、または**翻訳** |

覚えるコマンドはなく、App の切り替えも不要です。AI プロバイダもキーも、あなた自身のものを使います。

[![リリース](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#インストール)
[![Apple の公証済み](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#インストール)
[![Apple シリコンと Intel](https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-universal-555)](#インストール)
[![ライセンス：FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](../../LICENSE)
[![ダウンロード数](https://img.shields.io/github/downloads/MicroZ-LLC/AllInOneIME/total?color=22c55e)](https://github.com/MicroZ-LLC/AllInOneIME/releases)

**[ダウンロード](https://allinoneime.com/download)** · **[Web サイト](https://allinoneime.com)** · **[ドキュメント](https://github.com/MicroZ-LLC/AllInOneIME/wiki)** · **[拡張機能](../extensions.md)**

[使い方](#使い方) · [コマンド](../commands.md#commands) · [自分のコマンド](../own-commands.md#your-own-commands) · [言語](../input.md#input-and-translation) · [インストール](#インストール) · [プライバシー](#プライバシー)

<br>

<img src="../demo.gif" width="820" alt="アニメーションのデモ：@3*7+2 と入力するとリストの最初に 23 が表示され、⏎ で入力される。@saf では Safari を開く項目、@call mom tomorrow 3pm ではリマインダー、@how do I undo a commit では「AI に聞く」が表示される">

</div>

> [!NOTE]
> 0.6.3 以降、AllInOneIME は Developer ID で署名され、Apple の公証を受けています。システム設定 → プライバシーとセキュリティ で許可する必要はもうありません。以前のバージョンからアップデートしたあと、AllInOneIME がキーチェーンに保存した各キーについて、macOS が一度だけログインパスワードを尋ねます。パスワードを入力して「常に許可」をクリックしてください。AllInOneIME は [GitHub Releases](https://github.com/MicroZ-LLC/AllInOneIME/releases) か [allinoneime.com](https://allinoneime.com) からのみダウンロードしてください。

> [!NOTE]
> 日本語入力にはまだ対応していません。macOS 標準の日本語入力で入力し、その文を選択してから `@improve` や `@translate` を使ってください。

あらゆるテキスト欄で AI コマンドが使える macOS の入力メソッドです。文の先頭に `@` を入力し、書き終えたら ⏎ を押します。`@improve` は書いた文をいくつかのバージョンに磨き上げ、`@translate` は選んだ言語に翻訳し、`@question` は質問し、`@agent` はコーディングエージェント（Claude Code、Gemini CLI、Kiro CLI …）に引き渡し、`@open` はファイルや App を探すか、Web アドレスを開きます。ほかに覚えることはありません。マジックキー（既定では行頭の `@`。どこでもコマンドを開けるように ⌥␣ などのキーの組み合わせも設定できます）に続けて好きな内容（`@saf`、`@3*7+2`、`@明天下午3点开会`、文章）を入力すると、できることがリストに、可能性の高い順に並びます（[ひとつの @](../commands.md#one--say-what-you-want-new)）。`@` がなければ、キー入力は通常どおり App に渡ります。中国語（ピンイン、Rime と rime-ice がベース）、フランス語、韓国語（ハングル）、ヒンディー語（ラテン文字からデーヴァナーガリー）の入力もでき、自分のスクリプトをコマンドとして実行することもできます。

![@improve とラフな一文を入力して ⏎：磨き上げた版と書き換え案](../en/improve.png)

詳しくは、各機能のページが [docs/](../) にあります（[機能](#機能)の表からリンクしています）。[使える App](../app-support.md) には、各機能がどの App で使えるかが書かれています。[Wiki](https://github.com/MicroZ-LLC/AllInOneIME/wiki) もご覧ください。作者は MicroZ LLC の [Weijian Zhang](https://weijianz.com) です。

## インストール

動作には macOS 14 以降が必要です。インストーラはユニバーサルで、Apple シリコンと Intel の両方の Mac で動作します。これまでのテストは Apple シリコン上の macOS 27 だけです（Intel ビルドは Rosetta 上でのセルフテストのみ）。

1. [Releases](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest) または [allinoneime.com](https://allinoneime.com/download) から `AllInOneIME-<version>.dmg` をダウンロードして（ダウンロードはこの 2 か所からのみ）開きます。
2. その中の「Install AllInOneIME」をダブルクリックし、「インストール」をクリックします。入力メソッドは `~/Library/Input Methods` に、「AllInOneIME Settings」は `~/Applications` にインストールされます。このユーザ専用で、管理者パスワードは不要です。
3. インストーラは Developer ID で署名され、Apple の公証を受けているので、初回に macOS が尋ねるのは、インターネットからダウンロードしたアプリを開くかどうかだけです。「開く」をクリックしてください。（0.6.3 より前のバージョンは公証を受けていなかったため、バージョンごとに一度、システム設定 → プライバシーとセキュリティ → このまま開く で許可する必要がありました。）

次に、AllInOneIME を入力ソースに一度追加し（システム設定 → キーボード → テキスト入力 → 入力ソース → 編集… → + → **英語** → AllInOneIME）、Ctrl+Space で切り替えます。初回起動時には、必要な「アクセシビリティ」の許可を求められます。追加、初回起動、アップデート、アンインストール、ソースからのビルドについては：[インストールの詳細](../install.md)。

## 使い方

`@` がなければ、邪魔をしません。英語では文字はそのまま入力され、⏎ は Return です。入力した内容は、テキストを送ると明記された機能（オートコンプリートなど）をオンにしない限り、この Mac から出ません。新規インストールで入力できるのは英語です。中国語、フランス語、韓国語、ヒンディー語も入力するには、設定で追加してください（[入力と翻訳](../input.md#input-and-translation)を参照）。

入力中の内容（ピンイン、`@improve …` などのコマンド、メモ）は、どの App でも候補ボックスのいちばん上の行にだけ、カーソル付きで表示されます。選ぶ、挿入する、実行するまで、テキスト欄には何も表示されません。入力中に同じ App 内でクリックする（App 内のどこでも、同じ欄の中でも）か、ウインドウやタブを閉じると、まだ確定していないピンインは破棄され、何も残りません。それ以外の形で欄がフォーカスを失った場合（別の App でのクリック、通知やダイアログに奪われる、⌘Tab、ページが移動させる）は、パネルが隠れ、入力中の内容はその欄のために保持されます（ピンイン、`@` リストのテキスト、まだ実行していないコマンド）。欄に戻るとそのまま表示され、入力を続けられます。代わりに別の欄で入力すると破棄されます。内容は入力した欄にだけ戻ります。入力メソッドは欄を macOS のアクセシビリティで見分けます。見分けられない場合（AllInOneIME にアクセシビリティを許可していない、またはページが欄を区別しない）は、別の欄に表示するのではなく破棄します。欄を一切知らせない WeChat は例外で、アクセシビリティが許可されていれば、下書きはチャットの入力欄に戻ります。Electron の App（Obsidian、Slack）では、支援アプリが要求して初めて macOS が欄を把握できるため、入力メソッドが要求し（アクセシビリティ許可時、App の起動中に一度）、知らされた欄に従います。離れたときも戻ったときも App が欄を知らせない場合は、WeChat と同じく下書きも戻ります。パスワード欄には決して戻りません。別の入力ソースに切り替えたとき、画面がロックされたり Mac がスリープしたとき、そして 10 分後には破棄されます。

すべてのキーの一覧表：[キー](../commands.md#keys)。

## 機能

### 0.8.0 の新機能

- **[Slack での `@agent`](../guide/commands/agent.md)**：Claude Code がバックグラウンドで作業し、答えをメッセージ欄に戻します。確認して送信するのはあなたです。ほかの App では、完了したタスクをクリックすると依頼した場所に戻り、答えがカーソルの横に表示されます。
- **[マジックキーのあとの中国語入力](../guide/features/typing-chinese.md)**が、ふだんの入力と同じになりました。⏎ を押すと文字がそのまま入るので、中国語の文に英単語を切り替えなしで入れられます。`xswl` のように ⏎ で入れた文字は記憶されます。
- **英語のまま打ってしまったピンイン**：文字を選択してマジックキーを押し、⏎ で中国語に変換します。この Mac の中だけで行われ、AI は使いません。
- **[キーボードのロック](../guide/features/clean-keyboard.md)**（メニューバーパネル上部のキーボードのアイコンから）：掃除のあいだキーを効かなくし、画面の錠を 3 秒押し続けると解除します。
- **[設定](../settings.md)**は 5 ページになり、各ページがすっきりしました。小さな ⓘ が機能の用途を説明します。
- **新しい外観**：コマンドパネル、メニューバーパネル、設定が新しくなり、カーソルがやわらかな光を放ちます。

| 機能 | できること |
|---|---|
| [ひとつの @](../commands.md#one--say-what-you-want-new) | マジックキーに続けて何でも入力。⏎ で何が起こるかを、可能性の高い順にリストが示します。 |
| [コマンド](../commands.md#commands) | `@improve`、`@translate`、`@question`、`@open`、`@agent` などの内蔵コマンドと、キー操作。 |
| [選択テキストに対して](../commands.md#on-the-selected-text-new) | どの App でも選択したテキストにコマンドが働き、結果で置き換えます。 |
| [AI コマンド](../commands.md#ai-commands-new) | 名前とプロンプトの組（プリセットまたは自作）。続けられるひとつの会話の中で実行します。 |
| [メモとリマインダー](../commands.md#notes-and-reminders) | どのテキスト欄からでも、`@note` でメモを保存し、`@reminder` でリマインダーを追加。 |
| [実行キー](../commands.md#action-key) | コマンドを実行するキー。既定は ⏎ で、⌥単押し、⌥Space、Space、または記録したキーも使えます。 |
| [結果のタイプ出力](../commands.md#typing-results-out) | コマンドの結果を一度にではなく、1 文字ずつ App に入力します。 |
| [@reply](../reply.md) | 返信しようとしているメッセージに送れる返事を 3 つ提案。 |
| [@question](../question.md) | 質問すると答えがパネルに表示され、会話として続けられます。 |
| [最近の質問](../question.md#recent-questions-new) | 直近 5 件の質問と答えを、オンラインにせず再表示。 |
| <a id="suggestions-from-a-program-of-your-own-new"></a>[自分のコマンド](../own-commands.md) | 設定でコマンドを追加：AI への指示、プログラム、Web ページ、テキスト、プログラムからの候補。 |
| [スニペット](../own-commands.md#snippets-text-you-insert-often-new) | 署名や会議リンクなど、よく挿入するテキストを名前で呼び出します。 |
| [スクリプト拡張とプラグイン](../own-commands.md#script-extensions) | 任意の言語のスクリプト（Raycast Script Commands も）と既製のプラグインがコマンドとして動きます。 |
| [入力と翻訳](../input.md) | 英語、中国語、フランス語、韓国語、ヒンディー語を入力し、`@translate` の翻訳先を選びます。 |
| [入力しながら翻訳](../input.md#translate-as-you-type) | Shift を 1 秒間押し続けると、入力しながら翻訳されます（試作機能）。 |
| [オートコンプリート](../input.md#autocomplete-beta-new) | 文の続きがカーソルの後ろに灰色で表示され、Tab で入力します（ベータ版）。 |
| [候補とコード](../input.md#suggestions-and-code-new) | 入力中に、プラグインや書いているプログラミング言語からの候補行を表示。 |
| [クリップボード履歴](../input.md#clipboard-history-new) | ⌃V で最近コピーしたテキストと画像を表示し、選んだものを入力します。 |
| [設定](../settings.md) | 5 つのページ、変更したいことを入力する欄、そして設定ファイル。 |
| [App別設定](../settings.md#per-app-settings-new) | ある App では AI を使わない、候補の行がそこで挿入する内容を指定する。 |
| [iCloud で同期](../settings.md#sync-through-icloud-new) | 設定、業界用語リスト、コマンド、学習した単語をすべての Mac で同じに。 |
| [今週の統計](../settings.md#this-weeks-stats-new) | 今週 AllInOneIME をどれだけ使ったかと、共有できるその画像。 |
| [メニューバーパネル](../settings.md#menu-bar-panel) | メニューバーアイコンの下に、リマインダー、メモ、今週の状況、バックグラウンドタスク。 |
| [キーボードのロック](../guide/features/clean-keyboard.md) | キーボードを掃除するあいだ、どのキーも反応しません。画面の錠を 3 秒押し続けると解除します。 |

### 中国語の入力：注音、五筆 86、速成

ピンインと双拼は、ほかの言語とともに[入力と翻訳](../input.md)にあります。ほかに中国語を入力する方法が 3 つあります：

- **注音**（中国語入力が必要、新機能）：中国語の入力方式 → 注音（ボポモフォ）では、macOS 標準の注音と同じ標準（大千）配列で注音符号を入力します。1 ㄅ、q ㄆ、a ㄇ、z ㄈ、2 ㄉ …、Space は第一声、6 ˊ、3 ˇ、4 ˋ、7 ˙（su3cl3 → 你好）。設定の検索では zhuyin、bopomofo、注音、大千 で見つかります。これは Rime 自身の注音で、rime-bopomofo の `bopomofo` スキーマと rime-terra-pinyin の辞書（必要な rime-stroke と rime-essay のデータを含み、すべて LGPL-3.0）を App が同梱しています。中国語パック以外にダウンロードするものはなく、初めて選ぶと数秒で辞書が構築されます。音節の組み立て中は、数字と , . / ; - はそのキーであり、候補の選択ではありません。↑↓（横並びでは ← →。ピンインと同様、まず注音内のカーソルを動かします：「候補の並び」を参照）で候補を移動し、声調のあとの Space か ⇧1–⇧0 で選びます（rime-bopomofo の仕様どおり、声調直後の数字でも選べます）。⏎ は組み立てた内容を挿入します。候補ボックスのいちばん上の行に注音（ㄋㄧˇ ㄏㄠˇ）が表示されます。出力は設定した「字体」に従います。字体を一度も選んでいない状態で注音を選ぶと「繁体字（台湾）」になり（台湾の字形：為、裡）、変更できます（簡体字にも変換されます）。削除した候補はピンインと同様に有効です。注音が学習する単語は専用のもの（全拼とは別）です。注音で使えないもの：あいまいピンイン、個人辞書（ピンインの語彙）、候補内の英単語（ラテン文字は注音キーです）。Shift の単押しは組み立てた内容を変換済みの形で挿入し（macOS 標準の注音と同じく、su3cl3 ではなく 你好）、英語モードになります。英語は従来どおり入力できます。AI コマンド、`@question`、クリップボード履歴、オートコンプリート、入力しながら翻訳はピンインと同じように動きます。AI の結果のあとの続き（`@question` の次の質問、修正の指示）は、音節を始められるキーならどれでも始められます。数字や記号も含みます（1 ㄅ、- ㄦ）。ただし 3、4、6、7 は引き続き候補の選択です。マジックキーのあとでは、ピンインと同じように注音を入力します。キーは入力中にコマンド名や App 名と照合され、コマンドと並ぶ候補行は注音のものになります（音節を始めるキーを、- ㄦ も含め、マジックキーの直後に押すと、そこからテキストの入力になります）。専用のパッチ（`bopomofo.custom.yaml`：字体、削除した候補、Shift。rime-ice のカスタムフレーズは含みません）があり、スキーマ一覧にも登録されます。どちらも自分のファイルを上書きすることはありません（自分の `default.custom.yaml` がある場合は、その `schema_list` に `- schema: bopomofo` を自分で追加してください）。
- **五筆 86**（中国語入力が必要、新機能）：中国語の入力方式 → 五筆 86 は、漢字の形で中国語を入力します。漢字 1 字につき英字は最大 4 つです。g 一、gggg 王、trnt 我、wqvb 你好。設定の検索では wubi、五笔、86 で見つかります。これは Rime 自身の五筆で、rime-wubi の `wubi86` スキーマと辞書（LGPL-3.0）を App が同梱しています。中国語パック以外にダウンロードするものはなく、初めて選ぶと数秒で辞書が構築されます。キーはピンインと同じく英字で、候補はほかの方式と同じくパネルに表示されます。最初の行が選択され、↑↓ で移動し（横並びでは ← → がまずコード内のカーソルを 1 文字ずつ動かし、次にハイライトを動かします。ピンインと同じで、「候補の並び」を参照。⌘← ⌘→ はコードの先頭と末尾へ移動し、その行をクリックするとそこにカーソルが置かれます）、Space か数字で 1 つ入力し（カーソルを戻した状態では、カーソルより前の文字の候補が入り、残りは入力されたまま）、Esc で入力を破棄します。候補が 1 つだけのコードでもあなたの操作を待ちます。ほかの方式と同じく、4 文字で自動的に確定することはありません。`z` に続けてピンインを入力すると、全拼の辞書で漢字を引け、各漢字に五筆コードが併記されます。句読点はピンインと同じです（コードのあとの `;` も）。出力は設定した「字体」に従います（繁体字は変換され、台湾または香港の引用符を使います）。削除した候補はピンインと同様に有効で、五筆が学習する単語は専用のもの（全拼とは別）です。五筆で使えないもの：あいまいピンイン、個人辞書（ピンインの語彙）、補助コード（字形、非表示）、候補内の英単語（英字は五筆コードです）。Shift の単押しは、注音と同様に組み立てた内容を変換済みの形で挿入し（gggg ではなく 王）、英語モードになります。AI コマンド、`@question`、クリップボード履歴、オートコンプリート、入力しながら翻訳はピンインと同じように動きます。マジックキーのあとでは、英字は入力中にコマンド名や App 名と照合され、コマンドの下の候補行は五筆のものになります。専用のパッチ（`wubi86.custom.yaml`：字体、削除した候補、Shift、および rime-wubi のスキーマが他のリポジトリから取るファイルの代わりに rime-ice の句読点と辞書）があり、スキーマ一覧にも登録されます。どちらも自分のファイルを上書きすることはありません（自分の `default.custom.yaml` がある場合は、その `schema_list` に `- schema: wubi86` を自分で追加してください）。
- **速成**（中国語入力が必要、新機能）：中国語の入力方式 → 速成（簡易倉頡、簡易とも呼びます）は、各漢字の倉頡コードの最初と最後の文字で入力します。漢字 1 字につき英字 1～2 つです。a 日、ab 明、of 你、hi 的（我 は 2 番目）、x 的、z 我。ofhi は 你的 をフレーズとして入力します。設定の検索では quick、simplified cangjie、cangjie、sucheng、jianyi、速成、簡易、簡易倉頡、簡化倉頡 で見つかります。これは Rime 自身の速成で、rime-quick の `quick5` スキーマと辞書、およびその元になる rime-cangjie の倉頡テーブル（各プロジェクトのライセンスファイルによれば LGPL-3.0）です。倉頡テーブル自身のヘッダにはまだ GPL と書かれているため、App ではなく中国語の言語パック（バージョン 1.1.0 以降）に含まれます。中国語パック以外にダウンロードするものはなく、初めて選ぶと数秒で辞書が構築されます。以前のパックでは、設定 → 入力 に中国語の言語パックの更新が必要と表示され、「ダウンロード」が出ます。更新されるまでは、ピンイン入力がこれまでどおり使えます。動作は五筆 86 と同じです。キーは英字で、候補はほかの方式と同じくパネルに表示されます。最初の行が選択され、↑↓ で移動し（横並びでは ← → がまずコード内のカーソルを 1 文字ずつ動かし、次にハイライトを動かします。⌘← ⌘→ はコードの先頭と末尾へ移動し、その行をクリックするとそこにカーソルが置かれます）、Space か数字で 1 つ入力し、Esc で入力を破棄します。候補が 1 つだけのコードでもあなたの操作を待ちます。候補ボックスのいちばん上の行には、倉頡の字根ではなく入力した文字（`of hi`）が表示されます。`` ` `` に続けてピンインを入力すると、全拼の辞書で漢字を引けます。`'` でコードを区切り、句読点はピンインと同じです（コードのあとの `;` も）。辞書は繁体字です。字体を一度も選んでいない状態で速成を選ぶと「繁体字（香港）」になり、変更できます（台湾の字形、または簡体字：変換されます）。削除した候補はピンインと同様に有効で、速成が学習する単語は専用のもの（全拼とは別）です。速成で使えないもの：あいまいピンイン、個人辞書（ピンインの語彙）、補助コード（字形、非表示）、候補内の英単語（英字は速成コードです）。Shift の単押しは組み立てた内容を変換済みの形で挿入し（of ではなく 你）、英語モードになります。AI コマンド、`@question`、クリップボード履歴、オートコンプリート、入力しながら翻訳はピンインと同じように動きます。専用のパッチ（`quick5.custom.yaml`：字体、削除した候補、Shift、行に表示する文字、および rime-quick のスキーマが別のリポジトリから取る辞書の代わりに、検索用の rime-ice の辞書）があり、スキーマ一覧にも登録されます。どちらも自分のファイルを上書きすることはありません（自分の `default.custom.yaml` がある場合は、その `schema_list` に `- schema: quick5` を自分で追加してください）。

| キー | 内容 | 既定値 |
|---|---|---|
| `pinyinScheme` | ピンインの入力方式：未指定または `"full"` は全拼。双拼の方式（rime-ice のスキーマ）も指定できます：`"double_pinyin_flypy"`（小鶴）、`"double_pinyin"`（自然碼）、`"double_pinyin_mspy"`（Microsoft）、`"double_pinyin_sogou"`（搜狗）、`"double_pinyin_abc"`（智能 ABC）、`"double_pinyin_jiajia"`（拼音加加）、`"double_pinyin_ziguang"`（紫光）。または `"bopomofo"` は注音（rime-bopomofo のスキーマ）、`"wubi86"` は五筆 86（rime-wubi）、`"quick5"` は速成（rime-quick） | 未指定（全拼） |

## 使える App

AllInOneIME は入力メソッドなので、macOS で文字を入力できる場所ならどこでも使えます。Mac の App、どのブラウザの Web ページ、チャット App、ターミナル、コードエディタなどです。キーとパネルの動作はどの App でも同じです。App ごとに違うのは、選択テキストや最前面のウインドウなど、入力メソッドがそこから読み取れる内容です。パスワード欄では、macOS が自身のキーボードに切り替えます。App ごとの一覧：[使える App](../app-support.md)。

## AI の設定

新規インストールは AllInOneIME Cloud で始まります。サインインすると、1 日 200 回まで無料でリクエストできます。自分のプロバイダ（Amazon Bedrock、Claude API、Gemini、OpenAI 互換サービス）やこの Mac の Apple Intelligence も使え、すでに使っている CLI（Claude Code、Codex、Antigravity、Kiro CLI）で `@question` に答えさせることもできます。オートコンプリートは例外で、どの AI を選んでも常に AllInOneIME Cloud を使います。初期設定ではオフです。リクエストを送る前に、メールアドレスや API キーなどの機密情報を隠せます。それぞれの設定方法：[AI の設定](../ai-setup.md)。

### 専用セッションでの @question（新機能）

設定 → AI は、AI をひとつ選ぶ場所です（現在の選択が 1 行に表示され、「変更 ▾」で、接続方法ごとにすべての AI がカードで表示されます。ワンクリックで選択）。「サブスクリプションで」にある Claude Code、Codex、Antigravity（Google Antigravity の CLI、`agy`）、Kiro CLI のいずれか（設定ファイルの `questionBackend`）を選ぶと、`@question` は、その CLI 上の入力メソッド専用セッションで回答されます。（Gemini CLI はもう含まれません。個人の Google アカウントへの提供が終了し、Google はそれらを Antigravity に移行しました。Gemini CLI を選んでいた設定は、`agy` がインストールされていれば Antigravity に、なければ自分のプロバイダになります。`@agent` は引き続き Gemini CLI に引き渡せます。）セッションは、入力メソッドがすべてのテキスト欄のために保持する、長時間動作する 1 つの Claude Code（`claude -p`、stream JSON）、Codex（`codex app-server`）、Antigravity（`agy acp --agent allinoneime`）、Kiro CLI（`kiro-cli acp`）のプロセスです。専用のフォルダ（`~/Library/Application Support/AllInOneIME/claude-session`、`codex-session`、`antigravity-session`、`kiro-session`。それぞれ独自の指示を持ちます：CLAUDE.md、AGENTS.md、Antigravity のエージェント、Kiro の steering）で動き、その CLI 自身のアカウントでサインインします（Claude、ChatGPT、Google、Kiro のサブスクリプション、会社のサインイン、または Amazon Bedrock 上の Claude Code。`~/.claude/settings.json` のプロバイダ設定が使われます）。ログインシェルの PATH と、CLI がそこで読む変数（`CLAUDE_CONFIG_DIR`、`CODEX_HOME`、`GEMINI_API_KEY`、`GOOGLE_CLOUD_PROJECT` …）も使います。API キーは不要です。Antigravity のセッションは高速モデルを使います（Gemini 3.8 Flash、low thinking：最初の言葉は約 2 秒。既定のモデルでは 5～8 秒）。パネル内の `@question` の会話はそれぞれ、セッション内の新しい会話（新しい Claude Code の session id、新しい Codex の thread や ACP の session）で、続きの質問はその会話の中で行われます。エージェントはその会話のそれまでのやり取りを覚えていますが、以前の会話は覚えていません。また、1 つの質問にそれ以前の会話すべてが付くこともありません。どの CLI でも、セッションができるのは Web の読み取り（検索と、CLI にそのためのツールがあればページを開くこと）と、それ以外には、チェックした MCP サーバーが提供する読み取りだけです。この Mac のファイルの読み取り・一覧・変更、コマンドの実行、CLI の拡張機能・プラグイン・アプリの利用、ほかのエージェントの起動はできず、あなたに何かを求めることもありません。MCP サーバーは、AI の「モデルと接続」にある **MCP サーバー**でチェックしたものだけです（Claude Code、Codex、Kiro CLI）。設定には、その CLI 自身の設定にあるサーバー（Claude Code の `.claude.json`、Codex の `config.toml`、Kiro の `~/.kiro/settings/mcp.json`。読み取るだけ）が一覧表示され、最初はどれもチェックされていません。チェックしたサーバーがセッションに与えるのは**読み取り専用**のツールだけです（`readOnlyHint` が true のツール。何かを送信・書き込み・変更するもの、または明記していないものは決して与えられません）。チェックしたときとページを表示するたびに一覧が取得され、設定の `sessionMCP` に保存されます（この Mac だけのもので、同期されません。最後に取得した読み取り専用ツールを保持し、ツールが変わったサーバーはページ表示時に再取得されます）。起動するのはチェックしたサーバーだけで、CLI 自身のツールのうち使えるのは Web ツールだけです（Claude Code：`--tools WebSearch,WebFetch`。Codex：コマンドやファイル用の環境なし、`CODEX_EXEC_SERVER_URL=none`、MCP サーバー・アプリ・エージェントは無効。Antigravity：Web 検索（`search_web`）だけを持ち MCP サーバーのないエージェントと、`antigravity-session/.agents` のフック。フックはほかのすべてのツールを実行前に拒否し、求められる許可もすべて拒否します。Antigravity にはページを開くツールがないので、検索のみです。Kiro CLI：`web_search` と `web_fetch` だけを持つエージェント）。自分で入力していないテキスト（選択テキスト、スクリーンショットの文字、ページや別のコマンドの出力）を含む質問には、会話をどこかに送れという指示が含まれている可能性があります。そのような会話では、セッションはあなた自身が（質問と続きの中で）入力したアドレスだけを取得でき、何も入力していなければ Web ツールはオフになります。貼り付けや音声入力したテキストに対する AI コマンドの会話も同様で、そのテキスト内のアドレスは入力したものとは見なされません。貼り付けや音声入力で入れた質問内のアドレスや、続きに貼り付けたアドレスも同じです。Claude Code はそれらのアドレスのサイトに限定されます（`WebFetch(domain:…)`、検索なし）。Codex、Antigravity、Kiro CLI はアドレスに限定できないため、このときは Web ツールがありません（Codex は `web_search="disabled"`、Antigravity と Kiro CLI はツールなしのエージェント）。プロセスはその設定で起動し直されます。ターミナルで続ける（⌘⏎）と、もうこのセッションではなく、あなたが設定したとおりの CLI になります。その会話の通常の対話セッションで、あなた自身のルール（CLAUDE.md、AGENTS.md、GEMINI.md、Kiro の steering。Antigravity のフックはそこでは何もしません）、設定と許可の確認、許可しているすべてのツール、MCP サーバー、拡張機能、プラグインが使われます。そこで会話が何を求めるかは、ほかの自分のセッションと同じく、CLI とあなた次第です（自分で入力していないテキストを含む会話も同様）。送られるのは今の質問だけで、値はプロバイダの場合と同様に隠されます（「プライバシー」を参照）。AllInOneIME についての質問には、ユーザガイドの抜粋も付きます。セッションは `@question` がされようとしているときに起動します（`@question` を入力または選択するか、`@` リストの「AI に聞く」の行がハイライトされたとき。マジックキーだけ、AI のない App、セキュア入力中は起動しません）。そのとき新しい会話も用意されるので（Codex と ACP エージェントは既存のプロセスで開き、Claude Code のプロセスは新しい session id で起動し直します）、回答を待たせません。15 分間使われないと終了し、その後の続きの質問はその会話を再開します。どの AI でもそうであるように、会話のやり取りの回数に制限はなく、⌘⏎ では、同じ会話をターミナルで続ける選択肢が最初に示されます（`claude --resume`、`codex resume`、`agy --conversation`、`kiro-cli chat --resume-id`。タイトルの「↗ Claude で続ける」をワンクリックすればすぐ実行します）。AI の選択の下の「やり直す」は新しい会話を始めます。1 つの会話に 2 つのプロセスが付くことはありません。⌘⏎ はまずセッション自身のプロセスを終了させて待ちます（0.5 秒以内に終わらなければ強制終了）。ターミナルの CLI は実行中その会話のロックを保持し（`<session folder>/locks/<id>.lock` の `lockf`。こちらが解放されるのを待ちます）、以降その会話はターミナルのものになります。次の `@question`（その間に入力した @ も）は、ここの新しい会話になり、引き渡した会話には決して入りません。AllInOneIME を終了またはアップデートすると、すべてのセッションのプロセスが終了し、再起動後に以前の会話が再開されることはありません。各 CLI がインストールされ、サインインしているかは、設定 → AI が確認します（`claude auth status`、Codex のアカウント、キーチェーンや設定にある Antigravity のサインイン（起動はしません）、`kiro-cli whoami`）。使用中のものはページ表示時に、ほかは選んでいる間（「変更 ▾」のあと）とそこで CLI を選んだときに確認します。確認結果は保持されます。サインイン済みは AllInOneIME の終了まで、それ以外は 1 分間なので、それまではページを再表示しても CLI は実行されません。起動時や質問のときに確認することはありません。選んだ CLI は質問が来たときに試されます。サインインしていなかったものが後でサインイン済みと確認されると、次の質問でそのセッションのプロセスが起動し直されます。CLI は回答に 1 秒以上かかるため、速さが必要な機能（書き換え、翻訳、返信）は、以前に設定したプロバイダ（追加したキー、AWS プロファイル、サインインした AllInOneIME Cloud）、なければ利用可能な場合はこの Mac の Apple Intelligence が担当します。どちらもない場合、書き換えと翻訳もセッションが担当します。速度は遅く、各リクエストは Web ツールのない独立した会話で行われます（回答中の質問の後ろでどれだけ待っても、`@question` の会話は使いません）。オートコンプリートはこの選択に従いません。どの AI を選んでも常に AllInOneIME Cloud を使い、そのサインインが必要です。サインインしていなければオフで、代わりを務めるものはありません。どれが使われるかは、設定の選んだ CLI の下に示され、AI の見出しの右の行は `@question` がその CLI を使うことを示します。セッションが回答できないとき（未インストール、サインアウト、起動できない、Web に限定できない、使用上限、期限切れの AWS サインイン、30 秒以内に何も返らない、30 秒経っても以前の質問に回答中、または回答前に CLI が会話を圧縮中：Claude Code の `compact_boundary` や compacting 状態、Codex のコンテキスト圧縮。完了は待ちません）は、高速な代替がすぐに回答し、パネルに理由が表示されます（代替がなければ、質問は理由を示して失敗します）。起動できなかった CLI は、次に確認されるまで、設定 → AI にそのように表示されます。パネルのヘッダには、誰が回答したか（CLI（Claude、Codex、Antigravity、Kiro）またはモデル）が表示されます。フッタには、その回答で CLI の会話が新しくなった場合（最初の質問、または再起動後に再開できず以前のやり取りがない場合）は「新しい会話」、CLI が報告する場合はそのターンで使ったトークン数（`12k tokens`）が表示されます。3 分間何も返さない回答や、Esc から 5 秒以内に止まらない回答は、セッションのプロセスを終了させ、次の質問で起動し直します。以前の設定（`questionBackend` がない）は、そのプロバイダのままです。

セッションを自分で開いて履歴を読むには、ターミナルで次を実行します（エージェントごとに 1 行）：

- Claude Code：`cd ~/Library/Application\ Support/AllInOneIME/claude-session && claude --resume AllInOneIME`（各会話の名前は AllInOneIME です。Claude Code はセッション自身のフォルダ内でのみ名前を見つけ、同じ名前が複数あればすべて一覧表示します）。
- Codex：`codex resume AllInOneIME`（各会話の thread の名前は AllInOneIME です）。`codex-session` で `codex resume` を実行しても一覧表示されます。
- Antigravity：`cd ~/Library/Application\ Support/AllInOneIME/antigravity-session && agy --continue`（Antigravity は外部から会話に名前を付けられず、タイトルは自分で付けます。このフォルダの会話は入力メソッドのもので、そこで `/resume` を実行すると一覧表示されます）。
- Kiro CLI：`cd ~/Library/Application\ Support/AllInOneIME/kiro-session && kiro-cli chat --resume`（Kiro CLI も名前を付けられません。フォルダ内の最新のものが、入力メソッドの直近の会話です）。

## プライバシー

入力はローカルで処理されます。テキストが外に送られるのは、意図して送ったとき（コマンドで実行キーを押す）か、テキストを送ると明記された、あなたがオンにした機能（オートコンプリートなど）を使うときだけで、送り先はその機能で指定された AI プロバイダやサービスのみです。ログには入力内容は記録されません。以下に 3 項目を示します（最後の項目には独立した見出しがあります）。ほかのすべての項目と、送り先、オフにするスイッチは：[プライバシーの詳細](../privacy.md)。

- 設定 → AI で Claude Code、Codex、Antigravity、Kiro CLI を選んでいる場合、`@question` と AI コマンドの会話の 2 回目以降（コマンドのプロンプトを含む）は、プロバイダではなく、この Mac のその CLI に、CLI 自身のアカウントとサービスで送られます。送られるのは今の質問で、値はプロバイダの場合と同様に隠され、AllInOneIME についての質問にはユーザガイドの抜粋がいくつか付きます。各会話はセッション内の新しい会話で、履歴はその CLI に保存されます（CLI 自身のセッション履歴で、セッションに名前を付ける CLI では AllInOneIME という名前）。会話から次の会話へは何も引き継がれません。どの CLI でも、セッションができるのは Web の読み取り（検索と、CLI にそのためのツールがあればページを開くこと）だけです。この Mac のファイルの読み取り・一覧・変更、コマンドの実行、CLI の拡張機能・プラグイン・ほかのエージェントの利用はできず、MCP サーバーは設定 → AI でチェックしたものだけ、しかも読み取り専用のツール（検索、読み取り）だけです。そうしたツールがサーバーに送る内容（検索、読むページ）は、CLI から直接使う場合と同じく、そのサーバーの送り先に届きます。自分で入力していないテキストを含む質問には、これらは一切与えられません。そうしたサーバーをチェックしていても、セッションは引き続き Web ページを開けます。指示を含むページやツールの結果があると、ツールが読み取った内容を、開くアドレスに含めさせられる可能性があります。これは両方を持つどのエージェントにも言えることです。チェックしたサーバーの読み取り専用ツールの数を示すため、設定 → AI → モデルと接続 自身が、チェックしたときとページを表示するたびに、そのサーバーにツール一覧を尋ねます（`initialize`、`tools/list` のみ）。プログラム型のサーバーは、そのためにこの Mac で起動されて停止されます。リモートのサーバーには、CLI の設定が与えるヘッダ（たとえばサインイントークン）を付けてこれらのリクエストが送られ、別のスキーム・ホスト・ポートへのリダイレクトは拒否します。入力した内容は一緒に送られません。質問に自分で入力していないテキスト（選択テキスト、スクリーンショットの文字、ページや別のコマンドの出力）が含まれる場合、それがエージェントに会話を独自のアドレスへ送るよう指示する可能性があるため、セッションはあなた自身が入力したアドレスだけを取得でき、なければ Web ツールはオフになります（貼り付けや音声入力したテキストに対する AI コマンドの会話も同様で、そのテキスト内のアドレスは入力したものと見なされません。貼り付けや音声入力で入れた質問内や、貼り付けた続きのアドレスも同じです）。Claude Code はそれらのアドレスのサイトに限定されます。Codex、Antigravity、Kiro CLI はアドレスに限定できないため、このときは Web ツールがありません（Antigravity のフックも、このモードでは Web 検索を含むすべてのツールを拒否します）。ターミナルで続ける（⌘⏎）と、Web 専用のセッションではなく、あなた自身のルール、設定、許可の確認、ツール、MCP サーバーを使う通常の対話セッション、つまり設定したとおりの CLI になります。各 CLI がサインインしているかは、CLI が選ばれているか選択肢が開いているときに、設定 → AI だけが確認します。より速い AI が設定されていない場合（上記参照）、書き換えと翻訳も CLI に送られます。それぞれ独立した伏せ字の対応表を使うため、`@question` セッションで隠された内容が別の App に復元されることはありません。
- 言語パックの更新（中国語 0.7.7、韓国語とヒンディー語 0.7.9）：これらのパックのいずれかをインストールしていると、入力メソッドの起動の約 30 秒後と、アップデート確認のたびに、AllInOneIME は https://languages.allinoneime.com/packs.json とその署名 `packs.json.sig`（署名された言語パック一覧）を要求します。一覧に、お使いのパックのこのバージョン向けのより新しい版があれば、AllInOneIME は確認せずに自分で、一覧が示すアドレス（当社のサイト https://allinoneime.com/download/ か GitHub のリリース）からダウンロードし、そのリリースにつながらない、またはとても遅いときは自動的に当社のサイトからダウンロードし（中国語は約 35 MB、ほかは数 KB）、署名と SHA-256 で検証して、バックグラウンドでインストールします。これらのリクエストには、システム既定の User-Agent（App の名前とビルド番号、macOS のネットワークライブラリと Darwin のバージョン）が含まれるだけで、インストール ID も入力内容も設定も、あなたに関するほかのものは含まれません。「アップデートを自動的に確認」（設定 → 一般）をオフにすると停止します。削除したパックがダウンロードされることはありません。中国語パック（1.1.0 以降）には rime-ice の Lua スクリプトが含まれ、あなたのユーザアカウントの権限で入力メソッド内で実行されます（ファイルの読み書きができます）。言語パックの署名鍵を持つ人は、この方法で、クリックなしにこの Mac にコードを送ることができます。

### 今週の統計：保存されるもの

- 今週の統計（設定 → 一般 → 今週、`@stats`、メニューバーパネルのカード）が保存するのは回数とコマンド名だけで、入力内容は決して保存しません。実行した各コマンド（名前、自作・内蔵・プラグインの別、AI を使ったか）、コマンドを実行した場所の App（バンドル ID のソルト付きハッシュ。表示されるのは App の数だけ）、クリップボード履歴の貼り付け、入力メソッドで入力した文字数（数だけで、文字そのものは保存しません）を、日ごとに直近 8 暦週分、`~/Library/Application Support/AllInOneIME/usage.json`（あなたのユーザアカウントだけが読めます）に保存します。config.json ではありません。削除または名前を変えた自作コマンドは、そこでは名前が失われます（実行回数は名前なしで残ります。そのとき回答待ちのものは数えません）。ソルトはランダムで、そのファイルには含まれません。入力メソッド自身のキーチェーン項目で、この Mac だけにあり、同期されません（失われると新しく作られ、その週の App はそこから数え直されます。キーチェーンが保存や読み出しをできない場合、入力メソッドが再起動するまで App は数えられず、それまでに数えた分は残ります）。読めない usage.json は、上書きせず `usage.json.unreadable-<date>` としてそばに残します。セキュア入力中や、AllInOneIME がパスワード欄と知っている欄では何も数えません。入力内容、コマンドのテキスト、貼り付けた内容は決して記録せず、日より細かい時刻も記録しません。データはこの Mac に留まります。同期されず（iCloud にも）、送信もされません。画像はコピーや保存をした先にだけ行きます。設定 → プライバシー → 学習した内容… に一覧があります。そこの「忘れる」や「すべて忘れる」で、それら（別に保管したものも）とソルトが削除され、回答待ちのコマンドは、回答が来ても数えられません。

## 開発

AllInOneIME のビルド、テスト、変更の方法：[開発の詳細](../development.md)と、すべての変更が従うルール [AGENTS.md](../../AGENTS.md)。

バージョンのリリース。リリースパイプライン [AllInOneIME-release](https://github.com/MicroZ-LLC/AllInOneIME-release) は、ここの 1 つのコミットからビルド、署名、公証、公開を行います。その README に、オーナーの担当部分と、ジョブが失敗したときの対処が書かれています。App 内のアップデータは、リリース専用の鍵で署名された https://allinoneime.com/update-v2.json を読みます。core は最後まで `revision:` で固定します。パイプラインは `exact:` を拒否します。

1. core のバージョンは [core のリポジトリ](https://github.com/MicroZ-LLC/AllInOneIME-Core)にあります。`release-<version>` へのプルリクエストで `Sources/AllInOneIMECore/AppVersion.swift` を更新し、Quality gate が通ったらマージします（マージコミットで）。そのコミット（ブランチの先端）が、このリリースに載る core です。まだタグは付けません。タグは移動しないので、リリースが出るまで待ちます（手順 8）。
2. App がより新しい中国語パックを必要とする場合は、App より**先に**パックを公開します。場所は [MicroZ-LLC/AllInOneIME-languages](https://github.com/MicroZ-LLC/AllInOneIME-languages) です（方法はその README にあります：ビルド、テスト、公開し、`packs.json` に署名します）。次にここの固定値を上げます：公開した `zh-pinyin-<version>.tar.xz` に対する、Makefile の `PACK_VERSION` と `PACK_SHA256`。`make deps` がダウンロードし、テストはそれで入力します。別の rime-ice リリースから作られたものなら、`make deps` は停止し、`Scripts/rime-ice-files.sha256` の更新方法を示します。パイプラインは固定したパックのリリースが存在することを確認します。App が出ると、見つけた古いパックは App 自身が更新します（`LanguagePackAutoUpdate`）。先に App を公開すると、パックが出るまで新しいパックの内容が欠けます。
3. リリースコミットは、ここの、`release-<version>` から分けたブランチ `<version>/release` で作ります：
   - 手順 1 の core のコミットを、サイクル中と同じく revision で固定します：`Package.swift` の `coreRevision` に指定し、`swift package resolve`。
   - 3 つの Info.plist を更新します：バージョン（`AppVersionTests` が core の `AppVersion.swift` との一致を確認）と、1 つのビルド番号（前回のリリースより大きいもの）。
   - 変更履歴を書きます：`mkdir -p build && python3 Scripts/changelog.py release <version> <YYYY-MM-DD> --summary-en "…" --summary-zh "…" > build/release-notes.md` は、両方の未リリースの節に日付を付け、`changes/` の断片（各変更が 1 つ書きます。AGENTS.md のルール 15）を加えて、断片を `git rm` で削除します。要約（各 1～2 文、10～300 文字、リンクなしのプレーンテキスト）は、各節の最初の行 `**New:** …` と `**新功能：** …` になります。パイプラインはアップデートウインドウの文面をそこから、リリースノートを 2 つの節から取ります。`python3 Scripts/changelog.py preview` は、何も変えずに事前に表示します。
   - `make lint` のあと、すべて（`Package.swift`、`Package.resolved`、Info.plist、変更履歴、削除した断片）をコミットし、`release-<version>` へのプルリクエストを開きます。「Quality gate」と「review」が通ったらマージします。これでブランチの先端がリリースコミットです。
   - 2 つの push の Quality の実行（ここの `release-<version>` のそのコミットと、core リポジトリの固定したコミット）が緑で終わるまで待ちます。リリースが出るまで、どちらのブランチにもこれ以上マージしません。パイプラインは先端だけを使います。
   - ロック解除した Mac で `make test-screen`：画面にウインドウを描く必要があるテストで、Mac mini の画面がロックされている間、CI はこれをスキップします（その Quality の実行は警告と要約でそう伝え、週次ヘルスレポートはスキップした実行を数えます）。リリースコミット自身の Quality 実行がスキップしなかった場合を除き、必須です。
4. そのコミットのパイプラインを開始します：`gh workflow run release.yml -R MicroZ-LLC/AllInOneIME-release -f version=<version> -f commit=<the release commit>`。最初のジョブは、上記すべてと、`release-blocker` ラベルの issue が開いていないことを確認します。そのリポジトリのチェックアウトで `python3 tools/release.py status <version>` を実行すると、拒否される内容を事前に一覧できます。ビルドは `make release-parts` で行います。署名する対象はその `pins.json` で固定されています。プロビジョニングプロファイル、entitlements、App のバイナリ、ディスクイメージのファイルを変えるには、先にそこへのプルリクエストが必要です。
5. 約 50 分後の最初のクリックはオーナーの役目です：GitHub Mobile で `1-sign-rc` を承認します。パイプラインは App とディスクイメージに署名と公証を行い、確認します。
6. その候補を `python3 tools/onscreen.py install <version> --run <the run's ID>`（パイプラインのチェックアウトで）でインストールし、画面上の確認を行って、表示される run 番号をオーナーに伝えます。2 回目のクリックも、試したあとのオーナーの役目です：その run 番号の `2-ship-to-all-users` を承認します。パイプラインは GitHub リリース `v<version>` を公開し、リリースコミットにタグ `v<version>` を作成して、ノート、ディスクイメージの SHA-256、署名済みのアップデートマニフェストを付けます。
7. Web サイトは、そのジョブが成功してから（失敗した場合はサイトをそのままにします。対処はパイプラインの README にあります）：リリースを始めた人が MicroZ-LLC/AllInOneIME-site にプルリクエストを開き、そのリリースの `update-v2.json` と `update-v2.json.sig` をバイト単位でそのまま `public/` に置きます。マージするとサイトがデプロイされます（`Deploy` ワークフロー）。両方のファイルが公開されたことを確認します。App は 1 日 1 回確認し、`AllInOneIME --check-update` で App が何を見るかがわかります。0.7.0 以前が読む `update.json`（とその `.sig`）はそのままです。永久に 0.7.1 を指します。
8. core にタグを付けます：`git push <the core's remote> <the pinned commit>:refs/tags/v<version>`。Windows シェル（MicroZ-LLC/AllInOneIME-Windows）はそのタグでビルドし、core の「Release tags」ルールは移動や削除を拒否します。この後に見つかった core の不具合には、新しいバージョンが必要です。
9. そのあとで初めて、`release-<version>` から `mainline` へのリリースのプルリクエストを出します。そのゲートの `make core-pin` は、固定したコミットが core のタグ `v<version>` であることを求めます（リリースしたときと同じ `revision:`、または `exact:`）。「Quality gate」と「review」が通ったらマージコミットでマージし、タグ付きのリリースコミットが `mainline` に載るようにします。マージコミットにはタグを付けません。
10. [core のリポジトリ](https://github.com/MicroZ-LLC/AllInOneIME-Core)で、`release-<version>` からその `mainline` へのプルリクエストを出し、マージします（マージコミット）。次に両方のリポジトリでまとめて `mainline` から次の `release-<next>` を切り、ここでは新しい `release-<next>` へのプルリクエストで core の `release-<next>` の先頭を固定して次のサイクルを始めます（`coreRevision`、次に `swift package resolve`）。

**パイプラインが使えない場合は手作業で**行います（GitHub Actions が何日も停止し、リリースを待てない場合）。Developer ID 証明書とリリースの鍵がキーチェーンにある Mac で行います。手順 1～3 は同じです。次に、リリースコミット（`git checkout <it>`）から：

- `make dmg NOTARY_PROFILE=<profile>`：`build/AllInOneIME-<version>.dmg` とその `.sha256`、`build/AllInOneIME-<version>-update.zip`（ディスクイメージのインストーラが持つのと同じ 2 つの App）。App とイメージはキーチェーンの Developer ID Application 証明書で署名され、イメージはその `xcrun notarytool` のキーチェーンプロファイルで公証して staple します。入力メソッドは Developer ID のプロビジョニングプロファイル（`Resources/Signing/AllInOneIME-DeveloperID.provisionprofile`、`DIST_PROFILE`）を持ち、これがキーチェーンの entitlements を付与します。プロファイルに署名証明書がない、全デバイスを対象にしていない、残りが 30 日未満（`Scripts/profile-entitlements.sh`）、または署名にキーチェーンの entitlements がない場合、ビルドは停止します。署名済みの入力メソッドも一度実行します（プロファイルが合わないものは macOS が終了させます）。`DIST_PROFILE` が空でも停止します。entitlements のないリリースは、iCloud キーチェーンに移したすべてのキーが見えなくなります。App 内に GPL のものがあっても停止します（`Scripts/check-bundle-licenses.sh`）。プロファイルに載っているのはチームの 3 つの Developer ID Application 証明書（すべて G1）だけです。別のもの（G2 のもの）で署名する前に、それを含む新しいプロファイルをデベロッパポータルで（手動で。App ID の署名は Xcode に任せません）作成してコミットします。
- `make update-manifest UPDATE_SUMMARY_EN="…" UPDATE_SUMMARY_ZH="…"` に変更履歴の要約を指定します（段階リリースでは `UPDATE_SHARE=25`、つまり自動でインストールする Mac の割合も指定。上げるには大きい数で再実行し、全員向けには省略）。横に並べてチェックアウトした Web サイトのリポジトリ MicroZ-LLC/AllInOneIME-site（`../AllInOneIME-site`、または `SITE_DIR` の指定先）に `public/update-v2.json` を書き込み（バージョン、ビルド番号、最小 macOS バージョンは App から読み、アセットのアドレス、サイズ、SHA-256、リリースノートのアドレス、要約）、ログインキーチェーンの鍵（`allinoneime-releases-signing`。macOS がアクセス許可を求めることがあります）で署名して `update-v2.json.sig` にします。両方をそこでコミットし、まだ push しないでください。
- GitHub リリース `v<version>` を、リリースコミット上の下書きとして作ります：ディスクイメージ、その `.sha256`、アップデート用アーカイブ。ノートは `build/release-notes.md` で、末尾にディスクイメージの SHA-256 の行を付けます。公開するとタグが作られます。これはオーナーの作業です（ここでタグを作れるのは管理者とパイプラインの App だけです）。公開後は何も変更できないので、すべてのファイルを先に入れます。
- ファイルがダウンロードできるようになったら、Web サイトのコミットを `main` に push します。サイトがデプロイされます。続いて手順 8～10 を行います。

## ライセンス

Copyright © 2026 MicroZ LLC。ソースは [Functional Source License 1.1](../../LICENSE)（FSL-1.1-ALv2）の下で公開しています。競合製品を除くあらゆる目的で、利用、閲覧、変更、共有できます。各バージョンは、リリースの 2 年後に Apache-2.0 になります。0.6.1 までのバージョンは GPL-3.0 でリリースされ、引き続きそのライセンスで入手できます。

サードパーティのコンポーネント（librime とそのプラグインは BSD-3-Clause。中国語の言語パックの rime-ice のデータと Lua スクリプトは GPL-3.0、速成のデータは LGPL-3.0 で、いずれも App には含まれません。注音のデータ（rime-bopomofo、rime-terra-pinyin、rime-stroke、rime-essay）と五筆の rime-wubi は LGPL-3.0）は、[THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md) に記載しています。
