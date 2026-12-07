import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance tests for what the core's log says when a recording ends (the owner, 2026-12-05), written from
// the specification only (the rig and its clock: VoiceRig.swift). The points, as each test names them:
// L1. Each recording the user did not end themselves writes exactly one core log line "voice N <verb> (<reason>, C
//     chars)": N the recording's id (as told to the shell, `PlatformAction.startVoice`), C how many characters it heard;
//     verbs cancelled (nothing of it in), finished (what was heard put in at once), stopped (its final text to come);
//     reasons esc, another key, pointer, focus lost, away, silence, next recording, app, secure input, other.
// L2. The line never holds the heard words (nor does any other line logged meanwhile).
// L3. The user's own stop (fn let go, fn ⌃ tapped again, the action key) writes no such core line: the shell says the
//     final transcript's.
// Covered: Esc; another key while fn is held (cancelled) and during hands-free (finished, the heard words in first); a
// click in the field (pointer); the focus lost; the user away (lock, sleep); silence with words (stopped) and without
// (cancelled, 0 chars); a new recording while the last one is still recognizing (finished, next recording).
// The log is heard as the core writes it (`CoreLog.listen`); it is the process's, so the suites running alongside log
// into it too: the recordings here hear `heard`, a length no other suite's do, and this suite runs one test at a time.

@Suite("Voice input: the log says how a recording ended", .serialized)
struct VoiceEndLogAcceptanceTests {
    /// What the recordings here hear: 37 characters.
    static let heard = "zephyr quokkas munch marmalade toasts"

    /// Every line the core logs while `body` runs.
    static func logged(_ body: () throws -> Void) rethrows -> [String] {
        let lines = Locked<[String]>(initialState: [])
        let stop = CoreLog.listen { line in lines.withLock { $0.append(line) } }
        defer { stop() }
        try body()
        return lines.withLock { $0 }
    }

    /// The lines about a recording that heard `heard` ("voice …, 37 chars)"), whatever their form.
    static func aboutHeard(_ lines: [String]) -> [String] {
        lines.filter { $0.hasPrefix("voice ") && $0.hasSuffix(" \(heard.count) chars)") }
    }

    /// The lines holding any of the heard words.
    static func leaks(_ lines: [String]) -> [String] {
        let words = heard.split(separator: " ")
        return lines.filter { line in words.contains { line.contains($0) } }
    }

    /// A recording that hears `heard`: hands-free (the pair tapped) or a hold (fn held, still held). Its id.
    static func record(_ clock: VoiceRig.Clock, handsFree: Bool) throws -> Int {
        let id = try handsFree ? clock.listenHandsFree() : clock.listen()
        clock.rig.host.send(.voice(.text(heard, id: id)))
        return id
    }
}

// MARK: - L1, L2 — an end the user didn't choose: one line

extension VoiceEndLogAcceptanceTests {
    /// How a recording that heard `heard` ends, not by the user's own stop.
    enum End: String, CaseIterable, Sendable {
        case escHeld, escHandsFree
        /// fn-Home, a key handed to the input method, while fn is held; fn let go after.
        case keyWithFnHeld
        /// A key the app or the system took (only the shell can tell) while fn is held; fn let go after.
        case keyOnlyTheSystemSawWithFnHeld
        /// ← during hands-free: what was heard goes in first, then the key is the app's.
        case keyHandsFree
        case clickInTheFieldHeld, clickInTheFieldHandsFree
        case focusLostHeld, focusLostHandsFree
        case awayHeld, awayHandsFree
        /// Hands-free, 30 s with no new words.
        case silence

        var handsFree: Bool {
            switch self {
            case .escHandsFree, .keyHandsFree, .clickInTheFieldHandsFree, .focusLostHandsFree, .awayHandsFree, .silence: true
            default: false
            }
        }

        /// The line's verb and reason.
        var said: (verb: String, reason: String) {
            switch self {
            case .escHeld, .escHandsFree: ("cancelled", "esc")
            case .keyWithFnHeld, .keyOnlyTheSystemSawWithFnHeld: ("cancelled", "another key")
            case .keyHandsFree: ("finished", "another key")
            case .clickInTheFieldHeld, .clickInTheFieldHandsFree: ("cancelled", "pointer")
            case .focusLostHeld, .focusLostHandsFree: ("cancelled", "focus lost")
            case .awayHeld, .awayHandsFree: ("cancelled", "away")
            case .silence: ("stopped", "silence")
            }
        }

        func happen(_ clock: VoiceRig.Clock) {
            let rig = clock.rig
            switch self {
            case .escHeld, .escHandsFree: rig.host.press(FakeHost.escape)
            case .keyWithFnHeld: rig.host.press(KeyEvent(keyCode: VirtualKey.home, characters: "\u{F729}"))
            case .keyOnlyTheSystemSawWithFnHeld: rig.world.keyPressedMeanwhile = true
            case .keyHandsFree: rig.host.press(KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}"))
            case .clickInTheFieldHeld, .clickInTheFieldHandsFree:
                rig.world.clickedMeanwhile = true
                rig.host.send(.pointerDown)
            case .focusLostHeld, .focusLostHandsFree: rig.host.send(.blur)
            case .awayHeld, .awayHandsFree: rig.host.userAway()
            case .silence: clock.advance(30)
            }
        }
    }

    @Test(arguments: End.allCases)
    func aRecordingTheUserDidNotEndWritesOneLine(_ end: End) throws {
        let rig = VoiceRig(), clock = VoiceRig.Clock(rig)
        var id = -1
        let lines = try Self.logged {
            id = try Self.record(clock, handsFree: end.handsFree)
            clock.advance(2)
            end.happen(clock)
            // Afterwards fn let go (a hold's), the recognizer's final text, a long while with every timer due: no more.
            clock.advance(0.5)
            if rig.world.held.contains(.function) { rig.releaseFn() }
            clock.advance(0.5)
            rig.host.send(.voice(.finished(Self.heard, id: id)))
            clock.advance(60)
        }
        let (verb, reason) = end.said
        #expect(Self.aboutHeard(lines) == ["voice \(id) \(verb) (\(reason), 37 chars)"], "\(end): \(Self.aboutHeard(lines))")
        #expect(Self.leaks(lines).isEmpty, "\(end): the words heard logged: \(Self.leaks(lines))")
        // As the line says: nothing of it in, or what was heard in.
        #expect(rig.host.document == (verb == "cancelled" ? "" : Self.heard), "\(end): \(rig.host.document)")
        #expect(rig.host.composer.voice == .off, "\(end): \(rig.host.composer.voice)")
    }

    /// The line comes as the recording ends, not later (the hands-free ones, which end at once).
    @Test(arguments: End.allCases.filter { $0.handsFree })
    func theLineIsWrittenAsTheRecordingEnds(_ end: End) throws {
        let rig = VoiceRig(), clock = VoiceRig.Clock(rig)
        var id = -1, before: [String] = []
        let lines = try Self.logged {
            id = try Self.record(clock, handsFree: true)
            clock.advance(2)
            let partial = Locked<[String]>(initialState: [])
            let stop = CoreLog.listen { line in partial.withLock { $0.append(line) } }
            end.happen(clock)
            stop()
            before = partial.withLock { $0 }
        }
        let (verb, reason) = end.said
        #expect(Self.aboutHeard(before) == ["voice \(id) \(verb) (\(reason), 37 chars)"], "\(end): \(Self.aboutHeard(lines))")
    }

    /// Silence with nothing heard at all: cancelled, 0 characters.
    @Test func silenceWithNothingHeardWritesCancelledWithNoCharacters() throws {
        let rig = VoiceRig(), clock = VoiceRig.Clock(rig)
        // Twenty recordings the user ended first, so that this one's id is one no other suite's recording has as it logs
        // alongside (an id's lines with 0 characters can't be told apart otherwise).
        for _ in 1...20 {
            let id = try clock.listen()
            rig.host.send(.voice(.text("ok", id: id)))
            rig.releaseFn()
            rig.host.send(.voice(.finished("ok", id: id)))
            clock.advance(1)
        }
        let document = rig.host.document
        var id = -1
        let lines = try Self.logged {
            id = try clock.listenHandsFree()
            clock.advance(30)
            clock.advance(0.5)
            rig.host.send(.voice(.finished(Self.heard, id: id)))
            clock.advance(60)
        }
        #expect(id > 20, "\(id)")
        let about = lines.filter { $0.hasPrefix("voice \(id) ") }
        #expect(about == ["voice \(id) cancelled (silence, 0 chars)"], "\(about)")
        #expect(Self.leaks(lines).isEmpty, "\(Self.leaks(lines))")
        #expect(rig.host.document == document, "\(rig.host.document)")
    }
}

// MARK: - L1 — a new recording while the last is being recognized; L3 — the user's own stop

extension VoiceEndLogAcceptanceTests {
    /// The last recording stopped by the user (the pair tapped again, fn let go), its final text not in yet, when the next
    /// starts (the pair tapped, fn held): the last one's words go in at once, its line "finished (next recording, …)".
    @Test(arguments: VoiceStart.allCases, VoiceStart.allCases)
    func aNewRecordingWhileTheLastIsRecognizedWritesFinishedNextRecording(_ last: VoiceStart, _ next: VoiceStart) throws {
        let rig = VoiceRig(), clock = VoiceRig.Clock(rig)
        var id = -1
        let lines = try Self.logged {
            id = try Self.record(clock, handsFree: last == .pair)
            clock.advance(2)
            if last == .pair { clock.tapPair() } else { rig.releaseFn() }
            #expect(rig.host.composer.voice == .finishing(id: id, text: Self.heard), "\(last): \(rig.host.composer.voice)")
            clock.advance(0.5)
            let second = try next == .pair ? clock.listenHandsFree() : clock.listen()
            #expect(second != id && rig.host.document == Self.heard, "\(last), \(next): \(rig.host.document)")
            // The last one's late final text, and the next one ended by the user: nothing more about the last.
            rig.host.send(.voice(.finished(Self.heard + " more", id: id)))
            rig.host.send(.voice(.text("again", id: second)))
            clock.advance(2)
            if next == .pair { clock.tapPair() } else { rig.releaseFn() }
            rig.host.send(.voice(.finished("again", id: second)))
            clock.advance(60)
        }
        #expect(Self.aboutHeard(lines) == ["voice \(id) finished (next recording, 37 chars)"],
                "\(last), \(next): \(Self.aboutHeard(lines))")
        #expect(Self.leaks(lines).isEmpty, "\(Self.leaks(lines))")
        #expect(rig.host.document.hasPrefix(Self.heard) && !rig.host.document.contains("more"), "\(rig.host.document)")
    }

    /// How the user ends a recording themselves.
    enum OwnStop: String, CaseIterable, Sendable {
        case fnLetGo, pairAgain
        /// ⏎ with a command's draft (the action key): during a hold (fn let go after), or hands-free.
        case actionKeyHeld, actionKeyHandsFree

        var handsFree: Bool { self == .pairAgain || self == .actionKeyHandsFree }
        var command: Bool { self == .actionKeyHeld || self == .actionKeyHandsFree }
    }

    @Test(arguments: OwnStop.allCases)
    func theUsersOwnStopWritesNoLine(_ stop: OwnStop) throws {
        let rig = VoiceRig(), clock = VoiceRig.Clock(rig)
        if stop.command { rig.improveDraft() }
        let lines = try Self.logged {
            let id = try Self.record(clock, handsFree: stop.handsFree)
            clock.advance(2)
            switch stop {
            case .fnLetGo: rig.releaseFn()
            case .pairAgain: clock.tapPair()
            case .actionKeyHeld:
                rig.host.press(FakeHost.enter)
                clock.advance(0.25)
                rig.releaseFn()
            case .actionKeyHandsFree: rig.host.press(FakeHost.enter)
            }
            #expect(rig.stops == 1 && rig.cancels == 0, "\(stop): \(rig.host.platformActions)")
            clock.advance(1)
            rig.host.send(.voice(.finished(Self.heard, id: id)))
            if stop.command { rig.host.settle(timeout: 15) { !rig.model.requests.isEmpty } }
            clock.advance(60)
        }
        #expect(Self.aboutHeard(lines).isEmpty, "\(stop): \(Self.aboutHeard(lines))")
        #expect(Self.leaks(lines).isEmpty, "\(stop): \(Self.leaks(lines))")
        if stop.command {
            #expect(!rig.model.requests.isEmpty, "\(stop): the command didn't run")
        } else {
            #expect(rig.host.document == Self.heard, "\(stop): \(rig.host.document)")
        }
    }
}
