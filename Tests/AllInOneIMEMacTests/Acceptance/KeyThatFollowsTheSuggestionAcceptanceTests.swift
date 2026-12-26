import Testing

@Suite(.serialized)
struct KeyThatFollowsTheSuggestionAcceptanceTests {
    typealias Panel = LarkSuggestionPanelAcceptanceTests
    typealias Notice = LarkSuggestionNoticeAcceptanceTests
    typealias Ends = LarkSuggestionEndsUnderANoticeAcceptanceTests
    typealias Act = LarkSuggestion.Act
    typealias Middle = KeyInTheMiddle

    @Test(arguments: Middle.Place.allCases)
    func aKeyThatFollowsTheSuggestionWhileItsPlaceIsAskedLeavesOnlyTheRestOnceAndTabPutsExactlyThatIn(place: Middle.Place) throws {
        let typed = [("l", [Middle.l], "d, how are you?"), ("l and d", [Middle.l, Middle.d], ", how are you?")]
        let loops = try Middle.play(typed.map { Middle.round($0.1, [.wait(0.3), Notice.tab], lookedAt: 0.25) }, in: place).loops
        for ((typed, keys, rest), loop) in zip(typed, loops) {
            #expect(place.stands(LarkSuggestion.suggestion, in: loop.without.start), "without a key in the middle: \(loop.without.start)")
            for (index, round) in loop.withKeys.enumerated() {
                let (what, stays, tab) = ("\(typed) from question \(index + 1) on", round.steps[0], round.steps[1])
                #expect(round.keysInTheMiddle == keys.count, "\(what): only \(round.keysInTheMiddle) of the keys came in the middle")
                #expect(round.lines == [rest] && place.stands(rest, in: round.start), "\(what): \(round.lines), \(round.start)")
                #expect(stays.lines == [rest] && place.stands(rest, in: stays.later), "a moment after \(what): \(stays.lines), \(stays.later)")
                #expect(tab.taken && tab.text == "Hello world, how are you?", "\(what), then Tab: taken \(tab.taken), \"\(tab.text)\"")
                #expect(tab.atOnce.nothing && !Middle.shows("how are you?", tab.lines, [tab.later]), "\(what), after Tab: \(tab.atOnce), \(tab.later)")
            }
        }
    }

    @Test(arguments: Middle.Place.allCases)
    func aPanelThatAKeyOpensWhileThePlaceOfTheSuggestionIsAskedStaysAsItIs(place: Middle.Place) throws {
        let keys = [("the command list", Middle.commandList), ("candidates", Middle.candidates), ("what is composed", Middle.sound)]
        let acts: [Act] = [.wait(0.5), Notice.escape]
        let played = try Middle.play(keys.map { Middle.round([$0.1], acts) }, alone: keys.map { Middle.round([], [.press($0.1)] + acts) }, in: place)
        #expect(played.alone.allSatisfy { $0.steps[1].later.panelShows && !Panel.isAPanelLine($0.steps[1].later) }, "no panel to keep")
        for ((panel, _), (loop, alone)) in zip(keys, zip(played.loops, played.alone)) {
            for (index, round) in loop.withKeys.enumerated() {
                let (what, stays, closed) = ("\(panel) during question \(index + 1)", round.steps[0], round.steps[1])
                #expect(round.start.panelShows && !Panel.isAPanelLine(round.start), "\(what): \(round.start)")
                #expect(Ends.same(stays.later, alone.steps[1].later), "\(what): \(stays.later); with the suggestion standing: \(alone.steps[1].later)")
                let came = Middle.shows("how are you?", round.lines + stays.lines + closed.lines, [round.start, closed.atOnce, closed.later])
                #expect(!came, "\(what): the suggestion came, \(round.lines), \(stays.lines), \(closed.lines)")
                #expect(closed.later.nothing, "\(what), after Esc: \(closed.later)")
            }
        }
    }
}
