import Testing

@Suite(.serialized)
struct KeyDuringTheNoticeAcceptanceTests {
    typealias Panel = LarkSuggestionPanelAcceptanceTests
    typealias Notice = LarkSuggestionNoticeAcceptanceTests
    typealias Ends = LarkSuggestionEndsUnderANoticeAcceptanceTests
    typealias Act = LarkSuggestion.Act
    typealias Middle = KeyInTheMiddle

    struct Case {
        let what: String, end: Act, counted: LarkSuggestion.Counted, key: LarkSuggestion.Press
    }

    static let cases = [
        Case(what: "Esc, then the command list", end: Notice.escape, counted: .onceTheSuggestionIsDismissed, key: Middle.commandList),
        Case(what: "Esc, then candidates", end: Notice.escape, counted: .onceTheSuggestionIsDismissed, key: Middle.candidates),
        Case(what: "another letter, then the command list", end: Notice.k, counted: .onceTheSuggestionIsDismissed, key: Middle.commandList),
        Case(what: "the wheel, then the command list", end: .pointer(.wheel, onThePanel: false), counted: .onceTheActBegins, key: Middle.commandList),
        Case(what: "the wheel over the panel, then candidates", end: .pointer(.wheel, onThePanel: true), counted: .onceTheActBegins, key: Middle.candidates),
    ]

    @Test func aPanelThatAKeyOpensWhileTheNoticeTakesThePlaceOfTheSuggestionStays() throws {
        let rounds = Self.cases.map { Middle.round([$0.key], [Notice.notice, $0.end, .wait(1), Notice.escape], counted: $0.counted, act: 1) }
        let alone = Self.cases.map { Middle.round([], [Notice.notice, $0.end, .press($0.key), .wait(1)]) }
        let played = try Middle.play(rounds, alone: alone, in: .lark, watchesThePointer: true)
        for (one, (loop, alone)) in zip(Self.cases, zip(played.loops, played.alone)) {
            #expect(Notice.theNoticeStandsAlone(loop.without.steps[1].later), "\(one.what), without the second key: \(loop.without.steps[1].later)")
            #expect(alone.steps[3].later.panelShows && !Panel.isAPanelLine(alone.steps[3].later), "\(one.what): no panel to keep, \(alone.steps[3].later)")
            for (index, round) in loop.withKeys.enumerated() {
                let (what, ended, over) = ("\(one.what) during question \(index + 1)", round.steps[1], round.steps[2])
                #expect(Notice.bothStand(round.steps[0].later), "before \(what): \(round.steps[0].later)")
                #expect(ended.atOnce.panelShows && !Panel.isAPanelLine(ended.atOnce), "\(what): \(ended.atOnce)")
                #expect(Ends.same(ended.later, alone.steps[2].later), "\(what): \(ended.later); one after the other: \(alone.steps[2].later)")
                #expect(Ends.same(over.later, alone.steps[3].later), "\(what), the notice is over: \(over.later); one after the other: \(alone.steps[3].later)")
                let isBack = Middle.shows("how are you?", ended.lines + over.lines + round.steps[3].lines, [round.steps[3].later])
                #expect(!isBack, "\(what): the suggestion is back")
            }
        }
    }

    static func makingRoomForGrayText(_ keys: [LarkSuggestion.Press], _ acts: [Act]) -> LarkSuggestion.Round {
        let before = [Act.notice(Notice.said, seconds: 3), .theFieldTellsItsPlace(true), Notice.l]
        var round = Middle.round(keys, before + acts, counted: .onceTheActIsOver, act: 2)
        round.first = [.theFieldTellsItsPlace(false)]
        return round
    }

    static func expectRoomForGrayText(_ round: LarkSuggestion.Played) {
        let (line, gray) = (round.steps[1].later, round.steps[2].later)
        #expect(line.panel == ["Tab  \(LarkSuggestion.suggestion)"] && line.notice != nil, "before the field told its place: \(line)")
        #expect(gray.afterTheText == "d, how are you?" && gray.panel.isEmpty && gray.notice != nil, "without a key in the middle: \(gray)")
    }

    @Test func aKeyThatEndsTheSuggestionWhileItsLineUnderANoticeMakesRoomForGrayTextLeavesNeither() throws {
        let keys = [("another letter", Middle.k, "Hello worlk"), ("Esc", Panel.escape, "Hello worl")]
        let loops = try Middle.play(keys.map { Self.makingRoomForGrayText([$0.1], [Notice.tab]) }, in: .textEdit).loops
        for ((key, _, text), loop) in zip(keys, loops) {
            Self.expectRoomForGrayText(loop.without)
            for (index, round) in loop.withKeys.enumerated() {
                let (what, ended, tab) = ("\(key) during question \(index + 1)", round.steps[2].later, round.steps[3])
                #expect(!Middle.shows("how are you?", [], [ended]), "\(what): \(ended)")
                #expect(!tab.taken && tab.text == text, "\(what): Tab was kept from the app, \"\(tab.text)\"")
                #expect(!Middle.shows("how are you?", tab.lines, [tab.later]), "\(what), then Tab: \(tab.later)")
            }
        }
    }

    @Test func aPanelThatAKeyOpensWhileTheLineUnderANoticeMakesRoomForGrayTextStaysWithoutGrayText() throws {
        let keys = [("the command list", Middle.commandList), ("candidates", Middle.candidates)], alone = keys.map { [Act.press($0.1), .wait(0.4)] }
        let rounds = keys.map { Self.makingRoomForGrayText([$0.1], [.wait(0.4)]) }
        let played = try Middle.play(rounds, alone: alone.map { Self.makingRoomForGrayText([], $0) }, in: .textEdit)
        for ((panel, _), (loop, alone)) in zip(keys, zip(played.loops, played.alone)) {
            Self.expectRoomForGrayText(loop.without)
            #expect(alone.steps[4].later.panelShows && alone.steps[4].later.afterTheText == nil, "\(panel), one after the other: \(alone.steps[4].later)")
            for (index, round) in loop.withKeys.enumerated() {
                let (what, opened, stays) = ("\(panel) during question \(index + 1)", round.steps[2].later, round.steps[3])
                #expect(opened.panelShows && !Middle.shows("how are you?", stays.lines, [opened, stays.later]), "\(what): \(opened), \(stays.lines)")
                #expect(Ends.same(stays.later, alone.steps[4].later), "\(what): \(stays.later); one after the other: \(alone.steps[4].later)")
            }
        }
    }
}
