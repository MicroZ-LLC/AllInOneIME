import AllInOneIMECore
import AppKit
import EventKit
import os

@MainActor
final class HolidayCalendars: ObservableObject {
    static let shared = HolidayCalendars()

    @Published private(set) var access: HolidayCalendarAccess?
    @Published private(set) var calendars: [HolidayCalendar]?
    private(set) var holidays: CalendarHolidays?

    private let reader: HolidayCalendarReader
    private let config: @MainActor () -> Config?
    private let now: @MainActor () -> Date
    private var observers: [NSObjectProtocol] = []
    private let following = OSAllocatedUnfairLock<Config?>(initialState: nil)
    private var followed: Config? { following.withLock { $0 } }
    private var readAt: Date?
    private var reading = false
    private var readsAgain = false

    init(reader: HolidayCalendarReader = .live, config: @escaping @MainActor () -> Config? = HolidayCalendars.settled,
         now: @escaping @MainActor () -> Date = { Date() }) {
        (self.reader, self.config, self.now) = (reader, config, now)
    }

    static func settled() -> Config? {
        let latest = LiveConfig.latest
        return latest.settled ? whileOn(latest.config ?? .default) : nil
    }

    static func whileOn(_ config: Config) -> Config {
        var config = config
        if !config.readsHolidays || !AutocompleteSwitch.shown(config).on { config.calendarHolidays = false }
        return config
    }

    func start() {
        guard observers.isEmpty else { return }
        observers = [Notification.Name.EKEventStoreChanged, .NSSystemTimeZoneDidChange].map { changed in
            NotificationCenter.default.addObserver(forName: changed, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { HolidayCalendars.shared.calendarsChanged() }
            }
        }
        followConfig()
    }

    nonisolated static func configParsed() {
        Task { @MainActor in shared.followConfig() }
    }

    func followConfig() {
        if let config = config() { follow(config) }
    }

    func follow(_ config: Config) {
        let before = followed
        following.withLock { $0 = config }
        if let before, before.readsHolidays == config.readsHolidays, before.holidayCalendars == config.holidayCalendars { return }
        holidays = nil
        if config.readsHolidays { refresh() } else { forget() }
    }

    func holidaysToAnswerWith() -> CalendarHolidays? {
        if !reading, let readAt, abs(now().timeIntervalSince(readAt)) >= 86400 { refreshIfOn() }
        return holidays
    }

    func calendarsChanged() {
        holidays = nil
        refreshIfOn()
    }

    func refreshIfOn() {
        guard let followed, followed.readsHolidays else { return }
        let config = Self.whileOn(followed)
        if config.readsHolidays { refresh() } else { follow(config) }
    }

    func refresh() {
        guard !reading else { return readsAgain = true }
        reading = true
        Task {
            repeat {
                readsAgain = false
                take(await reader.read({ [following] in following.withLock { $0 } ?? .default }, now()))
            } while readsAgain
            reading = false
        }
    }

    func ask() async -> Bool {
        let allowed = await reader.ask()
        access = allowed ? .allowed : .denied
        if allowed { refreshIfOn() }
        return allowed
    }

    private func take(_ read: HolidayCalendarReading) {
        guard !readsAgain else { return }
        readAt = now()
        access = read.access
        guard followed?.readsHolidays == true, access == .allowed else { return forget() }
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
