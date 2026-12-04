import Testing
@testable import AllInOneIMECore

/// Whether a request points at what is in front (`FrontPointer`): the review's rule (0.7.7, revision 2). A pointer word
/// alone isn't enough: it has to stand where it points, in a short request that isn't itself a text to work on.
struct FrontPointerTests {
    /// The review's "Points" list, and more of each language.
    @Test(arguments: [
        "这个怎么回", "总结这个", "summarize this", "translate this", "summarize this page", "what does this mean?",
        "上面说的是什么意思", "把这个翻成英文", "これを要約して", "이거 요약해줘", "résume ça", "fasse das hier zusammen",
        // Simplified and Traditional Chinese
        "他说的对吗", "翻译这段", "这是什么", "这个是什么意思", "这条消息怎么回", "總結這個", "這個怎麼回", "她說的是什麼", "以上",
        "总结一下这个吧？",
        // Japanese
        "上記を翻訳", "この内容を説明して", "これは何", "これってどういう意味", "これにどう返信する？", "これを英語に翻訳して",
        // Korean
        "이것을 번역해 주세요", "이 메시지에 답장해줘", "위 내용 요약해줘", "이게 뭐야",
        // German, Spanish, French, Portuguese
        "Übersetze diese Nachricht", "Was bedeutet das?", "Resume esto", "Traduce este mensaje",
        "Resume este texto", "¿Qué significa eso?", "Traduis ce message", "Résume cet article", "ça veut dire quoi",
        "Résume le texte ci-dessus", "Resuma isto", "Traduza esta mensagem", "Resuma o texto acima",
        // English
        "please summarize this for me", "what does that say", "translate these files", "What does the above mean?",
        "reply to what she said", "THIS",
    ])
    func points(_ text: String) {
        #expect(FrontPointer.points(at: text), "\(text)")
    }

    /// The review's "Doesn't point" list, and the same letters inside other words.
    @Test(arguments: [
        // R1: a text to work on
        "improve this sentence: I has a apple", "translate this to French: hello", "summarize \"this\"", "这个\n那个",
        "send this to jane@example.com", "summarize this www.example.com", "summarize this example.com/page",
        // R2: too long
        "I think this is a good idea", "请帮我把这个很长很长的句子改得更加通顺一些好吗",
        // R3: not where it points
        "please improve this sentence", "这个方案我觉得可以", "这个月的报告", "この文を英語にして", "ça va bien", "isso é ótimo",
        "diese Idee ist gut", "estoy cansado", "summarize this, briefly", "这个翻译不对", "それはどうかな", "이번 주",
        // Not a pointer at all
        "今天天气怎么样", "what's the weather today", "thistle", "thesis", "aboveground", "breathis", "這個星期六",
        "this morning I ran", "above all, be kind", "一百以上的数", "このまま送って", "それから行く", "ce soir", "estación",
        "isotope", "obendrein", "帮我回对方", "",
    ])
    func pointsNot(_ text: String) {
        #expect(!FrontPointer.points(at: text), "\(text)")
    }

    /// R2 by the pointer's kind: a bare demonstrative (the last word, a closed frame) points in at most 6 words or 15
    /// Chinese characters; one before a front noun, or a place, in at most 12 words or 30 characters. Each limit from
    /// both sides; R1 still wins.
    @Test(arguments: [
        // A bare demonstrative
        ("can you quickly summarize all this", true), ("can you quickly summarize all of this", false),
        ("what does this mean in short", true), ("what does this mean in plain words", false),
        ("你能不能现在帮我把这个翻成英文", true), ("你能不能现在就帮我把这个翻成英文", false),
        ("I think this is a good idea", false), ("please improve this sentence", false),
        // A demonstrative before a front noun
        ("what does this page say about revenue", true),
        ("what does this page say about our revenue and costs last quarter", true),
        ("what does this page say about our revenue and costs for last quarter", false),
        ("你帮我仔细看看这封邮件里说的下周开会的时间和地点到底是哪一天", true),
        ("你帮我仔细地看看这封邮件里说的下周开会的时间和地点到底是哪一天", false),
        // A place
        ("could you tell me briefly what the above is really all about", true),
        ("could you tell me very briefly what the above is really all about", false),
        ("我觉得上文说的方案还不错但是预算那部分还需要我再仔细地想一想", true),
        ("我觉得上文说的方案还不错但是预算那部分还需要我们再仔细地想一想", false),
        // R1 first
        ("what does this page say about revenue: briefly", false), ("上面说的方案：还需要再想一想", false),
    ])
    func lengthDependsOnThePointer(_ text: String, _ points: Bool) {
        #expect(FrontPointer.points(at: text) == points, "\(text)")
    }

    /// For `@translate` and `@improve`, "this" with an instruction is a bare demonstrative: 6 words at most.
    @Test func intoALanguageKeepsTheBareLimit() {
        #expect(FrontPointer.points(at: "this, make it more formal", converts: true))
        #expect(!FrontPointer.points(at: "this, make it a bit more formal", converts: true))
    }

    /// "That" and its like (revision 3): never as the last word ("I know that" is a sentence), nor before "into
    /// <language>"; before a front noun or in a closed frame, as "this" and its like.
    @Test(arguments: ["I know that", "that", "eso", "isso", "cela", "das", "それ", "그거", "Fasse das", "Resume eso",
                      "Traduza isso", "Résume cela", "translate that into Japanese"])
    func farWordsDoNotPointAsTheLastWord(_ text: String) {
        #expect(!FrontPointer.points(at: text, converts: true), "\(text)")
    }

    /// ... and where they do point: a frame of their language, a front noun; the near ones as before.
    @Test(arguments: ["what does that mean", "what does that say", "translate that page", "Was bedeutet das?",
                      "Fasse das zusammen", "¿Qué significa eso?", "O que significa isso?",
                      "Que veut dire cela ?", "cela veut dire quoi", "それを要約して", "그거 요약해줘", "summarize this",
                      "Resume esto", "Résume ceci", "Résume ça", "Fasse dies zusammen", "これ", "이거"])
    func farWordsPointInAFrameOrBeforeAFrontNoun(_ text: String) {
        #expect(FrontPointer.points(at: text), "\(text)")
    }

    /// While the text is typed, a spaced word at its end may still become another: it points once something but a
    /// letter or a space follows it, or at the action key (`final`).
    @Test func aWordStillBeingTypedPointsOnlyOnceItEnds() {
        for text in ["summarize this", "summarize this ", "esto", "translate the above", "summarize this page",
                     "please improve this", "summarize this please", "이거"] {
            #expect(!FrontPointer.points(at: text, final: false), "\(text)")
            #expect(FrontPointer.points(at: text, final: true), "\(text)")
        }
        for text in ["summarize this?", "summarize this.", "what does this page s", "总结这个", "これを要約して", "이거 요약해"] {
            #expect(FrontPointer.points(at: text, final: false), "\(text)")
        }
        // "estoy", "thistle", "this sentence": what the word became doesn't point.
        for text in ["estoy", "thistle", "please improve this sentence"] {
            #expect(!FrontPointer.points(at: text, final: true), "\(text)")
        }
    }

    /// `@translate` and `@improve`: "this into <language>" points too; elsewhere it is a text.
    @Test func intoALanguagePointsForTheWritingCommands() {
        for text in ["this into Japanese", "this to French", "这个翻成日语", "这个译成英文"] {
            #expect(FrontPointer.points(at: text, converts: true), "\(text)")
            #expect(!FrontPointer.points(at: text), "\(text)")
        }
        #expect(!FrontPointer.points(at: "this to my friend", converts: true))
        #expect(!FrontPointer.points(at: "this into Japanese", final: false, converts: true))
    }

    @Test(arguments: [("这个", true), ("这个吧", true), ("上面的", true), ("this", true), ("this page", true), ("This?", true),
                      ("ça", true), ("这个怎么回，委婉一点", false), ("summarize this", false), ("总结这个", false),
                      ("今天天气", false), ("", false)])
    func onlyThePointer(_ text: String, _ only: Bool) {
        #expect(FrontPointer.isOnlyPointer(text) == only, "\(text)")
    }

    /// What is left for `@translate` and `@improve` once the pointer goes: the instruction.
    @Test(arguments: [("上面的，翻成日语", "翻成日语"), ("this page into Japanese", "into Japanese"), ("这个", ""),
                      ("把这个翻成英文", "翻成英文"), ("Please translate this page", "Please translate this page"),
                      ("上面说的，改正式一点", "改正式一点"), ("this page, more formal", "more formal"), ("他说的", ""),
                      ("今天天气", "今天天气"), ("这个怎么卖", "这个怎么卖")])
    func remainder(_ text: String, _ left: String) {
        #expect(FrontPointer.remainder(text) == left, "\(text) → \(FrontPointer.remainder(text))")
    }

    // MARK: - Revision 5

    /// `@translate` and `@improve` (the review's D(a)): only a request that is the pointer points, alone, with 的, into a
    /// language, or before a separator and an instruction.
    @Test(arguments: ["这个", "this", "上面的", "这封邮件", "this page into Japanese", "这个翻成日语", "把这个翻成日语",
                      "上面的，翻成日语", "this page, more formal", "他说的", "上面说的", "上面说的，改正式一点", "将这段译成英文",
                      "the above", "這個", "이거", "これ", "esto"])
    func convertsPointsOnlyAtThePointer(_ text: String) {
        #expect(FrontPointer.points(at: text, converts: true), "\(text)")
    }

    /// ... and what it doesn't take: a frame, 这是什么, a pointer inside a sentence: the sentence is the text to translate.
    @Test(arguments: ["这个怎么卖", "这是什么", "我很喜欢这个", "I love this", "这条消息已被撤回", "This page is under construction",
                      "what does this mean", "これください", "이게 뭐예요", "书在桌子上面", "translate this into Japanese",
                      "这个翻成日语吧好不好", "turn this into a poem", "that", "this into Japanese, more formal"])
    func convertsDoesNotPointInASentence(_ text: String) {
        #expect(!FrontPointer.points(at: text, converts: true), "\(text)")
    }

    /// Location words (the review's D(b)): where they stand for what is above.
    @Test(arguments: ["上面说的对吗", "总结上面", "translate the above", "summarize the message above", "上の内容を要約して",
                      "위의 내용 요약해줘", "上面", "上面的", "上面说的", "above", "以上", "总结以上", "总结一下上面", "上面的消息怎么回",
                      "上面这段什么意思", "把上面的翻成英文", "explain above", "texto acima", "mensaje de arriba",
                      "Nachricht oben", "le message au-dessus", "fasse das hier zusammen", "das hier"])
    func locationWordsPointWhereTheyStandForWhatIsAbove(_ text: String) {
        #expect(FrontPointer.points(at: text), "\(text)")
    }

    /// ... and where they say where a thing is, or "more than".
    @Test(arguments: ["书在桌子上面", "机の上の本", "책상 위에 있어요", "the temperature is above 30", "三个月以上", "需要三个月以上",
                      "18岁以上", "vivo arriba", "au-dessus de la table", "the temperature is above 30 degrees", "机の上の本はどこ",
                      "was steht oben", "猫在上面睡觉"])
    func locationWordsDoNotPointWhereTheySayWhereAThingIs(_ text: String) {
        #expect(!FrontPointer.points(at: text), "\(text)")
    }

    /// "他说的" and its kin point wherever they stand, whole too: the 的 is the pointer's, not a particle to drop.
    @Test(arguments: ["他说的", "总结他说的", "總結他說的", "翻译他说的", "她写的是什么意思", "对方发的"])
    func whatHeSaidPointsAnywhere(_ text: String) {
        #expect(FrontPointer.points(at: text), "\(text)")
    }

    /// Korean one-syllable front nouns (the review's #9): whole, or before a particle; not the start of another word.
    @Test func koreanOneSyllableNounsMatchWhole() {
        for text in ["이 글 요약해줘", "이 글을 요약해줘", "이 글의 내용"] { #expect(FrontPointer.points(at: text), "\(text)") }
        for text in ["이 글로벌 기업", "이 글자", "이 글씨 예쁘다"] { #expect(!FrontPointer.points(at: text), "\(text)") }
    }
}
