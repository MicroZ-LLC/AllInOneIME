import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// The rig of the voice input acceptance tests (VoiceFnAcceptanceTests.swift and
// VoiceDroppedRecordingAcceptanceTests.swift), written from the specification only: on the Mac, voice input's key is fn
// (🌐) held on its own.
//
// The system tells the input method of fn as one modifier change whose key is `.function` (the Mac's key code 0x3F):
// while it is held the modifiers carry `.function`, once it is let go they don't; fn has no left or right, so no side
// bit goes with it. The rig plays the Mac shell: it tells the session each modifier change (`SessionEvent.modifiers`)
// and reads what the session asks of the recognizer (`PlatformAction.startVoice`, `.stopVoice`, `.cancelVoice`).
//
// The shell's answer to "is the voice key still held" (`SessionServices.isVoiceKeyHeld`) is played generously: any
// modifier still down counts, so that only the core's own choice of key decides. What the shell alone can tell (a key
// went down anywhere, also one only the system saw; a button was clicked anywhere; the pointer moved) is the world's,
// set by each test. Not reachable here: the recognizer, the microphone and its permission.

/// A text field with the focus, Chinese and English the input languages, voice input supported on the system, ⏎ the
/// action key, the on-device model the provider (a stand-in that answers "OK" and keeps what it was asked).
final class VoiceRig {
    /// What the session reads of the system: the modifiers held, a key pressed anywhere, the pointer moved or a button
    /// clicked anywhere, the time.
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
    let model = OneAtAcceptanceTests.Model()

    /// `voiceInput`: the user's setting (these tests turn it on, as it is off until the user does; nil: as `settings`
    /// has it); `shapeCode`: shape codes for pinyin (Settings → Input), none by default; `settings`: the settings read
    /// from the user's file, the defaults if none; `ui`: the interface language.
    init(voiceInput: Bool? = true, shapeCode: String? = nil, settings: Config = .default, ui: String = "en") {
        var config = settings
        config.uiLanguage = ui
        config.inputLanguages = [.chinese, .english]
        config.defaultInput = .chinese
        if let voiceInput { config.voiceInput = voiceInput }
        config.shapeCode = shapeCode
        config.actionKey = .enter
        config.provider = .apple
        let fixed = config, world = world, engine = ShapeMarkEngine()
        let converter = Converter(loadConfig: { fixed }, loadJargon: { _ in [] }, appleModel: model)
        var services = SessionServices(converter: converter, loadSettings: { fixed })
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

    /// fn goes down: one modifier change, its key `.function`, the modifiers held now with `.function` among them.
    func pressFn() {
        world.held.insert(.function)
        host.modifiers(ModifierChange(key: .function, modifiers: world.held, timestamp: world.now))
    }

    /// fn is let go: the same key, the modifiers without `.function`.
    func releaseFn() {
        world.held.remove(.function)
        host.modifiers(ModifierChange(key: .function, modifiers: world.held, timestamp: world.now))
    }

    /// `kind`'s key on `side` goes down (with fn's `.function` among the modifiers while fn is held).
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

    /// fn held on its own until dictation listens (a second): the dictation's id.
    func listen(sourceLocation: SourceLocation = #_sourceLocation) throws -> Int {
        pressFn()
        wait(1)
        return try #require(dictation, "no dictation started: \(host.platformActions)", sourceLocation: sourceLocation)
    }

    /// "@i" Tab: the @improve command's draft, waiting for its text.
    func improveDraft(sourceLocation: SourceLocation = #_sourceLocation) {
        host.type("@i")
        host.press(FakeHost.tab)
        #expect(host.composer.draftCommand != nil, "no command draft: \(host.composer.draft)",
                sourceLocation: sourceLocation)
    }

    var dictationStarted: Bool {
        host.platformActions.contains { if case .startVoice = $0 { true } else { false } }
    }

    /// How many times the recognizer was told to stop and give its text.
    var stops: Int {
        host.platformActions.filter { if case .stopVoice = $0 { true } else { false } }.count
    }

    var dictationStopped: Bool { stops > 0 }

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

    /// The recognizer was told to drop what it recorded.
    var dictationCancelled: Bool {
        host.platformActions.contains { if case .cancelVoice = $0 { true } else { false } }
    }

    /// Every notice the session showed since its output `start`: on its own (`SessionOutput.notice`), or in a panel
    /// shown then (any text of the panel's that holds "Hold fn to talk" in either language).
    func notices(since start: Int) -> [String] {
        host.outputs.dropFirst(start).flatMap { output -> [String] in
            switch output {
            case let .notice(text): return [text]
            case let .panel(model?):
                return VoicePanelMarkAcceptanceTests.strings(in: model).filter { text in
                    VoiceRig.holdToTalk.values.contains { text.contains($0) }
                }
            default: return []
            }
        }
    }

    /// What a quick tap of fn says, by interface language.
    static let holdToTalk = ["zh": "按住 fn 说话", "en": "Hold fn to talk"]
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
