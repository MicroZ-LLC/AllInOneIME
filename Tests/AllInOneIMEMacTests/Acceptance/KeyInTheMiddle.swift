import Foundation
import Testing

enum KeyInTheMiddle {
    typealias Panel = LarkSuggestionPanelAcceptanceTests
    typealias Act = LarkSuggestion.Act
    typealias Press = LarkSuggestion.Press
    typealias Played = LarkSuggestion.Played
    typealias Round = LarkSuggestion.Round
    typealias Shown = LarkSuggestion.Shown

    enum Place: String, CaseIterable, CustomTestStringConvertible {
        case lark = "Lark, in the panel", textEdit = "TextEdit, after the text"

        var testDescription: String { rawValue }
        var app: Panel.App { self == .lark ? Panel.lark : Panel.App("com.apple.TextEdit", "TextEdit", .native) }

        func stands(_ text: String, in shown: Shown) -> Bool {
            self == .lark ? Panel.isInThePanel(shown, text) : Panel.isAfterTheText(shown, text)
        }
    }

    struct Loop {
        let withKeys: [Played], without: Played

        init(_ played: [Played]) throws {
            without = try #require(played.last)
            withKeys = played.dropLast()
            try #require(without.keysInTheMiddle == 0 && withKeys.count >= 3, "only \(withKeys.count) questions were asked")
        }
    }

    static let l = Press(code: 37, characters: "l"), d = Press(code: 2, characters: "d"), k = Press(code: 40, characters: "k")
    static let commandList = Press(code: 49, characters: "\u{A0}", flags: 0x8_0000)
    static let candidates = Press(code: 23, characters: "5"), sound = Press(code: 20, characters: "3")

    static func round(_ keys: [Press], _ acts: [Act], after typed: String = Panel.typed, counted: LarkSuggestion.Counted = .onceTheModelIsAsked,
                      act: Int? = nil, lookedAt seconds: TimeInterval = 0.12) -> Round {
        let middle = keys.isEmpty ? nil : LarkSuggestion.KeysInTheMiddle(keys: keys, counted: counted, act: act)
        return Round(typed: typed, acts: acts, lookedAtAfterAKey: seconds, second: .zhuyinFirst, middle: middle)
    }

    static func play(_ rounds: [Round], alone: [Round] = [], in place: Place, watchesThePointer: Bool = false) throws -> (loops: [Loop], alone: [Played]) {
        let folder = try Panel.Recognition.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let host = LarkSuggestion.Host(app: place.app.id, bundle: try Panel.bundle(of: place.app, in: folder).path)
        var request = LarkSuggestion.Request(hosts: [host], rounds: alone, atEachQuestion: rounds, watchesThePointer: watchesThePointer)
        if place != .lark { request.build = nil }
        let report = try LarkSuggestionChild.run(request)
        try #require(report.rounds.map(\.steps.count) == alone.map(\.acts.count) && report.atEachQuestion.count == rounds.count)
        return (try report.atEachQuestion.map(Loop.init), report.rounds)
    }

    static func shows(_ text: String, _ lines: [String], _ shown: [Shown]) -> Bool {
        lines.contains { $0.contains(text) } || shown.contains { $0.afterTheText?.contains(text) == true || $0.panel.contains { $0.contains(text) } }
    }
}
