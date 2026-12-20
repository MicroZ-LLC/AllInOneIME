import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMETestSupport
import Foundation
import Testing

@MainActor
struct HostStressReplayTests {
    static let fixedRuns = 25

    @Test(arguments: HostProfile.allCases)
    func randomScenariosHoldThroughTheMacsCode(on profile: HostProfile) throws {
        var reported = 0
        for seed in HostStress.seeds(fixed: Self.fixedRuns) {
            let (header, steps) = HostStress.scenario(seed: seed, HostStress.Options(drafts: false))
            guard let failure = try Self.firstFailure(header, steps, on: profile), reported < 3 else { continue }
            reported += 1
            let minimal = HostStress.shrink(steps) { (try? Self.firstFailure(header, $0, on: profile)) != nil }
            let file = HostStress.text(header.map { $0.hasPrefix("PROFILES") ? "PROFILES \(profile.rawValue)" : $0 }, minimal)
            Issue.record(Comment(rawValue: "seed \(seed) [\(profile.rawValue)]: \(failure)\nminimal:\n\(file)"))
        }
    }

    static func firstFailure(_ header: [String], _ steps: [String], on profile: HostProfile) throws -> String? {
        let checked = steps.flatMap { [$0, "EXPECT nolost", "EXPECT marked none"] }
        let scenario = try HostCase.parse(HostStress.text(header, checked), source: "stress")
        let replayer = HostReplayer(scenario, profile: profile)
        replayer.run()
        return replayer.failures.first
    }
}
