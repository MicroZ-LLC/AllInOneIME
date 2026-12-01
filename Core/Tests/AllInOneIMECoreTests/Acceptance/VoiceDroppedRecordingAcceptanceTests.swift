import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance tests for what a click or the focus leaving does to voice input (0.7.7; the owner's decisions
// of 2026-12-01), written from the decisions' text only:
//
// While the user still holds the right Command and talks (dictation is listening), a mouse click, or the focus leaving
// the field (Command-Tab, say), drops the recording: nothing of what was heard goes into the field, then or later, when
// the key is let go or a transcript arrives. After the key was let go normally, a click before the transcript arrives
// does not lose the transcript.
//
// These send the session what the Mac shell sends it: a click as `SessionEvent.pointerDown`, the focus leaving as
// `SessionEvent.blur`. The shell's own answer to "was a button clicked" (`SessionServices.pointerUsedWithin`) says no
// throughout, so that the events alone decide (VoiceRightCommandAcceptanceTests has that answer's side). The rig is
// that file's.
//
// Not reachable here (the shell's): that the Mac tells the input method of a click in another app's window, and that
// the recognizer throws its recording away when asked to.

@Suite("Voice input: a click or the focus leaving drops the recording")
struct VoiceDroppedRecordingAcceptanceTests {
    /// What takes the user away while the right Command is still held.
    enum Away: String, CaseIterable, Sendable {
        case click, focusLeaves

        var event: SessionEvent { self == .click ? .pointerDown : .blur }
    }

    /// What comes after: the key let go where the session sees it and then the recognizer's transcript, the transcript
    /// before the key is let go, or the transcript alone (the key let go in another app, unseen).
    enum Later: String, CaseIterable, Sendable {
        case releaseThenTranscript, transcriptThenRelease, transcriptOnly
    }

    /// Every way a click or a leave can be followed.
    static let cases: [(Away, Later)] = Away.allCases.flatMap { away in Later.allCases.map { (away, $0) } }

    /// The right Command held until dictation listens and has heard "hello world": the dictation's id.
    private func listening(_ rig: VoiceRig) throws -> Int {
        rig.press(.right, .command)
        rig.wait(1)
        let id = try #require(rig.dictation, "no dictation started")
        rig.host.send(.voice(.text("hello world", id: id)))
        #expect(rig.host.composer.voice != .off, "listening")
        return id
    }

    private func nothingWentIn(_ rig: VoiceRig, _ when: String) {
        #expect(rig.host.document.isEmpty, "\(when): \(rig.host.document)")
        #expect(rig.host.composer.draft.isEmpty, "\(when): \(rig.host.composer.draft)")
    }

    @Test(arguments: cases)
    func whileTheKeyIsHeldAClickOrTheFocusLeavingDropsTheRecording(_ away: Away, _ later: Later) throws {
        let rig = VoiceRig()
        let id = try listening(rig)
        rig.wait(0.5)
        rig.host.send(away.event)
        nothingWentIn(rig, "at the \(away)")
        #expect(rig.host.composer.voice == .off, "still recording after the \(away)")
        #expect(rig.dictationEnded, "the recognizer still listens: \(rig.host.platformActions)")
        // Later: the key is let go, the recognizer still answers.
        rig.wait(0.5)
        switch later {
        case .releaseThenTranscript:
            rig.release(.right, .command)
            nothingWentIn(rig, "at the release")
            rig.host.send(.voice(.finished("hello world", id: id)))
        case .transcriptThenRelease:
            rig.host.send(.voice(.text("hello world again", id: id)))
            rig.host.send(.voice(.finished("hello world again", id: id)))
            nothingWentIn(rig, "at the transcript")
            rig.release(.right, .command)
        case .transcriptOnly:
            rig.world.held = []
            rig.host.send(.voice(.finished("hello world", id: id)))
        }
        rig.wait(1)
        nothingWentIn(rig, "later")
        #expect(rig.host.composer.voice == .off && !rig.host.composer.isComposing)
    }

    /// Back in the field after the focus left it (Command-Tab and back), with the transcript coming only then: still
    /// nothing of it goes in.
    @Test func backInTheFieldALateTranscriptOfTheDroppedRecordingStillPutsNothingIn() throws {
        let rig = VoiceRig()
        let id = try listening(rig)
        rig.host.send(.blur)
        rig.world.held = []  // let go in the other app
        rig.wait(1)
        rig.host.focus()
        rig.host.send(.voice(.finished("hello world", id: id)))
        rig.wait(1)
        nothingWentIn(rig, "back in the field")
        #expect(rig.host.composer.voice == .off && !rig.host.composer.isComposing)
    }

    /// The key let go normally: what was said is the user's, and a click before the recognizer answers doesn't lose it.
    @Test func afterTheKeyWasLetGoAClickBeforeTheTranscriptArrivesDoesNotLoseIt() throws {
        let rig = VoiceRig()
        let id = try listening(rig)
        rig.wait(0.5)
        rig.release(.right, .command)
        #expect(rig.dictationStopped, "\(rig.host.platformActions)")
        rig.wait(0.1)
        rig.host.send(.pointerDown)
        rig.host.send(.voice(.finished("hello world", id: id)))
        rig.wait(1)
        #expect(rig.host.document == "hello world", "\(rig.host.document)")
    }
}
