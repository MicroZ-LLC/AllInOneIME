import AllInOneIMECore
import AppKit

@MainActor
final class StartFieldSettle {
    static let interval: TimeInterval = 0.02
    static let quiet: TimeInterval = 0.15
    static let limit: TimeInterval = 1.5

    private static var current: StartFieldSettle?

    private let editor: NSTextView
    private let draftOpen: @MainActor () -> Bool
    private let then: @MainActor () -> Void
    private let start: String
    private var last: String
    private let began = ProcessInfo.processInfo.systemUptime
    private var changed: TimeInterval
    private var escapeAt: TimeInterval?
    private var draftSeen = false
    private var draftEndedAt: TimeInterval?
    private var monitor: Any?

    private init(_ editor: NSTextView, draftOpen: @escaping @MainActor () -> Bool, then: @escaping @MainActor () -> Void) {
        self.editor = editor
        self.draftOpen = draftOpen
        self.then = then
        start = editor.string
        last = start
        changed = began
        draftSeen = draftOpen()
    }

    static func watch(_ editor: NSTextView, draftOpen: @escaping @MainActor () -> Bool, then: @escaping @MainActor () -> Void) {
        cancel()
        let settle = StartFieldSettle(editor, draftOpen: draftOpen, then: then)
        current = settle
        settle.monitor = NSEvent.addLocalMonitorForEvents(matching: .keyUp) { [weak settle] event in
            if event.keyCode == VirtualKey.escape { MainActor.assumeIsolated { settle?.escapeWentThrough() } }
            return event
        }
        settle.lookLater()
    }

    static func cancel() { current?.stop() }

    static func settled(
        start: String, now: String, draftOpen: Bool, sinceChange: TimeInterval, sinceEscape: TimeInterval?,
        sinceDraftEnded: TimeInterval?, elapsed: TimeInterval
    ) -> Bool {
        if elapsed >= limit { return true }
        guard !draftOpen else { return false }
        let signs = [sinceEscape, sinceDraftEnded, now != start ? sinceChange : nil].compactMap { $0 }
        guard !signs.isEmpty else { return false }
        return min(signs.min() ?? 0, sinceChange) >= quiet
    }

    private func escapeWentThrough() {
        escapeAt = ProcessInfo.processInfo.systemUptime
    }

    private func lookLater() {
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.interval) { [self] in look() }
    }

    private func look() {
        guard Self.current === self else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let text = editor.string
        if text != last { (last, changed) = (text, now) }
        let open = draftOpen()
        if open {
            (draftSeen, draftEndedAt) = (true, nil)
        } else if draftSeen, draftEndedAt == nil {
            draftEndedAt = now
        }
        guard
            Self.settled(
                start: start, now: text, draftOpen: open, sinceChange: now - changed,
                sinceEscape: escapeAt.map { now - $0 }, sinceDraftEnded: draftEndedAt.map { now - $0 },
                elapsed: now - began)
        else {
            lookLater()
            return
        }
        stop()
        then()
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if Self.current === self { Self.current = nil }
    }
}
