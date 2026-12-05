import Testing
@testable import AllInOneIMECore

// Acceptance tests for "front context for @" (0.7.7): the pointing rule alone (`FrontPointer.points(at:)`, the pure Core
// function the spec names), point 9 as Revisions 2, 5 and 6 revised it and Revision 4's limits, written from the spec by a
// separate agent (AGENTS.md rule 11). The reviews' lists and their sections D(a) and D(b) aren't in the spec; its examples
// are (marked "spec"), and the rest are this agent's, a case per language on each side of each part of the rule:
//  R1 content: a colon, a line break, a quote mark, a URL or an email address: false.
//  R2 length: more than 6 words or 15 Chinese/Japanese characters for a bare demonstrative (the last word, a closed
//     frame); more than 12 words or 30 characters for a demonstrative before a front noun or a place pointer (Revision 4).
//  R3 position: a place pointer anywhere; a demonstrative only as the last word, before a front noun, in a closed frame,
//     or, for @translate/@improve (`converts`), before "into <language>". "That" and its like (eso, isso, cela, das) only
//     before a front noun or in a closed frame, never as the last word (Revision 3).
//  A pointer that ends the text in a script with spaces counts only after a non-letter, or at the action key (`final`).
// Revision 5: for @translate/@improve (`converts`) only the whole request [把/将] + one pointer (+ 的/说的/发的), then
// nothing, "into/to/翻成/译成/成 <language>", or a separator and an instruction; no frame, no "这是什么". A location word
// (above, 上面, 以上, 上の, 위에, oben, arriba, au-dessus, acima, das hier) only where it stands for what is above (read
// narrowly: the spec's "总结上面", "the message above", and the like: after a request verb, beside a front noun), never
// as a place in a sentence ("书在桌子上面", "above 30 degrees") nor 以上 after a number, measure word or time unit; a
// document-only place (上述, 上文, the above, ci-dessus, 他说的 and its kin) anywhere. A Korean front noun of one syllable
// only whole or before a particle.
// Revision 6: a bare demonstrative as the last word points only as the whole request, right after a request verb (一下,
// "me", "for me" between) or in a closed frame (point 25); for `converts`, after the separator only an instruction
// counts (point 26). Points 25 and 26 through a field are in FrontContextRevision6AcceptanceTests.swift.
// Read narrowly: "at the action key" is `final: true` (the default); while typing, `final: false`. Word counts are words
// apart by spaces; Chinese counts are characters, the cases written without punctuation so that the count is plain.

@Suite
struct FrontPointerAcceptanceTests {
    typealias Cases = [(language: String, texts: [String])]

    static func expectPoints(_ cases: Cases, final: Bool = true, converts: Bool = false,
                             sourceLocation: SourceLocation = #_sourceLocation) {
        for (language, texts) in cases {
            for text in texts {
                #expect(FrontPointer.points(at: text, final: final, converts: converts),
                        "\(language): \(text.debugDescription) doesn't point", sourceLocation: sourceLocation)
            }
        }
    }

    static func expectNotPoints(_ cases: Cases, final: Bool = true, converts: Bool = false,
                                sourceLocation: SourceLocation = #_sourceLocation) {
        for (language, texts) in cases {
            for text in texts {
                #expect(!FrontPointer.points(at: text, final: final, converts: converts),
                        "\(language): \(text.debugDescription) points", sourceLocation: sourceLocation)
            }
        }
    }

    // MARK: - 9. Points: every shipped interface language and English

    /// Requests that point as users type them: the spec's own, a demonstrative as the last word, before a front noun or in
    /// a closed frame, a place pointer.
    static let pointing: Cases = [
        ("spec", ["这个", "上面", "他说的", "this", "above", "this page", "这个怎么回", "总结这个", "这个怎么回，委婉一点",
                  "summarize this", "what does this page say about revenue", "这封邮件"]),
        ("en", ["Summarize these", "How should I reply to this?", "Explain this.", "what does this mean",
                "what does this page say", "translate the above", "reply to that message", "summarize that page",
                "is what he said true"]),
        ("zh-Hans", ["上面说的是什么意思", "他说的对吗", "总结他说的", "翻译这段", "这是什么", "回复这封邮件"]),
        ("zh-Hant", ["總結這個", "這個怎麼回", "上面說的是什麼意思", "總結他說的", "翻譯這段", "回覆這封郵件"]),
        ("ja", ["これ", "これを要約して", "この内容を翻訳して", "上記を要約して", "これにどう返信する？", "このメールに返信して"]),
        ("ko", ["이거", "이거 요약해줘", "이것을 번역해 주세요", "이 메시지에 답장해줘", "위의 내용을 요약해줘"]),
        ("de", ["Übersetze dies", "Fasse das hier zusammen", "Übersetze diese Nachricht", "Was bedeutet dieser Text?",
                "Fasse den Text oben zusammen"]),
        ("es", ["Resume esto", "Traduce este mensaje", "¿Qué significa eso?", "Resume lo de arriba", "Resume este texto"]),
        ("fr", ["Résume ceci", "Résume ça", "Traduis ce message", "Que veut dire cela ?", "Résume le texte ci-dessus",
                "Résume cet article"]),
        ("pt-BR", ["Resuma isto", "Traduza esta mensagem", "O que significa isso?", "Resuma o texto acima", "Resuma este texto"]),
    ]

    @Test func point09_pointsInEveryShippedLanguageAndEnglish() {
        Self.expectPoints(Self.pointing)
    }

    /// Revision 3: "this"/"these" and their like (esto, isto, ceci/ça, dies/dieses, 这个, これ, 이거) still point as the
    /// last word.
    @Test func point09_thisAndItsLikePointAsTheLastWord() {
        Self.expectPoints([
            ("en", ["translate this", "summarize these"]), ("es", ["Traduce esto"]), ("pt-BR", ["Traduza isto"]),
            ("fr", ["Traduis ceci", "Traduis ça"]), ("de", ["Übersetze dies", "Übersetze dieses"]),
            ("zh-Hans", ["翻译这个"]), ("ja", ["翻訳して、これ"]), ("ko", ["번역해줘 이거"]),
        ])
    }

    // MARK: - 9. Doesn't point

    /// The same letters inside other words, where the language writes words apart: no pointer.
    @Test func point09_sameLettersInsideOtherWordsDoNotPoint() {
        Self.expectNotPoints([
            ("spec", ["thistle", "今天天气怎么样"]),
            ("en", ["a thistle in the garden", "the theses were long", "aboveboard deal", "what's the weather today",
                    "translate hello world"]),
            ("zh-Hans", ["帮我写一封邮件"]),
            ("ko", ["위험한 곳이야"]),
            ("de", ["Diesel ist teuer", "obendrein kam er zu spät"]),
            ("es", ["Estoy cansado", "el resto del día", "un queso y un peso"]),
            ("fr", ["une recette de cuisine", "la cassette est vieille", "une cigarette"]),
            ("pt-BR", ["já tinha visto", "uma história longa", "o compromisso"]),
        ])
    }

    /// R1: what has a colon, a line break, a quote mark, a link or an email address is text to work on, pointer or not.
    @Test func point09_contentNeverPoints() {
        Self.expectNotPoints([
            ("spec", ["improve this sentence: I has a apple"]),
            ("en", ["summarize this: the meeting moved to noon", "summarize this\nthe meeting moved to noon",
                    "what does \"this\" mean", "summarize this https://example.com/a", "summarize this for bob@example.com"]),
            ("zh-Hans", ["翻译这个：你好世界", "总结这个\n会议改到中午", "这个“好”是什么意思", "总结这个 https://example.com/a",
                         "把这个发给 bob@example.com"]),
            ("ja", ["これを翻訳して：こんにちは"]),
            ("es", ["Traduce esto: buenos días"]),
            ("fr", ["Traduis ceci : bonjour"]),
            ("de", ["Übersetze dies: guten Morgen"]),
        ])
    }

    /// R2 for a bare demonstrative: 6 words / 15 Chinese characters point, one more doesn't. Revised (Revision 6): a bare
    /// demonstrative as the last word points only as the whole request, right after a request verb or in a closed frame,
    /// so the limits are checked with requests that point ("summarize this", "总结一下这个"); "what do you think about
    /// this" no longer points, whatever its length. The words are ones normalising can't drop (as it may "please").
    @Test func point09_bareDemonstrativeLengthLimit() throws {
        let six = "quickly and very carefully summarize this"
        let seven = "quickly but also very carefully summarize this"
        let fifteen = "你现在立刻帮我好好总结一下这个"
        let sixteen = "请你现在立刻帮我好好总结一下这个"
        // The cases' own premise.
        try #require(six.split(separator: " ").count == 6 && seven.split(separator: " ").count == 7)
        try #require(fifteen.count == 15 && sixteen.count == 16)
        #expect(FrontPointer.points(at: six), "6 words")
        #expect(!FrontPointer.points(at: seven), "7 words")
        #expect(FrontPointer.points(at: fifteen), "15 characters")
        #expect(!FrontPointer.points(at: sixteen), "16 characters")
        Self.expectNotPoints([
            ("spec", ["what do you think about this"]),
            ("en", ["quickly but also very carefully and thoroughly summarize this"]),
            ("zh-Hans", ["我想请你现在立刻帮我好好总结一下这个"]),
        ])
    }

    /// R3: a demonstrative that isn't the last word, before no front noun and in no frame, is a sentence about something
    /// else ("this weekend", "this is a good plan"); "that" and its like never point as the last word (Revision 3).
    @Test func point09_demonstrativeOutOfPointingPositionDoesNotPoint() {
        Self.expectNotPoints([
            ("spec", ["please improve this sentence", "I know that"]),
            ("en", ["this is a great idea", "I like this idea a lot", "this weekend we go hiking"]),
            ("zh-Hans", ["这个周末我们去哪里玩", "这个月的账单在哪里"]),
            ("zh-Hant", ["這個週末我們去哪裡玩", "這個月的帳單在哪裡"]),
            ("ja", ["これから行きます", "この前の会議はどうだった"]),
            ("ko", ["이거 정말 맛있다"]),
            ("de", ["Dies ist ein guter Plan", "Ich weiß das"]),
            ("es", ["Esto es un buen plan", "Yo sé eso"]),
            ("fr", ["Ceci est un bon plan", "Je sais cela"]),
            ("pt-BR", ["Isto é um bom plano", "Eu sei isso"]),
        ])
    }

    /// R3 for @translate and @improve: a demonstrative before "into <language>" points (the spec's "this page into
    /// Japanese", "上面的，翻成日语", and a bare "this" / "这个" before one); before "into" something that is no language
    /// it is a sentence to work on.
    @Test func point09_translateAndImproveIntoALanguage() {
        Self.expectPoints([
            ("spec", ["this page into Japanese", "上面的，翻成日语"]),
            ("en", ["this into Japanese", "this into French"]),
            ("zh-Hans", ["这个翻成日语", "这个翻译成英文"]),
        ], converts: true)
        Self.expectNotPoints([("en", ["turn this into a poem"])], converts: true)
    }

    /// A pointer that ends the text in a script with spaces counts only after a non-letter, or at the action key: "esto"
    /// may be "estoy" on the way, "this" "thistle". Chinese and Japanese, which write no spaces, count at once.
    @Test func point09_aPointerThatEndsTheTextCountsAfterANonLetterOrAtTheActionKey() {
        Self.expectNotPoints([
            ("spec", ["esto", "summarize this", "estoy cansado"]),
            ("en", ["translate this"]), ("es", ["Resume esto"]), ("fr", ["Résume ceci"]),
        ], final: false)
        Self.expectPoints([
            ("en", ["How should I reply to this?", "Explain this."]),
            ("es", ["¿Qué significa esto?"]),
        ], final: false)
        Self.expectPoints([("spec", ["esto", "summarize this"]), ("en", ["translate this"]), ("es", ["Resume esto"])])
        Self.expectPoints([("zh-Hans", ["总结这个", "这个怎么回"]), ("ja", ["これを要約して"])], final: false)
    }

    // MARK: - Revision 4: the length limit by pointer kind

    /// A demonstrative with a front noun ("this page", "这封邮件") or a place pointer ("above", "上面"): 12 words / 30
    /// characters point, one more doesn't. The spec's own: "what does this page say about revenue" (7 words) points.
    @Test func revision4_frontNounOrPlacePointerTwelveWordsThirtyCharacters() throws {
        let words: [(text: String, count: Int, points: Bool)] = [
            ("what does this page say about revenue", 7, true),
            ("what do you think i should say about this page", 10, true),
            ("tell me in a few words what this page says about revenue", 12, true),
            ("tell me in a few short words what this page says about revenue", 13, false),
            ("now sum up in a few words what the message above says", 12, true),
            ("now sum up in a few short words what the message above says", 13, false),
        ]
        let characters: [(text: String, count: Int, points: Bool)] = [
            ("我想知道你觉得我明天早上应该怎么回复这封邮件", 22, true),
            ("我想知道你觉得我明天早上见到老板之前应该怎么认真回复这封邮件", 30, true),
            ("我想知道你觉得我明天早上见到老板之前应该怎么认真地回复这封邮件", 31, false),
            ("你再看看上面写的东西到底是什么意思我觉得我们明天应该好好讨论", 30, true),
            ("你仔细看看上面写的东西到底是什么意思我觉得我们明天应该好好讨论", 31, false),
        ]
        for (text, count, points) in words {
            try #require(text.split(separator: " ").count == count, "premise: \(text)")
            #expect(FrontPointer.points(at: text) == points, "\(count) words: \(text.debugDescription)")
        }
        for (text, count, points) in characters {
            try #require(text.count == count, "premise: \(text)")
            #expect(FrontPointer.points(at: text) == points, "\(count) characters: \(text.debugDescription)")
        }
    }

    /// The same request on both sides of the bare limit: with a bare demonstrative it is too long, with a front noun it
    /// points (English 9 and 10 words; Chinese 20 and 22 characters).
    @Test func revision4_theFrontNounRaisesTheLimitOfTheSameRequest() {
        #expect(!FrontPointer.points(at: "what do you think i should say about this"))
        #expect(FrontPointer.points(at: "what do you think i should say about this page"))
        #expect(!FrontPointer.points(at: "我想知道你觉得我明天早上应该怎么回复这个"))
        #expect(FrontPointer.points(at: "我想知道你觉得我明天早上应该怎么回复这封邮件"))
    }

    // MARK: - Revision 5: @translate and @improve point only by the converts rule

    /// Point 19's and 20's requests, the rule alone: for `converts` only the pointer alone (把, 的), "into <language>"
    /// or a separator and an instruction point; a frame, a sentence with a pointer in it, or "这是什么" don't.
    @Test func revision5_translateAndImprovePointOnlyByTheConvertsRule() {
        Self.expectPoints([
            ("spec", ["这个", "this page into Japanese", "上面的，翻成日语", "把这个翻成日语"]),
            ("zh-Hans", ["上面的", "将这个翻成英文", "把这个译成日语", "这个，正式一点", "把上面的翻成英文", "他说的",
                         "把他说的翻成日语"]),
            ("zh-Hant", ["這個", "把這個翻成日語"]),
            ("en", ["this", "this page", "this into Japanese", "this to Japanese", "this, more formal"]),
        ], converts: true)
        Self.expectNotPoints([
            ("spec", ["这个怎么卖", "我很喜欢这个", "I love this", "This page is under construction", "what does this mean",
                      "这是什么"]),
            ("zh-Hans", ["这个是什么意思", "我觉得这个不错", "这个怎么回"]),
            ("en", ["summarize this", "turn this into a poem", "how much is this"]),
        ], converts: true)
    }

    /// The same frames still point for the other commands (@question, One @'s Ask AI): only @translate and @improve read
    /// them as a sentence to work on.
    @Test func revision5_framesStillPointForOtherCommands() {
        Self.expectPoints([("spec", ["这个怎么卖", "what does this mean", "这是什么"])])
    }

    // MARK: - Revision 5: location words only where they stand for what is above

    /// "总结上面", "summarize the message above" (the spec's) and their like point, for every command.
    @Test func revision5_locationWordsPointWhereTheyStandForWhatIsAbove() {
        Self.expectPoints([
            ("spec", ["总结上面", "summarize the message above"]),
            ("zh-Hans", ["总结以上内容", "回复上边的消息"]),
            ("ja", ["上の内容を要約して"]),
        ])
    }

    /// A location word that says where a thing is, and 以上 after a number, a measure word or a time unit, never point,
    /// whatever the command.
    @Test func revision5_locationWordsAsAPlaceInASentenceDoNotPoint() {
        let cases: Cases = [
            ("spec", ["书在桌子上面", "the temperature is above 30 degrees", "需要三个月以上"]),
            ("zh-Hans", ["钥匙在抽屉上面", "温度在30度以上", "我要三个以上", "等了两个小时以上"]),
            ("en", ["the cat sleeps above the door"]),
            ("ja", ["机の上のペンを取って"]),
            ("ko", ["책상 위에 펜이 있어"]),
            ("de", ["Die Katze schläft oben auf dem Schrank", "Das hier ist mein Haus"]),
            ("es", ["El gato duerme arriba del armario"]),
            ("fr", ["Le chat dort au-dessus de la porte"]),
            ("pt-BR", ["O gato dorme acima da porta"]),
        ]
        Self.expectNotPoints(cases)
        Self.expectNotPoints(cases, converts: true)
    }

    /// A place that names only what is above in a document or a conversation points anywhere in the request.
    @Test func revision5_documentOnlyPlacesPointAnywhere() {
        Self.expectPoints([
            ("zh-Hans", ["上述方案不可行", "上文提到的方案不行"]),
            ("en", ["the above makes no sense"]),
            ("ja", ["上記の件は了解です"]),
            ("fr", ["Tout le texte ci-dessus est faux"]),
        ])
    }

    // MARK: - Revision 5: 他说的 and its kin

    /// "他说的" and its kin (她/他们/对方 + 说的/发的/写的, Traditional forms) point wherever they stand: the whole request,
    /// after a request verb, at the start, inside; the 的 that belongs to the pointer isn't stripped as a particle.
    @Test func revision5_heSaidAndItsKinPointWhereverTheyStand() {
        let cases: Cases = [
            ("spec", ["他说的", "总结他说的"]),
            ("zh-Hans", ["她发的", "他们写的", "对方说的", "翻译她发的", "总结一下他们说的吧", "他说的我不太同意",
                         "我觉得对方写的有道理", "她发的是什么意思"]),
            ("zh-Hant", ["他說的", "總結對方發的", "她寫的對嗎", "他們說的是什麼意思"]),
        ]
        Self.expectPoints(cases)
        Self.expectPoints(cases, final: false)
        Self.expectPoints([("zh-Hans", ["他说的", "对方发的", "把她说的翻成英文"]), ("zh-Hant", ["對方說的"])], converts: true)
    }

    // MARK: - Revision 5: a Korean front noun of one syllable

    /// "글" (a post, a text) points whole or before a particle; as the start of another word (글씨체, 글로벌) it is no
    /// front noun, and the adjective 이 before it points at nothing.
    @Test func revision5_koreanOneSyllableFrontNounsMatchWholeOrBeforeAParticle() {
        Self.expectPoints([("ko", ["이 글 요약해줘", "이 글을 요약해줘"])])
        Self.expectNotPoints([("ko", ["이 글씨체 정말 예쁘다", "이 글로벌 기업에 지원했어"])])
    }

    // MARK: - 25. A bare demonstrative as the last word: alone, after a request verb, or in a closed frame

    /// Revision 6, the rule alone: "this" / "这个" as the last word points when it is the whole request, when a request
    /// verb stands right before it (一下, "me" between; the verbs Revision 6 adds: check, review, fix, rewrite, proofread,
    /// read, 检查, 看看, 改, 读), or in a closed frame ("what is this", "what's this", 这是什么); after any other word it is
    /// a sentence about something ("I love this").
    @Test func point25_aBareDemonstrativePointsAloneAfterARequestVerbOrInAFrame() {
        Self.expectPoints([
            ("spec", ["总结一下这个", "explain this to me", "what is this", "what's this", "这是什么", "this", "这个"]),
            ("en", ["check this", "review this", "fix this", "rewrite this", "proofread this", "read this", "read me this"]),
            ("zh-Hans", ["检查这个", "看看这个", "改一下这个", "读一下这个", "翻译一下这个"]),
        ])
        Self.expectNotPoints([
            ("spec", ["I love this", "我很喜欢这个", "I need this", "what do you think about this"]),
            ("en", ["I want this", "we all agree on this"]),
            ("zh-Hans", ["我想要这个", "我们都同意这个"]),
            ("es", ["Me encanta esto"]),
            ("pt-BR", ["Eu adoro isto"]),
        ])
    }

    // MARK: - 26. @translate and @improve: after the separator only an instruction counts

    /// Revision 6 (review 3, finding 5), the rule alone for `converts`: after "这个，" an instruction (a style word, an
    /// into-verb or a language) makes the window the text worked on; an opinion is a sentence to translate.
    @Test func point26_afterTheSeparatorOnlyAnInstructionCounts() {
        Self.expectPoints([
            ("spec", ["这个，正式一点"]),
            ("zh-Hans", ["这个，翻成日语"]),
            ("en", ["this, more formal"]),
        ], converts: true)
        Self.expectNotPoints([
            ("spec", ["这个，我觉得不行"]),
            ("zh-Hans", ["这个，他明天来"]),
            ("en", ["this, I disagree"]),
        ], converts: true)
    }
}
