import AppKit
import CoreGraphics
import IOKit.hidsystem

public struct KeyboardLockState: Sendable {
    public enum Key: Sendable, Equatable {
        case down(Int64, repeats: Bool)
        case up(Int64)
        case modifier(Int64, flags: UInt64)
        case special
    }

    public static let heldWithoutNews: TimeInterval = 5
    public static let silentChecksWhenHung = 20

    private var heldUntil: TimeInterval?
    private var taken: Set<Int64> = []
    private var releasesOwed: Set<UInt64> = []
    private var silentChecks = 0

    public init() {}

    public mutating func hold(at now: TimeInterval) { (heldUntil, silentChecks) = (now + Self.heldWithoutNews, 0) }

    public mutating func letGo() { (heldUntil, taken, releasesOwed) = (nil, [], []) }

    public func holds(at now: TimeInterval) -> Bool { heldUntil.map { now < $0 } ?? false }

    public mutating func foundHungByCheck() -> Bool {
        guard heldUntil != nil else { return false }
        silentChecks += 1
        return silentChecks >= Self.silentChecksWhenHung
    }

    public mutating func takes(_ key: Key, at now: TimeInterval) -> Bool {
        guard holds(at: now) else { return false }
        switch key {
        case let .down(code, repeats):
            if !repeats { taken.insert(code) }
            return true
        case let .up(code):
            return taken.remove(code) != nil
        case let .modifier(code, flags):
            return takesModifier(code, flags: flags)
        case .special:
            return true
        }
    }

    private mutating func takesModifier(_ code: Int64, flags: UInt64) -> Bool {
        guard let modifier = Modifier.byKey[code] else { return true }
        if modifier.isDown(in: flags) {
            taken.insert(code)
            return true
        }
        let otherSideIsDown = flags & modifier.flag != 0
        guard taken.remove(code) != nil else {
            if otherSideIsDown { releasesOwed.insert(modifier.flag) }
            return false
        }
        return otherSideIsDown || releasesOwed.remove(modifier.flag) == nil
    }
}

private struct Modifier {
    let flag: UInt64
    let side: UInt64
    let bothSides: UInt64

    func isDown(in flags: UInt64) -> Bool {
        flags & flag != 0 && (flags & bothSides == 0 || flags & side != 0)
    }

    static let byKey: [Int64: Modifier] = {
        var modifiers: [Int64: Modifier] = [63: Modifier(flag: CGEventFlags.maskSecondaryFn.rawValue, side: 0, bothSides: 0)]
        let pairs: [(flag: CGEventFlags, left: (Int64, Int32), right: (Int64, Int32))] = [
            (.maskCommand, (55, NX_DEVICELCMDKEYMASK), (54, NX_DEVICERCMDKEYMASK)),
            (.maskShift, (56, NX_DEVICELSHIFTKEYMASK), (60, NX_DEVICERSHIFTKEYMASK)),
            (.maskAlternate, (58, NX_DEVICELALTKEYMASK), (61, NX_DEVICERALTKEYMASK)),
            (.maskControl, (59, NX_DEVICELCTLKEYMASK), (62, NX_DEVICERCTLKEYMASK)),
        ]
        for pair in pairs {
            for (key, side) in [pair.left, pair.right] {
                modifiers[key] = Modifier(flag: pair.flag.rawValue, side: UInt64(side), bothSides: UInt64(pair.left.1 | pair.right.1))
            }
        }
        return modifiers
    }()
}

extension KeyboardLockState.Key {
    static let systemDefined = UInt32(NSEvent.EventType.systemDefined.rawValue)
    private static let specialKeys: Int16 = 8
    private static let powerKey = 6

    public static let eventMask = [CGEventType.keyDown.rawValue, CGEventType.keyUp.rawValue, CGEventType.flagsChanged.rawValue, systemDefined]
        .reduce(CGEventMask(0)) { $0 | CGEventMask(1) << CGEventMask($1) }

    public init?(_ type: CGEventType, _ event: CGEvent) {
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        switch type {
        case .keyDown: self = .down(code, repeats: event.getIntegerValueField(.keyboardEventAutorepeat) != 0)
        case .keyUp: self = .up(code)
        case .flagsChanged: self = .modifier(code, flags: event.flags.rawValue)
        default:
            guard type.rawValue == Self.systemDefined, let special = NSEvent(cgEvent: event),
                  special.subtype.rawValue == Self.specialKeys, special.data1 >> 16 & 0xFFFF != Self.powerKey else { return nil }
            self = .special
        }
    }
}
