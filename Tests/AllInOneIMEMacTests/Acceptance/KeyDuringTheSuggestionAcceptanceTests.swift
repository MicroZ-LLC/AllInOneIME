import Testing

@Suite(.serialized)
struct KeyDuringTheSuggestionAcceptanceTests {
    typealias Panel = LarkSuggestionPanelAcceptanceTests
    typealias Notice = LarkSuggestionNoticeAcceptanceTests
    typealias Act = LarkSuggestion.Act
    typealias Middle = KeyInTheMiddle

    enum Left { case nothing, aPanel, anything }

    static let later: [(what: String, act: Act, left: Left)] = [
        ("Tab", Notice.tab, .nothing), ("Esc", Notice.escape, .nothing), ("another letter", Notice.k, .anything),
        ("candidates", .press(Middle.candidates), .aPanel), ("Esc in the candidates", Notice.escape, .nothing),
        ("the command list", Notice.chord, .aPanel), ("Esc in the command list", Notice.escape, .nothing),
        ("leaving the field", .leaveTheField, .nothing), ("entering it again", .enterTheField, .anything),
    ]

    @Test(arguments: Middle.Place.allCases)
    func aKeyThatEndsTheSuggestionWhileItsPlaceIsAskedLeavesNothingOfItForGood(place: Middle.Place) throws {
        let keys = [("another letter", Middle.k, "Hello work"), ("Esc", Panel.escape, "Hello wor"), ("Return", Panel.enter, "")]
        let loops = try Middle.play(keys.map { Middle.round([$0.1], Self.later.map(\.act)) }, in: place).loops
        for ((key, _, text), loop) in zip(keys, loops) {
            #expect(place.stands(LarkSuggestion.suggestion, in: loop.without.start), "without a key in the middle: \(loop.without.start)")
            for (index, round) in loop.withKeys.enumerated() {
                let what = "\(key) during question \(index + 1)"
                #expect(round.start.nothing && round.lines.isEmpty && round.text == text, "\(what): \(round.start), \"\(round.text)\"")
                for (name, step) in zip(["Tab", "Esc"], round.steps) {
                    #expect(!step.taken && step.text == text, "\(what): \(name) was kept from the app, \"\(step.text)\"")
                }
                for (then, step) in zip(Self.later, round.steps) {
                    let isBack = Middle.shows("how are you?", step.lines, [step.atOnce, step.later])
                    #expect(!isBack, "\(what), later after \(then.what): \(step.lines), \(step.later)")
                    #expect(then.left != .nothing || step.later.nothing, "\(what), later after \(then.what): \(step.later)")
                    #expect(then.left != .aPanel || step.later.panelShows, "\(what), later no panel for \(then.what): \(step.later)")
                }
            }
        }
    }

    @Test(arguments: Middle.Place.allCases)
    func aKeyThatEndsTheRestWhileItsPlaceIsAskedLeavesNothingOfItForGood(place: Middle.Place) throws {
        let keys = [("another letter", Middle.k, "Hello worlk"), ("Esc", Panel.escape, "Hello worl")], acts = [Notice.l, Notice.tab, Notice.escape]
        let loops = try Middle.play(keys.map { Middle.round([$0.1], acts, counted: .onceTheActIsOver, act: 0, lookedAt: 0.2) }, in: place).loops
        for ((key, _, text), loop) in zip(keys, loops) {
            #expect(place.stands("d, how are you?", in: loop.without.steps[0].later), "without a key in the middle: \(loop.without.steps[0].later)")
            for (index, round) in loop.withKeys.enumerated() {
                let what = "l, and \(key) during question \(index + 1)"
                #expect(place.stands(LarkSuggestion.suggestion, in: round.start), "before \(what): \(round.start)")
                #expect(round.steps[0].later.nothing && round.steps[0].text == text, "\(what): \(round.steps[0].later), \"\(round.steps[0].text)\"")
                for (name, step) in zip(["Tab", "Esc"], round.steps.dropFirst()) {
                    #expect(!step.taken && step.text == text, "\(what): \(name) was kept from the app, \"\(step.text)\"")
                    #expect(step.later.nothing, "\(what), then \(name): \(step.later)")
                }
            }
        }
    }
}
