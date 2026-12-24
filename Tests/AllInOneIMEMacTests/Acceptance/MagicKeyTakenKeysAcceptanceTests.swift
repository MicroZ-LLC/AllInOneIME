import Foundation
import Testing

@Suite(.serialized)
struct MagicKeyTakenKeysAcceptanceTests {
    static func told() throws -> [String: String] { try MagicKeyOnlyOneChild.keys.get() }

    static let taken = [
        ("symbol", "character !"), ("letter", "refused a"), ("combination", "combination ⌥F5"), ("command", "combination ⌘J"), ("escape", "cancelled"),
        ("repeat", ""),
    ]

    @Test(arguments: taken)
    func aKeyTheRecorderTakesDoesNotReachTheWindowBehind(_ key: String, _ heard: String) throws {
        let told = try Self.told()
        try #require(told["\(key).before"] == "key", "the window doesn't get the key even while nothing records: \(told["\(key).before"] ?? "not told")")
        #expect(told["\(key).heard"] == heard)
        #expect(told["\(key).recording"] == "", "the window got the key that was recorded: \(told["\(key).recording"] ?? "not told")")
    }

    @Test(arguments: taken.map(\.0))
    func everyKeyReachesTheWindowOnceTheListenerStopped(_ key: String) throws {
        let told = try Self.told()
        #expect(told["\(key).stopped"] == "key", "\(told["\(key).stopped"] ?? "not told")")
        #expect(told["\(key).heardAfter"] == told["\(key).heard"], "a key was recorded after the listener stopped")
    }

    @Test(arguments: ["shift", "control", "option", "command"])
    func aModifierAloneReachesTheWindowWhileRecording(_ modifier: String) throws {
        let told = try Self.told()
        for step in ["pressed", "released"] {
            #expect(told["\(modifier).\(step)"] == "modifiers", "\(step): \(told["\(modifier).\(step)"] ?? "not told")")
        }
    }

    @Test func theRecordedSymbolIsNotTypedIntoTheSettingsSearchField() throws {
        let told = try Self.told()
        MagicKeyOnlyOneAcceptanceTests.expect(["stage": "recording", "character": "~"], at: "search.opened", in: told)
        MagicKeyOnlyOneAcceptanceTests.expect(["character": "!", "stage": "idle", "finished": "true"], at: "search.recorded", in: told)
        #expect(told["search.typedWhileRecording"] == "", "the search field got \(told["search.typedWhileRecording"] ?? "nothing told")")
        #expect(told["search.typedAfter"] == "!", "the search field can't be typed in: \(told["search.typedAfter"] ?? "nothing told")")
    }

    @Test func aKeyTheRecorderDoesNotTakeIsHandedOn() throws {
        let listener = try InputMenuWritesTests.source("MagicKeyListener.swift")
        let handle = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func handle(", in: listener)))
        #expect(handle.contains("let taken = recorder.keyDown(") && handle.contains("return taken ? nil : event"), "\(handle)")
    }
}
