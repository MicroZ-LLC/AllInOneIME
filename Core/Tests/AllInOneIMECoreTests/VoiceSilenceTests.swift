import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// Hands-free dictation stops by itself after 30 seconds of silence (the owner, 2026-12-05): no new words recognized for
/// 30 s in a row, counted from its start or from the last new words. It ends as the pair's tap again ends it: one
/// `stopVoice`, and the final text goes in as recognized, nothing run or sent; nothing heard at all, it is dropped as Esc
/// drops it, nothing put in or said. A hold of fn never stops on its own: it ends when fn is let go.
@Suite(.serialized)
struct VoiceSilenceTests {
    typealias Rig = VoicePairTests.Rig

    func voiceOn<T>(_ body: () throws -> T) async rethrows -> T {
        try await Features.$voiceInputInTests.withValue(true) { try await withInterfaceLanguage("en") { try body() } }
    }

    @Test func handsFreeStopsAfterThirtySecondsOfSilenceNotBefore() async throws {
        try await voiceOn {
            let rig = Rig(), clock = SessionClock(rig)
            let id = try rig.handsFree()  // "hello world" heard as it starts
            clock.advance(29.5)
            #expect(rig.host.composer.voice == .listening(id: id, text: "hello world"), "\(rig.host.composer.voice)")
            #expect(rig.stops.isEmpty && rig.cancels.isEmpty, "stopped before 30 s: \(rig.host.platformActions)")
            clock.advance(0.5)
            #expect(rig.stops == [id] && rig.cancels.isEmpty, "\(rig.host.platformActions)")
            #expect(rig.host.composer.voice == .finishing(id: id, text: "hello world"), "\(rig.host.composer.voice)")
            #expect(!rig.host.composer.actsAfterVoice)
            // The final text goes in, also what the recognizer hadn't told yet: nothing lost.
            rig.host.send(.voice(.finished("hello world again", id: id)))
            #expect(rig.host.document == "hello world again" && rig.host.composer.voice == .off, "\(rig.host.document)")
            #expect(rig.notices.isEmpty, "\(rig.notices)")
            clock.advance(3600)
            #expect(rig.starts == [id] && rig.stops == [id] && rig.cancels.isEmpty, "\(rig.host.platformActions)")
        }
    }

    @Test func newWordsStartTheSilenceOver() async throws {
        try await voiceOn {
            let rig = Rig(), clock = SessionClock(rig)
            let id = try rig.handsFree()
            clock.advance(20)
            rig.host.send(.voice(.text("hello world and more", id: id)))
            clock.advance(25)  // 45 s since it started, 25 since the new words
            #expect(rig.host.composer.listensHandsFree && rig.stops.isEmpty && rig.cancels.isEmpty,
                    "stopped 25 s after the last words: \(rig.host.platformActions)")
            // The same words told again (the recognizer settling them) are no new speech: the clock goes on.
            rig.host.send(.voice(.text("hello world and more", id: id)))
            clock.advance(4.5)
            #expect(rig.host.composer.listensHandsFree && rig.stops.isEmpty, "\(rig.host.platformActions)")
            clock.advance(0.5)
            #expect(rig.stops == [id] && rig.cancels.isEmpty, "\(rig.host.platformActions)")
            #expect(rig.host.composer.voice == .finishing(id: id, text: "hello world and more"))
        }
    }

    @Test func nothingHeardAtAllEndsLikeACancel() async throws {
        try await voiceOn {
            let rig = Rig(), clock = SessionClock(rig)
            rig.tapPair()
            let id = try #require(rig.starts.last, "no dictation: \(rig.host.platformActions)")
            rig.host.send(.voice(.text("", id: id)))  // nothing recognized: no words
            clock.advance(29.5)
            #expect(rig.host.composer.listensHandsFree && rig.cancels.isEmpty, "\(rig.host.platformActions)")
            clock.advance(0.5)
            #expect(rig.cancels == [id] && rig.stops.isEmpty, "\(rig.host.platformActions)")
            #expect(rig.host.composer.voice == .off && !rig.host.composer.listensHandsFree)
            // Nothing put in, and no "Didn't catch that": the user said nothing to put in.
            rig.host.send(.voice(.finished("", id: id)))
            #expect(rig.host.document.isEmpty && rig.notices.isEmpty, "\(rig.host.document) \(rig.notices)")
        }
    }

    @Test func holdingFnNeverStopsOnItsOwn() async throws {
        try await voiceOn {
            let rig = Rig(), clock = SessionClock(rig)
            rig.fn(true)
            rig.wait(1)
            let id = try #require(rig.starts.last, "no hold: \(rig.host.platformActions)")
            rig.host.send(.voice(.text("hello world", id: id)))
            clock.advance(3600)
            #expect(rig.host.composer.voice == .listening(id: id, text: "hello world"), "\(rig.host.composer.voice)")
            #expect(rig.stops.isEmpty && rig.cancels.isEmpty, "\(rig.host.platformActions)")
            rig.fn(false)
            #expect(rig.stops == [id])
            rig.host.send(.voice(.finished("hello world", id: id)))
            #expect(rig.host.document == "hello world", "\(rig.host.document)")
        }
    }

    /// With a command typed, the words go into its draft as at the pair's tap; the command isn't run (only the action key
    /// runs it).
    @Test func theWordsGoIntoACommandsDraftAndNothingRuns() async throws {
        try await voiceOn {
            let rig = Rig(), clock = SessionClock(rig)
            rig.host.type("@i")
            rig.host.press(FakeHost.tab)
            #expect(rig.host.composer.draftCommand != nil, "no command draft: \(rig.host.composer.draft)")
            let id = try rig.handsFree()
            clock.advance(30)
            #expect(rig.stops == [id] && !rig.host.composer.actsAfterVoice, "\(rig.host.platformActions)")
            rig.host.send(.voice(.finished("hello world", id: id)))
            #expect(rig.host.composer.draft.hasSuffix("hello world") && !rig.host.composer.isLevelTwo,
                    "\(rig.host.composer.draft) \(rig.host.composer.phase)")
            #expect(rig.host.document.isEmpty, "\(rig.host.document)")
        }
    }

    /// Stopped by the user first, or another recording since: an earlier recording's silence never ends the one running.
    @Test func theSilenceOfAnEarlierRecordingEndsNothing() async throws {
        try await voiceOn {
            let rig = Rig(), clock = SessionClock(rig)
            let first = try rig.handsFree()
            clock.advance(10)
            rig.tapPair()  // stopped by the user
            rig.host.send(.voice(.finished("hello world", id: first)))
            clock.advance(10)
            let second = try rig.handsFree()
            #expect(second != first)
            clock.advance(25)  // past the first one's 30 s, 25 s into the second's
            #expect(rig.host.composer.voice == .listening(id: second, text: "hello world"), "\(rig.host.composer.voice)")
            #expect(rig.stops == [first] && rig.cancels.isEmpty, "\(rig.host.platformActions)")
            clock.advance(5)
            #expect(rig.stops == [first, second], "\(rig.host.platformActions)")
        }
    }
}

/// The session's timers on the rig's clock: each fires once due (asked for at the time the clock looked, its delay
/// after), the earliest first, as `advance` moves the time on; a timer asked for meanwhile is due from its own time.
final class SessionClock {
    let rig: VoicePairTests.Rig
    private var looked = 0
    private var due: [(at: TimeInterval, id: TimerID)] = []

    init(_ rig: VoicePairTests.Rig) {
        self.rig = rig
        look()
    }

    /// The timers asked for since the last look: due from now.
    private func look() {
        let outputs = rig.host.outputs
        for case let .startTimer(id, seconds) in outputs.dropFirst(looked) { due.append((rig.now + seconds, id)) }
        looked = outputs.count
    }

    /// `seconds` go by.
    func advance(_ seconds: TimeInterval) {
        look()
        let end = rig.now + seconds
        // A hair's tolerance: sums of the clock's fractions aren't exact.
        while let next = due.indices.filter({ due[$0].at <= end + 1e-6 }).min(by: { due[$0].at < due[$1].at }) {
            let timer = due.remove(at: next)
            rig.world.now = max(rig.now, timer.at)
            rig.host.fireTimers { $0 == timer.id }
            look()
        }
        rig.world.now = end
    }
}
