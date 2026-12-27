import AppKit
import Carbon

extension PostedKeys {
    public static let reconnectDelays: [TimeInterval] = [0.2, 1]

    @discardableResult
    public static func reconnectApps(isSelected: () -> Bool, mayPost: () -> Bool, flags: CGEventFlags,
                                     post: (CGEvent) -> Void) -> Bool {
        let anyHeld = flags.rawValue & (Key.held | CGEventFlags.maskSecondaryFn.rawValue) != 0
        guard !anyHeld, isSelected(), mayPost(), let event = eventTypingNothing(flags: flags) else { return false }
        post(event)
        return true
    }

    private static func eventTypingNothing(flags: CGEventFlags) -> CGEvent? {
        let source = CGEventSource(stateID: .hidSystemState)
        let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Shift), keyDown: false)
        event?.type = .flagsChanged
        event?.flags = flags.intersection(.maskAlphaShift)
        event?.setIntegerValueField(.eventSourceUserData, value: marker)
        return event
    }
}
