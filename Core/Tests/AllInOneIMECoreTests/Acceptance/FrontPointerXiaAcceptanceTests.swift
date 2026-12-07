import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for "@ <request> points at the window in front" (0.7.7): the bare 下 ("总结下这个"), written from
// the spec by a separate agent (AGENTS.md rule 11). The rule alone (`FrontPointer.points(at:final:converts:)`) is in
// `FrontPointerXiaAcceptanceTests`; the composer path, typed through the Chinese input with FrontContextAcceptanceTests'
// stand-ins, in `FrontContextXiaAcceptanceTests`. The spec's examples are marked "spec"; the rest are this agent's, a
// case on each side of each part of the rule.
// Read narrowly:
//  - "Points" is `points(at:)` with its defaults (`final: true`, `converts: false`): at the action key, for One @'s Ask
//    AI and the commands that ask about the window (@question). "Does not point" holds for every `final` and `converts`.
//  - "A final particle" is the spec's 吧 or 呗 (point 1) and the 吧 of "这个总结一下吧" (point 3).
//  - "As 一下 does" and "as with 一下": the 一下 form gives the same answer, checked beside the 下 form.
//  - Chinese counts at once (FrontPointerAcceptanceTests: a script without spaces): the verb-first 下 forms point while
//    typing (`final: false`) too, which is what reads the window before the action key in point 7.

@Suite
struct FrontPointerXiaAcceptanceTests {
    typealias Cases = FrontPointerAcceptanceTests.Cases

    static func expectPoints(_ cases: Cases, final: Bool = true, converts: Bool = false,
                             sourceLocation: SourceLocation = #_sourceLocation) {
        FrontPointerAcceptanceTests.expectPoints(cases, final: final, converts: converts, sourceLocation: sourceLocation)
    }

    /// Doesn't point, whatever `final` and `converts` are.
    static func expectNeverPoints(_ cases: Cases, sourceLocation: SourceLocation = #_sourceLocation) {
        for final in [true, false] {
            for converts in [false, true] {
                for (language, texts) in cases {
                    for text in texts {
                        #expect(!FrontPointer.points(at: text, final: final, converts: converts),
                                "\(language): \(text.debugDescription) points (final: \(final), converts: \(converts))",
                                sourceLocation: sourceLocation)
                    }
                }
            }
        }
    }

    // MARK: - 1. The bare 下 between a request verb and a demonstrative works as 一下 does

    static let verbXiaThis: Cases = [
        ("spec", ["总结下这个", "翻译下这个", "看下这个", "帮我看下这个", "帮忙看下这个", "改下这个", "检查下这个", "回下这个"]),
        ("zh-Hant", ["總結下這個", "翻譯下這個"]),
    ]

    @Test func point1_bareXiaBetweenARequestVerbAndADemonstrativePoints() {
        Self.expectPoints(Self.verbXiaThis)
    }

    /// 帮我, 给我, 麻烦 or 请 before; 吧 or 呗 after.
    @Test func point1_withAPoliteWordBeforeOrAParticleAfter() {
        Self.expectPoints([
            ("before", ["帮我总结下这个", "给我翻译下这个", "麻烦看下这个", "请检查下这个", "请总结下这个"]),
            ("after", ["总结下这个吧", "看下这个呗", "翻译下这个吧", "回下这个呗"]),
            // This agent's reading: a word before and a particle after together.
            ("both", ["帮我看下这个吧", "麻烦总结下这个呗"]),
        ])
    }

    /// The same request with 一下: the same answer (the premise that 下 "works as 一下 does").
    @Test func point1_theSameAnswerAsWithYixia() {
        let pairs: [(xia: String, yixia: String)] = [
            ("总结下这个", "总结一下这个"), ("翻译下这个", "翻译一下这个"), ("看下这个", "看一下这个"),
            ("改下这个", "改一下这个"), ("检查下这个", "检查一下这个"), ("帮我看下这个", "帮我看一下这个"),
            ("总结下这个吧", "总结一下这个吧"), ("總結下這個", "總結一下這個"),
        ]
        for (xia, yixia) in pairs {
            #expect(FrontPointer.points(at: yixia), "the premise: \(yixia.debugDescription) doesn't point")
            #expect(FrontPointer.points(at: xia) == FrontPointer.points(at: yixia),
                    "\(xia.debugDescription): \(FrontPointer.points(at: xia)); \(yixia.debugDescription): \(FrontPointer.points(at: yixia))")
        }
    }

    /// Chinese counts at once: the verb-first forms point while typing too.
    @Test func point1_pointsWhileTyping() {
        Self.expectPoints([("spec", ["总结下这个", "翻译下这个", "看下这个", "帮我看下这个"]), ("zh-Hant", ["總結下這個"])],
                          final: false)
    }

    // MARK: - 2. The same before 上面 / 以上

    @Test func point2_bareXiaBeforeAboveOrTheAbovePoints() {
        Self.expectPoints([
            ("spec", ["解释下上面", "翻译下上面", "总结下以上"]),
            ("zh-Hans", ["帮我总结下上面", "翻译下上面吧", "总结下以上吧"]),
        ])
    }

    /// "The same": before 上面 / 以上 the 下 form gives the answer its 一下 form gives, whichever that is (a location word
    /// counts after some request verbs only, Revision 5).
    @Test func point2_theSameAnswerAsWithYixia() {
        let pairs: [(xia: String, yixia: String)] = [
            ("解释下上面", "解释一下上面"), ("翻译下上面", "翻译一下上面"), ("总结下以上", "总结一下以上"),
            ("看下上面", "看一下上面"), ("检查下上面", "检查一下上面"), ("回下上面", "回一下上面"),
        ]
        for (xia, yixia) in pairs {
            #expect(FrontPointer.points(at: xia) == FrontPointer.points(at: yixia),
                    "\(xia.debugDescription): \(FrontPointer.points(at: xia)); \(yixia.debugDescription): \(FrontPointer.points(at: yixia))")
        }
    }

    // MARK: - 3. 这个/这些/上面/以上 first, then one request verb and 一下 or 下

    @Test func point3_aDemonstrativeFirstThenAVerbAndXiaOrYixiaPoints() {
        Self.expectPoints([
            ("spec", ["这个总结下", "这个总结一下", "这个看下", "这个回一下", "上面翻译下", "这个总结一下吧"]),
            ("zh-Hans", ["这些翻译一下", "这些看下", "以上总结下", "以上翻译一下", "这个检查下呗", "上面解释一下吧"]),
        ])
    }

    /// This agent's reading: the same in Traditional characters, as point 1's "總結下這個".
    @Test func point3_theSameInTraditionalCharacters() {
        Self.expectPoints([("zh-Hant", ["這個總結下", "這個總結一下", "這些翻譯一下"])])
    }

    /// No 一下 or 下, a 了 that makes it a statement, an opinion, a word that is no request verb, or two verbs.
    @Test func point3_otherwiseDoesNotPoint() {
        Self.expectNeverPoints([
            ("spec", ["这个总结", "这个总结了一下", "这个翻译不对"]),
            ("no request verb", ["这个吃一下", "这些放一下"]),
            ("two verbs", ["这个总结翻译一下"]),
        ])
    }

    // MARK: - 4. 下 as an ordinary word does not point

    @Test func point4_xiaAsAnOrdinaryWordDoesNotPoint() {
        Self.expectNeverPoints([
            ("spec", ["这个放在桌子下", "我想下这个单", "我想下这个", "下这个", "放下这个", "写下这个", "这个往下", "总结下面",
                      "下面的"]),
            ("zh-Hans", ["这个放下"]),
        ])
    }

    // MARK: - 5. A verb alone, no pointer: today's result pinned (owner undecided)

    @Test func point5_aVerbAloneDoesNotPoint() {
        Self.expectNeverPoints([("spec", ["总结下", "总结一下"])])
    }

    // MARK: - 6. "下这个文件" points, as "下载这个文件" does: a demonstrative before a front noun

    @Test func point6_xiaBeforeThisFilePointsAsDownloadThisFileDoes() {
        #expect(FrontPointer.points(at: "下载这个文件"), "the premise: \"下载这个文件\" doesn't point")
        #expect(FrontPointer.points(at: "下这个文件"), "\"下这个文件\" doesn't point")
        // What makes it point is 这个文件, not the 下: without the front noun it doesn't (point 4).
        #expect(!FrontPointer.points(at: "下这个"), "\"下这个\" points")
    }

    // MARK: - 8. Japanese ちょっと and Korean 좀 between the demonstrative and the request

    @Test func point8_japaneseChottoAndKoreanJomBeforeARequestPoint() {
        Self.expectPoints([
            ("spec ja", ["これちょっと要約して", "これをちょっと要約して"]),
            ("spec ko", ["이거 좀 요약해줘", "이것 좀 번역해줘"]),
            ("ja", ["これちょっと翻訳して"]),
            ("ko", ["이거 좀 번역해줘"]),
        ])
    }

    /// The same words in a sentence about the thing, or with no request after: no pointer.
    @Test func point8_japaneseChottoAndKoreanJomWithoutARequestDoNotPoint() {
        Self.expectNeverPoints([
            ("spec ja", ["これちょっと高い"]),
            ("spec ko", ["이거 좀 이상해", "이거 좀"]),
            ("ko", ["이거 좀 비싸"]),
        ])
    }

    // MARK: - 9. @translate / @improve (converts): the 下 forms don't bring the window, as with 一下

    @Test func point9_convertsTheXiaFormsDoNotPointAsWithYixia() {
        let pairs: [(xia: String, yixia: String)] = [("这个翻译下", "这个翻译一下"), ("翻译下这个", "翻译一下这个")]
        for (xia, yixia) in pairs {
            #expect(!FrontPointer.points(at: yixia, converts: true), "the premise: \(yixia.debugDescription) points for converts")
            #expect(!FrontPointer.points(at: xia, converts: true), "\(xia.debugDescription) points for converts")
            #expect(!FrontPointer.points(at: xia, final: false, converts: true),
                    "\(xia.debugDescription) points for converts while typing")
        }
    }

    // MARK: - 10. Regression: what pointed with 一下 still points

    @Test func point10_whatPointedWithYixiaStillPoints() {
        Self.expectPoints([
            ("spec", ["总结一下这个", "总结一下上面", "把这个总结一下"]),
            ("zh-Hans", ["翻译一下这个", "改一下这个", "读一下这个"]),
        ])
    }
}

// MARK: - 7, 4 and 9 through the composer

// Through a field's session, typed as pinyin, with FrontContextAcceptanceTests' stand-ins (its readings A-F hold, and
// FrontContextFollowsTextAcceptanceTests' G-I, FrontContextRevision5AcceptanceTests' J-M, FrontContextRevision6's N-P).
//  "The window is read": the shell is asked once and the chip that names it shows, before the action key.
//  "Ask AI is the first row": One @'s first row, and the row chosen, once read.
//  "Holds the window's text": a line of the window's text is in the request the model got on ⏎.

@Suite(.serialized, FrontContextOn())
struct FrontContextXiaAcceptanceTests {
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell
    typealias Follows = FrontContextFollowsTextAcceptanceTests
    typealias Revision5 = FrontContextRevision5AcceptanceTests
    typealias Request = FrontContextRevision5AcceptanceTests.Request

    /// "@总结下这个", typed through the Chinese input: the window read, Ask AI first and chosen, ⏎ sends it with the window.
    @Test func point7_summarizeXiaThisReadsTheWindowAndAskAISendsIt() async {
        let field = Field(Shell(Suite.window))
        field.type("@")
        field.write(pinyin: "zongjiexiazhege")
        #expect(field.host.composer.draft == "@总结下这个", "\(field.host.composer.draft)")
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

    /// Point 4 through One @: "放下这个" (put this down) is as before the feature: never asked, the same request.
    @Test func point4_putThisDownThroughOneAtIsAsBefore() async {
        await Revision5.expectAsBeforeTheFeature(Request("", "放下这个", pinyin: "fangxiazhege"))
    }

    /// Point 9 through @translate: the 下 forms are translated as typed, the window never asked.
    @Test(arguments: [Request("translate", "这个翻译下", pinyin: "zhegefanyixia"),
                      Request("translate", "翻译下这个", pinyin: "fanyixiazhege")])
    func point9_translateTheXiaFormsTranslatesTheTypedText(request: Request) async {
        await Revision5.expectAsBeforeTheFeature(request)
    }
}
