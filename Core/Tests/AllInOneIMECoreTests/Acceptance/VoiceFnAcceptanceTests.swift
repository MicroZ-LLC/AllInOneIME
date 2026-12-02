import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance tests for voice input's key on the Mac (0.7.7), written from the specification only: the fn
// (Globe) key held on its own; the right Command no longer starts voice, it is a plain Command key. The points, as each
// test names them:
// S1. The system tells the input method of fn as one modifier change whose key is `.function` (key code 0x3F); while it
//     is held the modifiers contain `.function`, after its release they don't; fn has no left or right.
// S2. With voice on in the settings and speech recognition available, fn held alone for about 0.45 s or longer starts
//     recording; held 0.1, 0.25 or 0.35 s it doesn't. Letting go ends it and the words go into the field. A quick tap
//     records nothing; it shows the notice "按住 fn 说话" / "Hold fn to talk" only where macOS itself does nothing on fn
//     (the shell's fact `SessionServices.fnKeyAction` reads `.nothing`; B1, which the rig sets so by default); with any
//     other fact, or none, it says nothing (VoiceFnTapNoticeAcceptanceTests.swift has the rest of B1).
// S3. Before the start, any of these means no recording and no notice: another key (one the input method sees, or one
//     only the system sees, which the services' `keyPressedWithin` reflects); another modifier joining; a mouse button;
//     pointer movement. But ⌃ joining fn is the hands-free pair (A6, which replaces S3's "Control joins"): no hold
//     recording, and the pair's hands-free dictation starts when the first of them is let go
//     (VoiceHandsFreeAcceptanceTests.swift has the pair).
// S4. Between the start and the release, a key or a click: at the release the recording is dropped and nothing goes in.
// S5. While held: Esc cancels; Return (no modifier, or the keypad Enter) stops and sends once recognized where a
//     command draft is there to run. (A click or the focus leaving: VoiceDroppedRecordingAcceptanceTests.swift.)
// S6. The left and right Command are plain Command keys: held alone they start nothing, and letting go shows no notice.
//     The right Option doesn't start voice; its shape-code tap is unchanged.
// S7. With the voice setting off, nothing happens on fn.
// S8. The stored setting `voiceInputOn` is the switch (default off); the older key `voiceInput` is ignored and no
//     longer written.
// (The footers and the panel: VoicePanelMarkAcceptanceTests.swift.) The rig, and what is out of reach here:
// VoiceRig.swift.

@Suite("Voice input on fn")
struct VoiceFnAcceptanceTests {
    // MARK: S1 — fn as the system tells it

    @Test func fnIsTheModifierChangeOfKeyCode0x3F() {
        #expect(VirtualKey.function == 0x3F)
        #expect(MacKeyCodes.key(0x3F) == .function)
        #expect(Key.function.modifierKind == nil, "fn has no side: it is no modifier kind's left or right key")
    }

    // MARK: S2 — held alone about 0.45 s it records, let go it ends and the words go in; a tap says how

    @Test func holdingFnAloneStartsDictationAndLettingGoEndsIt() {
        let rig = VoiceRig()
        rig.pressFn()
        rig.wait(1)
        #expect(rig.dictationStarted, "\(rig.host.platformActions)")
        #expect(rig.host.composer.voice != .off, "listening")
        rig.releaseFn()
        #expect(rig.dictationStopped, "\(rig.host.platformActions)")
    }

    @Test(arguments: [0.1, 0.25, 0.35])
    func fnHeldForLessThanAboutHalfASecondStartsNothing(_ seconds: TimeInterval) {
        let rig = VoiceRig()
        rig.pressFn()
        rig.wait(seconds)
        #expect(!rig.dictationStarted, "after \(seconds) s: \(rig.host.platformActions)")
        rig.releaseFn()
        rig.wait(1)
        #expect(!rig.dictationStarted && rig.host.composer.voice == .off)
    }

    @Test(arguments: [0.5, 0.6, 2.0])
    func fnHeldForAboutHalfASecondOrLongerStartsDictation(_ seconds: TimeInterval) {
        let rig = VoiceRig()
        rig.pressFn()
        rig.wait(seconds)
        #expect(rig.dictationStarted, "after \(seconds) s: \(rig.host.platformActions)")
    }

    /// B1: the notice only where macOS does nothing on fn (`.nothing`); with any other fact, or none, nothing is said.
    @Test(arguments: ["zh", "en"], VoiceRig.FnFact.allCases)
    func aQuickTapOfFnRecordsNothingAndSaysHoldFnToTalkOnlyWhereMacOSDoesNothingOnFn(_ ui: String,
                                                                                    _ fact: VoiceRig.FnFact) throws {
        let rig = VoiceRig(ui: ui)
        rig.world.fnKeyAction = fact.value  // B1.3: `.nothing` for the notice
        let start = rig.host.outputs.count
        rig.pressFn()
        rig.wait(0.1)
        rig.releaseFn()
        rig.wait(1)
        #expect(!rig.dictationStarted, "\(fact): \(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .off && rig.host.document.isEmpty)
        let said = try #require(VoiceRig.holdToTalk[ui])
        if fact == .nothing {
            #expect(rig.notices(since: start).contains(said), "\(rig.notices(since: start))")
        } else {
            #expect(rig.notices(since: start).isEmpty, "\(fact): \(rig.notices(since: start))")
        }
    }

    @Test func withNothingJoiningTheWordsGoInAtTheRelease() throws {
        let rig = VoiceRig()
        let id = try rig.listen()
        rig.host.send(.voice(.text("hello world", id: id)))
        rig.wait(0.5)
        rig.releaseFn()
        #expect(rig.dictationStopped, "\(rig.host.platformActions)")
        rig.host.send(.voice(.finished("hello world", id: id)))
        #expect(rig.host.document == "hello world", "\(rig.host.document)")
    }

    // MARK: S3 — anything joining fn before the start: no recording, no notice

    /// What joins fn before dictation starts.
    enum Before: String, CaseIterable, Sendable {
        /// fn-← (Home), handed to the input method.
        case keyTheInputMethodSees
        /// A fn shortcut the system takes (fn-F, full screen): only the shell can tell a key went down.
        case keyOnlySystemSees
        case shiftJoins, optionJoins, rightCommandJoins
        /// The left Command held first, fn pressed with it.
        case fnWithCommandAlreadyHeld
        /// A button clicked in another app's window (the shell can tell), or in the field (the session is told too).
        case clickElsewhere, clickInTheField
        case pointerMoves
    }

    /// fn let go before the 0.45 s (a tap but for what joined it), or held well past them.
    @Test(arguments: Before.allCases, [0.3, 1.5])
    func anythingJoiningFnBeforeTheStartMeansNoRecordingAndNoNotice(_ joined: Before, _ heldFor: TimeInterval) {
        let rig = VoiceRig()
        if joined == .fnWithCommandAlreadyHeld {
            rig.press(.left, .command)
            rig.wait(0.05)
        }
        let start = rig.host.outputs.count
        rig.pressFn()
        rig.wait(0.05)
        switch joined {
        case .keyTheInputMethodSees: rig.host.press(KeyEvent(keyCode: VirtualKey.home, characters: "\u{F729}"))
        case .keyOnlySystemSees: rig.world.keyPressedMeanwhile = true
        case .shiftJoins: rig.press(.left, .shift)
        case .optionJoins: rig.press(.left, .option)
        case .rightCommandJoins: rig.press(.right, .command)
        case .fnWithCommandAlreadyHeld: break
        case .clickElsewhere: rig.world.clickedMeanwhile = true
        case .clickInTheField:
            rig.world.clickedMeanwhile = true
            rig.host.send(.pointerDown)
        case .pointerMoves: rig.world.pointerMovedMeanwhile = true
        }
        rig.wait(heldFor - 0.05)
        #expect(!rig.dictationStarted, "held \(heldFor) s: \(rig.host.platformActions)")
        rig.releaseFn()
        for kind in Key.ModifierKind.allCases {
            for side in [Key.Side.left, .right] where rig.world.held.contains(Modifiers.side(side, of: kind)) {
                rig.release(side, kind)
            }
        }
        rig.wait(1)
        #expect(!rig.dictationStarted && rig.host.composer.voice == .off, "\(rig.host.platformActions)")
        #expect(rig.notices(since: start).isEmpty, "held \(heldFor) s: \(rig.notices(since: start))")
    }

    /// ⌃ joining fn before the start (S3's "Control joins", now A6): no hold recording however long they are held, and
    /// letting go of fn, the first of them up, starts the pair's hands-free dictation; nothing is said.
    @Test(arguments: [Key.Side.left, .right], [0.3, 1.5])
    func controlJoiningFnBeforeTheStartIsThePairsTapNotAHold(_ side: Key.Side, _ heldFor: TimeInterval) {
        let rig = VoiceRig()
        let start = rig.host.outputs.count
        rig.pressFn()
        rig.wait(0.05)
        rig.press(side, .control)
        rig.wait(heldFor - 0.05)
        #expect(!rig.dictationStarted, "a hold recorded, held \(heldFor) s: \(rig.host.platformActions)")
        rig.releaseFn()
        #expect(rig.starts == 1 && rig.host.composer.listensHandsFree, "\(rig.host.platformActions)")
        rig.release(side, .control)
        rig.wait(1)
        #expect(rig.starts == 1 && !rig.dictationEnded, "\(rig.host.platformActions)")
        #expect(rig.notices(since: start).isEmpty && rig.noticesAlone(since: start).isEmpty, "\(rig.notices(since: start))")
    }

    // MARK: S4 — a key or a click between the start and the release drops the recording

    /// What joins fn once it records: a key the app or the system took (the shell alone can tell), a key handed to the
    /// input method (fn-←, Home), a mouse button.
    enum Joined: String, CaseIterable, Sendable {
        case keyTheAppTook, keyHandedToTheInputMethod, click
    }

    @Test(arguments: Joined.allCases)
    func aKeyOrAClickBetweenTheStartAndTheReleaseDropsTheRecording(_ joined: Joined) throws {
        let rig = VoiceRig()
        let id = try rig.listen()
        rig.host.send(.voice(.text("hello world", id: id)))
        switch joined {
        case .keyTheAppTook: rig.world.keyPressedMeanwhile = true
        case .keyHandedToTheInputMethod: rig.host.press(KeyEvent(keyCode: VirtualKey.home, characters: "\u{F729}"))
        case .click: rig.world.clickedMeanwhile = true
        }
        rig.wait(0.5)
        rig.releaseFn()
        #expect(rig.dictationEnded, "the recognizer still listens: \(rig.host.platformActions)")
        // Whatever the recognizer still answers with, nothing goes in.
        rig.host.send(.voice(.finished("hello world", id: id)))
        rig.wait(1)
        #expect(rig.host.document.isEmpty, "\(rig.host.document)")
        #expect(rig.host.composer.voice == .off && !rig.host.composer.isComposing)
        #expect(rig.host.composer.draft.isEmpty, "\(rig.host.composer.draft)")
    }

    // MARK: S5 — while held: Esc cancels; Return sends once recognized

    @Test func escWhileFnIsHeldCancels() throws {
        let rig = VoiceRig()
        let id = try rig.listen()
        rig.host.send(.voice(.text("hello world", id: id)))
        rig.host.press(FakeHost.escape)
        #expect(rig.host.composer.voice == .off, "\(rig.host.composer.voice)")
        #expect(rig.dictationCancelled, "\(rig.host.platformActions)")
        rig.wait(0.5)
        rig.releaseFn()
        rig.host.send(.voice(.finished("hello world", id: id)))
        rig.wait(1)
        #expect(rig.host.document.isEmpty && rig.host.composer.draft.isEmpty, "\(rig.host.document)")
        #expect(rig.host.composer.voice == .off)
    }

    /// Return as fn's events leave it: no modifier on the key (fn is never on a key's), or the keypad's Enter.
    enum Enter: String, CaseIterable, Sendable {
        case returnKey, keypadEnter

        var event: KeyEvent {
            self == .returnKey ? KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r")
                : KeyEvent(keyCode: VirtualKey.keypadEnter, characters: "\u{3}")
        }
    }

    @Test(arguments: Enter.allCases)
    func returnWhileFnIsHeldStopsAndSendsOnceRecognized(_ enter: Enter) throws {
        let rig = VoiceRig()
        rig.improveDraft()
        let id = try rig.listen()
        rig.host.send(.voice(.text("hello world", id: id)))
        rig.host.press(enter.event)
        #expect(rig.stops == 1, "not stopped: \(rig.host.platformActions)")
        #expect(rig.host.composer.actsAfterVoice, "not set to run once recognized")
        rig.wait(0.2)
        rig.releaseFn()
        #expect(rig.stops == 1, "stopped again at the release: \(rig.host.platformActions)")
        #expect(rig.model.requests.isEmpty, "sent before the words were recognized")
        rig.host.send(.voice(.finished("hello world", id: id)))
        rig.host.settle(timeout: 15) { !rig.model.requests.isEmpty }
        let asked = rig.model.requests.map(PasswordFieldRig.requestText)
        #expect(asked.contains { $0.contains("hello world") }, "\(asked)")
    }
}

extension VoiceFnAcceptanceTests {
    // MARK: S6 — the Commands are plain; the right Option isn't voice's

    /// Each Command held alone: tapped (0.1 s), or held a while.
    @Test(arguments: [Key.Side.left, .right], [0.1, 3.0])
    func eitherCommandHeldAloneStartsNothingAndLettingGoSaysNothing(_ side: Key.Side, _ seconds: TimeInterval) {
        let rig = VoiceRig()
        let start = rig.host.outputs.count
        rig.press(side, .command)
        rig.wait(seconds)
        #expect(!rig.dictationStarted, "\(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .off)
        rig.release(side, .command)
        rig.wait(1)
        #expect(!rig.dictationStarted && rig.host.composer.voice == .off)
        #expect(rig.notices(since: start).isEmpty, "\(rig.notices(since: start))")
    }

    /// ⌘C with either Command: handed to the input method (the shell's own check of keys pressed telling nothing), or
    /// taken by the app's menu before it (the shell can still tell a key went down).
    @Test(arguments: [Key.Side.left, .right], [true, false])
    func aCommandShortcutStartsNothing(_ side: Key.Side, _ keySeenByTheInputMethod: Bool) {
        let rig = VoiceRig()
        rig.press(side, .command)
        rig.wait(0.05)
        if keySeenByTheInputMethod {
            rig.host.press(KeyEvent(keyCode: 0x08, characters: "c", charactersIgnoringModifiers: "c",
                                    modifiers: .command))
        } else {
            rig.world.keyPressedMeanwhile = true
        }
        rig.wait(1)
        #expect(!rig.dictationStarted, "\(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .off)
        rig.release(side, .command)
        #expect(!rig.dictationStarted)
    }

    @Test func holdingOrTappingTheRightOptionStartsNoDictation() {
        let rig = VoiceRig()
        rig.press(.right, .option)
        rig.wait(1)
        rig.wait(2)
        #expect(!rig.dictationStarted, "held: \(rig.host.platformActions)")
        rig.release(.right, .option)
        rig.press(.right, .option)
        rig.wait(0.05)
        rig.release(.right, .option)
        rig.wait(1)
        #expect(!rig.dictationStarted, "tapped: \(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .off)
    }

    @Test func aTapOfTheRightOptionWhilePinyinIsTypedWithShapeCodesStillTypesTheMarker() {
        let rig = VoiceRig(shapeCode: "moqi")
        rig.host.type("yu")
        #expect(rig.engine.rawInput == "yu")
        rig.press(.right, .option)
        rig.wait(0.05)
        rig.release(.right, .option)
        rig.wait(1)
        #expect(rig.engine.rawInput == "yu`", "the shape-code marker")
        #expect(!rig.dictationStarted)
    }

    // MARK: S7 — the voice setting off: nothing on fn

    /// fn tapped, or held a while.
    @Test(arguments: [0.1, 3.0])
    func withVoiceOffInSettingsFnDoesNothing(_ seconds: TimeInterval) {
        let rig = VoiceRig(voiceInput: false)
        let start = rig.host.outputs.count
        rig.pressFn()
        rig.wait(seconds)
        rig.releaseFn()
        rig.wait(1)
        #expect(!rig.dictationStarted, "\(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .off && !rig.host.composer.isComposing)
        let notices = rig.host.outputs.dropFirst(start).filter { if case .notice = $0 { true } else { false } }
        #expect(notices.isEmpty && rig.notices(since: start).isEmpty, "\(notices)")
    }

    // MARK: S8 — `voiceInputOn`, off by default; the older `voiceInput` ignored and no longer written

    /// The settings of a user who never touched the switch, and of one whose file an earlier version wrote: every one
    /// of those holds `"voiceInput": true`, the old default.
    @Test(arguments: ["{}", #"{"voiceInput":true}"#])
    func voiceInputIsOffUnlessTurnedOnInThisVersion(_ file: String) throws {
        let settings = try JSONDecoder().decode(Config.self, from: Data(file.utf8))
        #expect(!settings.voiceInput)
        let rig = VoiceRig(voiceInput: nil, settings: settings)
        rig.pressFn()
        rig.wait(1)
        rig.wait(2)
        #expect(!rig.dictationStarted, "\(rig.host.platformActions)")
        rig.releaseFn()
        #expect(rig.host.composer.voice == .off && !rig.dictationStarted)
    }

    @Test func voiceInputTurnedOnIsKeptAsVoiceInputOnAndTheOlderKeyIsNoLongerWritten() throws {
        let old = try JSONDecoder().decode(Config.self, from: Data(#"{"voiceInput":true}"#.utf8))
        let written = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        #expect(written["voiceInput"] == nil, "the older key is written again")
        #expect(written["voiceInputOn"] as? Bool == false)
        var on = old
        on.voiceInput = true  // the user turns it on in Settings
        let kept = try JSONDecoder().decode(Config.self, from: JSONEncoder().encode(on))
        #expect(kept.voiceInput)
        let stored = try JSONDecoder().decode(Config.self, from: Data(#"{"voiceInputOn":true}"#.utf8))
        let rig = VoiceRig(voiceInput: nil, settings: stored)
        rig.pressFn()
        rig.wait(1)
        #expect(rig.dictationStarted, "\(rig.host.platformActions)")
    }
}
