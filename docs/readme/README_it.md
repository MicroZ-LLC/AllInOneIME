<div align="center">

[English](../../README.md) · [简体中文](../../README.zh-CN.md) · [繁體中文](README_zh-TW.md) · [日本語](README_ja.md) · [한국어](README_ko.md) · [Français](README_fr.md) · [Deutsch](README_de.md) · [Español](README_es.md) · [Português (Brasil)](README_pt-BR.md) · **Italiano** · [Русский](README_ru.md) · [Tiếng Việt](README_vi.md) · [ไทย](README_th.md) · [Bahasa Indonesia](README_id.md) · [हिन्दी](README_hi.md) · [العربية](README_ar.md) · [Türkçe](README_tr.md)

*Questa è una traduzione del README in inglese; dove differiscono, fa fede [la versione inglese](../../README.md).*

<br>

<img src="../../Resources/AppIcon.png" width="112" alt="Icona di AllInOneIME">

# AllInOneIME

## Ovunque scrivi, l'IA si accende.

**In qualsiasi app, digita `@` e quello che hai. L'elenco suggerisce cosa farne, prima la cosa più probabile. ⏎ ed è fatto.**

**[Scarica](https://allinoneime.com/download)** · **[Guida all'uso](https://allinoneime.com/guide/)** · **[Sito web](https://allinoneime.com)**

[![Versione](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#installazione)
[![Autenticato da Apple](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#installazione)
[![Licenza: FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](../../LICENSE)

<img src="../media/agent-slack-en.webp" width="100%" alt="Affida un compito a @agent in Slack, passa ad altro e il risultato torna nella casella del messaggio.">

**Affida un compito a `@agent` in Slack, passa ad altro e il risultato torna nella casella del messaggio.**

</div>

## Funzioni

- **[Autocompletamento](../input.md#autocomplete-beta-new)**: basta digitare. `3+5=` dà `8`, `5 miles` i chilometri, `3pm PST` la tua ora locale, e `Tab` lo inserisce. Scrivi una promessa con la data e `Tab` ne fa un promemoria. Completa anche le frasi. Accedi e attivalo nelle impostazioni.
- **Scrivi di getto e scegli una versione migliore**: `@improve` migliora, `@translate` traduce e `@reply` risponde a un messaggio. Puoi anche selezionare un testo già scritto e digitare `@`.
- **Per chiedere qualcosa, `@`**: Fai una domanda, apri un'app o affida un compito a Claude Code con `@agent`. Nessun comando da imparare: l'elenco dice che cosa farà `⏎`.
- **Cinese e inglese senza cambiare lingua**: Si può digitare in inglese, cinese (pinyin, shuangpin, zhuyin, wubi, quick), francese, coreano e hindi.
- **[Cronologia degli appunti](../input.md#clipboard-history-new)**: ⌃V mostra il testo e le immagini copiati di recente e inserisce quello che scegli.
- **[I tuoi comandi](../own-commands.md)**: Aggiungi comandi nelle impostazioni: un'istruzione per l'IA, un programma, una pagina web, un testo o suggerimenti da un programma.

## Novità della 0.8.0

- **[`@agent` in Slack](../guide/commands/agent.md)**: Claude Code lavora in background e rimette la risposta nella casella del messaggio, così la leggi e la invii. Nelle altre app, fai clic sull'attività finita per tornare dove l'avevi chiesta: la risposta appare accanto al cursore.
- **[Il cinese dopo `@`](../guide/features/typing-chinese.md)** si digita come ovunque, e ⏎ inserisce le lettere così come sono: una parola inglese entra in una frase cinese senza cambiare lingua. Le lettere come `xswl` inserite con ⏎ vengono ricordate.
- **Pinyin digitato per sbaglio in inglese**: seleziona le lettere, digita `@` e ⏎ le trasforma in cinese, su questo Mac e senza IA.
- **[Bloccare la tastiera](../guide/features/clean-keyboard.md)** (dal pannello della barra dei menu) per pulirla; tieni premuto il lucchetto sullo schermo per 3 secondi per sbloccarla.
- **[Impostazioni](../settings.md)** ha cinque pagine più snelle, e una piccola ⓘ dice a cosa serve una funzione.
- **Un nuovo aspetto** per il pannello dei comandi, quello della barra dei menu e le impostazioni, con un cursore che proietta una luce morbida.

[Tutte le modifiche](../../CHANGELOG.md)

## Installazione

1. [Scaricalo](https://allinoneime.com/download), apri l'immagine disco e fai doppio clic su **Install AllInOneIME**. Richiede macOS 14 o successivo, con chip Apple o Intel.
2. Poi aggiungi una volta AllInOneIME alle tue sorgenti di input (Impostazioni di Sistema → Tastiera → Inserimento testo → Sorgenti di input → Modifica… → + → **Inglese** → AllInOneIME) e passa a esso con Ctrl+Space. Al primo avvio chiede il permesso di Accessibilità, di cui ha bisogno. Come aggiungerlo, primo avvio, aggiornamento, disinstallazione e compilazione dai sorgenti: [Dettagli sull'installazione](../install.md).

## Configurare l'IA

Accedi ad AllInOneIME Cloud per avere 200 richieste gratuite al giorno, oppure usa la tua IA: Claude, Gemini, servizi compatibili con OpenAI, Amazon Bedrock, Apple Intelligence su questo Mac o un CLI che hai già, come Claude Code. [Configurare l'IA](../ai-setup.md)

## Privacy

La digitazione è locale. Il testo esce quando lo invii di proposito (il tasto azione su un comando), o con una funzione che hai attivato e che dice di inviare testo, come l'autocompletamento, e solo al fornitore di IA o al servizio indicato. I log non registrano ciò che digiti. L'autocompletamento è l'eccezione: usa sempre AllInOneIME Cloud, qualunque IA tu scelga, ed è disattivato per impostazione predefinita. [Privacy](../privacy.md)

## Altro

- [Guida all'uso](https://allinoneime.com/guide/)
- [In quali app funziona](../app-support.md)
- [Riferimento dettagliato (in inglese)](../README.md)
- [Domande frequenti e risoluzione dei problemi](https://github.com/MicroZ-LLC/AllInOneIME/wiki)
- Come compilare, testare e modificare AllInOneIME: [Dettagli sullo sviluppo](../development.md) e [AGENTS.md](../../AGENTS.md), le regole che ogni modifica segue.

## Licenza

Copyright © 2026 MicroZ LLC. Sorgente disponibile sotto la [Functional Source License 1.1](../../LICENSE) (FSL-1.1-ALv2): usalo, leggilo, modificalo e condividilo per qualsiasi cosa che non sia un prodotto concorrente. Ogni versione diventa Apache-2.0 due anni dopo la sua pubblicazione. Le versioni fino alla 0.6.1 sono state rilasciate sotto GPL-3.0 e restano disponibili con quella licenza.

I componenti di terze parti (librime e i suoi plugin sotto BSD-3-Clause; il pacchetto della lingua cinese, con i dati e gli script Lua di rime-ice sotto GPL-3.0 e i dati di Quick sotto LGPL-3.0, nulla di ciò nell'app; i dati di Zhuyin, rime-bopomofo, rime-terra-pinyin, rime-stroke e rime-essay, e quelli di Wubi, rime-wubi, sotto LGPL-3.0) sono elencati in [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md).
