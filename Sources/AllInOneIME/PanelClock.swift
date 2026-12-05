import Combine
import Foundation

// The menu bar panel's clock, for its right column (`ClockColumn`): the time read on the minute, only while the panel is
// down and seen (`FloatingPanel` starts and stops it). Nothing here needs a permission, an entitlement or a setting;
// nothing is written anywhere and nothing leaves the Mac.

/// A started timer: what stops it (`Timer` is one; tests pass their own).
protocol PanelTimer: AnyObject {
    func invalidate()
}

extension Timer: PanelTimer {}

/// Starts a repeating timer: `fire` after `first` seconds, then every `every` seconds, until it's invalidated.
typealias PanelSchedule = @MainActor (_ first: TimeInterval, _ every: TimeInterval, _ fire: @escaping @MainActor () -> Void)
    -> any PanelTimer

enum PanelTimers {
    /// On the main run loop, in its common modes: it goes on while a scroll in the panel tracks.
    @MainActor
    static func mainRunLoop(first: TimeInterval, every: TimeInterval, fire: @escaping @MainActor () -> Void) -> any PanelTimer {
        let timer = Timer(fire: Date().addingTimeInterval(first), interval: every, repeats: true) { _ in
            MainActor.assumeIsolated { fire() }
        }
        timer.tolerance = min(every / 10, 0.5)
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}

/// The panel's clock: the time now, read again on each new minute between `start` and `stop`. Each next read is timed
/// from the wall clock (the next minute boundary of the time now, not a minute after the last), and the time is read
/// again at once when the Mac's clock is set or the day changes (`NSSystemClockDidChange`, `NSCalendarDayChanged`):
/// the clock set back never shows a minute late.
@MainActor
final class PanelClock: ObservableObject {
    @Published private(set) var date: Date

    private let now: @MainActor () -> Date
    private let schedule: PanelSchedule
    private var timer: (any PanelTimer)?
    /// The time changes it listens to, between `start` and `stop`.
    private var observers: [NSObjectProtocol] = []

    /// Whether its timer is on (between `start` and `stop`).
    var isRunning: Bool { timer != nil }

    init(now: @escaping @MainActor () -> Date = Date.init, schedule: @escaping PanelSchedule = PanelTimers.mainRunLoop) {
        self.now = now
        self.schedule = schedule
        date = now()
    }

    /// The time now, then one timer at the next whole minute (each read schedules the next), and the time changes
    /// listened to. Started already: only the time now.
    func start() {
        refresh()
        guard timer == nil else { return }
        scheduleNextMinute()
        let center = NotificationCenter.default
        for name in [Notification.Name.NSSystemClockDidChange, .NSCalendarDayChanged] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.readAgain() }
            })
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }

    /// A new minute, the Mac's clock set, or a new day: the time now, and the next minute from it.
    private func readAgain() {
        guard isRunning else { return }
        refresh()
        scheduleNextMinute()
    }

    /// The one timer, at the next whole minute after the time read last. Each time it fires it reads the time and is
    /// made anew from it: a clock set back without a word is on time again by its next minute.
    private func scheduleNextMinute() {
        timer?.invalidate()
        timer = schedule(Self.untilNextMinute(from: date), 60) { [weak self] in self?.readAgain() }
    }

    /// Reads the time again.
    func refresh() {
        date = now()
    }

    /// Seconds from `date` to the next whole minute (a whole minute: 60). Minutes start at the same instants in every
    /// time zone of today's.
    nonisolated static func untilNextMinute(from date: Date) -> TimeInterval {
        let seconds = date.timeIntervalSinceReferenceDate
        return (seconds / 60).rounded(.down) * 60 + 60 - seconds
    }
}
