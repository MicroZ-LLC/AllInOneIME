import AllInOneIMECore
import Foundation
import Testing

/// Regression tests for Settings search (`SettingsSpot.search`) finding Chinese typing ways (including Quick /
/// Simplified Cangjie) and input languages by their common alternative names, without breaking "simplified" for
/// Chinese characters.
@Suite(.serialized)
struct SettingsSearchInputAliasesTests {
    static let interfaces = ["en", "zh"]

    /// Quick / Simplified Cangjie, in English and Chinese (Simplified & Traditional), plus partial second word while typing.
    static let quickQueries = [
        "simplified cangjie", "Simplified Cangjie", "simplified cang",
        "quick", "sucheng", "jianyi",
        "速成", "簡易", "简易", "簡易倉頡", "简易仓颉", "簡化倉頡", "简化仓颉",
    ]

    /// Other Chinese typing ways and shape codes by their common alternative names.
    static let chineseTypingQueries = [
        "zhuyin", "bopomofo", "注音", "注音符號", "注音符号", "大千", "ㄅㄆㄇ", "ㄅㄆㄇㄈ",
        "shuangpin", "double pinyin", "双拼", "雙拼", "xiaohe", "小鹤", "小鶴", "ziranma", "自然码", "自然碼",
        "wubi", "wubi86", "五笔", "五筆", "五笔字型", "五筆字型",
        "cangjie", "倉頡", "仓颉",
        "full pinyin", "quanpin", "全拼",
    ]

    /// Queries that belong to Chinese characters: "simplified" alone must still rank Chinese characters first, never
    /// pulled below Chinese typing by Simplified Cangjie.
    static let chineseCharacterQueries = [
        "simplified", "simplified chinese", "traditional", "简体", "簡體", "繁体", "繁體",
    ]

    /// Input languages by their native and common alternative names.
    static let inputLanguageQueries = [
        "mandarin", "汉语", "漢語",
        "英语", "英語",
        "french", "français", "francais", "法语", "法文", "法語",
        "korean", "hangul", "한글", "한국어", "韩语", "韩文", "韓語",
        "hindi", "devanagari", "हिन्दी", "हिंदी", "印地语", "印地文", "印地語",
    ]

    @Test func quickAndSimplifiedCangjieLandOnChineseTyping() throws {
        let searches = Self.interfaces.flatMap { interface in
            Self.quickQueries.map { (interface, $0) }
        }
        let report = try TypingPickerSearchChild.run(scheme: "full", searches: searches)
        #expect(report.searches.count == searches.count, "\(report)")
        for search in report.searches {
            let first = try #require(search.found.first, "interface \(search.interface): \"\(search.query)\" finds nothing")
            #expect(first.row == "pinyinScheme", "interface \(search.interface): \"\(search.query)\" lands on \(first), not pinyinScheme: \(search.found)")
            #expect(first.page == "common" && first.shown, "\(first)")
        }
    }

    @Test func otherChineseTypingAliasesLandOnChineseTyping() throws {
        let searches = Self.interfaces.flatMap { interface in
            Self.chineseTypingQueries.map { (interface, $0) }
        }
        let report = try TypingPickerSearchChild.run(scheme: "full", searches: searches)
        #expect(report.searches.count == searches.count, "\(report)")
        for search in report.searches {
            let first = try #require(search.found.first, "interface \(search.interface): \"\(search.query)\" finds nothing")
            #expect(first.row == "pinyinScheme", "interface \(search.interface): \"\(search.query)\" lands on \(first), not pinyinScheme: \(search.found)")
            #expect(first.page == "common" && first.shown, "\(first)")
        }
    }

    @Test func simplifiedStillRanksChineseCharactersFirst() throws {
        let searches = Self.interfaces.flatMap { interface in
            Self.chineseCharacterQueries.map { (interface, $0) }
        }
        let report = try TypingPickerSearchChild.run(scheme: "full", searches: searches)
        #expect(report.searches.count == searches.count, "\(report)")
        for search in report.searches {
            let first = try #require(search.found.first, "interface \(search.interface): \"\(search.query)\" finds nothing")
            #expect(first.row == "chineseCharacters", "interface \(search.interface): \"\(search.query)\" lands on \(first), not chineseCharacters: \(search.found)")
            #expect(first.page == "common" && first.shown, "\(first)")
        }
    }

    @Test func inputLanguageAliasesLandOnInputLanguages() throws {
        let searches = Self.interfaces.flatMap { interface in
            Self.inputLanguageQueries.map { (interface, $0) }
        }
        let report = try TypingPickerSearchChild.run(scheme: "full", searches: searches)
        #expect(report.searches.count == searches.count, "\(report)")
        for search in report.searches {
            let first = try #require(search.found.first, "interface \(search.interface): \"\(search.query)\" finds nothing")
            #expect(first.row == "inputLanguages", "interface \(search.interface): \"\(search.query)\" lands on \(first), not inputLanguages: \(search.found)")
            #expect(first.page == "common" && first.shown, "\(first)")
        }
    }
}
