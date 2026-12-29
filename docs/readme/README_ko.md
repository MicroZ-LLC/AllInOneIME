<div align="center">

[English](../../README.md) · [简体中文](../../README.zh-CN.md) · [繁體中文](README_zh-TW.md) · [日本語](README_ja.md) · **한국어** · [Français](README_fr.md) · [Deutsch](README_de.md) · [Español](README_es.md) · [Português (Brasil)](README_pt-BR.md) · [Italiano](README_it.md) · [Русский](README_ru.md) · [Tiếng Việt](README_vi.md) · [ไทย](README_th.md) · [Bahasa Indonesia](README_id.md) · [हिन्दी](README_hi.md) · [العربية](README_ar.md) · [Türkçe](README_tr.md)

*이 문서는 영어 README의 번역본입니다. 두 문서의 내용이 다를 경우 [영어 문서](../../README.md)가 기준입니다.*

<br>

<img src="../../Resources/AppIcon.png" width="112" alt="AllInOneIME 아이콘">

# AllInOneIME

## `@`를 치고, 무엇이든 입력하세요.

**어떤 앱에서든 `@`를 치고 무엇이든 입력하세요. 목록이 할 수 있는 일을 가능성이 높은 순서로 제안합니다. ⏎를 누르면 끝입니다.**

**[다운로드](https://allinoneime.com/download)** · **[사용 설명서](https://allinoneime.com/guide/)** · **[웹사이트](https://allinoneime.com)**

[![릴리스](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#설치)
[![Apple 공증 완료](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#설치)
[![라이선스: FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](../../LICENSE)

<img src="../media/agent-slack-en.webp" width="100%" alt="Slack에서 @agent에게 일을 맡기고 다른 일을 하면, 결과가 메시지 입력란으로 돌아옵니다.">

**Slack에서 `@agent`에게 일을 맡기고 다른 일을 하면, 결과가 메시지 입력란으로 돌아옵니다.**

</div>

## `@` 하나로 무엇이든

<img src="../media/anything-en.webp" width="100%" alt="@ 하나로 무엇이든">

계산, 앱 열기, 미리 알림, AI에게 질문. 외울 명령이 없습니다. `⏎`를 누르면 무엇을 하는지 목록에 나옵니다.

## 대충 쓰고, 좋은 문장을 고르기

<img src="../media/improve-en.webp" width="100%" alt="대충 쓰고, 좋은 문장을 고르기">

`@improve`는 다듬고, `@translate`는 번역하고, `@reply`는 답장을 써 줍니다. 이미 있는 글을 선택하고 매직 키를 눌러도 됩니다.

## 중국어와 영어를 전환 없이

<img src="../media/chinese-en.webp" width="100%" alt="중국어와 영어를 전환 없이">

영어, 중국어(병음, 쌍병, 주음, 오필, 속성), 프랑스어, 한국어, 힌디어를 입력할 수 있습니다.

## 그리고

- **[클립보드 기록](../input.md#clipboard-history-new)**: ⌃V로 최근 복사한 텍스트와 이미지를 보고, 고른 것을 넣습니다.
- **[자동 완성](../input.md#autocomplete-beta-new)**: 문장의 나머지가 커서 뒤에 회색으로 보이고 Tab으로 넣습니다(베타).
- **[나만의 명령](../own-commands.md)**: 설정에서 명령 추가: AI 지시문, 프로그램, 웹 페이지, 텍스트, 또는 프로그램의 제안.

## 0.8.0의 새로운 기능

- **[Slack에서 `@agent`](../guide/commands/agent.md)**: Claude Code가 백그라운드에서 작업하고 답을 메시지 입력란에 다시 넣어 줍니다. 읽어 보고 직접 보내면 됩니다. 다른 앱에서는 끝난 작업을 클릭하면 요청했던 곳으로 돌아가고 답이 커서 옆에 표시됩니다.
- **[매직 키 다음의 중국어 입력](../guide/features/typing-chinese.md)**이 평소 입력과 같아졌습니다. ⏎를 누르면 글자가 그대로 들어가므로 중국어 문장에 영어 단어를 전환 없이 넣을 수 있습니다. `xswl`처럼 ⏎로 넣은 글자는 기억됩니다.
- **영어 상태로 잘못 친 병음**: 글자를 선택하고 매직 키를 누른 뒤 ⏎를 누르면 중국어로 바뀝니다. 이 Mac에서만 처리되며 AI를 쓰지 않습니다.
- **[키보드 잠금](../guide/features/clean-keyboard.md)** (메뉴 막대 패널 위쪽의 키보드 아이콘에서): 키보드를 닦는 동안 잠그고, 화면의 자물쇠를 3초 동안 누르고 있으면 풀립니다.
- **[설정](../settings.md)**이 다섯 페이지로 줄고 각 페이지가 간결해졌으며, 작은 ⓘ가 기능의 용도를 알려 줍니다.
- **새로운 모습**: 명령 패널, 메뉴 막대 패널, 설정이 새로워졌고 커서에서 부드러운 빛이 나옵니다.

[모든 변경 사항](../../CHANGELOG.md)

## 설치

1. [다운로드](https://allinoneime.com/download)해서 열고 **Install AllInOneIME**를 두 번 클릭합니다. macOS 14 이상이 필요합니다(Apple Silicon, Intel).
2. 그런 다음 AllInOneIME를 입력 소스에 한 번 추가하고(시스템 설정 → 키보드 → 텍스트 입력 → 입력 소스 → 편집… → + → **영어** → AllInOneIME), Ctrl+Space로 전환합니다. 처음 실행하면 필요한 손쉬운 사용 권한을 요청합니다. 추가, 첫 실행, 업데이트, 제거, 소스에서 빌드하기: [설치 상세 안내](../install.md).

## AI 설정

AllInOneIME Cloud에 로그인하면 하루 200회까지 무료입니다. Claude, Gemini, OpenAI 호환 서비스, Amazon Bedrock, 이 Mac의 Apple Intelligence, 이미 쓰는 CLI(Claude Code 등)를 써도 됩니다. [AI 설정](../ai-setup.md)

## 개인정보 보호

입력은 로컬에서 처리됩니다. 텍스트가 나가는 것은 의도적으로 보낼 때(명령에서 실행 키를 누를 때), 또는 텍스트를 보낸다고 밝힌, 직접 켠 기능(자동 완성 등)을 쓸 때뿐이며, 그 기능에 지정된 AI 제공업체나 서비스에만 보냅니다. 로그에는 입력 내용을 기록하지 않습니다. [개인정보 보호](../privacy.md)

## 더 보기

- [사용 설명서](https://allinoneime.com/guide/)
- [지원하는 앱](../app-support.md)
- [자세한 참고 문서(영어)](../README.md)
- [자주 묻는 질문과 문제 해결](https://github.com/MicroZ-LLC/AllInOneIME/wiki)
- AllInOneIME의 빌드, 테스트, 수정 방법: [개발 상세 안내](../development.md), 그리고 모든 변경이 따르는 규칙인 [AGENTS.md](../../AGENTS.md).

## 라이선스

Copyright © 2026 MicroZ LLC. 소스는 [Functional Source License 1.1](../../LICENSE)(FSL-1.1-ALv2)로 공개됩니다. 경쟁 제품을 제외한 모든 용도로 사용하고, 읽고, 바꾸고, 공유할 수 있습니다. 각 버전은 출시 2년 뒤 Apache-2.0이 됩니다. 0.6.1까지의 버전은 GPL-3.0으로 출시되었으며 계속 그 라이선스로 받을 수 있습니다.

제3자 구성 요소(librime과 그 플러그인은 BSD-3-Clause. 중국어 언어 팩의 rime-ice 데이터와 Lua 스크립트는 GPL-3.0, 속성 데이터는 LGPL-3.0이며 모두 앱에 들어 있지 않음. 주음 데이터인 rime-bopomofo, rime-terra-pinyin, rime-stroke, rime-essay와 우비의 rime-wubi는 LGPL-3.0)는 [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md)에 나열되어 있습니다.
