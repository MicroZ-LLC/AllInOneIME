import AppKit
import CoreGraphics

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
    private var silentChecks = 0

    public init() {}

    public mutating func hold(at now: TimeInterval) { (heldUntil, silentChecks) = (now + Self.heldWithoutNews, 0) }

    public mutating func letGo() { (heldUntil, taken) = (nil, []) }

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
        guard let flag = Self.flags[code] else { return true }
        if taken.remove(code) != nil { return true }
        let pressedBeforeTheLock = flags & flag.rawValue == 0
        guard !pressedBeforeTheLock else { return false }
        taken.insert(code)
        return true
    }

    private static let flags: [Int64: CGEventFlags] = [
        54: .maskCommand, 55: .maskCommand, 56: .maskShift, 60: .maskShift, 58: .maskAlternate, 61: .maskAlternate,
        59: .maskControl, 62: .maskControl, 63: .maskSecondaryFn,
    ]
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
