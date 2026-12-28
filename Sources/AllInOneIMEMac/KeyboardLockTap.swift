import CoreGraphics
import Foundation
import os

public protocol KeyHold: AnyObject {
    func goOn() -> Bool
    func letGo()
}

public final class KeyboardLockTap: KeyHold, @unchecked Sendable {
    private let state = OSAllocatedUnfairLock(initialState: KeyboardLockState())
    private let loopLock = NSLock()
    private var loop: CFRunLoop?
    private var port: CFMachPort?
    private var source: CFRunLoopSource?

    public static func opened() -> KeyboardLockTap? {
        let tap = KeyboardLockTap()
        return tap.open() ? tap : nil
    }

    public func goOn() -> Bool {
        guard let port, CFMachPortIsValid(port) else { return false }
        state.withLock { $0.hold(at: ProcessInfo.processInfo.systemUptime) }
        if !CGEvent.tapIsEnabled(tap: port) { CGEvent.tapEnable(tap: port, enable: true) }
        return CGEvent.tapIsEnabled(tap: port)
    }

    public func letGo() {
        state.withLock { $0.letGo() }
        guard let port else { return }
        CGEvent.tapEnable(tap: port, enable: false)
        CFMachPortInvalidate(port)
        if let loop = loopLock.withLock({ loop }) { CFRunLoopStop(loop) }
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
            let watch = Timer(timeInterval: 1, repeats: true) { [self] _ in watchOver() }
            RunLoop.current.add(watch, forMode: .common)
            CFRunLoopRun()
            watch.invalidate()
        }
        thread.name = "com.allinoneime.keyboard-lock"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    private func watchOver() {
        if port.map(CFMachPortIsValid) != true { CFRunLoopStop(CFRunLoopGetCurrent()) }
        guard state.withLock({ $0.foundHungByCheck() }) else { return }
        fieldLog.fault("keyboard lock: the main thread hangs, ending the app so that its shield goes away")
        abort()
    }

    fileprivate func passes(_ type: CGEventType, _ event: CGEvent) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let port, state.withLock({ $0.holds(at: now) }) { CGEvent.tapEnable(tap: port, enable: true) }
            return true
        }
        guard let key = KeyboardLockState.Key(type, event) else { return true }
        return !state.withLock { $0.takes(key, at: now) }
    }
}

private let keyboardLockCallback: CGEventTapCallBack = { _, type, event, info in
    guard let info else { return Unmanaged.passUnretained(event) }
    let tap = Unmanaged<KeyboardLockTap>.fromOpaque(info).takeUnretainedValue()
    return tap.passes(type, event) ? Unmanaged.passUnretained(event) : nil
}
