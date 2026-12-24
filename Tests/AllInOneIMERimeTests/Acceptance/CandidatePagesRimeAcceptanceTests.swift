import AllInOneIMECore
import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMERime

extension RimeEngineTests {
    @Suite(.enabled(if: WheelPagingRime.dataAvailable || RimeFixture.dataRequired, "needs rime-ice's data (make deps)"))
    struct CandidatePagesRimeAcceptanceTests {
        private func open(_ typed: String) throws -> any PinyinEngine {
            let host = try WheelPagingRime.typing(typed, layout: .horizontal)
            return try #require(host.composer.engine)
        }

        @Test(arguments: ["nihao", "shi", "women", "jintiantianqi"])
        func readingOtherPagesLeavesTheSessionAsItWas(_ typed: String) throws {
            let engine = try open(typed)
            let before = engine.snapshot()
            let pages = (0..<5).map { engine.candidatePage($0) }
            #expect(engine.snapshot() == before)
            #expect(engine.rawInput == typed)
            #expect(pages[0]?.candidates == before.candidates)
            #expect(engine.candidatePage(100_000) == nil && engine.candidatePage(-1) == nil)
            #expect(engine.snapshot() == before)
        }

        @Test(arguments: ["nihao", "shi", "women", "jintiantianqi"])
        func aPageReadAheadIsThePageShownAfterTurningToIt(_ typed: String) throws {
            let host = try WheelPagingRime.typing(typed, layout: .horizontal)
            let engine = try #require(host.composer.engine)
            var turned = 0
            while turned < 4, !engine.snapshot().isLastPage {
                let ahead = try #require(engine.candidatePage(turned + 1))
                host.press(WheelPagingRime.equal)
                let shown = engine.snapshot()
                #expect(shown.pageNumber == turned + 1)
                #expect(ahead.candidates == shown.candidates, "\(typed) page \(turned + 1)")
                #expect(ahead.isLastPage == shown.isLastPage, "\(typed) page \(turned + 1)")
                turned += 1
            }
            #expect(turned > 0)
        }

        @Test func openingFiveRowsIsFast() throws {
            let syllables = ["shi", "yi", "ji", "zhi", "li", "xi", "fu", "bu", "qi", "wo"]
            var times: [Duration] = []
            for first in syllables {
                for second in syllables {
                    let engine = try open(first + second)
                    times.append(ContinuousClock().measure { for page in 0..<5 { _ = engine.candidatePage(page) } })
                }
            }
            times.sort()
            let p95 = times[times.count * 95 / 100]
            print("FIVE-ROWS p50 \(times[times.count / 2]) p95 \(p95) max \(times[times.count - 1])")
            #expect(p95 < .milliseconds(8))
        }
    }
}
