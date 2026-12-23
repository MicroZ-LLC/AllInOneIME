import AllInOneIMEMac
import Foundation
import Testing

struct LeftOverPagesAcceptanceTests {
    enum Kind: CaseIterable { case ours, untold, others }

    struct Situation: CustomStringConvertible {
        var pids: [pid_t]
        var apps: [pid_t: String]
        var kinds: [String: Kind]
        var used: Set<pid_t>

        var pages: LeftOverPages {
            LeftOverPages(pids, app: { apps[$0] }, wakes: { kinds[$0] == .ours }, unsettled: { kinds[$0] == .untold },
                          inUse: used.contains)
        }

        func kind(_ pid: pid_t) -> Kind? { apps[pid].flatMap { kinds[$0] } }
        var off: [pid_t] { pids.filter { kind($0) == .ours && !used.contains($0) } }
        var later: [pid_t] { pids.filter { kind($0) == .untold || kind($0) == .ours && used.contains($0) } }

        var description: String {
            pids.map { "\($0): \(kind($0).map { "\($0)" } ?? "gone")\(used.contains($0) ? ", used" : "")" }.joined(separator: "; ")
        }
    }

    static func one(_ kind: Kind?, used: Bool) -> LeftOverPages {
        Situation(pids: [41], apps: kind == nil ? [:] : [41: "com.example.app"], kinds: kind.map { ["com.example.app": $0] } ?? [:],
                  used: used ? [41] : []).pages
    }

    @Test(arguments: [false, true])
    func l1_aProcessThatIsGoneIsInNeitherList(used: Bool) {
        let pages = Self.one(nil, used: used)
        #expect(pages.off.isEmpty && pages.later.isEmpty, "\(pages)")
    }

    @Test func l1_anAppThatWeWakeIsTurnedOffNowUnlessAReadUsesIt() {
        let (free, used) = (Self.one(.ours, used: false), Self.one(.ours, used: true))
        #expect(free.off == [41] && free.later.isEmpty, "\(free)")
        #expect(used.off.isEmpty && used.later == [41], "\(used)")
    }

    @Test(arguments: [false, true])
    func l1_anAppThatCannotBeToldYetIsKeptForLater(used: Bool) {
        let pages = Self.one(.untold, used: used)
        #expect(pages.off.isEmpty && pages.later == [41], "\(pages)")
    }

    @Test(arguments: [false, true])
    func l1_anAppThatWeDoNotWakeIsInNeitherList(used: Bool) {
        let pages = Self.one(.others, used: used)
        #expect(pages.off.isEmpty && pages.later.isEmpty, "\(pages)")
    }

    @Test func l1_manyRandomCasesFollowTheRulesAndKeepTheOrder() {
        var random = SeededRandom(seed: "left over pages")
        func roll(_ sides: Int) -> Int { Int(random.next() % UInt64(sides)) }
        var seen = (off: 0, later: 0, neither: 0)
        for _ in 0..<5000 {
            let bundles = (0...roll(6)).map { "com.example.app\($0)" }
            let kinds = Dictionary(uniqueKeysWithValues: bundles.map { ($0, Kind.allCases[roll(3)]) })
            var pids: [pid_t] = []
            for _ in 0..<roll(12) {
                let pid = pid_t(100 + roll(900))
                if !pids.contains(pid) { pids.append(pid) }
            }
            var apps: [pid_t: String] = [:]
            for pid in pids where roll(4) > 0 { apps[pid] = bundles[roll(bundles.count)] }
            let situation = Situation(pids: pids, apps: apps, kinds: kinds, used: Set(pids.filter { _ in roll(3) == 0 }))
            let pages = situation.pages
            #expect(pages.off == situation.off, "\(situation)")
            #expect(pages.later == situation.later, "\(situation)")
            seen.off += pages.off.count
            seen.later += pages.later.count
            seen.neither += pids.count - pages.off.count - pages.later.count
        }
        #expect(seen.off > 1000 && seen.later > 1000 && seen.neither > 1000, "too few of a kind: \(seen)")
    }
}
