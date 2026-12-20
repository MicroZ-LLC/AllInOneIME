import AllInOneIMECore
import Foundation

/// Apps built on Chromium or Electron (Slack, VS Code, Claude, Chrome, Edge, Brave, Arc, WeChat …): their text fields
/// are a web page's, and Chromium gives the page a key the input method took as a key down of its own (its keyCode, not
/// 229) unless the field has marked text before or after the key, or more than one character goes in during it with no
/// range. Slack's composer sent its message on a Return that put a suggestion row in, and moved its caret (or the
/// focus) on the ↓ and ↑ that chose one (0.6.7.2's and 0.6.7.3's Electron harness measured it); WeChat's message box
/// kept the first pinyin letter typed ("c测试" for ceshi, #193). Only there does the input method keep such a key from
/// the app (`AllInOneIMEInputController.markRow`); other fields (AppKit's, WebKit's) never act on a key the input
/// method took. Only an Electron app (`hasElectron`: Slack, Obsidian, VS Code) has its accessibility
/// tree woken for its focused element (`AllInOneIMEInputController.wakesTree`); a browser, a CEF app or WeChat never.
/// A third kind is a web view host (`hasWebView`: Microsoft Teams, on Microsoft's Chromium web view): no browser and no
/// Electron app, its fields a Chromium page's all the same, and its tree built only with `AXEnhancedUserInterface` on,
/// as a browser's is (`Known.wakesWithEnhancedUserInterface`); Electron's `AXManualAccessibility` does nothing there.
public enum ChromiumApps {
    /// Electron's framework, in an Electron app's Contents/Frameworks.
    static let electronFramework = "Electron Framework.framework"
    /// Frameworks in an app's Contents/Frameworks that make it one: Electron's and the Chromium Embedded Framework's.
    static let frameworks: Set<String> = [electronFramework, "Chromium Embedded Framework.framework"]
    /// Frameworks in an app's Contents/Frameworks that make it a web view host: Microsoft's Chromium web view (WebView2,
    /// Microsoft Teams's). By its whole name, as written.
    static let webViewFrameworks: Set<String> = ["MSWebView2.framework"]
    /// What in the name of anything else in Contents/Frameworks (a framework, a library) makes it one too: Chromium's
    /// or the Chromium Embedded Framework's under another name ("CEF.framework", "libcef.dylib"), or Chromium's Mojo
    /// (WeChat's "libmmmojo.dylib"). As written, case and all: "PlaceFramework" has no CEF in it.
    static let frameworkNameParts = ["Chromium", "CEF", "libcef", "mmmojo", "mojo_core"]
    /// A Chromium browser's framework, "<name> Framework.framework" or "<name> <channel> Framework.framework" (Google
    /// Chrome's, Microsoft Edge Beta's …), by its name.
    static let browserFrameworks = ["Google Chrome", "Chromium", "Microsoft Edge", "Brave Browser", "Arc", "Vivaldi", "Opera",
                                    "Yandex", "Whale"]

    /// The Chromium browsers by bundle id, their beta, dev and nightly builds too (`ChromiumBrowsers`: the session tells
    /// them as well). A web app one of them installed ("Install page as app") is "<its id>.app.<the app's>".
    public static let browsers = ChromiumBrowsers.ids

    /// Whether `bundleID` is one of `browsers`, or a web app of one.
    public static func isBrowser(_ bundleID: String) -> Bool { ChromiumBrowsers.contains(bundleID) }

    /// Apps other than the browsers whose fields are a Chromium page's, by bundle id: told so even where their bundle
    /// isn't found. WeChat's (#193).
    static let otherApps: Set<String> = ["com.tencent.xinWeChat"]

    /// The names in the app at `bundle`'s (its .app) Contents/Frameworks; nil where it can't be listed.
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

    /// Whether the app at `bundle` (its .app) is an Electron app: Electron's framework (`electronFramework`) in its
    /// Contents/Frameworks. Not a Chromium browser's framework, not the Chromium Embedded Framework, not WeChat's.
    public static func hasElectron(bundle: URL) -> Bool {
        let framework = bundle.appendingPathComponent("Contents/Frameworks", isDirectory: true).appendingPathComponent(electronFramework)
        return FileManager.default.fileExists(atPath: framework.path)
    }

    /// Whether `names` (an app's Contents/Frameworks, listed once for every kind: `Known`) make it a web view host: one
    /// of `webViewFrameworks` there and not Electron's (an Electron app stays one, whatever else it carries).
    static func hasWebView(frameworks names: [String]) -> Bool {
        !names.contains(electronFramework) && names.contains(where: webViewFrameworks.contains)
    }

    /// Whether apps are Chromium's or Electron's (`isChromium`), and whether they are Electron's (`isElectron`), by
    /// bundle id: a known browser (`isBrowser`) or other app (`otherApps`) is Chromium's and no Electron app, its bundle
    /// never looked for; any other app by its bundle (`hasChromium`, `hasElectron`, `hasWebView`), found by `locate` (the
    /// app running with that id, else where Launch Services has it) once, its Contents/Frameworks listed once for every
    /// kind (`listFrameworks`); each answer kept for good. An app not found is no for now, and nothing kept: it is looked
    /// for again once `retry` seconds have gone (`now`, the system's uptime), so an app installed or moved since is told,
    /// a key costing no look-up meanwhile. A field that tells none: no. Any thread.
    public final class Known: @unchecked Sendable {
        /// How long an app not found stays no before it is looked for again.
        public static let retry: TimeInterval = 30
        /// What an app was told to be, once found.
        private struct Kind {
            var chromium: Bool
            var electron: Bool
            /// A web view host (`hasWebView`): never a browser, an Electron app or one of `otherApps`.
            var webView = false
            /// No app told, or not found: neither, for now.
            static let neither = Kind(chromium: false, electron: false)
        }
        private let lock = NSLock()
        private var apps: [String: Kind] = [:]
        /// The apps not found, and when each was looked for.
        private var missing: [String: TimeInterval] = [:]
        private let locate: (String) -> URL?
        /// The names in a bundle's Contents/Frameworks (`ChromiumApps.frameworkNames(in:)`; nil: it can't be listed).
        private let listFrameworks: (URL) -> [String]?
        private let retry: TimeInterval
        private let now: () -> TimeInterval

        public init(retry: TimeInterval = Known.retry, now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
                    listFrameworks: @escaping (_ bundle: URL) -> [String]? = ChromiumApps.frameworkNames(in:),
                    locate: @escaping (String) -> URL?) {
            (self.retry, self.now, self.listFrameworks, self.locate) = (retry, now, listFrameworks, locate)
        }

        public func isChromium(_ bundleID: String?) -> Bool { kind(of: bundleID).chromium }

        /// Whether the app is an Electron app, whose accessibility tree is woken: never a Chromium browser or WeChat,
        /// whatever bundle would be found for it.
        public func isElectron(_ bundleID: String?) -> Bool { kind(of: bundleID).electron }

        /// Whether the app is a web view host (`ChromiumApps.hasWebView`: Microsoft Teams): Chromium's, no browser and no
        /// Electron app.
        public func isWebViewHost(_ bundleID: String?) -> Bool { kind(of: bundleID).webView }

        /// Whether the app builds its accessibility tree only with `AXEnhancedUserInterface` on, so a read the user asked
        /// for turns it on first and off again after (`PageContextReader.wake`, `release`): a Chromium browser (a web app
        /// of one too) or a web view host. Never an Electron app (woken with `AXManualAccessibility`, once), WeChat or a
        /// CEF app. The one rule every such read asks.
        public func wakesWithEnhancedUserInterface(_ bundleID: String?) -> Bool {
            guard let bundleID, !bundleID.isEmpty else { return false }
            return ChromiumApps.isBrowser(bundleID) || isWebViewHost(bundleID)
        }

        /// What the app is, as told once found (`neither` where it can't be told: no id, not found).
        private func kind(of bundleID: String?) -> Kind {
            guard let bundleID, !bundleID.isEmpty else { return .neither }
            let time = now()
            let known: Kind? = lock.withLock {
                if let known = apps[bundleID] { return known }
                if let looked = missing[bundleID], time - looked < retry { return .neither }
                return nil
            }
            if let known { return known }
            let found: Kind
            if ChromiumApps.isBrowser(bundleID) || ChromiumApps.otherApps.contains(bundleID) {
                found = Kind(chromium: true, electron: false)
            } else if let bundle = locate(bundleID) {
                let names = listFrameworks(bundle) ?? []
                found = Kind(chromium: ChromiumApps.hasChromium(bundle: bundle, frameworks: names),
                             electron: names.contains(ChromiumApps.electronFramework),
                             webView: ChromiumApps.hasWebView(frameworks: names))
            } else {
                lock.withLock { missing[bundleID] = time }
                return .neither
            }
            lock.withLock { (apps[bundleID], missing[bundleID]) = (found, nil) }
            return found
        }
    }
}

extension ChromiumApps {
    /// What a key the input method takes and puts nothing in (↓ ↑ → Esc on the rows, ⌃V opening clipboard history) is
    /// marked with during it in such an app's field, so its page gets the key as the input method's (229) and acts on none
    /// of it (`AllInOneIMEInputController.markBeforeCaret`): text that is there marked in its own place and committed as it
    /// was once the key is done, or a space taken out again.
    public enum KeyMark: Equatable, Sendable {
        /// The selection, its text as read back: committed, it is the same text with the caret after it.
        case selection(NSRange, String)
        /// The character before the caret, whole: a surrogate pair (an emoji), a letter with its accents, an emoji with
        /// its modifiers (the composed character sequence that ends at the caret).
        case character(NSRange, String)
        /// Nothing before the caret (the field's start): a space marked at the caret.
        case space
    }

    /// The most UTF-16 units read back before the caret for the character there: an emoji family takes 11, a region's
    /// flag 14; Chromium's view reads back 100 characters around the selection.
    static let characterWindow = 32

    /// What a key is marked with in a field whose selection (or caret) is `caret`, `read` giving its text in a range back
    /// (nil: it doesn't). Nil where nothing can be marked safely: the field tells no caret, or doesn't read back the
    /// selection or the whole character before the caret (half of one outside the Basic Multilingual Plane reads back as
    /// U+FFFD).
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
        // One that starts where the window does may start further back.
        guard last.location > 0 || window.location == 0 else { return nil }
        let character = text.substring(with: last)
        guard character != "\u{FFFD}" else { return nil }
        if character.count == 1, let first = character.first, Composer.zeroWidthFillers.contains(first) { return .space }
        return .character(NSRange(location: window.location + last.location, length: last.length), character)
    }
}
