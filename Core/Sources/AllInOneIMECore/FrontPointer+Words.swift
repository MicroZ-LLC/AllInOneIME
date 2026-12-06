import Foundation

// MARK: - The words of the pointing rule (`FrontPointer`)

/// Every interface language the app ships in (Simplified and Traditional Chinese, Japanese, Korean, German, Spanish,
/// French, Portuguese) and English, all of them always. Each list is split into units as a request is (`FrontPointer.units`)
/// once, at first use: the rule runs on every key.
extension FrontPointer {
    /// A language whose demonstratives have frames of their own (`inFrame`).
    enum Tongue: Sendable { case english, chinese, japanese, korean, german, spanish, french, portuguese }

    /// A demonstrative ("this", "这个", "これ", "이거"): `pronoun` if it points alone (the last word, a frame, "into
    /// <language>"); else only before a front noun ("この内容", "ce message", "이 메시지"). `far`: "that" and its like ("eso",
    /// "isso", "cela", "das", "それ", "그거") point alone only in a frame, never as the last word nor before "into <language>":
    /// "I know that" is a sentence of its own (0.7.7, revision 3).
    struct Demonstrative: Sendable {
        let phrase: Phrase
        let pronoun: Bool
        let far: Bool
        let tongue: Tongue
    }

    /// Places that name only what is above in a document or a conversation: they point wherever they stand, a one-line
    /// draft having nothing else above it ("the above", "上述", "上記", "위 내용", "obige", "lo de arriba", "ci-dessus",
    /// "what she said", "他说的"). The longest first.
    static let documentPlaces: [Phrase] = phrases([
        "the above", "what he said", "what she said", "what they said", "what he wrote", "what she wrote", "what they wrote",
        "上述", "上文", "他说的", "她说的", "他们说的", "对方说的", "他发的", "她发的", "他们发的", "对方发的", "他写的", "她写的",
        "他们写的", "对方写的", "他說的", "她說的", "他們說的", "對方說的", "他發的", "她發的", "他們發的", "對方發的", "他寫的",
        "她寫的", "他們寫的", "對方寫的",
        "上記", "위 내용", "obige", "obigen", "obiges", "obigem", "obiger", "lo de arriba", "ci-dessus",
    ])

    /// Places that also say where a thing is, or that it is more ("above 30 degrees", "书在桌子上面", "机の上の本", "三个月
    /// 以上", "책상 위에"): they point only where they stand for what is above (`Request.locates`, 0.7.7, revision 5).
    static let locationWords: [Phrase] = phrases([
        "above", "上面", "上边", "上邊", "以上", "上の", "相手の", "위의", "위에", "oben", "das hier", "arriba", "au-dessus",
        "acima",
    ])

    /// A question that points as a place does ("这是什么"), but only for the AI's questions: for `@translate` and
    /// `@improve` it is a sentence to translate (`Request.converted`).
    static let whatIsThis: [Phrase] = phrases(["这是什么", "這是什麼"])

    /// Every place, the longest first: what `@translate` and `@improve` take as the pointer (`Request.converted`).
    static let allPlaces: [Phrase] = (documentPlaces + locationWords)
        .sorted { ($0.units.count, $0.units.joined().count) > ($1.units.count, $1.units.joined().count) }

    /// What a request asks to be done with what is above, before the location word that points at it ("总结上面",
    /// "translate above", "explica arriba"), or with what a demonstrative that ends the request stands for ("总结这个",
    /// "summarize this"), 一下 or 下 between or not (`softeners`). German's "fasse … zusammen" is its "summarize".
    static let requestVerbs: [Phrase] = phrases([
        "总结", "概括", "翻译", "回复", "解释", "看看", "分析", "總結", "翻譯", "回覆", "解釋",
        "summarize", "summarise", "translate", "explain", "reply to", "answer", "answer to", "respond to",
        "要約", "翻訳", "説明", "返信", "요약", "번역", "설명", "답장", "resume", "traduce", "explica", "résume", "traduis",
        "explique", "übersetze", "erkläre", "fasse", "fass", "resuma", "traduza",
    ])
    /// A request verb only as the request's first word: "回上面的" (reply to what is above), not "我回上面了" (I went back
    /// upstairs) (0.7.7, revision 6).
    static let firstVerbs: [Phrase] = phrases(["回"])
    /// What else may stand right before a demonstrative that ends the request ("check this", "改这个"; revision 6): with the
    /// request verbs, all that makes it point there, but in a frame. Chinese verbs of two characters are listed whole
    /// ("修改", "查看"): after the pointer only a listed verb asks ("这个修改下"), where before it one that ends in a listed
    /// verb asked through it ("修改下这个", through 改; the review of the bare 下).
    static let workVerbs: [Phrase] = phrases([
        "check", "review", "fix", "rewrite", "proofread", "read", "检查", "檢查", "看看", "改", "读", "讀",
        "修改", "更改", "处理", "處理", "润色", "潤色", "查看", "阅读", "閱讀", "解读", "解讀",
    ])
    /// The request and work verbs, the longest first: what a verb next to a demonstrative is, before it ("总结下这个") or
    /// after it ("这个总结下"), found the same way (`Request.verbStart`).
    static let askingVerbs: [Phrase] = longestFirst(requestVerbs + workVerbs)
    /// "A bit", after a Chinese verb: 一下, or the bare 下 of speech ("总结下这个", "看下这个"). With it a verb asks: "看下
    /// 这个" ("看这个" is "look at this"), "这个总结下" ("这个总结" is "this summary": `Request.closesSoftened`).
    static let softeners: [Phrase] = phrases(["一下", "下"])
    /// 看, which asks only with 一下 or 下 after it ("看下这个", "这个看下"; "看这个" is "look at this").
    static let look = Phrase("看")
    /// What asks, with 一下 or 下 after it and nothing else, about a Chinese demonstrative or place that starts the request
    /// ("这个总结一下", "这个看下", "上面翻译下", "这个回一下"), a helper between or not ("这个帮我总结下").
    static let softenedVerbs: [Phrase] = longestFirst(askingVerbs + firstVerbs + [look])
    /// What asks, between a Chinese pointer that starts the request and its verb ("这个帮我总结下", "这个你看一下", "这个能翻
    /// 译下吗"; one at most), or before a verb ("帮我看下这个", "能看下这个吗"): never 我 alone ("这个我看下" is what the
    /// speaker will do: `subjects`).
    static let helpers: [Phrase] = phrases([
        "帮我", "给我", "帮忙", "麻烦", "你", "能", "可以", "请", "帮我们", "幫我", "給我", "幫忙", "麻煩", "請", "幫我們",
    ])
    /// Who says, right before the verb, that they will do it, the user's own chat text rather than a request ("我看下这
    /// 个", "让他看下这个", "我们看下这个", "让我看下这个"; "帮你看下这个", "I'll look at it for you"): `Request.saysWhoDoesIt`.
    /// Not 你: that is the AI asked.
    static let subjects: [Phrase] = phrases([
        "我", "我们", "咱们", "他", "她", "他们", "她们", "我們", "咱們", "他們", "她們", "帮你", "给你", "幫你", "給你",
    ])
    /// Before 我, 他…: whom it is done for ("帮我看下这个", "给他总结下这个", "跟我解释下这个"), not who does it.
    static let forWhom: Set<String> = ["帮", "幫", "给", "給", "替", "为", "為", "跟", "向"]
    /// What may stand between a subject and its verb: an adverb ("我来看下这个", "我先看下这个", "我们一起看下这个") or a
    /// helper ("我能看下这个吗", "他帮我看下这个").
    static let beforeTheVerb: [Phrase] = longestFirst(phrases(["来", "來", "先", "再", "也", "去", "在", "正在", "一起"]) + helpers)
    /// After a location word at the start of a request: what makes it stand for what is above ("上面的", "上面说的", "上面
    /// 写的", "上面这段", "上面内容"), as a front noun or a comma does.
    static let locationFollowers: [Phrase] = phrases(["的", "说的", "說的", "写的", "寫的", "这", "這", "内容", "內容", ",", "，", "、"])
    /// What may come between a location word and the front noun after it ("上面的消息", "上の内容", "위의 내용").
    static let nounLinks: [Phrase] = phrases(["的", "の", "의"])
    /// What 以上 after it makes "more than": a number (its last character), a measure word, a time unit ("100以上", "三个月
    /// 以上", "18岁以上").
    static let amounts: Set<String> = ["个", "個", "天", "月", "年", "时", "時", "岁", "歲", "%", "％", "周", "週", "次", "人",
                                       "元", "块", "塊", "分", "秒", "米", "斤", "度", "倍", "名", "位", "件", "本", "页", "頁"]
    /// What counts messages, passages and the like after a number: "上面3条" is a number of them, as "上面3条消息" is.
    static let frontMeasures: Set<String> = ["条", "條", "个", "個", "段", "封", "句", "行", "篇", "则", "則"]
    /// What 的 at the end belongs to, so that it stays: "上面说的", "他写的".
    static let keptBeforeDe: [Phrase] = phrases(["说的", "說的", "发的", "發的", "写的", "寫的"])
    /// For `@translate` and `@improve`: what puts an instruction after the pointer ("上面的，翻成日语", "this page, more
    /// formal").
    static let separators: Set<String> = [",", "，", "、", ";", "；"]

    static let demonstratives: [Demonstrative] = {
        func list(_ words: [String], _ tongue: Tongue, pronoun: Bool = true, far: Bool = false) -> [Demonstrative] {
            phrases(words).map { Demonstrative(phrase: $0, pronoun: pronoun, far: far, tongue: tongue) }
        }
        let chinese = ["个", "些", "条", "段", "篇", "封", "页", "张", "句", "则"].map { "这" + $0 }
            + ["個", "些", "條", "段", "篇", "封", "頁", "張", "句", "則"].map { "這" + $0 }
        let all = list(["this", "these"], .english) + list(["that"], .english, far: true) + list(chinese, .chinese)
            + list(["これ"], .japanese) + list(["それ"], .japanese, far: true) + list(["この", "その"], .japanese, pronoun: false)
            + list(["이거", "이것", "이건", "이걸", "이게"], .korean) + list(["그거", "그것", "그건"], .korean, far: true)
            + list(["이"], .korean, pronoun: false)
            + list(["dies", "dieses", "diese", "diesen", "diesem", "dieser"], .german) + list(["das"], .german, far: true)
            + list(["esto"], .spanish) + list(["eso"], .spanish, far: true) + list(["este", "esta"], .spanish, pronoun: false)
            + list(["ceci", "ça"], .french) + list(["cela"], .french, far: true)
            + list(["ce", "cette", "cet"], .french, pronoun: false)
            + list(["isto"], .portuguese) + list(["isso"], .portuguese, far: true)
        return all.sorted { $0.phrase.units.joined().count > $1.phrase.units.joined().count }
    }()

    /// What a demonstrative before it makes point at the window ("this page", "这条消息", "この内容", "이 메시지", "diese
    /// Nachricht", "este texto", "cet article", "esta mensagem"). Not "sentence" and its kin: "improve this sentence" is
    /// about the text typed.
    static let frontNouns: [Phrase] = phrases([
        "page", "pages", "message", "messages", "email", "emails", "mail", "mails", "thread", "threads", "chat", "chats",
        "conversation", "conversations", "article", "articles", "post", "posts", "tab", "tabs", "window", "windows",
        "screen", "screens", "file", "files", "document", "documents", "pdf", "pdfs", "text", "texts",
        "消息", "邮件", "网页", "页面", "文章", "对话", "聊天", "帖子", "文件", "窗口", "内容", "文字", "文本",
        "訊息", "郵件", "網頁", "頁面", "對話", "視窗", "內容",
        "ページ", "メッセージ", "メール", "記事", "会話", "内容", "ファイル", "画面", "テキスト", "文章",
        "글", "메시지", "페이지", "내용", "대화", "파일", "화면", "텍스트",
        "seite", "seiten", "nachricht", "nachrichten", "e-mail", "e-mails", "artikel", "datei", "dateien", "texte",
        "página", "páginas", "pagina", "mensaje", "mensajes", "correo", "correos", "artículo", "artículos", "articulo",
        "conversación", "conversaciones", "conversacion", "archivo", "archivos", "texto", "textos",
        "courriel", "courriels", "fichier", "fichiers", "texte", "textes",
        "mensagem", "mensagens", "artigo", "artigos", "conversa", "conversas", "arquivo", "arquivos",
    ])

    /// Phrases with a pointer in them that point at nothing: a time ("this morning", 这个月, この前), a conjunction
    /// (それから), an idiom ("above all"; 以上 after a number, "100以上", is "more than": `amounts`).
    static let exceptions: [Phrase] = phrases([
        "this morning", "this afternoon", "this evening", "this week", "this weekend", "this month", "this year",
        "this quarter", "above all", "diese woche", "diesen monat", "dieses jahr", "cette semaine", "cette année",
        "ce soir", "cette nuit",
        "这个月", "这个星期", "这个礼拜", "这个周", "这个时候", "这个季度", "这些天", "这些年", "上面试",
        "這個月", "這個星期", "這個禮拜", "這個週", "這個時候", "這個季度", "這些天", "這些年", "上面試",
        "このまま", "この前", "このごろ", "この頃", "この間", "このあいだ", "この後", "このあと", "これから", "これまで",
        "それから", "それで", "それでは", "それと", "それに", "それぞれ", "その後", "そのまま", "それとも", "それなら", "そのうち",
    ])

    // MARK: Normalising

    /// Words dropped wherever they are: they ask nicely, and point at nothing.
    static let fillers: [Phrase] = phrases(["please", "pls", "for me", "bitte", "por favor", "s'il te plaît", "s'il vous plaît"])
    /// Dropped at the end, again and again: Chinese particles (一下 and 下 too: "把这个总结下"), "to me" ("explain this to
    /// me"), and German separable particles ("fasse das zusammen").
    static let trailing: [Phrase] = phrases(["的", "吧", "呗", "唄", "呢", "吗", "嗎", "啊", "呀", "了", "一下", "下", "to me"]
        + separable)
    /// The German separable particles: the verb's own end, which closes a frame around what is before it ("fasse das
    /// zusammen", "lies das durch").
    static let separable = ["zusammen", "durch"]

    // MARK: Frames

    /// After a Chinese demonstrative (a 是 may come between): it is what the question is about ("这个怎么回", "这个是什么意思").
    static let chineseFrames: [Phrase] = phrases([
        "怎么", "怎样", "如何", "什么", "啥", "说的", "讲的", "写的", "对吗", "对不对",
        "怎麼", "怎樣", "什麼", "說的", "講的", "寫的", "對嗎", "對不對",
    ])
    /// Before a demonstrative of German, Spanish, French or Portuguese: its meaning is asked about, as "what does this
    /// mean" asks ("was bedeutet das", "qué significa eso", "que veut dire cela", "o que significa isso").
    static let meaningAsked: [Phrase] = phrases([
        "was bedeutet", "was heißt", "was heisst", "qué significa", "que significa", "qué quiere decir", "que quiere decir",
        "que quer dizer", "que veut dire", "que signifie",
    ])
    /// Before a Chinese demonstrative: it is what is worked on ("把这个翻成英文").
    static let chineseObjectMarks: Set<String> = ["把", "将", "將"]
    /// What a Korean pronoun is followed by when it is asked about: a request verb ("이거 요약해줘"), or, with no 좀 between,
    /// a question word (a word starting so: "이게 뭐야", "이거 무슨 뜻이야").
    static let koreanVerbs = ["요약", "번역", "정리", "설명", "답장"]
    static let koreanQuestions = ["뭐", "무슨", "어떻게"]
    /// What asks after a Korean request verb, in its word ("요약해줘") or as words after it ("설명해 주세요", "요약 부탁해", "요약
    /// 좀 해줘"); anything else makes it a sentence ("설명하기 어렵네": "it's hard to explain").
    static let koreanAsks: Set<String> = [
        "해", "해줘", "해줘요", "해요", "해봐", "해봐요", "해라", "해주라", "해줄래", "해줄래요", "해주세요", "해주십시오",
        "해주시겠어요", "해주실래요", "하세요", "줘", "줘요", "주라", "줄래", "줄래요", "주세요", "주십시오", "주시겠어요", "주실래요",
        "봐", "봐요", "부탁해", "부탁해요", "부탁합니다", "부탁드려요", "부탁드립니다", "좀",
    ]
    /// After これ or それ (and one of `japaneseParticles`, or none): a request and nothing else ("これを要約して", "これは何",
    /// "これにどう返信する", "これを英語に翻訳して").
    static let japaneseParticles = ["を", "って", "は", "に"]
    static let japaneseLanguages = ["英語", "日本語", "中国語", "韓国語", "フランス語", "ドイツ語", "スペイン語", "ポルトガル語"]
    static let japaneseVerbs = ["要約", "翻訳", "英訳", "和訳", "訳", "説明", "まとめ", "返信", "返事", "解説", "校正", "添削",
                                "確認", "直", "読ん", "教え"].sorted { $0.count > $1.count }
    static let japaneseEndings: Set<String> = [
        "して", "してください", "して下さい", "してくれ", "してくれる", "してほしい", "して欲しい", "て", "てください", "て下さい",
        "で", "でください", "する", "しよう", "すればいい", "ください", "下さい", "何", "なに", "何ですか", "どういう意味",
        "どういう意味ですか", "どういうこと",
    ]

    /// After "this" in `@translate` and `@improve`: where it goes ("translate this into Japanese", "这个翻成日语").
    static let into: [Phrase] = phrases(["into", "to", "翻译成", "翻譯成", "翻成", "译成", "譯成", "成"])
    /// "into <language>" in every interface language (0.7.7, revision 6): `into` and `languages` (English, Chinese); "ins
    /// Englische", "auf Englisch"; "al inglés"; "para o inglês"; "en anglais". Japanese and Korean name the language
    /// first: `japaneseInto`, `koreanLanguages`.
    static let intoForms: [(into: [Phrase], languages: [Phrase])] = [
        (into, languages),
        (phrases(["ins"]), phrases(["englische", "deutsche", "französische", "spanische", "portugiesische", "italienische",
                                    "japanische", "chinesische", "koreanische", "russische"])),
        (phrases(["auf"]), phrases(["englisch", "deutsch", "französisch", "spanisch", "portugiesisch", "italienisch",
                                    "japanisch", "chinesisch", "koreanisch", "russisch"])),
        (phrases(["al"]), phrases(["inglés", "ingles", "español", "espanol", "francés", "frances", "alemán", "aleman",
                                   "japonés", "japones", "chino", "coreano", "portugués", "portugues", "italiano", "ruso"])),
        (phrases(["para o", "para"]), phrases(["inglês", "ingles", "português", "portugues", "espanhol", "francês", "frances",
                                               "alemão", "alemao", "japonês", "japones", "chinês", "chines", "coreano",
                                               "italiano", "russo"])),
        (phrases(["en"]), phrases(["anglais", "français", "francais", "espagnol", "allemand", "japonais", "chinois", "coréen",
                                   "coreen", "portugais", "italien", "russe"])),
    ]
    /// Japanese: after これ (を): a language, に, 翻訳 or 訳 or none, then an ending or none ("英語に翻訳して", "英語にして");
    /// or 英訳 and its like ("英訳して").
    static let japaneseIntoVerbs = ["翻訳", "訳", ""]
    static let japaneseLanguageVerbs = ["英訳", "和訳", "中訳"]
    /// Korean: a language with 로 or 으로 ("영어로"), then 번역… or a polite ending, or nothing ("이거 영어로 번역해줘").
    static let koreanLanguages = ["영어", "한국어", "중국어", "일본어", "프랑스어", "독일어", "스페인어", "포르투갈어", "이탈리아어",
                                  "러시아어", "한글", "영문"]
    static let koreanIntoEndings: Set<String> = ["해", "해줘", "해요", "해주세요", "줘", "주세요", "바꿔", "바꿔줘",
                                                 "바꿔주세요"]
    /// What an instruction after the pointer and a separator starts with, for `@translate` and `@improve` (revision 6):
    /// besides a language, an "into" or a request verb, a word for how it should read ("上面的，正式一点", "this page, more
    /// formal"). Anything else is a sentence: "这个，我觉得不行" is translated as typed. A word that also starts sentences
    /// (更, 用, make, keep, more, less, más, plus, mais…) counts only with the style or language after it ("更正式",
    /// "用英文", "make it shorter", "more formal"): "这个，用不了", "这个，更好的办法是…" are sentences (the fourth review's F2).
    static let styleWords: [Phrase] = phrases(chineseStyles + [
        "改成", "换成", "語氣", "语气", "換成",
        "formal", "formally", "shorter", "longer", "short", "polite", "politely", "casual", "concise", "simpler", "simple",
        "friendlier", "friendly", "professional", "briefly", "brief",
        "丁寧", "敬語", "短く", "簡潔", "カジュアル", "フォーマル", "やさしく", "わかりやすく",
        "정중", "공손", "짧게", "간단", "존댓말", "반말", "격식", "자연스럽게",
        "formeller", "förmlicher", "förmlich", "kürzer", "höflicher", "höflich", "einfacher", "lockerer", "freundlicher",
        "corto", "educado", "sencillo", "formel", "court", "poli", "curto", "simples",
    ] + chineseStyles.flatMap { ["更" + $0, "更加" + $0, "用" + $0, "用更" + $0] } + chineseLanguages.map { "用" + $0 }
        + styled(["more", "less", "make it more", "make it less"], englishStyles)
        + styled(["make it", "keep it"], englishStyles + ["shorter", "longer", "short", "simpler", "simple", "friendlier", "brief"])
        + styled(["más", "menos", "mais"], ["formal", "corto", "curto", "educado", "sencillo", "simples", "casual"])
        + styled(["plus", "moins"], ["formel", "court", "poli", "simple"]))
    /// How a Chinese instruction says the text should read: alone, or after 更, 更加, 用 or 用更 ("正式一点", "更正式",
    /// "用口语").
    static let chineseStyles = ["正式", "委婉", "简短", "简洁", "简单", "礼貌", "客气", "口语", "随意", "通俗", "专业", "地道",
                                "自然", "流畅", "簡短", "簡潔", "簡單", "禮貌", "客氣", "口語", "隨意", "專業", "道地", "流暢"]
    /// ... an English one, after "more", "less", "make it" or "keep it" ("more formal", "keep it polite").
    static let englishStyles = ["formal", "polite", "casual", "concise", "professional", "friendly"]

    /// Each of `words` after each of `leads`: "more formal", "make it shorter".
    static func styled(_ leads: [String], _ words: [String]) -> [String] {
        leads.flatMap { lead in words.map { "\(lead) \($0)" } }
    }
    /// The languages a text is put into, as a request names them: `Language`'s names and more.
    static let languages: [Phrase] = phrases(Language.allCases.flatMap { [$0.englishName.lowercased(), $0.displayName] } + [
        "english", "chinese", "simplified chinese", "traditional chinese", "japanese", "korean", "french", "german",
        "spanish", "portuguese", "brazilian portuguese", "italian", "russian", "arabic", "hindi", "vietnamese", "thai",
        "indonesian", "dutch", "turkish", "polish",
    ] + chineseLanguages)
    /// The languages in Chinese: also after 用 ("用英文").
    static let chineseLanguages = [
        "英文", "英语", "英語", "中文", "汉语", "漢語", "简体中文", "繁体中文", "繁體中文", "简体", "繁体", "繁體", "日语", "日語",
        "日文", "韩语", "韓語", "韩文", "韓文", "法语", "法語", "法文", "德语", "德語", "德文", "西班牙语", "西班牙語", "西语",
        "葡萄牙语", "葡萄牙語", "葡语", "意大利语", "義大利語", "俄语", "俄語", "阿拉伯语", "越南语", "泰语",
    ]

    /// Every language a request may name, in any interface language's form: what an instruction may start with.
    static let allLanguages: [Phrase] = intoForms.flatMap(\.languages) + phrases(japaneseLanguages + koreanLanguages)

    /// `words` as phrases, the longest first (by units, then characters), each once.
    static func phrases(_ words: [String]) -> [Phrase] {
        var seen: Set<String> = []
        return longestFirst(words.filter { seen.insert($0).inserted }.map(Phrase.init))
    }

    /// `list` the longest first (by units, then characters): a match tries "修改" before 改.
    static func longestFirst(_ list: [Phrase]) -> [Phrase] {
        list.sorted { ($0.units.count, $0.units.joined().count) > ($1.units.count, $1.units.joined().count) }
    }
}
