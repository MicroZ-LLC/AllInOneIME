import AllInOneIMECore
import AppKit
import EventKit

@MainActor
final class HolidayCalendars: ObservableObject {
    static let shared = HolidayCalendars()

    @Published private(set) var access = HolidayCalendarAccess.notDetermined
    @Published private(set) var calendars: [HolidayCalendar] = []
    private(set) var holidays: CalendarHolidays?

    private let reader: HolidayCalendarReader
    private let config: @MainActor () -> Config
    private let now: @MainActor () -> Date
    private var observers: [NSObjectProtocol] = []
    private var reading = false
    private var readsAgain = false

    init(reader: HolidayCalendarReader = .live, config: @escaping @MainActor () -> Config = { LiveConfig.current },
         now: @escaping @MainActor () -> Date = { Date() }) {
        (self.reader, self.config, self.now) = (reader, config, now)
    }

    func follow() {
        guard observers.isEmpty else { return }
        observers = [Notification.Name.EKEventStoreChanged, .NSCalendarDayChanged, .NSSystemTimeZoneDidChange].map { changed in
            NotificationCenter.default.addObserver(forName: changed, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { HolidayCalendars.shared.refreshIfOn() }
            }
        }
        refreshIfOn()
    }

    func refreshIfOn() {
        if config().calendarHolidays { refresh() } else { (holidays, calendars) = (nil, []) }
    }

    func refresh() {
        guard !reading else { return readsAgain = true }
        reading = true
        Task {
            repeat {
                readsAgain = false
                take(await reader.read(config(), now()))
            } while readsAgain
            reading = false
        }
    }

    func ask() async -> Bool {
        let allowed = await reader.ask()
        access = allowed ? .allowed : .denied
        return allowed
    }

    private func take(_ read: HolidayCalendarReading) {
        guard !readsAgain else { return }
        access = read.access
        guard config().calendarHolidays else { return (holidays, calendars) = (nil, []) }
        holidays = read.holidays
        if calendars != read.calendars { calendars = read.calendars }
    }
}
