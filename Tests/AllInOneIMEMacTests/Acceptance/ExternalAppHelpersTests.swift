import AllInOneIMEMac
import Foundation
import Testing

struct ExternalAppHelpersTests {
    typealias Removable = RemovableVolumeAppAcceptanceTests
    typealias Told = Removable.Told

    static let slack = "/Volumes/SSD/Slack.app/Contents/Frameworks/"
    static let renderer = slack + "Slack Helper (Renderer).app/Contents/MacOS/Slack Helper (Renderer)"
    static let plainHelper = slack + "Slack Helper.app/Contents/MacOS/Slack Helper"
    static let gpuHelper = slack + "Slack Helper (GPU).app/Contents/MacOS/Slack Helper (GPU)"
    static let crashpad = slack + "Electron Framework.framework/Helpers/chrome_crashpad_handler"
    static let inFramework = "/Volumes/SSD/Foo.app/Contents/Frameworks/Foo Framework.framework/Versions/120.0.6099.71/Helpers/"
        + "Foo Helper (Renderer).app/Contents/MacOS/Foo Helper (Renderer)"
    static let webView = "/Volumes/SSD/Teams.app/Contents/Helpers/Teams WebView.app/Contents/MacOS/Teams WebView"
    static let electron = Told(chromium: true, electron: true)

    static let kinds: [(helpers: [String], told: Told)] = [
        ([renderer], electron),
        ([crashpad, gpuHelper, plainHelper, renderer], electron),
        ([inFramework], Told(chromium: true)),
        ([webView], Told(chromium: true, webViewHost: true, wakes: true)),
        ([], Told()),
        (["/usr/bin/login", "/Volumes/SSD/Notes.app/Contents/XPCServices/Sync.xpc/Contents/MacOS/Sync"], Told()),
    ]

    final class World: @unchecked Sendable {
        private let lock = NSLock()
        private var time: TimeInterval = 1000
        private var helpers: [String]
        private var asked = 0
        private var listed = 0
        private let location: URL

        init(_ helpers: [String] = [], at location: URL = Removable.external) { (self.helpers, self.location) = (helpers, location) }

        var asks: Int { lock.withLock { asked } }
        var listings: Int { lock.withLock { listed } }
        func advance(_ seconds: TimeInterval) { lock.withLock { time += seconds } }
        func start(_ helper: String) { lock.withLock { helpers.append(helper) } }
        func quit() { lock.withLock { helpers = [] } }

        func known() -> ChromiumApps.Known {
            ChromiumApps.Known(now: { self.lock.withLock { self.time } }, listFrameworks: { bundle in
                self.lock.withLock { self.listed += 1 }
                return ChromiumApps.frameworkNames(in: bundle)
            }, helperPaths: { _ in
                self.lock.withLock {
                    self.asked += 1
                    return self.helpers
                }
            }, locate: { _ in self.location })
        }
    }

    @Test(arguments: kinds)
    func anAppOnAnExternalDiskIsToldByItsHelpersAndNeverListed(helpers: [String], told: Told) {
        let world = World(helpers)
        #expect(Removable.told(world.known(), Removable.appID) == told, "\(helpers)")
        #expect(world.listings == 0, "the bundle was listed")
    }

    @Test func aHelperDirectlyInTheAppsFrameworksIsElectronWhateverTheFolderTheAppIsIn() {
        let world = World([Self.renderer.replacingOccurrences(of: "/Volumes/SSD/", with: "/Volumes/SSD/Old.framework/")])
        #expect(Removable.told(world.known(), Removable.appID) == Self.electron)
    }

    @Test func withNoHelperYetItIsAskedAgainAfterTwoSecondsNotSooner() {
        let world = World()
        let known = world.known()
        #expect(Removable.told(known, Removable.appID) == Told())
        #expect(world.asks == 1)
        world.start(Self.renderer)
        world.advance(1.9)
        #expect(Removable.told(known, Removable.appID) == Told() && world.asks == 1, "asked again after 1.9 s")
        world.advance(0.2)
        #expect(Removable.told(known, Removable.appID) == Self.electron, "not told after 2.1 s")
        #expect(world.asks == 2 && world.listings == 0)
    }

    @Test func onceToldTheAppStaysToldWithoutAskingAgain() {
        let world = World([Self.renderer])
        let known = world.known()
        #expect(known.isElectron(Removable.appID))
        world.quit()
        world.advance(ChromiumApps.Known.retry * 2)
        #expect(Removable.told(known, Removable.appID) == Self.electron)
        #expect(world.asks == 1 && world.listings == 0)
    }

    @Test(arguments: ["com.larksuite.larkApp", "com.electron.lark", "com.bytedance.lark", "com.bytedance.macos.feishu"])
    func larkKeepsItsAnswerWhateverHelpersRun(_ id: String) {
        let world = World([Self.inFramework])
        #expect(Removable.told(world.known(), id) == Told(unsettled: true, failed: true))
        #expect(world.listings == 0, "Lark was listed")
    }

    @Test(arguments: Removable.shapes)
    func anAppOnTheInternalDiskNeverAsksForHelpers(_ frameworks: [String]) throws {
        try Removable.withBundle(frameworks) { app in
            let world = World([Self.renderer], at: app)
            let known = world.known()
            for _ in 0..<2 {
                _ = Removable.told(known, Removable.appID)
                world.advance(ChromiumApps.Known.retry + 1)
            }
            #expect(world.asks == 0 && world.listings == 1)
        }
    }
}
