import Carbon.HIToolbox
import Foundation
import IOKit
import IOKit.hidsystem

enum CapsLockKey {
    static let keyCode = UInt16(kVK_CapsLock)

    @MainActor
    static func keepOff() {
        setLock(false)
        keeping?.invalidate()
        let started = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: checkEvery, repeats: true) { timer in
            MainActor.assumeIsolated {
                if isOn() {
                    AllInOneIMEInputController.capsLockCopies.lockSeenOn(at: ProcessInfo.processInfo.systemUptime)
                    log.notice("Caps Lock: on again after it was turned off, turned off again")
                    setLock(false)
                }
                if ProcessInfo.processInfo.systemUptime - started > keptOff {
                    timer.invalidate()
                    if keeping === timer { keeping = nil }
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        keeping = timer
    }

    static let keptOff: TimeInterval = 1
    static let checkEvery: TimeInterval = 0.015
    @MainActor private static var keeping: Timer?

    static func isOn() -> Bool {
        withConnection { connect in
            var on = false
            return IOHIDGetModifierLockState(connect, Int32(kIOHIDCapsLockState), &on) == KERN_SUCCESS && on
        } ?? false
    }

    private static func withConnection<T>(_ body: (io_connect_t) -> T) -> T? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(kIOHIDSystemClass))
        guard service != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(service) }
        var connect: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &connect) == KERN_SUCCESS else { return nil }
        defer { IOServiceClose(connect) }
        return body(connect)
    }

    static func setLock(_ on: Bool) {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(kIOHIDSystemClass))
        guard service != IO_OBJECT_NULL else {
            log.error("Caps Lock: no IOHIDSystem service, its lock left as it is")
            return
        }
        defer { IOObjectRelease(service) }
        var connect: io_connect_t = 0
        let opened = IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &connect)
        guard opened == KERN_SUCCESS else {
            log.error("Caps Lock: IOHIDSystem not opened (\(opened, privacy: .public)), its lock left as it is")
            return
        }
        defer { IOServiceClose(connect) }
        let set = IOHIDSetModifierLockState(connect, Int32(kIOHIDCapsLockState), on)
        if set != KERN_SUCCESS {
            log.error("Caps Lock: its lock not turned \(on ? "on" : "off", privacy: .public) (\(set, privacy: .public))")
        }
    }
}
