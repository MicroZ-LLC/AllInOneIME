<div align="center">

[English](../../README.md) · [简体中文](../../README.zh-CN.md) · [繁體中文](README_zh-TW.md) · [日本語](README_ja.md) · [한국어](README_ko.md) · [Français](README_fr.md) · **Deutsch** · [Español](README_es.md) · [Português (Brasil)](README_pt-BR.md) · [Italiano](README_it.md) · [Русский](README_ru.md) · [Tiếng Việt](README_vi.md) · [ไทย](README_th.md) · [Bahasa Indonesia](README_id.md) · [हिन्दी](README_hi.md) · [العربية](README_ar.md) · [Türkçe](README_tr.md)

*Dies ist eine Übersetzung der englischen README; wo sie voneinander abweichen, gilt die [englische Fassung](../../README.md).*

<br>

<img src="../../Resources/AppIcon.png" width="112" alt="AllInOneIME-Symbol">

# AllInOneIME

## Wo immer du tippst, leuchtet KI auf.

**Tippe in jeder App `@` und was du gerade hast. Die Liste schlägt vor, was sich damit machen lässt, das Wahrscheinlichste zuerst. ⏎, und schon ist es erledigt.**

**[Download](https://allinoneime.com/download)** · **[Anleitung](https://allinoneime.com/guide/)** · **[Website](https://allinoneime.com)**

[![Release](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#installation)
[![Von Apple notarisiert](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#installation)
[![Lizenz: FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](../../LICENSE)

<img src="../media/agent-slack-en.webp" width="100%" alt="Gib @agent in Slack eine Aufgabe, mach etwas anderes, und das Ergebnis kommt zurück ins Nachrichtenfeld.">

**Gib `@agent` in Slack eine Aufgabe, mach etwas anderes, und das Ergebnis kommt zurück ins Nachrichtenfeld.**

</div>

## Funktionen

- **[Autovervollständigen](../input.md#autocomplete-beta-new)**: einfach tippen. `3+5=` ergibt `8`, `5 miles` Kilometer, `3pm PST` deine Ortszeit, und `Tab` fügt es ein. Schreib eine Zusage mit Zeitpunkt, und `Tab` macht daraus eine Erinnerung. Auch angefangene Sätze werden ergänzt. Anmelden und in den Einstellungen einschalten.
- **Schnell hinschreiben, Besseres aussuchen**: `@improve` verbessert, `@translate` übersetzt und `@reply` beantwortet eine Nachricht. Oder markiere vorhandenen Text und tippe `@`.
- **Für Aufgaben: `@`**: Stell eine Frage, öffne eine App oder gib Claude Code mit `@agent` eine Aufgabe. Du musst keine Befehle lernen: Die Liste sagt, was `⏎` tut.
- **Chinesisch und Englisch ohne Umschalten**: Du kannst Englisch, Chinesisch (Pinyin, Shuangpin, Zhuyin, Wubi, Quick), Französisch, Koreanisch und Hindi tippen.
- **[Verlauf der Zwischenablage](../input.md#clipboard-history-new)**: ⌃V zeigt die zuletzt kopierten Texte und Bilder und fügt das gewählte ein.
- **[Eigene Befehle](../own-commands.md)**: Füge in den Einstellungen Befehle hinzu: eine KI-Anweisung, ein Programm, eine Webseite, einen Text oder Vorschläge aus einem Programm.

## Neu in 0.8.0

- **[`@agent` in Slack](../guide/commands/agent.md)**: Claude Code arbeitet im Hintergrund und legt die Antwort zurück ins Nachrichtenfeld, damit du sie liest und sendest. In anderen Apps bringt dich ein Klick auf die fertige Aufgabe dorthin zurück, wo du gefragt hast, und die Antwort erscheint neben der Schreibmarke.
- **[Chinesisch nach `@`](../guide/features/typing-chinese.md)** tippst du wie überall sonst, und ⏎ setzt die Buchstaben unverändert ein: So passt ein englisches Wort ohne Umschalten in einen chinesischen Satz. Buchstaben wie `xswl`, die du mit ⏎ einsetzt, werden gemerkt.
- **Pinyin versehentlich auf Englisch getippt**: Buchstaben auswählen, `@` tippen, und ⏎ macht daraus Chinesisch, auf diesem Mac und ohne KI.
- **[Tastatur sperren](../guide/features/clean-keyboard.md)** (im Menüleistenfenster), um sie zu putzen; zum Entsperren das Schloss auf dem Bildschirm 3 Sekunden gedrückt halten.
- **[Einstellungen](../settings.md)** hat fünf übersichtlichere Seiten, und ein kleines ⓘ sagt, wozu eine Funktion da ist.
- **Ein neues Aussehen** für Befehlsfenster, Menüleistenfenster und Einstellungen, mit einer Schreibmarke, die ein weiches Licht wirft.

[Alle Änderungen](../../CHANGELOG.md)

## Installation

1. [Lade es herunter](https://allinoneime.com/download), öffne das Image und doppelklicke auf **Install AllInOneIME**. Es braucht macOS 14 oder neuer, auf Apple-Chips oder Intel.
2. Füge AllInOneIME dann einmal zu deinen Eingabequellen hinzu (Systemeinstellungen → Tastatur → Texteingabe → Eingabequellen → Bearbeiten … → + → **Englisch** → AllInOneIME) und wechsle mit Ctrl+Space dorthin. Beim ersten Start wird nach den Bedienungshilfen gefragt, die es benötigt. Hinzufügen, erster Start, Aktualisieren, Deinstallieren und Bauen aus dem Quellcode: [Details zur Installation](../install.md).

## KI einrichten

Melde dich bei AllInOneIME Cloud an und nutze 200 Anfragen am Tag kostenlos. Oder nimm deine eigene KI: Claude, Gemini, OpenAI-kompatible Dienste, Amazon Bedrock, Apple Intelligence auf diesem Mac oder ein CLI, das du schon hast, etwa Claude Code. [KI einrichten](../ai-setup.md)

## Datenschutz

Das Tippen bleibt lokal. Text geht hinaus, wenn du ihn absichtlich sendest (die Aktionstaste bei einem Befehl) oder mit einer von dir eingeschalteten Funktion, die angibt, dass sie Text sendet, etwa Autovervollständigen, und nur an den dafür genannten KI-Anbieter oder Dienst. Protokolle zeichnen nicht auf, was du tippst. Autovervollständigen ist die Ausnahme: Es nutzt immer AllInOneIME Cloud, egal welche KI du wählst, und ist standardmäßig aus. [Datenschutz](../privacy.md)

## Mehr

- [Anleitung](https://allinoneime.com/guide/)
- [In welchen Apps es funktioniert](../app-support.md)
- [Ausführliche Referenz (englisch)](../README.md)
- [Häufige Fragen und Fehlerbehebung](https://github.com/MicroZ-LLC/AllInOneIME/wiki)
- Wie man AllInOneIME baut, testet und ändert: [Details zur Entwicklung](../development.md) und [AGENTS.md](../../AGENTS.md), die Regeln, denen jede Änderung folgt.

## Lizenz

Copyright © 2026 MicroZ LLC. Der Quellcode ist unter der [Functional Source License 1.1](../../LICENSE) (FSL-1.1-ALv2) verfügbar: Du darfst ihn nutzen, lesen, ändern und weitergeben, für alles außer ein Konkurrenzprodukt. Jede Version wird zwei Jahre nach ihrer Veröffentlichung Apache-2.0. Versionen bis 0.6.1 wurden unter der GPL-3.0 veröffentlicht und bleiben darunter verfügbar.

Komponenten Dritter (librime und seine Plug-ins unter BSD-3-Clause; im chinesischen Sprachpaket die Daten und Lua-Skripte von rime-ice unter GPL-3.0 und die Daten von Quick unter LGPL-3.0, nichts davon in der App; die Daten von Zhuyin, rime-bopomofo, rime-terra-pinyin, rime-stroke und rime-essay, und von Wubi, rime-wubi, unter LGPL-3.0) sind in [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md) aufgeführt.
