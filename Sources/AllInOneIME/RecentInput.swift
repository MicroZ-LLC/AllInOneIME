import AppKit
import os

final class RecentInput: Sendable {
    enum Kind: Sendable {
        case button, press, wheel, key, move

        fileprivate var types: [CGEventType] {
            switch self {
            case .button: [.leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown, .rightMouseUp, .rightMouseDragged,
                           .otherMouseDown, .otherMouseUp, .otherMouseDragged]
            case .press: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
            case .wheel: [.scrollWheel]
            case .key: [.keyDown]
            case .move: [.mouseMoved]
            }
        }
    }

    private struct Record {
        var last: [Kind: TimeInterval] = [:]
        var stays: [(until: TimeInterval, place: CGPoint)] = []
        var missed = 0
        var countersStopped = false
    }

    private static let log = Logger(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "RecentInput")
    static let shared = RecentInput(watchPointer: { on in DispatchQueue.main.async { PointerWatch.set(on) } })
    private static let lag: TimeInterval = 1, slack: TimeInterval = 0.05, missesBeforeStopped = 2

    private let uptime: @Sendable () -> TimeInterval
    private let sinceLast: @Sendable (CGEventType) -> TimeInterval
    private let pointer: @Sendable () -> CGPoint
    private let watchPointer: @Sendable (Bool) -> Void
    private let record = OSAllocatedUnfairLock(uncheckedState: Record())

    init(uptime: @escaping @Sendable () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         sinceLast: @escaping @Sendable (CGEventType) -> TimeInterval = { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) },
         pointer: @escaping @Sendable () -> CGPoint = { NSEvent.mouseLocation },
         watchPointer: @escaping @Sendable (Bool) -> Void) {
        (self.uptime, self.sinceLast, self.pointer, self.watchPointer) = (uptime, sinceLast, pointer, watchPointer)
    }

    func used(_ kinds: [Kind], within seconds: TimeInterval) -> Bool {
        if kinds.contains(where: { $0.types.contains { sinceLast($0) < seconds } }) { return true }
        let now = uptime(), place = kinds.contains(.move) ? pointer() : nil
        return record.withLock { record in
            guard record.countersStopped else { return false }
            if kinds.contains(where: { kind in record.last[kind].map { now - $0 < seconds } ?? false }) { return true }
            guard let place else { return false }
            let stays = record.stays.filter { $0.until >= now - seconds - Self.slack }
            return stays.count > 1 || stays.last.map { $0.place != place } ?? false
        }
    }

    var secondsSinceKey: TimeInterval {
        let counted = sinceLast(.keyDown), now = uptime()
        return record.withLock { record in
            guard record.countersStopped, let last = record.last[.key] else { return counted }
            return min(counted, now - last)
        }
    }

    func last(_ kind: Kind) -> TimeInterval {
        let counted = uptime() - (kind.types.map(sinceLast).min() ?? .infinity)
        return max(counted, record.withLock { $0.last[kind] } ?? counted)
    }

    func wasLastUsed(_ kinds: [Kind], within seconds: TimeInterval) -> Bool {
        let since = uptime() - seconds
        return kinds.contains { last($0) > since }
    }

    func handedOver(_ type: CGEventType, at time: TimeInterval, wasCounted: Bool = true) {
        let now = uptime(), counted = sinceLast(type), place = pointer()
        let turned = record.withLock { record -> Bool? in
            if type == .keyDown { record.last[.key] = max(record.last[.key] ?? time, time) }
            if record.stays.last?.place == place { record.stays.removeLast() }
            record.stays = record.stays.suffix(1) + [(time, place)]
            guard wasCounted else { return nil }
            let stopped = counted > max(now - time, 0) + Self.lag
            record.missed = stopped ? record.missed + 1 : 0
            guard stopped ? record.missed == Self.missesBeforeStopped : record.countersStopped else { return nil }
            record.countersStopped = stopped
            return stopped
        }
        guard let turned else { return }
        Self.log.notice("macOS's times of the last key and click \(turned ? "stand still: the program keeps its own" : "are right again", privacy: .public)")
        watchPointer(turned)
    }

    func seen(_ kind: Kind) {
        let now = uptime()
        record.withLock { $0.last[kind] = now }
    }
}

extension RecentInput {
    func handedOver(_ event: NSEvent, atTap: Bool = false) {
        let isKey = event.type == .keyDown
        handedOver(isKey ? .keyDown : .flagsChanged, at: event.timestamp, wasCounted: !atTap && !(isKey && event.isARepeat))
    }
}

@MainActor
private enum PointerWatch {
    private static var monitors: [Any] = []
    private static let events: NSEvent.EventTypeMask = [
        .leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown, .rightMouseUp, .rightMouseDragged,
        .otherMouseDown, .otherMouseUp, .otherMouseDragged, .scrollWheel,
    ]

    static func set(_ on: Bool) {
        guard on == monitors.isEmpty else { return }
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        guard on else { return }
        let note = { (event: NSEvent) in
            RecentInput.shared.seen(event.type == .scrollWheel ? .wheel : .button)
            if [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(event.type) { RecentInput.shared.seen(.press) }
        }
        let made: [Any?] = [
            NSEvent.addGlobalMonitorForEvents(matching: events, handler: note),
            NSEvent.addLocalMonitorForEvents(matching: events) { note($0); return $0 },
        ]
        monitors = made.compactMap(\.self)
    }
}
