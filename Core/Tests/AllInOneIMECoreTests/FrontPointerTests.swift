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
        ("could you quickly just summarize this", true), ("could you very quickly just summarize this", false),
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
                     "please check this", "summarize this please", "이거"] {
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
                      ("今天天气", "今天天气"), ("这个怎么卖", "这个怎么卖"), ("这个，更正式一点", "更正式一点"),
                      ("this, make it shorter", "make it shorter")])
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

    // MARK: - Revision 6

    /// A bare demonstrative as the last word (the third review's tightest rule): the whole request, a request verb right
    /// before it (一下, "me" between; "to me" after), or a closed frame ("what is this").
    @Test(arguments: ["this", "这个", "これ", "이거", "summarize this", "总结一下这个", "translate this", "explain this to me",
                      "explain me this", "what should I answer to this", "respond to this", "check this", "review these", "proofread this", "检查一下这个", "改这个", "读这个",
                      "看看这个", "看一下这个", "what is this", "what's this?", "what are these", "這是什麼", "回这个",
                      "翻訳して、これ", "번역해줘 이거", "Traduce esto", "Übersetze dies", "Résume ça", "Resuma isto"])
    func aBareDemonstrativeAtTheEndPointsAfterARequestVerb(_ text: String) {
        #expect(FrontPointer.points(at: text), "\(text)")
    }

    /// ... and a sentence that ends with one doesn't.
    @Test(arguments: ["I love this", "我很喜欢这个", "I need this", "do you like this", "我需要这个", "你觉得这个", "我回这个",
                      "Me gusta esto", "J'aime ça", "Ich brauche dies", "Eu quero isto", "what do you think about this",
                      "send this to me"])
    func aSentenceEndingWithADemonstrativeDoesNotPoint(_ text: String) {
        #expect(!FrontPointer.points(at: text), "\(text)")
    }

    /// 以上 / "above" next to an amount with a unit is "more than"; a location word before a number, where a thing is
    /// (the third review's #2); a number of front nouns still points.
    @Test(arguments: [("怎么找出100MB以上的文件", false), ("100 MB以上的文件", false), ("list files above 2GB", false),
                      ("files above 2 GB", false), ("上面100", false), ("十五分钟以上", false), ("总结上面3条消息", true),
                      ("总结以上", true), ("总结一下以上", true), ("the message above", true)])
    func amountsBesideALocationWord(_ text: String, _ points: Bool) {
        #expect(FrontPointer.points(at: text) == points, "\(text)")
    }

    /// A number of messages with only its measure word is one of them too (the fourth review's F4); another unit after
    /// the number is still an amount.
    @Test(arguments: [("总结上面3条", true), ("翻译上面2封", true), ("总结上面3段，翻成日语", true), ("总结上面3天", false),
                      ("上面100", false), ("书在上面3米", false)])
    func aNumberOfMessagesByItsMeasureWord(_ text: String, _ points: Bool) {
        #expect(FrontPointer.points(at: text) == points, "\(text)")
    }

    /// The bare 回 is a request verb only first (the third review's #3): "我回上面了" is "I went back upstairs".
    @Test(arguments: [("我回上面了", false), ("回上面的", true), ("回复上面", true), ("回一下上面", true)])
    func theBareHuiOnlyFirst(_ text: String, _ points: Bool) {
        #expect(FrontPointer.points(at: text) == points, "\(text)")
    }

    /// "into <language>" for `@translate` and `@improve` in every interface language (the third review's #4): the window
    /// is translated, the rest is the instruction.
    @Test(arguments: [("これを英語に翻訳して", "英語に翻訳して"), ("これ英語にして", "英語にして"), ("これを英訳して", "英訳して"),
                      ("이거 영어로", "영어로"), ("이거 영어로 번역해줘", "영어로 번역해줘"), ("dies ins Englische", "ins Englische"),
                      ("dies auf Englisch", "auf Englisch"), ("esto al inglés", "al inglés"),
                      ("isto para o inglês", "para o inglês"), ("ceci en anglais", "en anglais")])
    func intoALanguageInEveryInterfaceLanguage(_ text: String, _ left: String) {
        #expect(FrontPointer.points(at: text, converts: true), "\(text)")
        #expect(FrontPointer.remainder(text) == left, "\(text) → \(FrontPointer.remainder(text))")
        #expect(!FrontPointer.points(at: text, final: false, converts: true) || !text.contains(" "), "\(text)")
    }

    /// ... and what is no language there is a sentence.
    @Test(arguments: ["dies ins Haus", "esto al revés", "ceci en retard", "이거 영어로 말해봐", "これを英語で書いて"])
    func intoSomethingElseIsASentence(_ text: String) {
        #expect(!FrontPointer.points(at: text, converts: true), "\(text)")
    }

    /// After the separator, only an instruction counts (the third review's #5): an into-verb or a language, a request
    /// verb, how it should read; anything else is the sentence to translate.
    @Test(arguments: [("这个，正式一点", true), ("上面的，翻成日语", true), ("这个，日语", true), ("这个，改得委婉些", true),
                      ("this page, more formal", true), ("this, into Japanese", true), ("이거, 영어로", true),
                      ("这个，我觉得不行", false), ("这个，你好", false), ("this, I think not", false), ("this, hello", false)])
    func onlyAnInstructionFollowsTheSeparator(_ text: String, _ points: Bool) {
        #expect(FrontPointer.points(at: text, converts: true) == points, "\(text)")
    }

    /// A word that also starts sentences (更, 用, make, keep, more, less, más, mais, plus) is an instruction only with the
    /// style or the language after it (the fourth review's F2): "这个，用不了" is the sentence to translate.
    @Test(arguments: [("这个，更正式一点", true), ("这个，更加简洁", true), ("这个，用英文", true), ("这个，用更口语的说法", true),
                      ("this, make it shorter", true), ("this, keep it short", true), ("this, less formal", true),
                      ("this, make it more formal", true), ("esto, más formal", true), ("ceci, plus court", true),
                      ("这个，用不了", false), ("这个，更好的办法是这样", false), ("this, make sure it works", false),
                      ("this, more to come", false), ("this, keep going", false), ("ceci, mais non", false),
                      ("esto, más tarde", false)])
    func aWordThatStartsSentencesInstructsOnlyWithAStyle(_ text: String, _ points: Bool) {
        #expect(FrontPointer.points(at: text, converts: true) == points, "\(text)")
    }

    // MARK: - The bare 下

    /// The bare 下 of speech works as 一下 does (the owner's "@ 总结下这个" went without the window): between a request verb
    /// and the pointer, or after the verb that ends the request; with 一下 or 下 after it a verb after a demonstrative or a
    /// place that starts the request asks too ("这个总结下"; "这个总结" is "this summary"). At the action key and while
    /// typed: nothing in them is a spaced word still being written.
    @Test(arguments: ["总结下这个", "看下这个", "帮我看下这个", "翻译下这个", "解释下上面", "翻译下上面", "把这个总结下", "这个总结下",
                      "这个总结一下", "總結下這個", "這個總結下", "总结一下这个邮件", "总结下这封邮件", "帮我总结下这个", "帮忙看下这个",
                      "麻烦总结下这个", "请总结下这个", "总结下这个吧", "总结下这个呗", "总结一下这个呗", "给我总结下这个", "改下这个",
                      "检查下这个", "回下这个", "总结下以上", "这个看下", "这个回一下", "上面翻译下", "上面总结一下"])
    func theBareXiaPointsAsYixiaDoes(_ text: String) {
        #expect(FrontPointer.points(at: text), "\(text)")
        #expect(FrontPointer.points(at: text, final: false), "\(text)")
    }

    /// ... and where 下 is a word of its own ("under", "place an order", "put down"), or a verb is a noun, as before.
    @Test(arguments: ["这个放在桌子下", "我想下这个单", "我想下这个", "下这个", "下面", "下面的", "总结下面", "放下这个", "写下这个",
                      "这个往下", "这个总结", "这个翻译不对", "这个总结了一下", "我回下这个", "我回一下这个"])
    func theBareXiaDoesNotPointWhereItIsAWord(_ text: String) {
        #expect(!FrontPointer.points(at: text), "\(text)")
    }

    /// Pinned as they are, so that a later decision shows: a verb alone, 下 or 一下 after it, points at nothing yet (the
    /// owner hasn't decided); "下这个文件" (download this file) points through "这个文件", as "下载这个文件" does, not
    /// through 下.
    @Test(arguments: [("总结下", false), ("总结一下", false), ("下这个文件", true), ("下载这个文件", true)])
    func pinnedUntilDecided(_ text: String, _ points: Bool) {
        #expect(FrontPointer.points(at: text) == points, "\(text)")
    }

    /// Japanese ちょっと and Korean 좀 ("a bit") between the demonstrative and the request, as 一下 in Chinese.
    @Test(arguments: [("これちょっと要約して", true), ("これをちょっと要約して", true), ("이거 좀 요약해줘", true),
                      ("이것 좀 번역해줘", true), ("이거 좀 설명해 주세요", true), ("これちょっと高い", false), ("이거 좀 이상해", false),
                      ("이거 좀", false)])
    func aBitInJapaneseAndKorean(_ text: String, _ points: Bool) {
        #expect(FrontPointer.points(at: text) == points, "\(text)")
        #expect(FrontPointer.points(at: text, final: false) == points, "\(text)")
    }

    // MARK: - Who does it, a helper, the verb in either order (the review of the bare 下)

    /// What the speaker (or someone else) will do is the user's own chat text, not a request: a subject right before the
    /// verb, 来, 先… or a helper between or not; the pointer first, 我 is no helper. "让我看下这个" is "let me look at
    /// this": a statement too.
    @Test(arguments: ["我看下这个", "我改下这个", "我总结下这个", "我检查下这个", "我看一下这个", "我来看下这个", "我先看下这个",
                      "让他看下这个", "他看下这个", "我们看下这个", "让我看下这个", "咱们看下这个", "她看下这个", "他们看下这个",
                      "让她看下这个", "我們看下這個", "讓他看下這個", "讓我看下這個", "我來看下這個", "她總結下這個", "咱們看下這個",
                      "我总结这个", "我检查一下这个", "我帮你看下这个", "我能看下这个吗", "他帮我看下这个", "我总结下上面",
                      "这个我看下", "这个我来改下", "这个我们看下", "这个他看下", "这个让我看下", "这个我总结下", "這個我看下"])
    func whatOneWillDoDoesNotPoint(_ text: String) {
        #expect(!FrontPointer.points(at: text), "\(text)")
        #expect(!FrontPointer.points(at: text, final: false), "\(text)")
    }

    /// ... and a request to the AI still points: the 我 of 帮我 or 给我 is whom it is for, 你 is the AI.
    @Test(arguments: ["帮我看下这个", "给我总结下这个", "麻烦看下这个", "请看下这个", "你看下这个", "你帮我看下这个", "能看下这个吗",
                      "可以总结下这个吗", "幫我看下這個", "麻烦你帮我看下这个", "你来看下这个", "帮我们看下这个", "总结下上面",
                      "跟我解释下这个"])
    func aRequestToTheAIStillPoints(_ text: String) {
        #expect(FrontPointer.points(at: text), "\(text)")
        #expect(FrontPointer.points(at: text, final: false), "\(text)")
    }

    /// The pointer first: one helper may stand between it and the verb (帮我, 给我, 帮忙, 麻烦, 你, 能, 可以, 请, 帮我们).
    @Test(arguments: ["这个帮我总结下", "这个你看一下", "这个能翻译下吗", "这个帮忙看下", "这个麻烦总结下", "这个可以解释下吗", "这个请看下",
                      "这个给我总结下", "这个帮我们看下", "這個幫我總結下", "這個麻煩看下", "這個請看下", "這個幫我們看下", "上面帮我总结下"])
    func aHelperBetweenThePointerAndTheVerb(_ text: String) {
        #expect(FrontPointer.points(at: text), "\(text)")
        #expect(FrontPointer.points(at: text, final: false), "\(text)")
    }

    /// A verb is found the same way before the pointer and after it: one that works one way works the other.
    @Test(arguments: [("这个修改下", "修改下这个"), ("这个处理下", "处理下这个"), ("这个润色下", "润色下这个"),
                      ("这个检查一下", "检查一下这个"), ("這個處理下", "處理下這個"), ("這個潤色下", "潤色下這個")])
    func aVerbWorksInEitherOrder(_ pointerFirst: String, _ verbFirst: String) {
        for text in [pointerFirst, verbFirst] {
            #expect(FrontPointer.points(at: text), "\(text)")
            #expect(FrontPointer.points(at: text, final: false), "\(text)")
        }
    }

    /// Korean: after the pronoun (좀 between or not) a request verb points only with an ending that asks, polite words
    /// after it or none; "this is a bit hard to explain" is a sentence.
    @Test(arguments: [("이거 좀 설명하기 어렵네", false), ("이거 좀 뭐랄까", false), ("이거 설명하기 어렵네", false),
                      ("이거 좀 요약해줘", true), ("이것 좀 번역해줘", true), ("이거 좀 설명해 주세요", true),
                      ("이거 좀 요약 부탁해", true), ("이거 요약 좀 해줘", true), ("이거 요약해줘", true), ("이게 뭐야", true)])
    func aKoreanRequestEndsAsOne(_ text: String, _ points: Bool) {
        #expect(FrontPointer.points(at: text) == points, "\(text)")
        #expect(FrontPointer.points(at: text, final: false) == points, "\(text)")
    }

    /// Pinned: 下 and a demonstrative that point at nothing together (a word, a time, a statement), at the action key and
    /// while typed.
    @Test(arguments: ["下这个决心", "记下这个", "留下这个", "接下这个", "看下这个月的", "这个下周", "这个看下来还行", "这个改下就好了",
                      "这个总结下来有三点", "就这个呗", "买这个呗", "这个放下", "这个写下", "这个总结了一下"])
    func notARequestWithXia(_ text: String) {
        #expect(!FrontPointer.points(at: text), "\(text)")
        #expect(!FrontPointer.points(at: text, final: false), "\(text)")
    }
}
