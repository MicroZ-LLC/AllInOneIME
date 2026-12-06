import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance tests for the total length limit of a hands-free recording (the owner, 2026-12-05), written
// from the specification only (the rig and its clock: VoiceRig.swift; the limit's other points:
// VoiceLimitAcceptanceTests.swift). The points, as each test names them:
// M6. An earlier recording's limit never ends a later one; each recording counts from its own start.
// M7. A recording ended otherwise (Esc, the pair tapped again, the focus lost, the user away, a click, another key,
//     30 s of silence): its limit's timer later does nothing.
// M8. The 30 s silence rule still works; whichever comes first ends the recording, once.
// M9. The core's log says "voice N stopped (limit, C chars)", or "voice N cancelled (limit, 0 chars)" when nothing was
//     heard; never the words.
// The limit is set to 1 minute here (`voiceLimitMinutes`), so that silence (30 s) and the limit can both come.

@Suite("Voice input hands-free: the length limit with other recordings, other ends and silence")
struct VoiceLimitEdgesAcceptanceTests {
    typealias Limit = VoiceLimitAcceptanceTests
}

// MARK: - M6 — an earlier recording's limit never ends a later one

extension VoiceLimitEdgesAcceptanceTests {
    /// How the earlier hands-free recording (new words every 20 s) ended.
    enum EarlierEnd: String, CaseIterable, Sendable {
        /// The pair tapped again at 45 s, its final text in; the later one starts 5 s after.
        case tappedAgain
        /// Esc at 45 s; the later one starts 5 s after.
        case esc
        /// The pair tapped again at 45 s; the later one starts 2 s after, its final text not in yet.
        case stoppedAndTheNextStartsWhileItIsRecognized
        /// Its own limit at 60 s, its final text in; the later one starts 10 s after.
        case itsLimit
    }

    /// When the earlier recording's timers still to come fire: each as it comes due, or held back and fired late (the Mac
    /// busy or asleep) so many seconds into the later recording.
    enum Fired: String, CaseIterable, Sendable {
        case whenDue, lateAfter1s, lateAfter25s, lateAfter59s

        var lateAfter: TimeInterval? {
            switch self {
            case .whenDue: nil
            case .lateAfter1s: 1
            case .lateAfter25s: 25
            case .lateAfter59s: 59
            }
        }
    }

    /// Each way the earlier's timers fire, for each end of it and each start of the later one: the later one, new words
    /// every 20 s, records until its own minute (a hold: on and on), and then stops once.
    @Test(arguments: EarlierEnd.allCases, VoiceStart.allCases)
    func anEarlierRecordingsLimitNeverEndsALaterOne(_ end: EarlierEnd, _ later: VoiceStart) throws {
        for fired in Fired.allCases { try earlierLimit(end, later, fired) }
    }

    private func earlierLimit(_ end: EarlierEnd, _ later: VoiceStart, _ fired: Fired) throws {
        let rig = Limit.rig(minutes: 1), clock = VoiceRig.Clock(rig)
        let earlier = try clock.listenHandsFree(heard: "hello")
        let what = "\(end), \(later), \(fired)"
        switch end {
        case .tappedAgain, .esc, .stoppedAndTheNextStartsWhileItIsRecognized:
            let heard = Limit.talk(clock, earlier, for: 45, heard: "hello")
            if end == .esc { rig.host.press(FakeHost.escape) } else { clock.tapPair() }
            if end == .tappedAgain { rig.host.send(.voice(.finished(heard, id: earlier))) }
            clock.advance(end == .stoppedAndTheNextStartsWhileItIsRecognized ? 2 : 5)
        case .itsLimit:
            let heard = Limit.talk(clock, earlier, for: 60, heard: "hello")
            #expect(rig.stops == 1 && rig.host.platformActions.last == .stopVoice(id: earlier), "\(what): \(rig.host.platformActions)")
            rig.host.send(.voice(.finished(heard, id: earlier)))
            clock.advance(10)
        }
        let late = fired.lateAfter == nil ? [] : clock.takePending()
        let next = try later == .pair ? clock.listenHandsFree(heard: "again") : clock.listen()
        if later == .hold { rig.host.send(.voice(.text("again", id: next))) }
        #expect(next != earlier, "\(what): \(rig.host.platformActions)")
        let ended = { rig.host.platformActions.filter { $0 == .stopVoice(id: next) || $0 == .cancelVoice(id: next) }.count }
        var heard = "again", elapsed: TimeInterval = 0
        if let after = fired.lateAfter {
            heard = Limit.talk(clock, next, for: after, heard: heard)
            elapsed = after
            for timer in late { rig.host.send(.timer(timer)) }
            #expect(rig.host.composer.voice == .listening(id: next, text: heard) && ended() == 0, "\(what): \(rig.host.platformActions)")
        }
        heard = Limit.talk(clock, next, for: 59.5 - elapsed, heard: heard)
        #expect(rig.host.composer.voice == .listening(id: next, text: heard) && ended() == 0,
                "\(what): 59.5 s into the later: \(rig.host.platformActions)")
        #expect(rig.host.composer.listensHandsFree == (later == .pair), "\(what)")
        switch later {
        case .pair:
            // Its own minute, counted from its own start: it stops, once.
            clock.advance(0.5)
            #expect(ended() == 1 && rig.host.platformActions.last == .stopVoice(id: next), "\(what): \(rig.host.platformActions)")
            clock.advance(120)
            #expect(ended() == 1, "\(what): \(rig.host.platformActions)")
        case .hold:
            heard = Limit.talk(clock, next, for: 3600, heard: heard)
            #expect(rig.host.composer.voice == .listening(id: next, text: heard) && ended() == 0, "\(what): \(rig.host.platformActions)")
            rig.releaseFn()
            #expect(ended() == 1 && rig.host.platformActions.last == .stopVoice(id: next), "\(what): \(rig.host.platformActions)")
        }
    }

    /// Three recordings one after the other, each started a while after the last stopped at its own minute: each
    /// records its full minute, from its own start.
    @Test func eachRecordingCountsFromItsOwnStart() throws {
        let rig = Limit.rig(minutes: 1), clock = VoiceRig.Clock(rig)
        for (index, pause) in [13.0, 0.5, 37.25].enumerated() {
            let id = try clock.listenHandsFree(heard: "take \(index)")
            let heard = Limit.talk(clock, id, for: 59.5, heard: "take \(index)")
            #expect(rig.host.composer.voice == .listening(id: id, text: heard) && rig.stops == index,
                    "take \(index), 59.5 s: \(rig.host.platformActions)")
            clock.advance(0.5)
            #expect(rig.stops == index + 1 && rig.host.platformActions.last == .stopVoice(id: id),
                    "take \(index), 60 s: \(rig.host.platformActions)")
            rig.host.send(.voice(.finished(heard, id: id)))
            clock.advance(pause)
        }
        #expect(rig.starts == 3 && rig.cancels == 0, "\(rig.host.platformActions)")
    }
}

// MARK: - M7 — a recording ended otherwise: its limit's timer later does nothing

extension VoiceLimitEdgesAcceptanceTests {
    /// How a hands-free recording that heard words ends before its minute (at 45 s; silence at 30 s).
    enum OtherEnd: String, CaseIterable, Sendable {
        case esc, tappedAgain
        /// The pair tapped again; its final text comes only after the minute.
        case tappedAgainStillRecognizedAtTheLimit
        case focusLost, away, clickInTheField
        /// ←: what was heard goes in, then the key is the app's.
        case anotherKey
        /// 30 s with no new words.
        case silence
    }

    @Test(arguments: OtherEnd.allCases)
    func aRecordingEndedOtherwiseIsNotTouchedByItsLimit(_ end: OtherEnd) throws {
        let rig = Limit.rig(minutes: 1), clock = VoiceRig.Clock(rig)
        let id = try clock.listenHandsFree(heard: "hello")
        var heard = "hello"
        if end != .silence { heard = Limit.talk(clock, id, for: 45, heard: heard) }
        switch end {
        case .esc: rig.host.press(FakeHost.escape)
        case .tappedAgain, .tappedAgainStillRecognizedAtTheLimit: clock.tapPair()
        case .focusLost: rig.host.send(.blur)
        case .away: rig.host.userAway()
        case .clickInTheField:
            rig.world.clickedMeanwhile = true
            rig.host.send(.pointerDown)
            rig.world.clickedMeanwhile = false
        case .anotherKey: rig.host.press(KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}"))
        case .silence: clock.advance(30)
        }
        #expect(rig.dictationEnded && rig.stops + rig.cancels == 1, "\(end): \(rig.host.platformActions)")
        if end == .tappedAgain || end == .silence {
            clock.advance(0.25)
            rig.host.send(.voice(.finished(heard, id: id)))
        }
        // Afterwards pinyin typed where the field still has the focus and nothing waits for its final text, then the
        // minute and long after.
        if end != .focusLost && end != .tappedAgainStillRecognizedAtTheLimit { rig.host.type("ni") }
        let outputs = rig.host.outputs.count, actions = rig.host.platformActions
        let (voice, document, preedit, draft) = (rig.host.composer.voice, rig.host.document, rig.host.preedit,
                                                 rig.host.composer.draft)
        clock.advance(60)
        if end == .tappedAgainStillRecognizedAtTheLimit {
            #expect(rig.host.composer.voice == .finishing(id: id, text: heard), "\(rig.host.composer.voice)")
            #expect(rig.host.platformActions == actions, "a second stop: \(rig.host.platformActions)")
            rig.host.send(.voice(.finished(heard, id: id)))
            #expect(rig.host.document == document + heard, "\(rig.host.document)")
            return
        }
        clock.advance(3600)
        #expect(rig.host.platformActions == actions, "\(end): \(rig.host.platformActions)")
        #expect(rig.host.composer.voice == voice, "\(end): \(rig.host.composer.voice)")
        #expect(rig.host.document == document && rig.host.preedit == preedit && rig.host.composer.draft == draft,
                "\(end): \(rig.host.document) \(rig.host.preedit) \(rig.host.composer.draft)")
        #expect(rig.noticesAlone(since: outputs).isEmpty, "\(end): \(rig.noticesAlone(since: outputs))")
    }
}

// MARK: - M8 — the 30 s of silence still end it; whichever comes first

extension VoiceLimitEdgesAcceptanceTests {
    /// A hands-free recording with a limit of 1 minute: what it hears at its start and when new words come after.
    enum Race: String, CaseIterable, Sendable {
        /// Words at the start, none after: silence at 30 s.
        case silenceFirst
        /// Nothing heard at all: silence at 30 s, cancelled.
        case silenceFirstNothingHeard
        /// New words at 20 s, none after: silence at 50 s.
        case silenceAfterLaterWords
        /// New words at 20 and 40 s (silence would be at 70 s): the limit at 60 s.
        case limitFirst
        /// New words at 15 and 30 s: silence and the limit both at 60 s.
        case bothAtOnce

        var heard: String { self == .silenceFirstNothingHeard ? "" : "hello" }
        var wordsAt: [TimeInterval] {
            switch self {
            case .silenceFirst, .silenceFirstNothingHeard: []
            case .silenceAfterLaterWords: [20]
            case .limitFirst: [20, 40]
            case .bothAtOnce: [15, 30]
            }
        }

        /// When it ends, from its start.
        var end: TimeInterval {
            switch self {
            case .silenceFirst, .silenceFirstNothingHeard: 30
            case .silenceAfterLaterWords: 50
            case .limitFirst, .bothAtOnce: 60
            }
        }
    }

    @Test(arguments: Race.allCases)
    func whicheverComesFirstEndsItOnce(_ race: Race) throws {
        let rig = Limit.rig(minutes: 1), clock = VoiceRig.Clock(rig)
        let start = rig.host.outputs.count
        let id = try clock.listenHandsFree(heard: race.heard), started = rig.world.now
        var heard = race.heard
        for at in race.wordsAt {
            clock.advance(started + at - rig.world.now)
            heard = "words at \(Int(at))"
            rig.host.send(.voice(.text(heard, id: id)))
        }
        clock.advance(started + race.end - 0.5 - rig.world.now)
        #expect(rig.host.composer.voice == .listening(id: id, text: heard) && !rig.dictationEnded,
                "\(race): 0.5 s before \(race.end) s: \(rig.host.platformActions)")
        clock.advance(0.5)
        if heard.isEmpty {
            #expect(rig.cancels == 1 && rig.stops == 0 && rig.host.composer.voice == .off, "\(race): \(rig.host.platformActions)")
        } else {
            #expect(rig.stops == 1 && rig.cancels == 0 && rig.host.platformActions.last == .stopVoice(id: id),
                    "\(race): \(rig.host.platformActions)")
            #expect(rig.host.composer.voice == .finishing(id: id, text: heard), "\(race): \(rig.host.composer.voice)")
            clock.advance(0.25)
            rig.host.send(.voice(.finished(heard, id: id)))
            #expect(rig.host.document == heard, "\(race): \(rig.host.document)")
        }
        // Whatever else was due comes and goes: nothing more.
        clock.advance(3600)
        #expect(rig.starts == 1 && rig.stops + rig.cancels == 1, "\(race): \(rig.host.platformActions)")
        #expect(rig.host.document == heard && rig.host.composer.voice == .off, "\(race): \(rig.host.document)")
        #expect(rig.noticesAlone(since: start).isEmpty, "\(race): \(rig.noticesAlone(since: start))")
    }
}

// MARK: - M9 — what the log says

/// The log is heard as the core writes it (`CoreLog.listen`); it is the process's, so the suites running alongside log
/// into it too: the stopped recording here hears `heard`, a length no other suite's does, and the cancelled one has an
/// id no other suite's reaches (after 30 recordings in its field). This suite runs one test at a time.
@Suite("Voice input hands-free: the log says a recording ended at its limit", .serialized)
struct VoiceLimitLogAcceptanceTests {
    typealias Limit = VoiceLimitAcceptanceTests

    /// What the stopped recording hears last: 45 characters.
    static let heard = "nimble wombats juggle saffron kumquats gently"
    /// What it heard before, and what the cancelled one hears before its text is revised away.
    static let before = ["nimble wombats", "nimble wombats juggle"]

    /// The lines holding any of the words heard.
    static func leaks(_ lines: [String]) -> [String] {
        let words = Set((before + [heard]).flatMap { $0.split(separator: " ") })
        return lines.filter { line in words.contains { line.contains($0) } }
    }

    /// Hands-free with a limit of 1 minute: `texts` told at 10, 35 and 50 s; then the clock to 59.5 s. Its id.
    static func record(_ clock: VoiceRig.Clock, _ texts: [String]) throws -> Int {
        let id = try clock.listenHandsFree(), started = clock.rig.world.now
        for (at, text) in zip([10.0, 35, 50], texts) {
            clock.advance(started + at - clock.rig.world.now)
            clock.rig.host.send(.voice(.text(text, id: id)))
        }
        clock.advance(started + 59.5 - clock.rig.world.now)
        #expect(clock.rig.host.composer.voice == .listening(id: id, text: texts.last ?? ""),
                "59.5 s: \(clock.rig.host.platformActions)")
        return id
    }

    @Test func atTheLimitTheLogSaysStoppedWithTheCharactersHeard() throws {
        #expect(Self.heard.count == 45)
        let rig = Limit.rig(minutes: 1), clock = VoiceRig.Clock(rig)
        var id = -1, atTheLimit: [String] = []
        let lines = try VoiceEndLogAcceptanceTests.logged {
            id = try Self.record(clock, Self.before + [Self.heard])
            atTheLimit = VoiceEndLogAcceptanceTests.logged { clock.advance(0.5) }
            // The final text, a long while after: nothing more.
            clock.advance(0.5)
            rig.host.send(.voice(.finished(Self.heard, id: id)))
            clock.advance(3600)
        }
        #expect(rig.stops == 1 && rig.host.document == Self.heard, "\(rig.host.platformActions) \(rig.host.document)")
        let line = "voice \(id) stopped (limit, 45 chars)"
        #expect(atTheLimit.filter { $0.hasSuffix(" 45 chars)") } == [line], "as it ended: \(atTheLimit)")
        #expect(lines.filter { $0.hasPrefix("voice ") && $0.hasSuffix(" 45 chars)") } == [line], "\(lines)")
        #expect(Self.leaks(lines).isEmpty, "the words heard logged: \(Self.leaks(lines))")
    }

    @Test(arguments: VoiceLimitAcceptanceTests.Blank.allCases)
    func atTheLimitWithNothingHeardTheLogSaysCancelledWithNoCharacters(_ blank: VoiceLimitAcceptanceTests.Blank) throws {
        let rig = Limit.rig(minutes: 1), clock = VoiceRig.Clock(rig)
        // Thirty recordings the user ended first, so that this one's id is one no other suite's recording has as it logs
        // alongside (an id's lines with 0 characters can't be told apart otherwise).
        for _ in 1...30 {
            let id = try clock.listen()
            rig.host.send(.voice(.text("ok", id: id)))
            rig.releaseFn()
            rig.host.send(.voice(.finished("ok", id: id)))
            clock.advance(1)
        }
        let document = rig.host.document
        var id = -1
        let lines = try VoiceEndLogAcceptanceTests.logged {
            id = try Self.record(clock, Self.before + [blank.text])
            clock.advance(0.5)
            clock.advance(0.5)
            rig.host.send(.voice(.finished(Self.heard, id: id)))
            clock.advance(3600)
        }
        #expect(id > 30, "\(id)")
        #expect(rig.cancels == 1 && rig.host.document == document, "\(rig.host.platformActions) \(rig.host.document)")
        let about = lines.filter { $0.hasPrefix("voice \(id) ") }
        #expect(about == ["voice \(id) cancelled (limit, 0 chars)"], "\(blank): \(about)")
        #expect(Self.leaks(lines).isEmpty, "\(blank): the words heard logged: \(Self.leaks(lines))")
    }
}
