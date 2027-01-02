import Foundation
import Testing

@Suite("About off the main thread, review: Settings reopened before the first look, a look answered after leaving", .serialized)
struct AboutOffMainReviewTests {
    @Test func settingsOpenedAgainBeforeTheFirstLookShowsOnlyTheStep() throws {
        let report = try Review076SecondPassChild.run("reopen-undecided-step")
        #expect(report["undecided"] == "true" && report["decided"] == "true", "the launch was decided too early or never: \(report)")
        #expect(report["shownAtOnce"] == "false", "Settings came up before the launch decided it shows the step: \(report)")
        #expect(report["first"] == "inputSourceStep" && report["shown"] == "true" && report["pages"] == "general",
                "not General with the step alone: \(report)")
    }

    @Test func settingsOpenedAgainBeforeANothingDecisionShowsOnceDecided() throws {
        let report = try Review076SecondPassChild.run("reopen-undecided-nothing")
        #expect(report["undecided"] == "true" && report["decided"] == "true", "\(report)")
        #expect(report["shownAtOnce"] == "false", "Settings came up before the launch was decided: \(report)")
        #expect(report["first"] == "nothing" && report["shown"] == "true", "Settings never came up: \(report)")
    }

    @Test func settingsOpenedAgainOnceDecidedShowsAtOnce() throws {
        let report = try Review076SecondPassChild.run("reopen-decided")
        #expect(report["shownAtOnce"] == "true", "a reopen after the launch was decided showed nothing: \(report)")
    }

    @Test func aClickOnANotificationThatLeadsElsewhereDoesNotOpenSettings() throws {
        let report = try Review076SecondPassChild.run("reopen-after-click")
        #expect(report["clicked"] == "true" && report["shownByClick"] == "false", "the click opened Settings: \(report)")
        #expect(report["shownNext"] == "true", "Settings can't be opened right after a click on a notification: \(report)")
    }

    @Test func aLookAnsweredAfterTheUserLeftDoesNotBringSettingsBack() throws {
        let report = try Review076SecondPassChild.run("added-while-away")
        #expect(report["notAdded"] == "true" && report["added"] == "true" && report["looks"] == "2", "\(report)")
        #expect(report["told"] == "0", "whenAdded ran with the app no longer active: \(report)")
    }

    @Test func aLookAnsweredWithTheUserStillBackBringsSettingsBack() throws {
        let report = try Review076SecondPassChild.run("added-while-back")
        #expect(report["notAdded"] == "true" && report["added"] == "true" && report["looks"] == "2", "\(report)")
        #expect(report["told"] == "1", "whenAdded didn't run once, the app active: \(report)")
    }
}
