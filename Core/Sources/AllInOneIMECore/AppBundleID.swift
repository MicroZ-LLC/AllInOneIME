import Foundation

/// The bundle ID of an app a result opens (a ".app" folder: its Contents/Info.plist's CFBundleIdentifier, or an iPhone
/// app's WrappedBundle/Info.plist), read once per path and kept: the one @ list shows one row per app, its copies on the
/// disk (an old build, a second install) as one (`OneAt.actions`). Nil for anything else. Its first read of a path is a
/// small file read on the caller's thread; the Mac's search hands the copies of an app under one path already
/// (`AppCopies`, read off the main thread), so the list's key rarely reads one.
enum AppBundleID {
    private static let known = Locked<[String: String?]>(initialState: [:])

    static func of(_ result: SearchResult) -> String? {
        let path = result.path
        guard result.webURL == nil, (path as NSString).pathExtension.lowercased() == "app" else { return nil }
        if let id = known.withLock({ $0[path] }) { return id }
        let id = ["/Contents/Info.plist", "/WrappedBundle/Info.plist"].lazy.compactMap { plist -> String? in
            guard let data = FileManager.default.contents(atPath: path + plist),
                  let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
            return info["CFBundleIdentifier"] as? String
        }.first
        known.withLock { known in
            if known.count > 2000 { known.removeAll(keepingCapacity: true) }
            known[path] = .some(id)
        }
        return id
    }

    /// Whether `a` and `b` open the same thing: the same path, or copies of one app (the same bundle ID).
    static func same(_ a: SearchResult, _ b: SearchResult) -> Bool {
        a.path == b.path || of(a).map { $0 == of(b) } ?? false
    }
}
