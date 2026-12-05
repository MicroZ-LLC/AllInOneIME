import AllInOneIMECore
import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMERime

// 0.7.7, spec "Text Replacements, round 2", item 1, with the real librime and rime-ice (`make deps`), written from the
// spec by a separate agent; the implementer doesn't edit it (AGENTS.md rule 11). "After the user browses with Down (or
// Right …) so a candidate other than the first is highlighted, a punctuation key (Chinese punctuation such as , . etc.),
// "[" and "]" (pinyin's page/punct keys as implemented) … must commit the HIGHLIGHTED candidate, then the punctuation, as
// Apple's Pinyin does. … First check by test whether it is already true for ordinary candidates." Here librime decides
// what its keys do (its punctuation; rime-ice's "[" "]", the first or last character of a candidate), through a session
// (`FakeHost`, as the shell hands it keys) in full pinyin, with English words among the candidates as the app has them:
// ↓ in a column, → in a row, onto the second row; then the key. And the Text Replacement phrase (made up: "Example
// phrase"), second among librime's candidates, browsed to the same way. What the core's stand-in can't tell, librime's
// own rows and keys, is what this checks; the rest is HighlightedCandidateKeysAcceptanceTests (Core).
// Skipped without rime-ice's data, unless `make test` requires it.

enum HighlightedRime {
    static var dataAvailable: Bool {
        FileManager.default.fileExists(atPath: RimeFixture.sharedData.appendingPathComponent("build/rime_ice.table.bin").path)
    }

    /// Letters with two-character words for their first rows (rime-ice): their second row's characters differ from the
    /// first's.
    static let typed = "shishi"
    static let phrase = "Example phrase"

    /// A session whose level one is the real librime (English words among its candidates), Chinese first, the candidates
    /// laid out as `layout`, the Mac's Text Replacements `replacements`.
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
    /// The spec's question, with librime: ↓ (→) onto the second row, then , . ; — the second row goes in, then the mark.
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

    /// rime-ice's "[" and "]" on the second row browsed to: its first or last character, not the first row's.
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

    /// The Text Replacement phrase, second among librime's candidates, browsed to: a punctuation key puts it in, then the
    /// mark; nothing of librime's first row.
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
