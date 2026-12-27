import AllInOneIMECore
import Foundation

public final class InstantFiles: @unchecked Sendable {
    struct Kept {
        var found: FileSearchRanking.Found
        var result: SearchResult
        var folded: String
        var spelled: [String]

        init(found: FileSearchRanking.Found, result: SearchResult, spelled: [String] = []) {
            self.found = found
            self.result = result
            self.spelled = spelled
            folded = InstantFiles.folded(([found.path] + found.names).joined(separator: "\n"))
        }
    }

    struct Listing {
        var prefix: String
        var rows: [SearchResult]
        var listed: Date
    }

    public static let shared = InstantFiles()

    static let listingKept: TimeInterval = 10
    static let listingRows = 40

    private let index: AppIndex
    private let dates: SpotlightDates
    private let recheckInterval: TimeInterval
    private let lister: @Sendable (_ query: String, _ limit: Int) -> [SearchResult]
    private var listings: [String: Listing] = [:]
    private let queue = DispatchQueue(label: "com.allinoneime.inputmethod.instant-files", qos: .utility)
    private let lock = NSLock()
    private var apps: [Kept] = []
    private var opened: [String: Kept] = [:]
    private var placeNames: Set<String> = []
    private var looked: Set<String> = []
    private var made: Date?
    private var making = false
    private var madeExternal = false
    private let disks: ExternalDisks
    private let mounts: @Sendable () -> Mounts
    private var keptHook: (@Sendable ([String]) -> Void)?

    public var onKept: (@Sendable ([String]) -> Void)? {
        get { lock.withLock { keptHook } }
        set { lock.withLock { keptHook = newValue } }
    }

    public init(
        index: AppIndex = .shared, recheckInterval: TimeInterval = 30, dates: SpotlightDates = .shared,
        list: @escaping @Sendable (_ query: String, _ limit: Int) -> [SearchResult] = { FileSearch.complete($0, limit: $1) },
        disks: ExternalDisks = .shared, mounts: @escaping @Sendable () -> Mounts = { Mounts() }
    ) {
        self.index = index
        self.dates = dates
        self.disks = disks
        self.mounts = mounts
        self.recheckInterval = recheckInterval
        lister = list
    }

    public func results(_ query: String, history: OpenHistory, limit: Int = 8, now: Date = Date()) -> [SearchResult] {
        if Self.isPath(query) { return listed(query, limit: limit, now: now) }
        prepare(history: history, now: now)
        let (apps, opened, placeNames) = lock.withLock { (self.apps, self.opened, self.placeNames) }
        let rows = AppCopies.unique(Self.ranked(query, limit: limit, history: history, apps: apps, opened: opened, placeNames: placeNames))
        guard let web = SearchResult.web(query) else { return rows }
        return query.contains("://") ? [web] : FileSearchRanking.placing(web, in: rows, query: query, limit: limit)
    }

    static func isPath(_ query: String) -> Bool { query.hasPrefix("/") || query.hasPrefix("~") }

    static func folder(of query: String) -> (folder: String, prefix: String) {
        let expanded = (query as NSString).expandingTildeInPath
        if query.hasSuffix("/") { return (expanded, "") }
        return ((expanded as NSString).deletingLastPathComponent, (expanded as NSString).lastPathComponent.lowercased())
    }

    public func list(_ query: String, limit: Int, now: Date = Date()) -> [SearchResult] {
        let rows = lister(query, max(limit, Self.listingRows))
        let (folder, prefix) = Self.folder(of: query)
        lock.withLock {
            listings = listings.filter { now.timeIntervalSince($0.value.listed) < Self.listingKept }
            listings[folder] = Listing(prefix: prefix, rows: rows, listed: now)
        }
        onKept?(rows.map(\.path))
        return Array(rows.prefix(limit))
    }

    func listed(_ query: String, limit: Int, now: Date) -> [SearchResult] {
        let (folder, prefix) = Self.folder(of: query)
        guard let kept = lock.withLock({ listings[folder] }), now.timeIntervalSince(kept.listed) < Self.listingKept,
            prefix.hasPrefix(kept.prefix)
        else { return [] }
        return Array(kept.rows.lazy.filter { ($0.path as NSString).lastPathComponent.lowercased().hasPrefix(prefix) }.prefix(limit))
    }

    public func prepare(history: OpenHistory, now: Date = Date()) {
        let due = lock.withLock { () -> Bool in
            guard !making else { return false }
            let stale = made.map { now.timeIntervalSince($0) >= recheckInterval } ?? true
            guard stale || madeExternal != disks.areSearched || history.entries.contains(where: { !looked.contains($0.path) }) else {
                return false
            }
            making = true
            return true
        }
        guard due else { return }
        queue.async { self.make(history: history, now: now) }
    }

    public func make(history: OpenHistory, now: Date = Date()) {
        let external = disks.areSearched
        let index = self.index.apps(now: now)
        let known = lock.withLock { opened }
        let dated = dates.dated(index.map { FileSearchRanking.Found(path: $0.path, names: $0.names, isPlace: $0.isPlace) })
        let apps = zip(index, dated).map { app, found in
            Kept(found: found, result: FileSearch.result(for: app.path, app: app, index: index), spelled: app.spelled)
        }
        let indexed = Set(index.map(\.path))
        var opened: [String: Kept] = [:]
        let mounts = self.mounts()
        for path in history.entries.map(\.path)
        where !indexed.contains(path) && FileSearch.isThere(path, mounts: mounts, external: external) {
            opened[path] =
                known[path] ?? Kept(found: FileSearchRanking.Found(path: path), result: FileSearch.result(for: path, index: index))
        }
        let placeNames = Set(FileSearchRanking.scopingPlaces(apps.map(\.found)).flatMap(\.names).map(Self.folded))
        lock.withLock {
            (self.apps, self.opened, self.placeNames, looked, made, making) = (
                apps, opened, placeNames,
                Set(history.entries.map(\.path)), now, false
            )
            madeExternal = external
        }
        onKept?(history.entries.map(\.path).filter { indexed.contains($0) || opened[$0] != nil } + apps.map(\.found.path))
    }

    static func ranked(
        _ query: String, limit: Int, history: OpenHistory, apps: [Kept], opened: [String: Kept],
        placeNames: Set<String>
    ) -> [SearchResult] {
        let keywords = FileSearchRanking.keywords(in: query)
        var rows = byName(query, limit: limit, history: history, apps: apps, opened: opened, placeNames: placeNames)
        let words = Set(rows.filter { startsAWord($0, keywords) }.map(\.path))
        rows = rows.filter { words.contains($0.path) } + rows.filter { !words.contains($0.path) }
        guard rows.count < limit, keywords.count == 1, let letters = keywords.first?.lowercased(),
            letters.allSatisfy({ $0.isASCII && $0.isLetter })
        else { return rows }
        let listed = Set(rows.map(\.path))
        let spelled = apps.filter { kept in !listed.contains(kept.found.path) && kept.spelled.contains { $0.hasPrefix(letters) } }
        let ranked = FileSearchRanking.rank(spelled.map(\.found), keywords: [], history: history, limit: limit - rows.count)
        let byPath = Dictionary(spelled.map { ($0.found.path, $0.result) }, uniquingKeysWith: { first, _ in first })
        return rows + ranked.compactMap { byPath[$0.path] }
    }

    static func startsAWord(_ result: SearchResult, _ keywords: [String]) -> Bool {
        let names = [result.name, (result.path as NSString).lastPathComponent] + (result.chineseName.map { [$0] } ?? [])
        let words = names.flatMap { name in folded(name).split { !($0.isLetter || $0.isNumber) }.map(String.init) }
        return !keywords.isEmpty
            && keywords.map(folded).allSatisfy { keyword in
                keyword.containsHan ? names.contains { folded($0).contains(keyword) } : words.contains { $0.hasPrefix(keyword) }
            }
    }

    private static func byName(
        _ query: String, limit: Int, history: OpenHistory, apps: [Kept], opened: [String: Kept],
        placeNames: Set<String>
    ) -> [SearchResult] {
        let keywords = FileSearchRanking.keywords(in: query)
        let folded = keywords.map(Self.folded)
        let candidates = apps.filter { $0.found.isPlace || mayMatch($0, folded, placeNames: placeNames) }
        let entries = candidates.map(\.found)
        let places = FileSearchRanking.scopingPlaces(entries)
        let named = history.entries.compactMap { opened[$0.path] }.filter { kept in
            mayMatch(kept, folded, placeNames: placeNames) && FileSearchRanking.matches(kept.found.path, keywords: keywords, places: places)
        }
        let listed = FileSearchRanking.search(
            query, limit: limit, history: history, apps: entries, isCandidate: FileSearch.isCandidate,
            byName: { _ in named.map(\.found) }, byContent: { _ in [] })
        guard !listed.isEmpty else { return [] }
        let rows = Dictionary((candidates + named).map { ($0.found.path, $0.result) }, uniquingKeysWith: { first, _ in first })
        return listed.compactMap { rows[$0.path] }
    }

    static func mayMatch(_ kept: Kept, _ folded: [String], placeNames: Set<String>) -> Bool {
        folded.allSatisfy { placeNames.contains($0) || contains(kept.folded, $0) }
    }

    static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).precomposedStringWithCanonicalMapping
    }

    static func contains(_ text: String, _ part: String) -> Bool {
        var (text, part) = (text, part)
        return text.withUTF8 { text in
            part.withUTF8 { part in part.isEmpty || memmem(text.baseAddress, text.count, part.baseAddress, part.count) != nil }
        }
    }
}
