import AllInOneIMEMac
import Foundation
import Testing

struct ExternalAppLooksTests {
    typealias Removable = RemovableVolumeAppAcceptanceTests
    typealias Told = Removable.Told

    static let first = URL(fileURLWithPath: "/Volumes/SSD/Slack.app", isDirectory: true)
    static let second = URL(fileURLWithPath: "/Volumes/Other/Slack.app", isDirectory: true)
    static let renderer = ExternalAppHelpersTests.renderer
    static let electron = ExternalAppHelpersTests.electron
    static let larks = ["com.larksuite.larkApp", "com.electron.lark", "com.bytedance.lark", "com.bytedance.macos.feishu"]
    static let quickLooks = 5

    final class World: @unchecked Sendable {
        private let lock = NSLock()
        private var time: TimeInterval = 1000
        private var location = ExternalAppLooksTests.first
        private var helpers: [String] = []
        private var volumeQuestions: [URL] = []
        private var helperLooks = 0
        private var locationLooks = 0
        private var frameworkListings = 0

        var questions: [URL] { lock.withLock { volumeQuestions } }
        var looks: Int { lock.withLock { helperLooks } }
        var lookups: Int { lock.withLock { locationLooks } }
        var listings: Int { lock.withLock { frameworkListings } }
        func advance(_ seconds: TimeInterval) { lock.withLock { time += seconds } }
        func move(to url: URL) { lock.withLock { location = url } }
        func start(_ helper: String) { lock.withLock { helpers.append(helper) } }
        func quit() { lock.withLock { helpers = [] } }

        func known() -> ChromiumApps.Known {
            ChromiumApps.Known(now: { self.lock.withLock { self.time } }, listFrameworks: { _ in
                self.lock.withLock { self.frameworkListings += 1 }
                return []
            }, onInternalVolume: { bundle in
                self.lock.withLock { self.volumeQuestions.append(bundle) }
                return false
            }, helperPaths: { _ in
                self.lock.withLock {
                    self.helperLooks += 1
                    return self.helpers
                }
            }, locate: { _ in
                self.lock.withLock {
                    self.locationLooks += 1
                    return self.location
                }
            })
        }
    }

    static func expectNoHelper(_ known: ChromiumApps.Known, _ world: World, looks: Int, _ when: String,
                               sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(Removable.told(known, Removable.appID) == Told(), "\(when)", sourceLocation: sourceLocation)
        #expect(world.looks == looks, "\(when)", sourceLocation: sourceLocation)
    }

    static func expectQuickLooks(_ known: ChromiumApps.Known, _ world: World, after earlier: Int = 0) {
        expectNoHelper(known, world, looks: earlier + 1, "look 1")
        for look in 2...quickLooks {
            world.advance(1.9)
            expectNoHelper(known, world, looks: earlier + look - 1, "1.9 s after look \(look - 1)")
            world.advance(0.2)
            expectNoHelper(known, world, looks: earlier + look, "2.1 s after look \(look - 1)")
        }
    }

    @Test func afterFiveLooksTwoSecondsApartTheLooksComeThirtySecondsApart() {
        let world = World()
        let known = world.known()
        #expect(ChromiumApps.Known.retry == 30)
        Self.expectQuickLooks(known, world)
        for look in (Self.quickLooks + 1)...(Self.quickLooks + 3) {
            world.advance(2.1)
            Self.expectNoHelper(known, world, looks: look - 1, "2.1 s after look \(look - 1)")
            world.advance(27.8)
            Self.expectNoHelper(known, world, looks: look - 1, "29.9 s after look \(look - 1)")
            world.advance(0.2)
            Self.expectNoHelper(known, world, looks: look, "30.1 s after look \(look - 1)")
        }
        #expect(world.listings == 0, "the bundle was listed")
    }

    @Test func theVolumeIsAskedOnceForOneLocationHoweverOftenHelpersAreLookedFor() {
        let world = World()
        let known = world.known()
        for look in 1...8 {
            Self.expectNoHelper(known, world, looks: look, "look \(look)")
            #expect(world.questions == [Self.first], "look \(look)")
            world.advance(ChromiumApps.Known.retry + 0.1)
        }
    }

    @Test func anAppFoundAtAnotherLocationHasItsVolumeAskedAgainOnce() {
        let world = World()
        let known = world.known()
        for (move, location) in [Self.first, Self.second, Self.first].enumerated() {
            world.move(to: location)
            for _ in 0..<3 {
                _ = Removable.told(known, Removable.appID)
                world.advance(ChromiumApps.Known.retry + 0.1)
            }
            #expect(world.questions == Array([Self.first, Self.second, Self.first].prefix(move + 1)), "location \(move + 1)")
        }
        #expect(world.looks == 9)
    }

    @Test func eachAppHasItsVolumeAskedOnItsOwn() {
        let world = World()
        let known = world.known()
        for _ in 0..<3 {
            for id in ["com.example.one", "com.example.two"] { #expect(Removable.told(known, id) == Told()) }
            world.advance(ChromiumApps.Known.retry + 0.1)
        }
        #expect(world.questions == [Self.first, Self.first])
        #expect(world.looks == 6)
    }

    @Test(arguments: 1...7)
    func aHelperThatAppearsLaterIsFoundAtTheNextLookAndTheAnswerStays(_ emptyLooks: Int) {
        let world = World()
        let known = world.known()
        for look in 1...emptyLooks {
            Self.expectNoHelper(known, world, looks: look, "look \(look)")
            if look < emptyLooks { world.advance(look < Self.quickLooks ? 2.1 : 30.1) }
        }
        world.start(Self.renderer)
        let wait: TimeInterval = emptyLooks < Self.quickLooks ? 2 : 30
        world.advance(wait - 0.1)
        Self.expectNoHelper(known, world, looks: emptyLooks, "before the next look")
        world.advance(0.2)
        #expect(Removable.told(known, Removable.appID) == Self.electron, "at the next look")
        world.quit()
        for _ in 0..<3 {
            world.advance(ChromiumApps.Known.retry + 0.1)
            #expect(Removable.told(known, Removable.appID) == Self.electron, "after its helpers quit")
        }
        #expect(world.looks == emptyLooks + 1 && world.questions == [Self.first] && world.listings == 0)
    }

    @Test(arguments: larks)
    func larkKeepsItsAnswerAndItsThirtySecondLook(_ id: String) {
        let world = World()
        world.start(ExternalAppHelpersTests.inFramework)
        let known = world.known()
        let unsettled = Told(unsettled: true, failed: true)
        #expect(Removable.told(known, id) == unsettled && world.lookups == 1, "at first")
        for look in 2...7 {
            for wait in [2.1, 27.8] {
                world.advance(wait)
                #expect(!known.isChromium(id) && known.isUnsettled(id) && world.lookups == look - 1, "\(wait) s on, before look \(look)")
            }
            world.advance(0.2)
            #expect(Removable.told(known, id) == unsettled && world.lookups == look, "look \(look)")
        }
        #expect(world.looks == 0 && world.listings == 0, "Lark's helpers or frameworks were read")
    }
}
