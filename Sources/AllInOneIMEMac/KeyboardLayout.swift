import Carbon
import AllInOneIMECore
import Foundation

public struct KeyboardLayout: KeyTranslator, @unchecked Sendable {
    public let id: String
    private let data: CFData

    public init?(source: TISInputSource) {
        guard let idPointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceID),
              let dataPointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        id = Unmanaged<CFString>.fromOpaque(idPointer).takeUnretainedValue() as String
        data = Unmanaged<CFData>.fromOpaque(dataPointer).takeUnretainedValue()
    }

    public init?(id: String) {
        for copy in [TISCopyCurrentKeyboardLayoutInputSource, TISCopyCurrentASCIICapableKeyboardLayoutInputSource] {
            if let source = copy()?.takeRetainedValue(), let layout = KeyboardLayout(source: source), layout.id == id {
                self = layout
                return
            }
        }
        let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
        guard let source = (TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource])?.first
        else { return nil }
        self.init(source: source)
    }

    public static func cached(id: String) -> KeyboardLayout? { Cache.shared.layout(id) }

    public final class Cache: @unchecked Sendable {
        public static let shared = Cache()
        private let lock = NSLock()
        private var found: [String: KeyboardLayout?] = [:]
        private var watching = false
        private var observers: [NSObjectProtocol] = []
        private var look: @Sendable (String) -> KeyboardLayout? = { KeyboardLayout(id: $0) }

        public var lookUp: @Sendable (String) -> KeyboardLayout? {
            get { lock.withLock { look } }
            set { lock.withLock { (look, found) = (newValue, [:]) } }
        }

        public func layout(_ id: String) -> KeyboardLayout? {
            let (kept, look) = lock.withLock { (found[id], self.look) }
            if let kept { return kept }
            watch()
            let layout = look(id)
            lock.withLock { found[id] = .some(layout) }
            return layout
        }

        public func forget() {
            lock.withLock { found = [:] }
        }

        private func watch() {
            guard lock.withLock({ () -> Bool in
                defer { watching = true }
                return !watching
            }) else { return }
            let register = { @Sendable [weak self] in
                let observers = [kTISNotifySelectedKeyboardInputSourceChanged, kTISNotifyEnabledKeyboardInputSourcesChanged].map {
                    DistributedNotificationCenter.default().addObserver(forName: Notification.Name($0 as String), object: nil,
                                                                        queue: nil) { _ in self?.forget() }
                }
                self?.lock.withLock { self?.observers = observers }
            }
            if Thread.isMainThread { register() } else { DispatchQueue.main.async(execute: register) }
        }
    }

    public static func current() -> KeyboardLayout? {
        for copy in [TISCopyCurrentKeyboardLayoutInputSource, TISCopyCurrentASCIICapableKeyboardLayoutInputSource] {
            if let source = copy()?.takeRetainedValue(), let layout = KeyboardLayout(source: source) { return layout }
        }
        return nil
    }

    public func keyCode(typing character: String) -> UInt16? {
        (0..<UInt16(kVK_Space)).first { keyCode in
            var state: UInt32 = 0
            return translate(keyCode, [], state: &state, deadKeys: false) == character
        }
    }

    public func translate(usage: UInt16, _ modifiers: KeyModifiers, state: inout UInt32, deadKeys: Bool) -> String {
        guard let keyCode = MacKeyboard.keyCode(usage: usage) else {
            state = 0
            return ""
        }
        return translate(keyCode, modifiers, state: &state, deadKeys: deadKeys)
    }

    public func translate(_ keyCode: UInt16, _ modifiers: KeyModifiers, state: inout UInt32, deadKeys: Bool = true) -> String {
        var carbon = 0
        if modifiers.contains(.shift) { carbon |= shiftKey }
        if modifiers.contains(.option) { carbon |= optionKey }
        if modifiers.contains(.capsLock) { carbon |= alphaLock }
        if modifiers.contains(.control) { carbon |= controlKey }
        if modifiers.contains(.command) { carbon |= cmdKey }
        var length = 0
        var chars = [UniChar](repeating: 0, count: 8)
        let status = CFDataGetBytePtr(data).withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) { layout in
            UCKeyTranslate(layout, keyCode, UInt16(kUCKeyActionDown), UInt32((carbon >> 8) & 0xFF), UInt32(LMGetKbdType()),
                           deadKeys ? 0 : OptionBits(kUCKeyTranslateNoDeadKeysMask), &state, chars.count, &length, &chars)
        }
        guard status == noErr else {
            state = 0
            return ""
        }
        return String(utf16CodeUnits: chars, count: length)
    }
}

public enum MacKeyboard {
    public static var isISO: Bool { KBGetLayoutType(Int16(LMGetKbdType())) == PhysicalKeyboardLayoutType(kKeyboardISO) }

    public static func usage(_ keyCode: UInt16, iso: Bool = isISO) -> UInt16 {
        MacKeyCodes.usage(iso ? isoSwapped(keyCode) : keyCode)
    }

    public static func keyCode(usage: UInt16, iso: Bool = isISO) -> UInt16? {
        MacKeyCodes.code(usage: usage).map { iso ? isoSwapped($0) : $0 }
    }

    static func isoSwapped(_ keyCode: UInt16) -> UInt16 {
        switch keyCode {
        case 0x0A: return 0x32
        case 0x32: return 0x0A
        default: return keyCode
        }
    }
}
