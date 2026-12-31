import AllInOneIMECore
import AppKit
import EventKit

@MainActor
final class HolidayCalendars: ObservableObject {
    static let shared = HolidayCalendars()

    @Published private(set) var access: HolidayCalendarAccess?
    @Published private(set) var calendars: [HolidayCalendar]?
    private(set) var holidays: CalendarHolidays?

    private let reader: HolidayCalendarReader
    private let config: @MainActor () -> Config
    private let now: @MainActor () -> Date
    private var observers: [NSObjectProtocol] = []
    private var followed: Config?
    private var reading = false
    private var readsAgain = false

    init(reader: HolidayCalendarReader = .live, config: @escaping @MainActor () -> Config = { HolidayCalendars.liveConfig },
         now: @escaping @MainActor () -> Date = { Date() }) {
        (self.reader, self.config, self.now) = (reader, config, now)
    }

    static var liveConfig: Config {
        var config = LiveConfig.current
        if config.readsHolidays, !AutocompleteSwitch.shown(config).on { config.autocomplete = false }
        return config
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

    nonisolated static func configParsed() {
        Task { @MainActor in shared.followConfig() }
    }

    func followConfig() {
        let config = config()
        if let followed, followed.readsHolidays == config.readsHolidays, followed.holidayCalendars == config.holidayCalendars { return }
        refreshIfOn()
    }

    func refreshIfOn() {
        let config = config()
        if config.holidayCalendars != followed?.holidayCalendars { holidays = nil }
        followed = config
        if config.readsHolidays { refresh() } else { forget() }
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
        guard config().readsHolidays, access == .allowed else { return forget() }
        holidays = read.holidays
        if calendars != read.calendars { calendars = read.calendars }
    }

    private func forget() {
        holidays = nil
        if calendars != nil { calendars = nil }
    }
}

extension Config {
    var readsHolidays: Bool { calendarHolidays && autocomplete && cloudAutocompleteAllowed }
}
