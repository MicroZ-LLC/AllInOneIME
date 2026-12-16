import AllInOneIMECore
import Foundation

/// One row per app in `@open` and one @: the copies of an app on this Mac (the same bundle ID: an old build left in a
/// project's folder, a second install) are listed as one, under the path of the copy that is opened (`path`). That is
/// the app index's (`AppIndex`: installed where apps are), else the copy seen first. AllInOneIME's own apps (the input
/// method and its Settings app) are the one running: the input method's row is this process's bundle, and opening
/// either shows this process's settings (`FileOpenPolicy.open`), never another copy on disk (it would start a second
/// input method). Reads an app's Info.plist: off the main thread only, as the rows are made.
public enum AppCopies {
    /// The copy each bundle ID found outside the index was first listed by.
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

    /// The path `path`'s row is listed under: the copy of its app that is opened (the app index's first with its bundle
    /// ID, `bundleID`, else the first seen; this process's bundle for the input method). `path` itself for anything but
    /// an app, or an app without a bundle ID.
    public static func path(for path: String, bundleID known: String? = nil, index: [AppIndex.App] = AppIndex.shared.apps(),
                            running: Bundle = .main) -> String {
        guard let id = known ?? bundleID(at: path) else { return path }
        if id == Updater.bundleID, running.bundleIdentifier == id { return running.bundlePath }
        if let installed = index.first(where: { !$0.isPlace && $0.bundleID == id }) { return installed.path }
        return seen.withLock { seen in
            if let first = seen[id], first == path || FileManager.default.fileExists(atPath: first) { return first }
            seen[id] = path
            return path
        }
    }

    /// `rows` with each path once, the first kept: the copies of an app, listed under one path (`path(for:)`), are one row.
    public static func unique(_ rows: [SearchResult]) -> [SearchResult] {
        var listed = Set<String>()
        return rows.filter { listed.insert($0.path).inserted }
    }
}
