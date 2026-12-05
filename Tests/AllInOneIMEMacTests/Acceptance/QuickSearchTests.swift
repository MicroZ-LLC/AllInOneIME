import AllInOneIMECore
import Foundation
import Testing

// Independent acceptance contract for 速成 (Quick, Simplified Cangjie) as a way of typing (issue #234, owner approved
// 2026-12-04): the settings search, written from the spec's text by a separate agent; the implementer doesn't edit it
// (AGENTS.md rule 11). It is added exactly the way Wubi 86 is (AGENTS.md rule 1): Wubi is found by its names on the
// Typing row (TypingPickerSearchTests), and so is Quick.
//
// The spec: Quick is a way of typing, `TypingWay.quick` after the four, its scheme `PinyinScheme.quick` saved as
// "quick5", named tr("速成", "Quick (Sucheng)"); the settings search finds it by its names (quick, sucheng, jianyi, 速成,
// 簡易, 简易 …) on the Typing row.
//
// As seen here: with each way of typing saved (full pinyin, Xiaohe, Ziranma, Zhuyin, Wubi, Quick), in either interface
// language, searching one of Quick's words lists the Typing row (`SettingsSpot.pinyinScheme`, row 1) first, and lists no
// row the config doesn't show. With Quick saved, Shuangpin isn't chosen, so row 2 (the Shuangpin schemes) is hidden:
// every way's and Shuangpin scheme's word lands on the Typing row too, and no search lists a hidden row.
// Not seen here: the window as drawn, what picking a result scrolls to.
//
// The child is TypingPickerSearchTests' (TypingPickerSearchChild): all of Sources/AllInOneIME compiled with a harness in
// place of main.swift's dispatch, searching as the sidebar does, in a home of the test's own (never the user's config).

@Suite(.serialized)
struct QuickSearchTests {
    /// Quick's scheme as `Config.pinyinScheme` saves it.
    static let quick = "quick5"

    /// Every way of typing saved: TypingPickerSearchTests' (full pinyin, Xiaohe, Ziranma, Zhuyin, Wubi 86), and Quick.
    static let saved = TypingPickerSearchTests.saved + [quick]

    /// Quick's words: its English name and its Chinese one, its pinyin, and 简易 (Simplified Cangjie's other name), in
    /// Simplified and Traditional characters.
    static let quickWords = ["quick", "sucheng", "jianyi", "速成", "简易", "簡易"]

    /// Each of Quick's words, in each interface language.
    static let searches: [(interface: String, query: String)] = ["en", "zh"].flatMap { interface in
        quickWords.map { (interface, $0) }
    }

    /// Quick is found by each of its words, and lands on the Typing row (row 1), whatever way is saved.
    @Test(arguments: saved)
    func quickIsFoundOnTheTypingRow(_ scheme: String) throws {
        let report = try TypingPickerSearchChild.run(scheme: scheme, searches: Self.searches)
        #expect(report.searches.count == Self.searches.count, "the child didn't search every time: \(report)")
        #expect(Set(report.searches.map(\.query)) == Set(Self.quickWords), "\(report)")
        for search in report.searches {
            let searched = "\(scheme) saved, interface \(search.interface): searching \"\(search.query)\""
            let first = try #require(search.found.first, "\(searched) finds nothing")
            #expect(first.row == TypingPickerSearchTests.typingRow, "\(searched) lands on \(first), not the Typing row: \(search.found)")
            #expect(first.page == "common" && first.shown, "\(searched) lands on \(first): \(search.found)")
            for spot in search.found {
                #expect(spot.shown, "\(searched) lists \(spot), not shown")
            }
        }
    }

    /// Quick saved is no Shuangpin: row 2 is hidden, so every way's word and every Shuangpin scheme's name lands on the
    /// Typing row (row 1), and no search lists a row the config doesn't show.
    @Test func withQuickSavedEveryWayAndSchemeLandsOnTheTypingRow() throws {
        let report = try TypingPickerSearchChild.run(scheme: Self.quick)
        #expect(report.searches.count == TypingPickerSearchChild.searches.count, "the child didn't search every time: \(report)")
        for search in report.searches {
            let searched = "\(Self.quick) saved, interface \(search.interface): searching \"\(search.query)\""
            let first = try #require(search.found.first, "\(searched) finds nothing")
            #expect(first.row == TypingPickerSearchTests.typingRow, "\(searched) lands on \(first), not the Typing row: \(search.found)")
            for spot in search.found {
                #expect(spot.shown, "\(searched) lists \(spot), not shown")
            }
        }
    }
}
