import Foundation
import Testing

@Suite("0.7.6 review, third pass: keys changed after a failed listing, Settings told", .serialized)
struct Review076ThirdPassTests {
    @Test func aKeyRemovedOrSavedAfterACopyBackThatCouldNotListIsLeftAsItIs() throws {
        let report = try Review076SecondPassChild.run("copy-back-changed-later")
        #expect(report["notListedYet"] == "true" && report["removed"] == "true" && report["saved"] == "true" && report["listed"] == "true",
                "not a failed listing, the keys changed, then a listing: \(report)")
        #expect(report["removedKey"] == "none", "the next run copied the removed key back: \(report)")
        #expect(report["savedKey"] == "sk-test-new-EXAMPLE", "the next run wrote over the key saved here: \(report)")
    }

    @Test func settingsToldOfAChangedConfigOrAKeyFieldDoesNotReadItOnTheMainThread() throws {
        let report = try Review076SecondPassChild.run("settings-told")
        #expect(report["shown"] == "true" && report["reloaded0"] == "true" && report["reloaded1"] == "true",
                "the changed config was not read again: \(report)")
        for step in 0..<2 {
            let from = try #require(report.opened.firstIndex(where: { $0.path == report["from\(step)"] }), "no mark before step \(step)")
            let end = try #require(report.opened.firstIndex(where: { $0.path == report["to\(step)"] }), "no mark after step \(step)")
            let reads = report.opened[(from + 1)..<end].filter { $0.path == report["config"] }
            #expect(!reads.isEmpty, "the config file was not read again (\(step)): \(report)")
            #expect(!reads.contains(where: { $0.main }), "config.json was read on the main thread (\(step)): \(report)")
        }
    }
}
