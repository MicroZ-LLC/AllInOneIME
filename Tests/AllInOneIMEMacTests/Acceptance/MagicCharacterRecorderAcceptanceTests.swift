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
        #expect(!recorder.keyDown(keyCode: 50, characters: "~", modifiers: .shift, isRepeat: false))
        #expect(!recorder.keyDown(keyCode: Self.escape, characters: "", modifiers: [], isRepeat: false))
        #expect(recorder.state == .idle)
    }

    @Test func startingMovesToRecording() {
        #expect(Self.recording().state == .recording)
    }

    @Test func aTypedOfferedCharacterIsRecorded() {
        var recorder = Self.recording()
        #expect(recorder.keyDown(keyCode: 50, characters: "~", modifiers: .shift, isRepeat: false))
        #expect(recorder.state == .recorded("~"))
    }

    @Test(arguments: Config.commandTriggers)
    func everyOfferedCharacterIsRecorded(character: String) {
        var recorder = Self.recording()
        #expect(recorder.keyDown(keyCode: 18, characters: character, modifiers: [], isRepeat: false))
        #expect(recorder.state == .recorded(character))
    }

    @Test func aLetterIsRefusedAsNotASymbol() {
        var recorder = Self.recording()
        #expect(recorder.keyDown(keyCode: 0, characters: "a", modifiers: [], isRepeat: false))
        #expect(recorder.state == .refused("a", .notASymbol))
    }

    @Test func aSymbolThatIsNotOfferedIsRefused() {
        var recorder = Self.recording()
        #expect(recorder.keyDown(keyCode: 42, characters: "|", modifiers: .shift, isRepeat: false))
        #expect(recorder.state == .refused("|", .notOffered("|")))
    }

    @Test func aSymbolNeededForTypingIsRefused() {
        var recorder = Self.recording()
        #expect(recorder.keyDown(keyCode: 27, characters: "-", modifiers: [], isRepeat: false))
        #expect(recorder.state == .refused("-", .typingSymbol("-")))
    }

    @Test(arguments: [Modifiers.command, .control, [.command, .shift], [.control, .option]])
    func aKeyWithCommandOrControlIsSwallowedAndStillRecording(modifiers: Modifiers) {
        var recorder = Self.recording()
        #expect(recorder.keyDown(keyCode: 50, characters: "~", modifiers: modifiers, isRepeat: false))
        #expect(recorder.state == .recording)
    }

    @Test func aRepeatIsSwallowedAndIgnored() {
        var recorder = Self.recording()
        #expect(recorder.keyDown(keyCode: 50, characters: "~", modifiers: .shift, isRepeat: true))
        #expect(recorder.keyDown(keyCode: Self.escape, characters: "", modifiers: [], isRepeat: true))
        #expect(recorder.state == .recording)
    }

    @Test func escapeCancels() {
        var recorder = Self.recording()
        #expect(recorder.keyDown(keyCode: Self.escape, characters: "\u{1B}", modifiers: [], isRepeat: false))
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
        #expect(!recorder.keyDown(keyCode: 19, characters: "@", modifiers: .shift, isRepeat: false))
        #expect(recorder.state == .recorded("~"))
        recorder.start()
        #expect(recorder.state == .recording)
        #expect(recorder.keyDown(keyCode: 19, characters: "@", modifiers: .shift, isRepeat: false))
        #expect(recorder.state == .recorded("@"))
    }

    @Test func afterARefusalAndACancelStartingAgainRecords() {
        var recorder = Self.recording()
        recorder.keyDown(keyCode: 0, characters: "a", modifiers: [], isRepeat: false)
        recorder.start()
        #expect(recorder.state == .recording)
        recorder.keyDown(keyCode: Self.escape, characters: "", modifiers: [], isRepeat: false)
        #expect(!recorder.keyDown(keyCode: 50, characters: "~", modifiers: .shift, isRepeat: false))
        recorder.start()
        #expect(recorder.state == .recording)
    }
}
