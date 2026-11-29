import Foundation
import Testing

/// "API keys and passwords" turned off in Settings while a sync round runs (`ICloudSyncController.running`: Settings'
/// `syncNow` then only asks for another run once it ends), by its switch or by Remove from iCloud…, and while the move
/// turning it on waits in the keychain: the input method's own controller, in the child of Review076SecondPassChild.swift
/// with this suite's ways, KeySyncOffChild.swift.
@Suite("Key sync turned off while a sync round runs", .serialized)
struct KeySyncOffControllerTests {
    /// The routing is this Mac's the moment key sync is turned off: a save and a Remove… made before the round ends never
    /// touch iCloud Keychain, and the copy-back that follows leaves them as they are.
    static func expectStaysOnThisMac(_ report: Review076P2Child.Report) {
        #expect(report["running"] == "true", "no round was going on: \(report)")
        #expect(report["offAtOnce"] == "true", "the routing still synced keys until the round ended: \(report)")
        #expect(report["saved"] == "true" && report["removed"] == "true", "\(report)")
        #expect(report["syncedDuring"] == "true", "the save or Remove… reached iCloud Keychain: \(report)")
        #expect(report["syncedRemoved"] == "sk-test-EXAMPLE", "Remove… deleted the key on the other Macs: \(report)")
        #expect(report["syncedSaved"] == "none", "the key saved here went into iCloud Keychain: \(report)")
        #expect(report["loginSaved"] == "sk-test-new-EXAMPLE", "the copy-back wrote over the key saved here: \(report)")
        #expect(report["loginRemoved"] == "none", "the copy-back brought the removed key back: \(report)")
        #expect(report["stillOff"] == "true", "key sync was turned on again: \(report)")
        #expect(report["marker"] == "none", "the copy-back didn't finish: \(report)")
    }

    @Test func aSaveOrRemoveRightAfterTurningKeySyncOffStaysOnThisMac() throws {
        Self.expectStaysOnThisMac(try Review076SecondPassChild.run("key-sync-off-during-a-round"))
    }

    @Test func aSaveOrRemoveRightAfterRemoveFromICloudStaysOnThisMac() throws {
        Self.expectStaysOnThisMac(try Review076SecondPassChild.run("remove-from-icloud-during-a-round"))
    }

    /// Key sync turned off while the move turning it on waits in a keychain read: the move stops there, a run that read
    /// the config before doesn't turn it on again, and no key goes into iCloud Keychain after it was turned off.
    @Test func turningKeySyncOffStopsTheMoveIntoICloudKeychain() throws {
        let report = try Review076SecondPassChild.run("key-sync-off-while-turning-on")
        #expect(report["paused"] == "true", "the move never paused in its read: \(report)")
        #expect(report["offAtOnce"] == "true", "\(report)")
        #expect(report["syncedKeys"] == "", "keys went into iCloud Keychain after key sync was turned off: \(report)")
        #expect(report["loginKeys"] == "gemini=sk-test-gemini-EXAMPLE,openai=sk-test-EXAMPLE", "\(report)")
        #expect(report["stillOff"] == "true", "key sync was turned on again: \(report)")
        #expect(report["marker"] == "none", "\(report)")
    }
}
