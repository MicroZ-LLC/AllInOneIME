import AllInOneIMECore
import Foundation
import Testing

@testable import AllInOneIMEMac

struct MagicChordRecorderAcceptanceTests {
    static let optionSpace = KeyShortcut(keyCode: 0x31, modifiers: .option, name: "⌥Space")

    static func recording(hearsBelow: Bool = false) -> MagicChordRecorder {
        var recorder = MagicChordRecorder(hearsBelow: hearsBelow)
        recorder.start()
        return recorder
    }

    @Test func oneModifierAndOneKeyIsRecorded() {
        var recorder = Self.recording()
        recorder.flagsChanged([.option])
        let taken = recorder.keyDown(keyCode: 0x31, usage: 0x2C, modifiers: [.option], characters: "\u{00A0}", isRepeat: false)
        #expect(taken, "the settings window must not get the key")
        #expect(recorder.state == .recorded(Self.optionSpace), "\(recorder.state)")
    }

    @Test func escCancels() {
        var recorder = Self.recording()
        recorder.keyDown(keyCode: 0x35, usage: 0x29, modifiers: [], characters: "\u{1B}", isRepeat: false)
        #expect(recorder.state == .cancelled, "\(recorder.state)")

        var withOption = Self.recording()
        withOption.keyDown(keyCode: 0x35, usage: 0x29, modifiers: [.option], characters: "\u{1B}", isRepeat: false)
        if case .recorded = withOption.state { return }
        Issue.record("⌥Esc is recorded and refused later, not a cancel: \(withOption.state)")
    }

    @Test func aKeyWithoutAModifierIsRecordedForItsReason() throws {
        var recorder = Self.recording()
        recorder.keyDown(keyCode: 0x31, usage: 0x2C, modifiers: [], characters: " ", isRepeat: false)
        guard case let .recorded(chord) = recorder.state else {
            Issue.record("a key alone is recorded: \(recorder.state)")
            return
        }
        #expect(chord.keyCode == 0x31 && chord.usage == 0x2C && chord.modifiers.isEmpty)
        #expect(MagicChord.problem(chord, actionKey: nil) == .noModifier)
    }

    @Test func aKeyHeardBelowThatNeverCameIsTakenByAnotherApp() {
        var recorder = Self.recording(hearsBelow: true)
        recorder.flagsChanged([.option])
        recorder.heardBelow(keyCode: 0x31, usage: 0x2C, modifiers: [.option], characters: " ")
        recorder.flagsChanged([])
        #expect(recorder.state == .unseen(Self.optionSpace), "\(recorder.state)")
    }

    @Test func aLoneModifierTapIsNothingWhenTheTapHears() {
        var recorder = Self.recording(hearsBelow: true)
        recorder.flagsChanged([.option])
        recorder.flagsChanged([])
        #expect(recorder.state == .recording, "\(recorder.state)")
    }

    @Test func withoutTheTapAModifierWithoutAKeyIsSaidToBeTaken() {
        var recorder = Self.recording(hearsBelow: false)
        recorder.flagsChanged([.option])
        recorder.flagsChanged([])
        #expect(recorder.state == .unseen(nil), "\(recorder.state)")
    }

    @Test func repeatsAndEventsOutsideRecordingAreIgnored() {
        var recorder = Self.recording()
        recorder.flagsChanged([.option])
        let repeated = recorder.keyDown(keyCode: 0x31, usage: 0x2C, modifiers: [.option], characters: "\u{00A0}", isRepeat: true)
        #expect(repeated && recorder.state == .recording, "\(recorder.state)")

        var idle = MagicChordRecorder(hearsBelow: true)
        let taken = idle.keyDown(keyCode: 0x31, usage: 0x2C, modifiers: [.option], characters: "\u{00A0}", isRepeat: false)
        #expect(!taken && idle.state == .idle, "\(idle.state)")
        idle.flagsChanged([.option])
        idle.flagsChanged([])
        #expect(idle.state == .idle, "\(idle.state)")
    }
}
