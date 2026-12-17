import AllInOneIMEMac
import AllInOneIMETestSupport
import Foundation
import Testing

// Acceptance tests for 0.7.9's Addendum 2, R10, written from the spec by a separate agent (AGENTS.md rule 11): the
// implementer never edits this file; if a test looks wrong, say so in the PR.
//
// R10. `ChromiumApps` lists an app's `Contents/Frameworks` once per app for all three kinds (browser by id needs no
//      listing; Electron; web view host), not twice.
//
// THIS FILE DOESN'T COMPILE UNTIL THE SEAM BELOW EXISTS (on purpose: the reproduction of R10). `ChromiumApps` lists the
// folder with `FileManager.default` itself (`hasChromium(bundle:)` and `hasWebView(bundle:)` each list it, so `Known`
// lists every app found twice), and nothing a test can observe counts a folder's listing. The seam these tests ask
// for, on `ChromiumApps.Known`, beside `locate`:
//
//     public init(retry: TimeInterval = Known.retry,
//                 now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
//                 listFrameworks: @escaping (_ bundle: URL) -> [String]? = <the names in bundle's Contents/Frameworks>,
//                 locate: @escaping (String) -> URL?)
//
// `listFrameworks` is given the bundle `locate` found (its .app) and answers the names in its Contents/Frameworks (nil:
// it can't be listed); `Known` lists through it alone, once per app found, and tells an app Chromium's and a web view
// host from what it answers. An Electron app may still be told by its framework's path (`hasElectron(bundle:)`, a look
// at one path, not a listing): every bundle here has on disk the Electron framework its listing names. The default lists
// the folder as today; the calls that give no `listFrameworks` (`ChromiumApps.Known(now:) { … }`, the input method's
// own) compile as they are.
//
// How: bundles made up in a temporary folder, as WebViewApps079AcceptanceTests makes them, found by id; what the seam
// lists for each is the test's, counted per bundle. Where what is on disk and what is listed differ, the kinds follow
// the listing: what the folder would show to another listing is never read.

struct WebViewApps079ListingTests {
    /// Apps by bundle id, each with a bundle made up in a temporary folder (or none: not found), what the seam lists for
    /// each bundle (counted), and a clock.
    final class World: @unchecked Sendable {
        let folder: URL
        private let lock = NSLock()
        var bundles: [String: URL] = [:]
        /// What a bundle's listing answers, by the bundle's path.
        var listing: [String: [String]] = [:]
        /// The bundles listed, by path, a line per listing.
        private var listedPaths: [String] = []
        var now: TimeInterval = 1000

        init() throws {
            folder = TestScratch.temporary("webview-listing-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }

        func remove() { try? FileManager.default.removeItem(at: folder) }

        static func path(_ url: URL) -> String { url.standardizedFileURL.path }

        /// A bundle `name`.app found for `id` from now on, with `onDisk` in its Contents/Frameworks (the folder there, if
        /// empty), whose listing answers `listed` (`onDisk`, where not given).
        @discardableResult
        func install(_ id: String, _ name: String, onDisk: [String], listed: [String]? = nil) throws -> URL {
            let app = folder.appendingPathComponent(name + ".app", isDirectory: true)
            try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents/Frameworks"), withIntermediateDirectories: true)
            for name in onDisk {
                try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents/Frameworks/" + name),
                                                        withIntermediateDirectories: true)
            }
            lock.withLock {
                bundles[id] = app
                listing[Self.path(app)] = listed ?? onDisk
            }
            return app
        }

        /// The seam's listing: counted, answered from `listing`.
        func list(_ bundle: URL) -> [String]? {
            lock.withLock {
                listedPaths.append(Self.path(bundle))
                return listing[Self.path(bundle)]
            }
        }

        /// How often `id`'s bundle was listed.
        func listings(of id: String) -> Int {
            lock.withLock { bundles[id].map { bundle in listedPaths.filter { $0 == Self.path(bundle) }.count } ?? 0 }
        }

        var allListings: [String] { lock.withLock { listedPaths } }

        /// A `ChromiumApps.Known` that finds this world's bundles and lists them through the seam, on this world's clock.
        func known() -> ChromiumApps.Known {
            ChromiumApps.Known(now: { self.now }, listFrameworks: { self.list($0) }) { id in
                self.lock.withLock { self.bundles[id] }
            }
        }
    }

    /// Every question `Known` answers of an app, twice.
    static func askEverything(_ known: ChromiumApps.Known, _ id: String) {
        for _ in 0..<2 {
            _ = known.isChromium(id)
            _ = known.isElectron(id)
            _ = known.isWebViewHost(id)
            _ = known.wakesWithEnhancedUserInterface(id)
        }
    }

    /// Apps of every kind the spec names, by id, and what is in their Contents/Frameworks (on disk and listed alike).
    static let apps: [(id: String, name: String, frameworks: [String])] = [
        ("com.microsoft.teams2", "Teams-like", ["MSWebView2.framework"]),
        ("com.example.webview", "WebView-like", ["Placeholder.framework", "MSWebView2.framework", "libPlaceholder.dylib"]),
        ("com.hnc.Discord", "Discord-like", ["Electron Framework.framework", "Squirrel.framework"]),
        ("com.example.electronwebview", "ElectronWebView-like", ["Electron Framework.framework", "MSWebView2.framework"]),
        ("com.example.cef", "CEF-like", ["Chromium Embedded Framework.framework"]),
        ("us.zoom.xos", "Zoom-like", ["ZoomCefHelper.app"]),
        ("com.example.mojo", "Mojo-like", ["ProtobufLite.framework", "libmmmojo.dylib"]),
        ("net.whatsapp.WhatsApp", "WhatsApp-like", ["Placeholder.framework"]),
    ]

    /// Told by their id: never listed. Chromium browsers (a web app of one too) and WeChat, each found with a web view
    /// host's bundle all the same.
    static let byID = ["com.google.Chrome", "com.microsoft.edgemac", "com.brave.Browser", "com.google.Chrome.app.abcdefghijklmnop",
                       "com.tencent.xinWeChat"]

    /// A web view host, an Electron app (with MSWebView2.framework beside Electron's too), a CEF or Mojo app, Zoom and a
    /// native app: each bundle listed once, however often and whatever `Known` is asked of it. A browser or WeChat, told
    /// by its id: never.
    @Test func r10_eachAppsFrameworksAreListedOnceForEveryKind() throws {
        let world = try World()
        defer { world.remove() }
        for app in Self.apps { try world.install(app.id, app.name, onDisk: app.frameworks) }
        for id in Self.byID { try world.install(id, "ByID-\(id)", onDisk: ["MSWebView2.framework"]) }
        let known = world.known()
        for id in Self.apps.map(\.id) + Self.byID { Self.askEverything(known, id) }
        for app in Self.apps {
            #expect(world.listings(of: app.id) == 1, "\(app.id)'s Contents/Frameworks listed \(world.listings(of: app.id)) times, not once")
        }
        for id in Self.byID {
            #expect(world.listings(of: id) == 0, "\(id), told by its id, had its Contents/Frameworks listed")
        }
        #expect(world.allListings.count == Self.apps.count, "listings: \(world.allListings)")
        // What they are told stays as the earlier tests have it (WebViewApps079AcceptanceTests).
        #expect(known.isWebViewHost("com.microsoft.teams2") && known.isChromium("com.microsoft.teams2"))
        #expect(known.isElectron("com.example.electronwebview") && !known.isWebViewHost("com.example.electronwebview"))
        #expect(known.isChromium("com.example.cef") && !known.isElectron("com.example.cef"))
        #expect(!known.isChromium("us.zoom.xos") && !known.isChromium("net.whatsapp.WhatsApp"))
    }

    /// An app not found is never listed; looked for again after `retry`, found, it is listed once and kept.
    @Test func r10_anAppFoundLateIsListedOnce() throws {
        let world = try World()
        defer { world.remove() }
        let id = "com.microsoft.teams2"
        let known = world.known()
        Self.askEverything(known, id)
        #expect(world.allListings.isEmpty, "an app not found was listed: \(world.allListings)")
        try world.install(id, "Teams-like", onDisk: ["MSWebView2.framework"])
        world.now += ChromiumApps.Known.retry
        Self.askEverything(known, id)
        world.now += 10_000
        Self.askEverything(known, id)
        #expect(known.isWebViewHost(id), "found after retry: not told as a web view host")
        #expect(world.listings(of: id) == 1, "found after retry, listed \(world.listings(of: id)) times, not once")
    }

    /// The kinds are told from that one listing: where the folder on disk holds what its listing doesn't (or the other
    /// way round), the listing decides whether the app is Chromium's and whether it is a web view host.
    @Test func r10_theKindsAreToldFromThatOneListing() throws {
        let world = try World()
        defer { world.remove() }
        // Listed as a web view host, nothing on disk.
        try world.install("com.example.listed-webview", "ListedWebView", onDisk: [], listed: ["MSWebView2.framework"])
        // Listed as a CEF app, nothing on disk.
        try world.install("com.example.listed-cef", "ListedCEF", onDisk: [], listed: ["Chromium Embedded Framework.framework"])
        // On disk a web view host and a CEF app, listed as a native app.
        try world.install("com.example.listed-native", "ListedNative",
                          onDisk: ["MSWebView2.framework", "Chromium Embedded Framework.framework"], listed: ["Placeholder.framework"])
        // An Electron app (its framework on disk and listed), MSWebView2.framework listed beside it: an Electron app.
        try world.install("com.example.listed-electron", "ListedElectron", onDisk: ["Electron Framework.framework"],
                          listed: ["Electron Framework.framework", "MSWebView2.framework"])
        let known = world.known()

        let webView = "com.example.listed-webview"
        #expect(known.isWebViewHost(webView), "listed with MSWebView2.framework: not told as a web view host")
        #expect(known.isChromium(webView) && !known.isElectron(webView) && known.wakesWithEnhancedUserInterface(webView))

        let cef = "com.example.listed-cef"
        #expect(known.isChromium(cef), "listed with the Chromium Embedded Framework: not told as Chromium's")
        #expect(!known.isWebViewHost(cef) && !known.isElectron(cef))

        let native = "com.example.listed-native"
        #expect(!known.isChromium(native), "listed as a native app: told as Chromium's from what is on disk")
        #expect(!known.isWebViewHost(native), "listed as a native app: told as a web view host from what is on disk")
        #expect(!known.isElectron(native) && !known.wakesWithEnhancedUserInterface(native))

        let electron = "com.example.listed-electron"
        #expect(known.isElectron(electron) && known.isChromium(electron))
        #expect(!known.isWebViewHost(electron), "an Electron app is told as a web view host")

        for id in [webView, cef, native, electron] {
            #expect(world.listings(of: id) == 1, "\(id) listed \(world.listings(of: id)) times, not once")
        }
    }
}
