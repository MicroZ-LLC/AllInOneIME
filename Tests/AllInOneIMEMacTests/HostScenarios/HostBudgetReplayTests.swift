import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMETestSupport
import Foundation
import Testing

@MainActor
struct HostBudgetReplayTests {
    static func turns(on profile: HostProfile, stressSeeds: Int = 25,
                      _ setUp: (ProfiledTextClient) -> Void = { _ in }) throws -> [(what: String, calls: [String: Int], spent: TimeInterval)] {
        var scenarios = try HostScenarioTests.files.map { try HostCase.parse(String(contentsOf: $0, encoding: .utf8), source: $0.lastPathComponent) }
            .filter { $0.profiles.contains(profile) }
        for seed in UInt64(1)...UInt64(stressSeeds) {
            let (header, steps) = HostStress.scenario(seed: seed, HostStress.Options(drafts: false))
            scenarios.append(try HostCase.parse(HostStress.text(header, steps), source: "stress \(seed)"))
        }
        return scenarios.flatMap { scenario in
            let replayer = HostReplayer(scenario, profile: profile)
            setUp(replayer.client)
            replayer.run()
            return replayer.everyTurn
        }
    }

    static let keySubstrings = 2, keyCalls = 12, modifierCalls = 3
    static let slow: [String: TimeInterval] = ["substring": 0.5, "length": 0.05, "selectedRange": 0.05, "markedRange": 0.05,
                                               "firstRect": 0.05, "attributes": 0.05, "insertText": 0.05, "setMarkedText": 0.05]
    static let slowKey: TimeInterval = 1.25

    static func over(_ turns: [(what: String, calls: [String: Int], spent: TimeInterval)]) -> [String] {
        turns.compactMap { turn in
            let total = turn.calls.values.reduce(0, +), substrings = turn.calls["substring", default: 0]
            let over = turn.what == "modifiers" ? total > modifierCalls : turn.what == "key" && (substrings > keySubstrings || total > keyCalls)
            return over ? "\(turn.what): \(turn.calls)" : nil
        }
    }

    @Test(arguments: HostProfile.allCases)
    func everyKeyStaysWithinItsCalls(_ profile: HostProfile) throws {
        let over = Self.over(try Self.turns(on: profile))
        #expect(over.isEmpty, "\(over.count) over: \(over.prefix(5))")
    }

    @Test(arguments: HostProfile.allCases)
    func aSlowHostDoesntHoldUpAKey(_ profile: HostProfile) throws {
        let turns = try Self.turns(on: profile) { $0.latency = Self.slow }.filter { $0.what == "key" }
        let slow = turns.filter { $0.spent > Self.slowKey }.map { "\($0.spent) s: \($0.calls)" }
        #expect(slow.isEmpty, "\(slow.count) keys over \(Self.slowKey) s: \(slow.prefix(5))")
    }

    @Test(arguments: HostProfile.allCases)
    func garbageAnswersNeitherCrashNorMultiplyTheCalls(_ profile: HostProfile) throws {
        let turns = try Self.turns(on: profile) {
            $0.garbageEvery = 3
            $0.random = HostStress.SplitMix(seed: 76)
        }
        let over = Self.over(turns)
        #expect(over.isEmpty, "\(over.count) over: \(over.prefix(5))")
        #expect(turns.count > 500)
    }

    @Test(arguments: HostProfile.allCases)
    func aReadAfterAPauseStaysWithinItsCalls(_ profile: HostProfile) throws {
        let limits = profile.tellsLength || profile == .qt || profile == .tellsnothing ? (4, 4) : (13, 16)
        for markup in ["Hello wor|ld", "Hi|", String(repeating: "word ", count: 80) + "|" + String(repeating: "next ", count: 80), "|"] {
            let text = try HostText(markup: markup)
            let client = ProfiledTextClient(profile, text: text.text, selection: text.selection, marked: text.marked)
            let reading = FieldReading(isTerminal: { _ in false }, secureInputActive: { false })
            _ = reading.contextAfterPause(in: client, id: 1)
            let autocomplete = client.calls["substring", default: 0]
            client.resetCalls()
            _ = reading.contextAfterPause(in: client, id: -1)
            let words = client.calls["substring", default: 0]
            #expect(autocomplete <= limits.0 && words <= limits.1, "\(markup.prefix(12)): \(autocomplete), \(words)")
        }
    }
}
