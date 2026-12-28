import Testing

@Suite(.serialized)
struct TakenOverAcceptanceTests {
    private func expectWhole(_ text: String, at paces: [String], in report: [String: String], sourceLocation: SourceLocation = #_sourceLocation) {
        for pace in paces {
            for controller in ["first", "second"] {
                let key = "\(pace).\(controller)"
                #expect(report[key] == text, "\(key) has the keys: \(report)", sourceLocation: sourceLocation)
                #expect(report["\(key).tries"] == "2", "\(key): no key was pressed at the moment meant: \(report)", sourceLocation: sourceLocation)
            }
        }
    }

    @Test func aWordTypedWhileTheAppHandsOverShiftAndItsFirstLetterKeepsItsOrder() throws {
        expectWhole("nin|", at: ["100", "150", "300", "300.unhurried"], in: try ControllerOffMainChild.run("tap-two-taken-by-shift"))
    }

    @Test func aWordTypedWhileTheAppHandsOverItsFirstLetterToAnotherControllerKeepsItsOrder() throws {
        expectWhole("nin|", at: ["50", "100", "140"], in: try ControllerOffMainChild.run("tap-two-taken-by-letter"))
    }

    @Test func aWordTypedWhenTheOtherControllerIsActivatedWhileShiftIsOnItsWayKeepsItsOrder() throws {
        expectWhole("nin|", at: ["250", "300", "300.unhurried"], in: try ControllerOffMainChild.run("tap-two-taken-meanwhile"))
    }

    @Test func returnPressedWhileAnotherControllerTakesTheFieldIsNotLost() throws {
        expectWhole("|ni\\r", at: ["byShift", "byLetter"], in: try ControllerOffMainChild.run("tap-two-taken-return"))
    }
}
