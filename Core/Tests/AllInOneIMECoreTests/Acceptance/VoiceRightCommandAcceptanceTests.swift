import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance tests for the voice input key (0.7.6/auto-language, proposed for release-0.7.7), written from
// the spec only (B1–B4): with voice input on and supported, the right Command held on its own for longer than a short
// moment dictates until it is let go; the left Command never does, nor a Command shortcut, nor the right Option (whose
// shape-code tap stays as it was); with the `voiceInput` setting off nothing happens.
//
// The Mac shell tells the session each modifier change (`SessionEvent.modifiers`) and starts and stops the recognizer
// when the session asks (`PlatformAction.startVoice`, `.stopVoice`); these tests drive it the same way and read what was
// asked. The shell's answer to "is the voice key still held" (`SessionServices.isVoiceKeyHeld`) is played generously
// here: any modifier still down counts, so that only the core's own choice of key decides. Not reachable here: the
// recognizer itself, the microphone and its permission (the shell's).
//
// The owner's decisions for 0.7.7 (2026-12-01) follow B1–B4 below, each test naming its decision:
// D1. Voice input is a trial, off unless the user turns it on in this version or later: the stored key is `voiceInputOn`
//     (default false); an older config's `voiceInput` is ignored and no longer written.
// D2. The right Command held alone starts dictation only after about 0.45 s (0.2 s before); moving the pointer while it
//     is held starts none; a key pressed or a button clicked between the press and the release drops the recording.
// Not reachable here (the shell's): how the Mac tells that the pointer moved, a key went down or a button was clicked
// anywhere (`SessionServices.pointerMovedWithin`, `keyPressedWithin`, `pointerUsedWithin`, played by the rig's world),
// and that the recognizer throws its recording away when asked to.

/// A text field with the focus, Chinese and English the input languages, voice input supported on the system. Shared
/// with VoiceDroppedRecordingAcceptanceTests.swift.
final class VoiceRig {
    /// What the session reads of the system: the modifiers held, a key pressed anywhere, the pointer moved or a button
    /// clicked anywhere (D2), the time.
    final class World: @unchecked Sendable {
        var held: Modifiers = []
        var keyPressedMeanwhile = false
        var pointerMovedMeanwhile = false
        var clickedMeanwhile = false
        var now: TimeInterval = 100
    }

    let world = World()
    let host: FakeHost
    let engine: ShapeMarkEngine

    /// `voiceInput`: the user's setting (D1: these tests turn it on, as it is off until the user does; nil: as `settings`
    /// has it); `shapeCode`: shape codes for pinyin (Settings → Input), none by default; `settings`: the settings read
    /// from the user's file, the defaults if none.
    init(voiceInput: Bool? = true, shapeCode: String? = nil, settings: Config = .default) {
        var config = settings
        config.uiLanguage = "en"
        config.inputLanguages = [.chinese, .english]
        config.defaultInput = .chinese
        if let voiceInput { config.voiceInput = voiceInput }
        config.shapeCode = shapeCode
        config.actionKey = .enter
        let fixed = config, world = world, engine = ShapeMarkEngine()
        var services = SessionServices(loadSettings: { fixed })
        services.levelOne = { .engine(engine) }
        services.voiceSupported = { true }
        services.isVoiceKeyHeld = { !world.held.subtracting(.capsLock).isEmpty }
        services.keyPressedWithin = { _ in world.keyPressedMeanwhile }
        services.pointerUsedWithin = { _ in world.clickedMeanwhile }
        services.pointerMovedWithin = { _ in world.pointerMovedMeanwhile }
        services.uptime = { world.now }
        self.engine = engine
        host = FakeHost(services: services)
        host.focus()
    }

    /// `kind`'s key on `side` goes down.
    func press(_ side: Key.Side, _ kind: Key.ModifierKind) {
        world.held.formUnion([Modifiers.kind(kind), Modifiers.side(side, of: kind)])
        host.modifiers(ModifierChange(key: .modifier(kind, side), modifiers: world.held, timestamp: world.now))
    }

    /// `kind`'s key on `side` is let go.
    func release(_ side: Key.Side, _ kind: Key.ModifierKind) {
        world.held.subtract(Modifiers.side(side, of: kind))
        if world.held.isDisjoint(with: Modifiers.sides(of: kind)) { world.held.remove(Modifiers.kind(kind)) }
        host.modifiers(ModifierChange(key: .modifier(kind, side), modifiers: world.held, timestamp: world.now))
    }

    /// `seconds` go by: the timers due by then fire (those started just before; the others wait).
    func wait(_ seconds: TimeInterval) {
        world.now += seconds
        host.fireTimers { (host.timerDelays[$0] ?? 0) <= seconds }
    }

    var dictationStarted: Bool {
        host.platformActions.contains { if case .startVoice = $0 { true } else { false } }
    }

    var dictationStopped: Bool {
        host.platformActions.contains { if case .stopVoice = $0 { true } else { false } }
    }

    /// The dictation the session started last, as the shell knows it.
    var dictation: Int? {
        host.platformActions.compactMap { if case let .startVoice(id, _) = $0 { id } else { nil } }.last
    }

    /// The recognizer was told to end, to give its text (`stopVoice`) or to drop it (`cancelVoice`).
    var dictationEnded: Bool {
        host.platformActions.contains {
            switch $0 {
            case .stopVoice, .cancelVoice: true
            default: false
            }
        }
    }
}

/// Level one's engine, which takes the grave key as the shape-code marker once pinyin has started, as librime does with
/// a shape-code schema.
final class ShapeMarkEngine: PinyinEngine {
    let base = FakeEngine()

    init() {
        base.dictionary = ["yu": ["与", "于", "鱼"], "yu`": ["与", "于", "鱼"]]
    }

    func processKey(_ keycode: Int32, mask: Int32) -> Bool {
        guard keycode == 0x60, mask == 0, !base.input.isEmpty else { return base.processKey(keycode, mask: mask) }
        base.input.append("`")
        return true
    }

    func takeCommit() -> String? { base.takeCommit() }
    func snapshot() -> EngineSnapshot { base.snapshot() }
    func selectCandidate(onPage index: Int) -> Bool { base.selectCandidate(onPage: index) }
    func commitComposition() -> String? { base.commitComposition() }
    var rawInput: String { base.rawInput }
    func clearComposition() { base.clearComposition() }
    func setAsciiMode(_ on: Bool) { base.setAsciiMode(on) }
    func selectSchema(_ id: String) -> Bool { true }
}

@Suite("Voice input on the right Command (B1–B4)")
struct VoiceRightCommandAcceptanceTests {
    // MARK: B1 — the right Command held alone dictates; let go, it ends; the left Command never

    @Test func holdingTheRightCommandAloneStartsDictationAndLettingGoEndsIt() {
        let rig = VoiceRig()
        rig.press(.right, .command)
        rig.wait(1)
        #expect(rig.dictationStarted, "\(rig.host.platformActions)")
        #expect(rig.host.composer.voice != .off, "listening")
        rig.release(.right, .command)
        #expect(rig.dictationStopped, "\(rig.host.platformActions)")
    }

    @Test func aQuickTapOfTheRightCommandStartsNothing() {
        let rig = VoiceRig()
        rig.press(.right, .command)
        rig.wait(0.05)
        rig.release(.right, .command)
        rig.wait(1)
        #expect(!rig.dictationStarted, "\(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .off)
    }

    @Test func holdingTheLeftCommandNeverStartsDictation() {
        let rig = VoiceRig()
        rig.press(.left, .command)
        rig.wait(1)
        rig.wait(2)
        #expect(!rig.dictationStarted, "\(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .off)
        rig.release(.left, .command)
        #expect(!rig.dictationStarted)
    }

    // MARK: B2 — a Command shortcut never dictates

    /// ⌘C with the right Command: handed to the input method (the shell's own check of keys pressed telling nothing), or
    /// taken by the app's menu before it (the shell can still tell a key went down).
    @Test(arguments: [true, false])
    func aCommandShortcutWithTheRightCommandStartsNothing(_ keySeenByTheInputMethod: Bool) {
        let rig = VoiceRig()
        rig.press(.right, .command)
        rig.wait(0.05)
        if keySeenByTheInputMethod {
            rig.host.press(KeyEvent(keyCode: 0x08, characters: "c", charactersIgnoringModifiers: "c",
                                    modifiers: [.command, .rightCommand]))
        } else {
            rig.world.keyPressedMeanwhile = true
        }
        rig.wait(1)
        #expect(!rig.dictationStarted, "\(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .off)
        rig.release(.right, .command)
        #expect(!rig.dictationStarted)
    }

    // MARK: B3 — the right Option no longer dictates; its shape-code tap is unchanged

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

    // MARK: B4 — with the voiceInput setting off, nothing

    @Test func withVoiceInputOffInSettingsHoldingTheRightCommandDoesNothing() {
        let rig = VoiceRig(voiceInput: false)
        let before = rig.host.outputs.count
        rig.press(.right, .command)
        rig.wait(1)
        rig.wait(2)
        rig.release(.right, .command)
        rig.wait(1)
        #expect(!rig.dictationStarted, "\(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .off && !rig.host.composer.isComposing)
        let notices = rig.host.outputs.dropFirst(before).filter { if case .notice = $0 { true } else { false } }
        #expect(notices.isEmpty, "\(notices)")
    }
}

// MARK: - The owner's decisions of 2026-12-01 (D1, D2)

extension VoiceRightCommandAcceptanceTests {
    // MARK: D1 — a trial, off until the user turns it on in this version or later

    /// The settings of a user who never touched the switch, and of one whose file an earlier version wrote: every one
    /// of those holds `"voiceInput": true`, the old default.
    @Test(arguments: ["{}", #"{"voiceInput":true}"#])
    func voiceInputIsOffUnlessTurnedOnInThisVersion(_ file: String) throws {
        let settings = try JSONDecoder().decode(Config.self, from: Data(file.utf8))
        #expect(!settings.voiceInput)
        let rig = VoiceRig(voiceInput: nil, settings: settings)
        rig.press(.right, .command)
        rig.wait(1)
        rig.wait(2)
        #expect(!rig.dictationStarted, "\(rig.host.platformActions)")
        rig.release(.right, .command)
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
        rig.press(.right, .command)
        rig.wait(1)
        #expect(rig.dictationStarted, "\(rig.host.platformActions)")
    }

    // MARK: D2 — about 0.45 s alone; no pointer movement; a key or a click drops the recording

    /// 0.25 s started dictation before (0.2 s).
    @Test(arguments: [0.1, 0.25, 0.35])
    func theRightCommandHeldForLessThanAboutHalfASecondStartsNothing(_ seconds: TimeInterval) {
        let rig = VoiceRig()
        rig.press(.right, .command)
        rig.wait(seconds)
        #expect(!rig.dictationStarted, "after \(seconds) s: \(rig.host.platformActions)")
        rig.release(.right, .command)
        rig.wait(1)
        #expect(!rig.dictationStarted && rig.host.composer.voice == .off)
    }

    @Test func theRightCommandHeldForAboutHalfASecondStartsDictation() {
        let rig = VoiceRig()
        rig.press(.right, .command)
        rig.wait(0.6)
        #expect(rig.dictationStarted, "\(rig.host.platformActions)")
    }

    @Test func movingThePointerWhileTheRightCommandIsHeldStartsNoDictation() {
        let rig = VoiceRig()
        rig.press(.right, .command)
        rig.wait(0.1)
        rig.world.pointerMovedMeanwhile = true  // aiming a ⌘-click
        rig.wait(1)
        rig.wait(2)
        #expect(!rig.dictationStarted, "\(rig.host.platformActions)")
        rig.release(.right, .command)
        #expect(!rig.dictationStarted && rig.host.composer.voice == .off)
        #expect(rig.host.document.isEmpty)
    }

    /// What joins the right Command once it records: a key the app or the system took (the shell alone can tell), a key
    /// handed to the input method (⌘S), a mouse button (a ⌘-click).
    enum Joined: String, CaseIterable, Sendable {
        case keyTheAppTook, keyHandedToTheInputMethod, click
    }

    @Test(arguments: Joined.allCases)
    func aKeyOrAClickBetweenThePressAndTheReleaseDropsTheRecording(_ joined: Joined) throws {
        let rig = VoiceRig()
        rig.press(.right, .command)
        rig.wait(1)
        let id = try #require(rig.dictation, "no dictation started")
        rig.host.send(.voice(.text("hello world", id: id)))
        switch joined {
        case .keyTheAppTook: rig.world.keyPressedMeanwhile = true
        case .keyHandedToTheInputMethod:
            rig.host.press(KeyEvent(keyCode: 0x01, characters: "s", charactersIgnoringModifiers: "s",
                                    modifiers: [.command, .rightCommand]))
        case .click: rig.world.clickedMeanwhile = true
        }
        rig.wait(0.5)
        rig.release(.right, .command)
        #expect(rig.dictationEnded, "the recognizer still listens: \(rig.host.platformActions)")
        // Whatever the recognizer still answers with, nothing goes in.
        rig.host.send(.voice(.finished("hello world", id: id)))
        rig.wait(1)
        #expect(rig.host.document.isEmpty, "\(rig.host.document)")
        #expect(rig.host.composer.voice == .off && !rig.host.composer.isComposing)
        #expect(rig.host.composer.draft.isEmpty, "\(rig.host.composer.draft)")
    }

    /// The other side of it: held alone to the release, what was said goes in.
    @Test func withNothingJoiningTheRecordingGoesInAtTheRelease() throws {
        let rig = VoiceRig()
        rig.press(.right, .command)
        rig.wait(1)
        let id = try #require(rig.dictation, "no dictation started")
        rig.host.send(.voice(.text("hello world", id: id)))
        rig.wait(0.5)
        rig.release(.right, .command)
        #expect(rig.dictationStopped, "\(rig.host.platformActions)")
        rig.host.send(.voice(.finished("hello world", id: id)))
        #expect(rig.host.document == "hello world", "\(rig.host.document)")
    }
}
