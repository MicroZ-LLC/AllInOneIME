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
    /// "translate above", "explica arriba"), 一下 between or not. German's "fasse … zusammen" is its "summarize".
    static let requestVerbs: [Phrase] = phrases([
        "总结", "概括", "翻译", "回复", "回", "解释", "看看", "分析", "總結", "翻譯", "回覆", "解釋",
        "summarize", "summarise", "translate", "explain", "reply to", "answer", "要約", "翻訳", "説明", "返信",
        "요약", "번역", "설명", "답장", "resume", "traduce", "explica", "résume", "traduis", "explique", "übersetze",
        "erkläre", "fasse", "fass", "resuma", "traduza",
    ])
    /// After a location word at the start of a request: what makes it stand for what is above ("上面的", "上面说的", "上面
    /// 写的", "上面这段", "上面内容"), as a front noun or a comma does.
    static let locationFollowers: [Phrase] = phrases(["的", "说的", "說的", "写的", "寫的", "这", "這", "内容", "內容", ",", "，", "、"])
    /// What may come between a location word and the front noun after it ("上面的消息", "上の内容", "위의 내용").
    static let nounLinks: [Phrase] = phrases(["的", "の", "의"])
    /// What 以上 after it makes "more than": a number (its last character), a measure word, a time unit ("100以上", "三个月
    /// 以上", "18岁以上").
    static let amounts: Set<String> = ["个", "個", "天", "月", "年", "时", "時", "岁", "歲", "%", "％", "周", "週", "次", "人",
                                       "元", "块", "塊", "分", "秒", "米", "斤", "度", "倍", "名", "位", "件", "本", "页", "頁"]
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
    /// Dropped at the end, again and again: Chinese particles, and German separable particles ("fasse das zusammen").
    static let trailing: [Phrase] = phrases(["的", "吧", "呢", "吗", "嗎", "啊", "呀", "了", "一下"] + separable)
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
    /// What a Korean pronoun is followed by when it is asked about (a word starting so: "이거 요약해줘", "이게 뭐야").
    static let koreanRequests = ["요약", "번역", "정리", "설명", "답장", "뭐", "무슨", "어떻게"]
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
    /// The languages a text is put into, as a request names them: `Language`'s names and more.
    static let languages: [Phrase] = phrases(Language.allCases.flatMap { [$0.englishName.lowercased(), $0.displayName] } + [
        "english", "chinese", "simplified chinese", "traditional chinese", "japanese", "korean", "french", "german",
        "spanish", "portuguese", "brazilian portuguese", "italian", "russian", "arabic", "hindi", "vietnamese", "thai",
        "indonesian", "dutch", "turkish", "polish",
        "英文", "英语", "英語", "中文", "汉语", "漢語", "简体中文", "繁体中文", "繁體中文", "简体", "繁体", "繁體", "日语", "日語",
        "日文", "韩语", "韓語", "韩文", "韓文", "法语", "法語", "法文", "德语", "德語", "德文", "西班牙语", "西班牙語", "西语",
        "葡萄牙语", "葡萄牙語", "葡语", "意大利语", "義大利語", "俄语", "俄語", "阿拉伯语", "越南语", "泰语",
    ])

    /// `words` as phrases, the longest first (by units, then characters), each once.
    static func phrases(_ words: [String]) -> [Phrase] {
        var seen: Set<String> = []
        return words.filter { seen.insert($0).inserted }.map(Phrase.init)
            .sorted { ($0.units.count, $0.units.joined().count) > ($1.units.count, $1.units.joined().count) }
    }
}
