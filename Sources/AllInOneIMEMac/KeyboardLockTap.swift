import CoreGraphics
import Foundation
import os

public protocol KeyHold: AnyObject {
    func goOn() -> Bool
    func letGo() -> Bool
}

public final class KeyboardLockTap: KeyHold, @unchecked Sendable {
    private let state = OSAllocatedUnfairLock(initialState: KeyboardLockState(
        capsLockIsOn: CGEventSource.flagsState(.combinedSessionState).contains(.maskAlphaShift)))
    private let loopLock = NSLock()
    private var loop: CFRunLoop?
    private var port: CFMachPort?
    private var source: CFRunLoopSource?

    public static func opened() -> KeyboardLockTap? {
        let tap = KeyboardLockTap()
        return tap.open() ? tap : nil
    }

    public func goOn() -> Bool {
        guard let port, CFMachPortIsValid(port), CGEvent.tapIsEnabled(tap: port) else {
            fieldLog.notice("keyboard lock: macOS turned the tap off")
            return false
        }
        let inTime = state.withLock { $0.hold(at: ProcessInfo.processInfo.systemUptime) }
        if !inTime { fieldLog.notice("keyboard lock: the main thread was silent for too long") }
        return inTime
    }

    @discardableResult
    public func letGo() -> Bool {
        let heldInTime = state.withLock { state in
            defer { state.letGo() }
            return state.holds(at: ProcessInfo.processInfo.systemUptime)
        }
        guard let port else { return false }
        let heldToTheEnd = heldInTime && CGEvent.tapIsEnabled(tap: port)
        CGEvent.tapEnable(tap: port, enable: false)
        CFMachPortInvalidate(port)
        if let loop = loopLock.withLock({ loop }) { CFRunLoopStop(loop) }
        return heldToTheEnd
    }

    private func open() -> Bool {
        let info = Unmanaged.passUnretained(self).toOpaque()
        func tap(at place: CGEventTapLocation) -> CFMachPort? {
            CGEvent.tapCreate(tap: place, place: .headInsertEventTap, options: .defaultTap,
                              eventsOfInterest: KeyboardLockState.Key.eventMask, callback: keyboardLockCallback, userInfo: info)
        }
        guard let made = tap(at: .cghidEventTap) ?? tap(at: .cgSessionEventTap),
              let source = CFMachPortCreateRunLoopSource(nil, made, 0) else { return false }
        (port, self.source) = (made, source)
        startThread()
        guard goOn() else {
            letGo()
            return false
        }
        return true
    }

    private func startThread() {
        let thread = Thread { [self] in
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            loopLock.withLock { loop = CFRunLoopGetCurrent() }
            CFRunLoopRun()
        }
        thread.name = "com.allinoneime.keyboard-lock"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    fileprivate func passes(_ type: CGEventType, _ event: CGEvent) -> Bool {
        guard type != .tapDisabledByTimeout, type != .tapDisabledByUserInput, let key = KeyboardLockState.Key(type, event) else { return true }
        let now = ProcessInfo.processInfo.systemUptime, flags = event.flags.rawValue
        let (taken, shown) = state.withLock { ($0.takes(key, at: now), $0.flagsBeforeTheLock(flags, at: now)) }
        if !taken, shown != flags { event.flags = CGEventFlags(rawValue: shown) }
        return !taken
    }
}

private let keyboardLockCallback: CGEventTapCallBack = { _, type, event, info in
    guard let info else { return Unmanaged.passUnretained(event) }
    let tap = Unmanaged<KeyboardLockTap>.fromOpaque(info).takeUnretainedValue()
    return tap.passes(type, event) ? Unmanaged.passUnretained(event) : nil
}
