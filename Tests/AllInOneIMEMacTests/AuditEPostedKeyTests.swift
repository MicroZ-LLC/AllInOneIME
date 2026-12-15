import AppKit
import Testing
@testable import AllInOneIMEMac

struct AuditEPostedKeyTests {
    /// IMK may deliver the app's restamped ⌃V before the main queue processes the tap's observation.
    /// A second delivery with the app's time must still pass, and a new user press must open history.
    @Test func delayedTapDoesNotForgetTheAppsTimestamp() {
        var keys = PostedKeys()
        let control = CGEventFlags.maskControl.rawValue
        let tap = PostedKeys.Key(keyCode: 0x09, modifiers: control, timestamp: 100)
        let app = PostedKeys.Key(keyCode: 0x09, modifiers: control, timestamp: 100.03)
        let user = PostedKeys.Key(keyCode: 0x09, modifiers: control, timestamp: 100.1)
        keys.posting(keyCode: tap.keyCode, modifiers: control, now: 100)

        let first = keys.handedOver(app, marked: false, now: 100.04)
        let marked = keys.atTap(tap, marked: true, now: 100.05)
        let duplicate = keys.handedOver(app, marked: false, now: 100.06)
        let next = keys.handedOver(user, marked: false, now: 100.1)
        #expect(first && marked)
        #expect(duplicate, "The app handed back a copy of the posted ⌃V")
        #expect(!next, "Only the new ⌃V is the user's")
    }
}
