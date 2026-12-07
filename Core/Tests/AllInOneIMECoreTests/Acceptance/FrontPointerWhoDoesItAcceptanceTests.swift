import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for the addendum to "@ <request> points at the window in front" (0.7.7, the bare 下): who does it,
// a helper before the verb, two-character verbs, Korean request endings, written from the spec by a separate agent
// (AGENTS.md rule 11). The rule alone (`FrontPointer.points(at:final:converts:)`) is in
// `FrontPointerWhoDoesItAcceptanceTests`; two of its cases typed through the Chinese input, with
// FrontContextAcceptanceTests' stand-ins, in `FrontContextWhoDoesItAcceptanceTests`. The spec's examples are marked
// "spec"; the rest are this agent's, a case on each side of each part of the rule.
// Read narrowly:
//  - "Points" is `points(at:)` with `converts: false`, at the action key (`final: true`) and, by point 6, while typing
//    (`final: false`) too: every case of points 1 to 5 is checked both ways. "Does not point" holds for every `final`
//    and `converts`, as in FrontPointerXiaAcceptanceTests.
//  - "Traditional forms" (point 1): the same sentences in Traditional characters, 們, 來, 讓, 這個 for 们, 来, 让, 这个.
//    This agent reads points 2 to 4 the same way (one behaviour everywhere): a few of their cases in Traditional too.
//  - "The speaker (or someone else) will do it themselves" (point 1) covers 一下 as it covers 下 and no 下 at all: the
//    一下 forms are this agent's cases.
//  - "One helper" (point 3) is a word of the spec's list before the verb (帮我, 你, 能, 帮忙, 麻烦, 可以, 请); two helpers
//    aren't tested, since the spec says nothing of them.

@Suite
struct FrontPointerWhoDoesItAcceptanceTests {
    typealias Cases = FrontPointerAcceptanceTests.Cases

    /// Points at the action key and while typing (point 6).
    static func expectPoints(_ cases: Cases, sourceLocation: SourceLocation = #_sourceLocation) {
        for final in [true, false] {
            FrontPointerAcceptanceTests.expectPoints(cases.map { ("\($0.language), final: \(final)", $0.texts) },
                                                     final: final, sourceLocation: sourceLocation)
        }
    }

    /// Doesn't point, whatever `final` and `converts` are.
    static func expectNeverPoints(_ cases: Cases, sourceLocation: SourceLocation = #_sourceLocation) {
        FrontPointerXiaAcceptanceTests.expectNeverPoints(cases, sourceLocation: sourceLocation)
    }

    // MARK: - 1. What the speaker (or someone else) will do themselves does not point

    static let speakerDoesIt: Cases = [
        ("spec", ["我看下这个", "我来改下这个", "我先看下这个", "让他看下这个", "让我看下这个", "我们看下这个", "咱们看下这个"]),
        ("spec zh-Hant", ["我看下這個", "我來改下這個", "我先看下這個", "讓他看下這個", "讓我看下這個", "我們看下這個",
                          "咱們看下這個"]),
    ]

    @Test func point1_whatTheSpeakerOrSomeoneElseWillDoDoesNotPoint() {
        Self.expectNeverPoints(Self.speakerDoesIt)
    }

    /// With or without 下, and with 一下 (this agent's reading).
    static let speakerDoesItWithoutXia: Cases = [
        ("spec", ["我总结这个"]),
        ("spec zh-Hant", ["我總結這個"]),
        ("no 下", ["我看这个", "我来改这个", "让他总结这个", "我们翻译这个"]),
        ("一下", ["我看一下这个", "我来改一下这个", "让他看一下这个", "咱们总结一下这个"]),
        ("others", ["让她看下这个", "让他们看下这个", "我帮你看下这个"]),
    ]

    @Test func point1_withOrWithoutXia() {
        Self.expectNeverPoints(Self.speakerDoesItWithoutXia)
    }

    static let speakerDoesItWithAPlaceWord: Cases = [
        ("spec", ["我总结下上面"]),
        ("spec zh-Hant", ["我總結下上面"]),
        ("zh-Hans", ["我翻译下上面", "让他总结下以上", "我们看一下上面"]),
    ]

    @Test func point1_withAPlaceWord() {
        Self.expectNeverPoints(Self.speakerDoesItWithAPlaceWord)
    }

    static let speakerDoesItPointerFirst: Cases = [
        ("spec", ["这个我看下", "这个我来改下"]),
        ("spec zh-Hant", ["這個我看下", "這個我來改下"]),
        ("zh-Hans", ["这个我先看下", "这个让他看下", "这些我来翻译下", "上面我总结一下"]),
    ]

    @Test func point1_pointerFirst() {
        Self.expectNeverPoints(Self.speakerDoesItPointerFirst)
    }

    // MARK: - 2. Asking the AI still points

    static let askingTheAI: Cases = [
        ("spec", ["帮我看下这个", "给我总结下这个", "跟我解释下这个", "你帮我看下这个", "能看下这个吗", "可以总结下这个吗",
                  "请看下这个", "麻烦看下这个"]),
        ("zh-Hant", ["幫我看下這個", "給我總結下這個", "你幫我看下這個", "能看下這個嗎"]),
        ("zh-Hans", ["你看下这个", "帮我翻译一下这个", "能帮我看下这个吗", "可以帮我总结下这个吗"]),
    ]

    @Test func point2_askingTheAIStillPoints() {
        Self.expectPoints(Self.askingTheAI)
    }

    /// The same verb and pointer: 帮我 / 给我 asks the AI, 我 / 让我 says who does it.
    @Test func point2_theHelperDecidesNotThePointer() {
        let pairs: [(asks: String, says: String)] = [
            ("帮我看下这个", "我看下这个"), ("帮我看下这个", "让我看下这个"), ("给我总结下这个", "我总结下这个"),
            ("你帮我看下这个", "我们看下这个"), ("幫我看下這個", "讓我看下這個"),
        ]
        for final in [true, false] {
            for (asks, says) in pairs {
                #expect(FrontPointer.points(at: asks, final: final),
                        "\(asks.debugDescription) doesn't point (final: \(final))")
                #expect(!FrontPointer.points(at: says, final: final), "\(says.debugDescription) points (final: \(final))")
            }
        }
    }

    // MARK: - 3. The pointer or 上面 first: one helper may stand before the verb; with 我 between, no

    static let pointerFirstOneHelper: Cases = [
        ("spec", ["这个帮我总结下", "这个你看一下", "这个能翻译下吗", "这个帮忙看下", "这个麻烦总结下", "这个可以解释下吗",
                  "这个请看下", "上面帮我总结下"]),
        ("zh-Hant", ["這個幫我總結下", "這個你看一下", "這個能翻譯下嗎"]),
        ("zh-Hans", ["这些帮我翻译下", "以上帮我总结一下", "上面你看下", "这个帮我看一下吧"]),
    ]

    @Test func point3_thePointerFirstThenOneHelperPoints() {
        Self.expectPoints(Self.pointerFirstOneHelper)
    }

    static let pointerFirstWithWo: Cases = [
        ("spec", ["这个我总结下", "这个我看一下", "上面我总结下"]),
        ("zh-Hant", ["這個我總結下", "上面我總結下"]),
        ("zh-Hans", ["这个我翻译下", "这个我帮你看下", "这些我检查一下"]),
    ]

    @Test func point3_withWoBetweenDoesNotPoint() {
        Self.expectNeverPoints(Self.pointerFirstWithWo)
    }

    // MARK: - 4. Two-character verbs point in both orders

    static let twoCharacterVerbs: [(pointerFirst: String, verbFirst: String)] = [
        ("这个修改下", "修改下这个"), ("这个处理下", "处理下这个"), ("这个润色下", "润色下这个"), ("这个检查一下", "检查一下这个"),
    ]

    @Test func point4_twoCharacterVerbsPointInBothOrders() {
        Self.expectPoints([("spec", Self.twoCharacterVerbs.flatMap { [$0.pointerFirst, $0.verbFirst] })])
    }

    /// This agent's: the same verbs with 一下 (or 下, for 检查), in Traditional characters, and after a helper.
    @Test func point4_theSameWithYixiaInTraditionalAndAfterAHelper() {
        Self.expectPoints([
            ("一下 / 下", ["这个修改一下", "修改一下这个", "这个处理一下", "处理一下这个", "这个润色一下", "润色一下这个", "这个检查下",
                         "检查下这个"]),
            ("zh-Hant", ["這個修改下", "修改下這個", "這個處理下", "處理下這個", "這個潤色下", "潤色下這個", "這個檢查一下",
                         "檢查一下這個"]),
            ("helper", ["这个帮我润色下", "帮我修改下这个", "这个麻烦处理下"]),
        ])
    }

    /// This agent's: points 1 and 3 hold for two-character verbs too.
    @Test func point4_theSpeakerDoingItWithATwoCharacterVerbDoesNotPoint() {
        Self.expectNeverPoints([("zh-Hans", ["我修改下这个", "我来处理下这个", "这个我润色下", "这个我检查一下"])])
    }

    // MARK: - 5. Korean: a request ending on the verb, and only request words after it

    static let koreanRequests: Cases = [
        ("spec", ["이거 좀 요약해줘", "이것 좀 번역해줘", "이거 좀 설명해 주세요", "이거 요약 좀 해줘"]),
        ("ko", ["이거 좀 설명해줘", "이것 좀 요약해 주세요", "이거 번역해 주세요"]),
    ]

    @Test func point5_koreanWithARequestEndingPoints() {
        Self.expectPoints(Self.koreanRequests)
    }

    static let koreanNotRequests: Cases = [
        ("spec", ["이거 좀 설명하기 어렵네", "이거 좀 뭐랄까", "이거 설명하기 어렵네"]),
        ("ko", ["이것 좀 번역하기 힘드네", "이거 좀 요약했어", "이거 요약했어"]),
    ]

    @Test func point5_koreanWithoutARequestEndingDoesNotPoint() {
        Self.expectNeverPoints(Self.koreanNotRequests)
    }

    // MARK: - 6. The same answer at the action key and while typing

    /// Every case of points 1 to 5 in one place: `final: false` answers what `final: true` does.
    @Test func point6_theSameAnswerAtTheActionKeyAndWhileTyping() {
        let all = Self.speakerDoesIt + Self.speakerDoesItWithoutXia + Self.speakerDoesItWithAPlaceWord
            + Self.speakerDoesItPointerFirst + Self.askingTheAI + Self.pointerFirstOneHelper + Self.pointerFirstWithWo
            + [("two-character verbs", Self.twoCharacterVerbs.flatMap { [$0.pointerFirst, $0.verbFirst] })]
            + Self.koreanRequests + Self.koreanNotRequests
        for (language, texts) in all {
            for text in texts {
                let atTheKey = FrontPointer.points(at: text, final: true)
                let typing = FrontPointer.points(at: text, final: false)
                #expect(atTheKey == typing, "\(language): \(text.debugDescription): \(atTheKey) at the key, \(typing) while typing")
            }
        }
    }

    // MARK: - 7. Still not pointing: 下 as an ordinary word, or the sentence goes on

    @Test func point7_xiaAsAnOrdinaryWordOrASentenceThatGoesOnDoesNotPoint() {
        Self.expectNeverPoints([
            ("spec", ["下这个决心", "记下这个", "留下这个", "接下这个", "看下这个月的", "这个下周", "这个看下来还行", "这个改下就好了",
                      "这个总结下来有三点", "就这个呗", "买这个呗", "这个放下", "这个写下", "这个总结了一下"]),
            ("zh-Hant", ["下這個決心", "記下這個", "留下這個", "這個下週", "這個看下來還行", "這個總結下來有三點", "這個總結了一下"]),
            ("zh-Hans", ["记下这个吧", "这个改下就行了", "这个翻译下来不太通顺"]),
        ])
    }

    // MARK: - Regression: the first round's cases keep their answers

    @Test func regression_theFirstRoundsCasesKeepTheirAnswers() {
        Self.expectPoints([("first round", ["总结下这个", "这个总结下", "这个总结一下", "解释下上面", "帮忙看下这个",
                                            "这个总结一下吧", "이거 좀 요약해줘"])])
        Self.expectNeverPoints([("first round", ["放下这个", "写下这个", "这个总结", "下这个", "이거 좀 이상해", "이거 좀"])])
    }
}

// MARK: - Points 1 and 3 through the composer

// Through a field's session, typed as pinyin, with FrontContextAcceptanceTests' stand-ins (its readings A-F hold, and
// FrontContextFollowsTextAcceptanceTests' G-I, FrontContextRevision5AcceptanceTests' J-M, FrontContextRevision6's N-P),
// as FrontContextXiaAcceptanceTests reads them.

@Suite(.serialized, FrontContextOn())
struct FrontContextWhoDoesItAcceptanceTests {
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell
    typealias Follows = FrontContextFollowsTextAcceptanceTests
    typealias Revision5 = FrontContextRevision5AcceptanceTests
    typealias Request = FrontContextRevision5AcceptanceTests.Request

    /// Point 1: "@我看下这个" and "@这个我看下" are as before the feature: the window never asked, the same request.
    @Test(arguments: [Request("", "我看下这个", pinyin: "wokanxiazhege"), Request("", "这个我看下", pinyin: "zhegewokanxia")])
    func point1_theSpeakerDoingItIsAsBefore(request: Request) async {
        await Revision5.expectAsBeforeTheFeature(request)
    }

    /// Point 3 (and 6): "@这个帮我总结下" reads the window while typing, Ask AI first and chosen, ⏎ sends it with the window.
    @Test func point3_thisHelpMeSummarizeReadsTheWindowAndAskAISendsIt() async {
        let field = Field(Shell(Suite.window))
        field.type("@")
        field.write(pinyin: "zhegebangwozongjiexia")
        #expect(field.host.composer.draft == "@这个帮我总结下", "\(field.host.composer.draft)")
        #expect(await field.settle { field.header.contains(Follows.windowChip) }, "the window wasn't read: \(field.header)")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
        #expect(field.model.requests.isEmpty, "sent before the action key: \(field.model.requests.map(\.prompt))")
        let rows = Follows.rows(field)
        #expect(rows.first?.contains("Ask AI") == true, "Ask AI isn't the first row: \(rows)")
        #expect(field.host.panel?.highlighted == 0, "the first row isn't chosen: \(String(describing: field.host.panel?.highlighted))")
        let sent = await field.returnSends()?.prompt
        #expect(sent != nil, "⏎ sent nothing; rows: \(rows)")
        #expect(Follows.sentTheWindow(field), "the window's text isn't in the request: \(sent ?? "nil")")
        #expect(sent?.contains("总结") == true, "the request itself isn't in what was sent: \(sent ?? "nil")")
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
    }
}
