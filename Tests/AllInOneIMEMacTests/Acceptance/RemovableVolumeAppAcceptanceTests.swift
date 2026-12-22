import AllInOneIMEMac
import Foundation
import Testing

struct RemovableVolumeAppAcceptanceTests {
    static let appID = "com.example.external"

    static let shapes: [[String]] = [
        ["Electron Framework.framework"],
        ["Chromium Embedded Framework.framework"],
        ["Google Chrome Framework.framework"],
        ["MSWebView2.framework"],
        ["Foo Framework.framework/Versions/1.2.3.4/Helpers/Foo Helper.app"],
        ["Sparkle.framework"],
    ]

    final class World: @unchecked Sendable {
        private let lock = NSLock()
        private var time: TimeInterval = 1000
        private var location: URL?
        private var internalVolume = false
        private var listed: [URL] = []
        let asked = DispatchSemaphore(value: 0)

        init(_ location: URL?, internalVolume: Bool = false) {
            (self.location, self.internalVolume) = (location, internalVolume)
        }

        var listings: Int { lock.withLock { listed.count } }

        func advance(_ seconds: TimeInterval) { lock.withLock { time += seconds } }

        func move(to url: URL) { lock.withLock { (location, internalVolume) = (url, true) } }

        func known() -> ChromiumApps.Known {
            ChromiumApps.Known(now: { self.lock.withLock { self.time } }, listFrameworks: { bundle in
                self.lock.withLock { self.listed.append(bundle) }
                self.asked.signal()
                return ChromiumApps.frameworkNames(in: bundle)
            }, onInternalVolume: { _ in
                let answer = self.lock.withLock { self.internalVolume }
                self.asked.signal()
                return answer
            }, locate: { _ in self.lock.withLock { self.location } })
        }
    }

    struct Told: Equatable {
        var chromium = false
        var electron = false
        var webViewHost = false
        var branded = false
        var wakes = false
        var unsettled = false
        var failed = false
    }

    static func told(_ known: ChromiumApps.Known, _ id: String) -> Told {
        Told(chromium: known.isChromium(id), electron: known.isElectron(id), webViewHost: known.isWebViewHost(id),
             branded: known.isBrandedChromium(id), wakes: known.wakesWithEnhancedUserInterface(id),
             unsettled: known.isUnsettled(id), failed: known.listingFailed(id))
    }

    static let internalAnswers: [Told] = [
        Told(chromium: true, electron: true),
        Told(chromium: true),
        Told(chromium: true),
        Told(chromium: true, webViewHost: true, wakes: true),
        Told(chromium: true, branded: true, wakes: true),
        Told(),
    ]

    static func withBundle(_ frameworks: [String], _ body: (URL) throws -> Void) throws {
        let folder = try ChromiumAppsTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(try ChromiumAppsTests.bundle("App", frameworks, in: folder))
    }

    @Test(arguments: shapes)
    func anAppOffTheInternalVolumeIsNeverReadAndIsUnknown(_ frameworks: [String]) throws {
        try Self.withBundle(frameworks) { app in
            let world = World(app)
            let known = world.known()
            for round in 0..<3 {
                #expect(Self.told(known, Self.appID) == Told(), "round \(round): \(frameworks)")
                world.advance(ChromiumApps.Known.retry + 1)
            }
            #expect(world.listings == 0, "the bundle's frameworks were listed: \(frameworks)")
        }
    }

    @MainActor @Test(arguments: shapes)
    func theMainThreadNeverReadsAnAppOffTheInternalVolume(_ frameworks: [String]) throws {
        try Self.withBundle(frameworks) { app in
            let world = World(app)
            let known = world.known()
            for round in 0..<2 {
                #expect(Self.told(known, Self.appID) == Told(), "round \(round): \(frameworks)")
                world.advance(ChromiumApps.Known.retry + 1)
            }
            #expect(world.listings == 0, "the bundle's frameworks were listed: \(frameworks)")
        }
    }

    @Test(arguments: shapes)
    func warmingAnAppOffTheInternalVolumeReadsNothing(_ frameworks: [String]) throws {
        try Self.withBundle(frameworks) { app in
            let world = World(app)
            let known = world.known()
            known.warm(Self.appID)
            try #require(world.asked.wait(timeout: .now() + 30) == .success, "warm never looked at the app")
            #expect(world.listings == 0, "warm listed the bundle's frameworks: \(frameworks)")
            world.advance(ChromiumApps.Known.retry + 1)
            known.warm(Self.appID)
            #expect(Self.told(known, Self.appID) == Told(), "\(frameworks)")
            #expect(world.listings == 0, "the bundle's frameworks were listed: \(frameworks)")
        }
    }

    @Test(arguments: ["com.google.Chrome", "com.tencent.xinWeChat"])
    func anAppToldByItsIdentifierIsChromiumWherever(_ id: String) throws {
        try Self.withBundle(["Electron Framework.framework"]) { app in
            for internalVolume in [false, true] {
                let world = World(app, internalVolume: internalVolume)
                let known = world.known()
                let expected = Told(chromium: true, wakes: id == "com.google.Chrome")
                #expect(Self.told(known, id) == expected, "internal volume: \(internalVolume)")
                world.advance(ChromiumApps.Known.retry + 1)
                #expect(Self.told(known, id) == expected, "internal volume: \(internalVolume), after the retry time")
                #expect(world.listings == 0)
            }
        }
    }

    @Test(arguments: Array(zip(shapes, internalAnswers)))
    func anAppOnAnInternalVolumeIsListedOnceAndTold(_ frameworks: [String], _ expected: Told) throws {
        try Self.withBundle(frameworks) { app in
            let world = World(app, internalVolume: true)
            let known = world.known()
            _ = known.isChromium(Self.appID)
            #expect(Self.told(known, Self.appID) == expected, "\(frameworks)")
            world.advance(ChromiumApps.Known.retry + 1)
            #expect(Self.told(known, Self.appID) == expected, "\(frameworks), after the retry time")
            #expect(world.listings == 1, "\(frameworks)")
        }
    }

    @Test(arguments: Array(zip(shapes, internalAnswers)))
    func anAppMovedToAnInternalVolumeIsToldAfterTheRetryTime(_ frameworks: [String], _ expected: Told) throws {
        try Self.withBundle(frameworks) { external in
            try Self.withBundle(frameworks) { moved in
                let world = World(external)
                let known = world.known()
                #expect(Self.told(known, Self.appID) == Told(), "off the internal volume: \(frameworks)")
                #expect(world.listings == 0, "listed off the internal volume: \(frameworks)")
                world.move(to: moved)
                world.advance(ChromiumApps.Known.retry + 1)
                _ = known.isChromium(Self.appID)
                #expect(Self.told(known, Self.appID) == expected, "moved: \(frameworks)")
                #expect(world.listings == 1, "\(frameworks)")
            }
        }
    }

    @Test(arguments: ["com.larksuite.larkApp", "com.electron.lark", "com.bytedance.macos.feishu"])
    func larkOffTheInternalVolumeStaysUnsettledUnreadUntilItMovesToTheInternalVolume(_ id: String) throws {
        let frameworks = ["Lark Framework.framework/Versions/1.2.3.4/Helpers/Lark Helper.app"]
        try Self.withBundle(frameworks) { external in
            try Self.withBundle(frameworks) { moved in
                let world = World(external)
                let known = world.known()
                #expect(Self.told(known, id) == Told(unsettled: true, failed: true), "off the internal volume")
                let slack = "com.tinyspeck.slackmacgap"
                #expect(Self.told(known, slack) == Told(), "an app of no branded chat, off the internal volume")
                #expect(world.listings == 0, "listed off the internal volume")
                world.move(to: moved)
                world.advance(ChromiumApps.Known.retry + 1)
                _ = known.isChromium(id)
                #expect(!known.isUnsettled(id), "unsettled on the internal volume, after the retry time")
                #expect(!known.listingFailed(id), "told as failed on the internal volume, after the retry time")
            }
        }
    }
}
