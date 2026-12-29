<div align="center">

[English](../../README.md) · [简体中文](../../README.zh-CN.md) · [繁體中文](README_zh-TW.md) · [日本語](README_ja.md) · [한국어](README_ko.md) · **Français** · [Deutsch](README_de.md) · [Español](README_es.md) · [Português (Brasil)](README_pt-BR.md) · [Italiano](README_it.md) · [Русский](README_ru.md) · [Tiếng Việt](README_vi.md) · [ไทย](README_th.md) · [Bahasa Indonesia](README_id.md) · [हिन्दी](README_hi.md) · [العربية](README_ar.md) · [Türkçe](README_tr.md)

*Ceci est une traduction du README anglais ; en cas de divergence, c'est la [version anglaise](../../README.md) qui fait foi.*

<br>

<img src="../../Resources/AppIcon.png" width="112" alt="Icône d'AllInOneIME">

# AllInOneIME

## Partout où vous écrivez, l'IA s'allume.

**Dans n'importe quelle app, tapez `@` et ce que vous avez. La liste propose quoi en faire, le plus probable en premier. ⏎ et c'est fait.**

**[Télécharger](https://allinoneime.com/download)** · **[Guide d'utilisation](https://allinoneime.com/guide/)** · **[Site web](https://allinoneime.com)**

[![Version](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#installation)
[![Notarié par Apple](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#installation)
[![Licence : FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](../../LICENSE)

<img src="../media/agent-slack-en.webp" width="100%" alt="Confiez une tâche à @agent dans Slack, passez à autre chose : le résultat revient dans le champ de message.">

**Confiez une tâche à `@agent` dans Slack, passez à autre chose : le résultat revient dans le champ de message.**

</div>

## Fonctionnalités

- **[Complétion automatique](../input.md#autocomplete-beta-new)** : tapez simplement. `3+5=` donne `8`, `5 miles` des kilomètres, `3pm PST` l'heure chez vous, et `Tab` l'insère. Écrivez une promesse avec sa date et `Tab` en fait un rappel. Vos phrases sont complétées aussi. Connectez-vous, puis activez-la dans les Réglages.
- **Écrivez vite, choisissez mieux** : `@improve` améliore, `@translate` traduit et `@reply` répond à un message. Vous pouvez aussi sélectionner un texte existant et taper `@`.
- **Pour demander quelque chose, `@`** : Posez une question, ouvrez une app ou confiez une tâche à Claude Code avec `@agent`. Aucune commande à apprendre : la liste dit ce que fera `⏎`.
- **Le chinois et l'anglais sans changer de langue** : Il permet de taper en anglais, en chinois (pinyin, shuangpin, zhuyin, wubi, quick), en français, en coréen et en hindi.
- **[Historique du presse-papiers](../input.md#clipboard-history-new)** : ⌃V affiche le texte et les images copiés récemment et insère celui que vous choisissez.
- **[Vos propres commandes](../own-commands.md)** : Ajoutez des commandes dans les Réglages : une instruction IA, un programme, une page web, un texte, ou des suggestions d'un programme.

## Nouveautés de la 0.8.0

- **[`@agent` dans Slack](../guide/commands/agent.md)** : Claude Code travaille en arrière-plan et remet sa réponse dans le champ de message, à vous de la lire et de l'envoyer. Dans les autres apps, cliquez sur la tâche terminée pour revenir là où vous l'avez demandée : la réponse s'affiche à côté du curseur.
- **[Le chinois après `@`](../guide/features/typing-chinese.md)** se tape comme partout ailleurs, et ⏎ insère les lettres telles quelles : un mot anglais entre dans une phrase chinoise sans changer de langue. Les lettres comme `xswl` insérées avec ⏎ sont mémorisées.
- **Du pinyin tapé par erreur en anglais** : sélectionnez les lettres, tapez `@`, et ⏎ les convertit en chinois, sur ce Mac et sans IA.
- **[Verrouiller le clavier](../guide/features/clean-keyboard.md)** (depuis le panneau de la barre des menus) pour le nettoyer ; maintenez le cadenas à l'écran pendant 3 secondes pour le déverrouiller.
- **[Réglages](../settings.md)** tient en cinq pages plus légères, et un petit ⓘ dit à quoi sert une fonction.
- **Une nouvelle apparence** pour le panneau de commandes, celui de la barre des menus et les Réglages, avec un curseur qui projette une lumière douce.

[Toutes les modifications](../../CHANGELOG.md)

## Installation

1. [Téléchargez-le](https://allinoneime.com/download), ouvrez l'image disque et double-cliquez sur **Install AllInOneIME**. Il faut macOS 14 ou ultérieur, sur puce Apple ou Intel.
2. Ajoutez ensuite AllInOneIME une fois à vos méthodes de saisie (Réglages Système → Clavier → Saisie de texte → Méthodes de saisie → Modifier… → + → **Anglais** → AllInOneIME), puis passez-y avec Ctrl+Space. Au premier démarrage, il demande l'accès Accessibilité, dont il a besoin. Ajout, premier démarrage, mise à jour, désinstallation et compilation depuis les sources : [Détails d'installation](../install.md).

## Configurer l'IA

Connectez-vous à AllInOneIME Cloud pour 200 requêtes gratuites par jour, ou utilisez votre propre IA : Claude, Gemini, un service compatible OpenAI, Amazon Bedrock, Apple Intelligence sur ce Mac, ou un CLI que vous avez déjà, comme Claude Code. [Configurer l'IA](../ai-setup.md)

## Confidentialité

La saisie reste locale. Du texte sort quand vous l'envoyez exprès (la touche d’action sur une commande), ou avec une fonctionnalité que vous avez activée et qui annonce envoyer du texte, comme la complétion automatique, et uniquement vers le fournisseur d'IA ou le service indiqué pour elle. Les journaux n'enregistrent pas ce que vous tapez. La complétion automatique fait exception : elle utilise toujours AllInOneIME Cloud, quelle que soit l'IA choisie, et elle est désactivée par défaut. [Confidentialité](../privacy.md)

## En savoir plus

- [Guide d'utilisation](https://allinoneime.com/guide/)
- [Dans quelles apps il fonctionne](../app-support.md)
- [Référence détaillée (en anglais)](../README.md)
- [FAQ et dépannage](https://github.com/MicroZ-LLC/AllInOneIME/wiki)
- Comment compiler, tester et modifier AllInOneIME : [Détails du développement](../development.md), et [AGENTS.md](../../AGENTS.md), les règles que suit chaque changement.

## Licence

Copyright © 2026 MicroZ LLC. Code source disponible sous la [Functional Source License 1.1](../../LICENSE) (FSL-1.1-ALv2) : utilisez-le, lisez-le, modifiez-le et partagez-le pour tout sauf un produit concurrent. Chaque version passe sous Apache-2.0 deux ans après sa sortie. Les versions jusqu'à la 0.6.1 ont été publiées sous GPL-3.0 et restent disponibles sous cette licence.

Les composants tiers (librime et ses plug-ins sous BSD-3-Clause ; dans le pack de langue chinois, les données et scripts Lua de rime-ice sous GPL-3.0 et les données de Quick sous LGPL-3.0, rien de cela dans l'app ; les données du zhuyin, rime-bopomofo, rime-terra-pinyin, rime-stroke et rime-essay, et celles de Wubi, rime-wubi, sous LGPL-3.0) sont listés dans [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md).
