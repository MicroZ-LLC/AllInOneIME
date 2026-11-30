import AllInOneIMETestSupport
import AllInOneIMEMac
import Foundation
import Testing

// Spec (the owner, 2026-11-29): the input method wakes an app's accessibility tree (`AXManualAccessibility` set true
// on its application element: `FocusedField.wake`, where the controller's `wakesTree` says so) only in an ELECTRON app:
// one whose bundle has "Electron Framework.framework" in its Contents/Frameworks (Slack, Obsidian, VS Code). Never in a
// Chromium browser (Chrome, Brave, Edge, Arc, Vivaldi, Opera …), told by its bundle id or by its own framework; never
// in an app on the Chromium Embedded Framework; never in WeChat (it tells no field, woken or not). Slack and Obsidian
// keep what they do. A Chromium app's keys are marked as before (`chromiumApp`): only the wake changes.
//
// The API the implementation is to have:
//  - `ChromiumApps.hasElectron(bundle:)`: whether the bundle's Contents/Frameworks has "Electron Framework.framework".
//  - `ChromiumApps.Known.isElectron(_:)`: no for a Chromium browser's bundle id (a web app of one too) and for WeChat's,
//    whatever bundle would be found for it; else the bundle found (`hasElectron`); answers kept as `isChromium` keeps
//    them (found: for good; not found: looked for again after `retry` seconds). The same initializer.
//  - `AllInOneIMEInputController.electronApp` (a static `ChromiumApps.Known` as shipped); `wakesTree(app)` is
//    `electronApp(app) && !FieldInfo(app: app).tellsNoField`, `chromiumApp` left for everything else.
//
// The bundles are made up in a temporary folder. The controller runs in the Obsidian acceptance tests' child
// (ObsidianAcceptanceHarness.swift, ObsidianAcceptanceChild.swift: Accessibility the C stand-ins', no real app asked or
// typed into); there, Obsidian's stand-in is an Electron app and Chrome's (the `chrome-` ways) is not.

@Suite(.serialized)
struct FirstLetterWakeAcceptanceTests {
    static let weChat = "com.tencent.xinWeChat"
    /// Chromium browsers by bundle id: their beta, dev and canary builds, and a web app one of them installed.
    static let browsers = [
        "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.canary", "org.chromium.Chromium",
        "com.microsoft.edgemac", "com.microsoft.edgemac.Dev", "com.brave.Browser", "company.thebrowser.Browser",
        "company.thebrowser.dia", "com.vivaldi.Vivaldi", "com.operasoftware.Opera", "com.operasoftware.OperaGX",
        "com.google.Chrome.app.abcdefghijklmnop",
    ]

    /// A bundle in `folder` with `frameworks` in its `Contents/Frameworks` (or another folder of its Contents).
    static func bundle(_ name: String, _ frameworks: [String], in folder: URL, under contents: String = "Frameworks") throws -> URL {
        let app = folder.appendingPathComponent(name + ".app", isDirectory: true)
        try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
        for framework in frameworks {
            try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents/\(contents)/" + framework),
                                                    withIntermediateDirectories: true)
        }
        return app
    }

    static func folder() throws -> URL {
        let folder = TestScratch.temporary("first-letter-wake-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    // MARK: Told by the bundle

    /// Electron's framework in Contents/Frameworks makes an Electron app, and nothing else does: not a Chromium
    /// browser's framework, not the Chromium Embedded Framework (under any name), not WeChat's Chromium parts, not a
    /// look-alike name, not Electron's framework anywhere else in the bundle.
    @Test func onlyElectronsFrameworkMakesAnElectronApp() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let cases: [(String, [String], Bool)] = [
            ("Slack-like", ["Electron Framework.framework", "Squirrel.framework", "Mantle.framework", "ReactiveObjC.framework"], true),
            ("Obsidian-like", ["Electron Framework.framework", "Obsidian Helper.app", "Obsidian Helper (Renderer).app"], true),
            ("VS Code-like", ["Electron Framework.framework", "Code Helper (Renderer).app", "Squirrel.framework"], true),
            ("Chrome-like", ["Google Chrome Framework.framework"], false),
            ("Chromium-like", ["Chromium Framework.framework"], false),
            ("Edge-like", ["Microsoft Edge Framework.framework"], false),
            ("Edge Beta-like", ["Microsoft Edge Beta Framework.framework"], false),
            ("Brave-like", ["Brave Browser Framework.framework"], false),
            ("Arc-like", ["Arc Framework.framework"], false),
            ("Vivaldi-like", ["Vivaldi Framework.framework"], false),
            ("Opera-like", ["Opera Framework.framework"], false),
            ("CEF app", ["Chromium Embedded Framework.framework"], false),
            ("CEF renamed", ["CEF.framework"], false),
            ("libcef", ["libcef.dylib"], false),
            ("WeChat-like", WeChatChromiumAcceptanceTests.weChatFrameworks, false),
            ("Electron look-alike", ["Electron.framework", "Electronics.framework", "Electron Helper.app"], false),
            ("Native", ["Sparkle.framework"], false),
            ("Plain", [], false),
        ]
        for (name, frameworks, electron) in cases {
            #expect(ChromiumApps.hasElectron(bundle: try Self.bundle(name, frameworks, in: folder)) == electron,
                    "\(name) (\(frameworks)): \(electron ? "not told as" : "told as") an Electron app")
        }
        let elsewhere = try Self.bundle("Elsewhere", ["Electron Framework.framework"], in: folder, under: "Resources")
        #expect(!ChromiumApps.hasElectron(bundle: elsewhere), "Electron's framework outside Contents/Frameworks")
        #expect(!ChromiumApps.hasElectron(bundle: folder.appendingPathComponent("Missing.app")), "no bundle there")
    }

    // MARK: Told by the bundle id

    /// A Chromium browser (any channel, a web app of one) and WeChat are never Electron apps, even where the bundle
    /// found for them has Electron's framework: told by their id, no bundle looked for (as `isChromium` tells them).
    /// Any other app by the bundle found, each looked for once: Electron's yes; a browser-like, a CEF or a native
    /// bundle, none found, no app at all, no.
    @Test func browsersAndWeChatAreNeverElectronAppsWhateverTheirBundle() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let electron = try Self.bundle("Electron", ["Electron Framework.framework"], in: folder)
        var bundles: [String: URL] = [
            "com.example.electron": electron,
            "com.example.chrome-like": try Self.bundle("Chrome", ["Google Chrome Framework.framework"], in: folder),
            "com.example.cef": try Self.bundle("CEF", ["Chromium Embedded Framework.framework"], in: folder),
            "com.example.native": try Self.bundle("Native", ["Sparkle.framework"], in: folder),
        ]
        for id in Self.browsers + [Self.weChat] { bundles[id] = electron }
        final class Looked: @unchecked Sendable { var ids: [String] = [] }
        let looked = Looked()
        let found = bundles
        let known = ChromiumApps.Known(now: { 100 }) { id in
            looked.ids.append(id)
            return found[id]
        }
        for id in Self.browsers + [Self.weChat] {
            #expect(!known.isElectron(id), "\(id), its bundle found with Electron's framework, told as an Electron app")
        }
        #expect(looked.ids.isEmpty, "a browser's or WeChat's bundle looked for: \(looked.ids)")
        let ids: [String?] = ["com.example.electron", "com.example.chrome-like", "com.example.cef", "com.example.native",
                              "com.example.electron", "com.example.gone", nil, ""]
        #expect(ids.map(known.isElectron) == [true, false, false, false, true, false, false, false])
        #expect(looked.ids == ["com.example.electron", "com.example.chrome-like", "com.example.cef", "com.example.native",
                               "com.example.gone"], "each app looked for once: \(looked.ids)")
    }

    /// An app not found is no for now, nothing kept: looked for again once 30 seconds have gone, not before; found then
    /// (installed since), told by its bundle and kept for good. Each app not found waits on its own.
    @Test func anAppNotFoundIsLookedForAgainAfterAWhile() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let chat = try Self.bundle("Chat", ["Electron Framework.framework"], in: folder)
        final class World: @unchecked Sendable {
            var now: TimeInterval = 1000
            var installed: URL?
            var looked = 0
        }
        let world = World()
        let known = ChromiumApps.Known(now: { world.now }) { id in
            world.looked += 1
            return id == "com.example.chat" ? world.installed : nil
        }
        #expect(!known.isElectron("com.example.chat") && world.looked == 1, "not found: no")
        world.installed = chat
        world.now += 10
        #expect(!known.isElectron("com.example.chat") && world.looked == 1, "within 30 seconds: no, not looked for")
        world.now += ChromiumApps.Known.retry - 10
        #expect(known.isElectron("com.example.chat") && world.looked == 2, "30 seconds on: looked for again, found")
        world.installed = nil
        world.now += 1000
        #expect(known.isElectron("com.example.chat") && world.looked == 2, "found once: kept, not looked for again")
        #expect(!known.isElectron("com.example.other") && world.looked == 3)
        world.now += 1
        #expect(!known.isElectron("com.example.other") && world.looked == 3)
    }

    /// One `Known` tells both, each its own answer whichever is asked first: a Chromium browser, a browser-like bundle,
    /// a CEF app and WeChat are Chromium apps (their keys marked) and not Electron apps (their trees never woken); an
    /// Electron app is both.
    @Test func oneKnownTellsChromiumAndElectronAppsApart() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let bundles = [
            "com.example.chrome-like": try Self.bundle("Chrome", ["Google Chrome Framework.framework"], in: folder),
            "com.example.cef": try Self.bundle("CEF", ["Chromium Embedded Framework.framework"], in: folder),
            "com.example.electron": try Self.bundle("Electron", ["Electron Framework.framework"], in: folder),
            "com.example.electron-first": try Self.bundle("Electron2", ["Electron Framework.framework"], in: folder),
        ]
        let known = ChromiumApps.Known(now: { 100 }) { bundles[$0] }
        // Chromium asked first, then Electron.
        for id in ["com.example.chrome-like", "com.google.Chrome", Self.weChat] {
            #expect(known.isChromium(id), "\(id): not told as a Chromium app")
            #expect(!known.isElectron(id), "\(id): told as an Electron app after it was told as a Chromium one")
        }
        #expect(known.isChromium("com.example.electron") && known.isElectron("com.example.electron"))
        // Electron asked first, then Chromium.
        #expect(!known.isElectron("com.example.cef") && known.isChromium("com.example.cef"), "a CEF app")
        #expect(known.isElectron("com.example.electron-first") && known.isChromium("com.example.electron-first"))
    }

    /// The host scenarios' profiles (HostScenarios/ProfiledTextClient.swift), each app with a bundle as it ships: the
    /// `.electron` profile's (Slack) is an Electron app, the `.chromium` profile's (Chrome) is not, though its keys are
    /// marked as a Chromium app's; no other profile's app is one.
    @Test(arguments: HostProfile.allCases)
    func eachHostProfileIsToldAsItsApp(_ profile: HostProfile) throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let shipped: [String: [String]] = [
            "com.tinyspeck.slackmacgap": ["Electron Framework.framework", "Squirrel.framework", "Mantle.framework"],
            "com.google.Chrome": ["Google Chrome Framework.framework"],
            Self.weChat: WeChatChromiumAcceptanceTests.weChatFrameworks,
        ]
        let app = try Self.bundle(profile.rawValue, shipped[profile.app] ?? [], in: folder)
        let known = ChromiumApps.Known(now: { 100 }) { $0 == profile.app ? app : nil }
        #expect(known.isElectron(profile.app) == profile.isElectron,
                "\(profile) (\(profile.app)): told as an Electron app \(known.isElectron(profile.app)), its profile says \(profile.isElectron)")
        if profile.isChromium { #expect(known.isChromium(profile.app), "\(profile) (\(profile.app)): its keys not marked") }
    }

    // MARK: The controller

    /// The controller's `wakesTree`, and so the kept draft's `fieldApp`: as shipped, no Chromium browser's tree and not
    /// WeChat's, their keys still marked (`chromiumApp`); by the bundle found for each app, every app told as a Chromium
    /// one, only the Electron app's (a browser or WeChat found with Electron's framework never); an Electron app's even
    /// where it isn't told as a Chromium one; WeChat's never, even told as an Electron app.
    @Test func theControllerWakesTheTreeOfAnElectronAppOnly() throws {
        let report = try ObsidianChild.run("wake:apps")
        #expect(report["shippedElectronBrowsers"] == "", "told as Electron apps as shipped: \(report)")
        #expect(report["shippedWakesBrowsers"] == "", "these browsers' trees woken as shipped: \(report)")
        #expect(report["shippedChromiumBrowsers"] == report["browsers"], "a browser's keys no longer marked: \(report)")
        #expect(report["shippedElectronWeChat"] == "false" && report["shippedWakesWeChat"] == "false", "WeChat: \(report)")
        #expect(report["shippedChromiumWeChat"] == "true", "WeChat's keys no longer marked: \(report)")
        #expect(report["shippedWakesNone"] == "false", "no app told: \(report)")
        let wakes = [
            "com.example.electron": "true", "com.example.chrome-like": "false", "com.example.cef": "false",
            "com.example.native": "false", "com.google.Chrome": "false", "com.brave.Browser": "false",
            Self.weChat: "false", "com.example.gone": "false",
        ]
        for (id, woken) in wakes.sorted(by: { $0.key < $1.key }) {
            #expect(report["wakes " + id] == woken, "wakesTree(\(id)) \(report["wakes " + id] ?? "not told"), not \(woken)")
            #expect(report["fieldAppWakes " + id] == woken,
                    "fieldApp(\(id)).chromium \(report["fieldAppWakes " + id] ?? "not told"), not \(woken)")
        }
        #expect(report["wakesElectronNotChromium"] == "true", "an Electron app's tree told by `chromiumApp`: \(report)")
        #expect(report["wakesWeChatToldElectron"] == "false" && report["fieldAppWakesWeChatToldElectron"] == "false",
                "WeChat's tree woken where it is told as an Electron app: \(report)")
    }

    /// Chrome (its keys marked as a Chromium app's, not an Electron app), a draft typed in its page field and left: its
    /// tree is never woken (`AXManualAccessibility` never set, nothing else written to Accessibility), and the draft
    /// comes back in the same field and goes for another, as before.
    @Test(arguments: ["chrome-same", "chrome-other"])
    func aChromiumBrowsersTreeIsNeverWokenItsDraftAsBefore(_ way: String) throws {
        let report = try ObsidianChild.run("kept:" + way)
        #expect(report["keptOnLeave"] == "true", "premise: \(report)")
        #expect(report["manualSets"] == "0",
                "Chrome's tree woken (AXManualAccessibility set true \(report["manualSets"] ?? "?") times): \(report)")
        #expect(report["otherSets"] == "", "Accessibility written to in Chrome: \(report)")
        if way == "chrome-same" {
            ObsidianKeptDraftAcceptanceTests.expectBack(report, "the draft didn't come back in Chrome's same field")
        } else {
            ObsidianKeptDraftAcceptanceTests.expectGone(report, "the draft came back in another of Chrome's fields")
        }
    }
}
