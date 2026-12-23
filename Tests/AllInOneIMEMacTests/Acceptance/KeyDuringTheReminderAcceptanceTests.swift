import Testing

@Suite(.serialized)
struct KeyDuringTheReminderAcceptanceTests {
    typealias Panel = LarkSuggestionPanelAcceptanceTests
    typealias Notice = LarkSuggestionNoticeAcceptanceTests
    typealias Ends = LarkSuggestionEndsUnderANoticeAcceptanceTests
    typealias Act = LarkSuggestion.Act
    typealias Middle = KeyInTheMiddle

    static let promise = "I will call you tomorrow at 8pm"

    static func round(_ keys: [LarkSuggestion.Press], _ acts: [Act]) -> LarkSuggestion.Round {
        Middle.round(keys, acts, after: promise, counted: .onceTheReminderIsFound)
    }

    static func stands(_ shown: LarkSuggestion.Shown, in place: Middle.Place) -> Bool {
        place == .lark ? Panel.isAPanelLine(shown) : shown.afterTheText?.contains("Remind me") == true && !shown.panelShows
    }

    @Test(arguments: Middle.Place.allCases)
    func aKeyThatEndsTheReminderWhileItsPlaceIsAskedLeavesNoDeadLineAndNothingIsAnnounced(place: Middle.Place) throws {
        let keys = [("another letter", Middle.k, Self.promise + "k"), ("Esc", Panel.escape, Self.promise), ("Return", Panel.enter, "")]
        let acts: [Act] = [Notice.tab, Notice.escape, .leaveTheField]
        for ((key, _, text), loop) in zip(keys, try Middle.play(keys.map { Self.round([$0.1], acts) }, in: place).loops) {
            #expect(Self.stands(loop.without.start, in: place), "without a key in the middle: \(loop.without.start)")
            #expect(loop.without.announced == 1, "without a key in the middle: announced \(loop.without.announced) times")
            for (index, round) in loop.withKeys.enumerated() {
                let what = "\(key) during question \(index + 1)"
                #expect(round.start.nothing && round.lines.isEmpty && round.text == text, "\(what): \(round.start), \"\(round.text)\"")
                #expect(round.announced == 0, "\(what): VoiceOver was told about a reminder that isn't there")
                for (name, step) in zip(["Tab", "Esc"], round.steps) {
                    #expect(!step.taken && step.text == text && step.reminders == 0, "\(what), then \(name): \(step.reminders) reminders, \"\(step.text)\"")
                    #expect(step.later.nothing && step.lines.isEmpty, "\(what), then \(name): \(step.lines), \(step.later)")
                }
                #expect(round.steps[2].later.nothing, "\(what), the field was left: \(round.steps[2].later)")
            }
        }
    }

    @Test(arguments: Middle.Place.allCases)
    func aPanelThatAKeyOpensWhileThePlaceOfTheReminderIsAskedStaysAsItIsAndNothingIsAnnounced(place: Middle.Place) throws {
        let keys = [("the command list", Middle.commandList), ("candidates", Middle.candidates)], acts: [Act] = [.wait(0.4), Notice.escape]
        let played = try Middle.play(keys.map { Self.round([$0.1], acts) }, alone: keys.map { Self.round([], [.press($0.1)] + acts) }, in: place)
        #expect(played.alone.allSatisfy { $0.steps[1].later.panelShows && !Panel.isAPanelLine($0.steps[1].later) }, "no panel to keep")
        for ((panel, _), (loop, alone)) in zip(keys, zip(played.loops, played.alone)) {
            for (index, round) in loop.withKeys.enumerated() {
                let (what, stays, closed) = ("\(panel) during question \(index + 1)", round.steps[0], round.steps[1])
                #expect(round.start.panelShows && !Panel.isAPanelLine(round.start), "\(what): \(round.start)")
                #expect(Ends.same(stays.later, alone.steps[1].later), "\(what): \(stays.later); with the reminder standing: \(alone.steps[1].later)")
                let came = Middle.shows("Remind me", round.lines + stays.lines + closed.lines, [round.start, closed.later])
                #expect(!came, "\(what): the reminder came, \(round.lines), \(stays.lines), \(closed.lines)")
                #expect(closed.later.nothing && closed.reminders == 0, "\(what), after Esc: \(closed.later), \(closed.reminders) reminders")
                #expect(round.announced == 0, "\(what): VoiceOver was told about a reminder that isn't there")
            }
        }
    }
}
