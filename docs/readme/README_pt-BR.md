<div align="center">

[English](../../README.md) · [简体中文](../../README.zh-CN.md) · [繁體中文](README_zh-TW.md) · [日本語](README_ja.md) · [한국어](README_ko.md) · [Français](README_fr.md) · [Deutsch](README_de.md) · [Español](README_es.md) · **Português (Brasil)** · [Italiano](README_it.md) · [Русский](README_ru.md) · [Tiếng Việt](README_vi.md) · [ไทย](README_th.md) · [Bahasa Indonesia](README_id.md) · [हिन्दी](README_hi.md) · [العربية](README_ar.md) · [Türkçe](README_tr.md)

*Esta é uma tradução do README em inglês; onde os dois divergirem, vale [o inglês](../../README.md).*

<br>

<img src="../../Resources/AppIcon.png" width="112" alt="Ícone do AllInOneIME">

# AllInOneIME

## Onde quer que você digite, a IA se acende.

**Em qualquer app, digite `@` e o que você tiver. A lista sugere o que fazer com isso, o mais provável primeiro. ⏎ e pronto.**

**[Baixar](https://allinoneime.com/download)** · **[Guia de uso](https://allinoneime.com/guide/)** · **[Site](https://allinoneime.com)**

[![Versão](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#instalação)
[![Notarizado pela Apple](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#instalação)
[![Licença: FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](../../LICENSE)

<img src="../media/agent-slack-en.webp" width="100%" alt="Passe uma tarefa ao @agent no Slack, siga com outra coisa, e o resultado volta para a caixa de mensagem.">

**Passe uma tarefa ao `@agent` no Slack, siga com outra coisa, e o resultado volta para a caixa de mensagem.**

</div>

## Recursos

- **[Autocompletar](../input.md#autocomplete-beta-new)**: é só digitar. `3+5=` dá `8`, `5 miles` dá quilômetros, `3pm PST` dá o seu horário local, e `Tab` insere. Escreva uma promessa com data e `Tab` cria um lembrete. Ele também completa suas frases. Inicie sessão e ative nos Ajustes.
- **Escreva de qualquer jeito e escolha uma versão melhor**: `@improve` melhora, `@translate` traduz e `@reply` responde a uma mensagem. Você também pode selecionar um texto que já existe e digitar `@`.
- **Para pedir algo, `@`**: Faça uma pergunta, abra um app ou passe uma tarefa ao Claude Code com `@agent`. Não há comandos para decorar: a lista diz o que o `⏎` vai fazer.
- **Chinês e inglês sem trocar de idioma**: Dá para digitar em inglês, chinês (pinyin, shuangpin, zhuyin, wubi, quick), francês, coreano e hindi.
- **[Histórico da área de transferência](../input.md#clipboard-history-new)**: ⌃V mostra o texto e as imagens que você copiou há pouco e insere o que você escolher.
- **[Seus próprios comandos](../own-commands.md)**: Adicione comandos nos Ajustes: uma instrução para a IA, um programa, uma página da web, um texto ou sugestões de um programa.

## Novidades da 0.8.0

- **[`@agent` no Slack](../guide/commands/agent.md)**: o Claude Code trabalha em segundo plano e devolve a resposta à caixa de mensagem, para você ler e enviar. Em outros apps, clique na tarefa concluída para voltar aonde você a pediu, e a resposta aparece ao lado do cursor.
- **[Chinês depois do `@`](../guide/features/typing-chinese.md)** é digitado como em qualquer outro lugar, e ⏎ insere as letras como estão: uma palavra em inglês entra em uma frase em chinês sem trocar de idioma. Letras como `xswl` inseridas com ⏎ são lembradas.
- **Pinyin digitado por engano em inglês**: selecione as letras, digite `@` e ⏎ as transforma em chinês, neste Mac e sem IA.
- **[Bloquear o teclado](../guide/features/clean-keyboard.md)** (pelo painel da barra de menus) para limpá-lo; segure o cadeado na tela por 3 segundos para desbloquear.
- **[Ajustes](../settings.md)** agora são cinco páginas mais enxutas, e um pequeno ⓘ diz para que serve cada recurso.
- **Um novo visual** para o painel de comandos, o da barra de menus e os Ajustes, com um cursor que projeta uma luz suave.

[Todas as mudanças](../../CHANGELOG.md)

## Instalação

1. [Baixe](https://allinoneime.com/download), abra a imagem de disco e clique duas vezes em **Install AllInOneIME**. Requer macOS 14 ou posterior, com chip da Apple ou Intel.
2. Depois adicione o AllInOneIME às suas fontes de entrada uma vez (Ajustes do Sistema → Teclado → Entrada de Texto → Fontes de Entrada → Editar… → + → **Inglês** → AllInOneIME) e alterne para ele com Ctrl+Espaço. A primeira execução pede a permissão de Acessibilidade, da qual ele precisa. Como adicionar, primeira execução, atualização, desinstalação e compilação a partir do código-fonte: [Detalhes da instalação](../install.md).

## Configurar a IA

Inicie sessão no AllInOneIME Cloud e tenha 200 solicitações grátis por dia, ou use a sua própria IA: Claude, Gemini, serviços compatíveis com a OpenAI, Amazon Bedrock, Apple Intelligence neste Mac ou um CLI que você já tem, como o Claude Code. [Configurar a IA](../ai-setup.md)

## Privacidade

A digitação é local. O texto sai quando você o envia de propósito (a tecla de ação em um comando) ou com um recurso que você ligou e que diz que envia texto, como o Autocompletar, e somente para o provedor de IA ou serviço indicado para ele. Os logs não registram o que você digita. O Autocompletar é a exceção: sempre usa o AllInOneIME Cloud, seja qual for a IA que você escolher, e vem desligado. [Privacidade](../privacy.md)

## Mais

- [Guia de uso](https://allinoneime.com/guide/)
- [Em quais apps funciona](../app-support.md)
- [Referência detalhada (em inglês)](../README.md)
- [Perguntas frequentes e solução de problemas](https://github.com/MicroZ-LLC/AllInOneIME/wiki)
- Como compilar, testar e alterar o AllInOneIME: [Detalhes do desenvolvimento](../development.md) e [AGENTS.md](../../AGENTS.md), as regras que toda alteração segue.

## Licença

Copyright © 2026 MicroZ LLC. Código-fonte disponível sob a [Functional Source License 1.1](../../LICENSE) (FSL-1.1-ALv2): use, leia, altere e compartilhe para qualquer coisa que não seja um produto concorrente. Cada versão passa a ser Apache-2.0 dois anos após o lançamento. As versões até a 0.6.1 foram lançadas sob a GPL-3.0 e continuam disponíveis sob ela.

Os componentes de terceiros (librime e seus plug-ins sob BSD-3-Clause; o pacote de idioma chinês, com os dados e scripts Lua do rime-ice sob GPL-3.0 e os dados do Quick sob LGPL-3.0, nada disso dentro do app; os dados do Zhuyin, rime-bopomofo, rime-terra-pinyin, rime-stroke e rime-essay, e os do Wubi, rime-wubi, sob LGPL-3.0) estão listados em [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md).
