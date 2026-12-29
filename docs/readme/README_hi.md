<div align="center">

[English](../../README.md) · [简体中文](../../README.zh-CN.md) · [繁體中文](README_zh-TW.md) · [日本語](README_ja.md) · [한국어](README_ko.md) · [Français](README_fr.md) · [Deutsch](README_de.md) · [Español](README_es.md) · [Português (Brasil)](README_pt-BR.md) · [Italiano](README_it.md) · [Русский](README_ru.md) · [Tiếng Việt](README_vi.md) · [ไทย](README_th.md) · [Bahasa Indonesia](README_id.md) · **हिन्दी** · [العربية](README_ar.md) · [Türkçe](README_tr.md)

*यह अंग्रेज़ी README का अनुवाद है; जहाँ दोनों में अंतर हो, वहाँ [अंग्रेज़ी README](../../README.md) को सही माना जाए।*

<br>

<img src="../../Resources/AppIcon.png" width="112" alt="AllInOneIME आइकन">

# AllInOneIME

## जहाँ भी टाइप करें, AI जगमगा उठे।

**किसी भी ऐप में `@` और जो आपके पास है, वह टाइप करें। सूची बताती है कि उसके साथ क्या किया जा सकता है, सबसे संभावित पहले। ⏎ दबाएँ और काम हो गया।**

**[डाउनलोड करें](https://allinoneime.com/download)** · **[उपयोग गाइड](https://allinoneime.com/guide/)** · **[वेबसाइट](https://allinoneime.com)**

[![रिलीज़](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#इंस्टॉलेशन)
[![Apple से नोटराइज़](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#इंस्टॉलेशन)
[![लाइसेंस: FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](../../LICENSE)

<img src="../media/agent-slack-en.webp" width="100%" alt="Slack में @agent को काम सौंपें, कुछ और करें, और नतीजा अपने आप मैसेज बॉक्स में लौट आता है।">

**Slack में `@agent` को काम सौंपें, कुछ और करें, और नतीजा अपने आप मैसेज बॉक्स में लौट आता है।**

</div>

## फ़ीचर

- **[ऑटोकम्प्लीट](../input.md#autocomplete-beta-new)**: बस टाइप करें। `3+5=` से `8`, `5 miles` से किलोमीटर, `3pm PST` से आपके यहाँ का समय आता है, और `Tab` उसे डाल देता है। समय के साथ कोई वादा लिखें, तो `Tab` उसका रिमाइंडर जोड़ देता है। अधूरे वाक्य भी पूरे होते हैं। साइन इन करके सेटिंग्स में चालू करें।
- **जैसे-तैसे लिखें, बेहतर वाक्य चुनें**: `@improve` सुधारता है, `@translate` अनुवाद करता है और `@reply` मैसेज का जवाब देता है। चाहें तो पहले से लिखा टेक्स्ट चुनकर `@` टाइप करें।
- **कुछ करवाना हो, तो `@`**: सवाल पूछें, ऐप खोलें या `@agent` से Claude Code को काम सौंपें। कोई कमांड याद नहीं करनी: सूची बताती है कि `⏎` क्या करेगा।
- **चीनी और अंग्रेज़ी, बिना भाषा बदले**: इससे अंग्रेज़ी, चीनी (पिनयिन, शुआंगपिन, झूयिन, वूबी, Quick), फ़्रेंच, कोरियाई और हिंदी टाइप कर सकते हैं।
- **[क्लिपबोर्ड इतिहास](../input.md#clipboard-history-new)**: ⌃V हाल में कॉपी किए गए टेक्स्ट और इमेज दिखाता है और आपकी चुनी हुई चीज़ डाल देता है।
- **[आपके अपने कमांड](../own-commands.md)**: Settings में कमांड जोड़ें: AI निर्देश, कोई प्रोग्राम, वेब पेज, टेक्स्ट, या किसी प्रोग्राम से सुझाव।

## 0.8.0 में नया

- **[Slack में `@agent`](../guide/commands/agent.md)**: Claude Code बैकग्राउंड में काम करता है और अपना जवाब वापस मैसेज बॉक्स में रख देता है, जिसे आप पढ़कर भेजते हैं। दूसरे ऐप में, पूरे हुए काम पर क्लिक करके वहीं लौटें जहाँ आपने उसे दिया था, और जवाब कर्सर के पास दिखता है।
- **[`@` के बाद चीनी](../guide/features/typing-chinese.md)** वैसे ही टाइप होती है जैसे बाकी हर जगह, और ⏎ अक्षरों को ज्यों का त्यों डाल देता है, इसलिए अंग्रेज़ी शब्द बिना भाषा बदले चीनी वाक्य में आ जाता है। ⏎ से डाले गए `xswl` जैसे अक्षर याद रखे जाते हैं।
- **गलती से अंग्रेज़ी में टाइप हुआ पिनयिन**: अक्षर चुनें, `@` टाइप करें, और ⏎ उन्हें चीनी में बदल देता है, इसी Mac पर, बिना AI के।
- साफ़ करने के लिए **[कीबोर्ड लॉक करें](../guide/features/clean-keyboard.md)** (मेन्यू बार पैनल से); खोलने के लिए स्क्रीन पर ताले को 3 सेकंड दबाए रखें।
- **[सेटिंग्स](../settings.md)** अब पाँच सरल पेज हैं, और छोटा ⓘ बताता है कि कोई फ़ीचर किस काम का है।
- कमांड पैनल, मेन्यू बार पैनल और सेटिंग्स का **नया रूप**, हल्की रोशनी बिखेरने वाले कर्सर के साथ।

[सभी बदलाव](../../CHANGELOG.md)

## इंस्टॉलेशन

1. [डाउनलोड करें](https://allinoneime.com/download), फ़ाइल खोलें और **Install AllInOneIME** पर डबल-क्लिक करें। macOS 14 या उसके बाद का संस्करण चाहिए, Apple चिप या Intel पर।
2. फिर AllInOneIME को एक बार अपने इनपुट सोर्स में जोड़ें (System Settings → Keyboard → Text Input → Input Sources → Edit… → + → **English** → AllInOneIME) और Ctrl+Space से उस पर जाएँ। पहली बार शुरू होने पर यह Accessibility (ऐक्सेसिबिलिटी) की अनुमति माँगता है, जो इसे चाहिए। जोड़ना, पहली बार शुरू करना, अपडेट, अनइंस्टॉल और सोर्स से बिल्ड करना: [इंस्टॉलेशन का विवरण](../install.md)।

## AI सेट करना

AllInOneIME Cloud में साइन इन करें और रोज़ 200 अनुरोध मुफ़्त पाएँ, या अपना AI इस्तेमाल करें: Claude, Gemini, OpenAI के अनुकूल सेवाएँ, Amazon Bedrock, इस Mac पर Apple Intelligence, या कोई CLI जो आपके पास पहले से है, जैसे Claude Code। [AI सेट करना](../ai-setup.md)

## प्राइवेसी

टाइपिंग आपके Mac पर ही रहती है। टेक्स्ट तब बाहर जाता है जब आप उसे जानबूझकर भेजें (किसी कमांड पर ऐक्शन की), या आपके चालू किए हुए किसी ऐसे फ़ीचर से जो बताता है कि वह टेक्स्ट भेजता है, जैसे ऑटोकम्प्लीट, और सिर्फ़ उसके लिए बताए गए AI प्रोवाइडर या सेवा को। लॉग में आपका टाइप किया हुआ दर्ज नहीं होता। ऑटोकम्प्लीट अपवाद है: आप कोई भी AI चुनें, वह हमेशा AllInOneIME Cloud इस्तेमाल करता है, और डिफ़ॉल्ट रूप से बंद रहता है। [प्राइवेसी](../privacy.md)

## और जानें

- [उपयोग गाइड](https://allinoneime.com/guide/)
- [यह किन ऐप में काम करता है](../app-support.md)
- [विस्तृत संदर्भ (अंग्रेज़ी में)](../README.md)
- [आम सवाल और समस्या समाधान](https://github.com/MicroZ-LLC/AllInOneIME/wiki)
- AllInOneIME को build, test और बदलने का तरीक़ा: [डेवलपमेंट का विवरण](../development.md), और [AGENTS.md](../../AGENTS.md), वे नियम जिनका हर बदलाव पालन करता है।

## लाइसेंस

Copyright © 2026 MicroZ LLC. source code [Functional Source License 1.1](../../LICENSE) (FSL-1.1-ALv2) के तहत उपलब्ध है: किसी प्रतिस्पर्धी उत्पाद को छोड़कर किसी भी काम के लिए इसे इस्तेमाल करें,
पढ़ें, बदलें और शेयर करें। हर वर्शन अपनी रिलीज़ के दो साल बाद Apache-2.0 हो जाता है।
0.6.1 तक के वर्शन GPL-3.0 के तहत रिलीज़ हुए थे और उसके तहत उपलब्ध रहते हैं।

थर्ड-पार्टी components (librime और उसके plugins BSD-3-Clause के तहत; चीनी भाषा पैक, rime-ice का डेटा और Lua
स्क्रिप्ट GPL-3.0 के तहत और Quick का डेटा LGPL-3.0 के तहत, इनमें से कुछ भी ऐप में नहीं; Zhuyin का डेटा, rime-bopomofo, rime-terra-pinyin, rime-stroke और rime-essay, और Wubi का, rime-wubi, LGPL-3.0 के तहत)
[THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md) में सूचीबद्ध हैं।
