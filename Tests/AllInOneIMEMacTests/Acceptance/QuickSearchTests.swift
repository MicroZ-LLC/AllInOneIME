import AllInOneIMECore
import Foundation
import Testing

@Suite(.serialized)
struct QuickSearchTests {
    static let quick = "quick5"

    static let saved = TypingPickerSearchTests.saved + [quick]

    static let quickWords = ["quick", "sucheng", "jianyi", "速成", "简易", "簡易"]

    static let searches: [(interface: String, query: String)] = ["en", "zh"].flatMap { interface in
        quickWords.map { (interface, $0) }
    }

    @Test(arguments: saved)
    func quickIsFoundOnTheTypingRow(_ scheme: String) throws {
        let report = try TypingPickerSearchChild.run(scheme: scheme, searches: Self.searches)
        #expect(report.searches.count == Self.searches.count, "the child didn't search every time: \(report)")
        #expect(Set(report.searches.map(\.query)) == Set(Self.quickWords), "\(report)")
        for search in report.searches {
            let searched = "\(scheme) saved, interface \(search.interface): searching \"\(search.query)\""
            let first = try #require(search.found.first, "\(searched) finds nothing")
            #expect(first.row == TypingPickerSearchTests.typingRow, "\(searched) lands on \(first), not the Typing row: \(search.found)")
            #expect(first.page == "language" && first.shown, "\(searched) lands on \(first): \(search.found)")
            for spot in search.found {
                #expect(spot.shown, "\(searched) lists \(spot), not shown")
            }
        }
    }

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
