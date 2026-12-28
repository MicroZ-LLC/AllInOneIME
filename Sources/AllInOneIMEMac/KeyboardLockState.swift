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

    public static let heldWithoutNews: TimeInterval = 5

    private var heldUntil: TimeInterval?
    private var taken: Set<Button> = []

    public init() {}

    public mutating func hold(at now: TimeInterval) -> Bool {
        let ranOut = heldUntil.map { now >= $0 } ?? false
        guard !ranOut else { return false }
        heldUntil = now + Self.heldWithoutNews
        return true
    }

    public mutating func letGo() { (heldUntil, taken) = (nil, []) }

    public mutating func forgetKeys() { taken = [] }

    public func holds(at now: TimeInterval) -> Bool { heldUntil.map { now < $0 } ?? false }

    public mutating func takes(_ key: Key, at now: TimeInterval) -> Bool {
        guard holds(at: now) else { return false }
        switch key {
        case let .down(button, repeats):
            if !repeats { taken.insert(button) }
            return true
        case let .up(button):
            return taken.remove(button) != nil
        case .modifier(Self.globe, let flags):
            let isDown = flags & CGEventFlags.maskSecondaryFn.rawValue != 0
            return takes(isDown ? .down(.key(Self.globe), repeats: false) : .up(.key(Self.globe)), at: now)
        case let .modifier(code, flags):
            return SidedModifier.byKey[code]?.isPressed(in: flags) ?? true
        }
    }

    private static let globe: Int64 = 63
}

private struct SidedModifier {
    let flag: UInt64
    let side: UInt64
    let bothSides: UInt64

    func isPressed(in flags: UInt64) -> Bool {
        flags & flag != 0 && (flags & bothSides == 0 || flags & side != 0)
    }

    static let byKey: [Int64: SidedModifier] = {
        var modifiers: [Int64: SidedModifier] = [:]
        let pairs: [(flag: CGEventFlags, left: (Int64, Int32), right: (Int64, Int32))] = [
            (.maskCommand, (55, NX_DEVICELCMDKEYMASK), (54, NX_DEVICERCMDKEYMASK)),
            (.maskShift, (56, NX_DEVICELSHIFTKEYMASK), (60, NX_DEVICERSHIFTKEYMASK)),
            (.maskAlternate, (58, NX_DEVICELALTKEYMASK), (61, NX_DEVICERALTKEYMASK)),
            (.maskControl, (59, NX_DEVICELCTLKEYMASK), (62, NX_DEVICERCTLKEYMASK)),
        ]
        for pair in pairs {
            for (key, side) in [pair.left, pair.right] {
                modifiers[key] = SidedModifier(flag: pair.flag.rawValue, side: UInt64(side), bothSides: UInt64(pair.left.1 | pair.right.1))
            }
        }
        return modifiers
    }()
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
