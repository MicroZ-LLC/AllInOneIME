import AppKit

public struct PostedKeys: Sendable {
    public static let marker: Int64 = 0x4149_4F49

    public static let window: TimeInterval = 2

    static let earlier: TimeInterval = 0.01

    public struct Key: Equatable, Sendable {
        public var keyCode: UInt16
        public var modifiers: UInt64
        public var timestamp: TimeInterval

        public init(keyCode: UInt16, modifiers: UInt64, timestamp: TimeInterval = 0) {
            self.keyCode = keyCode
            self.modifiers = modifiers & Self.held
            self.timestamp = timestamp
        }

        public init(_ event: NSEvent) {
            self.init(keyCode: event.keyCode, modifiers: UInt64(event.modifierFlags.rawValue), timestamp: event.timestamp)
        }

        public static let held = CGEventFlags([.maskShift, .maskControl, .maskAlternate, .maskCommand]).rawValue
    }

    public static func isMarked(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.eventSourceUserData) == marker
    }

    private struct Posted: Sendable {
        var keyCode: UInt16
        var modifiers: UInt64
        var at: TimeInterval
        var seenAtTap = false
        var time: TimeInterval = 0
        var handedOver = false

        func isLike(_ key: Key) -> Bool { keyCode == key.keyCode && modifiers == key.modifiers }
    }

    private var posted: [Posted] = []

    public init() {}

    public mutating func posting(keyCode: UInt16, modifiers: UInt64, now: TimeInterval) {
        forget(now)
        posted.append(Posted(keyCode: keyCode, modifiers: modifiers & Key.held, at: now))
    }

    public mutating func atTap(_ key: Key, marked: Bool, now: TimeInterval) -> Bool {
        guard marked else { return false }
        forget(now)
        if let index = posted.firstIndex(where: { !$0.seenAtTap && $0.isLike(key) }) {
            posted[index].seenAtTap = true
            if !posted[index].handedOver || posted[index].time == 0 { posted[index].time = key.timestamp }
        } else {
            posted.append(Posted(keyCode: key.keyCode, modifiers: key.modifiers, at: now, seenAtTap: true, time: key.timestamp))
        }
        return true
    }

    public mutating func handedOver(_ key: Key, marked: Bool, now: TimeInterval) -> Bool {
        forget(now)
        if let index = posted.firstIndex(where: { $0.isLike(key) && $0.time != 0 && $0.time == key.timestamp }) {
            posted[index].handedOver = true
            return true
        }
        if let index = posted.firstIndex(where: { posted in
            posted.isLike(key) && !posted.handedOver && (key.timestamp == 0 || key.timestamp >= posted.at - Self.earlier)
        }) {
            posted[index].handedOver = true
            if key.timestamp != 0 { posted[index].time = key.timestamp }
            return true
        }
        return marked
    }

    private mutating func forget(_ now: TimeInterval) {
        posted.removeAll { $0.at > now || now - $0.at > Self.window }
    }
}
