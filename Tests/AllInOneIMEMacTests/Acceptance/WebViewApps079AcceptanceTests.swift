import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMETestSupport
import Foundation
import Testing

// Acceptance tests for 0.7.9 "read the front window in apps built on a Chromium web view (Microsoft Teams)", R1 to R5,
// written from the spec by a separate agent (AGENTS.md rule 11): the implementer never edits this file; if a test looks
// wrong, say so in the PR. What only the sources can show (where the shell asks the rule) is in
// WebViewApps079SourceTests.swift.
//
// R1. `ChromiumApps` tells a third kind of app beside a Chromium browser and an Electron app: a web view host, no browser
//     and no Electron app, with MSWebView2.framework in its Contents/Frameworks (Teams). Told from the bundle as the
//     other kinds are (`ChromiumApps.Known`: found once, kept; an app not found asked again after `retry`). Chromium's
//     (`isChromium` true), not Electron's (`isElectron` false). An app with Electron's framework stays an Electron app,
//     MSWebView2.framework or not; a known browser stays a browser.
// R2. A web view host is woken with AXEnhancedUserInterface for a read the user asked for as a Chromium browser is, by
//     one rule written once (`wakesWithEnhancedUserInterface`); no other app is.
// R3. Teams is a chat app.
// R4. Typing in Teams wakes nothing: no Electron wake per key (`isElectron` false, so `wakesTree` stays false).
// R5. Not changed: Zoom (its "ZoomCefHelper.app" makes no Chromium app: the name parts stay case-sensitive), WeChat,
//     Discord, WhatsApp, Slack, every browser.
//
// How: bundles made up in a temporary folder (only the names in Contents/Frameworks count), found for a bundle id by
// `ChromiumApps.Known`'s `locate`, on a clock of the test's. Bundle ids are the apps' public ones where the spec names
// the app, `com.example.*` otherwise.
//
// The spec's two rules aren't in the shell yet. The names and signatures these tests expect, on `ChromiumApps.Known`,
// public and safe on any thread as `isChromium` and `isElectron` are:
//     public func isWebViewHost(_ bundleID: String?) -> Bool
//     public func wakesWithEnhancedUserInterface(_ bundleID: String?) -> Bool
// Until Known has them, `WebViewApps079Rules` stands in so that this file compiles: a stand-in records that the rule is
// missing and the test fails for that reason. Once Known has its own, they are the ones called (a type's own method is
// chosen over a protocol extension's, for a call and for the conformance alike) and the stand-ins are never reached.

/// The two rules of the spec, as these tests ask them of `ChromiumApps.Known` (see the note above).
protocol WebViewApps079Rules {
    func isWebViewHost(_ bundleID: String?) -> Bool
    func wakesWithEnhancedUserInterface(_ bundleID: String?) -> Bool
}

extension WebViewApps079Rules {
    func isWebViewHost(_ bundleID: String?) -> Bool {
        Issue.record("ChromiumApps.Known has no `public func isWebViewHost(_ bundleID: String?) -> Bool` (R1)")
        return false
    }

    func wakesWithEnhancedUserInterface(_ bundleID: String?) -> Bool {
        Issue.record("ChromiumApps.Known has no `public func wakesWithEnhancedUserInterface(_ bundleID: String?) -> Bool` (R2)")
        return false
    }
}

extension ChromiumApps.Known: WebViewApps079Rules {}

struct WebViewApps079AcceptanceTests {
    // What Contents/Frameworks holds, as the spec measured it (with a placeholder or two beside where it says "among").
    static let teams = ["MSWebView2.framework"]
    static let webViewAmongOthers = ["Placeholder.framework", "MSWebView2.framework", "libPlaceholder.dylib"]
    static let electronWithWebView = ["Electron Framework.framework", "MSWebView2.framework"]
    static let electron = ["Electron Framework.framework", "Squirrel.framework"]
    static let zoom = ["ZoomCefHelper.app"]
    static let weChat = ["ProtobufLite.framework", "libmmmojo.dylib"]
    static let cef = ["Chromium Embedded Framework.framework"]
    static let native = ["Placeholder.framework"]

    /// Chromium browsers by bundle id: a stable channel, a beta, another maker's, a web app one of them installed.
    static let browsers = ["com.google.Chrome", "com.microsoft.edgemac", "com.microsoft.edgemac.Beta", "com.brave.Browser",
                           "com.google.Chrome.app.abcdefghijklmnop"]

    /// Apps by bundle id, each with a bundle made up in a temporary folder (or none: not found), a clock, and the ids
    /// looked for.
    final class World: @unchecked Sendable {
        let folder: URL
        var bundles: [String: URL] = [:]
        var looked: [String] = []
        var now: TimeInterval = 1000

        init() throws {
            folder = TestScratch.temporary("webview-apps-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }

        func remove() { try? FileManager.default.removeItem(at: folder) }

        /// A bundle `name`.app with `frameworks` in Contents/Frameworks and `resources` in Contents/Resources, found for
        /// `id` from now on.
        @discardableResult
        func install(_ id: String, _ name: String, frameworks: [String], resources: [String] = []) throws -> URL {
            let app = folder.appendingPathComponent(name + ".app", isDirectory: true)
            try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
            for (place, names) in [("Contents/Frameworks/", frameworks), ("Contents/Resources/", resources)] {
                for name in names {
                    try FileManager.default.createDirectory(at: app.appendingPathComponent(place + name), withIntermediateDirectories: true)
                }
            }
            bundles[id] = app
            return app
        }

        /// A `ChromiumApps.Known` that finds this world's bundles (each look counted), on this world's clock.
        func known() -> ChromiumApps.Known {
            ChromiumApps.Known(now: { self.now }) { id in
                self.looked.append(id)
                return self.bundles[id]
            }
        }
    }

    /// A world with one app of each kind the spec names, and a `ChromiumApps.Known` over it. Teams's bundle is also found
    /// for Edge's id: a known browser is told by its id, whatever bundle would be found for it.
    static func everyKind() throws -> (World, ChromiumApps.Known) {
        let world = try World()
        let apps: [(String, String, [String])] = [
            ("com.microsoft.teams2", "Teams-like", teams), ("com.example.webview", "WebView-like", webViewAmongOthers),
            ("com.example.electronwebview", "ElectronWebView-like", electronWithWebView),
            ("com.hnc.Discord", "Discord-like", electron), ("com.tinyspeck.slackmacgap", "Slack-like", electron),
            ("us.zoom.xos", "Zoom-like", zoom), ("com.example.mojo", "Mojo-like", weChat), ("com.example.cef", "CEF-like", cef),
            ("net.whatsapp.WhatsApp", "WhatsApp-like", native), ("com.microsoft.edgemac", "Edge-like", teams),
        ]
        for (id, name, frameworks) in apps { try world.install(id, name, frameworks: frameworks) }
        try world.install("com.example.resources", "Resources-like", frameworks: native, resources: teams)
        return (world, world.known())
    }

    /// The apps of `everyKind` that are no web view host, and ids that tell no app: what each must not be told.
    static let noWebViewHost: [String?] = [
        "com.example.electronwebview", "com.hnc.Discord", "com.tinyspeck.slackmacgap", "us.zoom.xos", "com.example.mojo",
        "com.tencent.xinWeChat", "com.example.cef", "net.whatsapp.WhatsApp", "com.example.resources", "com.example.gone",
        nil, "",
    ]

    // MARK: - R1. A web view host

    /// Teams's bundle, and any bundle with MSWebView2.framework among others in Contents/Frameworks: a web view host, told
    /// by its bundle (the placeholder id is no app's the shell knows), Chromium's, no Electron app's, no browser.
    @Test func r1_aBundleWithMSWebView2InContentsFrameworksIsAWebViewHost() throws {
        let (world, known) = try Self.everyKind()
        defer { world.remove() }
        for id in ["com.microsoft.teams2", "com.example.webview"] {
            #expect(known.isWebViewHost(id), "\(id) isn't told as a web view host")
            #expect(known.isChromium(id), "\(id), a web view host, isn't told as Chromium's")
            #expect(!known.isElectron(id), "\(id), a web view host, is told as an Electron app")
            #expect(!ChromiumApps.isBrowser(id), "\(id) is told as a browser")
            let bundle = try #require(world.bundles[id])
            #expect(!ChromiumApps.hasElectron(bundle: bundle), "\(id)'s bundle is told as an Electron app's")
        }
    }

    /// A web view host is found once for every question asked of it, and kept: gone from where it was found, it is still
    /// told as before, never looked for again.
    @Test func r1_aWebViewHostIsFoundOnceAndKept() throws {
        let world = try World()
        defer { world.remove() }
        let id = "com.microsoft.teams2"
        try world.install(id, "Teams-like", frameworks: Self.teams)
        let known = world.known()
        for _ in 0..<2 {
            #expect(known.isWebViewHost(id))
            #expect(known.isChromium(id))
            #expect(!known.isElectron(id))
            #expect(known.wakesWithEnhancedUserInterface(id))
        }
        world.bundles[id] = nil
        world.now += 10_000
        #expect(known.isWebViewHost(id), "found once, then gone: no longer told")
        #expect(known.isChromium(id), "found once, then gone: no longer told")
        #expect(world.looked == [id], "looked for more than once: \(world.looked)")
    }

    /// Not found: no web view host for now and nothing kept, not looked for again within `retry`; once `retry` has gone,
    /// looked for again, found (installed since), told by its bundle and kept for good.
    @Test func r1_aWebViewHostNotFoundIsLookedForAgainAfterRetry() throws {
        let world = try World()
        defer { world.remove() }
        let id = "com.example.webview"
        let known = world.known()
        #expect(!known.isWebViewHost(id), "not found: told as a web view host")
        #expect(!known.isChromium(id), "not found: told as Chromium's")
        #expect(world.looked == [id], "\(world.looked)")
        try world.install(id, "WebView-like", frameworks: Self.teams)
        world.now += ChromiumApps.Known.retry - 1
        #expect(!known.isWebViewHost(id), "within retry: told as a web view host")
        #expect(world.looked == [id], "looked for again within retry: \(world.looked)")
        world.now += 1
        #expect(known.isWebViewHost(id), "retry gone, installed since: not told as a web view host")
        #expect(known.isChromium(id))
        #expect(!known.isElectron(id))
        #expect(world.looked == [id, id], "\(world.looked)")
        world.bundles[id] = nil
        world.now += 1000
        #expect(known.isWebViewHost(id), "found once: not kept")
        #expect(world.looked == [id, id], "found once, looked for again: \(world.looked)")
    }

    /// No other kind is a web view host: Electron's framework with MSWebView2.framework beside it, a known browser (even
    /// where a bundle with MSWebView2.framework would be found for its id), WeChat's Mojo, Zoom's CEF helper, a CEF app,
    /// an Electron app, a native one, MSWebView2.framework outside Contents/Frameworks, an app not found, no app.
    @Test func r1_r5_noOtherKindIsAWebViewHost() throws {
        let (world, known) = try Self.everyKind()
        defer { world.remove() }
        for id in Self.noWebViewHost + Self.browsers {
            #expect(!known.isWebViewHost(id), "\(id ?? "nil") is told as a web view host")
        }
    }

    // MARK: - R2. Woken with AXEnhancedUserInterface: a browser, and now a web view host

    /// The one rule says yes for every Chromium browser, as today, and for a web view host, told by its bundle.
    @Test func r2_aWebViewHostIsWokenWithEnhancedUserInterfaceAsABrowserIs() throws {
        let (world, known) = try Self.everyKind()
        defer { world.remove() }
        for id in Self.browsers {
            #expect(known.wakesWithEnhancedUserInterface(id), "\(id), a browser, isn't woken with AXEnhancedUserInterface")
        }
        for id in ["com.microsoft.teams2", "com.example.webview"] {
            #expect(known.wakesWithEnhancedUserInterface(id), "\(id), a web view host, isn't woken with AXEnhancedUserInterface")
        }
    }

    /// No other app is woken that way, as today: an Electron app (its tree is woken with AXManualAccessibility instead),
    /// Electron's framework with MSWebView2.framework beside it, WeChat (by its id, and a bundle with its Mojo), Zoom, a
    /// CEF app, WhatsApp, an app not found, no app.
    @Test func r2_noOtherAppIsWokenWithEnhancedUserInterface() throws {
        let (world, known) = try Self.everyKind()
        defer { world.remove() }
        for id in Self.noWebViewHost {
            #expect(!known.wakesWithEnhancedUserInterface(id), "\(id ?? "nil") is woken with AXEnhancedUserInterface")
        }
    }

    // MARK: - R3 and R4. Teams

    /// Teams is a chat app: after the wake, the conversation above the field is read as in any chat app.
    @Test func r3_teamsIsAChatApp() {
        #expect(AppClass(app: "com.microsoft.teams2") == .chat)
    }

    /// Typing in Teams wakes nothing: it is no Electron app, the only kind whose tree is woken per key (`wakesTree` asks
    /// `isElectron`), whether or not it is told a web view host.
    @Test func r4_aWebViewHostIsNoElectronAppSoTypingThereWakesNothing() throws {
        let (world, known) = try Self.everyKind()
        defer { world.remove() }
        #expect(!known.isElectron("com.microsoft.teams2"))
        #expect(!known.isElectron("com.example.webview"))
    }

    // MARK: - R5. Not changed

    /// Zoom's bundle, only "ZoomCefHelper.app" in its Contents/Frameworks: no Chromium app ("Cef" is not "CEF": the name
    /// parts stay case-sensitive), no Electron app.
    @Test func r5_zoomsCefHelperMakesNoChromiumApp() throws {
        let (world, known) = try Self.everyKind()
        defer { world.remove() }
        let bundle = try #require(world.bundles["us.zoom.xos"])
        #expect(!ChromiumApps.hasChromium(bundle: bundle), "ZoomCefHelper.app makes Zoom a Chromium app")
        #expect(!ChromiumApps.hasElectron(bundle: bundle))
        #expect(!known.isChromium("us.zoom.xos"))
        #expect(!known.isElectron("us.zoom.xos"))
    }

    /// Electron's framework with MSWebView2.framework beside it: an Electron app, Chromium's, as with Electron's alone.
    @Test func r5_electronWithMSWebView2StaysAnElectronApp() throws {
        let (world, known) = try Self.everyKind()
        defer { world.remove() }
        let bundle = try #require(world.bundles["com.example.electronwebview"])
        #expect(ChromiumApps.hasElectron(bundle: bundle))
        #expect(ChromiumApps.hasChromium(bundle: bundle))
        #expect(known.isElectron("com.example.electronwebview"))
        #expect(known.isChromium("com.example.electronwebview"))
    }

    /// A known browser is a browser, Chromium's and no Electron app, told by its id: its bundle never looked for, even
    /// where one with MSWebView2.framework would be found (Edge's id here).
    @Test func r5_aKnownBrowserStaysABrowser() throws {
        let (world, known) = try Self.everyKind()
        defer { world.remove() }
        for id in Self.browsers {
            #expect(ChromiumApps.isBrowser(id), "\(id)")
            #expect(known.isChromium(id), "\(id)")
            #expect(!known.isElectron(id), "\(id)")
        }
        #expect(world.looked.isEmpty, "a browser's bundle looked for: \(world.looked)")
    }

    /// WeChat's Mojo (libmmmojo.dylib) makes a Chromium app and no Electron app; WeChat by its id, the same.
    @Test func r5_weChatsMojoStaysChromiumAndNoElectron() throws {
        let (world, known) = try Self.everyKind()
        defer { world.remove() }
        let bundle = try #require(world.bundles["com.example.mojo"])
        #expect(ChromiumApps.hasChromium(bundle: bundle))
        #expect(!ChromiumApps.hasElectron(bundle: bundle))
        for id in ["com.example.mojo", "com.tencent.xinWeChat"] {
            #expect(known.isChromium(id), "\(id)")
            #expect(!known.isElectron(id), "\(id)")
        }
    }

    /// Discord and Slack stay Electron apps; WhatsApp (native) stays neither.
    @Test func r5_discordSlackAndWhatsAppAsBefore() throws {
        let (world, known) = try Self.everyKind()
        defer { world.remove() }
        for id in ["com.hnc.Discord", "com.tinyspeck.slackmacgap"] {
            #expect(known.isElectron(id), "\(id)")
            #expect(known.isChromium(id), "\(id)")
        }
        #expect(!known.isChromium("net.whatsapp.WhatsApp"))
        #expect(!known.isElectron("net.whatsapp.WhatsApp"))
    }
}
