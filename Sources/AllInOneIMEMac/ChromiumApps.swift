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
    static let brandedChats: Set<String> = ["com.larksuite.larkapp", "com.electron.lark", "com.bytedance.lark", "com.bytedance.macos.feishu"]

    public static func frameworkNames(in bundle: URL) -> [String]? {
        let path = bundle.appendingPathComponent("Contents/Frameworks", isDirectory: true).path
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isFolder), isFolder.boolValue else { return [] }
        return try? FileManager.default.contentsOfDirectory(atPath: path)
    }

    public static func hasChromium(bundle: URL) -> Bool {
        frameworkNames(in: bundle).map { hasChromium(bundle: bundle, frameworks: $0) } ?? false
    }

    static func hasChromium(bundle: URL, frameworks names: [String]) -> Bool {
        hasChromium(frameworks: names) || hasBrandedChromium(bundle: bundle, frameworks: names) == true
    }

    static func hasBrandedChromium(bundle: URL, frameworks names: [String]) -> Bool? {
        let directory = bundle.appendingPathComponent("Contents/Frameworks", isDirectory: true)
        let suffix = " Framework.framework"
        var allListed = true
        let found = names.contains { name in
            guard name.hasSuffix(suffix), name.count > suffix.count else { return false }
            let helper = "Helpers/\(name.dropLast(suffix.count)) Helper.app"
            let versions = directory.appendingPathComponent(name).appendingPathComponent("Versions", isDirectory: true)
            guard FileManager.default.fileExists(atPath: versions.path) else { return false }
            guard let entries = try? FileManager.default.contentsOfDirectory(atPath: versions.path) else {
                allListed = false
                return false
            }
            return entries.contains { entry in
                let helperApp = versions.appendingPathComponent(entry).appendingPathComponent(helper)
                return isChromiumVersion(entry) && FileManager.default.fileExists(atPath: helperApp.path)
            }
        }
        return found ? true : allListed ? false : nil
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

    static func mayBeBranded(frameworks names: [String]) -> Bool {
        names.contains { $0.hasSuffix(" Framework.framework") && $0.count > " Framework.framework".count }
    }

    public final class Known: @unchecked Sendable {
        public static let retry: TimeInterval = 30
        private static let probeWait: TimeInterval = 1
        private struct Kind {
            var chromium: Bool
            var electron: Bool
            var webView = false
            var branded = false
            var unprobed: (bundle: URL, names: [String])?
            static let neither = Kind(chromium: false, electron: false)
        }
        private let lock = NSLock()
        private var apps: [String: Kind] = [:]
        private var missing: [String: TimeInterval] = [:]
        private var probing: Set<String> = []
        private var unlisted: Set<String> = []
        private let locate: (String) -> URL?
        private let listFrameworks: (URL) -> [String]?
        private let onInternalVolume: (URL) -> Bool
        private let retry: TimeInterval
        private let now: () -> TimeInterval

        public init(retry: TimeInterval = Known.retry, now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
                    listFrameworks: @escaping (_ bundle: URL) -> [String]? = ChromiumApps.frameworkNames(in:),
                    onInternalVolume: @escaping (_ bundle: URL) -> Bool = { Mounts().isInternal($0.path) },
                    locate: @escaping (String) -> URL?) {
            (self.retry, self.now, self.listFrameworks, self.locate) = (retry, now, listFrameworks, locate)
            self.onInternalVolume = onInternalVolume
        }

        public func isChromium(_ bundleID: String?) -> Bool {
            let kind = kind(of: bundleID)
            return kind.chromium || kind.unprobed != nil
        }

        public func isElectron(_ bundleID: String?) -> Bool { kind(of: bundleID).electron }

        public func isWebViewHost(_ bundleID: String?) -> Bool { kind(of: bundleID).webView }

        public func isBrandedChromium(_ bundleID: String?) -> Bool { kind(of: bundleID).branded }

        public func wakesWithEnhancedUserInterface(_ bundleID: String?) -> Bool {
            guard let bundleID, !bundleID.isEmpty else { return false }
            let kind = kind(of: bundleID)
            return ChromiumApps.isBrowser(bundleID) || kind.webView || kind.branded
        }

        public func isUnsettled(_ bundleID: String?) -> Bool {
            guard let bundleID, !bundleID.isEmpty else { return false }
            let kind = kind(of: bundleID)
            return kind.unprobed != nil || lock.withLock { unlisted.contains(bundleID) }
        }

        public func listingFailed(_ bundleID: String?) -> Bool {
            guard let bundleID, !bundleID.isEmpty else { return false }
            _ = kind(of: bundleID)
            let time = now()
            return lock.withLock { unlisted.contains(bundleID) && missing[bundleID].map { time - $0 < retry } == true }
        }

        public func warm(_ bundleID: String?) {
            guard let bundleID, !bundleID.isEmpty else { return }
            DispatchQueue.global(qos: .utility).async { [self] in _ = kind(of: bundleID) }
        }

        private func kind(of bundleID: String?) -> Kind {
            guard let bundleID, !bundleID.isEmpty else { return .neither }
            let time = now()
            let known: Kind? = lock.withLock {
                if let known = apps[bundleID] { return known }
                if let looked = missing[bundleID], time - looked < retry { return .neither }
                return nil
            }
            if let known { return settled(bundleID, known) }
            let found: Kind
            if ChromiumApps.isBrowser(bundleID) || ChromiumApps.otherApps.contains(bundleID) {
                found = Kind(chromium: true, electron: false)
            } else if let bundle = locate(bundleID) {
                guard onInternalVolume(bundle) else {
                    return failed(bundleID, time, unsettled: ChromiumApps.brandedChats.contains(bundleID.lowercased()))
                }
                guard let names = listFrameworks(bundle) else {
                    return failed(bundleID, time)
                }
                found = cheapKind(bundle: bundle, names: names)
            } else {
                return failed(bundleID, time)
            }
            let stored = lock.withLock { () -> Kind in
                missing[bundleID] = nil
                unlisted.remove(bundleID)
                if let existing = apps[bundleID] { return existing }
                apps[bundleID] = found
                return found
            }
            return settled(bundleID, stored)
        }

        private func failed(_ bundleID: String, _ time: TimeInterval, unsettled: Bool = true) -> Kind {
            let cached = lock.withLock { () -> Kind? in
                if let cached = apps[bundleID] { return cached }
                missing[bundleID] = time
                if unsettled { unlisted.insert(bundleID) } else { unlisted.remove(bundleID) }
                return nil
            }
            return cached.map { settled(bundleID, $0) } ?? .neither
        }

        private func settled(_ bundleID: String, _ kind: Kind) -> Kind {
            guard kind.unprobed != nil else { return kind }
            guard Thread.isMainThread else { return claim(bundleID) ? finishProbe(bundleID, kind) : afterProbe(bundleID, kind) }
            if claim(bundleID) { DispatchQueue.global(qos: .userInitiated).async { [self] in _ = finishProbe(bundleID, kind) } }
            return kind
        }

        private func afterProbe(_ bundleID: String, _ kind: Kind) -> Kind {
            let limit = ProcessInfo.processInfo.systemUptime + Self.probeWait
            while lock.withLock({ probing.contains(bundleID) }) {
                guard ProcessInfo.processInfo.systemUptime < limit else { return kind }
                // swiftlint:disable:next blocking_call - never the main thread: the caller checked
                Thread.sleep(forTimeInterval: 0.005)
            }
            return lock.withLock { apps[bundleID] } ?? kind
        }

        private func cheapKind(bundle: URL, names: [String]) -> Kind {
            var kind = Kind(chromium: ChromiumApps.hasChromium(frameworks: names),
                            electron: names.contains(ChromiumApps.electronFramework),
                            webView: ChromiumApps.hasWebView(frameworks: names))
            if !kind.chromium, !kind.webView, ChromiumApps.mayBeBranded(frameworks: names) { kind.unprobed = (bundle, names) }
            return kind
        }

        private func claim(_ bundleID: String) -> Bool {
            let time = now()
            return lock.withLock {
                guard apps[bundleID]?.unprobed != nil, missing[bundleID].map({ time - $0 >= retry }) ?? true else { return false }
                return probing.insert(bundleID).inserted
            }
        }

        private func finishProbe(_ bundleID: String, _ cheap: Kind) -> Kind {
            guard let pending = cheap.unprobed else { return cheap }
            guard let branded = ChromiumApps.hasBrandedChromium(bundle: pending.bundle, frameworks: pending.names) else {
                let time = now()
                lock.withLock {
                    missing[bundleID] = time
                    unlisted.insert(bundleID)
                    probing.remove(bundleID)
                }
                return cheap
            }
            var found = cheap
            (found.branded, found.chromium, found.unprobed) = (branded, branded, nil)
            lock.withLock {
                apps[bundleID] = found
                missing[bundleID] = nil
                unlisted.remove(bundleID)
                probing.remove(bundleID)
            }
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
