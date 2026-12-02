import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Testing

/// fn, the voice key on the Mac (`ModifierRoles.mac`), as AppKit hands it to the input method: a modifier change with fn's
/// key code (kVK_Function) and the function flag while it is down, which the session takes as `Key.function` with
/// `.function` among the modifiers; an arrow, which carries the flag too, is no fn held (key-downs never carry it).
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
        // The right ⌘ is a plain ⌘: no voice key.
        let command = MacKeyEvents.modifierChange(try flagsChanged(VirtualKey.rightCommand, .command), now: 1)
        #expect(command.key != ModifierRoles.mac.voiceHold)
        let arrow = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.function, .numericPad],
                                                  timestamp: 1, windowNumber: 0, context: nil, characters: "\u{F702}",
                                                  charactersIgnoringModifiers: "\u{F702}", isARepeat: false, keyCode: VirtualKey.left))
        #expect(!MacKeyEvents.key(arrow).modifiers.contains(.function))
    }
}
