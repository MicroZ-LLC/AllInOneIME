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
        for folder in entries(of: caches, .typeDirectory, failed: &cleanup.failed) {
            let lists = entries(of: folder, .typeRegular, named: filePrefix, failed: &cleanup.failed)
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

    private static func entries(of folder: URL, _ type: FileAttributeType, named prefix: String = "", failed: inout [URL]) -> [URL] {
        let manager = FileManager.default
        guard let names = try? manager.contentsOfDirectory(atPath: folder.path) else {
            failed.append(folder)
            return []
        }
        return names.filter { prefix.isEmpty || $0.hasPrefix(prefix) }.map { folder.appendingPathComponent($0) }.filter { entry in
            guard let attributes = try? manager.attributesOfItem(atPath: entry.path) else {
                failed.append(entry)
                return false
            }
            return attributes[.type] as? FileAttributeType == type
        }
    }
}
