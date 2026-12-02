import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance tests for a recording while the user goes away from the Mac (a review round of voice input),
// written from the specification only (the rig: VoiceRig.swift):
// R5. The screen locking (`com.apple.screenIsLocked`), the displays sleeping, the Mac going to sleep, and the user session
//     being switched away from each cancel a running recording, held or hands-free, as the focus leaving does: the
//     microphone is released, nothing heard goes in even when the final text arrives later, and releasing fn afterwards
//     stops nothing. `InputSession.userAway()` does nothing when nothing records. No time or silence limit ends a
//     recording.
// The Mac's shell observes those four and tells the session through `InputSession.userAway()` (FakeHost.userAway): that
// entry point is what is reachable here; the notifications themselves, the recognizer and the microphone are not.

@Suite("Voice input: away from the Mac")
struct VoiceAwayAcceptanceTests {
    @Test(arguments: VoiceStart.allCases, [false, true])
    func awayARecordingIsCancelledAndNothingHeardGoesInEvenLater(_ start: VoiceStart, _ withCommand: Bool) throws {
        let rig = VoiceRig()
        if withCommand { rig.improveDraft() }
        let draft = rig.host.composer.draft
        let id = try start == .hold ? rig.listen() : rig.listenHandsFree()
        rig.host.send(.voice(.text("hello world", id: id)))
        rig.host.userAway()
        #expect(rig.cancels == 1 && rig.stops == 0, "\(start): \(rig.host.platformActions)")
        #expect(rig.host.platformActions.contains(.cancelVoice(id: id)), "\(start): \(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .off && !rig.host.composer.listensHandsFree, "\(start): \(rig.host.composer.voice)")
        #expect(rig.host.document.isEmpty && rig.host.composer.draft == draft, "\(start): \(rig.host.document) \(rig.host.composer.draft)")
        // Back at the Mac: fn let go (a hold's), the recognizer's final text arriving late.
        rig.wait(5)
        if start == .hold { rig.releaseFn() }
        #expect(rig.stops == 0 && rig.cancels == 1, "\(start): fn's release stopped something: \(rig.host.platformActions)")
        rig.host.send(.voice(.finished("hello world", id: id)))
        rig.wait(1)
        #expect(rig.host.document.isEmpty, "\(start): \(rig.host.document)")
        #expect(rig.host.composer.draft == draft && !rig.host.composer.draft.contains("hello world"), "\(rig.host.composer.draft)")
        #expect(rig.host.composer.voice == .off && rig.starts == 1, "\(start): \(rig.host.platformActions)")
        #expect(rig.model.requests.isEmpty, "\(start): the command ran")
    }

    /// What is there when the user goes away with nothing recording.
    enum NothingRecords: String, CaseIterable, Sendable {
        case idle, pinyinTyped, commandDraft
        /// A recording stopped and waiting for its final text (the pair tapped again, fn let go): no longer recording.
        case handsFreeStopped, holdReleased
    }

    @Test(arguments: NothingRecords.allCases)
    func awayWithNothingRecordingDoesNothing(_ state: NothingRecords) throws {
        let rig = VoiceRig()
        var id: Int?
        switch state {
        case .idle: break
        case .pinyinTyped: rig.host.type("ni")
        case .commandDraft: rig.improveDraft()
        case .handsFreeStopped: id = try rig.record(.handsFreeStopped)
        case .holdReleased: id = try rig.record(.holdReleased)
        }
        let (outputs, voice) = (rig.host.outputs.count, rig.host.composer.voice)
        let (draft, preedit, panel) = (rig.host.composer.draft, rig.host.preedit, rig.host.panel)
        rig.host.userAway()
        #expect(rig.host.outputs.count == outputs, "\(state): \(rig.host.outputs.dropFirst(outputs))")
        #expect(rig.host.composer.voice == voice && rig.host.composer.draft == draft && rig.host.preedit == preedit,
                "\(state): \(rig.host.composer.voice), \(rig.host.composer.draft), \(rig.host.preedit)")
        #expect(rig.host.panel == panel, "\(state): the panel changed")
        // A recording that was waiting for its final text still gets it.
        if let id {
            rig.host.send(.voice(.finished("hello world", id: id)))
            #expect(rig.host.document == "hello world" && rig.host.composer.voice == .off, "\(state): \(rig.host.document)")
            #expect(rig.cancels == 0, "\(state): \(rig.host.platformActions)")
        }
    }

    /// No time or silence limit: a recording, held or hands-free, that heard nothing at all or something then nothing,
    /// goes on through an hour, whatever timer comes due.
    @Test(arguments: VoiceStart.allCases, [false, true])
    func noTimeOrSilenceEndsARecording(_ start: VoiceStart, _ heardSomething: Bool) throws {
        let rig = VoiceRig()
        let id = try start == .hold ? rig.listen() : rig.listenHandsFree()
        let heard = heardSomething ? "hello world" : ""
        if heardSomething { rig.host.send(.voice(.text(heard, id: id))) }
        for seconds in [0.45, 1, 2, 5, 10, 30, 60, 300, 600, 3600] as [TimeInterval] {
            rig.wait(seconds)
            rig.host.fireTimers()  // every timer started so far, due or not
        }
        #expect(rig.host.composer.voice == .listening(id: id, text: heard), "\(start): \(rig.host.composer.voice)")
        #expect(rig.starts == 1 && !rig.dictationEnded, "\(start): \(rig.host.platformActions)")
        #expect(rig.host.composer.listensHandsFree == (start == .pair))
    }
}
