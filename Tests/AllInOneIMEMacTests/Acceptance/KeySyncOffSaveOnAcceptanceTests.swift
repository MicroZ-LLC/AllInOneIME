import Foundation
import Testing

@Suite("Key sync turned off, a key saved, turned on again", .serialized)
struct KeySyncOffSaveOnAcceptanceTests {
    @Test func aKeySavedWhileKeySyncWasOffIsNotShadowedByTheOldSyncedOne() throws {
        let report = try Review076SecondPassChild.run("key-sync-off-saved-then-on-again")
        #expect(report["offAtOnce"] == "true" && report["saved"] == "true", "\(report)")
        #expect(report["syncedDuring"] == "true", "the save reached iCloud Keychain while key sync was off: \(report)")
        #expect(report["syncedOpenAI"] == "sk-test-new-EXAMPLE", "the old synced key shadows the one saved here: \(report)")
        #expect(report["syncing"] == "true", "key sync wasn't turned on again: \(report)")
    }
}
