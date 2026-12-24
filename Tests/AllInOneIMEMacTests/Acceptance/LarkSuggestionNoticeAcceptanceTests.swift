import Foundation
import Testing

@Suite(.serialized)
struct LarkSuggestionNoticeAcceptanceTests {
    typealias Panel = LarkSuggestionPanelAcceptanceTests
    typealias Act = LarkSuggestion.Act
    typealias Round = LarkSuggestion.Round
    typealias Second = LarkSuggestion.Second
    typealias Shown = LarkSuggestion.Shown

    static let suggestion = LarkSuggestion.suggestion, said = "The reminder was not added: Reminders does not allow it"
    static let notice = Act.notice(said, seconds: 1)
    static let chord = Act.press(LarkSuggestion.Press(code: 49, characters: "\u{A0}", flags: 0x8_0000))
    static let l = Act.press(LarkSuggestion.Press(code: 37, characters: "l")), k = Act.press(LarkSuggestion.Press(code: 40, characters: "k"))
    static let left = Act.press(LarkSuggestion.Press(code: 123, characters: "\u{F702}", flags: 0xA0_0000))
    static let backspace = Act.press(LarkSuggestion.Press(code: 51, characters: "\u{7F}"))
    static let tab = Act.press(Panel.tab), escape = Act.press(Panel.escape), enter = Act.press(Panel.enter)

    static func round(_ acts: [Act], after typed: String = Panel.typed, _ way: Panel.Way = .handedOver, second: Second = .french) -> Round {
        Round(typed: typed, acts: acts, atTheKeyTap: way == .keyTap, lookedAtAfterAKey: 0.3, second: second)
    }

    static func theLineStandsAlone(_ shown: Shown) -> Bool { Panel.isAPanelLine(shown) && shown.notice == nil }
    static func bothStand(_ shown: Shown) -> Bool { Panel.isAPanelLine(shown) && shown.notice != nil }
    static func theNoticeStandsAlone(_ shown: Shown) -> Bool {
        shown.notice != nil && shown.panel.isEmpty && shown.composed == nil && shown.afterTheText == nil
    }

    @Test(arguments: Panel.Way.allCases)
    func aNoticeThatStandsStaysWhenASuggestionOrAReminderComes(way: Panel.Way) throws {
        let played = try Panel.play([Panel.typed, Panel.promise].map { typed in
            Round(first: [.notice(Self.said, seconds: 5)], typed: typed, acts: [.untilTheNoticeIsOver, Self.tab], atTheKeyTap: way == .keyTap)
        })
        for round in played {
            #expect(Self.bothStand(round.start) && round.start.notice == Self.said, "the line came while the notice stood: \(round.start)")
            let after = round.steps[0].later
            #expect(Self.theLineStandsAlone(after) && after.panel == round.start.panel, "after the notice: \(after)")
        }
        let (put, added) = (played[0].steps[1], played[1].steps[1])
        #expect(Panel.isInThePanel(played[0].start, Self.suggestion), "\(played[0].start)")
        #expect(put.taken && put.text == Panel.typed + Self.suggestion, "after Tab: \"\(put.text)\"")
        #expect(added.taken && added.reminders == 1 && added.text == Panel.promise, "after Tab: \(added.reminders) reminders, \"\(added.text)\"")
    }

    @Test(arguments: Panel.Way.allCases)
    func whenANoticeIsOverTheSameSuggestionStandsInThePanelAgainAndTabPutsExactlyThatIn(way: Panel.Way) throws {
        let notices: [[Act]] = [[.tapShift], [Self.notice], [.tapShift, .tapShift], [Self.notice, .tapShift]]
        let played = try Panel.play(notices.map { Self.round($0 + [.untilTheNoticeIsOver, Self.tab], way) })
        for (notices, round) in zip(notices, played) {
            #expect(Panel.isInThePanel(round.start, Self.suggestion) && round.start.notice == nil, "before the notice: \(round.start)")
            for during in round.steps.prefix(notices.count).flatMap({ [$0.atOnce, $0.later] }) {
                #expect(Self.bothStand(during) && during.panel == round.start.panel, "during \(notices): \(during)")
            }
            let (after, tab) = (round.steps[notices.count].later, round.steps[notices.count + 1])
            #expect(Self.theLineStandsAlone(after) && after.panel == round.start.panel, "after \(notices): \(after)")
            #expect(tab.taken && tab.text == Panel.typed + Self.suggestion && tab.sent.isEmpty, "Tab after \(notices): \"\(tab.text)\"")
        }
    }

    @Test(arguments: Panel.Way.allCases)
    func whileANoticeStandsBesideItTabAcceptsTheLineAndEscDismissesItAndTheNoticeStays(way: Panel.Way) throws {
        let keys = [Self.tab, Self.escape]
        let played = try Panel.play([Panel.typed, Panel.promise].flatMap { typed in keys.map { Self.round([Self.notice, $0], after: typed, way) } })
        for round in played {
            #expect(Self.bothStand(round.steps[0].later) && round.steps[0].later.panel == round.start.panel, "before the key: \(round.steps[0].later)")
            #expect(round.steps[1].taken && Self.theNoticeStandsAlone(round.steps[1].atOnce), "after the key: \(round.steps[1].atOnce)")
        }
        let (put, dismissed, added, removed) = (played[0].steps[1], played[1].steps[1], played[2].steps[1], played[3].steps[1])
        #expect(put.text == Panel.typed + Self.suggestion && put.sent.isEmpty, "after Tab: \"\(put.text)\"")
        #expect(added.reminders == 1 && added.text == Panel.promise, "after Tab: \(added.reminders) reminders, \"\(added.text)\"")
        #expect(dismissed.text == Panel.typed && Self.theNoticeStandsAlone(dismissed.later), "after Esc: \"\(dismissed.text)\", \(dismissed.later)")
        #expect(removed.text == Panel.promise && removed.reminders == 0, "after Esc: \(removed.reminders) reminders, \"\(removed.text)\"")
    }

    @Test(arguments: Panel.Way.allCases)
    func whenANoticeIsOverEscReturnAndAReminderDoWhatTheyDidBefore(way: Panel.Way) throws {
        let acts = [Self.escape, Self.enter].map { Self.round([Self.notice, .untilTheNoticeIsOver, $0], way) }
        let reminders = [Self.tab, Self.enter].map { Self.round([Self.notice, .untilTheNoticeIsOver, $0], after: Panel.promise, way) }
        let played = try Panel.play(acts + reminders)
        for round in played { #expect(Self.theLineStandsAlone(round.steps[1].later), "after the notice: \(round.steps[1].later)") }
        for round in played.suffix(2) { #expect(round.steps[1].later.panel == round.start.panel, "another line than before: \(round.steps[1].later)") }
        let (escape, enter, added, sent) = (played[0].steps[2], played[1].steps[2], played[2].steps[2], played[3].steps[2])
        #expect(escape.taken && escape.text == Panel.typed && escape.later.nothing, "after Esc: \"\(escape.text)\", \(escape.later)")
        #expect(!enter.taken && enter.sent == [Panel.typed] && enter.later.nothing, "after Return: \(enter.sent) sent, \(enter.later)")
        #expect(added.taken && added.reminders == 1 && added.text == Panel.promise, "after Tab: \(added.reminders) reminders, \"\(added.text)\"")
        #expect(!sent.taken && sent.reminders == 0 && sent.sent == [Panel.promise], "after Return: \(sent.reminders) reminders, \(sent.sent) sent")
    }

    @Test(arguments: Panel.Way.allCases)
    func whereTypingWentOnDuringTheNoticeTheRestOfTheSuggestionStandsThere(way: Panel.Way) throws {
        let round = try #require(try Panel.play([Self.round([Self.notice, Self.l, .untilTheNoticeIsOver, Self.tab], way)]).first)
        let (typed, after, tab) = (round.steps[1], round.steps[2].later, round.steps[3])
        #expect(!typed.taken && typed.text == "Hello worl", "after l: \"\(typed.text)\"")
        #expect(Panel.isInThePanel(typed.later, "d, how are you?") && typed.later.notice == Self.said, "after l, during the notice: \(typed.later)")
        #expect(Panel.isInThePanel(after, "d, how are you?") && after.notice == nil, "after the notice: \(after)")
        #expect(tab.taken && tab.text == "Hello world, how are you?", "after Tab: \"\(tab.text)\"")
    }

    @Test func aListOrTypingInThePanelWinsOverTheSuggestion() throws {
        let t = Act.press(LarkSuggestion.Press(code: 17, characters: "t"))
        let lists = [[Self.notice, Self.chord, .wait(1.2)], [Self.notice, Self.chord, t, .wait(1.2)], [Self.chord, Self.notice, .wait(1.2)]]
        let played = try Panel.play([Self.round([Self.notice, .wait(1.2)])] + lists.map { Self.round($0) })
        let kept = try #require(played.first)
        #expect(Self.theLineStandsAlone(kept.steps[1].later), "without a list, after the notice: \(kept.steps[1].later)")
        for (index, round) in played.dropFirst().enumerated() {
            let withTheList = round.steps.dropFirst(index == 2 ? 0 : 1)
            for step in withTheList {
                #expect(step.later.panelShows && !step.later.panel.isEmpty && !Panel.isAPanelLine(step.later), "after \(lists[index]): \(step.later)")
            }
            #expect(!withTheList.flatMap(\.lines).contains(Self.suggestion), "over the list: \(lists[index])")
        }
    }
}
