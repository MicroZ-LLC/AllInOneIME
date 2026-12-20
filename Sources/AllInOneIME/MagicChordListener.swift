import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import CoreGraphics

@MainActor
final class MagicChordListener {
    private var recorder = MagicChordRecorder(hearsBelow: false)
    private var monitor: Any?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var report: ((MagicChordRecorder.State, Key.ModifierKind?) -> Void)?
    private var lastModifier: Key.ModifierKind?

    var isListening: Bool { monitor != nil }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        Task { @MainActor in
            if KeyGuard.shared.recordingChord { KeyGuard.shared.recordingChord = false }
        }
    }

    func start(report: @escaping (MagicChordRecorder.State, Key.ModifierKind?) -> Void) {
        stop()
        self.report = report
        recorder = MagicChordRecorder(hearsBelow: openTap())
        recorder.start()
        KeyGuard.shared.recordingChord = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) ?? event }
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        closeTap()
        report = nil
        if KeyGuard.shared.recordingChord { KeyGuard.shared.recordingChord = false }
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        let modifiers = MacKeyEvents.modifiers(event.modifierFlags)
        if event.type == .flagsChanged {
            lastModifier = Self.kind(of: modifiers) ?? lastModifier
            recorder.flagsChanged(modifiers)
            publish()
            return event
        }
        let taken = recorder.keyDown(keyCode: event.keyCode, usage: MacKeyboard.usage(event.keyCode), modifiers: modifiers,
                                     characters: event.charactersIgnoringModifiers ?? "", isRepeat: event.isARepeat)
        publish()
        return taken ? nil : event
    }

    private func publish() {
        let state = recorder.state
        guard state != .recording, state != .idle else { return }
        let modifier = lastModifier, report = report
        stop()
        report?(state, modifier)
    }

    fileprivate func heard(keyCode: UInt16, flags: CGEventFlags) {
        var modifiers = Modifiers()
        if flags.contains(.maskShift) { modifiers.insert(.shift) }
        if flags.contains(.maskControl) { modifiers.insert(.control) }
        if flags.contains(.maskAlternate) { modifiers.insert(.option) }
        if flags.contains(.maskCommand) { modifiers.insert(.command) }
        recorder.heardBelow(keyCode: keyCode, usage: MacKeyboard.usage(keyCode), modifiers: modifiers, characters: "")
    }

    private static func kind(of modifiers: Modifiers) -> Key.ModifierKind? {
        if modifiers.contains(.option) { return .option }
        if modifiers.contains(.control) { return .control }
        if modifiers.contains(.command) { return .command }
        if modifiers.contains(.shift) { return .shift }
        return nil
    }

    private func openTap() -> Bool {
        guard CGPreflightListenEventAccess() else { return false }
        let callback: CGEventTapCallBack = { _, type, event, info in
            if type == .keyDown, let info {
                let listener = Unmanaged<MagicChordListener>.fromOpaque(info).takeUnretainedValue()
                let code = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode)), flags = event.flags
                MainActor.assumeIsolated { listener.heard(keyCode: code, flags: flags) }
            }
            return Unmanaged.passUnretained(event)
        }
        let info = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .listenOnly,
                                          eventsOfInterest: CGEventMask(1 << CGEventType.keyDown.rawValue), callback: callback,
                                          userInfo: info) else { return false }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        (self.tap, self.source) = (tap, source)
        return true
    }

    private func closeTap() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        (tap, source) = (nil, nil)
    }
}
