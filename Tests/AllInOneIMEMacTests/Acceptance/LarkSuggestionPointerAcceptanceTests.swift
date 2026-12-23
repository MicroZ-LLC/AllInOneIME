import Foundation
import Testing

@Suite(.serialized)
struct LarkSuggestionPointerAcceptanceTests {
    typealias Panel = LarkSuggestionPanelAcceptanceTests
    typealias Notice = LarkSuggestionNoticeAcceptanceTests
    typealias Act = LarkSuggestion.Act
    typealias Pointer = LarkSuggestion.Pointer

    @Test(arguments: [false, true], Panel.Way.allCases)
    func aClickOrATurnOfTheWheelTakesTheSuggestionAwayAndTabAndEscGoToLark(onThePanel: Bool, way: Panel.Way) throws {
        let rounds = Pointer.allCases.map { Notice.round([.pointer($0, onThePanel: onThePanel), Notice.tab, Notice.escape], way) }
        for (pointer, round) in zip(Pointer.allCases, try Panel.play(rounds, watchesThePointer: true)) {
            let (what, used) = ("\(pointer.rawValue) \(onThePanel ? "over the panel" : "elsewhere")", round.steps[0])
            #expect(Panel.isInThePanel(round.start, LarkSuggestion.suggestion), "before \(what): \(round.start)")
            #expect(used.atOnce.nothing && used.later.nothing, "after \(what): \(used.atOnce), a moment later \(used.later)")
            for (key, step) in zip(["Tab", "Esc"], round.steps.dropFirst()) {
                #expect(!step.taken && step.text == Panel.typed, "\(key) after \(what): taken \(step.taken), \"\(step.text)\"")
                #expect(step.later.nothing, "\(key) after \(what): \(step.later)")
            }
        }
    }

    @Test func aClickOrATurnOfTheWheelTakesAReminderAwayAndTabAddsNone() throws {
        let uses: [Act] = [true, false].flatMap { over in [Pointer.wheel, .left].map { .pointer($0, onThePanel: over) } }
        let played = try Panel.play(uses.map { Notice.round([$0, Notice.tab], after: Panel.promise) }, watchesThePointer: true)
        for (use, round) in zip(uses, played) {
            let tab = round.steps[1]
            #expect(Panel.isAPanelLine(round.start), "before \(use): \(round.start)")
            #expect(round.steps[0].atOnce.nothing && round.steps[0].later.nothing, "after \(use): \(round.steps[0].later)")
            #expect(!tab.taken && tab.reminders == 0 && tab.text == Panel.promise, "Tab after \(use): \(tab.reminders) reminders, \"\(tab.text)\"")
        }
    }

    static func watches(_ shown: LarkSuggestion.Shown) -> [Int] { [shown.watchedOnThePanel, shown.watchedElsewhere] }

    static let waysOut: [(what: String, acts: [Act])] = [
        ("Tab", [Notice.tab]), ("Esc", [Notice.escape]), ("another letter", [Notice.k]), ("Return", [Notice.enter]), ("an arrow", [Notice.left]),
        ("the wheel over the panel", [.pointer(.wheel, onThePanel: true)]), ("a click elsewhere", [.pointer(.left, onThePanel: false)]),
        ("the field was left", [.leaveTheField]), ("another app", [.goToAnotherApp]), ("Autocomplete off", [.turnAutocompleteOff(noticeFor: 0.5)]),
        ("a list and the wheel over it", [Notice.chord, .pointer(.wheel, onThePanel: true)]),
    ]

    @Test func thePointerIsWatchedOnceWhileTheSuggestionStandsInThePanelAndNeverAfterwards() throws {
        let stays: [Act] = [Notice.l, Notice.notice, .untilTheNoticeIsOver]
        let played = try Panel.play([Notice.round(stays)] + Self.waysOut.map { Notice.round($0.acts) }, watchesThePointer: true)
        for round in played { #expect(Self.watches(round.start) == [1, 1], "\(round.start)") }
        for step in try #require(played.first).steps { #expect(Self.watches(step.later) == [1, 1], "\(step.later)") }
        for (way, round) in zip(Self.waysOut, played.dropFirst()) {
            for step in round.steps {
                #expect(Self.watches(step.atOnce) == [0, 0], "\(way.what): \(step.atOnce)")
                #expect(Self.watches(step.later) == (Panel.isAPanelLine(step.later) ? [1, 1] : [0, 0]), "\(way.what), a moment later: \(step.later)")
            }
        }
        let list = try #require(played.last?.steps.last).later
        #expect(list.panelShows && !list.panel.isEmpty && !Panel.isAPanelLine(list), "the wheel over a list took it away: \(list)")
        let harness = try #require(try Panel.play([Notice.round([Notice.escape])]).first)
        #expect(Panel.isInThePanel(harness.start, LarkSuggestion.suggestion) && Self.watches(harness.start) == [0, 0], "\(harness.start)")
    }
}
