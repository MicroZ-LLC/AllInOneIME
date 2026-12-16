import Foundation
import Testing

// Follow-up D/E of 0.7.8's review, the key tap's findings (E1, E3, E7, E8), each reproduced before it is fixed. Each
// test runs the input method's own sources in a child process (ControllerOffMainChild, its tap ways in
// AuditEKeyTapCallbackTests' harness: `FollowUpDETap`): the real tap callback (`keyTap.callback`) is handed local
// CGEvents on a thread of the test's, KeyGuard and the input controller answer them on the child's main thread, which
// the test holds (as a hang holds it) or lets a field hold (an app slow to answer over XPC). No event tap is made, no
// key is posted, nothing is pasted: the app's paste key is counted where the controller asks for it (`passPasteKey`,
// `passCommandV`, as the self-test counts it), and `CGEvent.tapEnable` is the harness's (`TestPort`), which notes the
// thread of each call. IMK gives a controller made in a test no client, so the controller's answer at the tap is
// `keyAtTap`'s gate and then `handleKeyDown` at the tap with the test's field (`FollowUpDETap.atTap`), as KeyGuard hands it.
@Suite(.serialized)
struct FollowUpDEKeyTapTests {
    // MARK: - E1: a handler that outlived the tap's wait acts in the field it started in, or not at all

    /// E1, ⌘Tab delivered while the handler still runs: clipboard history's panel up, ⌃V again at the tap (the app's own
    /// paste). The handler starts at once, then waits on the app (slow over XPC) past the tap's half second; the tap keeps
    /// ⌃V and lets ⌘Tab through; the field is left and another app's field activated while the handler waits; then it
    /// goes on. The paste key it asks for must not go to the app switched to.
    @Test func aPasteKeyAskedForByAHandlerThatOutlivedTheTapIsNotGivenToTheAppSwitchedToMeanwhile() throws {
        let report = try ControllerOffMainChild.run("tap-de-late-paste-during")
        Self.expectLatePasteScenario(report, switched: true)
        #expect(report["pasteKeys"] == "0",
                "the handler that started in the first app gave its paste key to the app switched to: \(report)")
    }

    /// E1, ⌘Tab delivered just after the handler is done with the key, before what it left for after it (its paste key,
    /// `DispatchQueue.main.async`): still the first field's effect, not the second's.
    @Test func aPasteKeyLeftForAfterALateHandlerIsNotGivenToTheAppSwitchedToBeforeIt() throws {
        let report = try ControllerOffMainChild.run("tap-de-late-paste-after")
        Self.expectLatePasteScenario(report, switched: true)
        #expect(report["pasteKeys"] == "0",
                "the paste key left for after the late handler went to the app switched to: \(report)")
    }

    /// E1's control (passes today, and must after the fix): the same late handler with no switch still pastes, once, in
    /// the app it started in. Binding the effects to the field must not drop them where the field didn't change.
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

    // MARK: - E3: a field change told by Accessibility is a new field for the tap

    /// E3: a page's fields share one IMK controller; a key at the tap waits for the main thread, and before it gets there
    /// Accessibility tells another field has the focus (`fieldChanged`, no activation). The key asked for the first
    /// field is not answered in the second, and its release isn't taken there.
    @Test func aKeyQueuedBeforeAccessibilityToldAnotherFieldIsNotAnsweredInIt() throws {
        let report = try ControllerOffMainChild.run("tap-de-field-queued")
        #expect(report["asked"] == "true", "the key never reached the main thread's queue: \(report)")
        #expect(report["handled"] == "0", "the first field's key was answered after the field changed: \(report)")
        #expect(report["passed"] == "0", "⏎ escaped to the app during the change: \(report)")
        #expect(report["staleUp"] == "false", "the new field took the old field's key up: \(report)")
    }

    /// E3: Accessibility's field change comes while the main thread answers the key (its handler running): the key it
    /// answered belongs to the field that is gone, so the next field doesn't take that key's release.
    @Test func aFieldChangeToldByAccessibilityInsideTheHandlerDoesNotGiveTheNextFieldTheKeyUp() throws {
        let report = try ControllerOffMainChild.run("tap-de-field-started")
        #expect(report["handled"] == "1", "\(report)")
        #expect(report["passed"] == "0", "⏎ escaped to the app during the change: \(report)")
        #expect(report["staleUp"] == "false", "the new field took the old field's key up: \(report)")
    }

    // MARK: - E7: ⌘V during a stall is never silently lost

    /// E7: only an autocomplete suggestion shows (nothing of ours takes ⌘V); the main thread stalls. ⌘V is the app's:
    /// the tap lets it through (down and up) instead of dropping it.
    @Test func commandVDuringAStallWithOnlyAnAutocompleteSuggestionReachesTheApp() throws {
        let report = try ControllerOffMainChild.run("tap-de-ghost-command-v")
        #expect(report["ghostOnly"] == "true", "the suggestion didn't show alone: \(report)")
        #expect(report["finished"] == "true", "the tap waited on the held main thread: \(report)")
        #expect(report["behind"] == "1", "the main thread wasn't behind when ⌘V came (no stall): \(report)")
        #expect(report["downPassed"] == "1" && report["upPassed"] == "1",
                "⌘V was dropped during the stall instead of reaching the app: \(report)")
        #expect(report["recovered"] == "true", "\(report)")
    }

    /// E7: a command not run yet takes ⌘V (in Terminal); the main thread stalls, the tap keeps ⌘V from Terminal (as
    /// it must), and once the main thread answers again, the command gets that ⌘V: the clipboard is read for it, once.
    @Test func commandVTheTapKeptDuringAStallReachesTheCommandOnceTheMainThreadAnswers() throws {
        let report = try ControllerOffMainChild.run("tap-de-command-v-delivered")
        #expect(report["draft"] == "true", "the command draft that takes ⌘V wasn't active: \(report)")
        #expect(report["finished"] == "true", "the tap waited on the held main thread: \(report)")
        #expect(report["behind"] == "1", "the main thread wasn't behind when ⌘V came (no stall): \(report)")
        #expect(report["passed"] == "0", "⌘V reached Terminal during the stall: \(report)")
        #expect(report["reads"] == "1", "the ⌘V the tap kept never reached the command (silently lost): \(report)")
    }

    // MARK: - E8: the tap is turned on and off on its own thread

    /// E8: attaching and detaching fields on the main thread (each activation and deactivation) turn the tap on and off
    /// on the tap's thread, never the main one (`CGEvent.tapEnable` talks to the window server, which may be waiting on
    /// this very tap); one at a time or in quick succession, the tap ends up as the last of them wants it.
    @Test func attachAndDetachEnableTheTapOnTheTapsThreadNotTheMainOne() throws {
        let report = try ControllerOffMainChild.run("tap-de-enable-thread")
        #expect(report["settled"] == "true,true,true,true,true,true", "the tap didn't end up as the last attach or detach wanted: \(report)")
        #expect(report["onMain"] == "0", "CGEvent.tapEnable was called on the main thread: \(report)")
        let onTap = try #require(report["onTapThread"].flatMap(Int.init), "\(report)")
        #expect(onTap > 0 && report["calls"] == "\(onTap)",
                "not every enable and disable ran on the tap's thread (com.allinoneime.key-tap): \(report)")
    }
}
