import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// A hands-free recording has a total length limit (the owner, 2026-12-05): with others talking or a TV on, new words
/// keep coming and the silence never stops it, so one left on would keep the microphone open without end. At
/// `voiceLimitMinutes` after it started (the config's: 10 unless set, 1 to 60, a value outside clamped) it ends as the
/// silence ends it: what was heard goes in once recognized, nothing run or sent; nothing heard at all, it is dropped as
/// Esc drops it. On the session's clock and timers, one timer a recording; an earlier recording's ends nothing. A hold of
/// fn has no limit. The log says "limit", never the words. The setting is under the voice switch while voice input is
/// on, syncs as the switch does, and the Assistant can't change it, as it can't the switch.
@Suite(.serialized)
struct VoiceLimitTests {
    typealias Rig = VoicePairTests.Rig

    func voiceOn<T>(_ body: () throws -> T) async rethrows -> T {
        try await Features.$voiceInputInTests.withValue(true) { try await withInterfaceLanguage("en") { try body() } }
    }

    /// A rig whose config file has `limit` (JSON) as its `voiceLimitMinutes`; nil: no such key, as in a file from before.
    func rig(limit: String? = nil) -> Rig {
        Rig(file: limit.map { #"{"voiceLimitMinutes": \#($0)}"# })
    }

    /// Hands-free dictation hearing new words every 20 s (others talking, a TV), so that its silence never stops it: still
    /// on half a second before `seconds`, stopped at `seconds`, the last words to go in once recognized.
    func stopsAfter(_ seconds: TimeInterval, _ rig: Rig, _ context: String) throws {
        let clock = SessionClock(rig)
        let id = try rig.handsFree()
        var said = 0, elapsed: TimeInterval = 0
        while elapsed + 20 < seconds {
            clock.advance(20)
            elapsed += 20
            said += 1
            rig.host.send(.voice(.text("hello world \(said)", id: id)))
        }
        clock.advance(seconds - elapsed - 0.5)
        #expect(rig.host.composer.listensHandsFree && rig.stops.isEmpty && rig.cancels.isEmpty,
                "\(context): stopped before \(seconds) s: \(rig.host.platformActions)")
        clock.advance(0.5)
        #expect(rig.stops == [id] && rig.cancels.isEmpty, "\(context): not stopped at \(seconds) s: \(rig.host.platformActions)")
        #expect(rig.host.composer.voice == .finishing(id: id, text: "hello world \(said)"), "\(context): \(rig.host.composer.voice)")
    }

    // MARK: The limit

    @Test func handsFreeStopsAfterTenMinutesThoughNewWordsKeepComingNotBefore() async throws {
        try await voiceOn {
            let rig = rig(), clock = SessionClock(rig)
            let id = try rig.handsFree()
            for said in 1...29 {  // new words every 20 s, the last at 580 s
                clock.advance(20)
                rig.host.send(.voice(.text("hello world \(said)", id: id)))
            }
            clock.advance(19.5)
            #expect(rig.host.composer.voice == .listening(id: id, text: "hello world 29"), "\(rig.host.composer.voice)")
            #expect(rig.stops.isEmpty && rig.cancels.isEmpty, "stopped before 10 minutes: \(rig.host.platformActions)")
            clock.advance(0.5)
            #expect(rig.stops == [id] && rig.cancels.isEmpty, "not stopped at 10 minutes: \(rig.host.platformActions)")
            #expect(rig.host.composer.voice == .finishing(id: id, text: "hello world 29"), "\(rig.host.composer.voice)")
            #expect(!rig.host.composer.actsAfterVoice)
            // The final text goes in, as at the pair's tap again; nothing said.
            rig.host.send(.voice(.finished("hello world 29 and more", id: id)))
            #expect(rig.host.document == "hello world 29 and more" && rig.host.composer.voice == .off, "\(rig.host.document)")
            #expect(rig.notices.isEmpty, "\(rig.notices)")
            // Its timers, due since, do nothing.
            clock.advance(3600)
            #expect(rig.starts == [id] && rig.stops == [id] && rig.cancels.isEmpty, "\(rig.host.platformActions)")
        }
    }

    /// The config's `voiceLimitMinutes`, as it is read: 1 to 60, a value outside clamped; 10 for a file without it (from
    /// before the setting), or with a value that isn't a whole number.
    @Test(arguments: [("1", 60.0), ("5", 300), ("30", 1800), ("60", 3600), (nil, 600), ("0", 60), ("-3", 60), ("61", 3600),
                      ("1000", 3600), (#""ten""#, 600), ("null", 600)])
    func theConfiguredLimitIsUsed(_ limit: String?, _ seconds: TimeInterval) async throws {
        try await voiceOn { try stopsAfter(seconds, rig(limit: limit), "voiceLimitMinutes \(limit ?? "absent")") }
    }

    /// Words told and taken back (or only spaces), new each time so the silence never ends it, and none at the limit:
    /// nothing heard to put in, dropped as Esc drops it, nothing said.
    @Test func nothingHeardAtTheLimitEndsLikeACancel() async throws {
        try await voiceOn {
            let rig = rig(limit: "1"), clock = SessionClock(rig)
            rig.tapPair()
            let id = try #require(rig.starts.last, "no dictation: \(rig.host.platformActions)")
            for text in ["uh", "", " ", ""] {
                clock.advance(14)
                rig.host.send(.voice(.text(text, id: id)))
            }
            clock.advance(3.5)  // 59.5 s
            #expect(rig.host.composer.listensHandsFree && rig.cancels.isEmpty && rig.stops.isEmpty, "\(rig.host.platformActions)")
            clock.advance(0.5)
            #expect(rig.cancels == [id] && rig.stops.isEmpty, "\(rig.host.platformActions)")
            #expect(rig.host.composer.voice == .off && !rig.host.composer.listensHandsFree, "\(rig.host.composer.voice)")
            rig.host.send(.voice(.finished("", id: id)))
            #expect(rig.host.document.isEmpty && rig.notices.isEmpty, "\(rig.host.document) \(rig.notices)")
        }
    }

    @Test func holdingFnHasNoLimit() async throws {
        try await voiceOn {
            let rig = rig(limit: "1"), clock = SessionClock(rig)
            rig.fn(true)
            rig.wait(1)
            let id = try #require(rig.starts.last, "no hold: \(rig.host.platformActions)")
            for said in 1...180 {  // an hour of new words
                rig.host.send(.voice(.text("hello world \(said)", id: id)))
                clock.advance(20)
            }
            #expect(rig.host.composer.voice == .listening(id: id, text: "hello world 180"), "\(rig.host.composer.voice)")
            #expect(rig.stops.isEmpty && rig.cancels.isEmpty, "\(rig.host.platformActions)")
            rig.fn(false)
            #expect(rig.stops == [id])
        }
    }

    /// With a command typed, the words go into its draft; the command isn't run (only the action key runs it).
    @Test func theWordsGoIntoACommandsDraftAndNothingRuns() async throws {
        try await voiceOn {
            let rig = rig(limit: "1")
            rig.host.type("@i")
            rig.host.press(FakeHost.tab)
            #expect(rig.host.composer.draftCommand != nil, "no command draft: \(rig.host.composer.draft)")
            try stopsAfter(60, rig, "a command's draft")
            #expect(!rig.host.composer.actsAfterVoice)
            let id = try #require(rig.stops.last)
            rig.host.send(.voice(.finished("hello world", id: id)))
            #expect(rig.host.composer.draft.hasSuffix("hello world") && !rig.host.composer.isLevelTwo,
                    "\(rig.host.composer.draft) \(rig.host.composer.phase)")
            #expect(rig.host.document.isEmpty, "\(rig.host.document)")
        }
    }

    /// Stopped by the user first and another started since: the first one's limit never ends the one running, which has
    /// its own.
    @Test func anEarlierRecordingsLimitEndsNothing() async throws {
        try await voiceOn {
            let rig = rig(limit: "1"), clock = SessionClock(rig)
            let first = try rig.handsFree()
            clock.advance(20)
            rig.tapPair()  // stopped by the user
            rig.host.send(.voice(.finished("hello world", id: first)))
            clock.advance(20)
            let second = try rig.handsFree()  // 40 s
            #expect(second != first)
            for said in 1...3 {  // to 85 s: past the first one's minute, 45 s into the second's
                clock.advance(15)
                rig.host.send(.voice(.text("hello again \(said)", id: second)))
            }
            #expect(rig.host.composer.voice == .listening(id: second, text: "hello again 3"), "\(rig.host.composer.voice)")
            #expect(rig.stops == [first] && rig.cancels.isEmpty, "\(rig.host.platformActions)")
            clock.advance(15)  // a minute into the second
            #expect(rig.stops == [first, second] && rig.cancels.isEmpty, "\(rig.host.platformActions)")
        }
    }

    /// Ended otherwise (Esc), its limit later does nothing.
    @Test func aRecordingEndedOtherwiseLeavesALimitThatDoesNothing() async throws {
        try await voiceOn {
            let rig = rig(limit: "1"), clock = SessionClock(rig)
            let id = try rig.handsFree()
            clock.advance(20)
            rig.host.press(FakeHost.escape)
            #expect(rig.cancels == [id])
            clock.advance(3600)
            #expect(rig.starts == [id] && rig.cancels == [id] && rig.stops.isEmpty, "\(rig.host.platformActions)")
            #expect(rig.host.document.isEmpty && rig.host.composer.voice == .off)
        }
    }

    // MARK: The log

    /// What the recording hears: a length no other suite's recordings hear, so that their lines (logged meanwhile by
    /// suites running alongside) are told apart. Two of the same length, so that each is new words.
    static let heard = ["words the limit stopped, the first", "words the limit stopped, the other"]

    @Test func theLogSaysLimitNeverTheWords() async throws {
        try await voiceOn {
            let rig = rig(limit: "1"), clock = SessionClock(rig)
            let lines = Locked<[String]>(initialState: [])
            let stop = CoreLog.listen { message in lines.withLock { $0.append(message) } }
            defer { stop() }
            rig.tapPair()
            let id = try #require(rig.starts.last, "no dictation: \(rig.host.platformActions)")
            for index in 0..<5 {  // to 50 s
                clock.advance(10)
                rig.host.send(.voice(.text(Self.heard[index % 2], id: id)))
            }
            clock.advance(10)
            let all = lines.withLock { $0 }
            let count = Self.heard[0].count
            #expect(all.filter { $0.hasSuffix(", \(count) chars)") } == ["voice \(id) stopped (limit, \(count) chars)"], "\(all)")
            #expect(!all.contains { $0.contains("words the limit") }, "\(all)")
        }
    }

    @Test func theLogSaysLimitWithNothingHeard() async throws {
        try await voiceOn {
            let rig = rig(limit: "1"), clock = SessionClock(rig)
            let lines = Locked<[String]>(initialState: [])
            let stop = CoreLog.listen { message in lines.withLock { $0.append(message) } }
            defer { stop() }
            rig.tapPair()
            let id = try #require(rig.starts.last, "no dictation: \(rig.host.platformActions)")
            for text in ["uh", "", "uh", ""] {
                clock.advance(14)
                rig.host.send(.voice(.text(text, id: id)))
            }
            clock.advance(4)
            #expect(lines.withLock { $0 }.contains("voice \(id) cancelled (limit, 0 chars)"), "\(lines.withLock { $0 })")
        }
    }

    // MARK: The config

    /// The value written back: clamped to 1…60; 10 for a file without it (an older config) or one that isn't a whole
    /// number. Only once set otherwise than 10: a file from before the setting doesn't gain the key (as `questionRounds`).
    @Test(arguments: [("1", 1), ("5", 5), ("60", 60), ("0", 1), ("-3", 1), ("61", 60), ("1000", 60), ("10", nil), (nil, nil),
                      (#""ten""#, nil), ("2.5", nil), ("null", nil)])
    func theFileIsReadClampedAndWrittenBack(_ limit: String?, _ minutes: Int?) throws {
        let text = limit.map { #"{"voiceInputOn": true, "voiceLimitMinutes": \#($0)}"# } ?? #"{"voiceInputOn": true}"#
        let config = try JSONDecoder().decode(Config.self, from: Data(text.utf8))
        let written = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(config)) as? [String: Any])
        #expect(written["voiceLimitMinutes"] as? Int == minutes, "\(limit ?? "absent"): \(written["voiceLimitMinutes"] ?? "none")")
        #expect(written["voiceInputOn"] as? Bool == true)
        let defaults = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(Config.default)) as? [String: Any])
        #expect(defaults["voiceLimitMinutes"] == nil && defaults["voiceInputOn"] as? Bool == false)
    }

    /// Synced with the settings, as the voice switch is: whole minutes within 1…60 come in, anything else is refused;
    /// deleted (set back to 10 on another Mac, which leaves it out) it is 10.
    @Test func itSyncsAsTheVoiceSwitchDoes() throws {
        #expect(ICloudSync.category(of: "voiceLimitMinutes") == .settings)
        #expect(ICloudSync.category(of: "voiceInputOn") == .settings)
        let env = ICloudSync.Environment()
        for minutes in [1.0, 5, 10, 60] { #expect(ICloudSync.problem("voiceLimitMinutes", .number(minutes), environment: env) == nil) }
        for minutes in [0.0, -1, 61, 1e300] {
            #expect(ICloudSync.problem("voiceLimitMinutes", .number(minutes), environment: env) == .outOfRange, "\(minutes)")
        }
        #expect(ICloudSync.problem("voiceLimitMinutes", .number(2.5), environment: env) == .wrongType)
        #expect(ICloudSync.problem("voiceLimitMinutes", .string("10"), environment: env) == .wrongType)
        #expect(ICloudSync.problem("voiceLimitMinutes", nil, environment: env) == nil)
        let applied = ICloudSync.applying(["voiceLimitMinutes": .number(30)], to: .default, environment: env)
        #expect(applied.applied == ["voiceLimitMinutes"] && applied.rejected.isEmpty)
        #expect(AIConfig.encoded(applied.config)["voiceLimitMinutes"] == .number(30))
        let deletion: [String: AIConfig.JSONValue?] = ["voiceLimitMinutes": nil]
        let deleted = ICloudSync.applying(deletion, to: applied.config, environment: env)
        #expect(deleted.applied == ["voiceLimitMinutes"] && AIConfig.encoded(deleted.config)["voiceLimitMinutes"] == nil)
        #expect(deleted.config.voiceLimit == 600)
    }

    /// The Assistant ("Change: …") can't change it, as it can't voice's switch: a key of the config's own, refused, not
    /// one it doesn't know. The doctor knows it.
    @Test func theAssistantCantChangeItAsItCantTheVoiceSwitch() {
        #expect(AIConfig.Key.parse("voiceInputOn") == .forbidden("voiceInputOn", secret: false))
        #expect(AIConfig.Key.parse("voiceLimitMinutes") == .forbidden("voiceLimitMinutes", secret: false))
        #expect(Doctor.knownConfigKeys.contains("voiceLimitMinutes"))
    }
}

/// The setting in the settings document (the Mac's: Settings → Typing, right under the voice switch, only while voice
/// input is on), a choice of minutes.
extension SettingsServiceTests {
    @Test func theVoiceLimitIsAChoiceUnderTheVoiceSwitchWhileItIsOn() async throws {
        try await Features.$voiceInputInTests.withValue(true) {
            try await withInterfaceLanguage("en") {
                let (mac, url) = try service(#"{"uiLanguage": "en", "voiceInputOn": true}"#, platform: .mac)
                defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
                let input = try #require(mac.document().sections.first { $0.id == "input" }).fields.map(\.id)
                let voice = try #require(input.firstIndex(of: "voiceInput"))
                #expect(input.firstIndex(of: "voiceLimitMinutes") == voice + 1, "\(input)")
                let field = try #require(mac.document().field("voiceLimitMinutes"))
                #expect(field.kind == .choice && field.value == .number(10) && field.platforms == [.mac], "\(field)")
                #expect(field.choices?.map(\.value) == [1.0, 5, 10, 30, 60].map(AIConfig.JSONValue.number), "\(field)")
                #expect(field.choices?.map(\.label) == ["1 minute", "5 minutes", "10 minutes", "30 minutes", "60 minutes"], "\(field)")
                #expect(field.label == "Hands-free talking stops after", "\(field.label)")
                // Set here, it is written.
                #expect((try? mac.set("voiceLimitMinutes", to: .number(30)).get()) != nil)
                func written() throws -> Any? {
                    try (JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])?["voiceLimitMinutes"]
                }
                #expect(try written() as? Int == 30 && mac.document().field("voiceLimitMinutes")?.value == .number(30))
                // Only what it offers.
                #expect((try? mac.set("voiceLimitMinutes", to: .number(7)).get()) == nil)
                #expect(try written() as? Int == 30)
                // Voice input off: no limit to set.
                #expect((try? mac.set("voiceInput", to: .bool(false)).get()) != nil)
                #expect(mac.document().field("voiceLimitMinutes") == nil)
                // Windows has no voice input.
                let (windows, folder) = try service(#"{"uiLanguage": "en", "voiceInputOn": true}"#)
                defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
                #expect(windows.document().field("voiceLimitMinutes") == nil)
            }
        }
    }

    /// A limit set by hand in the file (15) is among the choices, in order, as the Mac's picker lists it; one outside 1…60
    /// shows as it counts.
    @Test(arguments: [(15, 15.0), (90, 60)])
    func aVoiceLimitOnlyTheFileNamesIsAmongTheChoices(_ limit: Int, _ shown: Double) async throws {
        try await Features.$voiceInputInTests.withValue(true) {
            try await withInterfaceLanguage("en") {
                let file = #"{"uiLanguage": "en", "voiceInputOn": true, "voiceLimitMinutes": \#(limit)}"#
                let (mac, url) = try service(file, platform: .mac)
                defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
                let field = try #require(mac.document().field("voiceLimitMinutes"))
                let offered: [Double] = shown == 15 ? [1, 5, 10, 15, 30, 60] : [1, 5, 10, 30, 60]
                #expect(field.value == .number(shown) && field.choices?.map(\.value) == offered.map(AIConfig.JSONValue.number), "\(field)")
                #expect(field.choices?.allSatisfy { $0.disabled == nil } == true, "\(field)")
                #expect(shown != 15 || field.choices?.first { $0.value == .number(15) }?.label == "15 minutes", "\(field)")
            }
        }
    }
}
