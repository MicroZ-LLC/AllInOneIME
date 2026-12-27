import AllInOneIMECore
import Foundation

public enum ChromiumApps {
    static let electronFramework = "Electron Framework.framework"
    static let frameworks: Set<String> = [electronFramework, "Chromium Embedded Framework.framework"]
    static let webViewFrameworks: Set<String> = ["MSWebView2.framework"]
    static let frameworkNameParts = ["Chromium", "CEF", "libcef", "mmmojo", "mojo_core"]
    static let browserFrameworks = [
        "Google Chrome", "Chromium", "Microsoft Edge", "Brave Browser", "Arc", "Vivaldi", "Opera",
        "Yandex", "Whale",
    ]

    public static let browsers = ChromiumBrowsers.ids

    public static func isBrowser(_ bundleID: String) -> Bool { ChromiumBrowsers.contains(bundleID) }

    static let otherApps: Set<String> = ["com.tencent.xinWeChat"]
    public static let brandedChats: Set<String> = [
        "com.larksuite.larkapp", "com.electron.lark", "com.bytedance.lark", "com.bytedance.macos.feishu",
    ]

    public static func frameworkNames(in bundle: URL) -> [String]? {
        try? FileManager.default.contentsOfDirectory(atPath: bundle.appendingPathComponent("Contents/Frameworks", isDirectory: true).path)
    }

    public static func hasChromium(bundle: URL) -> Bool {
        frameworkNames(in: bundle).map { hasChromium(bundle: bundle, frameworks: $0) } ?? false
    }

    static func hasChromium(bundle: URL, frameworks names: [String]) -> Bool {
        hasChromium(frameworks: names) || hasBrandedChromium(bundle: bundle, frameworks: names)
    }

    static func hasBrandedChromium(bundle: URL, frameworks names: [String]) -> Bool {
        let directory = bundle.appendingPathComponent("Contents/Frameworks", isDirectory: true)
        let suffix = " Framework.framework"
        return names.contains { name in
            guard name.hasSuffix(suffix), name.count > suffix.count else { return false }
            let helper = "Helpers/\(name.dropLast(suffix.count)) Helper.app"
            let versions = directory.appendingPathComponent(name).appendingPathComponent("Versions", isDirectory: true)
            let entries = (try? FileManager.default.contentsOfDirectory(atPath: versions.path)) ?? []
            return entries.contains { entry in
                let helperApp = versions.appendingPathComponent(entry).appendingPathComponent(helper)
                return isChromiumVersion(entry) && FileManager.default.fileExists(atPath: helperApp.path)
            }
        }
    }

    static func isChromiumVersion(_ name: String) -> Bool {
        let parts = name.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }
    }

    static func hasChromium(frameworks names: [String]) -> Bool {
        names.contains { name in
            guard !frameworks.contains(name), !webViewFrameworks.contains(name),
                !frameworkNameParts.contains(where: { name.contains($0) })
            else { return true }
            guard name.hasSuffix(" Framework.framework") else { return false }
            let stem = name.dropLast(" Framework.framework".count)
            return browserFrameworks.contains { stem == $0 || stem.hasPrefix($0 + " ") }
        }
    }

    public static func hasElectron(bundle: URL) -> Bool {
        let framework = bundle.appendingPathComponent("Contents/Frameworks", isDirectory: true).appendingPathComponent(electronFramework)
        return FileManager.default.fileExists(atPath: framework.path)
    }

    static func hasWebView(frameworks names: [String]) -> Bool {
        !names.contains(electronFramework) && names.contains(where: webViewFrameworks.contains)
    }

    public final class Known: @unchecked Sendable {
        public static let retry: TimeInterval = 30
        static let helpersRetry: TimeInterval = 2
        static let quickHelperLooks = 5
        private struct Kind {
            var chromium: Bool
            var electron: Bool
            var webView = false
            static let neither = Kind(chromium: false, electron: false)
        }
        private let lock = NSLock()
        private var apps: [String: Kind] = [:]
        private var missing: [String: TimeInterval] = [:]
        private var external: [String: (bundle: URL, looks: Int)] = [:]
        public let branded: BrandedChromium
        private let locate: (String) -> URL?
        private let listFrameworks: (URL) -> [String]?
        private let onInternalVolume: (URL) -> Bool
        private let helperPaths: (String) -> [String]
        private let retry: TimeInterval
        private let now: () -> TimeInterval

        public init(
            retry: TimeInterval = Known.retry, now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
            listFrameworks: @escaping (_ bundle: URL) -> [String]? = BrandedChromium.frameworkNames(in:),
            onInternalVolume: @escaping (_ bundle: URL) -> Bool = { Mounts().isInternal($0.path) },
            helperPaths: @escaping (_ bundleID: String) -> [String] = ChromiumHelpers.helperPaths(of:),
            locate: @escaping (String) -> URL?
        ) {
            (self.retry, self.now, self.listFrameworks, self.locate) = (retry, now, listFrameworks, locate)
            (self.onInternalVolume, self.helperPaths) = (onInternalVolume, helperPaths)
            branded = BrandedChromium(retry: retry, now: now)
        }

        public func isChromium(_ bundleID: String?) -> Bool { kind(of: bundleID).chromium }

        public func isElectron(_ bundleID: String?) -> Bool { kind(of: bundleID).electron }

        public func isWebViewHost(_ bundleID: String?) -> Bool { kind(of: bundleID).webView }

        public func wakesWithEnhancedUserInterface(_ bundleID: String?) -> Bool {
            guard let bundleID, !bundleID.isEmpty else { return false }
            return ChromiumApps.isBrowser(bundleID) || isWebViewHost(bundleID)
        }

        func unnamed(_ bundleID: String?) -> String? {
            _ = kind(of: bundleID)
            return bundleID.flatMap { id in lock.withLock { apps[id] == nil } ? id : nil }
        }

        private func kind(of bundleID: String?) -> Kind {
            guard let bundleID, !bundleID.isEmpty else { return .neither }
            let time = now()
            let known: Kind? = lock.withLock {
                if let known = apps[bundleID] { return known }
                if let looked = missing[bundleID], time - looked < retry { return .neither }
                return nil
            }
            if let known { return known }
            if let chromium = branded.isChromium(bundleID) { return Kind(chromium: chromium, electron: false) }
            let found: Kind
            if ChromiumApps.isBrowser(bundleID) || ChromiumApps.otherApps.contains(bundleID) {
                found = Kind(chromium: true, electron: false)
            } else if let bundle = locate(bundleID) {
                let looks = lock.withLock { external[bundleID].flatMap { $0.bundle == bundle ? $0.looks : nil } }
                guard looks == nil, onInternalVolume(bundle) else {
                    lock.withLock { external[bundleID] = (bundle, (looks ?? 0) + 1) }
                    guard !ChromiumApps.brandedChats.contains(bundleID.lowercased()) else {
                        lock.withLock { missing[bundleID] = time }
                        branded.fail(bundleID, at: time)
                        return .neither
                    }
                    let helpers = ChromiumHelpers(helperPaths: helperPaths(bundleID))
                    guard helpers.chromium else {
                        let wait = (looks ?? 0) + 1 < Self.quickHelperLooks ? min(Self.helpersRetry, retry) : retry
                        lock.withLock { missing[bundleID] = time - (retry - wait) }
                        return .neither
                    }
                    let kind = Kind(chromium: true, electron: helpers.electron, webView: helpers.webView)
                    lock.withLock { (apps[bundleID], missing[bundleID]) = (kind, nil) }
                    return kind
                }
                let listed = listFrameworks(bundle)
                guard let names = listed, ChromiumApps.hasChromium(frameworks: names) else {
                    return lock.withLock { apps[bundleID] }
                        ?? Kind(chromium: branded.isChromium(bundleID, in: bundle, listed: listed, at: time), electron: false)
                }
                found = Kind(
                    chromium: ChromiumApps.hasChromium(bundle: bundle, frameworks: names),
                    electron: names.contains(ChromiumApps.electronFramework),
                    webView: ChromiumApps.hasWebView(frameworks: names))
            } else {
                lock.withLock { missing[bundleID] = time }
                branded.fail(bundleID, at: time)
                return .neither
            }
            lock.withLock { (apps[bundleID], missing[bundleID]) = (found, nil) }
            return found
        }
    }
}

extension ChromiumApps {
    public enum KeyMark: Equatable, Sendable {
        case selection(NSRange, String)
        case character(NSRange, String)
        case space
    }

    static let characterWindow = 32

    public static func keyMark(caret: NSRange, read: (NSRange) -> String?) -> KeyMark? {
        guard caret.location != NSNotFound, caret.length != NSNotFound else { return nil }
        if caret.length > 0 {
            guard let text = read(caret), (text as NSString).length == caret.length else { return nil }
            return .selection(caret, text)
        }
        guard caret.location > 0 else { return .space }
        let window = NSRange(location: max(caret.location - characterWindow, 0), length: min(caret.location, characterWindow))
        guard let text = read(window).map({ $0 as NSString }), text.length == window.length else { return nil }
        let last = text.rangeOfComposedCharacterSequence(at: text.length - 1)
        guard last.location > 0 || window.location == 0 else { return nil }
        let character = text.substring(with: last)
        guard character != "\u{FFFD}" else { return nil }
        if character.count == 1, let first = character.first, Composer.zeroWidthFillers.contains(first) { return .space }
        return .character(NSRange(location: window.location + last.location, length: last.length), character)
    }
}
