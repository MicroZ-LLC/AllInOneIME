import AllInOneIMECore
import CoreServices
import Foundation

public final class Spotlight: @unchecked Sendable {
    public let deadline: DispatchTime
    private let executable: URL
    private let lock = NSLock()
    private var running: [any LaunchedProcess] = []
    private var queries: [Query] = []
    private var cancelled = false

    public init(until deadline: DispatchTime, executable: URL = URL(fileURLWithPath: "/usr/bin/mdfind")) {
        self.deadline = deadline
        self.executable = executable
    }

    public var isCancelled: Bool { lock.withLock { cancelled } }

    public var hasTimeLeft: Bool { DispatchTime.now() < deadline && !isCancelled }

    var isAsking: Bool { lock.withLock { !queries.isEmpty } }
    var queryRuns: (@Sendable (Query) -> Void)?
    var answers: (@Sendable (_ keyword: String, _ scopes: [String], _ days: Int?) -> [FileSearchRanking.Found]?)?

    public func mdfind(_ arguments: [String]) -> Data? {
        guard !isCancelled else { return nil }
        let seconds = Double(deadline.uptimeNanoseconds) / 1e9 - Double(DispatchTime.now().uptimeNanoseconds) / 1e9
        let started = Locked<(any LaunchedProcess)?>(initialState: nil)
        let gathered = try? ProcessOutput.gather(executable, arguments, timeout: max(seconds, 0)) { [self] process in
            started.withLock { $0 = process }
            let wanted = lock.withLock { () -> Bool in
                guard !cancelled else { return false }
                running.append(process)
                return true
            }
            if !wanted { process.terminate() }
        }
        if let process = started.withLock({ $0 }) { lock.withLock { running.removeAll { $0 === process } } }
        return isCancelled ? nil : gathered?.result.output ?? Data()
    }

    public func mdfind(each searches: [[String]]) -> [Data]? {
        let outputs = Locked(initialState: [Data](repeating: Data(), count: searches.count))
        DispatchQueue.concurrentPerform(iterations: searches.count) { index in
            let printed = mdfind(searches[index]) ?? Data()
            outputs.withLock { $0[index] = printed }
        }
        return isCancelled ? nil : outputs.withLock { $0 }
    }

    public func names(_ keyword: String, in scopes: [String], within days: Int? = nil) -> [FileSearchRanking.Found]? {
        guard hasTimeLeft else { return isCancelled ? nil : [] }
        if let answers {
            let found = answers(keyword, scopes, days)
            return isCancelled ? nil : found
        }
        let named = "kMDItemDisplayName == \"\(FileSearchRanking.escaped(keyword))*\"cdw"
        let predicate =
            days.map { days in
                [
                    "kMDItemLastUsedDate >= $time.today(-\(days))", "kMDItemContentModificationDate >= $time.today(-\(days))",
                    "kMDItemContentType == \"com.apple.application-bundle\"",
                ].joined(separator: " || ")
            }.map { "(\(named)) && (\($0))" } ?? named
        guard let made = MDQueryCreate(kCFAllocatorDefault, predicate as CFString, Query.dates as CFArray, nil) else { return [] }
        MDQuerySetSearchScope(made, scopes as CFArray, 0)
        let query = Query(made)
        let wanted = lock.withLock { () -> Bool in
            guard !cancelled else { return false }
            queries.append(query)
            return true
        }
        guard wanted else { return nil }
        let found = query.run(until: deadline, runs: queryRuns)
        lock.withLock { queries.removeAll { $0 === query } }
        return isCancelled ? nil : found
    }

    public func names(
        each keywords: [String], in scopes: [String], recentFirst days: [Int] = [],
        enough: @Sendable ([FileSearchRanking.Found]) -> Bool = { _ in true }
    ) -> [[FileSearchRanking.Found]]? {
        let outputs = Locked(initialState: [[FileSearchRanking.Found]](repeating: [], count: keywords.count))
        DispatchQueue.concurrentPerform(iterations: keywords.count) { index in
            var found: [FileSearchRanking.Found] = []
            for days in days.map(Optional.some) + [nil] {
                guard let more = names(keywords[index], in: scopes, within: days) else { break }
                found += more
                if enough(found) { break }
            }
            outputs.withLock { [found] in $0[index] = found }
        }
        return isCancelled ? nil : outputs.withLock { $0 }
    }

    public func cancel() {
        let (processes, queries) = lock.withLock { () -> ([any LaunchedProcess], [Query]) in
            cancelled = true
            return (running, self.queries)
        }
        for process in processes { process.terminate() }
        for query in queries { query.stop() }
    }

    final class Query: @unchecked Sendable {
        static var dates: [CFString] { [kMDItemLastUsedDate!, kMDItemContentModificationDate!] }

        private let query: MDQuery
        let queue = DispatchQueue(label: "com.allinoneime.inputmethod.spotlight-names", qos: .userInitiated)
        private let ended = DispatchSemaphore(value: 0)
        private let state = Locked(initialState: (found: [FileSearchRanking.Found](), over: false, cancelled: false))
        private(set) var read = 0

        init(_ query: MDQuery) {
            self.query = query
            MDQuerySetDispatchQueue(query, queue)
            var batches = MDQueryGetBatchingParameters(query)
            (batches.first_max_num, batches.first_max_ms) = (100, 20)
            (batches.progress_max_num, batches.progress_max_ms) = (2000, 50)
            MDQuerySetBatchingParameters(query, batches)
        }

        func run(until deadline: DispatchTime, runs: (@Sendable (Query) -> Void)? = nil) -> [FileSearchRanking.Found]? {
            let center = CFNotificationCenterGetLocalCenter()
            let observer = Unmanaged.passRetained(self).toOpaque()
            let object = UnsafeRawPointer(Unmanaged.passUnretained(query).toOpaque())
            runs?(self)
            queue.async { [self] in
                guard !state.withLock({ $0.over }) else { return }
                for name in [kMDQueryProgressNotification, kMDQueryDidFinishNotification] {
                    CFNotificationCenterAddObserver(
                        center, observer,
                        { _, observer, name, _, _ in
                            guard let observer else { return }
                            let done = (name?.rawValue as String?) == (kMDQueryDidFinishNotification as String)
                            Unmanaged<Query>.fromOpaque(observer).takeUnretainedValue().gather(done: done)
                        }, name, object, .deliverImmediately)
                }
                if !MDQueryExecute(query, 0) { ended.signal() }
            }
            _ = ended.wait(timeout: deadline)
            let found = state.withLock { state -> [FileSearchRanking.Found]? in
                state.over = true
                return state.cancelled ? nil : state.found
            }
            let query = self.query
            queue.async {
                MDQueryStop(query)
                CFNotificationCenterRemoveEveryObserver(center, observer)
                Unmanaged<Query>.fromOpaque(observer).release()
            }
            return found
        }

        func stop() {
            state.withLock {
                $0.over = true
                $0.cancelled = true
            }
            ended.signal()
        }

        private func gather(done: Bool) {
            guard !state.withLock({ $0.over }) else { return }
            MDQueryDisableUpdates(query)
            let count = MDQueryGetResultCount(query)
            func date(_ name: CFString, _ index: CFIndex) -> Date? {
                guard let value = MDQueryGetAttributeValueOfResultAtIndex(query, name, index) else { return nil }
                let object = Unmanaged<CFTypeRef>.fromOpaque(value).takeUnretainedValue()
                return CFGetTypeID(object) == CFDateGetTypeID() ? unsafeDowncast(object, to: CFDate.self) as Date : nil
            }
            let (lastUsed, modified) = (Self.dates[0], Self.dates[1])
            let found = Self.results(read..<max(read, count), isOver: { state.withLock { $0.over } }) { index in
                guard let item = MDQueryGetResultAtIndex(query, index),
                    let path = MDItemCopyAttribute(Unmanaged<MDItem>.fromOpaque(item).takeUnretainedValue(), kMDItemPath) as? String
                else { return nil }
                return FileSearchRanking.Found(path: path, lastUsed: date(lastUsed, index), modified: date(modified, index))
            }
            read = max(read, count)
            MDQueryEnableUpdates(query)
            guard let found else { return }
            state.withLock { state in
                if !state.over { state.found += found }
            }
            if done { ended.signal() }
        }

        static func results(
            _ indices: Range<CFIndex>, isOver: () -> Bool,
            result: (CFIndex) -> FileSearchRanking.Found?
        ) -> [FileSearchRanking.Found]? {
            var found: [FileSearchRanking.Found] = []
            for index in indices {
                if isOver() { return nil }
                if let one = result(index) { found.append(one) }
            }
            return found
        }
    }
}
