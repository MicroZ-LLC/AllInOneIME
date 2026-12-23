import Testing

@Suite(.serialized, .removesItsScratch)
struct ShiftWhileRecordingAcceptanceTests {
    static let held = ["shift.recordingOnly", "shift.tapped", "shift.tappedThreeTimes", "shift.exclamationMark", "shift.tilde", "shift.heldOverTheEnd",
                       "shift.heldBeforeTheStart"]
    static let locks = ["capsLock.recordingOnly", "capsLock.pressed", "capsLock.pressedTwice"]

    private func told(_ key: String) throws -> [String] {
        let value = try #require(try SettingsNames.runs.shift.get().values[key], "the child says nothing about \(key)")
        return value.split(separator: " ").map(String.init)
    }

    @Test(arguments: ["shift.idle", "capsLock.idle"])
    func theSwitchKeySwitchesWhenNothingIsRecorded(_ flow: String) throws {
        #expect(try told(flow) == ["Chinese", "English", "Chinese"], "each tap switches once")
    }

    @Test(arguments: held + locks)
    func theSwitchKeyLeavesTheFieldBehindAloneWhileAKeyIsRecorded(_ flow: String) throws {
        let languages = try told(flow)
        #expect(languages.count == 3 && languages.prefix(2) == ["Chinese", "Chinese"], "before and after the recording: \(languages)")
    }

    @Test(arguments: held + locks)
    func theFirstTapAfterARecordingSwitches(_ flow: String) throws {
        let languages = try told(flow)
        #expect(languages.count == 3 && Set(languages.suffix(2)) == ["Chinese", "English"], "after the recording, then after one tap: \(languages)")
    }

    @Test func aCopyOfAnEventFromTheRecordingIsKnownAfterIt() throws {
        #expect(try told("copies.known") == ["true", "true"], "Shift pressed, Shift let go")
        #expect(try told("copies.languages") == ["Chinese", "Chinese", "English"], "both handed over a second time after the recording, then one tap")
        #expect(try told("copies.fresh") == ["false"], "a new press is no copy")
    }
}
