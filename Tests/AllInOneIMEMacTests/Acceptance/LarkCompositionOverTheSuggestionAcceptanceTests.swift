import Foundation
import Testing

@Suite(.serialized)
struct LarkCompositionOverTheSuggestionAcceptanceTests {
    typealias Panel = LarkSuggestionPanelAcceptanceTests
    typealias Notice = LarkSuggestionNoticeAcceptanceTests
    typealias Act = LarkSuggestion.Act

    struct Key {
        let second: LarkSuggestion.Second, code: UInt16, characters: String, composed: String
        var act: Act { .press(LarkSuggestion.Press(code: code, characters: characters)) }
    }

    static let keys = [
        Key(second: .zhuyin, code: 20, characters: "3", composed: "ˇ"), Key(second: .zhuyin, code: 21, characters: "4", composed: "ˋ"),
        Key(second: .zhuyin, code: 22, characters: "6", composed: "ˊ"), Key(second: .zhuyin, code: 26, characters: "7", composed: "˙"),
        Key(second: .korean, code: 15, characters: "r", composed: "ㄱ"),
    ]

    @Test(arguments: Panel.Way.allCases)
    func whatIsComposedWithoutCandidatesStandsInThePanelWhereTheSuggestionStood(way: Panel.Way) throws {
        let played = try Panel.play(Self.keys.map { Notice.round([.tapShift, .untilTheNoticeIsOver, $0.act, .wait(0.8)], way, second: $0.second) })
        for (key, round) in zip(Self.keys, played) {
            let (before, composed, stays) = (round.steps[1].later, round.steps[2], round.steps[3].later)
            #expect(Notice.theLineStandsAlone(before), "\(key.second), before \(key.characters): \(before)")
            #expect(composed.taken && composed.text == Panel.typed, "\(key.characters) went to Lark: \"\(composed.text)\"")
            for shown in [composed.atOnce, composed.later, stays] {
                #expect(shown.panelShows && shown.composed == key.composed && shown.panel.isEmpty, "\(key.second), after \(key.characters): \(shown)")
            }
            #expect(!(composed.lines + round.steps[3].lines).contains(Notice.suggestion), "\(key.second): the suggestion came over what is composed")
        }
    }

    @Test(arguments: Panel.Way.allCases)
    func whatIsComposedStaysWhenTheNoticeOfTheSwitchIsOver(way: Panel.Way) throws {
        let keys = [Self.keys[0], Self.keys[4]]
        for (key, round) in zip(keys, try Panel.play(keys.map { Notice.round([.tapShift, $0.act, .wait(2)], way, second: $0.second) })) {
            #expect(Notice.bothStand(round.steps[0].later), "\(key.second), before \(key.characters): \(round.steps[0].later)")
            for shown in [round.steps[1].atOnce, round.steps[1].later, round.steps[2].later] {
                #expect(shown.panelShows && shown.composed == key.composed && shown.panel.isEmpty, "\(key.second), after \(key.characters): \(shown)")
            }
        }
    }
}
