import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized)
struct HangSuspectsAcceptanceTests {
    typealias Child = HangSuspectsChild

    @Test func r1_1_aHeightThatIsNaNOrInfiniteChangesNeitherListHeightNorTheFrame() throws {
        try Child.expect(Child.panel, "r1.1.notFinite")
    }

    @Test func r1_2_aHeightWithinHalfAPointOfListHeightChangesNothing() throws {
        try Child.expect(Child.panel, "r1.2.small")
    }

    @Test func r1_3_onScreenANewHeightChangesNothingInsideTheCall() throws {
        try Child.expect(Child.panel, "r1.3.notInsideTheCall")
    }

    @Test func r1_3_onScreenTheFrameAndListHeightFollowOnALaterMainQueueTurn() throws {
        try Child.expect(Child.panel, "r1.3.later")
    }

    @Test func r1_3_ofSeveralHeightsReportedBeforeThatTurnTheLastWins() throws {
        try Child.expect(Child.panel, "r1.3.lastWins")
    }

    @Test func r1_4_openedThePanelShowsAtItsMeasuredHeightAtOnce() throws {
        try Child.expect(Child.panel, "r1.4.firstOpen.atOnce")
        try Child.expect(Child.panel, "r1.4.firstOpen.noWrongHeight")
    }

    @Test func r1_4_openedAgainThePanelShowsAtItsNewlyMeasuredHeightAtOnce() throws {
        try Child.expect(Child.panel, "r1.4.reopened.atOnce")
        try Child.expect(Child.panel, "r1.4.reopened.noWrongHeight")
    }

    @Test func r1_whileShownTheWindowFollowsItsViewsHeightButNotFromInsideSwiftUIsUpdate() throws {
        try Child.expect(Child.panel, "r1.setup.swizzled")
        try Child.expect(Child.panel, "r1.view.follows")
        try Child.expect(Child.panel, "r1.view.notInsideSwiftUIUpdate")
    }

    @Test func r2_concernsIsTrueForTheSettingsWindowAndASheetAttachedToIt() throws {
        try Child.expect(Child.settings, "r2.setup.windows")
        try Child.expect(Child.settings, "r2.concerns.ownWindowAndItsSheets")
    }

    @Test func r2_concernsIsFalseForNilAnyOtherWindowItsSheetsAndChildWindows() throws {
        try Child.expect(Child.settings, "r2.setup.windows")
        try Child.expect(Child.settings, "r2.concerns.nothingElse")
    }

    @Test func r2_anotherWindowBecomingKeyMakesSettingsReadNothing() throws {
        try Child.expect(Child.settings, "r2.handler.otherWindowsReadNothing")
    }

    @Test func r2_itsOwnWindowOrASheetOnItBecomingKeyMakesSettingsReadAgain() throws {
        try Child.expect(Child.settings, "r2.handler.ownWindowReads")
        try Child.expect(Child.settings, "r2.handler.ownSheetReads")
    }

    @Test func r3_aTextWithNoGlyphOutlineHasAnEmptyOutline() throws {
        try Child.expect(Child.legend, "r3.noOutlineIsEmpty")
    }

    @Test func r3_noCoordinateOfAnOutlineIsInfiniteOrNaN() throws {
        try Child.expect(Child.legend, "r3.everyCoordinateFinite")
    }

    @Test func r5_1_aChangeSentOnTheMainThreadIsNotReported() throws {
        try Child.expect(Child.publish, "r5.1.mainThreadNotReported")
    }

    @Test func r5_2_aChangeSentOffTheMainThreadIsReportedOnTheSendingThread() throws {
        try Child.expect(Child.publish, "r5.2.reported")
        try Child.expect(Child.publish, "r5.2.onTheSendingThread")
    }

    @Test func r5_2_theReportNamesTheObjectsTypeAndHasTheSendingStack() throws {
        try Child.expect(Child.publish, "r5.2.typeName")
        try Child.expect(Child.publish, "r5.2.sendingStack")
    }

    @Test func r5_3_aWatchReportsAtMostOnceHoweverManyOffMainChangesFollow() throws {
        try Child.expect(Child.publish, "r5.3.oncePerWatch")
        try Child.expect(Child.publish, "r5.3.eachWatchOnce")
    }

    @Test func r5_theDefaultReportWritesToTheUnifiedLog() throws {
        try Child.expect(Child.publish, "r5.defaultReportLogs")
    }

    @Test func r5_4_theReportHasNoModelValues() throws {
        try Child.expect(Child.publish, "r5.4.noModelValues")
    }

    @Test(arguments: ["SettingsModel", "AWSProfileModel", "AssistantModel", "CodingPackManager", "StartModel"])
    func r5_4_theProductWatchesTheModelsItsWindowsObserve(model: String) throws {
        try Child.expect(Child.watched, "r5.4.watches.\(model)")
    }

    @Test(arguments: ["panel", "settings", "legend", "publish", "watched"])
    func theChildRanToItsEnd(way: String) throws {
        try Child.expectDone(try #require(Child.report(way), "no way \(way)"))
    }
}
