import Testing
@testable import AllInOneIMECore

/// Whether a request points at what is in front (`FrontPointer`): every shipped interface language's words and English,
/// whole words where the language spaces them, and the phrases that point at nothing left out.
struct FrontPointerTests {
    @Test(arguments: [
        // Simplified Chinese
        "这个怎么回", "总结这个", "上面说的是什么意思", "他说的对吗", "帮我回对方", "翻译这段", "以上",
        // Traditional Chinese
        "這個怎麼回", "總結這篇", "她說的是什麼",
        // Japanese
        "これを要約して", "上記を翻訳", "この内容を説明して",
        // Korean
        "이거 요약해줘", "이것을 번역해", "위의 내용 정리",
        // German
        "fasse diese Nachricht zusammen", "was steht oben", "erkläre das hier",
        // Spanish
        "resume esto", "traduce lo de arriba", "qué significa eso",
        // French
        "résume ceci", "traduis ça", "explique cette page",
        // Portuguese
        "resuma isto", "traduza isso", "o que está acima",
        // English
        "summarize this", "What does the above mean?", "translate this page", "reply to what she said", "THIS",
    ])
    func pointsInEveryLanguage(_ text: String) {
        #expect(FrontPointer.points(at: text), "\(text)")
    }

    @Test(arguments: [
        "今天天气怎么样", "what's the weather today", "thistle", "thesis", "aboveground", "breathis",
        "这个月的报告", "這個星期六", "this morning I ran", "above all, be kind", "一百以上的数",
        "このまま送って", "それから行く", "こちらこそ", "ce soir", "estación", "isotope", "obendrein", "",
    ])
    func pointsNotElsewhere(_ text: String) {
        #expect(!FrontPointer.points(at: text), "\(text)")
    }

    @Test func aWordInsideAnotherWordIsNoPointerButThePointerBesideItIs() {
        #expect(!FrontPointer.points(at: "a thistle"))
        #expect(FrontPointer.points(at: "a thistle, this one"))
        #expect(FrontPointer.points(at: "(this)"))
        #expect(!FrontPointer.points(at: "이번 주"))  // 이 alone is no pointer
    }

    @Test(arguments: [("这个", true), ("这个吧", true), ("上面的", true), ("this", true), ("this page", true), ("This?", true),
                      ("ça", true), ("这个怎么回，委婉一点", false), ("summarize this", false), ("总结这个", false),
                      ("今天天气", false), ("", false)])
    func onlyThePointer(_ text: String, _ only: Bool) {
        #expect(FrontPointer.isOnlyPointer(text) == only, "\(text)")
    }
}
