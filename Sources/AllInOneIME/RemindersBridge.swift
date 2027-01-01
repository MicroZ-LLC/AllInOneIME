import AllInOneIMECore
import AppKit
import EventKit

enum RemindersBridge {
    static let listName = "AllInOneIME"

    struct Reminder: Equatable, Sendable {
        let id: String
        let title: String
        let due: DateComponents?
        let hasTime: Bool
        let overdue: Bool
    }

    enum RemindersError: Error, Equatable {
        case notPermitted
        case noAccount
        case notFound
        case failed(code: Int)
    }

    static var asksFirst: Bool { EKEventStore.authorizationStatus(for: .reminder) == .notDetermined }

    @discardableResult
    static func add(_ draft: ReminderDraft) async throws -> String {
        let id = try await withStore { store in
            let reminder = EKReminder(eventStore: store)
            reminder.title = draft.title
            reminder.calendar = try list(in: store, create: true)
            let schedule = draft.schedule()
            reminder.dueDateComponents = schedule.due
            if let alarm = schedule.alarm { reminder.addAlarm(EKAlarm(absoluteDate: alarm)) }
            try refused { try store.save(reminder, commit: true) }
            return reminder.calendarItemIdentifier
        }
        await MainActor.run {
            NotificationCenter.default.post(name: .allInOneIMEReminderAdded, object: nil, userInfo: ["id": id])
        }
        return id
    }

    static func incomplete(limit: Int = 20, now: Date = Date()) async throws -> [Reminder] {
        try await requestAccess()
        let found: [Reminder] = try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    let store = currentStore()
                    guard let list = try list(in: store, create: false) else { return continuation.resume(returning: []) }
                    let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: [list])
                    store.fetchReminders(matching: predicate) { reminders in
                        continuation.resume(returning: (reminders ?? []).map { reminder(from: $0, now: now) })
                    }
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
        let order = { (r: Reminder) in r.due.flatMap { ReminderParser.localCalendar.date(from: $0) } ?? .distantFuture }
        return Array(found.sorted { (order($0), $0.title) < (order($1), $1.title) }.prefix(max(limit, 0)))
    }

    static func complete(id: String) async throws {
        try await withStore { store in
            guard let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else { throw RemindersError.notFound }
            reminder.isCompleted = true
            try refused { try store.save(reminder, commit: true) }
        }
    }

    static func openApp() {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.reminders") else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }

    private static let queue = DispatchQueue(label: "AllInOneIME.reminders", qos: .userInitiated)
    nonisolated(unsafe) private static var store: EKEventStore?

    private static func currentStore() -> EKEventStore {
        if let store { return store }
        let made = EKEventStore()
        store = made
        return made
    }

    private static func withStore<T: Sendable>(_ work: @escaping @Sendable (EKEventStore) throws -> T) async throws -> T {
        try await requestAccess()
        return try await withCheckedThrowingContinuation { continuation in
            queue.async { continuation.resume(with: Result { try work(currentStore()) }) }
        }
    }

    private static func requestAccess() async throws {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess:
            return
        case .notDetermined:
            let granted: Bool = try await withCheckedThrowingContinuation { continuation in
                queue.async {
                    currentStore().requestFullAccessToReminders { granted, error in
                        queue.async {
                            if granted { store = nil }
                            if let error, !granted {
                                continuation.resume(throwing: RemindersError.failed(code: (error as NSError).code))
                            } else {
                                continuation.resume(returning: granted)
                            }
                        }
                    }
                }
            }
            if !granted { throw RemindersError.notPermitted }
        default:
            throw RemindersError.notPermitted
        }
    }

    private static func list(in store: EKEventStore, create: Bool) throws -> EKCalendar? {
        let named = store.calendars(for: .reminder).filter { $0.title == listName }
        let account = store.defaultCalendarForNewReminders()?.source
        if let list = named.first(where: { $0.source?.sourceIdentifier == account?.sourceIdentifier }) ?? named.first {
            return list
        }
        guard create else { return nil }
        guard let account else { throw RemindersError.noAccount }
        let list = EKCalendar(for: .reminder, eventStore: store)
        list.title = listName
        list.source = account
        try refused { try store.saveCalendar(list, commit: true) }
        return list
    }

    private static func refused(_ work: () throws -> Void) throws {
        do {
            try work()
        } catch let error as RemindersError {
            throw error
        } catch {
            throw RemindersError.failed(code: (error as NSError).code)
        }
    }

    private static func reminder(from item: EKReminder, now: Date) -> Reminder {
        let read = ReminderDraft(stored: item.title ?? "", due: item.dueDateComponents)
        return Reminder(id: item.calendarItemIdentifier, title: read.title, due: read.due, hasTime: read.hasTime,
                        overdue: read.isPast(now: now))
    }
}

extension RemindersBridge.RemindersError: InterfaceDescribedError {
    var interfaceDescription: String? {
        switch self {
        case .notPermitted:
            return tr("没有权限使用「提醒事项」：在 系统设置 → 隐私与安全性 → 提醒事项 里允许 AllInOneIME",
                      "Not allowed to use Reminders: allow AllInOneIME in System Settings → Privacy & Security → Reminders")
        case .noAccount:
            return tr("没有能放提醒事项的账户：先打开「提醒事项」App 看看", "No account for reminders: open the Reminders app to set one up")
        case .notFound: return tr("这条提醒事项已经不在了", "That reminder is gone")
        case let .failed(code): return tr("提醒事项出错（错误 \(code)）", "Reminders failed (error \(code))")
        }
    }
}
