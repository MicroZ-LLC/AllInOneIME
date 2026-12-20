import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Testing

struct VoiceKeyEventsTests {
    func flagsChanged(_ code: UInt16, _ flags: NSEvent.ModifierFlags) throws -> NSEvent {
        try #require(NSEvent.keyEvent(with: .flagsChanged, location: .zero, modifierFlags: flags, timestamp: 1, windowNumber: 0,
                                      context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
                                      keyCode: code))
    }

    @Test func fnsChangesAreTheVoiceKeysAndAnArrowIsNot() throws {
        let down = MacKeyEvents.modifierChange(try flagsChanged(VirtualKey.function, .function), now: 1)
        #expect(down.key == ModifierRoles.mac.voiceHold && down.modifiers == .function)
        let up = MacKeyEvents.modifierChange(try flagsChanged(VirtualKey.function, []), now: 1)
        #expect(up.key == .function && up.modifiers.isEmpty)
        let command = MacKeyEvents.modifierChange(try flagsChanged(VirtualKey.rightCommand, .command), now: 1)
        #expect(command.key != ModifierRoles.mac.voiceHold)
        let arrow = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.function, .numericPad],
                                                  timestamp: 1, windowNumber: 0, context: nil, characters: "\u{F702}",
                                                  charactersIgnoringModifiers: "\u{F702}", isARepeat: false, keyCode: VirtualKey.left))
        #expect(!MacKeyEvents.key(arrow).modifiers.contains(.function))
    }
}
