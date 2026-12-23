import Testing

@Suite(.serialized)
struct MacOSKeysKeepTheDraftAcceptanceTests {
    typealias Panel = LarkSuggestionPanelAcceptanceTests
    typealias Notice = LarkSuggestionNoticeAcceptanceTests
    typealias Act = LarkSuggestion.Act
    typealias Press = LarkSuggestion.Press

    static let keys: [(name: String, press: Press)] = [
        ("Command-Tab", Press(code: 48, characters: "\t", flags: 0x10_0000)), ("Command-`", Press(code: 50, characters: "`", flags: 0x10_0000)),
        ("Shift-Command-3", Press(code: 20, characters: "3", flags: 0x12_0000)), ("Shift-Command-4", Press(code: 21, characters: "4", flags: 0x12_0000)),
        ("Shift-Command-5", Press(code: 23, characters: "5", flags: 0x12_0000)), ("Shift-Command-6", Press(code: 22, characters: "6", flags: 0x12_0000)),
    ]

    static let open: [Act] = [.theFieldIsKnownAgain, Notice.chord] + [(17, "t"), (15, "r"), (0, "a")].map { .press(Press(code: $0.0, characters: $0.1)) }
    static let next = Act.press(Press(code: 45, characters: "n"))

    static func play(_ acts: [Act], in place: KeyInTheMiddle.Place) throws -> [LarkSuggestion.Step] {
        let round = LarkSuggestion.Round(typed: Panel.typed, acts: open + acts, atTheKeyTap: true, lookedAtAfterAKey: 0.2)
        return Array(try KeyInTheMiddle.play([], alone: [round], in: place).alone[0].steps.dropFirst(open.count - 1))
    }

    @Test(arguments: KeyInTheMiddle.Place.allCases)
    func aKeyOfMacOSPassesAndTheHalfTypedCommandIsThereWhenTheFieldIsEnteredAgain(place: KeyInTheMiddle.Place) throws {
        for (name, press) in Self.keys {
            let steps = try Self.play([.macOSKey(press), .leaveTheField, .enterTheField, Self.next, Notice.escape], in: place)
            let (typed, key, left, back, goesOn, closed) = (steps[0], steps[1], steps[2], steps[3], steps[4], steps[5])
            let draft = try #require(typed.later.composed)
            #expect(draft.hasSuffix("tra") && typed.later.panelShows, "before \(name): \(typed.later)")
            #expect(!key.taken, "\(name) was kept from macOS")
            #expect(key.later.panelShows && key.later.composed == draft, "after \(name): \(key.later)")
            #expect(left.later.nothing, "\(name), the field was left: \(left.later)")
            #expect(back.later.panelShows && back.later.composed == draft, "\(name), in the field again: \(back.later)")
            #expect(goesOn.taken && goesOn.later.composed == draft + "n", "\(name), typing goes on: \(goesOn.later)")
            #expect(closed.taken && closed.later.nothing, "\(name), after Esc: \(closed.later)")
            #expect(steps.dropLast().allSatisfy { $0.text == Panel.typed }, "\(name): the field held \(steps.map(\.text))")
            #expect(closed.text == Panel.typed + "tran" && closed.sent.isEmpty, "\(name), after Esc the field holds \"\(closed.text)\"")
        }
    }
}
