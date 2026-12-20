import AllInOneIMECore
import Foundation

public enum ChromiumApps {
    static let electronFramework = "Electron Framework.framework"
    static let frameworks: Set<String> = [electronFramework, "Chromium Embedded Framework.framework"]
    static let webViewFrameworks: Set<String> = ["MSWebView2.framework"]
    static let frameworkNameParts = ["Chromium", "CEF", "libcef", "mmmojo", "mojo_core"]
    static let browserFrameworks = ["Google Chrome", "Chromium", "Microsoft Edge", "Brave Browser", "Arc", "Vivaldi", "Opera",
                                    "Yandex", "Whale"]

    public static let browsers = ChromiumBrowsers.ids

    public static func isBrowser(_ bundleID: String) -> Bool { ChromiumBrowsers.contains(bundleID) }

    static let otherApps: Set<String> = ["com.tencent.xinWeChat"]

    public static func frameworkNames(in bundle: URL) -> [String]? {
        try? FileManager.default.contentsOfDirectory(atPath: bundle.appendingPathComponent("Contents/Frameworks", isDirectory: true).path)
    }

    public static func hasChromium(bundle: URL) -> Bool {
        frameworkNames(in: bundle).map { hasChromium(bundle: bundle, frameworks: $0) } ?? false
    }

    static func hasChromium(bundle: URL, frameworks names: [String]) -> Bool {
        hasChromium(frameworks: names) || hasBrandedChromium(bundle: bundle, frameworks: names)
    }

    public static func hasBrandedChromium(bundle: URL, frameworks names: [String]) -> Bool {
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

    private static func isChromiumVersion(_ name: String) -> Bool {
        let parts = name.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }
    }

    static func hasChromium(frameworks names: [String]) -> Bool {
        names.contains { name in
            guard !frameworks.contains(name), !webViewFrameworks.contains(name),
                  !frameworkNameParts.contains(where: { name.contains($0) }) else { return true }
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
        private struct Kind {
            var chromium: Bool
            var electron: Bool
            var webView = false
            static let neither = Kind(chromium: false, electron: false)
        }
        private let lock = NSLock()
        private var apps: [String: Kind] = [:]
        private var pending: [String: Kind] = [:]
        private var missing: [String: TimeInterval] = [:]
        private var started: Set<String> = []
        private let locate: (String) -> URL?
        private let listFrameworks: (URL) -> [String]?
        private let brandedChromium: (URL, [String]) -> Bool
        private let retry: TimeInterval
        private let now: () -> TimeInterval

        public init(retry: TimeInterval = Known.retry, now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
                    listFrameworks: @escaping (_ bundle: URL) -> [String]? = ChromiumApps.frameworkNames(in:),
                    brandedChromium: @escaping (_ bundle: URL, _ frameworks: [String]) -> Bool = ChromiumApps.hasBrandedChromium(bundle:frameworks:),
                    locate: @escaping (String) -> URL?) {
            (self.retry, self.now, self.listFrameworks, self.brandedChromium, self.locate) = (retry, now, listFrameworks, brandedChromium, locate)
        }

        public func isChromium(_ bundleID: String?) -> Bool { kind(of: bundleID).chromium }

        public func isElectron(_ bundleID: String?) -> Bool { kind(of: bundleID).electron }

        public func isWebViewHost(_ bundleID: String?) -> Bool { kind(of: bundleID).webView }

        public func wakesWithEnhancedUserInterface(_ bundleID: String?) -> Bool {
            guard let bundleID, !bundleID.isEmpty else { return false }
            return ChromiumApps.isBrowser(bundleID) || isWebViewHost(bundleID)
        }

        public func prefetch(_ bundleID: String?) {
            guard let bundleID, !bundleID.isEmpty, !ChromiumApps.isBrowser(bundleID), !ChromiumApps.otherApps.contains(bundleID) else { return }
            let time = now()
            let skip = lock.withLock { apps[bundleID] != nil || pending[bundleID] != nil || missing[bundleID].map { time - $0 < retry } == true }
            guard !skip else { return }
            DispatchQueue.global(qos: .utility).async { [self] in _ = resolve(bundleID, time: time, inline: true) }
        }

        private static func onMainThread() -> Bool { pthread_main_np() != 0 }

        private func kind(of bundleID: String?) -> Kind {
            guard let bundleID, !bundleID.isEmpty else { return .neither }
            let time = now()
            let known: Kind? = lock.withLock {
                if let known = apps[bundleID] ?? pending[bundleID] { return known }
                if let looked = missing[bundleID], time - looked < retry { return .neither }
                return nil
            }
            if let known { return known }
            if ChromiumApps.isBrowser(bundleID) || ChromiumApps.otherApps.contains(bundleID) {
                let found = Kind(chromium: true, electron: false)
                lock.withLock { (apps[bundleID], missing[bundleID]) = (found, nil) }
                return found
            }
            return resolve(bundleID, time: time, inline: !Self.onMainThread())
        }

        private func resolve(_ bundleID: String, time: TimeInterval, inline: Bool) -> Kind {
            guard let bundle = locate(bundleID) else {
                lock.withLock { missing[bundleID] = time }
                return .neither
            }
            let names = listFrameworks(bundle) ?? []
            let old = Kind(chromium: ChromiumApps.hasChromium(frameworks: names),
                           electron: names.contains(ChromiumApps.electronFramework),
                           webView: ChromiumApps.hasWebView(frameworks: names))
            let start: Bool = lock.withLock {
                if old.chromium { (apps[bundleID], missing[bundleID]) = (old, nil); return false }
                guard started.insert(bundleID).inserted else { return false }
                pending[bundleID] = old
                return true
            }
            guard start else { return lock.withLock { apps[bundleID] ?? pending[bundleID] } ?? old }
            let finish = { [self] in
                var found = old
                found.chromium = brandedChromium(bundle, names)
                lock.withLock { (apps[bundleID], pending[bundleID], missing[bundleID]) = (found, nil, nil) }
                return found
            }
            guard inline else {
                DispatchQueue.global(qos: .utility).async { _ = finish() }
                return old
            }
            return finish()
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
