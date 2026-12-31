import AllInOneIMECore
import EventKit

enum HolidayCalendarAccess: Equatable, Sendable {
    case allowed, notDetermined, denied

    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")

    static var current: HolidayCalendarAccess {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: return .allowed
        case .notDetermined: return .notDetermined
        default: return .denied
        }
    }
}

struct HolidayCalendarReading: Sendable {
    var access: HolidayCalendarAccess
    var calendars: [HolidayCalendar] = []
    var holidays: CalendarHolidays?
}

struct HolidayCalendarReader: Sendable {
    var ask: @Sendable () async -> Bool
    var read: @Sendable (_ config: @escaping @Sendable () -> Config, _ now: Date) async -> HolidayCalendarReading

    static let live = HolidayCalendarReader(ask: ask, read: read)

    private static let queue = DispatchQueue(label: "AllInOneIME.holidays", qos: .utility)
    nonisolated(unsafe) private static var store: EKEventStore?
    private static let daysRead = -370...730

    private static func currentStore() -> EKEventStore {
        if let store { return store }
        let made = EKEventStore()
        store = made
        return made
    }

    @Sendable private static func ask() async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async {
                currentStore().requestFullAccessToEvents { granted, _ in
                    queue.async {
                        store = nil
                        continuation.resume(returning: granted)
                    }
                }
            }
        }
    }

    @Sendable private static func read(_ config: @escaping @Sendable () -> Config, now: Date) async -> HolidayCalendarReading {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: reading(config, now: now)) }
        }
    }

    private static func reading(_ config: () -> Config, now: Date) -> HolidayCalendarReading {
        let access = HolidayCalendarAccess.current
        guard access == .allowed, config().readsHolidays else { return HolidayCalendarReading(access: access) }
        let store = currentStore()
        let subscribed = store.calendars(for: .event).filter { $0.isSubscribed || $0.type == .subscription }
        return HolidayCalendarReading(config(), subscribed: subscribed.map(HolidayCalendar.init)) { read in
            let ids = Set(read.map(\.id))
            return entries(of: subscribed.filter { ids.contains($0.calendarIdentifier) }, in: store, now: now)
        }
    }

    private static func entries(of calendars: [EKCalendar], in store: EKEventStore, now: Date) -> [CalendarHolidays.Entry] {
        let (day, timeZone) = (TimeInterval(86400), TimeZone.current)
        let (first, last) = (now + TimeInterval(daysRead.lowerBound) * day, now + TimeInterval(daysRead.upperBound) * day)
        return store.events(matching: store.predicateForEvents(withStart: first, end: last, calendars: calendars)).compactMap { event in
            guard event.isAllDay, let start = event.startDate, let end = event.endDate, let title = event.title, let calendar = event.calendar
            else { return nil }
            return CalendarHolidays.Entry(calendar: calendar.calendarIdentifier, title: title, from: start, through: max(start, end - 1),
                                          timeZone: timeZone)
        }
    }
}

extension HolidayCalendarReading {
    init(_ config: Config, subscribed: [HolidayCalendar], entries: ([HolidayCalendar]) -> [CalendarHolidays.Entry]) {
        let read = subscribed.filter(config.readsHolidays(from:))
        self.init(access: .allowed, calendars: subscribed.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending },
                  holidays: read.isEmpty ? nil : CalendarHolidays(entries(read)))
    }
}

private extension HolidayCalendar {
    init(_ calendar: EKCalendar) { self.init(id: calendar.calendarIdentifier, title: calendar.title) }
}
