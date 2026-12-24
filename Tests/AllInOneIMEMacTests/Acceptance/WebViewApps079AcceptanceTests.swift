import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMETestSupport
import Foundation
import Testing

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
    static let teams = ["MSWebView2.framework"]
    static let webViewAmongOthers = ["Placeholder.framework", "MSWebView2.framework", "libPlaceholder.dylib"]
    static let electronWithWebView = ["Electron Framework.framework", "MSWebView2.framework"]
    static let electron = ["Electron Framework.framework", "Squirrel.framework"]
    static let zoom = ["ZoomCefHelper.app"]
    static let weChat = ["ProtobufLite.framework", "libmmmojo.dylib"]
    static let cef = ["Chromium Embedded Framework.framework"]
    static let native = ["Placeholder.framework"]

    static let browsers = ["com.google.Chrome", "com.microsoft.edgemac", "com.microsoft.edgemac.Beta", "com.brave.Browser",
                           "com.google.Chrome.app.abcdefghijklmnop"]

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

        func known() -> ChromiumApps.Known {
            ChromiumApps.Known(now: { self.now }) { id in
                self.looked.append(id)
                return self.bundles[id]
            }
        }
    }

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

    static let noWebViewHost: [String?] = [
        "com.example.electronwebview", "com.hnc.Discord", "com.tinyspeck.slackmacgap", "us.zoom.xos", "com.example.mojo",
        "com.tencent.xinWeChat", "com.example.cef", "net.whatsapp.WhatsApp", "com.example.resources", "com.example.gone",
        nil, "",
    ]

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

    @Test func r1_r5_noOtherKindIsAWebViewHost() throws {
        let (world, known) = try Self.everyKind()
        defer { world.remove() }
        for id in Self.noWebViewHost + Self.browsers {
            #expect(!known.isWebViewHost(id), "\(id ?? "nil") is told as a web view host")
        }
    }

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

    @Test func r2_noOtherAppIsWokenWithEnhancedUserInterface() throws {
        let (world, known) = try Self.everyKind()
        defer { world.remove() }
        for id in Self.noWebViewHost {
            #expect(!known.wakesWithEnhancedUserInterface(id), "\(id ?? "nil") is woken with AXEnhancedUserInterface")
        }
    }

    @Test func r3_teamsIsAChatApp() {
        #expect(AppClass(app: "com.microsoft.teams2") == .chat)
    }

    @Test func r4_aWebViewHostIsNoElectronAppSoTypingThereWakesNothing() throws {
        let (world, known) = try Self.everyKind()
        defer { world.remove() }
        #expect(!known.isElectron("com.microsoft.teams2"))
        #expect(!known.isElectron("com.example.webview"))
    }

    @Test func r5_zoomsCefHelperMakesNoChromiumApp() throws {
        let (world, known) = try Self.everyKind()
        defer { world.remove() }
        let bundle = try #require(world.bundles["us.zoom.xos"])
        #expect(!ChromiumApps.hasChromium(bundle: bundle), "ZoomCefHelper.app makes Zoom a Chromium app")
        #expect(!ChromiumApps.hasElectron(bundle: bundle))
        #expect(!known.isChromium("us.zoom.xos"))
        #expect(!known.isElectron("us.zoom.xos"))
    }

    @Test func r5_electronWithMSWebView2StaysAnElectronApp() throws {
        let (world, known) = try Self.everyKind()
        defer { world.remove() }
        let bundle = try #require(world.bundles["com.example.electronwebview"])
        #expect(ChromiumApps.hasElectron(bundle: bundle))
        #expect(ChromiumApps.hasChromium(bundle: bundle))
        #expect(known.isElectron("com.example.electronwebview"))
        #expect(known.isChromium("com.example.electronwebview"))
    }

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
