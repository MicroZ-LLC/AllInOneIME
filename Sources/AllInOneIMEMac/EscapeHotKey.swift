import Carbon.HIToolbox
import Foundation

@MainActor
public protocol EscapeKey: AnyObject {
    func take(_ pressed: @escaping @MainActor () -> Void)
    func letGo()
}

@MainActor
public final class EscapeHotKey: EscapeKey {
    nonisolated private static let signature = OSType(0x4149_4F45)

    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var pressed: (@MainActor () -> Void)?

    public init() {}

    public func take(_ pressed: @escaping @MainActor () -> Void) {
        self.pressed = pressed
        guard hotKey == nil else { return }
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetEventDispatcherTarget(), escapeWasPressed, 1, &kind,
                                            Unmanaged.passUnretained(self).toOpaque(), &handler)
        let registered = RegisterEventHotKey(UInt32(kVK_Escape), 0, EventHotKeyID(signature: Self.signature, id: 1),
                                             GetEventDispatcherTarget(), 0, &hotKey)
        guard installed != noErr || registered != noErr else { return }
        fieldLog.error("Esc can't be taken: \(installed), \(registered)")
        letGo()
    }

    public func letGo() {
        pressed = nil
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
        (hotKey, handler) = (nil, nil)
    }

    fileprivate func wasPressed() { pressed?() }

    nonisolated fileprivate static func isOurs(_ event: EventRef?) -> Bool {
        var told = EventHotKeyID()
        let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                       MemoryLayout<EventHotKeyID>.size, nil, &told)
        return status == noErr && told.signature == signature
    }
}

private func escapeWasPressed(_ next: EventHandlerCallRef?, _ event: EventRef?, _ context: UnsafeMutableRawPointer?) -> OSStatus {
    guard let context, EscapeHotKey.isOurs(event) else { return OSStatus(eventNotHandledErr) }
    let key = Unmanaged<EscapeHotKey>.fromOpaque(context).takeUnretainedValue()
    Task { @MainActor in key.wasPressed() }
    return noErr
}
