import Foundation

public enum ListedApp {
    private static let bundles: Set<String> = ["app", "appex", "bundle", "framework", "xpc"]

    public static func isApp(at url: URL?) -> Bool {
        guard let url, url.pathExtension.lowercased() == "app" else { return false }
        let folder = url.deletingLastPathComponent()
        if folder.lastPathComponent == "Applications" { return true }
        return !folder.pathComponents.contains { bundles.contains(($0 as NSString).pathExtension.lowercased()) }
    }
}
