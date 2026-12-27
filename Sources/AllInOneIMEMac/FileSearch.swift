import AllInOneIMECore
import Foundation

public enum FileSearch {
    static let timeLimit = 3.0

    public static func run(
        _ query: String, history: OpenHistory, limit: Int = Composer.liveRowLimit,
        found: (@Sendable ([SearchResult]) -> Void)? = nil
    ) async -> [SearchResult] {
        ExternalDisks.shared.search()
        if let web = SearchResult.web(query) {
            if query.contains("://") { return [web] }
            let found = await files(query, history: history, limit: limit, found: nil)
            return FileSearchRanking.placing(web, in: found, query: query, limit: limit)
        }
        return await files(query, history: history, limit: limit, found: found)
    }

    public static func names(_ query: String, history: OpenHistory, limit: Int = 8) async -> [SearchResult] {
        guard SearchResult.web(query) == nil else { return [] }
        return await files(query, history: history, limit: limit, found: nil, content: false)
    }

    private static func files(
        _ query: String, history: OpenHistory, limit: Int,
        found: (@Sendable ([SearchResult]) -> Void)?, content: Bool = true
    ) async -> [SearchResult] {
        let spotlight = Spotlight(until: .now() + timeLimit)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    let results =
                        InstantFiles.isPath(query)
                        ? InstantFiles.shared.list(query, limit: limit)
                        : search(query, limit: limit, history: history, with: spotlight, found: found, content: content)
                    continuation.resume(returning: spotlight.isCancelled ? [] : results)
                }
            }
        } onCancel: {
            spotlight.cancel()
        }
    }

    public static func complete(_ query: String, limit: Int, mounts: Mounts = Mounts()) -> [SearchResult] {
        let expanded = (query as NSString).expandingTildeInPath
        let folder = query.hasSuffix("/") ? expanded : (expanded as NSString).deletingLastPathComponent
        let prefix = query.hasSuffix("/") ? "" : (expanded as NSString).lastPathComponent.lowercased()
        let onThisMac = mounts.isLocal(folder)
        func asked(_ path: String) -> Bool { !onThisMac || mounts.isLocal(path) }
        func path(_ name: String) -> String { (folder as NSString).appendingPathComponent(name) }
        guard limit > 0, let directory = opendir(folder) else { return [] }
        defer { closedir(directory) }
        typealias Entry = (isFolder: Bool, key: String, name: String)
        func precedes(_ a: Entry, _ b: Entry) -> Bool { (a.isFolder ? 0 : 1, a.key, a.name) < (b.isFolder ? 0 : 1, b.key, b.name) }
        var first: [Entry] = []
        while let entry = readdir(directory) {
            let length = Int(entry.pointee.d_namlen)
            let name = withUnsafePointer(to: &entry.pointee.d_name) {
                String(decoding: UnsafeRawBufferPointer(start: $0, count: length), as: UTF8.self)
            }
            let key = name.lowercased()
            guard !name.hasPrefix("."), key.hasPrefix(prefix) else { continue }
            var type = Int32(entry.pointee.d_type)
            if type == DT_UNKNOWN {
                var info = stat()
                let format = lstat(path(name), &info) == 0 ? info.st_mode & S_IFMT : 0
                type = format == S_IFDIR ? DT_DIR : format == S_IFLNK ? DT_LNK : DT_REG
            }
            let isDirectory = type == DT_DIR || type == DT_LNK && asked(path(name)) && isFolder(path(name))
            let listed = (isDirectory && !key.hasSuffix(".app"), key, name)
            if first.count == limit, !precedes(listed, first[limit - 1]) { continue }
            first.insert(listed, at: first.firstIndex { precedes(listed, $0) } ?? first.count)
            if first.count > limit { first.removeLast() }
        }
        return first.map { entry in
            let path = path(entry.name)
            return SearchResult(
                name: asked(path) ? FileManager.default.displayName(atPath: path) : entry.name, path: path,
                isFolder: entry.isFolder,
                reveals: !entry.isFolder && FileOpenPolicy.action(for: URL(fileURLWithPath: path), readsMetadata: asked(path)) == .reveal)
        }
    }

    static func search(
        _ query: String, limit: Int, history: OpenHistory, with spotlight: Spotlight,
        found: (@Sendable ([SearchResult]) -> Void)? = nil, content: Bool = true,
        disks: ExternalDisks = .shared
    ) -> [SearchResult] {
        let index = AppIndex.shared.apps()
        let keywords = FileSearchRanking.keywords(in: query)
        let entries = index.map { FileSearchRanking.Found(path: $0.path, names: $0.names, isPlace: $0.isPlace) }
        let places = FileSearchRanking.scopingPlaces(entries)
        let matching = entries.indices.filter {
            FileSearchRanking.matches(entries[$0].path, names: entries[$0].names, keywords: keywords, places: places)
        }
        var apps = entries
        for (index, found) in zip(matching, SpotlightDates.shared.dated(matching.map { entries[$0] })) { apps[index] = found }
        let byPath = Dictionary(index.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first })
        func rows(_ listed: [(path: String, matchedContent: Bool)]) -> [SearchResult] {
            AppCopies.unique(listed.map { result(for: $0.path, matchedContent: $0.matchedContent, app: byPath[$0.path], index: index) })
        }
        let external = disks.areSearched
        let opened = openedFiles(history, keywords: keywords, places: places, apps: byPath, external: external)
        let listed = FileSearchRanking.search(
            query, limit: limit, history: history, apps: apps, isCandidate: isCandidate,
            byName: byName(limit: limit, keywords: keywords, places: places, opened: opened, external: external, with: spotlight),
            byContent: { predicate in
                guard content, spotlight.hasTimeLeft,
                    let output = spotlight.mdfind(["-onlyin", home] + FileSearchRanking.attributes + [predicate])
                else { return [] }
                return FileSearchRanking.parse(output)
            },
            namesFound: found.map { found in
                { listed in if !spotlight.isCancelled { found(rows(listed)) } }
            })
        guard !spotlight.isCancelled else { return [] }
        return rows(listed)
    }

    static func byName(
        limit: Int, keywords: [String], places: [FileSearchRanking.Found],
        opened: [FileSearchRanking.Found], external: Bool = true, with spotlight: Spotlight
    ) -> ([String]) -> [FileSearchRanking.Found] {
        { searched in
            let found =
                spotlight.names(
                    each: searched, in: scopes(external: external), recentFirst: recentDays,
                    enough: { found in
                        fillsRows(found, limit: limit, keywords: keywords, places: places)
                    }) ?? []
            return found.flatMap { $0 } + opened
        }
    }

    public static let recentDays = [1, 30]

    static func fillsRows(
        _ found: [FileSearchRanking.Found], limit: Int, keywords: [String],
        places: [FileSearchRanking.Found]
    ) -> Bool {
        var rows = Set<String>()
        for file in found
        where !rows.contains(file.path) && isCandidate(file.path) && !FileSearchRanking.isNoise(file.path)
            && FileSearchRanking.matches(file.path, keywords: keywords, places: places)
        {
            rows.insert(file.path)
            if rows.count >= limit { return true }
        }
        return false
    }

    public static func scopes(mounts: Mounts = Mounts(), external: Bool = true, volumes: [String]? = nil) -> [String] {
        let volumes = (volumes ?? (try? FileManager.default.contentsOfDirectory(atPath: "/Volumes")) ?? [])
            .filter { !$0.hasPrefix(".") }
            .map { "/Volumes/" + $0 }
            .filter { external || mounts.isInternal($0) }
            .filter { mounts.isLocal($0) && (try? FileManager.default.destinationOfSymbolicLink(atPath: $0)) == nil }
        return [home, "/Applications", "/System/Applications"] + volumes
    }

    static func openedFiles(
        _ history: OpenHistory, keywords: [String], places: [FileSearchRanking.Found],
        apps: [String: AppIndex.App], mounts: Mounts = Mounts(), external: Bool = true
    ) -> [FileSearchRanking.Found] {
        history.entries.map(\.path).filter { path in
            apps[path] == nil && FileSearchRanking.matches(path, keywords: keywords, places: places)
                && isThere(path, mounts: mounts, external: external)
        }.map { FileSearchRanking.Found(path: $0) }
    }

    static func isThere(_ path: String, mounts: Mounts, external: Bool = true) -> Bool {
        (external || mounts.isOnInternalDisk(path)) && mounts.isLocal(path) && FileManager.default.fileExists(atPath: path)
    }

    static func result(
        for found: String, matchedContent: Bool = false, app: AppIndex.App? = nil,
        index: [AppIndex.App] = AppIndex.shared.apps()
    ) -> SearchResult {
        let (path, bundleID) = app?.isPlace == true ? (found, nil) : AppCopies.row(for: found, bundleID: app?.bundleID, index: index)
        let folder = isFolder(path)
        var result = SearchResult(
            name: FileManager.default.displayName(atPath: path), path: path,
            isFolder: folder && !path.lowercased().hasSuffix(".app"), matchedContent: matchedContent,
            chineseName: app?.chinese,
            reveals: !folder && FileOpenPolicy.action(for: URL(fileURLWithPath: path)) == .reveal)
        result.bundleID = bundleID
        return result
    }

    static func isFolder(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    public static func isCandidate(_ path: String) -> Bool {
        guard
            path.hasPrefix(homePrefix) || path.hasPrefix("/Applications/") || path.hasPrefix("/System/Applications/")
                || path.hasPrefix("/Volumes/")
        else { return false }
        return !skipped.contains { path.range(of: $0, options: .literal) != nil }
            && path.range(of: ".app/", options: .caseInsensitive) == nil
    }

    private static let skipped = ["/Library/", "/.", "/node_modules/", "/DerivedData/", "/.build/"]
    private static let home = FileManager.default.homeDirectoryForCurrentUser.path
    private static let homePrefix = home + "/"
}
