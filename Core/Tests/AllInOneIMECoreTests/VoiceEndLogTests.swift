import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// Every end of a recording that the shell's own "voice N finished (… chars)" line doesn't tell says in the log how it
/// ended, one line, in the shell's style: "voice N cancelled (esc, 23 chars)" (dropped), "voice N finished (another key,
/// 23 chars)" (what was heard put in at once), "voice N stopped (silence, 23 chars)" (its final text to come). A fixed
/// reason and how many characters were heard, never any of them (AGENTS.md rule 4).
@Suite(.serialized)
struct VoiceEndLogTests {
    typealias Rig = VoicePairTests.Rig

    /// What each recording here hears: 23 characters, a length no other suite's recordings hear, so that their lines
    /// (logged meanwhile by suites running alongside) are told apart.
    static let heard = "quiet words for the log"

    func voiceOn<T>(_ body: () throws -> T) async rethrows -> T {
        try await Features.$voiceInputInTests.withValue(true) { try await withInterfaceLanguage("en") { try body() } }
    }

    /// The lines the core logs while `body` runs about a recording that heard `heard`, and every line that holds any of
    /// it.
    func logged(_ body: () throws -> Void) rethrows -> (lines: [String], leaks: [String]) {
        let lines = Locked<[String]>(initialState: [])
        let stop = CoreLog.listen { message in lines.withLock { $0.append(message) } }
        defer { stop() }
        try body()
        let all = lines.withLock { $0 }
        return (all.filter { $0.hasPrefix("voice ") && $0.hasSuffix(", 23 chars)") }, all.filter { $0.contains("quiet words") })
    }

    /// A recording started hands-free (the pair's tap) or by fn held, that heard `heard`: its id.
    func record(_ rig: Rig, handsFree: Bool) throws -> Int {
        if handsFree { rig.tapPair() } else { rig.fn(true); rig.wait(1) }
        let id = try #require(rig.starts.last, "no dictation: \(rig.host.platformActions)")
        rig.host.send(.voice(.text(Self.heard, id: id)))
        return id
    }

    @Test(arguments: [false, true])
    func escCancels(_ handsFree: Bool) async throws {
        try await voiceOn {
            let rig = Rig()
            var id = 0
            let log = try logged {
                id = try record(rig, handsFree: handsFree)
                rig.host.press(FakeHost.escape)
            }
            #expect(log.lines == ["voice \(id) cancelled (esc, 23 chars)"] && log.leaks.isEmpty, "\(log)")
        }
    }

    /// Another key: during a hold it is a shortcut's, nothing goes in; hands-free, what was heard goes in first.
    @Test(arguments: [false, true])
    func anotherKey(_ handsFree: Bool) async throws {
        try await voiceOn {
            let rig = Rig()
            var id = 0
            let log = try logged {
                id = try record(rig, handsFree: handsFree)
                rig.host.press(FakeHost.down)
            }
            let line = "voice \(id) \(handsFree ? "finished" : "cancelled") (another key, 23 chars)"
            #expect(log.lines == [line] && log.leaks.isEmpty, "\(log)")
            #expect(rig.host.document == (handsFree ? Self.heard : ""), "\(rig.host.document)")
        }
    }

    /// fn let go after a click or a key elsewhere while it was held: a shortcut's, dropped.
    @Test(arguments: [false, true])
    func theHoldReleasedAfterAClickOrAKeyElsewhere(_ click: Bool) async throws {
        try await voiceOn {
            let rig = Rig()
            var id = 0
            let log = try logged {
                id = try record(rig, handsFree: false)
                if click { rig.world.clicked = true } else { rig.world.keyElsewhere = true }
                rig.fn(false)
            }
            #expect(log.lines == ["voice \(id) cancelled (\(click ? "pointer" : "another key"), 23 chars)"], "\(log)")
        }
    }

    enum Leaving: String, CaseIterable, Sendable {
        case click, blur, away, appCancels
    }

    @Test(arguments: Leaving.allCases, [false, true])
    func leavingDrops(_ leaving: Leaving, _ handsFree: Bool) async throws {
        try await voiceOn {
            let rig = Rig()
            var id = 0
            let log = try logged {
                id = try record(rig, handsFree: handsFree)
                switch leaving {
                case .click: rig.host.send(.pointerDown)
                case .blur: rig.host.send(.blur)
                case .away: rig.host.userAway()
                case .appCancels: rig.host.send(.cancel)
                }
            }
            let reason = switch leaving {
            case .click: "pointer"
            case .blur: "focus lost"
            case .away: "away"
            case .appCancels: "app"
            }
            #expect(log.lines == ["voice \(id) cancelled (\(reason), 23 chars)"] && log.leaks.isEmpty, "\(leaving): \(log)")
        }
    }

    @Test func silenceStopsHandsFree() async throws {
        try await voiceOn {
            let rig = Rig(), clock = SessionClock(rig)
            var id = 0
            let log = try logged {
                id = try record(rig, handsFree: true)
                clock.advance(30)
            }
            #expect(log.lines == ["voice \(id) stopped (silence, 23 chars)"] && log.leaks.isEmpty, "\(log)")
        }
    }

    @Test func silenceWithNothingHeardCancels() async throws {
        try await voiceOn {
            let rig = Rig(), clock = SessionClock(rig)
            let lines = Locked<[String]>(initialState: [])
            let stop = CoreLog.listen { message in lines.withLock { $0.append(message) } }
            defer { stop() }
            rig.tapPair()
            let id = try #require(rig.starts.last, "no dictation: \(rig.host.platformActions)")
            clock.advance(30)
            #expect(lines.withLock { $0 }.contains("voice \(id) cancelled (silence, 0 chars)"), "\(lines.withLock { $0 })")
        }
    }

    /// The pair tapped again while the last one is still recognized: what was heard of that one goes in first.
    @Test func theNextRecordingPutsTheLastOneIn() async throws {
        try await voiceOn {
            let rig = Rig()
            var id = 0
            let log = try logged {
                id = try record(rig, handsFree: true)
                rig.tapPair()  // stopped: waiting for its final text
                rig.tapPair()  // and the next one starts
            }
            #expect(log.lines == ["voice \(id) finished (next recording, 23 chars)"] && log.leaks.isEmpty, "\(log)")
            #expect(rig.host.document == Self.heard, "\(rig.host.document)")
        }
    }

    /// The user's own stop (fn let go, the pair again) is the shell's line once the final text comes: none here.
    @Test(arguments: [false, true])
    func theUsersOwnStopLogsNothingHere(_ handsFree: Bool) async throws {
        try await voiceOn {
            let rig = Rig()
            let log = try logged {
                let id = try record(rig, handsFree: handsFree)
                if handsFree { rig.tapPair() } else { rig.fn(false) }
                rig.host.send(.voice(.finished(Self.heard, id: id)))
            }
            #expect(log.lines.isEmpty && log.leaks.isEmpty, "\(log)")
            #expect(rig.host.document == Self.heard)
        }
    }
}
