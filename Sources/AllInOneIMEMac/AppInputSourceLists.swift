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

    @discardableResult
    public static func removeThoseWithout(_ sourceID: String, in caches: URL) -> [URL] {
        folders(in: caches).flatMap { folder -> [URL] in
            let lists = contents(of: folder).filter { $0.lastPathComponent.hasPrefix(filePrefix) && isFile($0) }
            guard !lists.contains(where: { names(sourceID, in: $0) }) else { return [] }
            return lists.filter { (try? FileManager.default.removeItem(at: $0)) != nil }
        }
    }

    private static func names(_ sourceID: String, in list: URL) -> Bool {
        guard let data = try? Data(contentsOf: list) else { return true }
        return data.range(of: Data(sourceID.utf8)) != nil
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
