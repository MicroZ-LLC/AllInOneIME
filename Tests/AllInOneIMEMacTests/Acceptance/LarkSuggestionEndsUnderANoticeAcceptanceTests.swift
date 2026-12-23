import Foundation
import Testing

@Suite(.serialized)
struct LarkSuggestionEndsUnderANoticeAcceptanceTests {
    typealias Panel = LarkSuggestionPanelAcceptanceTests
    typealias Notice = LarkSuggestionNoticeAcceptanceTests
    typealias Act = LarkSuggestion.Act
    typealias Shown = LarkSuggestion.Shown

    struct End {
        let what: String, act: Act, second: LarkSuggestion.Second, noticeStays: Bool
        init(_ what: String, _ act: Act, _ second: LarkSuggestion.Second = .french, noticeStays: Bool = false) {
            (self.what, self.act, self.second, self.noticeStays) = (what, act, second, noticeStays)
        }
    }

    static let ends = [
        End("Esc", Notice.escape, noticeStays: true), End("another letter", Notice.k, noticeStays: true),
        End("the wheel", .pointer(.wheel, onThePanel: false), noticeStays: true),
        End("the wheel over the panel", .pointer(.wheel, onThePanel: true), noticeStays: true),
        End("the switch to Code", .tapShift, .code, noticeStays: true),
        End("an arrow", Notice.left), End("Backspace", Notice.backspace), End("Return", Notice.enter),
        End("a click", .pointer(.left, onThePanel: false)), End("a click with the right button", .pointer(.right, onThePanel: false)),
        End("a click on the panel", .pointer(.left, onThePanel: true)), End("Autocomplete off", .turnAutocompleteOff(noticeFor: 0.5)),
        End("the field was left", .leaveTheField), End("another app", .goToAnotherApp),
    ]

    static let withoutTab = ["another letter", "the field was left", "another app"]

    static func round(_ acts: [Act], _ second: LarkSuggestion.Second) -> LarkSuggestion.Round {
        LarkSuggestion.Round(typed: Panel.typed, acts: acts, lookedAtAfterAKey: 0.2, second: second)
    }

    static let played = Result {
        try Panel.play(ends.map { end in
            round([Notice.notice, end.act, .untilTheNoticeIsOver, .wait(0.9)] + (withoutTab.contains(end.what) ? [] : [Notice.tab]), end.second)
        }, watchesThePointer: true)
    }

    static func same(_ shown: Shown, _ other: Shown) -> Bool {
        shown.panelShows == other.panelShows && shown.panel == other.panel && shown.notice == other.notice
            && shown.afterTheText == other.afterTheText && shown.composed == other.composed
    }

    @Test func whateverEndsTheSuggestionLeavesTheNoticeAsItIsWithoutASuggestion() throws {
        let without = try Panel.play(Self.ends.map { Self.round([Notice.escape, Notice.notice, $0.act], $0.second) }, watchesThePointer: true)
        for (end, (with, without)) in zip(Self.ends, zip(try Self.played.get(), without)) {
            let (ended, alone) = (with.steps[1], without.steps[2])
            #expect(Notice.bothStand(with.steps[0].later), "\(end.what), before it: \(with.steps[0].later)")
            #expect(Notice.theNoticeStandsAlone(without.steps[1].later), "\(end.what), before it, without a suggestion: \(without.steps[1].later)")
            if end.what != "Autocomplete off" {
                #expect(Self.same(ended.atOnce, alone.atOnce), "after \(end.what): \(ended.atOnce); without a suggestion: \(alone.atOnce)")
            }
            #expect(Self.same(ended.later, alone.later), "a moment after \(end.what): \(ended.later); without a suggestion: \(alone.later)")
        }
    }

    @Test func theNoticeStaysAloneForItsTimeAndThenThePanelGoes() throws {
        for (end, round) in zip(Self.ends, try Self.played.get()) where end.noticeStays {
            let (ended, over) = (round.steps[1], round.steps[2])
            #expect(Notice.theNoticeStandsAlone(ended.atOnce) && Notice.theNoticeStandsAlone(ended.later), "after \(end.what): \(ended.atOnce), \(ended.later)")
            #expect(over.later.nothing || end.what == "another letter", "\(end.what), when the notice is over: \(over.later)")
        }
    }

    @Test func aSuggestionThatEndedDuringTheNoticeNeverComesBack() throws {
        for (end, round) in zip(Self.ends, try Self.played.get()) {
            let after = round.steps[3]
            #expect(!round.steps[2...].flatMap(\.lines).contains(Notice.suggestion), "\(end.what): the suggestion came back")
            #expect(!Panel.isInThePanel(round.steps[1].later, Notice.suggestion), "a moment after \(end.what): \(round.steps[1].later)")
            #expect(after.later.nothing || end.what == "another letter", "\(end.what), after the notice: \(after.later)")
            #expect(round.steps.dropFirst(4).allSatisfy { !$0.taken && $0.text == after.text }, "\(end.what): a Tab after the notice was kept from Lark")
        }
    }

    @Test(arguments: Panel.Way.allCases)
    func theSwitchToCodeTakesTheSuggestionAwayAndItsOwnNoticeStays(way: Panel.Way) throws {
        let acts: [[Act]] = [[.tapShift, .untilTheNoticeIsOver, Notice.tab], [Notice.escape, .tapShift, .untilTheNoticeIsOver]]
        let played = try Panel.play(acts.map { Notice.round($0, way, second: .code) })
        let (switched, over, tab, alone) = (played[0].steps[0], played[0].steps[1], played[0].steps[2], played[1].steps[1])
        #expect(Notice.theLineStandsAlone(played[0].start), "before the switch: \(played[0].start)")
        #expect(switched.atOnce.notice?.contains("Python") == true && Notice.theNoticeStandsAlone(switched.atOnce), "after the switch: \(switched.atOnce)")
        #expect(Self.same(switched.atOnce, alone.atOnce) && Self.same(switched.later, alone.later), "without a suggestion: \(alone.atOnce)")
        #expect(over.later.nothing && !tab.taken && tab.text == Panel.typed, "after the notice: \(over.later), Tab gave \"\(tab.text)\"")
    }
}
