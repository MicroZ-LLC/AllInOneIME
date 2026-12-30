import Foundation

public enum AppInputSourceLists {
    static let filePrefix = "com.apple.IntlDataCache.le"

    public static var userCaches: URL? {
        let size = confstr(_CS_DARWIN_USER_CACHE_DIR, nil, 0)
        guard size > 0 else { return nil }
        var path = [CChar](repeating: 0, count: size)
        guard confstr(_CS_DARWIN_USER_CACHE_DIR, &path, size) == size else { return nil }
        return URL(fileURLWithPath: String(decoding: path.dropLast().map { UInt8(bitPattern: $0) }, as: UTF8.self), isDirectory: true)
    }

    public struct Cleanup: Equatable, Sendable {
        public var removed: [URL] = []
        public var failed: [URL] = []
    }

    public static func removeThoseWithout(_ sourceID: String, in caches: URL) -> Cleanup {
        var cleanup = Cleanup()
        for folder in folders(in: caches) {
            let lists = contents(of: folder).filter { $0.lastPathComponent.hasPrefix(filePrefix) && isFile($0) }
            let read = lists.map { (list: $0, data: try? Data(contentsOf: $0)) }
            let unread = read.filter { $0.data == nil }.map(\.list)
            cleanup.failed += unread
            let named = read.contains { $0.data?.range(of: Data(sourceID.utf8)) != nil }
            guard unread.isEmpty, !named else { continue }
            for list in lists {
                if (try? FileManager.default.removeItem(at: list)) != nil { cleanup.removed.append(list) } else { cleanup.failed.append(list) }
            }
        }
        return cleanup
    }

    private static func contents(of folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey])) ?? []
    }

    private static func folders(in caches: URL) -> [URL] {
        contents(of: caches).filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
    }

    private static func isFile(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
    }
}
