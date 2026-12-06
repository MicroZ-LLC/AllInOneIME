import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance tests for the total length limit of a hands-free recording (the owner, 2026-12-05), written
// from the specification only (the rig and its clock: VoiceRig.swift). A recording started by a tap of fn ⌃ goes on at
// most `voiceLimitMinutes` minutes in all (the config's key: 10 by default, 1 to 60), new words heard or not. The
// points, as each test names them:
// M1. With new words heard every 20 s: still recording 0.5 s before the limit; exactly one stop at the limit; the final
//     text goes in as on the user's own second tap of fn ⌃; nothing is run or sent; no notice.
// M2. No key in the config: 10 minutes. 1, 5, 30 and 60 are used as they are; 0 and -3 act as 1; 61 and 1000 as 60;
//     "ten", 2.5 and null as 10.
// M3. At the limit with nothing heard (the text empty or only spaces): cancelled, nothing in, no "didn't catch that"
//     notice.
// M4. A hold of fn (push-to-talk) has no limit: an hour held doesn't stop it.
// M5. With a command typed, the words go into the command's draft and the command doesn't run.
// (M6 to M9, an earlier recording's limit, a recording ended otherwise, the 30 s of silence, the log:
// VoiceLimitEdgesAcceptanceTests.swift. M10 to M12, Settings, the config file, sync and the AI assistant:
// VoiceLimitSettingsAcceptanceTests.swift.)
// The limit is read from the settings the session is given (`SessionServices.loadSettings`, the rig's `settings`). The
// session is told of time as the Mac tells it (`VoiceRig.Clock`): each timer fires once its own delay has gone by.

@Suite("Voice input hands-free: a recording stops at its length limit")
struct VoiceLimitAcceptanceTests {
    /// A rig whose settings set the limit to `minutes` (nil: the config's default, the key not set).
    static func rig(minutes: Int?, ui: String = "en") -> VoiceRig {
        var config = Config.default
        if let minutes { config.voiceLimitMinutes = minutes }
        return VoiceRig(settings: config, ui: ui)
    }

    /// New words for dictation `id` every 20 s from now, for `seconds` (none at the moment `seconds` ends), each a text
    /// not told before (the clock's time in it): the last told, or `heard` when none was.
    @discardableResult
    static func talk(_ clock: VoiceRig.Clock, _ id: Int, for seconds: TimeInterval, heard: String = "") -> String {
        var said = heard, elapsed: TimeInterval = 0
        while elapsed + 20 < seconds {
            clock.advance(20)
            elapsed += 20
            said = "words at \(Int(clock.rig.world.now * 16))"
            clock.rig.host.send(.voice(.text(said, id: id)))
        }
        clock.advance(seconds - elapsed)
        return said
    }
}

// MARK: - M1, M5 — at the limit: one stop, as the pair's tap again

extension VoiceLimitAcceptanceTests {
    /// The default limit, 10 minutes, new words every 20 s: recording at 9:59.5, one stop at 10:00, the final text in.
    @Test(arguments: ["en", "zh"])
    func atTheDefaultTenMinutesItStopsOnceAndTheFinalTextGoesIn(_ ui: String) throws {
        let rig = Self.rig(minutes: nil, ui: ui), clock = VoiceRig.Clock(rig)
        let start = rig.host.outputs.count
        let id = try clock.listenHandsFree(heard: "hello")
        let heard = Self.talk(clock, id, for: 600 - 0.5, heard: "hello")
        #expect(rig.host.composer.voice == .listening(id: id, text: heard), "9:59.5: \(rig.host.composer.voice)")
        #expect(rig.host.composer.listensHandsFree && rig.starts == 1 && !rig.dictationEnded,
                "9:59.5: \(rig.host.platformActions)")
        clock.advance(0.5)
        #expect(rig.stops == 1 && rig.cancels == 0, "10:00: \(rig.host.platformActions)")
        #expect(rig.host.platformActions.last == .stopVoice(id: id), "\(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .finishing(id: id, text: heard), "\(rig.host.composer.voice)")
        #expect(!rig.host.composer.actsAfterVoice, "set to send once recognized")
        // The recognizer's final text goes in, all of it.
        clock.advance(0.5)
        rig.host.send(.voice(.finished("Final words, all of them.", id: id)))
        #expect(rig.host.document == "Final words, all of them." && rig.host.composer.voice == .off,
                "\(rig.host.document)")
        // Nothing more, however long: no second stop, nothing run or sent, nothing said.
        clock.advance(3600)
        #expect(rig.starts == 1 && rig.stops == 1 && rig.cancels == 0, "\(rig.host.platformActions)")
        #expect(rig.host.document == "Final words, all of them.", "\(rig.host.document)")
        #expect(rig.model.requests.isEmpty, "something was sent to the AI")
        #expect(rig.noticesAlone(since: start).isEmpty && rig.notices(since: start).isEmpty,
                "\(rig.noticesAlone(since: start))")
        #expect(!rig.said(VoiceSilenceAcceptanceTests.didNotHear[ui] ?? "", since: start))
    }

    /// M1, M5: the stop at the limit is the pair's tap again (0.5 s before the limit, in a twin field): the same asked of
    /// the recognizer, the same state and panel, the same text in, in the field or in a command's draft; nothing run,
    /// nothing said.
    @Test(arguments: [1, 10], [false, true])
    func theStopAtTheLimitIsThePairsTapAgain(_ minutes: Int, _ withCommand: Bool) throws {
        let limit = TimeInterval(minutes * 60)
        let ended = Self.rig(minutes: minutes), tapped = Self.rig(minutes: minutes)
        let endedClock = VoiceRig.Clock(ended), tappedClock = VoiceRig.Clock(tapped)
        if withCommand { ended.improveDraft(); tapped.improveDraft() }
        let start = ended.host.outputs.count, tappedStart = tapped.host.outputs.count
        let id = try endedClock.listenHandsFree(heard: "hello")
        #expect(try tappedClock.listenHandsFree(heard: "hello") == id)
        let heard = Self.talk(endedClock, id, for: limit, heard: "hello")
        #expect(Self.talk(tappedClock, id, for: limit - 0.5, heard: "hello") == heard)
        tappedClock.tapPair()  // the first let go 3/16 s after: before the limit
        tappedClock.advance(0.5 - 3 / 16)
        #expect(ended.world.now == tapped.world.now)
        #expect(ended.stops == 1 && ended.cancels == 0, "\(minutes) min: \(ended.host.platformActions)")
        #expect(ended.host.platformActions == tapped.host.platformActions,
                "limit \(ended.host.platformActions), tapped \(tapped.host.platformActions)")
        #expect(ended.host.composer.voice == tapped.host.composer.voice
                    && ended.host.composer.voice == .finishing(id: id, text: heard), "\(ended.host.composer.voice)")
        #expect(ended.host.composer.actsAfterVoice == tapped.host.composer.actsAfterVoice
                    && !ended.host.composer.actsAfterVoice, "set to send once recognized")
        #expect(ended.host.panel == tapped.host.panel, "the panels differ")
        for (rig, clock) in [(ended, endedClock), (tapped, tappedClock)] {
            clock.advance(1)
            rig.host.send(.voice(.finished(heard, id: id)))
            clock.advance(60)
        }
        #expect(ended.host.document == tapped.host.document && ended.host.composer.draft == tapped.host.composer.draft,
                "limit \(ended.host.document) \(ended.host.composer.draft), tapped \(tapped.host.document)")
        if withCommand {
            // M5: into the command's draft; the command doesn't run.
            #expect(ended.host.composer.draftCommand != nil && ended.host.composer.draft.contains(heard),
                    "\(ended.host.composer.draft)")
            #expect(ended.host.document.isEmpty, "\(ended.host.document)")
            ended.host.settle(timeout: 0.3) { !ended.model.requests.isEmpty }
            #expect(ended.model.requests.isEmpty, "the command ran on the stop at the limit")
        } else {
            #expect(ended.host.document == heard, "\(ended.host.document)")
            #expect(ended.model.requests.isEmpty, "something was sent to the AI")
        }
        #expect(ended.host.composer.voice == .off && ended.host.platformActions == tapped.host.platformActions,
                "\(ended.host.platformActions)")
        #expect(ended.noticesAlone(since: start).isEmpty, "\(ended.noticesAlone(since: start))")
        #expect(ended.noticesAlone(since: start) == tapped.noticesAlone(since: tappedStart))
    }
}

// MARK: - M2 — the limit is the config's minutes, within 1 to 60

extension VoiceLimitAcceptanceTests {
    /// What the config file says of the limit, and the minutes it acts as.
    enum FileValue: String, CaseIterable, Sendable {
        case noKey, one, five, thirty, sixty, zero, minusThree, sixtyOne, thousand, word, twoAndAHalf, null

        /// The key's value as JSON (nil: no key).
        var json: String? {
            switch self {
            case .noKey: nil
            case .one: "1"
            case .five: "5"
            case .thirty: "30"
            case .sixty: "60"
            case .zero: "0"
            case .minusThree: "-3"
            case .sixtyOne: "61"
            case .thousand: "1000"
            case .word: #""ten""#
            case .twoAndAHalf: "2.5"
            case .null: "null"
            }
        }

        var minutes: Int {
            switch self {
            case .noKey, .word, .twoAndAHalf, .null: 10
            case .one, .zero, .minusThree: 1
            case .five: 5
            case .thirty: 30
            case .sixty, .sixtyOne, .thousand: 60
            }
        }
    }

    /// The config read from a file of its own holding `value` (voice input on, and another setting beside it).
    static func config(_ value: FileValue) throws -> Config {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("voice-limit-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("config.json")
        let limit = value.json.map { #", "voiceLimitMinutes": \#($0)"# } ?? ""
        try Data(#"{"voiceInputOn": true, "maxTokens": 2500\#(limit)}"#.utf8).write(to: url)
        return try Config.load(from: url)
    }

    @Test(arguments: FileValue.allCases)
    func theLimitIsTheConfigsMinutes(_ value: FileValue) throws {
        let config = try Self.config(value)
        #expect(config.maxTokens == 2500, "\(value): the rest of the file wasn't read")
        let rig = VoiceRig(settings: config), clock = VoiceRig.Clock(rig)
        let limit = TimeInterval(value.minutes * 60)
        let id = try clock.listenHandsFree(heard: "hello")
        let heard = Self.talk(clock, id, for: limit - 0.5, heard: "hello")
        #expect(rig.host.composer.voice == .listening(id: id, text: heard) && !rig.dictationEnded,
                "\(value): 0.5 s before \(value.minutes) min: \(rig.host.platformActions)")
        clock.advance(0.5)
        #expect(rig.stops == 1 && rig.cancels == 0 && rig.host.platformActions.last == .stopVoice(id: id),
                "\(value): at \(value.minutes) min: \(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .finishing(id: id, text: heard), "\(value): \(rig.host.composer.voice)")
    }
}

// MARK: - M3 — nothing heard at the limit: cancelled

extension VoiceLimitAcceptanceTests {
    /// What the recognized text is when the limit comes: revised to nothing, or to spaces only.
    enum Blank: String, CaseIterable, Sendable {
        case empty, spaces

        var text: String { self == .empty ? "" : "   " }
    }

    /// Limit 1 minute. Words at 10 and 35 s (so that silence can't end it before the minute), then at 50 s the text
    /// revised to `blank`: at the minute it is cancelled, nothing in; the recognizer's late words and final text ignored.
    @Test(arguments: Blank.allCases, [false, true])
    func atTheLimitWithNothingHeardItIsCancelled(_ blank: Blank, _ withCommand: Bool) throws {
        for ui in ["en", "zh"] {
            let rig = Self.rig(minutes: 1, ui: ui), clock = VoiceRig.Clock(rig)
            if withCommand { rig.improveDraft() }
            let draft = rig.host.composer.draft, start = rig.host.outputs.count
            let id = try clock.listenHandsFree(), started = rig.world.now
            for (at, text) in [(10.0, "um"), (35, "um er"), (50, blank.text)] {
                clock.advance(started + at - rig.world.now)
                rig.host.send(.voice(.text(text, id: id)))
            }
            clock.advance(9.5)
            #expect(rig.host.composer.voice == .listening(id: id, text: blank.text) && !rig.dictationEnded,
                    "\(blank), \(ui): 59.5 s: \(rig.host.platformActions)")
            clock.advance(0.5)
            #expect(rig.cancels == 1 && rig.stops == 0, "\(blank), \(ui): \(rig.host.platformActions)")
            #expect(rig.host.platformActions.contains(.cancelVoice(id: id)), "\(rig.host.platformActions)")
            #expect(rig.host.composer.voice == .off && !rig.host.composer.listensHandsFree, "\(rig.host.composer.voice)")
            #expect(rig.host.document.isEmpty && rig.host.composer.draft == draft,
                    "\(blank), \(ui): \(rig.host.document) \(rig.host.composer.draft)")
            // The recognizer's late words and final text: ignored.
            clock.advance(0.5)
            rig.host.send(.voice(.text("hello world", id: id)))
            rig.host.send(.voice(.finished("hello world", id: id)))
            clock.advance(3600)
            #expect(rig.host.document.isEmpty && rig.host.composer.draft == draft,
                    "\(blank), \(ui): \(rig.host.document) \(rig.host.composer.draft)")
            #expect(rig.host.composer.voice == .off && rig.starts == 1 && rig.cancels == 1 && rig.stops == 0,
                    "\(rig.host.platformActions)")
            #expect(rig.model.requests.isEmpty, "the command ran")
            #expect(rig.noticesAlone(since: start).isEmpty && rig.notices(since: start).isEmpty,
                    "\(blank), \(ui): \(rig.noticesAlone(since: start))")
            #expect(!rig.said(VoiceSilenceAcceptanceTests.didNotHear[ui] ?? "", since: start),
                    "\(blank), \(ui): it said it didn't catch that")
        }
    }
}

// MARK: - M4 — a hold of fn has no limit

extension VoiceLimitAcceptanceTests {
    /// fn held over an hour, whatever the limit set, new words every 20 s or nothing heard at all: it records all along;
    /// fn let go stops it once and the words go in.
    @Test(arguments: [1, 10, 60], [false, true])
    func aHoldOfFnHasNoLimit(_ minutes: Int, _ heardSomething: Bool) throws {
        let rig = Self.rig(minutes: minutes), clock = VoiceRig.Clock(rig)
        let start = rig.host.outputs.count
        let id = try clock.listen()
        var heard = ""
        for seconds in [TimeInterval(minutes * 60) + 0.5, 3600] {
            if heardSomething {
                heard = Self.talk(clock, id, for: seconds, heard: heard)
            } else {
                clock.advance(seconds)
            }
            #expect(rig.host.composer.voice == .listening(id: id, text: heard), "\(minutes) min: \(rig.host.composer.voice)")
            #expect(rig.starts == 1 && !rig.dictationEnded, "\(minutes) min: \(rig.host.platformActions)")
        }
        #expect(rig.world.now - 100 > 3600, "\(rig.world.now)")
        #expect(!rig.host.composer.listensHandsFree && rig.noticesAlone(since: start).isEmpty)
        rig.releaseFn()
        #expect(rig.stops == 1 && rig.cancels == 0 && rig.host.platformActions.last == .stopVoice(id: id),
                "\(rig.host.platformActions)")
        if heardSomething {
            rig.host.send(.voice(.finished(heard, id: id)))
            #expect(rig.host.document == heard, "\(rig.host.document)")
        }
    }
}
