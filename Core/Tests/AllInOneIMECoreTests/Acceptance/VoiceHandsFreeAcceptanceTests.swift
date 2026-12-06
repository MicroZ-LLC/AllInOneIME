import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance tests for hands-free voice input on the Mac (the owner, 2026-12-01), written from the
// specification only. fn is `.function`; ⌃ is `.modifier(.control, side)`, the modifiers then carrying `.control` and
// that side's bit (VoiceRig.swift). The points, as each test names them:
// A1. The gesture: fn and either ⌃ both down, no other modifier with them (Caps Lock doesn't count), then one of them let
//     go first. Between the first of them going down and the first coming up: no key (one the input method sees, or one
//     only the system saw: `keyPressedWithin`), no click (`pointerUsedWithin`), no pointer movement
//     (`pointerMovedWithin`). Either order down, either up first, no time limit.
// A2. From idle, the gesture sends one `startVoice` at once, no timer needed; then `composer.voice` is `.listening` and
//     `composer.listensHandsFree`. The second key's release does nothing more.
// A3. With no key pressed it records as long as new words keep coming, up to its length limit in all; no timer that comes
//     due ends it but its silence's and its limit's (the owner, 2026-12-05: 30 s with no new words end it,
//     VoiceSilenceAcceptanceTests.swift; `voiceLimitMinutes`, 10 by default, 1 to 60, ends it however many words it
//     hears, VoiceLimitAcceptanceTests.swift).
// A4. The gesture again: one `stopVoice`, the state `.finishing(the words heard)`; the final text goes in as at fn's
//     release, or into the draft where a command is there.
// A5. Any of A1's interruptions, or another modifier held before the gesture: neither start nor stop, and nothing said.
//     The same for fn-⌃ with a third key.
// A6. fn alone about 0.3 s, then ⌃ joining, held past 0.45 s: no hold recording; the first key let go starts the
//     hands-free one (this replaces S3's "Control joins": VoiceFnAcceptanceTests.swift).
// A7. Once a hold records, ⌃ pressed and let go: no new start, no stop; fn's release stops the hold as ever, with one
//     `stopVoice`.
// (A8 to A16: VoiceHandsFreeWhileListeningAcceptanceTests.swift and VoiceHandsFreeElsewhereAcceptanceTests.swift.) Not
// reachable here: the recognizer, the microphone, the keyboard's own fn.

@Suite("Voice input hands-free: fn ⌃ starts and stops it")
struct VoiceHandsFreeAcceptanceTests {
    // MARK: A1, A2 — the gesture from idle starts hands-free dictation at once

    /// Every way to press and let go, held from a moment to half a minute (past fn's hold delay of 0.45 s too).
    @Test(arguments: VoiceRig.Pair.all, [0.05, 0.3, 0.6, 3.0, 30.0])
    func theGestureFromIdleStartsHandsFreeDictationAtTheFirstRelease(_ pair: VoiceRig.Pair, _ held: TimeInterval) {
        let rig = VoiceRig()
        let start = rig.host.outputs.count
        rig.pressPair(pair)
        rig.wait(held)
        #expect(!rig.dictationStarted, "\(pair), held \(held) s: started before a key was let go")
        rig.releaseFirst(pair)
        // A2: at once, no timer fired since the release.
        #expect(rig.starts == 1, "\(pair), held \(held) s: \(rig.host.platformActions)")
        #expect(rig.host.composer.listensHandsFree, "\(pair): \(rig.host.composer.voice)")
        let id = rig.dictation ?? -1
        #expect(rig.host.composer.voice == .listening(id: id, text: ""), "\(rig.host.composer.voice)")
        // A2: the second key's release does nothing more.
        let actions = rig.host.platformActions.count, outputs = rig.host.outputs.count
        rig.releaseSecond(pair)
        #expect(rig.host.platformActions.count == actions, "\(pair): \(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .listening(id: id, text: "") && rig.host.composer.listensHandsFree)
        #expect(rig.noticesAlone(since: outputs).isEmpty && rig.notices(since: start).isEmpty, "\(rig.noticesAlone(since: start))")
    }

    /// A1: Caps Lock on doesn't count as another modifier, to start or to stop.
    @Test(arguments: VoiceRig.Pair.all)
    func capsLockOnDoesNotKeepTheGestureFromStartingOrStopping(_ pair: VoiceRig.Pair) {
        let rig = VoiceRig()
        rig.world.held = [.capsLock]
        rig.tapPair(pair)
        #expect(rig.starts == 1 && rig.host.composer.listensHandsFree, "\(pair): \(rig.host.platformActions)")
        rig.wait(2)
        rig.tapPair(pair)
        #expect(rig.stops == 1 && rig.cancels == 0, "\(pair): \(rig.host.platformActions)")
    }

    // MARK: A3 — it records while new words come, up to its limit, whatever timer comes due

    /// The limit set to its most, 60 minutes: no key pressed, new words every 29.5 s at the latest (each told again in
    /// between, settling), every timer firing as it comes due (`VoiceRig.Clock`): it records all along up to 0.5 s
    /// before the hour, and stops once at the hour.
    @Test func handsFreeDictationGoesOnWithNoKeyHeldUpToItsLimitWhileNewWordsComeWhateverTimerComesDue() throws {
        var settings = Config.default
        settings.voiceLimitMinutes = 60
        let rig = VoiceRig(settings: settings), clock = VoiceRig.Clock(rig)
        let id = try clock.listenHandsFree()
        let started = rig.world.now
        var heard = "", elapsed: TimeInterval = 0
        let gaps: [TimeInterval] = [1, 0.4375, 5, 29.5, 10, 29.5] + Array(repeating: 29.5, count: 120)
        for (index, gap) in gaps.enumerated() where elapsed + gap < 3600 - 0.5 {
            clock.advance(gap / 2)
            if !heard.isEmpty { rig.host.send(.voice(.text(heard, id: id))) }
            clock.advance(gap / 2)
            elapsed += gap
            heard = "hello world \(index)"
            rig.host.send(.voice(.text(heard, id: id)))
        }
        #expect(3600 - 0.5 - elapsed <= 29.5, "\(elapsed)")
        clock.advance(3600 - 0.5 - elapsed)
        #expect(rig.world.now - started == 3600 - 0.5, "\(rig.world.now - started)")
        #expect(rig.host.composer.voice == .listening(id: id, text: heard), "59:59.5: \(rig.host.composer.voice)")
        #expect(rig.host.composer.listensHandsFree)
        #expect(rig.starts == 1 && !rig.dictationEnded, "59:59.5: \(rig.host.platformActions)")
        clock.advance(0.5)
        #expect(rig.stops == 1 && rig.cancels == 0 && rig.host.platformActions.last == .stopVoice(id: id),
                "60:00: \(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .finishing(id: id, text: heard), "\(rig.host.composer.voice)")
    }

    // MARK: A4 — the gesture again stops it; the words go in as at fn's release

    @Test(arguments: VoiceRig.Pair.all)
    func theGestureAgainStopsOnceAndTheWordsGoIn(_ pair: VoiceRig.Pair) throws {
        let rig = VoiceRig()
        let id = try rig.listenHandsFree()
        rig.host.send(.voice(.text("hello world", id: id)))
        rig.wait(2)
        rig.pressPair(pair)
        rig.wait(0.2)
        rig.releaseFirst(pair)
        #expect(rig.stops == 1 && rig.cancels == 0, "\(pair): \(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .finishing(id: id, text: "hello world"), "\(rig.host.composer.voice)")
        rig.releaseSecond(pair)
        rig.wait(1)
        #expect(rig.stops == 1 && rig.starts == 1 && rig.cancels == 0, "\(pair): \(rig.host.platformActions)")
        rig.host.send(.voice(.finished("hello world", id: id)))
        #expect(rig.host.document == "hello world", "\(rig.host.document)")
        #expect(rig.host.composer.voice == .off)
    }

    /// As at fn's release: what is recognized after the stop still counts, and the final text is what goes in.
    @Test func theFinalTextGoesInAsAtFnsRelease() throws {
        let hold = VoiceRig(), handsFree = VoiceRig()
        let held = try hold.listen()
        let free = try handsFree.listenHandsFree()
        hold.host.send(.voice(.text("hello", id: held)))
        handsFree.host.send(.voice(.text("hello", id: free)))
        hold.wait(0.5)
        hold.releaseFn()
        handsFree.tapPair()
        for (rig, id) in [(hold, held), (handsFree, free)] {
            rig.host.send(.voice(.text("hello world", id: id)))
            rig.host.send(.voice(.finished("Hello world.", id: id)))
        }
        #expect(handsFree.host.document == "Hello world." && handsFree.host.document == hold.host.document,
                "hands-free \(handsFree.host.document), held \(hold.host.document)")
    }

    @Test func withACommandDraftTheWordsGoIntoTheDraftAndNothingRuns() throws {
        let rig = VoiceRig()
        rig.improveDraft()
        let id = try rig.listenHandsFree()
        rig.host.send(.voice(.text("hello world", id: id)))
        rig.tapPair()
        #expect(rig.stops == 1 && !rig.host.composer.actsAfterVoice, "\(rig.host.platformActions)")
        rig.host.send(.voice(.finished("hello world", id: id)))
        #expect(rig.host.composer.draftCommand != nil, "the command draft went: \(rig.host.composer.draft)")
        #expect(rig.host.composer.draft.contains("hello world"), "\(rig.host.composer.draft)")
        #expect(rig.host.document.isEmpty, "\(rig.host.document)")
        rig.host.settle(timeout: 0.3) { !rig.model.requests.isEmpty }
        #expect(rig.model.requests.isEmpty, "the command ran on the stop")
    }
}

// MARK: - A5 — an interruption, or another modifier: neither start nor stop, nothing said

extension VoiceHandsFreeAcceptanceTests {
    /// What comes between the first of the pair going down and the first coming up, or before the gesture.
    enum Interruption: String, CaseIterable, Sendable {
        /// fn-⌃-←, a key handed to the input method.
        case keyTheInputMethodSees
        /// fn-⌃-F2, say, taken by the system: only the shell can tell a key went down.
        case keyOnlySystemSees
        /// A click in another app's window (the shell can tell), or in the field (the session is told too).
        case clickElsewhere, clickInTheField
        case pointerMoves
        /// A third modifier joining the pair.
        case shiftJoins, optionJoins, commandJoins
        /// Another modifier held before the gesture, and still.
        case shiftHeldBefore, optionHeldBefore, commandHeldBefore

        /// The modifier it holds, if any.
        var modifier: Key.ModifierKind? {
            switch self {
            case .shiftJoins, .shiftHeldBefore: .shift
            case .optionJoins, .optionHeldBefore: .option
            case .commandJoins, .commandHeldBefore: .command
            default: nil
            }
        }

        var before: Bool { [.shiftHeldBefore, .optionHeldBefore, .commandHeldBefore].contains(self) }

        /// What may come while hands-free dictation listens without being one of its keys or clicks (A11, A12).
        static let whileListening: [Interruption] = allCases.filter { $0 != .keyTheInputMethodSees && $0 != .clickInTheField }
    }

    /// The gesture with `interruption`: the pair pressed, it comes, the pair let go, then whatever it held.
    private func interruptedGesture(_ rig: VoiceRig, _ pair: VoiceRig.Pair, _ interruption: Interruption) {
        if interruption.before, let kind = interruption.modifier {
            rig.press(.left, kind)
            rig.wait(0.1)
        }
        rig.pressPair(pair)
        rig.wait(0.05)
        switch interruption {
        case .keyTheInputMethodSees:
            rig.host.press(KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}", modifiers: .control))
        case .keyOnlySystemSees: rig.world.keyPressedMeanwhile = true
        case .clickElsewhere: rig.world.clickedMeanwhile = true
        case .clickInTheField:
            rig.world.clickedMeanwhile = true
            rig.host.send(.pointerDown)
        case .pointerMoves: rig.world.pointerMovedMeanwhile = true
        case .shiftJoins, .optionJoins, .commandJoins:
            if let kind = interruption.modifier { rig.press(.left, kind) }
        case .shiftHeldBefore, .optionHeldBefore, .commandHeldBefore: break
        }
        rig.wait(0.1)
        rig.releaseFirst(pair)
        rig.wait(0.02)
        rig.releaseSecond(pair)
        if let kind = interruption.modifier { rig.release(.left, kind) }
        rig.wait(1)
    }

    @Test(arguments: Interruption.allCases, VoiceRig.Pair.all)
    func fromIdleAnInterruptedGestureStartsNothingAndSaysNothing(_ interruption: Interruption, _ pair: VoiceRig.Pair) {
        let rig = VoiceRig()
        let start = rig.host.outputs.count
        interruptedGesture(rig, pair, interruption)
        #expect(!rig.dictationStarted, "\(interruption), \(pair): \(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .off && !rig.host.composer.listensHandsFree)
        #expect(rig.noticesAlone(since: start).isEmpty && rig.notices(since: start).isEmpty,
                "\(interruption), \(pair): \(rig.noticesAlone(since: start))")
    }

    @Test(arguments: Interruption.whileListening, VoiceRig.Pair.all)
    func whileListeningAnInterruptedGestureStopsNothingAndSaysNothing(_ interruption: Interruption,
                                                                      _ pair: VoiceRig.Pair) throws {
        let rig = VoiceRig()
        let id = try rig.listenHandsFree()
        rig.host.send(.voice(.text("hello world", id: id)))
        let start = rig.host.outputs.count
        interruptedGesture(rig, pair, interruption)
        #expect(!rig.dictationEnded && rig.starts == 1, "\(interruption), \(pair): \(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .listening(id: id, text: "hello world"), "\(rig.host.composer.voice)")
        #expect(rig.noticesAlone(since: start).isEmpty, "\(interruption), \(pair): \(rig.noticesAlone(since: start))")
        // A clean gesture after it still stops it.
        (rig.world.keyPressedMeanwhile, rig.world.clickedMeanwhile, rig.world.pointerMovedMeanwhile) = (false, false, false)
        rig.tapPair(pair)
        #expect(rig.stops == 1 && rig.cancels == 0, "\(interruption), \(pair): \(rig.host.platformActions)")
    }
}

// MARK: - A6, A7 — ⌃ and the hold

extension VoiceHandsFreeAcceptanceTests {
    /// A6: fn alone 0.3 s, ⌃ joining, both held past 0.45 s from fn's press; then either let go first.
    @Test(arguments: [Key.Side.left, .right], [false, true])
    func controlJoiningFnAfterAMomentIsNoHoldAndTheFirstReleaseStartsHandsFree(_ side: Key.Side,
                                                                                _ controlUpFirst: Bool) {
        let rig = VoiceRig()
        let start = rig.host.outputs.count
        rig.pressFn()
        rig.wait(0.3)
        rig.press(side, .control)
        rig.wait(0.4)
        rig.wait(0.5)
        #expect(!rig.dictationStarted, "a hold recorded: \(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .off)
        let pair = VoiceRig.Pair(controlFirst: false, side: side, controlUpFirst: controlUpFirst)
        rig.releaseFirst(pair)
        #expect(rig.starts == 1 && rig.host.composer.listensHandsFree, "\(pair): \(rig.host.platformActions)")
        rig.releaseSecond(pair)
        rig.wait(2)
        #expect(rig.starts == 1 && !rig.dictationEnded && rig.host.composer.listensHandsFree, "\(rig.host.platformActions)")
        #expect(rig.noticesAlone(since: start).isEmpty && rig.notices(since: start).isEmpty)
    }

    /// A7: a hold records; ⌃ pressed and let go meanwhile changes nothing; fn's release stops the hold once.
    @Test(arguments: [Key.Side.left, .right])
    func controlPressedAndLetGoWhileAHoldRecordsChangesNothing(_ side: Key.Side) throws {
        let rig = VoiceRig()
        let id = try rig.listen()
        rig.host.send(.voice(.text("hello world", id: id)))
        rig.press(side, .control)
        rig.wait(0.2)
        rig.release(side, .control)
        rig.wait(0.3)
        #expect(rig.starts == 1 && !rig.dictationEnded, "\(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .listening(id: id, text: "hello world"), "\(rig.host.composer.voice)")
        #expect(!rig.host.composer.listensHandsFree, "the hold became hands-free")
        rig.releaseFn()
        #expect(rig.stops == 1 && rig.cancels == 0 && rig.starts == 1, "\(rig.host.platformActions)")
        rig.wait(1)
        rig.host.send(.voice(.finished("hello world", id: id)))
        #expect(rig.host.document == "hello world", "\(rig.host.document)")
        #expect(rig.stops == 1 && rig.starts == 1, "\(rig.host.platformActions)")
    }
}
