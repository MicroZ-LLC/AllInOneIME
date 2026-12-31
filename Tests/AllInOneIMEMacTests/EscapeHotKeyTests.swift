import Testing

struct EscapeHotKeyTests {
    private static let child = RuleChild(program: #"""
        import AllInOneIMEMac
        import Carbon.HIToolbox
        import Foundation

        """# + RuleChild.reporting + #"""

        func press(signature: OSType = 0x4149_4F45) -> OSStatus {
            var made: EventRef?
            guard CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, EventAttributes(kEventAttributeNone), &made) == noErr,
                  let event = made else { fatalError("no event") }
            defer { ReleaseEvent(event) }
            var id = EventHotKeyID(signature: signature, id: 1)
            SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), MemoryLayout<EventHotKeyID>.size, &id)
            return SendEventToEventTarget(event, GetEventDispatcherTarget())
        }

        func pump() { RunLoop.main.run(until: Date().addingTimeInterval(0.3)) }

        run(["press": { _ in
            MainActor.assumeIsolated {
                let key = EscapeHotKey()
                var presses = 0
                key.take { presses += 1 }
                expect(press() == noErr, "a press isn't taken")
                pump()
                expect(presses == 1, "told \(presses) times")
                expect(press(signature: 1) != noErr, "another program part's hot key was taken for Esc")
                key.letGo()
                expect(press() != noErr, "Esc is still taken after the panel closed")
                pump()
                expect(presses == 1, "told after it was let go: \(presses)")
            }
        }])
        """#)

    @Test func aPressIsToldUntilTheKeyIsLetGo() throws { try Self.child.holds("press") }
}
