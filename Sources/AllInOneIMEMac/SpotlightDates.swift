import AllInOneIMECore
import Foundation

public final class SpotlightDates: @unchecked Sendable {
    public typealias Dates = (lastUsed: Date?, modified: Date?)

    public static let shared = SpotlightDates()

    let lookup: @Sendable (String) -> Dates?
    let budget: TimeInterval
    private let queue = DispatchQueue(label: "allinoneime.spotlight-dates", qos: .userInitiated)
    private let lock = NSLock()
    private var busy = false

    init(budget: TimeInterval = 1.5, lookup: @escaping @Sendable (String) -> Dates? = SpotlightDates.spotlight) {
        (self.budget, self.lookup) = (budget, lookup)
    }

    static func spotlight(_ path: String) -> Dates? {
        guard let item = NSMetadataItem(url: URL(fileURLWithPath: path)) else { return nil }
        return (item.value(forAttribute: "kMDItemLastUsedDate") as? Date, item.value(forAttribute: "kMDItemContentModificationDate") as? Date)
    }

    private static func withoutAskingForTheFolder(_ path: String) -> Dates? {
        (nil, AppIndex.modificationDate(path))
    }

    func dated(_ apps: [FileSearchRanking.Found]) -> [FileSearchRanking.Found] {
        let started = lock.withLock { () -> Bool in
            guard !busy, !apps.isEmpty else { return false }
            busy = true
            return true
        }
        guard started else { return apps }
        let answers = Answers(), done = DispatchSemaphore(value: 0), lookup = lookup
        queue.async { [self] in
            for (index, app) in apps.enumerated() where !answers.stopped {
                answers.set(index, app.isPlace ? Self.withoutAskingForTheFolder(app.path) : lookup(app.path))
            }
            lock.withLock { busy = false }
            done.signal()
        }
        _ = done.wait(timeout: .now() + budget)
        let dates = answers.stop()
        return apps.enumerated().map { index, app in
            guard let found = dates[index] else { return app }
            var app = app
            (app.lastUsed, app.modified) = (found.lastUsed, found.modified)
            return app
        }
    }

    private final class Answers: @unchecked Sendable {
        private let lock = NSLock()
        private var dates: [Int: Dates] = [:]
        private var done = false
        var stopped: Bool { lock.withLock { done } }
        func set(_ index: Int, _ found: Dates?) { lock.withLock { if !done, let found { dates[index] = found } } }
        func stop() -> [Int: Dates] { lock.withLock { done = true; return dates } }
    }
}
