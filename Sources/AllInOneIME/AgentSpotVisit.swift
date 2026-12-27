import AllInOneIMEMac
import AppKit
import os

final class AgentSpotVisit: Sendable {
    typealias Press = @Sendable (_ time: TimeInterval, _ clicks: Int) -> Void

    private let use: OSAllocatedUnfairLock<UseAfterClick?>
    private let lastInput: @Sendable () -> (key: TimeInterval, press: TimeInterval)
    @MainActor private var stopWatching: @MainActor @Sendable () -> Void = {}

    @MainActor
    init(_ readers: AgentSpotReaders) {
        let use = OSAllocatedUnfairLock<UseAfterClick?>(
            initialState: UseAfterClick(from: ProcessInfo.processInfo.systemUptime, doubleClick: NSEvent.doubleClickInterval))
        self.use = use
        lastInput = readers.lastInput
        stopWatching = readers.watchPresses { time, clicks in use.withLock { $0?.pressed(at: time, clicks: clicks) } }
    }

    var isOver: Bool {
        let last = lastInput()
        return use.withLock { $0?.isSeen(lastKey: last.key, lastPress: last.press) ?? true }
    }

    @MainActor
    func end() {
        use.withLock { $0 = nil }
        stopWatching()
        stopWatching = {}
    }

    @MainActor
    static func watchPresses(_ note: @escaping Press) -> @MainActor @Sendable () -> Void {
        let presses: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        let elsewhere = NSEvent.addGlobalMonitorForEvents(matching: presses) { note($0.timestamp, $0.clickCount) }
        let here = NSEvent.addLocalMonitorForEvents(matching: presses) {
            note($0.timestamp, $0.clickCount)
            return $0
        }
        let monitors = [elsewhere, here].compactMap(\.self)
        return { monitors.forEach(NSEvent.removeMonitor) }
    }
}
