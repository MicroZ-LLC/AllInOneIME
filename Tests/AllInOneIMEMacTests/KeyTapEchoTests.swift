import AppKit
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMEMac

/// A key down the key tap answered and left to the app comes back from the app, through IMK, as an event that isn't the
/// tap's in every field (`KeyEchoes`): the owner's Slack (2026-12-02), "CR" typed, rows showing, then "-": the input
/// method had "-" twice, its token "CR--" while the field held "CR-", and a row picked put nothing in. A keyboard's key
/// down carries 0x100 (NX_NONCOALSESCEDMASK, `CGEventFlags.maskNonCoalesced`) in its flags, and so does the event the
/// app hands over (IMK's recordings: 0x100 with nothing held), but `NSEvent(cgEvent:)`, which the tap makes its event
/// with, drops that bit: the tap's `modifierFlags.rawValue` is 0, the app's 0x100. A key posted with
/// `CGEvent(keyboardEventSource:…)` has 0x20000000 instead, which both keep: the same flags at the tap and handed over,
/// so posted keys never showed it.
/// On the main actor: AppKit's events made on two threads at once take the test process down.
@MainActor @Suite(.serialized)
struct KeyTapEchoTests {
    /// "-" (0x1B) down as a keyboard makes it: nothing held but 0x100, at `time` (seconds of uptime).
    static func keyboardMinus(at time: TimeInterval) throws -> CGEvent {
        let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 0x1B, keyDown: true))
        event.flags = .maskNonCoalesced
        event.timestamp = UInt64(time * 1_000_000_000)
        let units = Array("-".utf16)
        event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
        return event
    }

    /// The same key as the app hands it over through IMK: its flags with 0x100, at `time`.
    static func handedOver(at time: TimeInterval) throws -> NSEvent {
        try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: 0x100),
                                      timestamp: time, windowNumber: 0, context: nil, characters: "-",
                                      charactersIgnoringModifiers: "-", isARepeat: false, keyCode: 0x1B))
    }

    /// What differs: the tap's event has lost 0x100; the key, what it types, repeat and time are the same.
    /// The flags are compared in a process of their own (an exit test) that has no `NSApplication`: `NSEvent(cgEvent:)`
    /// keeps 0x100 in a process that has made `NSApplication.shared` (a window makes it too), and in a test run whether
    /// one has depends on the tests that ran before this one (the Mac mini's "tap 256, app 256", alone it passed).
    @Test func theTapsEventLosesTheNonCoalescedBit() async throws {
        let flags = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) {
            let told = await MainActor.run { () -> String in
                guard let tap = (try? KeyTapEchoTests.keyboardMinus(at: 1000)).flatMap({ NSEvent(cgEvent: $0) }),
                      let app = try? KeyTapEchoTests.handedOver(at: 1000) else { return "none" }
                return "\(MacKeyEvents.echoKey(tap).modifiers) \(MacKeyEvents.echoKey(app).modifiers) \(NSApp != nil)"
            }
            print("FLAGS \(told)")
        }
        let told = String(decoding: flags?.standardOutputContent ?? [], as: UTF8.self)
        let line = told.split(separator: "\n").first { $0.hasPrefix("FLAGS ") }?.split(separator: " ").dropFirst() ?? []
        let (tapFlags, appFlags) = (line.first.flatMap { UInt($0) }, line.dropFirst().first.flatMap { UInt($0) })
        #expect(tapFlags.map { $0 & 0x100 == 0 } == true && appFlags == 0x100, "tap, app, an application: \(told)")
        let tap = try #require(NSEvent(cgEvent: try Self.keyboardMinus(at: 1000)))
        let app = try Self.handedOver(at: 1000)
        let (tapKey, appKey) = (MacKeyEvents.echoKey(tap), MacKeyEvents.echoKey(app))
        #expect(tapKey.keyCode == appKey.keyCode && tapKey.characters == appKey.characters && tapKey.isRepeat == appKey.isRepeat)
        #expect(abs(tapKey.timestamp - appKey.timestamp) < 1e-6)
    }

    /// The controller's guard (`AllInOneIMEInputController.handleKeyDown`): "-" at the tap, left to the app; the app's
    /// event of it, at the same time or a time of its own: a copy, answered as at the tap, never the session's again. A
    /// second "-" after it, at the tap first, is a press of its own, and its event from the app a copy again.
    @Test(arguments: [0, 0.0003])
    func theAppsEventOfTheTapsKeyIsACopy(_ later: TimeInterval) throws {
        var echoes = KeyEchoes()
        let now = ProcessInfo.processInfo.systemUptime
        let tap = MacKeyEvents.echoKey(try #require(NSEvent(cgEvent: try Self.keyboardMinus(at: now - 0.01))))
        #expect(echoes.copy(of: tap, now: now, atTap: true) == nil)
        echoes.answered(tap, now: now, handled: false, atTap: true)
        let app = MacKeyEvents.echoKey(try Self.handedOver(at: now - 0.01 + later))
        #expect(echoes.copy(of: app, now: now + 0.004) == false, "the app's event of it: a copy")
        let second = MacKeyEvents.echoKey(try #require(NSEvent(cgEvent: try Self.keyboardMinus(at: now + 0.05))))
        #expect(echoes.copy(of: second, now: now + 0.06, atTap: true) == nil, "a second press: its own")
        echoes.answered(second, now: now + 0.06, handled: false, atTap: true)
        #expect(echoes.copy(of: MacKeyEvents.echoKey(try Self.handedOver(at: now + 0.05 + later)), now: now + 0.065) == false)
    }
}
