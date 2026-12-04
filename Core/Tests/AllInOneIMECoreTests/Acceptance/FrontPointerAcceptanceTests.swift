import Testing
@testable import AllInOneIMECore

// Acceptance tests for "front context for @" (0.7.7): the pointing rule alone (`FrontPointer.points(at:)`, the pure Core
// function the spec names), point 9 as Revision 2 revised it and Revision 4's limits, written from the spec by a separate
// agent (AGENTS.md rule 11). The review's "Points" and "Doesn't point" lists aren't in the spec; its examples are
// (marked "spec"), and the rest are this agent's, a case per language on each side of each part of the rule:
//  R1 content: a colon, a line break, a quote mark, a URL or an email address: false.
//  R2 length: more than 6 words or 15 Chinese/Japanese characters for a bare demonstrative (the last word, a closed
//     frame); more than 12 words or 30 characters for a demonstrative before a front noun or a place pointer (Revision 4).
//  R3 position: a place pointer anywhere; a demonstrative only as the last word, before a front noun, in a closed frame,
//     or, for @translate/@improve (`converts`), before "into <language>". "That" and its like (eso, isso, cela, das) only
//     before a front noun or in a closed frame, never as the last word (Revision 3).
//  A pointer that ends the text in a script with spaces counts only after a non-letter, or at the action key (`final`).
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

    /// R2 for a bare demonstrative: 6 words / 15 Chinese characters point, one more doesn't.
    @Test func point09_bareDemonstrativeLengthLimit() throws {
        let six = "what do you think about this"
        let seven = "what do you really think about this"
        let fifteen = "你觉得我们明天应该怎么回复这个"
        let sixteen = "那你觉得我们明天应该怎么回复这个"
        // The cases' own premise.
        try #require(six.split(separator: " ").count == 6 && seven.split(separator: " ").count == 7)
        try #require(fifteen.count == 15 && sixteen.count == 16)
        #expect(FrontPointer.points(at: six), "6 words")
        #expect(!FrontPointer.points(at: seven), "7 words")
        #expect(FrontPointer.points(at: fifteen), "15 characters")
        #expect(!FrontPointer.points(at: sixteen), "16 characters")
        Self.expectNotPoints([
            ("en", ["can you tell me what you think about this"]),
            ("zh-Hans", ["我想知道你觉得我明天早上应该怎么回复这个"]),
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
}
