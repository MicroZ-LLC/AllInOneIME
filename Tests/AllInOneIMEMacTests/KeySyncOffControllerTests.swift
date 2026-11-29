import Foundation
import Testing

/// "API keys and passwords" turned off in Settings while the sync queue is busy (a round, a retry, a slow keychain): the
/// input method's own controller (`ICloudSyncController.keySyncOnQueue`), in the child of Review076SecondPassChild.swift
/// with this suite's ways, KeySyncOffChild.swift.
@Suite("Key sync turned off while a sync round runs", .serialized)
struct KeySyncOffControllerTests {
    /// The routing is this Mac's the moment key sync is turned off: a save and a Remove… made before the queue gets to
    /// the copy-back never touch iCloud Keychain, and the copy-back that follows leaves them as they are.
    @Test func aSaveOrRemoveRightAfterTurningKeySyncOffStaysOnThisMac() throws {
        let report = try Review076SecondPassChild.run("key-sync-off-during-a-round")
        #expect(report["offAtOnce"] == "true", "the routing still synced keys until the queue got to them: \(report)")
        #expect(report["saved"] == "true" && report["removed"] == "true", "\(report)")
        #expect(report["syncedDuring"] == "true", "the save or Remove… reached iCloud Keychain: \(report)")
        #expect(report["syncedRemoved"] == "sk-test-EXAMPLE", "Remove… deleted the key on the other Macs: \(report)")
        #expect(report["syncedSaved"] == "none", "the key saved here went into iCloud Keychain: \(report)")
        #expect(report["loginSaved"] == "sk-test-new-EXAMPLE", "the copy-back wrote over the key saved here: \(report)")
        #expect(report["loginRemoved"] == "none", "the copy-back brought the removed key back: \(report)")
        #expect(report["marker"] == "none", "the copy-back didn't finish: \(report)")
    }
}
