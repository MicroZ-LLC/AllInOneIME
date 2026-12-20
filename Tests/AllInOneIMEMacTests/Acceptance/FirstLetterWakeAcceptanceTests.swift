import AllInOneIMETestSupport
import AllInOneIMEMac
import Foundation
import Testing

@Suite(.serialized)
struct FirstLetterWakeAcceptanceTests {
    static let weChat = "com.tencent.xinWeChat"
    static let browsers = [
        "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.canary", "org.chromium.Chromium",
        "com.microsoft.edgemac", "com.microsoft.edgemac.Dev", "com.brave.Browser", "company.thebrowser.Browser",
        "company.thebrowser.dia", "com.vivaldi.Vivaldi", "com.operasoftware.Opera", "com.operasoftware.OperaGX",
        "com.google.Chrome.app.abcdefghijklmnop",
    ]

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
        for id in ["com.example.chrome-like", "com.google.Chrome", Self.weChat] {
            #expect(known.isChromium(id), "\(id): not told as a Chromium app")
            #expect(!known.isElectron(id), "\(id): told as an Electron app after it was told as a Chromium one")
        }
        #expect(known.isChromium("com.example.electron") && known.isElectron("com.example.electron"))
        #expect(!known.isElectron("com.example.cef") && known.isChromium("com.example.cef"), "a CEF app")
        #expect(known.isElectron("com.example.electron-first") && known.isChromium("com.example.electron-first"))
    }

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
