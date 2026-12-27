import AllInOneIMECore
import Foundation

public enum AppCopies {
    private static let seen = Locked<[String: String]>(initialState: [:])

    public static func isOwn(_ bundleID: String?) -> Bool {
        bundleID == Updater.bundleID || bundleID == Updater.settingsBundleID
    }

    public static func bundleID(at path: String) -> String? {
        guard (path as NSString).pathExtension.lowercased() == "app" else { return nil }
        for plist in ["/Contents/Info.plist", "/WrappedBundle/Info.plist"] {
            if let id = AppIndex.dictionary(at: path + plist)["CFBundleIdentifier"] as? String { return id }
        }
        return nil
    }

    public static func row(
        for path: String, bundleID known: String? = nil, index: [AppIndex.App] = AppIndex.shared.apps(),
        running: Bundle = .main
    ) -> (path: String, bundleID: String?) {
        guard let id = known ?? bundleID(at: path) else { return (path, nil) }
        if id == Updater.bundleID, running.bundleIdentifier == id { return (running.bundlePath, id) }
        let own = isOwn(id), name = (path as NSString).lastPathComponent
        if !own, index.contains(where: { $0.path == path }) { return (path, id) }
        if let installed = index.first(where: { app in
            !app.isPlace && app.bundleID == id && (own || (app.path as NSString).lastPathComponent == name)
        }) {
            return (installed.path, id)
        }
        let key = own ? id : id + "/" + name
        return (
            seen.withLock { seen in
                if let first = seen[key], first == path || FileManager.default.fileExists(atPath: first) { return first }
                seen[key] = path
                return path
            }, id
        )
    }

    public static func unique(_ rows: [SearchResult]) -> [SearchResult] {
        var listed = Set<String>()
        return rows.filter { listed.insert($0.path).inserted }
    }
}
