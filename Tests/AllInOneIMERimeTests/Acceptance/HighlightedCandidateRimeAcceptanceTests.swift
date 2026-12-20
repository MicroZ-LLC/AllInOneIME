import AllInOneIMECore
import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMERime

enum HighlightedRime {
    static var dataAvailable: Bool {
        FileManager.default.fileExists(atPath: RimeFixture.sharedData.appendingPathComponent("build/rime_ice.table.bin").path)
    }

    static let typed = "shishi"
    static let phrase = "Example phrase"

    static func host(_ layout: CandidateArrangement, replacements: [String: String] = [:]) throws -> FakeHost {
        _ = try RimeFixture.startup.get()
        let dictionary = try #require(RimeService.shared.englishDictionary(waitingUpTo: 30))
        var config = Config.default
        config.uiLanguage = "en"
        config.candidateLayout = layout
        config.setOrder([Language.chinese, .english])
        let fixed = config
        let rime = try RimeFixture.session()
        var services = SessionServices(loadSettings: { fixed })
        services.levelOne = { .engine(rime) }
        services.englishDictionary = { dictionary }
        services.textReplacements = { replacements }
        let host = FakeHost(services: services)
        host.focus()
        return host
    }

    static func browse(_ host: FakeHost, _ layout: CandidateArrangement) {
        host.press(layout == .horizontal ? FakeHost.right : FakeHost.down)
    }

    static func rows(_ host: FakeHost) -> [String] { host.panel?.rows.map(\.text) ?? [] }
}

extension RimeEngineTests {
    @Test(.enabled(if: HighlightedRime.dataAvailable || RimeFixture.dataRequired, "needs rime-ice's data (make deps)"),
          arguments: [CandidateArrangement.vertical, .horizontal])
    func highlightedOrdinaryCandidateGoesInBeforeTheMark(_ layout: CandidateArrangement) throws {
        for (mark, chinese) in [(",", "，"), (".", "。"), (";", "；")] {
            let host = try HighlightedRime.host(layout)
            host.type(HighlightedRime.typed)
            let rows = HighlightedRime.rows(host)
            try #require(rows.count > 2 && rows[0] != rows[1], "\(rows)")
            HighlightedRime.browse(host, layout)
            try #require(host.panel?.highlighted == 1, "\(layout): \(String(describing: host.panel?.highlighted))")
            host.type(mark)
            #expect(host.document == rows[1] + chinese, "\(layout), \(rows.prefix(3)), then \(mark): \(host.document)")
            #expect(host.composer.engine?.rawInput.isEmpty != false && HighlightedRime.rows(host).isEmpty)
        }
    }

    @Test(.enabled(if: HighlightedRime.dataAvailable || RimeFixture.dataRequired, "needs rime-ice's data (make deps)"),
          arguments: [CandidateArrangement.vertical, .horizontal])
    func bracketsPickACharacterOfTheCandidateHighlighted(_ layout: CandidateArrangement) throws {
        for bracket in ["[", "]"] {
            let host = try HighlightedRime.host(layout)
            host.type(HighlightedRime.typed)
            let rows = HighlightedRime.rows(host)
            try #require(rows.count > 2 && rows[1].count >= 2 && rows[0].first != rows[1].first && rows[0].last != rows[1].last,
                         "\(rows)")
            HighlightedRime.browse(host, layout)
            try #require(host.panel?.highlighted == 1)
            host.type(bracket)
            let wanted = bracket == "[" ? String(rows[1].prefix(1)) : String(rows[1].suffix(1))
            #expect(host.document == wanted, "\(layout), \(rows.prefix(3)), then \(bracket): \(host.document)")
        }
    }

    @Test(.enabled(if: HighlightedRime.dataAvailable || RimeFixture.dataRequired, "needs rime-ice's data (make deps)"),
          arguments: [CandidateArrangement.vertical, .horizontal])
    func highlightedTextReplacementGoesInBeforeTheMark(_ layout: CandidateArrangement) throws {
        for (mark, chinese) in [(",", "，"), (".", "。")] {
            let host = try HighlightedRime.host(layout, replacements: [HighlightedRime.typed: HighlightedRime.phrase])
            host.type(HighlightedRime.typed)
            let rows = HighlightedRime.rows(host)
            try #require(rows.count > 2 && rows[1] == HighlightedRime.phrase, "the phrase second: \(rows)")
            HighlightedRime.browse(host, layout)
            try #require(host.panel?.highlighted == 1)
            host.type(mark)
            #expect(host.document == HighlightedRime.phrase + chinese, "\(layout), \(rows.prefix(3)), then \(mark): \(host.document)")
        }
    }
}
