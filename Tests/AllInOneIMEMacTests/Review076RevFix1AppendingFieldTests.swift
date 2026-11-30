import Foundation
import Testing

/// 0.7.6 revFix1, its review: a command's result in place of the selection, picked with ⏎ as a Chromium or Electron
/// app's page hands it over (Accessibility off), in a field that ignores `insertText`'s replacement range and puts the
/// result after the selected text. Nothing is marked at a place worked out from where the result should have gone
/// (`putInAfterKey`): the field's own text is never marked over, the result goes in after it, and the app is learned
/// (`learnIfNotReplaced`). The child is Review076RevAAcceptanceTests' (`fix1b`: `~hello`, "Hello, world." for "hello
/// wrold"), its Electron app whose field appends (`appends-electron`) standing in for Slack: the same path, an app told
/// as Chromium's that isn't WeChat.
@Suite(.serialized)
struct Review076RevFix1AppendingFieldTests {
    @Test func aFieldThatAppendsKeepsItsOwnTextAndIsLearned() throws {
        let report = try Review076RevAChild.run("fix1b:appends-electron:plain:noax:hello")
        let original = Review076RevAAcceptanceTests.selected
        #expect(report["selectionRead"] == original, "the command wasn't written on the selection: \(report)")
        let document = report["document"] ?? ""
        #expect(document.hasPrefix(original), "the field's own text was changed: \(report)")
        #expect(document == original + "Hello, world." && report["marked"] == "",
                "not the selected text kept and the result after it: \(report)")
        #expect(report["selectionOff"] == "true", "the app didn't take the result in the selection's place, but wasn't learned: \(report)")
        Review076RevAAcceptanceTests.expectNoReturnReachedTheApp(report, app: "appends-electron")
    }
}
