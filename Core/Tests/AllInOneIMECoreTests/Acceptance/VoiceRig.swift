import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// The rig of the voice input acceptance tests (VoiceFnAcceptanceTests.swift, VoiceDroppedRecordingAcceptanceTests.swift,
// the hands-free suites VoiceHandsFree*AcceptanceTests.swift, VoiceFnTapNoticeAcceptanceTests.swift, the review
// round's VoiceRecordingStartsAcceptanceTests.swift and VoiceAwayAcceptanceTests.swift, the silence round's
// VoiceSilenceAcceptanceTests.swift and VoiceEndLogAcceptanceTests.swift, and the length limit's
// VoiceLimit*AcceptanceTests.swift), written from the specification only: on the
// Mac, voice input's key is fn (🌐) held on its own; fn and either ⌃ pressed together and let go talk hands-free.
//
// ⌃ is told as the modifier change of `.modifier(.control, side)`, the modifiers then carrying `.control` and that
// side's bit (`press(_:_:)`). What macOS itself does on a press of fn (`SessionServices.fnKeyAction`) is the world's too:
// "Do Nothing" (`.nothing`) unless a test says otherwise, so that a quick tap says how to talk.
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
        /// When a key last went down anywhere (on `now`'s clock), as the shell can tell looking back from now; nil: none.
        var keyPressedAt: TimeInterval?
        var pointerMovedMeanwhile = false
        var clickedMeanwhile = false
        var now: TimeInterval = 100
        /// What macOS does on fn, as the shell reads it at the moment it is asked (nil: the shell can't tell).
        var fnKeyAction: FnKeyAction? = .nothing
    }

    let world = World()
    let host: FakeHost
    let engine: ShapeMarkEngine
    let model = OneAtAcceptanceTests.Model()

    /// `voiceInput`: the user's setting (these tests turn it on, as it is off until the user does; nil: as `settings`
    /// has it); `shapeCode`: shape codes for pinyin (Settings → Input), none by default; `settings`: the settings read
    /// from the user's file, the defaults if none; `ui`: the interface language; `actionKey`: the action key (⏎ by
    /// default); `voiceSupported`: whether the system can recognize speech.
    init(voiceInput: Bool? = true, shapeCode: String? = nil, settings: Config = .default, ui: String = "en",
         actionKey: ActionKey = .enter, voiceSupported: Bool = true) {
        var config = settings
        config.uiLanguage = ui
        config.inputLanguages = [.chinese, .english]
        config.defaultInput = .chinese
        if let voiceInput { config.voiceInput = voiceInput }
        config.shapeCode = shapeCode
        config.actionKey = actionKey
        config.provider = .apple
        let fixed = config, world = world, engine = ShapeMarkEngine()
        let converter = Converter(loadConfig: { fixed }, loadJargon: { _ in [] }, appleModel: model)
        var services = SessionServices(converter: converter, loadSettings: { fixed })
        services.levelOne = { .engine(engine) }
        services.voiceSupported = { voiceSupported }
        services.fnKeyAction = { world.fnKeyAction }
        services.isVoiceKeyHeld = { !world.held.subtracting(.capsLock).isEmpty }
        services.keyPressedWithin = { seconds in
            world.keyPressedMeanwhile || world.keyPressedAt.map { world.now - seconds <= $0 } == true
        }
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

// MARK: - The hands-free pair: fn and a ⌃ pressed together and let go

extension VoiceRig {
    /// One way to press the pair (fn and a ⌃, nothing else) and let it go: which goes down first, which ⌃, which comes up
    /// first.
    struct Pair: Sendable, CustomStringConvertible {
        var controlFirst = false
        var side = Key.Side.left
        var controlUpFirst = false

        /// Every way: either order down, either ⌃, either of them up first.
        static let all: [Pair] = [false, true].flatMap { controlFirst in
            [Key.Side.left, .right].flatMap { side in
                [false, true].map { Pair(controlFirst: controlFirst, side: side, controlUpFirst: $0) }
            }
        }

        var description: String {
            (controlFirst ? "⌃ then fn" : "fn then ⌃") + " (\(side) ⌃), " + (controlUpFirst ? "⌃ up first" : "fn up first")
        }
    }

    /// The pair's keys go down in `pair`'s order, `apart` seconds between them.
    func pressPair(_ pair: Pair, apart: TimeInterval = 0.02) {
        if pair.controlFirst { press(pair.side, .control) } else { pressFn() }
        wait(apart)
        if pair.controlFirst { pressFn() } else { press(pair.side, .control) }
    }

    /// The first of the pair's keys comes up.
    func releaseFirst(_ pair: Pair) {
        if pair.controlUpFirst { release(pair.side, .control) } else { releaseFn() }
    }

    /// The other one comes up.
    func releaseSecond(_ pair: Pair) {
        if pair.controlUpFirst { releaseFn() } else { release(pair.side, .control) }
    }

    /// The whole gesture: both down, held `seconds`, then let go one after the other.
    func tapPair(_ pair: Pair = Pair(), holding seconds: TimeInterval = 0.15) {
        pressPair(pair)
        wait(seconds)
        releaseFirst(pair)
        wait(0.02)
        releaseSecond(pair)
    }

    /// The pair tapped from idle until hands-free dictation listens: the dictation's id.
    func listenHandsFree(_ pair: Pair = Pair(), sourceLocation: SourceLocation = #_sourceLocation) throws -> Int {
        tapPair(pair)
        #expect(host.composer.listensHandsFree, "not hands-free: \(host.composer.voice)", sourceLocation: sourceLocation)
        return try #require(dictation, "no dictation started: \(host.platformActions)", sourceLocation: sourceLocation)
    }

    /// How many times the recognizer was told to start, and to drop what it recorded.
    var starts: Int { host.platformActions.filter { if case .startVoice = $0 { true } else { false } }.count }
    var cancels: Int { host.platformActions.filter { if case .cancelVoice = $0 { true } else { false } }.count }

    /// Every notice shown on its own since the output `start` (`SessionOutput.notice`).
    func noticesAlone(since start: Int) -> [String] {
        host.outputs.dropFirst(start).compactMap { if case let .notice(text) = $0 { text } else { nil } }
    }

    /// Whether `text` was said since the output `start`: as a notice of its own, or in a panel then shown.
    func said(_ text: String, since start: Int) -> Bool {
        host.outputs.dropFirst(start).contains { output in
            switch output {
            case let .notice(notice): return notice.contains(text)
            case let .panel(model?): return VoicePanelMarkAcceptanceTests.strings(in: model).contains { $0.contains(text) }
            default: return false
            }
        }
    }

    /// The panels shown since the output `start` (hidden ones left out).
    func panels(since start: Int) -> [PanelModel] {
        host.outputs.dropFirst(start).compactMap { if case let .panel(model?) = $0 { model } else { nil } }
    }

    /// What a quick tap of fn may find macOS does on fn, each as the shell reads it (`FnKeyAction`; `none`: can't tell).
    enum FnFact: String, CaseIterable, Sendable {
        case nothing, changeInputSource, emojiAndSymbols, dictation, systemDefault, other, none

        var value: FnKeyAction? {
            switch self {
            case .nothing: .nothing
            case .changeInputSource: .changeInputSource
            case .emojiAndSymbols: .emojiAndSymbols
            case .dictation: .dictation
            case .systemDefault: .systemDefault
            case .other: .other(7)
            case .none: nil
            }
        }
    }
}

// MARK: - A recording as something meets it; clipboard history

extension VoiceRig {
    /// How a recording that heard something is going: hands-free and recording; hands-free and stopped (the pair tapped
    /// again); a hold's, fn let go. The last two wait for their final text.
    enum Recording: String, CaseIterable, Sendable {
        case handsFree, handsFreeStopped, holdReleased
    }

    /// A recording that heard `heard` (`.text`), brought to `recording`'s state: its id.
    func record(_ recording: Recording, heard: String = "hello world",
                sourceLocation: SourceLocation = #_sourceLocation) throws -> Int {
        let id = try recording == .holdReleased ? listen(sourceLocation: sourceLocation)
            : listenHandsFree(sourceLocation: sourceLocation)
        host.send(.voice(.text(heard, id: id)))
        switch recording {
        case .handsFree: break
        case .handsFreeStopped: tapPair()
        case .holdReleased:
            wait(0.5)
            releaseFn()
        }
        let stopped = recording != .handsFree
        #expect(host.composer.voice == (stopped ? .finishing(id: id, text: heard) : .listening(id: id, text: heard)),
                "\(recording): \(host.composer.voice)", sourceLocation: sourceLocation)
        return id
    }

    /// The texts clipboard history keeps, newest first: the newest also on the clipboard.
    static let history = ["gamma", "beta", "alpha"]

    /// The shell keeps clipboard history (`history`), as the Mac's does with it on (the default).
    func keepClipboardHistory() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        host.clipboardNow = now
        host.clipboardHistory = Self.history.enumerated().map { index, text in
            ClipboardHistoryItem(text: text, copiedAt: now.addingTimeInterval(-300 - Double(index) * 60))
        }
        host.clipboard = .text(Self.history[0])
        host.keepClipboardHistory()
    }

    /// Where the output since `start` that puts `text` in the field is, if one does.
    func putIn(_ text: String, since start: Int) -> Int? {
        host.outputs.indices.dropFirst(start).first { index in
            switch host.outputs[index] {
            case let .commit(put), let .commitAfterKey(put), let .typeOut(put), let .replace(put, _): put.contains(text)
            default: false
            }
        }
    }

    /// Where the output since `start` that tells the recognizer to `action` is, if one does.
    func told(_ action: PlatformAction, since start: Int) -> Int? {
        host.outputs.indices.dropFirst(start).first { host.outputs[$0] == .platform(action) }
    }
}

// MARK: - Time going by as on the Mac: each timer at its own moment

extension VoiceRig {
    /// The session's timers as the Mac runs them: each one the session starts (`SessionOutput.startTimer`) fires once, when
    /// its own delay has gone by since it was started (the shell's `asyncAfter`), in the order they come due, the session's
    /// clock (`SessionServices.uptime`) reading that moment. (`VoiceRig.wait` fires whatever was started with a delay no
    /// longer than that one wait, which a silence counted across several waits doesn't fit.) Made with the rig, before
    /// anything is done with it; from then on the only thing that moves time. Times here are sums of halves, quarters,
    /// eighths and sixteenths, so that "30 s since" is exactly 30 s on the clock.
    final class Clock {
        let rig: VoiceRig
        /// The timers started and not fired yet: which, and when each comes due.
        private var pending: [(id: TimerID, due: TimeInterval)] = []
        /// How many of the host's outputs have been looked at for timers started.
        private var seen = 0

        init(_ rig: VoiceRig) {
            self.rig = rig
        }

        /// `seconds` go by: every timer that comes due meanwhile fires at its moment, also one started by another.
        func advance(_ seconds: TimeInterval) {
            noteStarted()
            let end = rig.world.now + seconds
            while let next = pending.indices.filter({ pending[$0].due <= end })
                .min(by: { pending[$0].due < pending[$1].due }) {
                let timer = pending.remove(at: next)
                rig.world.now = max(rig.world.now, timer.due)
                rig.host.send(.timer(timer.id))
                noteStarted()
            }
            rig.world.now = end
        }

        /// The timers started and not fired yet, taken off the clock: the test fires them when it says (late, as when the
        /// Mac was busy or asleep).
        func takePending() -> [TimerID] {
            noteStarted()
            defer { pending = [] }
            return pending.map(\.id)
        }

        /// The timers the session started since last looked: started now, as nothing moved time since.
        private func noteStarted() {
            for output in rig.host.outputs.dropFirst(seen) {
                if case let .startTimer(id, seconds) = output { pending.append((id, rig.world.now + seconds)) }
            }
            seen = rig.host.outputs.count
        }

        /// fn and the left ⌃ tapped together, on this clock: fn down, ⌃ 1/16 s later, both held 1/8 s, then both let go at
        /// the same moment, fn first: the moment the first was let go is now.
        func tapPair() {
            rig.pressFn()
            advance(1 / 16)
            rig.press(.left, .control)
            advance(1 / 8)
            rig.releaseFn()
            rig.release(.left, .control)
        }

        /// The pair tapped: hands-free dictation listens from now, `heard` (if any) told at once. Its id.
        func listenHandsFree(heard: String = "", sourceLocation: SourceLocation = #_sourceLocation) throws -> Int {
            let before = rig.starts
            tapPair()
            #expect(rig.host.composer.listensHandsFree, "not hands-free: \(rig.host.composer.voice)",
                    sourceLocation: sourceLocation)
            #expect(rig.starts == before + 1, "\(rig.host.platformActions)", sourceLocation: sourceLocation)
            let id = try #require(rig.dictation, "no dictation started: \(rig.host.platformActions)",
                                  sourceLocation: sourceLocation)
            if !heard.isEmpty { rig.host.send(.voice(.text(heard, id: id))) }
            return id
        }

        /// fn held on its own until dictation listens (a second on this clock), still held: the dictation's id.
        func listen(sourceLocation: SourceLocation = #_sourceLocation) throws -> Int {
            let before = rig.starts
            rig.pressFn()
            advance(1)
            #expect(rig.starts == before + 1 && !rig.host.composer.listensHandsFree, "\(rig.host.platformActions)",
                    sourceLocation: sourceLocation)
            return try #require(rig.dictation, "no dictation started: \(rig.host.platformActions)",
                                sourceLocation: sourceLocation)
        }
    }
}
