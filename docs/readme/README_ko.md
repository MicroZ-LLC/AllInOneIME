<div align="center">

[English](../../README.md) · [简体中文](../../README.zh-CN.md) · [繁體中文](README_zh-TW.md) · [日本語](README_ja.md) · **한국어** · [Français](README_fr.md) · [Deutsch](README_de.md) · [Español](README_es.md) · [Português (Brasil)](README_pt-BR.md) · [Italiano](README_it.md) · [Русский](README_ru.md) · [Tiếng Việt](README_vi.md) · [ไทย](README_th.md) · [Bahasa Indonesia](README_id.md) · [हिन्दी](README_hi.md) · [العربية](README_ar.md) · [Türkçe](README_tr.md)

*이 문서는 영어 README의 번역본입니다. 두 문서의 내용이 다를 경우 [영어 문서](../../README.md)가 기준입니다.*

<br>

<img src="../../Resources/AppIcon.png" width="112" alt="AllInOneIME 아이콘">

# AllInOneIME

## `@`를 치고, 무엇이든 입력하세요.

**어떤 앱에서든 `@`를 치고 무엇이든 입력하세요. 목록이 할 수 있는 일을 가능성이 높은 순서로 제안합니다. ⏎를 누르면 끝입니다.**

| 입력 | ⏎를 누르면 |
|---|---|
| `@3*7+2` | **23**을 넣습니다 |
| `@saf` | **Safari**를 엽니다 |
| `@call mom tomorrow 3pm` · `@明天下午3点开会` | **미리 알림**을 추가합니다 |
| `@how do I undo a commit` | **AI에게 묻고**, 답이 바로 그 자리에 나옵니다 |
| `@` + 아무 문장 | 문장을 **다듬거나** **번역**합니다 |

외울 명령도, 앱 전환도 없습니다. AI 제공업체도 키도 본인 것을 그대로 씁니다.

[![릴리스](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#설치)
[![Apple 공증 완료](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#설치)
[![Apple 실리콘 및 Intel](https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-universal-555)](#설치)
[![라이선스: FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](../../LICENSE)
[![다운로드 수](https://img.shields.io/github/downloads/MicroZ-LLC/AllInOneIME/total?color=22c55e)](https://github.com/MicroZ-LLC/AllInOneIME/releases)

**[다운로드](https://allinoneime.com/download)** · **[웹사이트](https://allinoneime.com)** · **[문서](https://github.com/MicroZ-LLC/AllInOneIME/wiki)** · **[확장 프로그램](../extensions.md)**

[사용 방법](#사용-방법) · [명령](../commands.md#commands) · [나만의 명령](../own-commands.md#your-own-commands) · [언어](../input.md#input-and-translation) · [설치](#설치) · [개인정보 보호](#개인정보-보호)

<br>

<img src="../demo.gif" width="820" alt="애니메이션 데모: @3*7+2를 입력하면 목록 맨 위에 23이 나오고 ⏎로 넣습니다. @saf는 Safari 열기, @call mom tomorrow 3pm은 미리 알림, @how do I undo a commit은 AI에게 묻기를 보여 줍니다">

</div>

> [!NOTE]
> 0.6.3부터 AllInOneIME는 Developer ID로 서명되고 Apple의 공증을 받습니다. 시스템 설정 → 개인정보 보호 및 보안에서 더 이상 허용할 필요가 없습니다. 이전 버전에서 업데이트하면, AllInOneIME가 키체인에 저장한 키마다 macOS가 로그인 암호를 한 번 묻습니다. 암호를 입력하고 "항상 허용"을 클릭하세요. AllInOneIME는 [GitHub Releases](https://github.com/MicroZ-LLC/AllInOneIME/releases) 또는 [allinoneime.com](https://allinoneime.com)에서만 다운로드하세요.

모든 텍스트 필드에서 AI 명령을 쓸 수 있는 macOS 입력기입니다. 문장을 `@`로 시작하고 다 쓰면 ⏎를 누릅니다. `@improve`는 쓴 글을 몇 가지 버전으로 다듬고, `@translate`는 고른 언어로 번역하고, `@question`은 질문하고, `@agent`는 코딩 에이전트(Claude Code, Gemini CLI, Kiro CLI …)에 넘기고, `@open`은 파일과 앱을 찾거나 웹 주소를 엽니다. 더 배울 것은 없습니다. 매직 키(기본은 줄 맨 앞의 `@`. 어디서든 명령을 열 수 있게 ⌥␣ 같은 키 조합을 설정할 수도 있습니다)를 치고 원하는 것(`@saf`, `@3*7+2`, `@明天下午3点开会`, 문장)을 입력하면, 목록이 할 수 있는 일을 가능성이 높은 순서로 보여 줍니다([하나의 @](../commands.md#one--say-what-you-want-new)). `@`가 없으면 키 입력은 평소대로 앱에 전달됩니다. 중국어(병음, Rime과 rime-ice 기반), 프랑스어, 한국어(한글), 힌디어(라틴 문자로 데바나가리)도 입력하며, 직접 만든 스크립트를 명령으로 실행합니다.

![@improve와 거친 문장을 쓰고 ⏎: 다듬은 버전들과 다시 쓴 문장](../en/improve.png)

더 자세한 내용은 [docs/](../)에 기능별 페이지가 있고([기능](#기능) 아래 표에서 연결됩니다), [지원하는 앱](../app-support.md)에는 각 기능이 어느 앱에서 작동하는지 나와 있습니다. [Wiki](https://github.com/MicroZ-LLC/AllInOneIME/wiki)도 참고하세요. MicroZ LLC의 [Weijian Zhang](https://weijianz.com)이 만들었습니다.

## 설치

실행하려면 macOS 14 이상이 필요합니다. 설치 프로그램은 유니버설이어서 Apple 실리콘과 Intel Mac 모두에서 작동합니다. 지금까지는 Apple 실리콘의 macOS 27에서만 테스트했습니다(Intel 빌드는 Rosetta에서 자체 테스트만 했습니다).

1. [Releases](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest) 또는 [allinoneime.com](https://allinoneime.com/download)에서 `AllInOneIME-<version>.dmg`를 다운로드하고(이 두 곳에서만) 엽니다.
2. 그 안의 "Install AllInOneIME"를 두 번 클릭하고 "설치"를 클릭합니다. 입력기는 `~/Library/Input Methods`에, "AllInOneIME Settings"는 `~/Applications`에 들어갑니다. 현재 사용자 전용이며 관리자 암호는 필요 없습니다.
3. 설치 프로그램은 Developer ID로 서명되고 Apple의 공증을 받았으므로, 처음에는 macOS가 인터넷에서 다운로드한 앱을 열지 묻기만 합니다. "열기"를 클릭하세요. (0.6.3 이전 버전은 공증되지 않아 버전마다 시스템 설정 → 개인정보 보호 및 보안 → 확인 없이 열기에서 한 번 허용해야 했습니다.)

그런 다음 AllInOneIME를 입력 소스에 한 번 추가하고(시스템 설정 → 키보드 → 텍스트 입력 → 입력 소스 → 편집… → + → **영어** → AllInOneIME), Ctrl+Space로 전환합니다. 처음 실행하면 필요한 손쉬운 사용 권한을 요청합니다. 추가, 첫 실행, 업데이트, 제거, 소스에서 빌드하기: [설치 상세 안내](../install.md).

## 사용 방법

`@`가 없으면 끼어들지 않습니다. 영어에서는 글자가 바로 입력되고 ⏎는 Return입니다. 텍스트를 보낸다고 밝힌 기능(자동 완성 등)을 켜지 않는 한, 입력한 내용은 이 Mac에만 남습니다. 새로 설치하면 영어를 입력합니다. 중국어, 프랑스어, 한국어, 힌디어도 입력하려면 설정에서 추가하세요([입력과 번역](../input.md#input-and-translation) 참고).

입력 중인 내용(병음, `@improve …` 같은 명령, 메모)은 모든 앱에서 후보 상자의 맨 윗줄에만 커서와 함께 표시됩니다. 고르거나 넣거나 실행하기 전에는 텍스트 필드에 아무것도 나타나지 않습니다. 입력 중에 같은 앱 안에서 클릭하거나(같은 필드 안을 포함해 그 앱의 어디든), 윈도우나 탭을 닫으면, 아직 고르지 않은 병음은 버려져 아무것도 남지 않습니다. 그 밖의 방식으로 필드가 포커스를 잃으면(다른 앱에서의 클릭, 알림이나 대화상자가 가져가거나, ⌘Tab, 페이지가 옮기는 경우) 패널이 숨고, 입력하던 내용은 그 필드를 위해 보관됩니다(병음, `@` 목록의 텍스트, 아직 실행하지 않은 명령). 필드로 돌아오면 그대로 다시 나타나 이어서 입력할 수 있고, 대신 다른 필드에 입력하면 버려집니다. 입력한 필드에서만 돌아오며, 입력기는 macOS 손쉬운 사용을 통해 필드를 구별합니다. 구별할 수 없으면(AllInOneIME에 손쉬운 사용을 허용하지 않았거나, 페이지가 필드를 구분하지 않으면) 다른 필드에 보이는 대신 버립니다. 필드를 알려 주지 않는 WeChat은 예외여서, 손쉬운 사용을 허용하면 초안이 채팅 입력란으로 돌아옵니다. Electron 앱(Obsidian, Slack)은 보조 앱이 요청해야 macOS가 필드를 알 수 있으므로, 입력기가 요청하고(손쉬운 사용이 허용된 경우, 앱이 실행되는 동안 한 번) 알려 준 필드를 따릅니다. 벗어날 때와 돌아올 때 모두 앱이 필드를 알려 주지 않으면, WeChat처럼 초안도 돌아옵니다. 암호 필드에는 절대 돌아오지 않으며, 다른 입력 소스로 전환하거나, 화면이 잠기거나 Mac이 잠자기에 들어가거나, 10분이 지나면 버려집니다.

모든 키를 표로 보기: [키](../commands.md#keys).

## 기능

### 0.8.0의 새로운 기능

- **[Slack에서 `@agent`](../guide/commands/agent.md)**: Claude Code가 백그라운드에서 작업하고 답을 메시지 입력란에 다시 넣어 줍니다. 읽어 보고 직접 보내면 됩니다. 다른 앱에서는 끝난 작업을 클릭하면 요청했던 곳으로 돌아가고 답이 커서 옆에 표시됩니다.
- **[매직 키 다음의 중국어 입력](../guide/features/typing-chinese.md)**이 평소 입력과 같아졌습니다. ⏎를 누르면 글자가 그대로 들어가므로 중국어 문장에 영어 단어를 전환 없이 넣을 수 있습니다. `xswl`처럼 ⏎로 넣은 글자는 기억됩니다.
- **영어 상태로 잘못 친 병음**: 글자를 선택하고 매직 키를 누른 뒤 ⏎를 누르면 중국어로 바뀝니다. 이 Mac에서만 처리되며 AI를 쓰지 않습니다.
- **[키보드 잠금](../guide/features/clean-keyboard.md)** (메뉴 막대 패널 위쪽의 키보드 아이콘에서): 키보드를 닦는 동안 잠그고, 화면의 자물쇠를 3초 동안 누르고 있으면 풀립니다.
- **[설정](../settings.md)**이 다섯 페이지로 줄고 각 페이지가 간결해졌으며, 작은 ⓘ가 기능의 용도를 알려 줍니다.
- **새로운 모습**: 명령 패널, 메뉴 막대 패널, 설정이 새로워졌고 커서에서 부드러운 빛이 나옵니다.

| 기능 | 하는 일 |
|---|---|
| [하나의 @](../commands.md#one--say-what-you-want-new) | 매직 키와 아무 내용을 입력하면, 목록이 ⏎가 할 일을 가능성 순으로 알려 줍니다. |
| [명령](../commands.md#commands) | `@improve`, `@translate`, `@question`, `@open`, `@agent` 같은 내장 명령과 키. |
| [선택한 텍스트에](../commands.md#on-the-selected-text-new) | 어느 앱에서든 선택한 텍스트에 명령이 작동하고, 결과가 그 텍스트를 대체합니다. |
| [AI 명령](../commands.md#ai-commands-new) | 이름과 프롬프트(기본 제공 또는 직접 만든 것)를, 이어갈 수 있는 하나의 대화에서 실행합니다. |
| [메모와 미리 알림](../commands.md#notes-and-reminders) | 어느 텍스트 필드에서든 `@note`는 메모를 저장하고 `@reminder`는 미리 알림을 추가합니다. |
| [실행 키](../commands.md#action-key) | 명령을 실행하는 키: 기본은 ⏎이며, ⌥ 짧게 누르기, ⌥Space, Space 또는 직접 기록한 키도 됩니다. |
| [결과 타이핑](../commands.md#typing-results-out) | 명령 결과를 한꺼번에가 아니라 한 글자씩 앱에 입력합니다. |
| [@reply](../reply.md) | 답하려는 메시지에 보낼 수 있는 답장 세 개. |
| [@question](../question.md) | 질문하면 패널에 답이 나오고, 대화로 이어갈 수 있습니다. |
| [최근 질문](../question.md#recent-questions-new) | 최근 질문 5개와 답을 온라인에 접속하지 않고 다시 보여 줍니다. |
| <a id="suggestions-from-a-program-of-your-own-new"></a>[나만의 명령](../own-commands.md) | 설정에서 명령 추가: AI 지시문, 프로그램, 웹 페이지, 텍스트, 또는 프로그램의 제안. |
| [스니펫](../own-commands.md#snippets-text-you-insert-often-new) | 서명이나 회의 링크처럼 자주 넣는 텍스트를 이름으로 불러옵니다. |
| [스크립트 확장과 플러그인](../own-commands.md#script-extensions) | 어떤 언어의 스크립트든(Raycast Script Commands 포함)과 기성 플러그인이 명령으로 작동합니다. |
| [입력과 번역](../input.md) | 영어, 중국어, 프랑스어, 한국어, 힌디어를 입력하고 `@translate`의 번역 언어를 고릅니다. |
| [입력하며 번역](../input.md#translate-as-you-type) | Shift를 1초 누르면, 입력하는 대로 번역됩니다(프로토타입). |
| [자동 완성](../input.md#autocomplete-beta-new) | 문장의 나머지가 커서 뒤에 회색으로 보이고 Tab으로 넣습니다(베타). |
| [제안과 코드](../input.md#suggestions-and-code-new) | 입력하는 동안 플러그인과 작성 중인 프로그래밍 언어의 제안 행을 보여 줍니다. |
| [클립보드 기록](../input.md#clipboard-history-new) | ⌃V로 최근 복사한 텍스트와 이미지를 보고, 고른 것을 넣습니다. |
| [설정](../settings.md) | 5개 페이지, 바꾸고 싶은 것을 말하는 입력란, 설정 파일. |
| [앱별 설정](../settings.md#per-app-settings-new) | 특정 앱에서 AI를 끄고, 그 앱에서 제안 행이 무엇을 넣을지 정합니다. |
| [iCloud로 동기화](../settings.md#sync-through-icloud-new) | 설정, 용어 목록, 명령, 학습한 단어를 모든 Mac에서 같게 유지합니다. |
| [이번 주 통계](../settings.md#this-weeks-stats-new) | 이번 주에 AllInOneIME를 얼마나 썼는지와 공유할 수 있는 이미지. |
| [메뉴 막대 패널](../settings.md#menu-bar-panel) | 메뉴 막대 아이콘 아래의 미리 알림, 메모, 이번 주 현황, 백그라운드 작업. |
| [키보드 잠금](../guide/features/clean-keyboard.md) | 키보드를 닦는 동안 어떤 키도 반응하지 않습니다. 화면의 자물쇠를 3초 동안 누르고 있으면 풀립니다. |

### 중국어 입력: 주음, 우비 86, 속성

병음과 쌍병은 다른 언어와 함께 [입력과 번역](../input.md)에 있습니다. 중국어를 입력하는 방법이 세 가지 더 있습니다.

- **주음**(중국어 입력 필요, 신규): 중국어 입력 방식 → 주음(보포모포)은 macOS 자체 주음이 쓰는 표준(大千) 배열로 주음 부호를 입력합니다. 1 ㄅ, q ㄆ, a ㄇ, z ㄈ, 2 ㄉ…, Space는 1성, 6 ˊ, 3 ˇ, 4 ˋ, 7 ˙(su3cl3 → 你好). 설정 검색에서는 zhuyin, bopomofo, 注音, 大千으로 찾을 수 있습니다. Rime의 자체 주음으로, rime-bopomofo의 `bopomofo` 스키마를 rime-terra-pinyin 사전과 함께 사용하며(필요한 rime-stroke와 rime-essay 데이터 포함, 모두 LGPL-3.0), 앱에 들어 있습니다. 중국어 팩 외에는 다운로드할 것이 없고, 처음 선택하면 몇 초 안에 사전이 만들어집니다. 음절을 조합하는 동안 숫자와 , . / ; -는 선택 키가 아니라 입력 키입니다. ↑↓(가로 배열에서는 ← →이며, 병음처럼 먼저 주음 안의 커서를 움직입니다: 후보 배열 참고)로 후보 사이를 이동하고, 성조 뒤의 Space 또는 ⇧1–⇧0으로 고릅니다(rime-bopomofo처럼 성조 바로 뒤의 숫자도 됩니다). ⏎는 조합한 내용을 넣습니다. 후보 상자의 맨 윗줄에 주음(ㄋㄧˇ ㄏㄠˇ)이 표시됩니다. 설정한 자형으로 입력하며, 자형을 고른 적이 없는데 주음을 선택하면 번체 (대만)(대만 자형: 為, 裡)로 설정되고 바꿀 수 있습니다(간체도 변환됩니다). 삭제한 후보는 병음과 똑같이 적용되고, 주음이 학습한 단어는 주음만의 것입니다(전체 병음과 별개). 주음에 없는 것: 퍼지 병음, 개인 사전(병음 어휘), 후보 속 영어 단어(라틴 문자는 주음 키). Shift를 짧게 누르면 조합한 내용을 변환해서 넣고(macOS 자체 주음처럼 su3cl3이 아니라 你好), 영어 모드로 가며 영어는 전처럼 입력합니다. AI 명령, `@question`, 클립보드 기록, 자동 완성, 입력하며 번역은 병음과 똑같이 작동합니다. AI 결과 뒤의 후속 입력(`@question`의 다음 질문, 수정 요청)은 음절을 시작하는 아무 키로나 시작하며 숫자와 기호도 됩니다(1 ㄅ, - ㄦ). 3, 4, 6, 7은 여전히 선택 키입니다. 매직 키 뒤에서는 병음처럼 주음을 입력합니다. 키는 입력하는 대로 명령과 앱 이름에 매칭되고, 명령과 함께 있는 후보 줄은 주음의 것입니다(음절을 시작하는 키는 - ㄦ도 포함해, 매직 키 바로 뒤에 치면 거기서부터 텍스트가 시작됩니다). 자체 패치(`bopomofo.custom.yaml`: 자형, 삭제한 후보, Shift. rime-ice의 사용자 구절은 없음)가 있고 스키마 목록에 올라갑니다. 둘 다 직접 만든 파일을 덮어쓰지 않습니다(자신의 `default.custom.yaml`이 있으면 `schema_list`에 `- schema: bopomofo`를 직접 추가하세요).
- **우비 86**(중국어 입력 필요, 신규): 중국어 입력 방식 → 우비 86(五笔)은 글자 모양으로 중국어를 입력하며, 한자 하나에 알파벳을 최대 네 개 씁니다. g 一, gggg 王, trnt 我, wqvb 你好. 설정 검색에서는 wubi, 五笔, 86으로 찾습니다. Rime의 자체 우비로, rime-wubi의 `wubi86` 스키마와 사전(LGPL-3.0)이 앱에 들어 있습니다. 중국어 팩 외에는 다운로드할 것이 없고, 처음 선택하면 몇 초 안에 사전이 만들어집니다. 키는 병음처럼 알파벳이며, 후보는 다른 방식과 같이 패널에 나옵니다. 첫 행이 선택되어 있고 ↑↓로 이동하며(가로 배열에서는 병음처럼 ← →가 먼저 코드 안의 커서를 한 글자씩 옮기고 그다음 하이라이트를 옮깁니다: 후보 배열 참고. ⌘← ⌘→는 코드의 처음과 끝으로 가며, 그 줄을 클릭하면 커서가 그곳에 놓입니다), Space나 숫자로 하나를 넣고(커서를 앞쪽으로 되돌린 상태면 커서 앞 글자의 후보가 들어가고 나머지는 입력된 채 남습니다), Esc는 입력한 것을 버립니다. 후보가 하나뿐인 코드도 기다립니다. 다른 방식처럼 네 글자에서 저절로 들어가지 않습니다. `z` 뒤에 병음을 치면 전체 병음 사전에서 글자를 찾고, 각 글자 옆에 우비 코드가 표시됩니다. 문장 부호는 병음과 같습니다(코드 뒤의 `;`도). 설정한 자형으로 입력하며(번체는 변환하고 대만 또는 홍콩의 따옴표를 씁니다), 삭제한 후보는 병음과 똑같이 적용되고, 우비가 학습한 단어는 우비만의 것입니다(전체 병음과 별개). 우비에 없는 것: 퍼지 병음, 개인 사전(병음 어휘), 자형 보조 코드(숨김), 후보 속 영어 단어(알파벳은 우비 코드). Shift를 짧게 누르면 주음처럼 조합한 내용을 변환해서 넣고(gggg가 아니라 王) 영어 모드로 갑니다. AI 명령, `@question`, 클립보드 기록, 자동 완성, 입력하며 번역은 병음과 똑같이 작동합니다. 매직 키 뒤에서는 알파벳이 입력하는 대로 명령과 앱 이름에 매칭되고, 명령 아래 후보 줄은 우비의 것입니다. 자체 패치(`wubi86.custom.yaml`: 자형, 삭제한 후보, Shift, 그리고 rime-wubi 스키마가 다른 저장소에서 가져오는 파일 대신 rime-ice의 문장 부호와 사전)가 있고 스키마 목록에 올라갑니다. 둘 다 직접 만든 파일을 덮어쓰지 않습니다(자신의 `default.custom.yaml`이 있으면 `schema_list`에 `- schema: wubi86`을 직접 추가하세요).
- **속성(速成)**(중국어 입력 필요, 신규): 중국어 입력 방식 → 속성(速成, 간이 창힐 또는 簡易라고도 함)은 창힐 코드의 첫 글자와 끝 글자로 각 글자를 입력하며, 한자 하나에 알파벳을 한두 개 씁니다. a 日, ab 明, of 你, hi 的(我는 두 번째), x 的, z 我. ofhi는 你的를 구절로 입력합니다. 설정 검색에서는 quick, simplified cangjie, cangjie, sucheng, jianyi, 速成, 簡易, 簡易倉頡, 簡化倉頡으로 찾습니다. Rime의 자체 속성으로, rime-quick의 `quick5` 스키마와 사전, 그리고 그 바탕인 rime-cangjie의 창힐 표(각 프로젝트의 라이선스 파일에 따르면 LGPL-3.0)입니다. 창힐 표 자체의 헤더에 아직 GPL이라고 적혀 있어서, 앱이 아니라 중국어 언어 팩(버전 1.1.0 이상)에 들어 있습니다. 중국어 팩 외에는 다운로드할 것이 없고, 처음 선택하면 몇 초 안에 사전이 만들어집니다. 이전 팩에서는 설정 → 입력에 중국어 언어 팩을 업데이트해야 한다고 나오고 "다운로드"가 함께 표시되며, 업데이트되기 전까지는 병음 입력이 전처럼 됩니다. 우비 86처럼 작동합니다. 키는 알파벳이며 후보는 다른 방식과 같이 패널에 나옵니다. 첫 행이 선택되어 있고 ↑↓로 이동하며(가로 배열에서는 ← →가 먼저 코드 안의 커서를 한 글자씩 옮기고 그다음 하이라이트를 옮깁니다. ⌘← ⌘→는 코드의 처음과 끝으로 가며, 그 줄을 클릭하면 커서가 그곳에 놓입니다), Space나 숫자로 하나를 넣고, Esc는 입력한 것을 버리며, 후보가 하나뿐인 코드도 기다립니다. 후보 상자의 맨 윗줄에는 창힐 자근이 아니라 입력한 글자(`of hi`)가 표시됩니다. `` ` `` 뒤에 병음을 치면 전체 병음 사전에서 글자를 찾습니다. `'`는 코드를 끝냅니다. 문장 부호는 병음과 같습니다(코드 뒤의 `;`도). 사전은 번체 글자이므로, 자형을 고른 적이 없는데 속성을 선택하면 번체 (홍콩)으로 설정되며 바꿀 수 있습니다(대만 자형, 또는 간체: 변환됨). 삭제한 후보는 병음과 똑같이 적용되고, 속성이 학습한 단어는 속성만의 것입니다(전체 병음과 별개). 속성에 없는 것: 퍼지 병음, 개인 사전(병음 어휘), 자형 보조 코드(숨김), 후보 속 영어 단어(알파벳은 속성 코드). Shift를 짧게 누르면 조합한 내용을 변환해서 넣고(of가 아니라 你) 영어 모드로 갑니다. AI 명령, `@question`, 클립보드 기록, 자동 완성, 입력하며 번역은 병음과 똑같이 작동합니다. 자체 패치(`quick5.custom.yaml`: 자형, 삭제한 후보, Shift, 윗줄에 표시하는 글자, 그리고 rime-quick 스키마가 다른 저장소에서 가져오는 사전 대신 검색용 rime-ice 사전)가 있고 스키마 목록에 올라갑니다. 둘 다 직접 만든 파일을 덮어쓰지 않습니다(자신의 `default.custom.yaml`이 있으면 `schema_list`에 `- schema: quick5`를 직접 추가하세요).

| 키 | 하는 일 | 기본값 |
|---|---|---|
| `pinyinScheme` | 병음 입력 방식: 없거나 `"full"`이면 전체 병음, 또는 쌍병 방식(rime-ice의 스키마): `"double_pinyin_flypy"`(샤오허), `"double_pinyin"`(쯔란마), `"double_pinyin_mspy"`(Microsoft), `"double_pinyin_sogou"`(써우거우), `"double_pinyin_abc"`(즈넝 ABC), `"double_pinyin_jiajia"`(핀인자자) 또는 `"double_pinyin_ziguang"`(쯔광). 또는 `"bopomofo"`는 주음(rime-bopomofo 스키마), `"wubi86"`은 우비 86(rime-wubi), `"quick5"`는 속성(rime-quick) | 없음(전체 병음) |

## 지원하는 앱

AllInOneIME는 입력기이므로 macOS에서 글자를 입력할 수 있는 곳이면 어디서나 작동합니다. Mac 앱, 모든 브라우저의 웹 페이지, 채팅 앱, 터미널, 코드 편집기 등입니다. 키와 패널은 모든 앱에서 똑같이 작동합니다. 앱마다 다른 것은 선택한 텍스트나 맨 앞 윈도우처럼 입력기가 앱에서 읽을 수 있는 내용입니다. 암호 필드에서는 macOS가 자체 키보드로 전환합니다. 앱별 목록: [지원하는 앱](../app-support.md).

## AI 설정

새로 설치하면 AllInOneIME Cloud로 시작합니다. 로그인하면 하루 200회를 무료로 요청할 수 있습니다. 자신의 제공업체(Amazon Bedrock, Claude API, Gemini 또는 OpenAI 호환 서비스)나 이 Mac의 Apple Intelligence를 쓸 수도 있고, 이미 쓰는 CLI(Claude Code, Codex, Antigravity 또는 Kiro CLI)가 `@question`에 답하게 할 수도 있습니다. 자동 완성은 예외입니다. 어떤 AI를 골라도 항상 AllInOneIME Cloud를 쓰며, 기본으로 꺼져 있습니다. 요청을 보내기 전에 이메일 주소나 API 키 같은 민감한 정보를 가릴 수 있습니다. 각각의 설정 방법: [AI 설정](../ai-setup.md).

### 자체 세션의 @question(신규)

설정 → AI는 AI 하나를 고르는 곳입니다(현재 선택이 한 줄에 표시되고 "변경 ▾"을 누르면 연결 방식별로 모든 AI가 카드로 나타나며, 한 번 클릭하면 선택됩니다). "내 구독으로" 아래의 Claude Code, Codex, Antigravity(Google Antigravity의 CLI, `agy`) 또는 Kiro CLI(설정 파일의 `questionBackend`)를 고르면, `@question`은 해당 CLI의 입력기 전용 세션에서 답변됩니다. (Gemini CLI는 더 이상 포함되지 않습니다. 개인 Google 계정 지원을 중단했고, Google은 그 계정을 Antigravity로 옮겼습니다. Gemini CLI를 골랐던 설정은 `agy`가 설치되어 있으면 Antigravity를, 아니면 제공업체를 씁니다. `@agent`는 여전히 Gemini CLI에 넘깁니다.) 세션은 입력기가 모든 텍스트 필드를 위해 유지하는, 오래 실행되는 하나의 Claude Code(`claude -p`, stream JSON), Codex(`codex app-server`), Antigravity(`agy acp --agent allinoneime`) 또는 Kiro CLI(`kiro-cli acp`) 프로세스입니다. 자체 폴더(`~/Library/Application Support/AllInOneIME/claude-session`, `codex-session`, `antigravity-session` 또는 `kiro-session`, 각자 자체 지침: CLAUDE.md, AGENTS.md, Antigravity 에이전트 또는 Kiro steering)에서 실행되고 해당 CLI 자체 계정으로 로그인합니다: Claude, ChatGPT, Google 또는 Kiro 구독, 회사 로그인, 또는 Amazon Bedrock의 Claude Code(`~/.claude/settings.json`의 제공업체 설정 사용). 로그인 셸의 PATH와 CLI가 거기서 읽는 변수(`CLAUDE_CONFIG_DIR`, `CODEX_HOME`, `GEMINI_API_KEY`, `GOOGLE_CLOUD_PROJECT` …)도 사용합니다. API 키는 필요 없습니다. Antigravity 세션은 빠른 모델을 씁니다(Gemini 3.8 Flash, low thinking: 첫 단어가 약 2초, 기본 모델은 5–8초). 패널의 각 `@question` 대화는 세션 안의 새 대화(새 Claude Code session id, 새 Codex thread 또는 ACP session)이며 후속 질문은 그 대화에서 이어집니다. 에이전트는 그 대화의 이전 차례는 기억하지만 이전 대화는 기억하지 않으며, 질문에 이전 대화 전부가 실리는 일도 없습니다. 어느 CLI든 세션은 웹 읽기(검색, 그리고 CLI에 해당 도구가 있으면 페이지 열기)를 할 수 있고, 그 외에는 선택한 MCP 서버가 제공하는 읽기만 할 수 있습니다. 이 Mac의 파일을 읽거나 나열하거나 바꾸거나, 명령을 실행하거나, CLI의 확장, 플러그인, 앱을 쓰거나, 다른 에이전트를 시작할 수 없고, 사용자에게 아무것도 요청하지 않습니다. MCP 서버는 AI의 "모델과 연결"에 있는 **MCP 서버**에서 선택한 것만 씁니다(Claude Code, Codex, Kiro CLI). 설정은 해당 CLI 자체 설정의 서버(Claude Code의 `.claude.json`, Codex의 `config.toml`, Kiro의 `~/.kiro/settings/mcp.json`. 읽기만 함)를 나열하며 처음에는 아무것도 선택되어 있지 않습니다. 선택한 서버는 세션에 **읽기 전용** 도구만 줍니다(`readOnlyHint`가 true인 도구. 무언가를 보내거나 쓰거나 바꾸는 도구, 또는 알려 주지 않는 도구는 절대 주지 않음). 선택할 때와 페이지가 표시될 때마다 목록을 가져오며, 설정의 `sessionMCP`에 저장합니다(이 Mac 전용, 동기화 안 함. 마지막으로 가져온 읽기 전용 도구를 저장하므로 도구가 바뀐 서버는 페이지가 표시될 때 다시 가져옵니다). 선택한 서버만 시작되고, CLI 자체 도구 중에서는 웹 도구만 열립니다(Claude Code: `--tools WebSearch,WebFetch`. Codex: 명령과 파일용 환경 없음, `CODEX_EXEC_SERVER_URL=none`, MCP 서버, 앱, 에이전트 끔. Antigravity: 웹 검색(`search_web`)만 있고 MCP 서버가 없는 에이전트, 그리고 `antigravity-session/.agents`의 hook이 다른 모든 도구를 실행 전에 거부하며, 요청하는 모든 권한도 거절합니다. Antigravity에는 페이지를 여는 도구가 없어 검색만 합니다. Kiro CLI: `web_search`와 `web_fetch`만 있는 에이전트). 직접 입력하지 않은 텍스트(선택한 텍스트, 스크린샷의 글자, 페이지나 다른 명령의 출력)가 든 질문에는 대화를 어딘가로 보내라는 지시가 들어 있을 수 있습니다. 그런 대화에서는 세션이 사용자가 직접 입력한 주소(질문과 후속 질문에서)만 가져올 수 있고, 입력한 것이 없으면 웹 도구가 꺼집니다. 붙여 넣거나 받아쓰기한 텍스트에 대한 AI 명령의 대화도 마찬가지이며, 그 텍스트의 주소는 입력한 것으로 치지 않습니다. 붙여 넣거나 받아쓰기해 넣은 질문 속 주소나 후속 입력에 붙여 넣은 주소도 마찬가지입니다. Claude Code는 해당 주소의 사이트로 제한됩니다(`WebFetch(domain:…)`, 검색 없음). Codex, Antigravity, Kiro CLI는 주소로 제한할 수 없어 이때 웹 도구가 없습니다(Codex는 `web_search="disabled"`, Antigravity와 Kiro CLI는 도구 없는 에이전트). 프로세스는 이 설정으로 다시 시작됩니다. 터미널에서 이어 가면(⌘⏎) 더는 이 세션이 아니라 직접 설정한 CLI입니다. 그 대화의 일반 대화형 세션으로, 자신의 규칙(CLAUDE.md, AGENTS.md, GEMINI.md 또는 Kiro steering. Antigravity의 hook은 거기서 아무것도 안 함), 설정과 권한 확인, 허용한 모든 도구, MCP 서버, 확장, 플러그인이 쓰입니다. 대화가 거기서 무엇을 요청하든 다른 자신의 세션처럼 CLI와 사용자에게 달려 있습니다(직접 입력하지 않은 텍스트가 든 대화도 마찬가지). 지금 묻는 질문만 보내며, 값은 제공업체의 경우처럼 가리고(개인정보 보호 참고), AllInOneIME에 관한 질문에는 사용 설명서의 발췌가 함께 갑니다. 세션은 `@question`을 물으려 할 때 시작합니다(`@question`을 입력하거나 고를 때, 또는 `@` 목록의 "AI에게 묻기" 행이 하이라이트될 때. 매직 키만으로는, 또는 AI를 끈 앱이나 보안 입력 중에는 시작하지 않음). 이때 새 대화를 미리 준비해(Codex와 ACP 에이전트는 있는 프로세스에서 열고, Claude Code 프로세스는 새 session id로 다시 시작) 답이 늦어지지 않게 합니다. 15분 동안 유휴면 종료되고, 그 뒤의 후속 질문은 그 대화를 다시 엽니다. 어떤 AI에서나처럼 대화에는 차례 제한이 없으며, ⌘⏎는 먼저 같은 대화를 터미널에서 이어 갈 것을 제안합니다(`claude --resume`, `codex resume`, `agy --conversation`, `kiro-cli chat --resume-id`. 제목의 "↗ Claude에서 이어서 하기"를 한 번 클릭하면 바로 실행). 선택 아래의 "새로 시작"은 새 대화를 시작합니다. 한 대화에 프로세스가 둘인 경우는 없습니다. ⌘⏎는 먼저 세션 자체 프로세스를 끝내고 기다리며(0.5초 안에 끝나지 않으면 강제 종료), 터미널의 CLI는 실행 중 대화의 잠금을 잡고(`<session folder>/locks/<id>.lock`의 `lockf`, 우리 것이 풀리길 기다림) 그때부터 대화는 터미널의 것입니다. 다음 `@question`(그사이 입력한 @도)은 여기서 새 대화로 가며, 넘긴 대화로는 가지 않습니다. AllInOneIME를 종료하거나 업데이트하면 모든 세션 프로세스가 끝나고, 다시 실행한 뒤에는 이전 대화를 재개하지 않습니다. 각 CLI의 설치와 로그인 여부는 설정 → AI가 확인합니다(`claude auth status`, Codex 계정, 키체인 또는 설정의 Antigravity 로그인(실행하지 않고), `kiro-cli whoami`). 사용 중인 것은 페이지가 표시될 때, 나머지는 고르는 동안("변경 ▾" 뒤)과 거기서 CLI를 고를 때만 확인합니다. 확인한 결과는 유지됩니다. 로그인됨은 AllInOneIME가 종료될 때까지, 그 외는 1분간이므로, 그 전에는 페이지를 다시 표시해도 CLI를 실행하지 않습니다. 앱을 실행할 때나 질문할 때는 확인하지 않습니다. 고른 CLI는 질문이 오면 시도하며, 로그인 안 됨이었다가 로그인됨으로 확인된 것은 다음 질문에서 세션 프로세스가 다시 시작됩니다. CLI는 답하는 데 1초 이상 걸리므로, 빨라야 하는 일(다시 쓰기, 번역, 답장)은 전에 설정한 제공업체(추가한 키, AWS 프로필, 로그인한 AllInOneIME Cloud)로, 없으면 이 Mac에서 쓸 수 있는 Apple Intelligence로 갑니다. 둘 다 없으면 다시 쓰기와 번역도 세션으로 가며 더 느리고, 요청마다 웹 도구 없는 별도 대화를 씁니다(답변 중인 질문 뒤에서 아무리 오래 기다려도 `@question` 대화는 절대 쓰지 않음). 자동 완성은 이 선택을 따르지 않습니다. 어떤 AI를 골라도 항상 AllInOneIME Cloud를 쓰며 로그인이 필요합니다. 로그인하지 않으면 꺼져 있고, 다른 AI가 대신하지 않습니다. 설정은 고른 CLI 아래에 어느 것을 쓰는지 알려 주고, AI 제목 오른쪽 줄은 `@question`이 그 CLI를 쓴다고 알려 줍니다. 세션이 답할 수 없으면(미설치, 로그아웃, 시작 불가, 웹으로 제한 불가, 사용 한도, 만료된 AWS 로그인, 30초 안에 무응답, 30초 뒤에도 이전 질문에 답하는 중, 또는 CLI가 답하기 전 대화를 압축하는 중: Claude Code의 `compact_boundary`나 compacting 상태, Codex의 컨텍스트 압축. 끝나길 기다리지 않음), 빠른 대체가 즉시 답하고 패널이 이유를 알려 줍니다(대체가 없으면 이유를 말하며 질문이 실패). 시작하지 못한 CLI는 다시 확인할 때까지 설정 → AI에 그렇게 표시됩니다. 패널 머리글은 누가 답했는지(CLI(Claude, Codex, Antigravity, Kiro) 또는 모델)를, 바닥글은 그 답으로 CLI의 대화가 새것일 때(첫 질문, 또는 재시작 뒤 재개할 수 없어 이전 차례가 없는 질문) "새 대화"를, CLI가 알려 주면 그 차례에 쓴 토큰(`12k tokens`)을 표시합니다. 3분 동안 아무 말이 없거나 Esc 후 5초 안에 멈추지 않는 답은 세션 프로세스를 끝내며, 다음 질문이 다시 시작합니다. 이전 설정(`questionBackend` 없음)은 제공업체를 그대로 씁니다.

세션을 직접 열어 기록을 읽으려면 터미널에서(에이전트별 한 줄):

- Claude Code: `cd ~/Library/Application\ Support/AllInOneIME/claude-session && claude --resume AllInOneIME`(각 대화의 이름은 AllInOneIME입니다. Claude Code는 세션 자체 폴더에서만 이름을 찾고, 같은 이름이 여럿이면 모두 나열합니다).
- Codex: `codex resume AllInOneIME`(각 대화의 thread 이름은 AllInOneIME). `codex-session`에서 `codex resume`을 실행해도 나열됩니다.
- Antigravity: `cd ~/Library/Application\ Support/AllInOneIME/antigravity-session && agy --continue`(Antigravity는 밖에서 대화 이름을 지을 수 없고 스스로 제목을 붙입니다. 이 폴더의 대화는 입력기의 것이며 거기서 `/resume`으로 나열합니다).
- Kiro CLI: `cd ~/Library/Application\ Support/AllInOneIME/kiro-session && kiro-cli chat --resume`(Kiro CLI도 이름을 지을 수 없습니다. 폴더의 최신 것이 입력기의 마지막 대화입니다).

## 개인정보 보호

입력은 로컬에서 처리됩니다. 텍스트가 나가는 것은 의도적으로 보낼 때(명령에서 실행 키를 누를 때), 또는 텍스트를 보낸다고 밝힌, 직접 켠 기능(자동 완성 등)을 쓸 때뿐이며, 그 기능에 지정된 AI 제공업체나 서비스에만 보냅니다. 로그에는 입력 내용을 기록하지 않습니다. 아래에 세 가지를 설명하며, 마지막 것은 별도의 제목 아래에 있습니다. 그 밖의 모든 항목과 전송 대상, 끄는 스위치: [개인정보 보호 상세](../privacy.md).

- 설정 → AI에서 Claude Code, Codex, Antigravity 또는 Kiro CLI를 고르면, `@question`과 AI 명령 대화의 이후 차례(명령의 프롬프트 포함)는 제공업체 대신 이 Mac의 해당 CLI로, 그 CLI의 계정과 서비스로 보내집니다. 지금 묻는 질문을 보내며, 값은 제공업체의 경우처럼 가리고, AllInOneIME에 관한 질문에는 사용 설명서 발췌 몇 개가 함께 갑니다. 각 대화는 세션의 새 대화이며 기록은 그 CLI에 저장됩니다(CLI 자체의 세션 기록, 세션 이름을 붙이는 CLI에서는 AllInOneIME). 한 대화에서 다음 대화로는 아무것도 넘어가지 않습니다. 어느 CLI든 세션은 웹 읽기(검색, 그리고 CLI에 해당 도구가 있으면 페이지 열기)만 할 수 있습니다. 이 Mac의 파일을 읽거나 나열하거나 바꾸거나, 명령을 실행하거나, CLI의 확장, 플러그인, 다른 에이전트를 쓸 수 없고, MCP 서버는 설정 → AI에서 선택한 것만, 그것도 읽기 전용 도구(검색, 읽기)만 씁니다. 그런 도구가 서버에 보내는 것(검색어, 읽을 페이지)은 CLI에서 직접 쓸 때처럼 그 서버가 가는 곳으로 갑니다. 직접 입력하지 않은 텍스트가 든 질문에는 아무것도 주지 않습니다. 그런 서버를 선택해 두어도 세션은 여전히 웹 페이지를 열 수 있습니다. 지시가 든 페이지나 도구 결과가, 도구가 읽은 것을 여는 주소에 넣게 할 수 있으며, 이는 둘 다 가진 모든 에이전트에 해당합니다. 선택한 서버의 읽기 전용 도구 수를 보여 주기 위해, 설정 → AI → 모델과 연결 자체가 선택할 때와 페이지가 표시될 때마다 서버에 도구 목록을 묻습니다(`initialize`, `tools/list`, 그 외 없음). 프로그램 서버는 이를 위해 이 Mac에서 시작했다가 종료하고, 원격 서버에는 CLI 설정이 주는 헤더(예: 로그인 토큰)와 함께 이 요청을 보내며, 다른 scheme, 호스트, 포트로의 리디렉션은 거부합니다. 입력한 내용은 함께 가지 않습니다. 질문에 직접 입력하지 않은 텍스트(선택한 텍스트, 스크린샷의 글자, 페이지나 다른 명령의 출력)가 있으면, 그것이 대화를 자기 주소로 보내라고 에이전트에게 지시할 수 있으므로, 세션은 사용자가 직접 입력한 주소만 가져올 수 있고 없으면 웹 도구가 꺼집니다(붙여 넣거나 받아쓰기한 텍스트에 대한 AI 명령 대화도 마찬가지이며, 그 텍스트의 주소는 입력한 것으로 치지 않고, 붙여 넣거나 받아쓰기해 넣은 질문 속 주소나 붙여 넣은 후속 입력의 주소도 마찬가지). Claude Code는 해당 주소의 사이트로 제한되고, Codex, Antigravity, Kiro CLI는 주소로 제한할 수 없어 이때 웹 도구가 없습니다(Antigravity의 hook도 이 모드에서는 웹 검색을 포함한 모든 도구를 거부). 터미널에서 이어 가면(⌘⏎) 웹 전용 세션이 아니라 직접 설정한 CLI, 즉 자신의 규칙, 설정, 권한 확인, 도구, MCP 서버를 쓰는 일반 대화형 세션입니다. 각 CLI의 로그인 여부는 CLI를 골랐거나 선택지를 열었을 때 설정 → AI만 확인합니다. 더 빠른 AI를 설정하지 않으면(위 참고) 다시 쓰기와 번역도 CLI로 가며, 각각 독립된 가리기 표를 써서 `@question` 세션에서 가린 것은 다른 앱에서 복원될 수 없습니다.
- 언어 팩 업데이트(중국어 0.7.7, 한국어와 힌디어 0.7.9): 이 팩 중 하나가 설치되어 있으면, 입력기 시작 약 30초 뒤와 업데이트를 확인할 때마다 AllInOneIME가 https://languages.allinoneime.com/packs.json 과 그 서명 `packs.json.sig`(서명된 언어 팩 목록)를 요청합니다. 목록에 가지고 있는 팩의 이 버전용 더 새 버전이 있으면, AllInOneIME가 묻지 않고 스스로 목록이 알려 주는 주소(저희 사이트 https://allinoneime.com/download/ 또는 GitHub 릴리스)에서 다운로드하고, 그 릴리스에 연결할 수 없거나 매우 느리면 자동으로 저희 사이트에서 다운로드하고(중국어는 약 35 MB, 나머지는 몇 KB), 서명과 SHA-256으로 확인한 뒤 백그라운드에서 설치합니다. 이 요청에는 시스템 기본 User-Agent(앱 이름과 빌드 번호, macOS 네트워크 라이브러리와 Darwin의 버전)만 실리고 그 외 사용자 정보는 없습니다. 설치 ID도, 입력한 내용도, 설정도 없습니다. "자동으로 업데이트 확인"(설정 → 일반)을 끄면 멈춥니다. 제거한 팩은 다시 다운로드하지 않습니다. 중국어 팩(1.1.0부터)에는 rime-ice의 Lua 스크립트가 들어 있고, 사용자 계정의 권한으로 입력기 안에서 실행됩니다(파일을 읽고 쓸 수 있음). 언어 팩 서명 키를 가진 사람은 이 방법으로 클릭 없이 이 Mac에 코드를 보낼 수 있습니다.

### 이번 주 통계: 무엇을 보관하나

- 이번 주 통계(설정 → 일반 → 이번 주, `@stats`, 메뉴 막대 패널의 카드)는 횟수와 명령 이름만 보관하며 입력 내용은 절대 보관하지 않습니다. 실행한 각 명령(이름, 직접 만든 것/내장/플러그인 여부, AI 사용 여부), 명령이 실행된 앱(번들 ID의 솔트 해시로, 앱 수만 표시), 클립보드 기록 붙여넣기, 입력기로 입력한 글자 수(숫자만, 글자 자체는 아님)를 일별로 최근 8개 달력 주 동안 `~/Library/Application Support/AllInOneIME/usage.json`(자신의 사용자 계정만 읽을 수 있음)에 저장하며 config.json에는 저장하지 않습니다. 삭제하거나 이름을 바꾼 직접 만든 명령은 거기서 이름이 사라집니다(실행 횟수는 이름 없이 유지. 그때 답을 기다리던 것은 세지 않음). 솔트는 무작위이며 그 파일에 없습니다. 입력기 자체의 키체인 항목으로 이 Mac에만 있고 동기화되지 않습니다(잃으면 새로 만들고 그때부터 이번 주의 앱을 다시 셉니다. 키체인이 저장하거나 읽지 못하면 입력기가 다시 시작할 때까지 앱을 세지 않으며 이미 센 것은 유지). 읽을 수 없는 usage.json은 덮어쓰지 않고 `usage.json.unreadable-<date>`로 옆에 둡니다. 보안 입력 중이거나 AllInOneIME가 암호 필드임을 아는 필드에서는 아무것도 세지 않습니다. 입력한 내용, 명령의 텍스트, 붙여 넣은 내용은 절대 기록하지 않으며, 시각은 하루 단위보다 세밀하게 기록하지 않습니다. 데이터는 이 Mac에 남습니다. 동기화하지 않고(iCloud로도), 전송하지 않습니다. 이미지는 복사하거나 저장한 곳에만 갑니다. 설정 → 개인정보 보호 → 학습한 내용…에 목록이 있고, 거기서 "잊기"나 "모두 잊기"를 누르면 그것들(따로 둔 것 포함)과 솔트가 삭제되며, 답을 기다리는 명령은 답이 와도 세지 않습니다.

## 개발

AllInOneIME의 빌드, 테스트, 수정 방법: [개발 상세 안내](../development.md), 그리고 모든 변경이 따르는 규칙인 [AGENTS.md](../../AGENTS.md).

버전 릴리스. 릴리스 파이프라인 [AllInOneIME-release](https://github.com/MicroZ-LLC/AllInOneIME-release)는 여기의 커밋 하나로 빌드, 서명, 공증, 게시를 합니다. 그 README에 소유자가 할 일과 작업이 실패했을 때 할 일이 있습니다. 앱 내 업데이터는 릴리스 전용 키로 서명된 https://allinoneime.com/update-v2.json 을 읽습니다. core는 끝까지 `revision:`으로 고정합니다. 파이프라인은 `exact:`를 거부합니다.

1. core의 버전은 [core 저장소](https://github.com/MicroZ-LLC/AllInOneIME-Core)에 있습니다. `release-<version>`에 보내는 풀 리퀘스트로 `Sources/AllInOneIMECore/AppVersion.swift`를 올리고, Quality gate가 통과하면 병합합니다(병합 커밋으로). 그 커밋, 즉 브랜치의 끝이 이번 릴리스가 내보내는 core입니다. 아직 태그를 달지 마세요. 태그는 옮기지 않으므로 릴리스가 나올 때까지 기다립니다(8단계).
2. 앱에 더 새 중국어 팩이 필요하면 앱보다 **먼저** [MicroZ-LLC/AllInOneIME-languages](https://github.com/MicroZ-LLC/AllInOneIME-languages)에서 팩을 게시합니다(방법은 README에 있음: 빌드, 테스트, 게시하고 `packs.json`에 서명). 그런 다음 여기의 고정 값을 올립니다: 게시한 `zh-pinyin-<version>.tar.xz`에 대해 Makefile의 `PACK_VERSION`과 `PACK_SHA256`. `make deps`가 이를 다운로드하고 테스트는 이것으로 입력합니다. 다른 rime-ice 릴리스로 만든 팩이면 `make deps`가 멈추고 `Scripts/rime-ice-files.sha256`을 갱신하는 방법을 알려 줍니다. 파이프라인은 고정한 팩의 릴리스가 있는지 확인합니다. 앱이 나오면 발견한 옛 팩은 앱이 스스로 업데이트합니다(`LanguagePackAutoUpdate`). 앱을 먼저 게시하면 팩이 나올 때까지 새 팩의 내용이 빠집니다.
3. 릴리스 커밋은 여기에서, `release-<version>`에서 갈라진 `<version>/release` 브랜치에 만듭니다:
   - 1단계의 core 커밋을 개발 주기와 같이 revision으로 고정합니다: `Package.swift`의 `coreRevision`에 지정하고 `swift package resolve`.
   - Info.plist 세 개를 올립니다: 버전(`AppVersionTests`가 core의 `AppVersion.swift`와 일치하는지 확인)과 이전 릴리스보다 큰 빌드 번호 하나.
   - 변경 기록을 씁니다: `mkdir -p build && python3 Scripts/changelog.py release <version> <YYYY-MM-DD> --summary-en "…" --summary-zh "…" > build/release-notes.md`는 두 변경 기록의 미출시 섹션에 날짜를 달고, `changes/`의 조각(변경마다 하나씩, AGENTS.md 규칙 15)을 더한 뒤 `git rm`으로 조각을 지웁니다. 요약(각 한두 문장, 10~300자, 링크 없는 일반 텍스트)은 각 섹션의 첫 줄 `**New:** …`와 `**新功能：** …`가 됩니다. 파이프라인은 업데이트 창의 문구를 거기서, 릴리스 노트를 두 섹션에서 가져옵니다. `python3 Scripts/changelog.py preview`는 아무것도 바꾸지 않고 미리 출력합니다.
   - `make lint` 후 모두(`Package.swift`, `Package.resolved`, Info.plist, 변경 기록, 삭제한 조각) 커밋하고 `release-<version>`에 풀 리퀘스트를 엽니다. "Quality gate"와 "review"가 통과하면 병합합니다. 이제 브랜치의 끝이 릴리스 커밋입니다.
   - 두 push의 Quality 실행(여기 `release-<version>`의 그 커밋과, core 저장소의 고정한 커밋)이 초록으로 끝날 때까지 기다립니다. 릴리스가 나올 때까지 어느 브랜치에도 더 병합하지 마세요. 파이프라인은 끝만 가져갑니다.
   - 잠금 해제한 Mac에서 `make test-screen`: 화면에 윈도우를 그려야 하는 테스트로, Mac mini 화면이 잠겨 있으면 CI가 건너뜁니다(Quality 실행이 경고와 요약에서 알려 주고, 주간 상태 보고서가 건너뛴 실행을 셉니다). 릴리스 커밋 자체의 Quality 실행이 건너뛰지 않은 경우가 아니면 필수입니다.
4. 그 커밋으로 파이프라인을 시작합니다: `gh workflow run release.yml -R MicroZ-LLC/AllInOneIME-release -f version=<version> -f commit=<the release commit>`. 첫 작업이 위의 모든 것과 `release-blocker` 라벨 이슈가 열려 있지 않은지 확인합니다. 그 저장소의 체크아웃에서 `python3 tools/release.py status <version>`을 실행하면 거부할 내용을 미리 나열합니다. `make release-parts`로 빌드합니다. 서명 대상은 그 `pins.json`에 고정되어 있습니다. 프로비저닝 프로파일, entitlements, 앱 바이너리, 디스크 이미지 파일을 바꾸려면 먼저 그곳에 풀 리퀘스트가 필요합니다.
5. 약 50분 뒤의 첫 클릭은 소유자의 몫입니다: GitHub Mobile에서 `1-sign-rc`를 승인합니다. 파이프라인이 앱과 디스크 이미지를 서명하고 공증한 뒤 확인합니다.
6. 그 후보를 `python3 tools/onscreen.py install <version> --run <the run's ID>`(파이프라인 체크아웃에서)로 설치하고 화면 검사를 한 뒤, 출력되는 run 번호를 소유자에게 알립니다. 두 번째 클릭도 시험해 본 소유자의 몫입니다: 그 run 번호의 `2-ship-to-all-users`를 승인합니다. 파이프라인이 GitHub 릴리스 `v<version>`을 게시하며, 릴리스 커밋에 태그 `v<version>`을 만들고 노트, 디스크 이미지의 SHA-256, 서명된 업데이트 매니페스트를 담습니다.
7. 웹사이트는 그 작업이 성공한 뒤에만(실패하면 웹사이트는 그대로 두세요. 할 일은 파이프라인 README에 있음): 릴리스를 시작한 사람이 MicroZ-LLC/AllInOneIME-site에 풀 리퀘스트를 열어 그 릴리스의 `update-v2.json`과 `update-v2.json.sig`를 바이트 그대로 `public/`에 넣습니다. 병합하면 사이트가 배포됩니다(`Deploy` 워크플로). 두 파일이 올라갔는지 확인하세요. 앱은 하루 한 번 확인하며, `AllInOneIME --check-update`로 앱이 무엇을 보는지 알 수 있습니다. 0.7.0 이하가 읽는 `update.json`(과 `.sig`)은 그대로 둡니다. 영구히 0.7.1을 가리킵니다.
8. core에 태그를 답니다: `git push <the core's remote> <the pinned commit>:refs/tags/v<version>`. Windows 셸(MicroZ-LLC/AllInOneIME-Windows)은 그 태그로 빌드하며, core의 "Release tags" 규칙은 옮기거나 삭제하는 것을 거부합니다. 이후 발견한 core 버그는 새 버전이 필요합니다.
9. 그다음에야 `release-<version>`에서 `mainline`으로 릴리스 풀 리퀘스트를 보냅니다. 게이트의 `make core-pin`은 고정한 커밋이 core의 태그 `v<version>`이기를 요구합니다(릴리스한 방식인 `revision:` 또는 `exact:`). "Quality gate"와 "review"가 통과하면 병합 커밋으로 병합해, 태그한 릴리스 커밋이 `mainline`에 있게 합니다. 병합 커밋에는 태그를 달지 않습니다.
10. [core 저장소](https://github.com/MicroZ-LLC/AllInOneIME-Core)에서 `release-<version>`에서 그 `mainline`으로 풀 리퀘스트를 보내 병합합니다(병합 커밋). 그런 다음 두 저장소에서 함께 `mainline`에서 다음 `release-<next>`를 만들고, 여기서는 새 `release-<next>`로 보내는 풀 리퀘스트로 core의 `release-<next>` 헤드를 고정해 다음 주기를 엽니다(`coreRevision`, 그다음 `swift package resolve`).

**파이프라인을 쓸 수 없으면 수동으로** 합니다(GitHub Actions가 며칠 동안 멈췄고 릴리스를 미룰 수 없을 때). Developer ID 인증서와 릴리스 키가 키체인에 있는 Mac에서 진행합니다. 1~3단계는 같고, 그다음 릴리스 커밋에서(`git checkout <it>`):

- `make dmg NOTARY_PROFILE=<profile>`: `build/AllInOneIME-<version>.dmg`와 `.sha256`, 그리고 `build/AllInOneIME-<version>-update.zip`(디스크 이미지의 설치 프로그램이 담는 것과 같은 두 앱). 앱과 이미지는 키체인의 Developer ID Application 인증서로 서명되고, 이미지는 그 `xcrun notarytool` 키체인 프로파일로 공증해 staple합니다. 입력기에는 Developer ID 프로비저닝 프로파일(`Resources/Signing/AllInOneIME-DeveloperID.provisionprofile`, `DIST_PROFILE`)이 있고 이것이 키체인 entitlements를 부여합니다. 프로파일에 서명 인증서가 없거나, 모든 기기를 대상으로 하지 않거나, 남은 기간이 30일 미만이거나(`Scripts/profile-entitlements.sh`), 서명에 키체인 entitlements가 없으면 빌드가 멈추며, 서명한 입력기를 한 번 실행합니다(프로파일이 맞지 않으면 macOS가 종료). `DIST_PROFILE`이 비어 있어도 멈춥니다. entitlements가 없는 릴리스는 iCloud 키체인으로 옮긴 모든 키를 볼 수 없게 됩니다. 앱에 GPL 항목이 있어도 멈춥니다(`Scripts/check-bundle-licenses.sh`). 프로파일에는 팀의 Developer ID Application 인증서 세 개(모두 G1)만 있습니다. 다른 것(G2)으로 서명하기 전에 그것을 포함한 새 프로파일을 개발자 포털에서(수동으로. App ID의 서명은 Xcode에 맡기지 않음) 만들어 커밋하세요.
- `make update-manifest UPDATE_SUMMARY_EN="…" UPDATE_SUMMARY_ZH="…"`에 변경 기록 요약을 넣습니다(단계적 릴리스에는 `UPDATE_SHARE=25`, 즉 스스로 설치하는 Mac의 비율도. 올리려면 더 큰 수로 다시 실행하고, 전체 대상이면 생략). 옆에 체크아웃한 웹사이트 저장소 MicroZ-LLC/AllInOneIME-site(`../AllInOneIME-site` 또는 `SITE_DIR`이 가리키는 곳)에 `public/update-v2.json`(버전, 빌드 번호, 최소 macOS는 앱에서 읽고, 자산 주소, 크기, SHA-256, 릴리스 노트 주소, 요약)을 쓰고, 로그인 키체인의 키(`allinoneime-releases-signing`. macOS가 접근 허용을 물을 수 있음)로 서명해 `update-v2.json.sig`를 만듭니다. 둘 다 거기서 커밋하고 아직 push하지 마세요.
- GitHub 릴리스 `v<version>`을 릴리스 커밋의 초안으로: 디스크 이미지, `.sha256`, 업데이트 아카이브, 노트는 `build/release-notes.md`이고 끝에 디스크 이미지의 SHA-256 줄을 넣습니다. 게시하면 태그가 생기며 이는 소유자의 몫입니다(여기서 태그는 관리자와 파이프라인의 App만 만들 수 있음). 게시 뒤에는 아무것도 바꿀 수 없으므로 모든 파일을 먼저 넣습니다.
- 파일이 다운로드되면 웹사이트 커밋을 `main`에 push해 배포합니다. 그다음 8~10단계를 진행합니다.

## 라이선스

Copyright © 2026 MicroZ LLC. 소스는 [Functional Source License 1.1](../../LICENSE)(FSL-1.1-ALv2)로 공개됩니다. 경쟁 제품을 제외한 모든 용도로 사용하고, 읽고, 바꾸고, 공유할 수 있습니다. 각 버전은 출시 2년 뒤 Apache-2.0이 됩니다. 0.6.1까지의 버전은 GPL-3.0으로 출시되었으며 계속 그 라이선스로 받을 수 있습니다.

제3자 구성 요소(librime과 그 플러그인은 BSD-3-Clause. 중국어 언어 팩의 rime-ice 데이터와 Lua 스크립트는 GPL-3.0, 속성 데이터는 LGPL-3.0이며 모두 앱에 들어 있지 않음. 주음 데이터인 rime-bopomofo, rime-terra-pinyin, rime-stroke, rime-essay와 우비의 rime-wubi는 LGPL-3.0)는 [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md)에 나열되어 있습니다.
