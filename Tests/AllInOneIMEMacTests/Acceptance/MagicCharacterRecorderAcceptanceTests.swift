import AllInOneIMECore
import Testing

@testable import AllInOneIMEMac

struct MagicCharacterRecorderAcceptanceTests {
    static let escape: UInt16 = 0x35

    static func recording() -> MagicCharacterRecorder {
        var recorder = MagicCharacterRecorder()
        recorder.start()
        return recorder
    }

    @Test func aNewRecorderIsIdleAndIgnoresEveryKey() {
        var recorder = MagicCharacterRecorder()
        #expect(recorder.state == .idle)
        let taken1 = recorder.keyDown(keyCode: 50, characters: "~", modifiers: .shift, isRepeat: false)
        #expect(!taken1)
        let taken2 = recorder.keyDown(keyCode: Self.escape, characters: "", modifiers: [], isRepeat: false)
        #expect(!taken2)
        #expect(recorder.state == .idle)
    }

    @Test func startingMovesToRecording() {
        #expect(Self.recording().state == .recording)
    }

    @Test func aTypedOfferedCharacterIsRecorded() {
        var recorder = Self.recording()
        let taken3 = recorder.keyDown(keyCode: 50, characters: "~", modifiers: .shift, isRepeat: false)
        #expect(taken3)
        #expect(recorder.state == .recorded("~"))
    }

    @Test(arguments: Config.commandTriggers)
    func everyOfferedCharacterIsRecorded(character: String) {
        var recorder = Self.recording()
        let taken4 = recorder.keyDown(keyCode: 18, characters: character, modifiers: [], isRepeat: false)
        #expect(taken4)
        #expect(recorder.state == .recorded(character))
    }

    @Test func aLetterIsRefusedAsNotASymbol() {
        var recorder = Self.recording()
        let taken5 = recorder.keyDown(keyCode: 0, characters: "a", modifiers: [], isRepeat: false)
        #expect(taken5)
        #expect(recorder.state == .refused("a", .notASymbol))
    }

    @Test func aSymbolThatIsNotOfferedIsRefused() {
        var recorder = Self.recording()
        let taken6 = recorder.keyDown(keyCode: 42, characters: "|", modifiers: .shift, isRepeat: false)
        #expect(taken6)
        #expect(recorder.state == .refused("|", .notOffered("|")))
    }

    @Test func aSymbolNeededForTypingIsRefused() {
        var recorder = Self.recording()
        let taken7 = recorder.keyDown(keyCode: 27, characters: "-", modifiers: [], isRepeat: false)
        #expect(taken7)
        #expect(recorder.state == .refused("-", .typingSymbol("-")))
    }

    @Test(arguments: [Modifiers.command, .control, [.command, .shift], [.control, .option]])
    func aKeyWithCommandOrControlIsSwallowedAndStillRecording(modifiers: Modifiers) {
        var recorder = Self.recording()
        let taken8 = recorder.keyDown(keyCode: 50, characters: "~", modifiers: modifiers, isRepeat: false)
        #expect(taken8)
        #expect(recorder.state == .recording)
    }

    @Test func aRepeatIsSwallowedAndIgnored() {
        var recorder = Self.recording()
        let taken9 = recorder.keyDown(keyCode: 50, characters: "~", modifiers: .shift, isRepeat: true)
        #expect(taken9)
        let taken10 = recorder.keyDown(keyCode: Self.escape, characters: "", modifiers: [], isRepeat: true)
        #expect(taken10)
        #expect(recorder.state == .recording)
    }

    @Test func escapeCancels() {
        var recorder = Self.recording()
        let taken11 = recorder.keyDown(keyCode: Self.escape, characters: "\u{1B}", modifiers: [], isRepeat: false)
        #expect(taken11)
        #expect(recorder.state == .cancelled)
    }

    @Test func cancelWhileRecordingCancels() {
        var recorder = Self.recording()
        recorder.cancel()
        #expect(recorder.state == .cancelled)
    }

    @Test func cancelWhileIdleChangesNothing() {
        var recorder = MagicCharacterRecorder()
        recorder.cancel()
        #expect(recorder.state == .idle)
    }

    @Test func afterARecordedCharacterKeysAreIgnoredUntilStartedAgain() {
        var recorder = Self.recording()
        recorder.keyDown(keyCode: 50, characters: "~", modifiers: .shift, isRepeat: false)
        let taken12 = recorder.keyDown(keyCode: 19, characters: "@", modifiers: .shift, isRepeat: false)
        #expect(!taken12)
        #expect(recorder.state == .recorded("~"))
        recorder.start()
        #expect(recorder.state == .recording)
        let taken13 = recorder.keyDown(keyCode: 19, characters: "@", modifiers: .shift, isRepeat: false)
        #expect(taken13)
        #expect(recorder.state == .recorded("@"))
    }

    @Test func afterARefusalAndACancelStartingAgainRecords() {
        var recorder = Self.recording()
        recorder.keyDown(keyCode: 0, characters: "a", modifiers: [], isRepeat: false)
        recorder.start()
        #expect(recorder.state == .recording)
        recorder.keyDown(keyCode: Self.escape, characters: "", modifiers: [], isRepeat: false)
        let taken14 = recorder.keyDown(keyCode: 50, characters: "~", modifiers: .shift, isRepeat: false)
        #expect(!taken14)
        recorder.start()
        #expect(recorder.state == .recording)
    }
}
