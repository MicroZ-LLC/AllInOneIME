<div align="center">

[English](../../README.md) · [简体中文](../../README.zh-CN.md) · [繁體中文](README_zh-TW.md) · [日本語](README_ja.md) · [한국어](README_ko.md) · [Français](README_fr.md) · [Deutsch](README_de.md) · [Español](README_es.md) · [Português (Brasil)](README_pt-BR.md) · [Italiano](README_it.md) · [Русский](README_ru.md) · [Tiếng Việt](README_vi.md) · [ไทย](README_th.md) · [Bahasa Indonesia](README_id.md) · [हिन्दी](README_hi.md) · [العربية](README_ar.md) · **Türkçe**

*Bu, İngilizce README'nin bir çevirisidir; ikisi arasında fark olduğunda [İngilizce README](../../README.md) esas alınır.*

<br>

<img src="../../Resources/AppIcon.png" width="112" alt="AllInOneIME simgesi">

# AllInOneIME

## Nerede yazarsanız, yapay zekâ orada parlar.

**Herhangi bir uygulamada `@` ve elinizdekini yazın. Liste onunla ne yapılacağını önerir, en olası olan en üstte. ⏎, tamamdır.**

**[İndir](https://allinoneime.com/download)** · **[Kullanım kılavuzu](https://allinoneime.com/guide/)** · **[Web sitesi](https://allinoneime.com)**

[![Sürüm](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#kurulum)
[![Apple tarafından onaylı](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#kurulum)
[![Lisans: FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](../../LICENSE)

<img src="../media/agent-slack-en.webp" width="100%" alt="Slack'te @agent'a bir iş verin, başka bir şeyle uğraşın; sonuç mesaj kutusuna geri gelsin.">

**Slack'te `@agent`'a bir iş verin, başka bir şeyle uğraşın; sonuç mesaj kutusuna geri gelsin.**

</div>

## Özellikler

- **[Otomatik tamamlama](../input.md#autocomplete-beta-new)**: yalnızca yazın. `3+5=` size `8`, `5 miles` kilometre, `3pm PST` bulunduğunuz yerin saatini verir; `Tab` ekler. Zamanıyla birlikte bir söz yazın, `Tab` onu anımsatıcıya ekler. Yarım cümleleri de tamamlar. Giriş yapıp Ayarlar'dan açın.
- **Aklınıza geldiği gibi yazın, iyisini seçin**: `@improve` düzeltir, `@translate` çevirir, `@reply` bir mesajı yanıtlar. Var olan bir metni seçip `@` da yazabilirsiniz.
- **Bir şey yaptırmak için `@`**: Soru sorun, uygulama açın ya da `@agent` ile Claude Code'a iş verin. Öğrenecek komut yok: `⏎` tuşunun ne yapacağını liste söyler.
- **Çince ve İngilizce, dil değiştirmeden**: İngilizce, Çince (Pinyin, Shuangpin, Zhuyin, Wubi, Quick), Fransızca, Korece ve Hintçe yazabilirsiniz.
- **[Pano geçmişi](../input.md#clipboard-history-new)**: ⌃V son kopyaladığınız metin ve görselleri gösterir ve seçtiğinizi ekler.
- **[Kendi komutlarınız](../own-commands.md)**: Settings'te komut ekleyin: bir yapay zekâ talimatı, bir program, bir web sayfası, bir metin ya da bir programdan gelen öneriler.

## 0.8.0'daki yenilikler

- **[Slack'te `@agent`](../guide/commands/agent.md)**: Claude Code arka planda çalışır ve yanıtını mesaj kutusuna geri koyar; siz okuyup gönderirsiniz. Diğer uygulamalarda, biten göreve tıklayınca onu istediğiniz yere dönersiniz ve yanıt imlecin yanında görünür.
- **[`@` işaretinden sonra Çince](../guide/features/typing-chinese.md)** her yerdeki gibi yazılır; ⏎ harfleri olduğu gibi ekler, böylece İngilizce bir sözcük dil değiştirmeden Çince cümleye girer. ⏎ ile eklediğiniz `xswl` gibi harfler hatırlanır.
- **Yanlışlıkla İngilizce olarak yazılan pinyin**: harfleri seçin, `@` yazın, ⏎ onları Çinceye çevirir; bu Mac'te ve yapay zekâ olmadan.
- Temizlemek için **[klavyeyi kilitleyin](../guide/features/clean-keyboard.md)** (menü çubuğu panelinden); açmak için ekrandaki kilidi 3 saniye basılı tutun.
- **[Ayarlar](../settings.md)** artık daha sade beş sayfa; küçük bir ⓘ, özelliğin ne işe yaradığını söyler.
- Komut paneli, menü çubuğu paneli ve ayarlar için **yeni bir görünüm** ve yumuşak bir ışık saçan imleç.

[Tüm değişiklikler](../../CHANGELOG.md)

## Kurulum

1. [İndirin](https://allinoneime.com/download), dosyayı açın ve **Install AllInOneIME** öğesine çift tıklayın. Apple çipli veya Intel bir Mac'te macOS 14 ya da sonrası gerekir.
2. Ardından AllInOneIME'yi giriş kaynaklarınıza bir kez ekleyin (System Settings → Keyboard → Text Input → Input Sources → Edit… → + → **English** → AllInOneIME) ve Ctrl+Space ile ona geçin. İlk açılışta ihtiyaç duyduğu Accessibility (Erişilebilirlik) iznini ister. Ekleme, ilk açılış, güncelleme, kaldırma ve kaynaktan derleme: [Kurulum ayrıntıları](../install.md).

## Yapay zekâyı ayarlama

AllInOneIME Cloud'a giriş yapın, günde 200 istek ücretsiz olsun. Ya da kendi yapay zekânızı kullanın: Claude, Gemini, OpenAI uyumlu hizmetler, Amazon Bedrock, bu Mac'teki Apple Intelligence veya Claude Code gibi zaten kullandığınız bir CLI. [Yapay zekâyı ayarlama](../ai-setup.md)

## Gizlilik

Yazma yereldir. Metin, siz bilerek gönderdiğinizde (bir komut üzerinde eylem tuşu) ya da açtığınız ve metin gönderdiğini söyleyen bir özellikle (otomatik tamamlama gibi) dışarı çıkar ve yalnızca bunun için adı belirtilen yapay zekâ sağlayıcısına veya hizmetine gider. Günlükler yazdıklarınızı kaydetmez. Otomatik tamamlama istisnadır: hangi yapay zekâyı seçerseniz seçin her zaman AllInOneIME Cloud kullanır ve varsayılan olarak kapalıdır. [Gizlilik](../privacy.md)

## Daha fazlası

- [Kullanım kılavuzu](https://allinoneime.com/guide/)
- [Hangi uygulamalarda çalışır](../app-support.md)
- [Ayrıntılı başvuru (İngilizce)](../README.md)
- [Sık sorulan sorular ve sorun giderme](https://github.com/MicroZ-LLC/AllInOneIME/wiki)
- AllInOneIME'nin nasıl derleneceği, test edileceği ve değiştirileceği: [Geliştirme ayrıntıları](../development.md) ve her değişikliğin uyduğu kurallar olan [AGENTS.md](../../AGENTS.md).

## Lisans

Copyright © 2026 MicroZ LLC. Kaynak kodu [Functional Source License 1.1](../../LICENSE) (FSL-1.1-ALv2) altında erişime açıktır: rakip bir ürün dışında her amaçla kullanın,
okuyun, değiştirin ve paylaşın. Her sürüm, yayımlanmasından iki yıl sonra Apache-2.0 olur.
0.6.1'e kadarki sürümler (0.6.1 dahil) GPL-3.0 altında yayımlandı ve o lisansla erişilebilir kalır.

Üçüncü taraf bileşenler (BSD-3-Clause altında librime ve eklentileri; GPL-3.0 altında Çince dil paketi, rime-ice'ın verileri ve Lua
betikleri, LGPL-3.0 altında Quick'in verileri, bunların hiçbiri uygulamanın içinde değil; LGPL-3.0 altında Zhuyin'in verileri rime-bopomofo, rime-terra-pinyin, rime-stroke ve rime-essay ile Wubi'ninki rime-wubi)
[THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md) dosyasında listelenir.
