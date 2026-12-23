import AppKit
import Darwin

public struct ChromiumHelpers: Equatable, Sendable {
    public var chromium = false
    public var electron = false
    public var webView = false

    public init(helperPaths: [String]) {
        for path in helperPaths {
            let parts = path.split(separator: "/")
            if let helper = parts.firstIndex(where: { $0.hasSuffix("Renderer).app") }) {
                chromium = true
                if helper > 0, parts[helper - 1] == "Frameworks" { electron = true }
            } else if parts.contains(where: { $0.hasSuffix(" WebView.app") }) {
                (chromium, webView) = (true, true)
            }
        }
        if electron { webView = false }
    }

    public static func helperPaths(of bundleID: String) -> [String] {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).flatMap { children(of: $0.processIdentifier) }
    }

    static func children(of process: pid_t) -> [String] {
        var children = [pid_t](repeating: 0, count: 512)
        let count = proc_listchildpids(process, &children, Int32(children.count * MemoryLayout<pid_t>.size))
        guard count > 0 else { return [] }
        return children.prefix(Int(count)).filter { $0 > 0 }.compactMap { child in
            var path = [UInt8](repeating: 0, count: Int(MAXPATHLEN) * 4)
            let length = proc_pidpath(child, &path, UInt32(path.count))
            return length > 0 ? String(bytes: path.prefix(Int(length)), encoding: .utf8) : nil
        }
    }
}
