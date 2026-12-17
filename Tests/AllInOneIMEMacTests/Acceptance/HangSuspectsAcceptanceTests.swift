import AllInOneIMETestSupport
import Foundation
import Testing

/// Acceptance tests for 0.7.8's hang suspects (SPEC.md; HANG-REPRO.md: an off-main SwiftUI update raised an
/// Objective-C exception while SwiftUI's lock was held, and the main thread hung), written from the spec, not from the
/// code. Nothing the user sees changes; the changes are defensive, plus the logging that would catch the trigger.
///
/// R1. The menu bar panel's view reports its measured height through `FloatingPanel.measured(height:)` (main actor):
///     NaN or ±infinity changes nothing (R1.1); 0.5 pt or less from `listHeight` changes nothing (R1.2); while the panel
///     is on screen, a larger difference changes neither the window's frame nor `listHeight` inside the call, but on a
///     later main-queue turn, the last of several reported heights winning (R1.3); opening it still shows it at its
///     measured height at once, never at a wrong height on screen (R1.4). And so, with the view reporting through it,
///     the window's frame never changes from inside SwiftUI's update while the panel is on screen.
/// R2. `SettingsWindow.concerns(keyWindow:settings:)` is true only for the settings window and a sheet attached to it;
///     the Settings view's `didBecomeKeyNotification` handler reads only then.
/// R3. `KeyLegend.outline` of a text with no glyph outline ("" or " ") is an empty path; no coordinate of any result is
///     infinite or NaN.
/// R5. `OffMainPublishLog.watch(_:report:)`: nothing for a change sent on the main thread (R5.1); for one sent off it,
///     a report on the sending thread with the object's type name and the sending stack (R5.2), at most once per watch
///     (R5.3); a default report writing to the unified log; no model values in it; and the product watches the models
///     its windows observe (R5.4).
///
/// Not tested here, as the spec allows: R3's hairline of the keyboard frame at a displayScale of 0 (a private view, no
/// seam), and R4 (`VoiceInput.locale(for:chinese:)` losing its default argument: a matter of the source, no behaviour a
/// test can see). R5.4 is checked for the models a window creates (SettingsModel, AWSProfileModel, AssistantModel,
/// CodingPackManager, StartModel): those made at launch (UpdateController, LanguagePackManager,
/// ExtensionSourceController, ICloudSyncController, InputSourceStatus, FloatingPanel) may be watched where the input
/// method starts, which only the installed input method runs; so is "not earlier than the app creates it".
///
/// The app's executable can't be imported: `HangSuspectsChild` compiles all of Sources/AllInOneIME once, main.swift's
/// dispatch replaced, and runs each part in a process of its own, offline, in a fresh home, its windows invisible.
@Suite(.serialized)
struct HangSuspectsAcceptanceTests {
    typealias Child = HangSuspectsChild

    // MARK: - R1. The menu bar panel's height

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

    /// Opened again after a height was reported while it was shown: the height its view measures now, at once.
    @Test func r1_4_openedAgainThePanelShowsAtItsNewlyMeasuredHeightAtOnce() throws {
        try Child.expect(Child.panel, "r1.4.reopened.atOnce")
        try Child.expect(Child.panel, "r1.4.reopened.noWrongHeight")
    }

    /// What it lists arrives while it is shown: the window takes the height its view measured, and never from inside
    /// SwiftUI's update (the view reports through `measured(height:)`, which waits for a later turn on screen).
    @Test func r1_whileShownTheWindowFollowsItsViewsHeightButNotFromInsideSwiftUIsUpdate() throws {
        try Child.expect(Child.panel, "r1.setup.swizzled")
        try Child.expect(Child.panel, "r1.view.follows")
        try Child.expect(Child.panel, "r1.view.notInsideSwiftUIUpdate")
    }

    // MARK: - R2. Settings reacts only to its own window becoming key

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

    // MARK: - R3. Key legends

    @Test func r3_aTextWithNoGlyphOutlineHasAnEmptyOutline() throws {
        try Child.expect(Child.legend, "r3.noOutlineIsEmpty")
    }

    @Test func r3_noCoordinateOfAnOutlineIsInfiniteOrNaN() throws {
        try Child.expect(Child.legend, "r3.everyCoordinateFinite")
    }

    // MARK: - R5. Logging an off-main change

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

    // MARK: - Each part ran to its end

    @Test(arguments: ["panel", "settings", "legend", "publish", "watched"])
    func theChildRanToItsEnd(way: String) throws {
        try Child.expectDone(try #require(Child.report(way), "no way \(way)"))
    }
}
