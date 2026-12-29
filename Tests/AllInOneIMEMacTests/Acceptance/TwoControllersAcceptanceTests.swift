import Testing

@Suite(.serialized)
struct TwoControllersAcceptanceTests {
    private static let orders = ["beforeShift.noNotice", "afterShift.same", "beforeShift.other", "afterShift.other", "beforeTheWord.other"]

    private func expectTyped(_ text: String, _ name: String, in report: [String: String], sourceLocation: SourceLocation = #_sourceLocation) {
        for controller in ["first", "second"] {
            let key = "\(name).\(controller)"
            #expect(report[key] == text, "\(key) has the keys: \(report)", sourceLocation: sourceLocation)
            #expect(report["\(key).tries"] == "2", "\(key): the notice was not as meant when the word was typed: \(report)", sourceLocation: sourceLocation)
        }
    }

    private func expectTypedInEveryOrder(_ text: String, in report: [String: String], sourceLocation: SourceLocation = #_sourceLocation) {
        for order in Self.orders { expectTyped(text, order, in: report, sourceLocation: sourceLocation) }
    }

    @Test func aWordTypedAPauseAfterAShiftTapIsWholeWhicheverControllerWasActivatedLast() throws {
        expectTypedInEveryOrder("ni|", in: try ControllerOffMainChild.run("tap-two-to-chinese"))
    }

    @Test func aLetterTypedTwiceIsComposedTwiceWhenTheOtherControllerWasActivatedLast() throws {
        let report = try ControllerOffMainChild.run("tap-two-doubled")
        for order in ["beforeShift", "afterShift"] {
            for app in ["quick", "slow"] { expectTyped("nni|", "\(order).\(app)", in: report) }
        }
    }

    @Test func aWordTypedInEnglishAfterAShiftTapIsNotComposedByTheControllerLeftInChinese() throws {
        expectTyped("|nni", "beforeShift.other", in: try ControllerOffMainChild.run("tap-two-other-in-chinese"))
    }

    @Test func aLetterBothControllersLeaveToTheAppIsTypedExactlyOnce() throws {
        expectTypedInEveryOrder("|nni", in: try ControllerOffMainChild.run("tap-two-to-english"))
        let report = try ControllerOffMainChild.run("tap-two-doubled-english")
        for order in ["beforeShift", "afterShift"] {
            for app in ["quick", "slow"] { expectTyped("|nni", "\(order).\(app)", in: report) }
        }
    }
}
