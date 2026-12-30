import Testing

@Suite(.serialized)
struct SwitchTapAcceptanceTests {
    private func expectTyped(_ text: String, _ name: String, at paces: [String] = ["50", "150", "300"], in report: [String: String],
                             sourceLocation: SourceLocation = #_sourceLocation) throws {
        try #require(report["\(name).slowly"] == text, "the premise (\(name), an app that hands keys over at once): \(report)", sourceLocation: sourceLocation)
        for pace in paces {
            let key = "\(name).\(pace)"
            #expect(report[key] == text, "\(key): \(report)", sourceLocation: sourceLocation)
            #expect(report["\(key).tries"] == "2", "\(key): the letter never came before the tap was handed over: \(report)", sourceLocation: sourceLocation)
        }
    }

    private func expectKeys(_ routes: String, _ key: String, in report: [String: String], sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(report[key] == routes, "\(key): \(report)", sourceLocation: sourceLocation)
        #expect(report["\(key).tries"] == "2", "\(key): the machine was too slow: \(report)", sourceLocation: sourceLocation)
    }

    @Test func aWordTypedRightAfterAShiftTapWithANoticeUpIsInTheInputSwitchedTo() throws {
        let report = try ControllerOffMainChild.run("tap-switch-notice")
        try expectTyped("ni|", "toChinese", in: report)
        try expectTyped("|h i", "toEnglish", in: report)
    }

    @Test func aWordTypedWithoutHurryAfterAShiftTapASlowAppHandsOverLateIsWhole() throws {
        let report = try ControllerOffMainChild.run("tap-switch-unhurried")
        try expectTyped("ni|", "toChinese", at: ["300.unhurried"], in: report)
        try expectTyped("|h i", "toEnglish", at: ["300.unhurried"], in: report)
    }

    @Test func aWordTypedRightAfterAShiftTapThroughASuggestionIsComposed() throws {
        let report = try ControllerOffMainChild.run("tap-switch-suggestion")
        try expectTyped("ni|Say hel", "toChinese", in: report)
    }

    @Test func aWordTypedRightAfterAShiftTapWithThePanelUpIsEnglish() throws {
        let report = try ControllerOffMainChild.run("tap-switch-panel")
        try expectTyped("|nih i", "toEnglish", in: report)
    }

    @Test func aWordTypedRightAfterCapsLockAsTheSwitchKeyIsInTheInputSwitchedTo() throws {
        let report = try ControllerOffMainChild.run("tap-switch-caps-lock")
        try expectTyped("ni|", "toChinese", in: report)
        try expectTyped("|h i", "toEnglish", in: report)
    }

    @Test func aWordTypedRightAfterTwoShiftTapsIsInTheInputTheSecondSwitchedTo() throws {
        let report = try ControllerOffMainChild.run("tap-switch-twice")
        try expectTyped("|h i", "backToEnglish", at: ["300"], in: report)
    }

    @Test func translateAsYouTypeSwitchedOffInSettingsEndsTheModeAndKeepsItOff() throws {
        let report = try ControllerOffMainChild.run("tap-switch-translate-mode")
        for (step, on) in [("turnedOn", true), ("switchedOff", false), ("askedWhileOff", false), ("switchedOnAgain", false), ("turnedOnAgain", true)] {
            #expect(report[step] == "\(on) \(on) \(on)", "\(step) (the mode, the field, the menu bar icon): \(report)")
        }
    }

    @Test func otherKeysAroundShiftGoAsBefore() throws {
        let report = try ControllerOffMainChild.run("tap-switch-unchanged")
        for app in ["50", "300"] { expectKeys("asked, kept; asked, kept", "capital.\(app)", in: report) }
        expectKeys("asked, kept; asked, kept", "handedOver", in: report)
        for key in ["return", "escape", "left", "right", "down", "up"] {
            for way in ["alone", "tapped"] { expectKeys("asked, kept", "\(key).\(way)", in: report) }
        }
    }
}
