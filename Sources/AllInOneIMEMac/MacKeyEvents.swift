import AllInOneIMECore
import AppKit
import Carbon.HIToolbox

public enum MacKeyEvents {
    public static func key(_ event: NSEvent) -> KeyEvent {
        KeyEvent(
            keyCode: event.keyCode, usage: MacKeyboard.usage(event.keyCode), characters: event.characters ?? "",
            charactersIgnoringModifiers: event.charactersIgnoringModifiers ?? "",
            modifiers: modifiers(event.modifierFlags), isRepeat: event.isARepeat)
    }

    public static func echoKey(_ event: NSEvent) -> KeyEchoes.Key {
        KeyEchoes.Key(
            keyCode: event.keyCode, characters: event.characters ?? "", modifiers: event.modifierFlags.rawValue,
            isRepeat: event.isARepeat, timestamp: event.timestamp)
    }

    public static func modifierChange(_ event: NSEvent, now: TimeInterval) -> ModifierChange {
        var modifiers = flagsChangedModifiers(event.modifierFlags)
        if event.modifierFlags.contains(.function) { modifiers.insert(.function) }
        return ModifierChange(
            key: MacKeyCodes.key(event.keyCode), modifiers: modifiers, timestamp: event.timestamp,
            late: max(now - event.timestamp, 0))
    }

    public static func modifiers(_ flags: NSEvent.ModifierFlags) -> KeyModifiers {
        var result: KeyModifiers = []
        if flags.contains(.shift) { result.insert(.shift) }
        if flags.contains(.control) { result.insert(.control) }
        if flags.contains(.option) { result.insert(.option) }
        if flags.contains(.command) { result.insert(.command) }
        if flags.contains(.capsLock) { result.insert(.capsLock) }
        return result
    }

    public static let leftOptionBit: UInt = 0x20, rightOptionBit: UInt = 0x40
    public static let leftCommandBit: UInt = 0x08, rightCommandBit: UInt = 0x10
    public static let sideBits: [(bit: UInt, side: KeyModifiers)] = [
        (0x01, .leftControl), (0x02, .leftShift), (0x04, .rightShift), (leftCommandBit, .leftCommand), (rightCommandBit, .rightCommand),
        (leftOptionBit, .leftOption), (rightOptionBit, .rightOption), (0x2000, .rightControl),
    ]

    public static func flagsChangedModifiers(_ flags: NSEvent.ModifierFlags) -> KeyModifiers {
        var result = modifiers(flags)
        for (bit, side) in sideBits where flags.rawValue & bit != 0 { result.insert(side) }
        return result
    }

    public enum Copy: Sendable {
        case echo
        case capsLock
    }

    public static func copy(
        _ event: NSEvent, now: TimeInterval, echoes: inout ModifierEchoes, capsLock: inout CapsLockCopies,
        lockOn: () -> Bool
    ) -> Copy? {
        if echoes.isEcho(keyCode: event.keyCode, flags: event.modifierFlags.rawValue, timestamp: event.timestamp, now: now) {
            return .echo
        }
        guard event.keyCode == UInt16(kVK_CapsLock),
            capsLock.isCopy(
                saysOn: event.modifierFlags.contains(.capsLock), lockOn: lockOn(), timestamp: event.timestamp,
                now: now)
        else { return nil }
        return .capsLock
    }
}
