import AllInOneIMEMac
import Carbon.HIToolbox
import Foundation
import Testing

@MainActor
@Suite(.serialized)
struct EscapeHotKeyTests {
    private func press(signature: OSType = 0x4149_4F45) throws -> OSStatus {
        var made: EventRef?
        #expect(CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, EventAttributes(kEventAttributeNone), &made) == noErr)
        let event = try #require(made)
        defer { ReleaseEvent(event) }
        var id = EventHotKeyID(signature: signature, id: 1)
        #expect(SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                  MemoryLayout<EventHotKeyID>.size, &id) == noErr)
        return SendEventToEventTarget(event, GetEventDispatcherTarget())
    }

    @Test func aPressIsToldUntilTheKeyIsLetGo() async throws {
        let key = EscapeHotKey()
        var presses = 0
        key.take { presses += 1 }
        defer { key.letGo() }
        #expect(try press() == noErr)
        for _ in 0..<500 where presses == 0 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(presses == 1)
        #expect(try press(signature: 1) != noErr, "another program part's hot key was taken for Esc")
        key.letGo()
        #expect(try press() != noErr, "Esc is still taken after the panel closed")
        #expect(presses == 1)
    }
}
