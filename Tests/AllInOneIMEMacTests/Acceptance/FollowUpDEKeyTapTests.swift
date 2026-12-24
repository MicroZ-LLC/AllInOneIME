import Foundation
import Testing

@Suite(.serialized)
struct FollowUpDEKeyTapTests {

    @Test func aPasteKeyAskedForByAHandlerThatOutlivedTheTapIsNotGivenToTheAppSwitchedToMeanwhile() throws {
        let report = try ControllerOffMainChild.run("tap-de-late-paste-during")
        Self.expectLatePasteScenario(report, switched: true)
        #expect(report["pasteKeys"] == "0",
                "the handler that started in the first app gave its paste key to the app switched to: \(report)")
    }

    @Test func aPasteKeyLeftForAfterALateHandlerIsNotGivenToTheAppSwitchedToBeforeIt() throws {
        let report = try ControllerOffMainChild.run("tap-de-late-paste-after")
        Self.expectLatePasteScenario(report, switched: true)
        #expect(report["pasteKeys"] == "0",
                "the paste key left for after the late handler went to the app switched to: \(report)")
    }

    @Test func aPasteKeyAskedForByALateHandlerInTheSameFieldIsStillGivenOnce() throws {
        let report = try ControllerOffMainChild.run("tap-de-late-paste-same")
        Self.expectLatePasteScenario(report, switched: false)
        #expect(report["pasteKeys"] == "1", "the late handler's paste key in the same field: \(report)")
    }

    static func expectLatePasteScenario(_ report: [String: String], switched: Bool) {
        #expect(report["opened"] == "true", "clipboard history's panel didn't open: \(report)")
        #expect(report["stalled"] == "true", "the handler never waited on the field: \(report)")
        #expect(report["timedOut"] == "true", "the tap answered before the handler finished (no timeout): \(report)")
        #expect(report["kept"] == "1", "⌃V wasn't kept from the app at the tap: \(report)")
        #expect(report["tabPassed"] == "1", "⌘Tab didn't pass the tap during the stall: \(report)")
        #expect(report["switched"] == (switched ? "1" : "0"), "\(report)")
    }

    @Test func aKeyQueuedBeforeAccessibilityToldAnotherFieldIsNotAnsweredInIt() throws {
        let report = try ControllerOffMainChild.run("tap-de-field-queued")
        #expect(report["asked"] == "true", "the key never reached the main thread's queue: \(report)")
        #expect(report["handled"] == "0", "the first field's key was answered after the field changed: \(report)")
        #expect(report["passed"] == "0", "⏎ escaped to the app during the change: \(report)")
        #expect(report["staleUp"] == "false", "the new field took the old field's key up: \(report)")
    }

    @Test func aFieldChangeToldByAccessibilityInsideTheHandlerDoesNotGiveTheNextFieldTheKeyUp() throws {
        let report = try ControllerOffMainChild.run("tap-de-field-started")
        #expect(report["handled"] == "1", "\(report)")
        #expect(report["passed"] == "0", "⏎ escaped to the app during the change: \(report)")
        #expect(report["staleUp"] == "false", "the new field took the old field's key up: \(report)")
    }

    @Test func commandVDuringAStallWithOnlyAnAutocompleteSuggestionReachesTheApp() throws {
        let report = try ControllerOffMainChild.run("tap-de-ghost-command-v")
        #expect(report["ghostOnly"] == "true", "the suggestion didn't show alone: \(report)")
        #expect(report["finished"] == "true", "the tap waited on the held main thread: \(report)")
        #expect(report["behind"] == "1", "the main thread wasn't behind when ⌘V came (no stall): \(report)")
        #expect(report["downPassed"] == "1" && report["upPassed"] == "1",
                "⌘V was dropped during the stall instead of reaching the app: \(report)")
        #expect(report["recovered"] == "true", "\(report)")
    }

    @Test func commandVTheTapKeptDuringAStallReachesTheCommandOnceTheMainThreadAnswers() throws {
        let report = try ControllerOffMainChild.run("tap-de-command-v-delivered")
        #expect(report["draft"] == "true", "the command draft that takes ⌘V wasn't active: \(report)")
        #expect(report["finished"] == "true", "the tap waited on the held main thread: \(report)")
        #expect(report["behind"] == "1", "the main thread wasn't behind when ⌘V came (no stall): \(report)")
        #expect(report["passed"] == "0", "⌘V reached Terminal during the stall: \(report)")
        #expect(report["reads"] == "1", "the ⌘V the tap kept never reached the command (silently lost): \(report)")
    }

    @Test func attachAndDetachEnableTheTapOnTheTapsThreadNotTheMainOne() throws {
        let report = try ControllerOffMainChild.run("tap-de-enable-thread")
        #expect(report["settled"] == "true,true,true,true,true,true", "the tap didn't end up as the last attach or detach wanted: \(report)")
        #expect(report["onMain"] == "0", "CGEvent.tapEnable was called on the main thread: \(report)")
        let onTap = try #require(report["onTapThread"].flatMap(Int.init), "\(report)")
        #expect(onTap > 0 && report["calls"] == "\(onTap)",
                "not every enable and disable ran on the tap's thread (com.allinoneime.key-tap): \(report)")
    }
}
