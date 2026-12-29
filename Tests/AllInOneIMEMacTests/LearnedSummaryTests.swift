import AllInOneIMEMac
import Foundation
import Testing
@testable import AllInOneIMECore

struct LearnedSummaryTests {
    private func summary(_ store: LearnedStore) -> LearnedSummary {
        LearnedSummary(rows: store.items { _ in nil }.count, weekStats: false, keepsAnything: store.keepsAnything)
    }

    @Test func aCountWithoutARowCanBeForgottenAndIsNotCalledNothing() {
        let store = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
        let empty = summary(store)
        #expect(!empty.canForgetAll)
        #expect(store.takeSwitchHint(in: "com.tencent.xinWeChat"))
        let counted = summary(store)
        #expect(counted.rows == 0 && counted.canForgetAll)
        #expect(counted.text != empty.text && counted.text == counted.withoutRows)
        store.forgetAll()
        #expect(summary(store) == empty)
    }

    @Test func rowsOrTheWeeksStatsAloneCanBeForgotten() {
        #expect(LearnedSummary(rows: 1, weekStats: false, keepsAnything: true).canForgetAll)
        #expect(LearnedSummary(rows: 0, weekStats: true, keepsAnything: false).canForgetAll)
    }
}
