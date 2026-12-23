import Foundation
import Testing

@Suite(.serialized)
struct LarkSuggestionNoticeAcceptanceTests {
    typealias Panel = LarkSuggestionPanelAcceptanceTests
    typealias Act = LarkSuggestion.Act
    typealias Round = LarkSuggestion.Round

    static let suggestion = LarkSuggestion.suggestion
    static let notice = Act.notice("Autocomplete on (Apple Intelligence): pause, and Tab takes the gray text", seconds: 1)
    static let chord = Act.press(LarkSuggestion.Press(code: 49, characters: "\u{A0}", flags: 0x8_0000))
    static let l = Act.press(LarkSuggestion.Press(code: 37, characters: "l")), k = Act.press(LarkSuggestion.Press(code: 40, characters: "k"))
    static let left = Act.press(LarkSuggestion.Press(code: 123, characters: "\u{F702}", flags: 0xA0_0000))
    static let backspace = Act.press(LarkSuggestion.Press(code: 51, characters: "\u{7F}"))
    static let tab = Act.press(Panel.tab), escape = Act.press(Panel.escape), enter = Act.press(Panel.enter)

    static func round(_ acts: [Act], after typed: String = Panel.typed, _ way: Panel.Way = .handedOver) -> Round {
        Round(typed: typed, acts: acts, atTheKeyTap: way == .keyTap, lookedAtAfterAKey: 0.3)
    }

    static func isANotice(_ shown: LarkSuggestion.Shown) -> Bool { shown.notice != nil && shown.panel.isEmpty && shown.afterTheText == nil }

    @Test(arguments: Panel.Way.allCases)
    func whenANoticeIsOverTheSameSuggestionStandsInThePanelAgainAndTabPutsExactlyThatIn(way: Panel.Way) throws {
        let notices: [[Act]] = [[.tapShift], [Self.notice], [.tapShift, .tapShift], [Self.notice, .tapShift]]
        let played = try Panel.play(notices.map { Self.round($0 + [.untilTheNoticeIsOver, Self.tab], way) })
        for (notices, round) in zip(notices, played) {
            #expect(Panel.isInThePanel(round.start, Self.suggestion), "before the notice: \(round.start)")
            for during in round.steps.prefix(notices.count) { #expect(Self.isANotice(during.atOnce), "during \(notices): \(during.atOnce)") }
            let (after, tab) = (round.steps[notices.count], round.steps[notices.count + 1])
            #expect(Panel.isInThePanel(after.later, Self.suggestion), "after \(notices): \(after.later)")
            #expect(tab.taken && tab.text == Panel.typed + Self.suggestion && tab.sent.isEmpty, "Tab after \(notices): \"\(tab.text)\"")
        }
    }

    @Test(arguments: Panel.Way.allCases)
    func whenANoticeIsOverEscReturnAndAReminderDoWhatTheyDidBefore(way: Panel.Way) throws {
        let acts = [Self.escape, Self.enter].map { Self.round([Self.notice, .untilTheNoticeIsOver, $0], way) }
        let reminders = [Self.tab, Self.enter].map { Self.round([Self.notice, .untilTheNoticeIsOver, $0], after: Panel.promise, way) }
        let played = try Panel.play(acts + reminders)
        for round in played { #expect(Panel.isAPanelLine(round.steps[1].later), "after the notice: \(round.steps[1].later)") }
        for round in played.suffix(2) { #expect(round.steps[1].later.panel == round.start.panel, "another line than before: \(round.steps[1].later)") }
        let (escape, enter, added, sent) = (played[0].steps[2], played[1].steps[2], played[2].steps[2], played[3].steps[2])
        #expect(escape.taken && escape.text == Panel.typed && escape.later.nothing, "after Esc: \"\(escape.text)\", \(escape.later)")
        #expect(!enter.taken && enter.sent == [Panel.typed] && enter.later.nothing, "after Return: \(enter.sent) sent, \(enter.later)")
        #expect(added.taken && added.reminders == 1 && added.text == Panel.promise, "after Tab: \(added.reminders) reminders, \"\(added.text)\"")
        #expect(!sent.taken && sent.reminders == 0 && sent.sent == [Panel.promise], "after Return: \(sent.reminders) reminders, \(sent.sent) sent")
    }

    @Test func aNoticeThatEndsAfterTheSuggestionCameDoesNotTakeItAway() throws {
        let first: [Act] = [.notice("Autocomplete on", seconds: 4)]
        let round = try #require(try Panel.play([Round(first: first, typed: Panel.typed, acts: [.wait(4.2), Self.tab])]).first)
        #expect(Panel.isInThePanel(round.start, Self.suggestion), "over the notice: \(round.start)")
        #expect(Panel.isInThePanel(round.steps[0].later, Self.suggestion), "after the notice: \(round.steps[0].later)")
        #expect(round.steps[1].taken && round.steps[1].text == Panel.typed + Self.suggestion, "after Tab: \"\(round.steps[1].text)\"")
    }

    @Test(arguments: Panel.Way.allCases)
    func whereTypingWentOnDuringTheNoticeTheRestOfTheSuggestionStandsThere(way: Panel.Way) throws {
        let round = try #require(try Panel.play([Self.round([Self.notice, Self.l, .wait(1.2), Self.tab], way)]).first)
        #expect(Self.isANotice(round.steps[0].atOnce), "during the notice: \(round.steps[0].atOnce)")
        #expect(!round.steps[1].taken && round.steps[1].text == "Hello worl", "after l: \"\(round.steps[1].text)\"")
        #expect(Panel.isInThePanel(round.steps[2].later, "d, how are you?"), "after the notice: \(round.steps[2].later)")
        #expect(round.steps[3].taken && round.steps[3].text == "Hello world, how are you?", "after Tab: \"\(round.steps[3].text)\"")
    }

    static let ends: [(what: String, act: Act)] = [
        ("Esc", escape), ("an arrow", left), ("Backspace", backspace), ("a click", .pointer(.left, onThePanel: false)),
        ("the wheel", .pointer(.wheel, onThePanel: false)), ("a click on the notice", .pointer(.left, onThePanel: true)),
        ("Autocomplete off", .turnAutocompleteOff(noticeFor: 0.5)), ("Return", enter), ("another letter", k),
        ("the field was left", .leaveTheField), ("another app", .goToAnotherApp),
    ]

    @Test func aSuggestionThatEndedDuringTheNoticeNeverComesBack() throws {
        let without = ["another letter", "the field was left", "another app"]
        let rounds = Self.ends.map { Self.round([Self.notice, $0.act, .wait(1.2)] + (without.contains($0.what) ? [] : [Self.tab])) }
        let played = try Panel.play([Self.round([Self.notice, .wait(1.2)])] + rounds, watchesThePointer: true)
        let kept = try #require(played.first)
        #expect(Panel.isInThePanel(kept.steps[1].later, Self.suggestion), "nothing happened during the notice, and after it: \(kept.steps[1].later)")
        for (end, round) in zip(Self.ends, played.dropFirst()) {
            let (during, after) = (round.steps[1], round.steps[2])
            #expect(Self.isANotice(round.steps[0].atOnce), "\(end.what), during the notice: \(round.steps[0].atOnce)")
            #expect(!(during.lines + after.lines).contains(Self.suggestion), "\(end.what): the suggestion came back")
            #expect(after.later.nothing || end.what == "another letter", "\(end.what), after the notice: \(after.later)")
            #expect(round.steps.dropFirst(3).allSatisfy { !$0.taken && $0.text == after.text }, "\(end.what): a Tab after the notice was kept from Lark")
        }
    }

    @Test func aListOrTypingInThePanelWinsOverTheSuggestion() throws {
        let t = Act.press(LarkSuggestion.Press(code: 17, characters: "t"))
        let lists = [[Self.notice, Self.chord, .wait(1.2)], [Self.notice, Self.chord, t, .wait(1.2)], [Self.chord, Self.notice, .wait(1.2)]]
        let played = try Panel.play([Self.round([Self.notice, .wait(1.2)])] + lists.map { Self.round($0) })
        let kept = try #require(played.first)
        #expect(Panel.isInThePanel(kept.steps[1].later, Self.suggestion), "without a list, after the notice: \(kept.steps[1].later)")
        for (acts, round) in zip(lists, played.dropFirst()) {
            let end = try #require(round.steps.last)
            #expect(end.later.panelShows && !end.later.panel.isEmpty && !Panel.isAPanelLine(end.later), "after \(acts): \(end.later)")
            #expect(!round.steps.flatMap(\.lines).contains(Self.suggestion), "over the list: \(acts)")
        }
    }
}
