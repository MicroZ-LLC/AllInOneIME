<div align="center">

[English](../../README.md) · [简体中文](../../README.zh-CN.md) · [繁體中文](README_zh-TW.md) · [日本語](README_ja.md) · [한국어](README_ko.md) · [Français](README_fr.md) · [Deutsch](README_de.md) · [Español](README_es.md) · [Português (Brasil)](README_pt-BR.md) · [Italiano](README_it.md) · [Русский](README_ru.md) · [Tiếng Việt](README_vi.md) · [ไทย](README_th.md) · [Bahasa Indonesia](README_id.md) · [हिन्दी](README_hi.md) · [العربية](README_ar.md) · **Türkçe**

*Bu, İngilizce README'nin bir çevirisidir; ikisi arasında fark olduğunda [İngilizce README](../../README.md) esas alınır.*

<br>

<img src="../../Resources/AppIcon.png" width="112" alt="AllInOneIME simgesi">

# AllInOneIME

## `@` yazın, ardından ne isterseniz.

**Herhangi bir uygulamada `@` ve elinizdekini yazın. Liste onunla ne yapılacağını önerir, en olası olan en üstte. ⏎, tamamdır.**

| Siz yazarsınız | ⏎ ne yapar |
|---|---|
| `@3*7+2` | **23** yazar |
| `@saf` | **Safari**'yi açar |
| `@call mom tomorrow 3pm` · `@明天下午3点开会` | bir **anımsatıcı** ekler |
| `@how do I undo a commit` | **yapay zekâya sorar**, yanıt hemen orada |
| `@` + herhangi bir cümle | onu **iyileştirir** ya da **çevirir** |

Öğrenecek komut yok, uygulama değiştirmek yok. Kendi yapay zekâ sağlayıcınız, kendi anahtarlarınız.

[![Sürüm](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#kurulum)
[![Apple tarafından onaylı](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#kurulum)
[![Apple silicon ve Intel](https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-universal-555)](#kurulum)
[![Lisans: FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](../../LICENSE)
[![İndirmeler](https://img.shields.io/github/downloads/MicroZ-LLC/AllInOneIME/total?color=22c55e)](https://github.com/MicroZ-LLC/AllInOneIME/releases)

**[İndir](https://allinoneime.com/download)** · **[Web sitesi](https://allinoneime.com)** · **[Belgeler](https://github.com/MicroZ-LLC/AllInOneIME/wiki)** · **[Uzantılar](../extensions.md)**

[Nasıl kullanılır](#nasıl-kullanılır) · [Komutlar](../commands.md#commands) · [Kendi komutlarınız](../own-commands.md#your-own-commands) · [Diller](../input.md#input-and-translation) · [Kurulum](#kurulum) · [Gizlilik](#gizlilik)

<br>

<img src="../demo.gif" width="820" alt="Animasyonlu demo: @3*7+2 yazınca liste önce 23'ü gösterir, ⏎ onu yazar; @saf, Open Safari'yi listeler; @call mom tomorrow 3pm bir anımsatıcı listeler; @how do I undo a commit, Ask AI'ı listeler">

</div>

> [!NOTE]
> 0.6.3'ten itibaren AllInOneIME bir Developer ID ile imzalanıyor ve Apple tarafından onaylanıyor (notarize): artık
> System Settings → Privacy & Security (Sistem Ayarları → Gizlilik ve Güvenlik) bölümünden izin vermeniz gerekmez. Daha
> eski bir sürümden güncelledikten sonra macOS, AllInOneIME'nin anahtar zincirine kaydettiği her anahtar için giriş
> parolanızı bir kez sorar: parolayı girin ve "Always Allow" (Her Zaman İzin Ver) düğmesine tıklayın. AllInOneIME'yi
> yalnızca [GitHub Releases](https://github.com/MicroZ-LLC/AllInOneIME/releases) veya [allinoneime.com](https://allinoneime.com) üzerinden indirin.

Her metin alanında yapay zekâ komutları sunan bir macOS giriş yöntemi. Cümleye `@` ile başlayın, bitince ⏎ tuşuna basın:
`@improve` yazdığınızı birkaç sürüm hâlinde cilalar, `@translate` seçtiğiniz dillere çevirir,
`@question` bir soru sorar, `@agent` işi bir kodlama aracısına (Claude Code, Gemini CLI, Kiro CLI …) devreder, `@open` ise dosya ve uygulamaları bulur ya da bir web
adresini açar. Öğrenecek başka bir şey yok: sihirli tuşu yazın (varsayılan olarak `@`, satır başında; ya da komutları her yerde açmak için ⌥␣ gibi bir tuş birleşimi ayarlayın) ve ne istiyorsanız onu (`@saf`, `@3*7+2`, `@明天下午3点开会`, bir cümle),
liste de onunla ne yapılabileceğini söyler, en olası olan en üstte ([Tek bir @](../commands.md#one--say-what-you-want-new)). `@` olmadan tuşlarınız her zamanki gibi uygulamaya gider. Ayrıca Çince
(pinyin, Rime ve rime-ice üzerine kurulu), Fransızca, Korece (Hangul) ve Hintçe (Latin harflerinden Devanagari) yazar ve
kendi betiklerinizi komut olarak çalıştırır.

![@improve ve özensiz bir cümle, ardından ⏎: cilalanmış sürümler ve yeniden yazımlar](../en/improve.png)

Daha fazla ayrıntı için her özelliğin [docs/](../) altında bir sayfası vardır ([Özellikler](#özellikler) altındaki tablo bunlara bağlantı verir);
[Hangi uygulamalarda çalışır](../app-support.md) sayfası da her birinin nerede çalıştığını söyler. Ayrıca
[Wiki](https://github.com/MicroZ-LLC/AllInOneIME/wiki)'ye bakın. [Weijian Zhang](https://weijianz.com) tarafından MicroZ LLC'de geliştirildi.

## Kurulum

Çalıştırmak için macOS 14 veya üstü gerekir. Yükleyici evrenseldir: Apple silicon ve Intel işlemcili Mac'lerde çalışır.
Şimdiye kadar yalnızca Apple silicon üzerinde macOS 27'de test edildi (Intel derlemesi yalnızca Rosetta altında kendi öz testiyle).

1. `AllInOneIME-<version>.dmg` dosyasını [Releases](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest) sayfasından veya [allinoneime.com](https://allinoneime.com/download) adresinden (başka hiçbir yerden değil) indirip açın.
2. İçindeki "Install AllInOneIME" öğesine çift tıklayın ve Install'a tıklayın. Giriş yöntemi `~/Library/Input Methods` içine,
   "AllInOneIME Settings" ise `~/Applications` içine gider. Yalnızca bu kullanıcı için; yönetici parolası gerekmez.
3. Yükleyici bir Developer ID ile imzalanmış ve Apple tarafından onaylanmıştır, bu yüzden macOS ilk seferde yalnızca internetten
   indirilmiş bir uygulamayı açmak isteyip istemediğinizi sorar: Open'a (Aç) tıklayın. (0.6.3'ten önceki sürümler onaylanmamıştı: her birine
   System Settings → Privacy & Security → Open Anyway (Yine de Aç) bölümünden bir kez izin vermek gerekiyordu.)

Ardından AllInOneIME'yi giriş kaynaklarınıza bir kez ekleyin (System Settings → Keyboard → Text Input → Input Sources → Edit… → + → **English** → AllInOneIME) ve Ctrl+Space ile ona geçin. İlk açılışta ihtiyaç duyduğu Accessibility (Erişilebilirlik) iznini ister. Ekleme, ilk açılış, güncelleme, kaldırma ve kaynaktan derleme: [Kurulum ayrıntıları](../install.md).

## Nasıl kullanılır

`@` olmadan araya girmez: İngilizcede harfler doğrudan yazılır ve ⏎ Return'dür. Otomatik tamamlama gibi, metin gönderdiğini söyleyen bir özelliği açmadığınız sürece yazdıklarınız bu Mac'te kalır.
Yeni bir kurulum İngilizce yazar; Çince, Fransızca, Korece veya Hintçe de yazmak için dili ayarlardan ekleyin (bkz. [Giriş ve çeviri](../input.md#input-and-translation)).

Yazmakta olduğunuz şey (pinyin, `@improve …` gibi bir komut, bir not), her uygulamada yalnızca aday kutusunun üst satırında, kendi imleciyle görünür: siz seçene, ekleyene ya da çalıştırana kadar metin alanında hiçbir şey görünmez. Yazarken aynı uygulamada yapılan bir tıklama (uygulamanın neresinde olursa olsun, aynı alanda bile) ya da pencereyi veya sekmeyi kapatmak, henüz seçilmemiş pinyini atar; yani ondan geriye hiçbir şey kalmaz. Alan odağı başka bir şekilde kaybettiğinde (başka bir uygulamada bir tıklama, bir bildirim veya iletişim kutusu odağı alır, ⌘Tab, sayfa odağı taşır) panel gizlenir ve yazmakta olduğunuz şey o alan için saklanır (pinyin, `@` listesinin metni, henüz çalıştırmadığınız bir komut): alana döndüğünüzde olduğu gibi oradadır ve yazmaya devam edersiniz; onun yerine başka bir alana yazarsanız atılır. Yalnızca yazıldığı alanda geri gelir; giriş yöntemi bu alanı macOS Accessibility ile belirler: belirleyemediğinde (AllInOneIME'ye Accessibility izni verilmemişse ya da sayfa alanlarını birbirinden ayırt etmiyorsa) başka bir alanda göstermek yerine atılır. Alanlarını hiç bildirmeyen WeChat istisnadır: Accessibility izni verildiğinde taslak sohbet kutusuna geri gelir. Alanlarını macOS'un ancak bir yardımcı uygulama sorduğunda öğrendiği Electron uygulamalarında (Obsidian, Slack) giriş yöntemi onları sorar (Accessibility izniyle, uygulama çalışırken bir kez) ve bildirilen alana göre davranır; uygulama yine hiçbirini bildirmiyorsa, ayrıldığınızda ve döndüğünüzde, taslak WeChat'teki gibi geri gelir. Parola alanında asla geri gelmez; başka bir giriş kaynağına geçtiğinizde, ekran kilitlendiğinde veya Mac uyuduğunda ve on dakika sonra atılır.

Tüm tuşlar, bir tabloda: [Tuşlar](../commands.md#keys).

## Özellikler

### 0.8.0'daki yenilikler

- **[Slack'te `@agent`](../guide/commands/agent.md)**: Claude Code arka planda çalışır ve yanıtını mesaj kutusuna geri koyar; siz okuyup gönderirsiniz. Diğer uygulamalarda, biten göreve tıklayınca onu istediğiniz yere dönersiniz ve yanıt imlecin yanında görünür.
- **[Sihirli tuştan sonra Çince](../guide/features/typing-chinese.md)** her yerdeki gibi yazılır; ⏎ harfleri olduğu gibi ekler, böylece İngilizce bir sözcük dil değiştirmeden Çince cümleye girer. ⏎ ile eklediğiniz `xswl` gibi harfler hatırlanır.
- **Yanlışlıkla İngilizce olarak yazılan pinyin**: harfleri seçin, sihirli tuşa basın, ⏎ onları Çinceye çevirir; bu Mac'te ve yapay zekâ olmadan.
- Temizlemek için **[klavyeyi kilitleyin](../guide/features/clean-keyboard.md)** (menü çubuğu panelinden); açmak için ekrandaki kilidi 3 saniye basılı tutun.
- **[Ayarlar](../settings.md)** artık daha sade beş sayfa; küçük bir ⓘ, özelliğin ne işe yaradığını söyler.
- Komut paneli, menü çubuğu paneli ve ayarlar için **yeni bir görünüm** ve yumuşak bir ışık saçan imleç.

| Özellik | Ne yapar |
|---|---|
| [Tek bir @](../commands.md#one--say-what-you-want-new) | Sihirli tuşu ve herhangi bir şeyi yazın; liste ⏎ tuşunun onunla ne yapacağını söyler, en olası olan en üstte. |
| [Komutlar](../commands.md#commands) | `@improve`, `@translate`, `@question`, `@open` ve `@agent` gibi yerleşik komutlar ve tuşlar. |
| [Seçili metin üzerinde](../commands.md#on-the-selected-text-new) | Komut, herhangi bir uygulamada seçili metin üzerinde çalışır ve sonuç onun yerini alır. |
| [Yapay zekâ komutları](../commands.md#ai-commands-new) | Bir ad ve bir istem, hazır ya da sizin, devam ettirebileceğiniz tek bir sohbette çalışır. |
| [Notlar ve anımsatıcılar](../commands.md#notes-and-reminders) | Herhangi bir metin alanından `@note` not kaydeder, `@reminder` anımsatıcı ekler. |
| [Eylem tuşu](../commands.md#action-key) | Komutu çalıştıran tuş: varsayılan olarak ⏎, ya da Tap ⌥, ⌥Space, Space veya kaydettiğiniz bir tuş. |
| [Sonuçları yazarak ekleme](../commands.md#typing-results-out) | Komutun sonucu uygulamaya bir kerede değil, karakter karakter yazılır. |
| [@reply](../reply.md) | Yanıtladığınız mesaja gönderebileceğiniz üç yanıt. |
| [@question](../question.md) | Bir soru sorun, yanıtı panelde alın; sohbet olarak sürdürün. |
| [Son sorular](../question.md#recent-questions-new) | Son 5 sorunuz ve yanıtları, internete gitmeden yeniden gösterilir. |
| <a id="suggestions-from-a-program-of-your-own-new"></a>[Kendi komutlarınız](../own-commands.md) | Settings'te komut ekleyin: bir yapay zekâ talimatı, bir program, bir web sayfası, bir metin ya da bir programdan gelen öneriler. |
| [Parçacıklar](../own-commands.md#snippets-text-you-insert-often-new) | İmza veya toplantı bağlantısı gibi sık eklediğiniz metin, adıyla. |
| [Betik uzantıları ve eklentiler](../own-commands.md#script-extensions) | Her dildeki betikler (Raycast Script Commands da) ve hazır eklentiler komut olarak çalışır. |
| [Giriş ve çeviri](../input.md) | İngilizce, Çince, Fransızca, Korece ve Hintçe yazın ve `@translate`'in neye çevireceğini seçin. |
| [Yazarken çeviri](../input.md#translate-as-you-type) | Shift'i 1 saniye basılı tutun; yazdığınız siz yazarken çevrilir (bir prototip). |
| [Otomatik tamamlama](../input.md#autocomplete-beta-new) | Cümlenin geri kalanı imleçten sonra gri görünür ve Tab onu ekler (beta). |
| [Öneriler ve Code](../input.md#suggestions-and-code-new) | Siz yazarken eklentilerden ve kod yazdığınız dilden satırlar. |
| [Pano geçmişi](../input.md#clipboard-history-new) | ⌃V son kopyaladığınız metin ve görselleri gösterir ve seçtiğinizi ekler. |
| [Ayarlar](../settings.md) | Beş sayfa, neyi değiştireceğinizi yazacağınız bir alan ve yapılandırma dosyası. |
| [Uygulamaya özel ayarlar](../settings.md#per-app-settings-new) | Bir uygulamada yapay zekâ olmasın ve oradaki bir öneri satırı ne eklesin. |
| [iCloud ile eşitleme](../settings.md#sync-through-icloud-new) | Ayarlarınız, jargon listeniz, komutlarınız ve öğrenilen sözcükler tüm Mac'lerinizde aynı. |
| [Bu haftanın istatistikleri](../settings.md#this-weeks-stats-new) | Bu hafta AllInOneIME'yi ne kadar kullandığınız ve paylaşabileceğiniz bir görseli. |
| [Menü çubuğu paneli](../settings.md#menu-bar-panel) | Menü çubuğu simgesinin altında anımsatıcılar, notlar, hafta ve arka plan görevleriniz. |
| [Klavye kilidi](../guide/features/clean-keyboard.md) | Klavyeyi temizlerken hiçbir tuş çalışmaz; kilidi açmak için ekrandaki kilidi 3 saniye basılı tutun. |

### Çince yazma: Zhuyin, Wubi 86 ve Quick

Pinyin ve Shuangpin, diğer dillerle birlikte [Giriş ve çeviri](../input.md) sayfasındadır. Çince yazmanın üç yolu daha:

- **Zhuyin** (Çince girişle, yeni): Chinese typing → Zhuyin (注音), macOS'un kendi Zhuyin'inin kullandığı Standard (Daqian) düzeninde Bopomofo yazar: 1 ㄅ, q ㄆ, a ㄇ, z ㄈ, 2 ㄉ…, Space birinci ton, 6 ˊ, 3 ˇ, 4 ˋ, 7 ˙ (su3cl3 → 你好). Ayarlar araması onu zhuyin, bopomofo, 注音 veya 大千 olarak bulur. Bu, Rime'ın kendi Zhuyin'idir: rime-terra-pinyin sözlüğü üzerinde rime-bopomofo'nun `bopomofo` şeması (gereken rime-stroke ve rime-essay verileriyle birlikte, hepsi LGPL-3.0); uygulama bunu içinde taşır: Çince paketin ötesinde indirilecek bir şey yoktur ve onu ilk seçtiğinizde sözlükleri birkaç saniyede derlenir. Bir hece oluşturulurken rakamlar ve , . / ; - onun tuşlarıdır, seçim tuşu değil: ↑↓ (yatay sırada ← →; bunlar pinyindeki gibi önce Bopomofo'daki imleci hareket ettirir: bkz. Candidate layout) adaylar arasında gezinir, tondan sonra Space veya ⇧1–⇧0 bir aday seçer (rime-bopomofo'da olduğu gibi tonun hemen ardından yazılan bir rakam da) ve ⏎ oluşturulanı ekler. Aday kutusunun üst satırı Bopomofo'yu gösterir (ㄋㄧˇ ㄏㄠˇ). Ayarladığınız Characters'ı yazar: hiç Characters seçmeden Zhuyin'i seçerseniz Traditional (Taiwan) olarak ayarlanır (Tayvan biçimleri: 為, 裡) ve bunu değiştirebilirsiniz (Basitleştirilmiş de dönüştürülür). Kaldırılan adaylar pinyindeki gibi çalışır; Zhuyin'in öğrendiği sözcükler kendine aittir (tam pinyininkiler değil). Zhuyin'de bulunmayanlar: bulanık pinyin, kişisel sözlükler (pinyin sözcük dağarcıkları) ve adaylar arasında İngilizce sözcükler (Latin harfleri Zhuyin tuşlarıdır). Shift'e bir kez basmak oluşturulanı dönüştürülmüş olarak ekler (macOS'un kendi Zhuyin'i gibi su3cl3 değil, 你好) ve İngilizce moduna geçer; bu mod eskisi gibi İngilizce yazar. Yapay zekâ komutları, `@question`, pano geçmişi, otomatik tamamlama ve Translate as You Type pinyindeki gibi çalışır; yapay zekâ sonuçlarından sonraki bir devam metni (`@question`'ın sonraki sorusu, bir iyileştirme) heceyi başlatan herhangi bir tuşla başlar, rakamlar ve işaretler de buna dahildir (1 ㄅ, - ㄦ), 3, 4, 6 ve 7 ise yine seçim yapar. Sihirli tuştan sonra Zhuyin'i, orada pinyin yazıldığı gibi yazarsınız: tuşlar siz yazarken komut ve uygulama adlarıyla eşleştirilir ve komutlarla birlikte gelen aday satırı Zhuyin'indir (heceyi başlatan bir tuş, - ㄦ de, metni sihirli tuşun hemen ardından başlatır). Kendine ait bir yama alır (`bopomofo.custom.yaml`: karakterler, kaldırılan adaylar ve Shift; rime-ice'ın özel ifadeleri olmadan) ve şema listesi onu adıyla anar; ikisi de kendi dosyanızın üzerine yazılmaz (kendi `default.custom.yaml` dosyanız varsa `- schema: bopomofo` satırını `schema_list`'ine kendiniz ekleyin).
- **Wubi 86** (Çince girişle, yeni): Chinese typing → Wubi 86 (五笔 86), Çinceyi karakterlerin biçimlerine göre yazar, karakter başına en fazla dört harf: g 一, gggg 王, trnt 我, wqvb 你好. Ayarlar araması onu wubi, 五笔 veya 86 olarak bulur. Bu, Rime'ın kendi Wubi'sidir: rime-wubi'nin `wubi86` şeması ve sözlüğü (LGPL-3.0); uygulama bunu içinde taşır: Çince paketin ötesinde indirilecek bir şey yoktur ve onu ilk seçtiğinizde sözlüğü birkaç saniyede derlenir. Tuşları pinyindeki gibi harflerdir ve adayları her yöntemdeki gibi panelde durur: ilk satır seçilidir, ↑↓ gezinir (yatay sırada ← → önce koddaki imleci harf harf, sonra vurguyu hareket ettirir, pinyindeki gibi: bkz. Candidate layout; ⌘← ⌘→ kodun başına ve sonuna gider ve kod satırına tıklamak imleci oraya koyar), Space veya bir rakam adayı ekler (imleç geri alınmışsa, imleçten önceki harflerin adayı eklenir, gerisi yazılı kalır), Esc yazılanı atar. Tek aday kalan bir kod da sizi bekler: diğer yöntemlerdeki gibi dört harflik kodda hiçbir şey kendiliğinden girmez. `z` ve ardından pinyin, karakterleri tam pinyinin sözlüğünde arar; her birinin yanında Wubi kodu görünür. Noktalama pinyinindir (koddan sonra `;` de). Ayarladığınız Characters'ı yazar (Geleneksel olanlar, Tayvan veya Hong Kong tırnak işaretleriyle dönüştürülür); kaldırılan adaylar pinyindeki gibi çalışır ve Wubi'nin öğrendiği sözcükler kendine aittir (tam pinyininkiler değil). Wubi'de bulunmayanlar: bulanık pinyin, kişisel sözlükler (pinyin sözcük dağarcıkları), biçim kodları (gizli) ve adaylar arasında İngilizce sözcükler (harfler Wubi kodlarıdır). Shift'e bir kez basmak oluşturulanı Zhuyin'deki gibi dönüştürülmüş olarak ekler (gggg değil, 王) ve İngilizce moduna geçer. Yapay zekâ komutları, `@question`, pano geçmişi, otomatik tamamlama ve Translate as You Type pinyindeki gibi çalışır; sihirli tuştan sonra harfler siz yazarken komut ve uygulama adlarıyla eşleştirilir ve komutların altındaki aday satırı Wubi'ninkidir. Kendine ait bir yama alır (`wubi86.custom.yaml`: karakterler, kaldırılan adaylar ve Shift, ayrıca rime-wubi şemasının başka depolardan aldığı dosyaların yerine rime-ice'ın noktalaması ve sözlüğü) ve şema listesi onu adıyla anar; ikisi de kendi dosyanızın üzerine yazılmaz (kendi `default.custom.yaml` dosyanız varsa `- schema: wubi86` satırını `schema_list`'ine kendiniz ekleyin).
- **Quick (Sucheng)** (Çince girişle, yeni): Chinese typing → Quick (速成, Simplified Cangjie veya 簡易 de denir) her karakteri Cangjie kodunun ilk ve son harfleriyle yazar, karakter başına bir veya iki harf: a 日, ab 明, of 你, hi 的 (我 ikinci), x 的, z 我; ofhi, 你的 ifadesini yazar. Ayarlar araması onu quick, simplified cangjie, cangjie, sucheng, jianyi, 速成, 簡易, 簡易倉頡 veya 簡化倉頡 olarak bulur. Bu, Rime'ın kendi Quick'idir: rime-quick'in `quick5` şeması ve sözlüğü ile bunların üretildiği rime-cangjie Cangjie tablosu (projelerinin lisans dosyalarına göre LGPL-3.0); bunlar uygulamayla değil, Çince dil paketiyle gelir (1.1.0 veya sonraki sürümü), çünkü Cangjie tablosunun kendi başlığında hâlâ GPL yazar: Çince paketin ötesinde indirilecek bir şey yoktur ve onu ilk seçtiğinizde sözlüğü birkaç saniyede derlenir. Daha eski bir paketle, Settings → Typing Çince dil paketinin güncellenmesi gerektiğini Download ile birlikte söyler ve güncellenene kadar pinyin eskisi gibi yazar. Wubi 86 gibi çalışır: tuşları harflerdir ve adayları her yöntemdeki gibi panelde durur: ilk satır seçilidir, ↑↓ gezinir (yatay sırada ← → önce koddaki imleci harf harf, sonra vurguyu hareket ettirir; ⌘← ⌘→ kodun başına ve sonuna gider ve kod satırına tıklamak imleci oraya koyar), Space veya bir rakam adayı ekler, Esc yazılanı atar ve tek aday kalan bir kod sizi bekler. Aday kutusunun üst satırı Cangjie radikallerini değil, yazdığınız harfleri (`of hi`) gösterir. `` ` `` ve ardından pinyin, karakterleri tam pinyinin sözlüğünde arar. `'` bir kodu bitirir; noktalama pinyinindir (koddan sonra `;` de). Sözlüğü Geleneksel karakterlerle yazılıdır: hiç Characters seçmeden Quick'i seçerseniz Traditional (Hong Kong) olarak ayarlanır ve bunu değiştirebilirsiniz (Tayvan biçimi ya da Basitleştirilmiş: dönüştürülür). Kaldırılan adaylar pinyindeki gibi çalışır ve Quick'in öğrendiği sözcükler kendine aittir (tam pinyininkiler değil). Quick'te bulunmayanlar: bulanık pinyin, kişisel sözlükler (pinyin sözcük dağarcıkları), biçim kodları (gizli) ve adaylar arasında İngilizce sözcükler (harfler Quick kodlarıdır). Shift'e bir kez basmak oluşturulanı dönüştürülmüş olarak ekler (of değil, 你) ve İngilizce moduna geçer. Yapay zekâ komutları, `@question`, pano geçmişi, otomatik tamamlama ve Translate as You Type pinyindeki gibi çalışır. Kendine ait bir yama alır (`quick5.custom.yaml`: karakterler, kaldırılan adaylar ve Shift, satırındaki harfler ve arama için, rime-quick şemasının başka bir depodan aldığının yerine rime-ice'ın sözlüğü) ve şema listesi onu adıyla anar; ikisi de kendi dosyanızın üzerine yazılmaz (kendi `default.custom.yaml` dosyanız varsa `- schema: quick5` satırını `schema_list`'ine kendiniz ekleyin).

| Anahtar | Ne yapar | Varsayılan |
|---|---|---|
| `pinyinScheme` | Pinyinin nasıl yazıldığı: tam pinyin için yok veya `"full"`, ya da bir Shuangpin şeması (rime-ice'ın şeması): `"double_pinyin_flypy"` (Xiaohe), `"double_pinyin"` (Ziranma), `"double_pinyin_mspy"` (Microsoft), `"double_pinyin_sogou"` (Sogou), `"double_pinyin_abc"` (Zhineng ABC), `"double_pinyin_jiajia"` (Pinyin Jiajia) veya `"double_pinyin_ziguang"` (Ziguang); ya da Zhuyin için `"bopomofo"` (rime-bopomofo'nun şeması), Wubi 86 için `"wubi86"` (rime-wubi'ninki), Quick için `"quick5"` (rime-quick'inki) | yok (tam pinyin) |

## Hangi uygulamalarda çalışır

AllInOneIME bir giriş yöntemidir, bu yüzden macOS'un yazmanıza izin verdiği her yerde yazar: Mac uygulamaları, her tarayıcıdaki web sayfaları, sohbet uygulamaları, terminaller ve kod düzenleyiciler. Tuşları ve panelleri her uygulamada aynı şekilde çalışır. Uygulamalar, giriş yönteminin onlardan okuyabildiği şeylerde (seçili metin veya öndeki pencere gibi) farklılık gösterir. Parola alanlarında macOS kendi klavyesine geçer. Uygulama uygulama liste: [Hangi uygulamalarda çalışır](../app-support.md).

## Yapay zekâyı ayarlama

Yeni bir kurulum AllInOneIME Cloud ile başlar: oturum açın, günde 200 ücretsiz istek hakkınız olur. Kendi sağlayıcınızı (Amazon Bedrock, Claude API, Gemini veya OpenAI uyumlu bir hizmet) ya da bu Mac'teki Apple Intelligence'ı da kullanabilirsiniz; `@question`'ı ise zaten kullandığınız bir CLI (Claude Code, Codex, Antigravity veya Kiro CLI) yanıtlayabilir. Otomatik tamamlama istisnadır: hangi yapay zekâyı seçerseniz seçin her zaman AllInOneIME Cloud kullanır ve varsayılan olarak kapalıdır. İstek gönderilmeden önce e-posta adresleri ve API anahtarları gibi hassas bilgiler gizlenebilir. Her birinin nasıl ayarlanacağı: [Yapay zekâyı ayarlama](../ai-setup.md).

### Kendi oturumunda @question (yeni)

Settings → AI, tek yapay zekâyı seçtiğiniz yerdir (geçerli olan, Change ▾ bulunan bir satırda görünür; Change ▾ her yapay zekâyı bağlanma biçimine göre bir kart olarak gösterir; bir tıklama seçer): "With your subscription" altında Claude Code, Codex, Antigravity (Google Antigravity'nin CLI'si, `agy`) veya Kiro CLI seçilirse (yapılandırmada `questionBackend`), `@question`'ı giriş yönteminin o CLI üzerindeki kendi oturumu yanıtlar. (Gemini CLI artık bunlardan biri değil: kişisel Google hesaplarına hizmet vermeyi bıraktı, Google bunları Antigravity'ye taşıdı; onu seçmiş bir yapılandırma, `agy` yüklüyse Antigravity'de, değilse sağlayıcısındadır. `@agent` hâlâ Gemini CLI'ye devreder.) Oturum, giriş yönteminin tüm metin alanları için tuttuğu, uzun süre çalışan tek bir Claude Code (`claude -p`, stream JSON), Codex (`codex app-server`), Antigravity (`agy acp --agent allinoneime`) veya Kiro CLI (`kiro-cli acp`) işlemidir; kendi klasöründe (`~/Library/Application Support/AllInOneIME/claude-session`, `codex-session`, `antigravity-session` veya `kiro-session`, kendi talimatlarıyla: CLAUDE.md, AGENTS.md, bir Antigravity aracısı veya Kiro steering), o CLI'nin kendi hesabıyla oturum açmış olarak çalışır: bir Claude, ChatGPT, Google veya Kiro aboneliği, şirket oturumu ya da Amazon Bedrock üzerinde Claude Code (`~/.claude/settings.json` içindeki sağlayıcı ayarları kullanılır), giriş kabuğunuzun PATH'i ve CLI'nin orada okuduğu değişkenlerle (`CLAUDE_CONFIG_DIR`, `CODEX_HOME`, `GEMINI_API_KEY`, `GOOGLE_CLOUD_PROJECT` …). API anahtarı yok. Antigravity'nin oturumu hızlı modelini kullanır (Gemini 3.8 Flash, düşük düşünme: ilk sözcükler varsayılanıyla 5–8 saniyeye karşılık yaklaşık 2 saniyede). Paneldeki her `@question` sohbeti, oturumda yeni bir sohbettir (yeni bir Claude Code oturum kimliği, yeni bir Codex iş parçacığı veya ACP oturumu) ve devam soruları aynı sohbette sürer: aracı, sohbetin önceki turlarını hatırlar, önceki sohbetleri hatırlamaz ve bir soru asla kendinden önceki her sohbeti taşımaz. Hangi CLI olursa olsun, oturum web'i okuyabilir (arama yapar ve CLI'de bunun için bir araç varsa sayfa açar), bunun ötesinde yalnızca işaretlediğiniz MCP sunucularının okumaya sunduklarını okuyabilir: bu Mac'teki dosyaları okuyamaz, listeleyemez veya değiştiremez, komut çalıştıramaz, CLI'nin uzantılarını, eklentilerini veya uygulamalarını kullanamaz, başka aracılar başlatamaz ve sizden hiçbir şey istemez; MCP sunucuları yalnızca yapay zekânın Model and Connection sayfasındaki **MCP Servers** bölümünde işaretlediklerinizdir (Claude Code, Codex, Kiro CLI): Settings, o CLI'nin kendi yapılandırmasındaki sunucuları listeler (Claude Code'un `.claude.json`'ı, Codex'in `config.toml`'u, Kiro'nun `~/.kiro/settings/mcp.json`'ı; yalnızca okunur), başlangıçta hiçbiri işaretli değildir ve işaretlenen bir sunucu oturuma yalnızca **salt okunur** araçlarını verir (`readOnlyHint` değeri true olan araç; bir şey gönderen, yazan ya da değiştiren veya bunu belirtmeyen bir araç asla verilmez); bunlar siz işaretlerken ve sayfa her gösterildiğinde listelenir, yapılandırmada `sessionMCP` olarak kaydedilir (bu Mac'e aittir, asla eşitlenmez; salt okunur araçlar son listelendiği gibidir, böylece araçları değişen bir sunucu sayfa gösterildiğinde yeniden listelenir); yalnızca işaretli sunucular başlar, CLI'nin kendi araçlarından da yalnızca web araçları açıktır (Claude Code: `--tools WebSearch,WebFetch`; Codex: komutlar ve dosyalar için ortam yok, `CODEX_EXEC_SERVER_URL=none`, MCP sunucuları, uygulamaları ve aracıları kapalı; Antigravity: yalnızca web araması (`search_web`) olan ve MCP sunucusu bulunmayan bir aracı ve `antigravity-session/.agents` içinde diğer her aracı çalışmadan önce reddeden bir kanca; istediği her izin reddedilir; Antigravity'nin sayfa açan bir aracı yoktur, bu yüzden yalnızca arama yapar; Kiro CLI: yalnızca `web_search` ve `web_fetch` olan bir aracı). İçinde sizin yazmadığınız metin bulunan bir soru (seçili metin, ekran görüntüsünün metni, bir sayfa veya başka bir komutun çıktısı), sohbeti bir yere gönderme talimatları taşıyabilir: o sohbette oturum yalnızca sizin kendiniz yazdığınız adresleri getirebilir (soruda ve devam sorularında) ve hiçbiri yazılmamışsa web araçları kapalıdır. Yapıştırdığınız veya sesle yazdırdığınız metin üzerindeki bir yapay zekâ komutunun sohbeti de böyledir; o metindeki hiçbir adres yazılmış sayılmaz; içine yapıştırdığınız veya sesle yazdırdığınız bir sorudaki ya da yapıştırdığınız bir devam metnindeki adres de sayılmaz. Claude Code bu adreslerin sitelerinde tutulur (`WebFetch(domain:…)`, arama yok); Codex, Antigravity ve Kiro CLI adreslerle sınırlanamadığı için o zaman web araçları yoktur (Codex `web_search="disabled"`, Antigravity ve Kiro CLI araçsız bir aracı); işlem bunlarla yeniden başlar. Terminal'de sürdürüldüğünde (⌘⏎) artık bu oturum değil, sizin ayarladığınız CLI'dir: o sohbet üzerinde normal bir etkileşimli oturum, kendi kurallarınızla (CLAUDE.md, AGENTS.md, GEMINI.md veya Kiro steering'iniz; Antigravity'nin kancası orada bir şey söylemez), ayarlarınız ve izin istemlerinizle, izin verdiğiniz tüm araçlarla ve MCP sunucularınız, uzantılarınız ve eklentilerinizle: sohbetin ondan ne isteyeceği, sizin herhangi bir oturumunuzdaki gibi CLI'ye ve size kalır (içinde sizin yazmadığınız metin olan sohbet için de). Yalnızca şimdi sorulan soru gönderilir; değerler sağlayıcıdaki gibi gizlenir (bkz. Gizlilik) ve AllInOneIME hakkındaki bir soruda kullanıcı kılavuzundan alıntılar eklenir. Oturum, bir `@question` sorulmak üzereyken başlar (`@question` yazıldığında veya seçildiğinde, ya da @ listesinin Ask AI satırı vurgulandığında; yalnızca sihirli tuşla değil, yapay zekâsız bir uygulamada veya güvenli giriş sırasında da değil) ve o sırada yeni bir sohbet hazırlanır (Codex ve ACP aracıları bunu ellerindeki işlemde açar; Claude Code'un işlemi yeni bir oturum kimliğiyle yeniden başlar), böylece yanıt beklemez; 15 dakika boşta kalınca sona erer ve bundan sonraki bir devam sorusu sohbetini sürdürür. Her yapay zekâda olduğu gibi bir sohbetin tur sınırı yoktur ve ⌘⏎ önce aynı sohbeti Terminal'de sürdürmeyi önerir (`claude --resume`, `codex resume`, `agy --conversation`, `kiro-cli chat --resume-id`; başlıktaki "↗ Continue in Claude" öğesine bir tıklama bunu hemen yapar); seçimin altındaki Start Over yeni bir sohbet başlatır. Bir sohbette asla iki işlem olmaz: ⌘⏎ önce oturumun kendi işlemini sonlandırır ve onu bekler (yarım saniye içinde bitmezse öldürülür), Terminal'deki CLI çalıştığı sürece sohbetin kilidini tutar (`<session folder>/locks/<id>.lock` üzerinde `lockf`, bizimkinin bırakılmasını bekler) ve sohbet o andan itibaren Terminal'indir: sonraki `@question` (bu arada yazılan bir @ de) burada yeni bir sohbete girer, devredilene asla girmez. AllInOneIME'den çıkmak veya güncellemek her oturumun işlemini sonlandırır ve yeniden başlatmadan sonra önceki hiçbir sohbet sürdürülmez. Her CLI'nin yüklü ve oturum açmış olup olmadığına Settings → AI bakar (`claude auth status`, Codex'in hesabı, Antigravity'nin anahtar zincirindeki veya ayarlarındaki oturumu onu başlatmadan, `kiro-cli whoami`): kullanımda olana sayfa gösterildiğinde, diğerlerine yalnızca siz seçim yaparken (Change ▾ sonrasında) ve orada bir CLI seçtiğinizde. Bulduğu sonuç geçerli kalır: oturum açık olması AllInOneIME kapanana kadar, başka her şey bir dakika; bu yüzden sayfayı yeniden göstermek o süre dolmadan hiçbir CLI çalıştırmaz; açılışta veya bir soru için asla. Seçili olan, soru geldikçe denenir; önce oturumsuzken sonradan oturum açmış bulunanın oturum işlemi sonraki soruyla yeniden başlar. Bir CLI'nin yanıt vermesi bir saniye veya daha uzun sürer, bu yüzden hızlı olması gerekenler (yeniden yazma, çeviri, yanıtlar) daha önce kurduğunuz sağlayıcıya (eklenen bir anahtar, bir AWS profili, oturum açılmış AllInOneIME Cloud), yoksa bu Mac'te varsa Apple Intelligence'a gider; ikisi de yoksa yeniden yazma ve çeviri de daha yavaş şekilde oturuma gider; her istek, web aracı olmayan kendi sohbetinde (yanıtlanmakta olan bir sorunun arkasında ne kadar beklerse beklesin, asla bir `@question` sohbetinde değil). Otomatik tamamlama bu seçime bağlı değildir: hangi yapay zekâ seçilirse seçilsin her zaman AllInOneIME Cloud kullanır ve orada oturum açmayı gerektirir; oturum açılmamışsa kapalıdır ve yerine hiçbir şey geçmez. Settings hangisinin kullanıldığını seçilen CLI'nin altında söyler, AI başlığının sağındaki satır da `@question`'ın CLI'yi kullandığını söyler. Oturum yanıt veremediğinde (yüklü değil, oturum kapalı, başlayamıyor, web ile sınırlanamıyor, kullanım sınırı, süresi dolmuş AWS oturumu, 30 saniye içinde hiçbir şey yok, 30 saniye sonra hâlâ önceki bir soruyu yanıtlıyor ya da CLI yanıtlamadan önce sohbeti sıkıştırıyor: Claude Code'un `compact_boundary` veya compacting durumu, Codex'in bağlam sıkıştırması; beklenmez) hızlı yedek hemen yanıtlar ve panel nedenini söyler (yedek yoksa soru, nedenini söyleyerek başarısız olur); Settings → AI başlayamayan bir CLI'yi, yeniden bakılana kadar öyle gösterir. Panelin başlığı kimin yanıtladığını söyler: CLI (Claude, Codex, Antigravity, Kiro) ya da model; alt bilgisi, CLI'nin sohbeti bu yanıtla yeniyse (ilk soru ya da yeniden başlatmadan sonra sürdüremediği bir sohbet; bu yüzden önceki turlar onda yoktur) "new conversation" der ve CLI bildirdiğinde turda kullanılan belirteçleri gösterir (`12k tokens`). 3 dakika boyunca hiçbir şey söylemeyen ya da Esc'den sonra 5 saniye içinde durmayan bir yanıt, oturumun işlemini sonlandırır; sonraki soru onu yeniden başlatır. Önceden kalma bir yapılandırma (`questionBackend` yok) sağlayıcısında kalır.

Oturumu kendiniz açıp geçmişini okumak için Terminal'de (aracı başına bir satır):

- Claude Code: `cd ~/Library/Application\ Support/AllInOneIME/claude-session && claude --resume AllInOneIME` (her
  sohbetin adı AllInOneIME'dir; Claude Code bir adı yalnızca oturumun kendi klasöründe bulur ve birden fazlasında
  bu ad varsa hepsini listeler).
- Codex: `codex resume AllInOneIME` (her sohbetin iş parçacığı AllInOneIME adını taşır); `codex-session` içinde
  `codex resume` de onları listeler.
- Antigravity: `cd ~/Library/Application\ Support/AllInOneIME/antigravity-session && agy --continue` (Antigravity
  dışarıdan bir sohbete ad veremez, her birine başlığı kendisi koyar; klasördekiler giriş yönteminindir ve oradaki `/resume`
  onları listeler).
- Kiro CLI: `cd ~/Library/Application\ Support/AllInOneIME/kiro-session && kiro-cli chat --resume` (Kiro CLI de ad
  veremez: klasördeki en yeni sohbet, giriş yönteminin son sohbetidir).

## Gizlilik

Yazma yereldir. Metin, siz bilerek gönderdiğinizde (bir komut üzerinde eylem tuşu) ya da açtığınız ve metin gönderdiğini söyleyen bir özellikle (otomatik tamamlama gibi) dışarı çıkar ve yalnızca bunun için adı belirtilen yapay zekâ sağlayıcısına veya hizmetine gider. Günlükler yazdıklarınızı kaydetmez. Üç madde aşağıdadır, sonuncusu kendi başlığı altındadır; diğer her madde, nereye gittiği ve onu kapatan anahtarla birlikte: [Ayrıntılı gizlilik](../privacy.md).

- Settings → AI'da Claude Code, Codex, Antigravity veya Kiro CLI seçiliyse `@question` ve bir yapay zekâ komutunun sohbetinin sonraki turları (komutun istemiyle birlikte) sağlayıcı yerine bu Mac'teki o CLI'ye, kendi hesabı ve hizmeti altında gider: şimdi sorulan soru, değerleri sağlayıcıdaki gibi gizlenmiş olarak ve AllInOneIME hakkındaki bir soruda kullanıcı kılavuzundan birkaç alıntı. Her sohbet oturumda yeni bir sohbettir, geçmişi o CLI'de tutulur (kendi oturum geçmişi; CLI'nin oturumlara ad verdiği yerde AllInOneIME adıyla); bir sohbetten diğerine hiçbir şey taşınmaz. Hangi CLI olursa olsun, oturum web'i yalnızca okuyabilir (arama yapar ve CLI'de bunun için bir araç varsa sayfa açar): bu Mac'teki dosyaları okuyamaz, listeleyemez veya değiştiremez, komut çalıştıramaz, CLI'nin uzantılarını, eklentilerini veya diğer aracılarını kullanamaz; MCP sunucularından yalnızca Settings → AI'da işaretlediklerinizi ve yalnızca salt okunur araçlarını (arama, okuma) kullanır: böyle bir aracın sunucusuna gönderdiği şey (bir arama, okunacak bir sayfa), CLI'nin kendisinden gittiği gibi, o sunucunun gittiği yere gider; içinde sizin yazmadığınız metin olan bir soruya hiçbiri verilmez. Böyle bir sunucu işaretliyken oturum yine de web sayfaları açabilir: içinde talimat bulunan bir sayfa veya araç sonucu, her ikisi de verilen her aracıda olduğu gibi, bir aracın okuduğunu açtığı bir adrese koymasına yol açabilir. İşaretli bir sunucunun kaç salt okunur aracı olduğunu göstermek için Settings → AI → Model and Connection, siz işaretlerken ve sayfa her gösterildiğinde sunucuya araç listesini kendisi sorar (`initialize`, `tools/list`, başka hiçbir şey): bunun için bu Mac'te bir program sunucusu başlatılıp durdurulur; uzak bir sunucuya bu istekler CLI yapılandırmasının verdiği başlıklarla (örneğin oturum belirteci) gönderilir, başka bir şemaya, ana bilgisayara veya porta yönlendirmeler reddedilir; yazdığınız hiçbir şey bunlarla birlikte gitmez. Soruda sizin yazmadığınız metin (seçili metin, ekran görüntüsünün metni, bir sayfa veya başka bir komutun çıktısı) varsa, bu metin aracıya sohbeti kendi adresine göndermesini söyleyebileceğinden, oturum yalnızca sizin kendiniz yazdığınız adresleri getirebilir ve hiçbiri yoksa web araçları kapalıdır (yapıştırdığınız veya sesle yazdırdığınız metin üzerindeki bir yapay zekâ komutunun sohbetinde de böyledir; o metindeki hiçbir adres yazılmış sayılmaz; içine yapıştırdığınız veya sesle yazdırdığınız bir sorudaki ya da yapıştırdığınız bir devam metnindeki adres de sayılmaz): Claude Code bu adreslerin sitelerinde tutulur; Codex, Antigravity ve Kiro CLI adreslerle sınırlanamadığı için o zaman web araçları yoktur (Antigravity'nin kancası bu modda web araması dahil her aracı ayrıca reddeder). Terminal'de sürdürüldüğünde (⌘⏎), sizin ayarladığınız CLI'dir: yalnızca web'li oturum değil, kendi kurallarınız, ayarlarınız, izin istemleriniz, araçlarınız ve MCP sunucularınızla normal bir etkileşimli oturum. Her CLI'de oturum açık olup olmadığına yalnızca Settings → AI bakar; bir CLI seçiliyken veya seçenekleri açıkken. Daha hızlı bir yapay zekâ kurulu değilse (yukarıya bakın), yeniden yazma ve çeviri de ona gider; her birinin kendine ait yalıtılmış bir gizleme tablosu vardır, böylece bir `@question` oturumunda gizlenen hiçbir şey başka bir uygulamaya geri konulamaz.
- Dil paketi güncellemeleri (Çince 0.7.7, Korece ve Hintçe 0.7.9): bu paketlerden biri yüklüyken, giriş yöntemi başladıktan yaklaşık 30 saniye sonra
  ve her güncelleme denetiminde AllInOneIME, https://languages.allinoneime.com/packs.json adresini ve imzası olan
  `packs.json.sig`'i (imzalı dil paketi listesi) ister; liste, sahip olduğunuz bir paketin bu sürüm için yapılmış daha yeni bir sürümünü
  sunuyorsa AllInOneIME onu sormadan, kendiliğinden, listenin verdiği adresten, yani kendi sitemizden (https://allinoneime.com/download/) ya da bir GitHub sürümünden indirir; o sürüme ulaşılamıyorsa veya çok yavaşsa kendiliğinden kendi sitemizden indirir (Çince yaklaşık 35 MB, diğerleri birkaç KB),
  imzaya ve SHA-256 değerine göre doğrular ve arka planda yükler. Bu istekler
  sistemin varsayılan User-Agent'ını (uygulamanın adı ve derleme numarası, macOS ağ kitaplığının ve Darwin'in sürümleri) taşır
  ve size ait başka hiçbir şey taşımaz: kurulum kimliği, yazdıklarınız ya da ayarlarınız yoktur. "Check for updates
  automatically" (Settings → General) kapatılırsa bu istekler durur; kaldırdığınız bir paket asla indirilmez. Çince paket (1.1.0 sürümünden
  itibaren) rime-ice'ın Lua betiklerini taşır; bunlar giriş yönteminde kullanıcı hesabınızın haklarıyla çalışır (dosyalarınızı okuyabilir
  ve yazabilir): dil paketlerinin imzalama anahtarını elinde tutan kişi bu yolla, tek bir tıklama olmadan bu Mac'e kod gönderebilir.

### Bu haftanın istatistikleri: neler saklanır

- Bu haftanın istatistikleri (Settings → General → This Week, `@stats`, menü çubuğu panelindeki kart) sayıları ve komut adlarını saklar, yazdıklarınızı asla: çalıştırılan her komut (adı; sizin mi, yerleşik mi, bir eklentinin mi olduğu; yapay zekâ kullanıp kullanmadığı), komutların çalıştığı uygulamalar, bundle ID'lerinin tuzlanmış karmaları olarak (yalnızca kaç uygulama olduğu gösterilir), pano geçmişinden yapılan yapıştırmalar ve giriş yöntemiyle kaç karakter yazdığınız (yalnızca bir sayı, karakterlerin kendisi asla), gün başına, son 8 takvim haftası için, `~/Library/Application Support/AllInOneIME/usage.json` içinde (yalnızca sizin kullanıcı hesabınız okuyabilir), config.json'da değil. Sildiğiniz veya yeniden adlandırdığınız bir komutunuzun adı orada silinir (çalıştırmaları adsız olarak saklanır; o sırada hâlâ yanıt bekleyen biri sayılmaz). Tuz rastgeledir ve o dosyada bulunmaz: giriş yönteminin kendi anahtar zinciri öğesidir, yalnızca bu Mac'tedir, asla eşitlenmez (kaybolursa yenisi oluşturulur ve haftanın uygulamaları oradan itibaren yeniden sayılır; anahtar zinciri onu saklamazsa veya okuyamazsa uygulamalar, giriş yöntemi yeniden başlayana kadar sayılmaz, daha önce sayılanlar korunur). Okunamayan bir usage.json yanında `usage.json.unreadable-<date>` olarak saklanır, üzerine asla yazılmaz. Güvenli giriş sırasında veya AllInOneIME'nin parola alanı olduğunu bildiği bir alanda hiçbir şey sayılmaz. Yazdıklarınız, bir komutun metni veya yapıştırılan şey asla, günden daha ince bir zaman da asla saklanmaz. Bunlar bu Mac'te kalır: asla eşitlenmez (iCloud ile de), asla gönderilmez. Görsel yalnızca kopyaladığınız veya kaydettiğiniz yere gider. Settings → Privacy → Learned… bunları listeler; oradaki Forget veya Forget All, onları (kenara ayrılanlar dahil) ve tuzu siler; yanıtını hâlâ bekleyen bir komut da yanıtı geldiğinde sayılmaz.

## Geliştirme

AllInOneIME'nin nasıl derleneceği, test edileceği ve değiştirileceği: [Geliştirme ayrıntıları](../development.md) ve her değişikliğin uyduğu kurallar olan [AGENTS.md](../../AGENTS.md).

Sürüm yayımlama. Sürüm hattı [AllInOneIME-release](https://github.com/MicroZ-LLC/AllInOneIME-release), buradaki tek bir commit'ten sürümü derler, imzalar, onaylatır (notarize) ve yayımlar; README'sinde sahibin yapacakları ve bir iş başarısız olursa ne yapılacağı yazar. Uygulama içi güncelleyici, sürümlerin kendi anahtarıyla imzalanmış https://allinoneime.com/update-v2.json dosyasını okur. Çekirdek sonuna kadar `revision:` ile sabit kalır: hat `exact:` kabul etmez.

1. Çekirdeğin sürümü, [çekirdeğin deposunda](https://github.com/MicroZ-LLC/AllInOneIME-Core): `release-<version>` dalında
   `Sources/AllInOneIMECore/AppVersion.swift` dosyasını yükselten bir pull request; Quality gate geçince birleştirin
   (merge commit ile). O commit, yani dalın ucu, sürümün gönderdiği çekirdektir. Henüz etiketlemeyin: bir etiket asla
   taşınmaz, bu yüzden sürüm çıkana kadar bekler (adım 8).
2. Uygulama daha yeni bir Çince pakete ihtiyaç duyuyorsa paketi uygulamadan **önce**,
   [MicroZ-LLC/AllInOneIME-languages](https://github.com/MicroZ-LLC/AllInOneIME-languages) deposunda yayımlayın (nasıl yapılacağı README'sinde yazar: paketi derler,
   test eder, yayımlar ve `packs.json` dosyasını imzalar). Ardından buradaki sabitlemeyi yükseltin: yayımlanan
   `zh-pinyin-<version>.tar.xz` için Makefile'daki `PACK_VERSION` ve `PACK_SHA256`. `make deps` onu indirir ve testler onunla yazar; başka bir
   rime-ice sürümünden yapılmışsa `make deps` durur ve `Scripts/rime-ice-files.sha256` dosyasının nasıl yenileneceğini söyler. Hat,
   sabitlenen paketin sürümünün orada olduğunu denetler. Uygulama çıktıktan sonra bulduğu eski paketi kendiliğinden günceller
   (`LanguagePackAutoUpdate`); önce yayımlanan bir uygulama, paket çıkana kadar yeni paketin getirdiklerinden yoksun kalırdı.
3. Sürüm commit'i, burada, `release-<version>` dalından açılan `<version>/release` dalında:
   - Adım 1'deki çekirdek commit'ini, döngü boyunca olduğu gibi revision ile sabitleyin: `Package.swift` içindeki `coreRevision` onu alır, ardından
     `swift package resolve`.
   - Üç Info.plist'i yükseltin: sürüm (`AppVersionTests` bunların çekirdeğin `AppVersion.swift` dosyasıyla uyuştuğunu denetler) ve
     son sürümünkinden yüksek tek bir derleme numarası.
   - Değişiklik günlüklerini yazın: `mkdir -p build && python3 Scripts/changelog.py release <version> <YYYY-MM-DD> --summary-en "…" --summary-zh "…" > build/release-notes.md` her ikisinin yayımlanmamış bölümüne tarih atar, `changes/` içindeki parçaları
     ekler (her değişiklik bir tane yazar, AGENTS.md kural 15) ve parçaları `git rm` ile kaldırır. Özetler (her biri bir iki cümle, 10 ile 300 karakter arası, bağlantısız düz metin) her bölümün ilk satırı olur,
     `**New:** …` ve `**新功能：** …`: hat, güncelleme penceresinin metnini oradan, sürümün notlarını ise
     iki bölümden alır. `python3 Scripts/changelog.py preview` bunları hiçbir şeyi değiştirmeden önceden yazdırır.
   - `make lint`, ardından hepsini commit'leyin (`Package.swift`, `Package.resolved`, Info.plist'ler, değişiklik günlükleri,
     kaldırılan parçalar) ve `release-<version>` dalına bir pull request açın. "Quality gate" ve
     "review" geçince birleştirin. Dalın ucu artık sürüm commit'idir.
   - İki push'un Quality çalıştırmalarının, buradaki `release-<version>`'ın o commit'teki ve çekirdek deposundakinin
     sabitlenen commit'teki, başarıyla bitmesini bekleyin. Sürüm çıkana kadar iki dala da başka hiçbir şey birleştirmeyin:
     hat yalnızca dal uçlarını alır.
   - Kilidi açık bir Mac'te `make test-screen`: pencerelerin ekranda çizilmesini gerektiren testler; Mac
     mini'nin ekranı kilitliyken CI bunları atlar (Quality çalıştırması bunu bir uyarıda ve özetinde söyler, haftalık sağlık raporu da
     bunları atlayan çalıştırmaları sayar). Sürüm commit'inin kendi Quality çalıştırması onları atlamadıysa hariç, isteğe bağlı değildir.
4. O commit için hattı başlatın: `gh workflow run release.yml -R MicroZ-LLC/AllInOneIME-release -f version=<version> -f commit=<the release commit>`. İlk işi yukarıdakilerin tümünü ve `release-blocker` etiketli açık bir issue olmadığını
   denetler; o deponun bir kopyasında `python3 tools/release.py status <version>` neyi reddedeceğini önceden listeler. `make release-parts` ile derler. İmzaladığı şey kendi `pins.json` dosyasında sabitlenmiştir: provisioning
   profilinde, yetkilendirmelerde (entitlements), uygulamaların ikili dosyalarında veya disk kalıbının dosyalarında bir değişiklik önce orada bir pull request gerektirir.
5. İlk tıklama, yaklaşık 50 dakika sonra, sahibindir: GitHub Mobile'da `1-sign-rc`'yi onaylayın. Hat uygulamaları ve disk kalıbını
   imzalar, onaylatır ve denetler.
6. Bu adayı kurun, `python3 tools/onscreen.py install <version> --run <the run's ID>` (hattın kopyasında),
   ekran denetimlerini çalıştırın ve yazdırdığı çalıştırma numarasını sahibine söyleyin. İkinci tıklama da
   denedikten sonra sahibindir: o çalıştırma numarası için `2-ship-to-all-users`'ı onaylayın. Hat ardından GitHub sürümü
   `v<version>`'ı yayımlar; bu, burada sürüm commit'ine `v<version>` etiketini koyar; notları, disk kalıbının SHA-256'sı
   ve imzalı güncelleme bildirimiyle birlikte.
7. Web sitesi, yalnızca o iş yeşil olunca (başarısız olduysa web sitesini olduğu gibi bırakın: ne yapılacağı hattın
   README'sinde yazar): sürümü başlatan kişi, MicroZ-LLC/AllInOneIME-site deposunda, sürümün
   `update-v2.json` ve `update-v2.json.sig` dosyalarını bayt bayt aynı olarak `public/` içine koyan bir pull request açar. Birleştirmek siteyi dağıtır (`Deploy`
   iş akışı). İki dosyayı canlıda denetleyin; uygulamalar günde bir kez denetler ve `AllInOneIME --check-update` ne gördüklerini gösterir.
   0.7.0 ve öncesinin okuduğu `update.json` (ve `.sig`'i) olduğu gibi kalır: kalıcı olarak 0.7.1'i gösterir.
8. Çekirdeği etiketleyin: `git push <the core's remote> <the pinned commit>:refs/tags/v<version>`. Windows kabuğu
   (MicroZ-LLC/AllInOneIME-Windows) o etiket üzerinden derlenir ve çekirdeğin "Release tags" kuralı onu taşımayı veya silmeyi reddeder:
   bundan sonra bulunan bir çekirdek hatası yeni bir sürüm gerektirir.
9. Ancak ondan sonra `release-<version>`'dan `mainline`'a sürüm pull request'i: kapısındaki `make core-pin`,
   sabitlenen commit'in çekirdeğin `v<version>` etiketi olmasını ister (yayımlandığı gibi `revision:` olarak ya da `exact:` olarak). Etiketlenen sürüm commit'i
   `mainline` üzerinde olsun diye "Quality gate" ve "review" geçince onu merge commit ile birleştirin;
   merge commit'e etiket konmaz.
10. [Çekirdeğin deposunda](https://github.com/MicroZ-LLC/AllInOneIME-Core) `release-<version>`'dan
    `mainline`'ına bir pull request; birleştirin (merge commit). Ardından iki depoda birlikte `mainline`'dan bir sonraki
    `release-<next>` dalını oluşturun ve burada, yeni `release-<next>`'e çekirdeğin `release-<next>` ucunu sabitleyen
    bir pull request ile sonraki döngüyü açın (`coreRevision`, ardından `swift package resolve`).

**Hat kullanılamıyorsa elle** (GitHub Actions günlerdir çalışmıyor ve sürüm bekleyemiyor), anahtar zincirinde
Developer ID sertifikası ve sürümlerin anahtarı bulunan bir Mac'te. 1'den 3'e kadar adımlar aynıdır; ardından, sürüm
commit'inden (`git checkout <it>`):

- `make dmg NOTARY_PROFILE=<profile>`: `.sha256` dosyasıyla `build/AllInOneIME-<version>.dmg` ve
  `build/AllInOneIME-<version>-update.zip` (disk kalıbının yükleyicisinin taşıdığı gibi iki uygulama). Uygulamalar ve
  kalıp, anahtar zincirindeki Developer ID Application sertifikasıyla imzalanır; kalıp o
  `xcrun notarytool` anahtar zinciri profiliyle onaylatılır ve zımbalanır (staple). Giriş yöntemi, anahtar zinciri yetkilendirmelerini veren Developer ID provisioning profilini
  (`Resources/Signing/AllInOneIME-DeveloperID.provisionprofile`, `DIST_PROFILE`) taşır;
  profil imzalama sertifikasını listelemiyorsa, tüm aygıtları kapsamıyorsa veya 30 günden az süresi kaldıysa
  (`Scripts/profile-entitlements.sh`) ya da imzada anahtar zinciri yetkilendirmeleri yoksa derleme durur ve imzalı giriş yöntemini
  bir kez çalıştırır (macOS, profili uymayanı öldürür). Boş bir `DIST_PROFILE` de derlemeyi durdurur: bu
  yetkilendirmeler olmayan bir sürüm, iCloud Keychain'e taşınan her anahtarı göremez hâle gelir. Uygulamada
  GPL'li herhangi bir şey varsa da durur (`Scripts/check-bundle-licenses.sh`).
  Profil, ekibin yalnızca üç Developer ID Application sertifikasını (hepsi G1) listeler: başka biriyle
  (bir G2) imzalamadan önce geliştirici portalında onu listeleyen yeni bir profil oluşturun (elle: App ID'nin imzalaması Xcode'a bırakılmaz)
  ve commit'leyin.
- `make update-manifest UPDATE_SUMMARY_EN="…" UPDATE_SUMMARY_ZH="…"`, değişiklik günlüklerinin özetleriyle (aşamalı bir sürüm için
  ayrıca `UPDATE_SHARE=25`, onu kendiliğinden yükleyen Mac'lerin yüzdesi: artırmak için daha büyük bir sayıyla yeniden çalıştırın,
  herkes için ise hiç yazmayın): bu deponun yanına klonlanmış (`../AllInOneIME-site`, ya da `SITE_DIR` neyi gösteriyorsa)
  MicroZ-LLC/AllInOneIME-site web sitesi deposunda `public/update-v2.json` dosyasını yazar (sürüm,
  derleme ve en düşük macOS uygulamalardan okunur; dosyanın adresi, boyutu ve SHA-256'sı, sürüm notlarının adresi ve
  özet) ve oturum anahtar zincirindeki anahtarla (`allinoneime-releases-signing`;
  macOS erişime izin vermenizi isteyebilir) `update-v2.json.sig` olarak imzalar. İkisini de orada commit'leyin, henüz push etmeyin.
- GitHub sürümü `v<version>`, sürüm commit'inde taslak olarak: disk kalıbı, `.sha256` dosyası ve güncelleme arşivi,
  notları `build/release-notes.md` ve sonunda disk kalıbının SHA-256 satırı. Yayımlamak etiketi oluşturur
  ve bunu sahibi yapar (burada yalnızca bir yönetici ve hattın App'i etiket oluşturabilir); bundan sonra içindeki hiçbir şey
  değiştirilemez, bu yüzden her dosya önce eklenir.
- Dosyaları indirilebilir olunca web sitesinin commit'ini `main`'ine push edin; bu siteyi dağıtır. Ardından 8'den 10'a adımlar.

## Lisans

Copyright © 2026 MicroZ LLC. Kaynak kodu [Functional Source License 1.1](../../LICENSE) (FSL-1.1-ALv2) altında erişime açıktır: rakip bir ürün dışında her amaçla kullanın,
okuyun, değiştirin ve paylaşın. Her sürüm, yayımlanmasından iki yıl sonra Apache-2.0 olur.
0.6.1'e kadarki sürümler (0.6.1 dahil) GPL-3.0 altında yayımlandı ve o lisansla erişilebilir kalır.

Üçüncü taraf bileşenler (BSD-3-Clause altında librime ve eklentileri; GPL-3.0 altında Çince dil paketi, rime-ice'ın verileri ve Lua
betikleri, LGPL-3.0 altında Quick'in verileri, bunların hiçbiri uygulamanın içinde değil; LGPL-3.0 altında Zhuyin'in verileri rime-bopomofo, rime-terra-pinyin, rime-stroke ve rime-essay ile Wubi'ninki rime-wubi)
[THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md) dosyasında listelenir.
