import AppKit
import CoreGraphics
import IOKit.hidsystem

public struct KeyboardLockState: Sendable {
    public enum Button: Sendable, Hashable {
        case key(Int64)
        case special(Int)
    }

    public enum Key: Sendable, Equatable {
        case down(Button, repeats: Bool)
        case up(Button)
        case modifier(Int64, flags: UInt64)
    }

    public static let heldWithoutNews = HangWatch.patience + 3 * HangWatch.checkEvery

    private var heldUntil: TimeInterval?
    private var taken: [Button: Int] = [:]
    private var heldFromBefore: Set<Button>
    private let capsLockWasOn: Bool

    public init(capsLockIsOn: Bool, keysDown: Set<Int64>) {
        capsLockWasOn = capsLockIsOn
        heldFromBefore = Set(keysDown.map(Button.key))
    }

    public mutating func hold(at now: TimeInterval) -> Bool {
        let ranOut = heldUntil.map { now >= $0 } ?? false
        guard !ranOut else { return false }
        heldUntil = now + Self.heldWithoutNews
        return true
    }

    public mutating func letGo() { (heldUntil, taken, heldFromBefore) = (nil, [:], []) }

    public func holds(at now: TimeInterval) -> Bool { heldUntil.map { now < $0 } ?? false }

    public mutating func takes(_ key: Key, at now: TimeInterval) -> Bool {
        guard holds(at: now) else { return false }
        switch key {
        case let .down(button, repeats):
            if !repeats {
                taken[button, default: 0] += 1
            } else if taken[button] == nil {
                heldFromBefore.insert(button)
            }
            return true
        case let .up(button):
            guard heldFromBefore.remove(button) == nil, let presses = taken[button] else { return false }
            taken[button] = presses > 1 ? presses - 1 : nil
            return true
        case let .modifier(code, flags):
            guard let modifier = Modifier.byKey[code] else { return true }
            guard modifier.isPressed(in: flags) else { return takes(.up(.key(code)), at: now) }
            taken[.key(code)] = 1
            return true
        }
    }

    public func flagsBeforeTheLock(_ flags: UInt64, at now: TimeInterval) -> UInt64 {
        guard holds(at: now) else { return flags }
        let capsLock = CGEventFlags.maskAlphaShift.rawValue
        let flags = capsLockWasOn ? flags | capsLock : flags & ~capsLock
        return Modifier.byKey.reduce(flags) { flags, entry in
            let key = Button.key(entry.key)
            return taken[key] != nil && !heldFromBefore.contains(key) ? entry.value.lifted(from: flags) : flags
        }
    }
}

private struct Modifier {
    let flag: UInt64
    let side: UInt64
    let otherSide: UInt64

    func isPressed(in flags: UInt64) -> Bool {
        flags & flag != 0 && (flags & (side | otherSide) == 0 || flags & side != 0)
    }

    func lifted(from flags: UInt64) -> UInt64 {
        flags & otherSide != 0 ? flags & ~side : flags & ~(side | flag)
    }

    static let byKey: [Int64: Modifier] = [
        55: Modifier(.maskCommand, NX_DEVICELCMDKEYMASK, NX_DEVICERCMDKEYMASK), 54: Modifier(.maskCommand, NX_DEVICERCMDKEYMASK, NX_DEVICELCMDKEYMASK),
        56: Modifier(.maskShift, NX_DEVICELSHIFTKEYMASK, NX_DEVICERSHIFTKEYMASK), 60: Modifier(.maskShift, NX_DEVICERSHIFTKEYMASK, NX_DEVICELSHIFTKEYMASK),
        58: Modifier(.maskAlternate, NX_DEVICELALTKEYMASK, NX_DEVICERALTKEYMASK), 61: Modifier(.maskAlternate, NX_DEVICERALTKEYMASK, NX_DEVICELALTKEYMASK),
        59: Modifier(.maskControl, NX_DEVICELCTLKEYMASK, NX_DEVICERCTLKEYMASK), 62: Modifier(.maskControl, NX_DEVICERCTLKEYMASK, NX_DEVICELCTLKEYMASK),
        63: Modifier(.maskSecondaryFn, 0, 0),
    ]

    private init(_ flag: CGEventFlags, _ side: Int32, _ otherSide: Int32) {
        (self.flag, self.side, self.otherSide) = (flag.rawValue, UInt64(side), UInt64(otherSide))
    }
}

extension KeyboardLockState.Key {
    static let systemDefined = UInt32(NSEvent.EventType.systemDefined.rawValue)
    private static let specialKeys: Int16 = 8
    private static let powerKey = 6
    private static let released = 0xB

    public static let eventMask = [CGEventType.keyDown.rawValue, CGEventType.keyUp.rawValue, CGEventType.flagsChanged.rawValue, systemDefined]
        .reduce(CGEventMask(0)) { $0 | CGEventMask(1) << CGEventMask($1) }

    public init?(_ type: CGEventType, _ event: CGEvent) {
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        switch type {
        case .keyDown: self = .down(.key(code), repeats: event.getIntegerValueField(.keyboardEventAutorepeat) != 0)
        case .keyUp: self = .up(.key(code))
        case .flagsChanged: self = .modifier(code, flags: event.flags.rawValue)
        default:
            guard type.rawValue == Self.systemDefined, let special = NSEvent(cgEvent: event),
                  special.subtype.rawValue == Self.specialKeys else { return nil }
            let button = special.data1 >> 16 & 0xFFFF, isReleased = special.data1 >> 8 & 0xFF == Self.released
            guard button != Self.powerKey else { return nil }
            self = isReleased ? .up(.special(button)) : .down(.special(button), repeats: special.data1 & 1 != 0)
        }
    }
}
