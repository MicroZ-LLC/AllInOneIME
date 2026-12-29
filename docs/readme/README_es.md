<div align="center">

[English](../../README.md) · [简体中文](../../README.zh-CN.md) · [繁體中文](README_zh-TW.md) · [日本語](README_ja.md) · [한국어](README_ko.md) · [Français](README_fr.md) · [Deutsch](README_de.md) · **Español** · [Português (Brasil)](README_pt-BR.md) · [Italiano](README_it.md) · [Русский](README_ru.md) · [Tiếng Việt](README_vi.md) · [ไทย](README_th.md) · [Bahasa Indonesia](README_id.md) · [हिन्दी](README_hi.md) · [العربية](README_ar.md) · [Türkçe](README_tr.md)

*Esta es una traducción del README en inglés; si difieren, [la versión en inglés](../../README.md) es la correcta.*

<br>

<img src="../../Resources/AppIcon.png" width="112" alt="Icono de AllInOneIME">

# AllInOneIME

## Dondequiera que escribas, la IA se enciende.

**En cualquier app, escribe `@` y lo que tengas. La lista sugiere qué hacer con ello, lo más probable primero. ⏎ y listo.**

**[Descargar](https://allinoneime.com/download)** · **[Guía de uso](https://allinoneime.com/guide/)** · **[Sitio web](https://allinoneime.com)**

[![Versión](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#instalación)
[![Notarizado por Apple](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#instalación)
[![Licencia: FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](../../LICENSE)

<img src="../media/agent-slack-en.webp" width="100%" alt="Encarga una tarea a @agent en Slack, sigue con lo tuyo y el resultado vuelve al cuadro del mensaje.">

**Encarga una tarea a `@agent` en Slack, sigue con lo tuyo y el resultado vuelve al cuadro del mensaje.**

</div>

## Funciones

- **[Autocompletar](../input.md#autocomplete-beta-new)**: basta con escribir. `3+5=` da `8`, `5 miles` da kilómetros, `3pm PST` da tu hora local, y `Tab` lo inserta. Escribe una promesa con su fecha y `Tab` la convierte en recordatorio. También completa tus frases. Inicia sesión y actívalo en Ajustes.
- **Escríbelo rápido y elige una versión mejor**: `@improve` mejora, `@translate` traduce y `@reply` responde a un mensaje. También puedes seleccionar un texto que ya tengas y escribir `@`.
- **Para pedir algo, `@`**: Haz una pregunta, abre una app o encarga una tarea a Claude Code con `@agent`. No hay comandos que aprender: la lista dice qué hará `⏎`.
- **Chino e inglés sin cambiar de idioma**: Permite escribir en inglés, chino (pinyin, shuangpin, zhuyin, wubi, quick), francés, coreano e hindi.
- **[Historial del portapapeles](../input.md#clipboard-history-new)**: ⌃V muestra el texto y las imágenes que has copiado últimamente e inserta el que elijas.
- **[Tus propios comandos](../own-commands.md)**: Añade comandos en Ajustes: una instrucción para la IA, un programa, una página web, un texto o sugerencias de un programa.

## Novedades de la 0.8.0

- **[`@agent` en Slack](../guide/commands/agent.md)**: Claude Code trabaja en segundo plano y devuelve la respuesta al cuadro del mensaje, para que la leas y la envíes. En otras apps, haz clic en la tarea terminada para volver a donde la pediste, y la respuesta aparece junto al cursor.
- **[El chino después de `@`](../guide/features/typing-chinese.md)** se escribe como en cualquier otro sitio, y ⏎ inserta las letras tal cual: una palabra en inglés cabe en una frase en chino sin cambiar de idioma. Las letras como `xswl` que insertas con ⏎ se recuerdan.
- **Pinyin escrito por error en inglés**: selecciona las letras, escribe `@` y ⏎ las convierte en chino, en este Mac y sin IA.
- **[Bloquear el teclado](../guide/features/clean-keyboard.md)** (desde el panel de la barra de menús) para limpiarlo; mantén pulsado el candado de la pantalla 3 segundos para desbloquearlo.
- **[Ajustes](../settings.md)** son cinco páginas más sencillas, y una pequeña ⓘ dice para qué sirve cada función.
- **Nuevo aspecto** del panel de comandos, el de la barra de menús y Ajustes, con un cursor que proyecta una luz suave.

[Todos los cambios](../../CHANGELOG.md)

## Instalación

1. [Descárgalo](https://allinoneime.com/download), abre la imagen de disco y haz doble clic en **Install AllInOneIME**. Necesita macOS 14 o posterior, con chip de Apple o Intel.
2. Después añade AllInOneIME a tus fuentes de entrada una vez (Ajustes del Sistema → Teclado → Entrada de texto → Fuentes de entrada → Editar… → + → **Inglés** → AllInOneIME) y cambia a él con Ctrl+Espacio. En el primer arranque pide el permiso de Accesibilidad, que necesita. Cómo añadirlo, primer arranque, actualización, desinstalación y compilación desde el código fuente: [Detalles de la instalación](../install.md).

## Configurar la IA

Inicia sesión en AllInOneIME Cloud y tendrás 200 solicitudes gratis al día, o usa tu propia IA: Claude, Gemini, servicios compatibles con OpenAI, Amazon Bedrock, Apple Intelligence en este Mac o un CLI que ya tengas, como Claude Code. [Configurar la IA](../ai-setup.md)

## Privacidad

Lo que escribes se queda en tu Mac. El texto solo sale cuando lo envías a propósito (la tecla de acción sobre un comando) o con una función que has activado y que indica que envía texto, como Autocompletar, y solo al proveedor de IA o al servicio indicado para ella. Los registros no guardan lo que escribes. Autocompletar es la excepción: siempre usa AllInOneIME Cloud, sea cual sea la IA que elijas, y viene desactivado. [Privacidad](../privacy.md)

## Más

- [Guía de uso](https://allinoneime.com/guide/)
- [En qué apps funciona](../app-support.md)
- [Referencia detallada (en inglés)](../README.md)
- [Preguntas frecuentes y solución de problemas](https://github.com/MicroZ-LLC/AllInOneIME/wiki)
- Cómo compilar, probar y modificar AllInOneIME: [Detalles del desarrollo](../development.md) y [AGENTS.md](../../AGENTS.md), las reglas que sigue todo cambio.

## Licencia

Copyright © 2026 MicroZ LLC. Código fuente disponible bajo la [Functional Source License 1.1](../../LICENSE) (FSL-1.1-ALv2): úsalo, léelo, modifícalo y compártelo para cualquier cosa que no sea un producto competidor. Cada versión pasa a ser Apache-2.0 dos años después de su publicación. Las versiones hasta la 0.6.1 se publicaron bajo la GPL-3.0 y siguen disponibles bajo ella.

Los componentes de terceros (librime y sus plugins bajo BSD-3-Clause; el paquete de idioma chino, con los datos y scripts Lua de rime-ice bajo GPL-3.0 y los datos de Quick bajo LGPL-3.0, nada de ello dentro de la app; los datos de Zhuyin, rime-bopomofo, rime-terra-pinyin, rime-stroke y rime-essay, y los de Wubi, rime-wubi, bajo LGPL-3.0) se enumeran en [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md).
