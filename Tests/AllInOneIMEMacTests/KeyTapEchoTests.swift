import AppKit
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMEMac

@MainActor @Suite(.serialized)
struct KeyTapEchoTests {
    static func keyboardMinus(at time: TimeInterval) throws -> CGEvent {
        let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 0x1B, keyDown: true))
        event.flags = .maskNonCoalesced
        event.timestamp = UInt64(time * 1_000_000_000)
        let units = Array("-".utf16)
        event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
        return event
    }

    static func handedOver(at time: TimeInterval) throws -> NSEvent {
        try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: 0x100),
                                      timestamp: time, windowNumber: 0, context: nil, characters: "-",
                                      charactersIgnoringModifiers: "-", isARepeat: false, keyCode: 0x1B))
    }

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
