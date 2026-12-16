import AllInOneIMECore
import Foundation

/// One row per app in `@open` and one @: the copies of an app on this Mac (an old build left in a project's folder, a
/// download not installed) are listed as one, under the path of the copy that is opened (`row`), with the bundle ID the
/// one @ list tells them apart by (`SearchResult.bundleID`). An app of the app index (`AppIndex`: installed where apps
/// are) keeps its own row, even with another's bundle ID (Xcode-beta beside Xcode); a copy elsewhere is folded into the
/// index's app with its bundle ID and file name, else into the copy of them seen first. AllInOneIME's own apps (the input
/// method and its Settings app) are the one running: the input method's row is this process's bundle, every copy of
/// Settings is one row, and opening either shows this process's settings (`FileOpenPolicy.open`), never another copy on
/// disk (it would start a second input method). Reads an app's Info.plist: off the main thread only, as the rows are made.
public enum AppCopies {
    /// The copy each bundle ID and file name found outside the index was first listed by.
    private static let seen = Locked<[String: String]>(initialState: [:])

    /// Whether `bundleID` is one of AllInOneIME's own apps.
    public static func isOwn(_ bundleID: String?) -> Bool {
        bundleID == Updater.bundleID || bundleID == Updater.settingsBundleID
    }

    /// The bundle ID of the app at `path` (an ".app" folder; nil for anything else, or none in its Info.plist). Disk.
    public static func bundleID(at path: String) -> String? {
        guard (path as NSString).pathExtension.lowercased() == "app" else { return nil }
        for plist in ["/Contents/Info.plist", "/WrappedBundle/Info.plist"] {
            if let id = AppIndex.dictionary(at: path + plist)["CFBundleIdentifier"] as? String { return id }
        }
        return nil
    }

    /// The path `path`'s row is listed under and its app's bundle ID (`bundleID`, else read from it; nil for anything but
    /// an app): `path` itself for an app of the index (`index`) or anything else; for a copy elsewhere, the index's app
    /// with its bundle ID and file name, else the first such copy seen; for AllInOneIME's own, this process's bundle
    /// (`running`, the input method) or the index's Settings app whatever its name.
    public static func row(for path: String, bundleID known: String? = nil, index: [AppIndex.App] = AppIndex.shared.apps(),
                           running: Bundle = .main) -> (path: String, bundleID: String?) {
        guard let id = known ?? bundleID(at: path) else { return (path, nil) }
        if id == Updater.bundleID, running.bundleIdentifier == id { return (running.bundlePath, id) }
        let own = isOwn(id), name = (path as NSString).lastPathComponent
        if !own, index.contains(where: { $0.path == path }) { return (path, id) }
        if let installed = index.first(where: { app in
            !app.isPlace && app.bundleID == id && (own || (app.path as NSString).lastPathComponent == name)
        }) { return (installed.path, id) }
        let key = own ? id : id + "/" + name
        return (seen.withLock { seen in
            if let first = seen[key], first == path || FileManager.default.fileExists(atPath: first) { return first }
            seen[key] = path
            return path
        }, id)
    }

    /// `rows` with each path once, the first kept: the copies of an app, listed under one path (`row`), are one row.
    public static func unique(_ rows: [SearchResult]) -> [SearchResult] {
        var listed = Set<String>()
        return rows.filter { listed.insert($0.path).inserted }
    }
}
