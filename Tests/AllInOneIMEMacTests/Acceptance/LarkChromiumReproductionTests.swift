import AllInOneIMEMac
import Foundation
import Testing

struct LarkChromiumReproductionTests {
    static func known(_ id: String, _ framework: String, in folder: URL) throws -> ChromiumApps.Known {
        let app = try ChromiumAppsTests.bundle("App", [framework], in: folder)
        return ChromiumApps.Known(now: { 100 }) { $0 == id ? app : nil }
    }

    @Test func anAppBuiltLikeLarkIsToldAsChromiumAlone() throws {
        let folder = try ChromiumAppsTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let id = "com.larksuite.larkApp"
        let known = try Self.known(id, "Lark Framework.framework/Versions/147.0.7727.149/Helpers/Lark Helper.app", in: folder)
        #expect(known.isChromium(id))
        #expect(!known.isElectron(id))
        #expect(!known.isWebViewHost(id))
    }

    @Test func anAppBuiltLikeLarkWhoseFoldersListingFailedOnceIsToldAfterTheRetryTime() throws {
        final class World: @unchecked Sendable {
            var now: TimeInterval = 1000
            var listings = 0
        }
        let folder = try ChromiumAppsTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let id = "com.larksuite.larkApp"
        let framework = "Lark Framework.framework/Versions/147.0.7727.149/Helpers/Lark Helper.app"
        let app = try ChromiumAppsTests.bundle("App", [framework], in: folder)
        let world = World()
        let known = ChromiumApps.Known(now: { world.now }, listFrameworks: { bundle in
            world.listings += 1
            return world.listings == 1 ? nil : ChromiumApps.frameworkNames(in: bundle)
        }, locate: { $0 == id ? app : nil })
        #expect(!known.isChromium(id))
        #expect(!known.isChromium(id))
        world.now += ChromiumApps.Known.retry + 1
        #expect(known.isChromium(id))
        #expect(!known.isElectron(id))
        #expect(!known.isWebViewHost(id))
    }

    @Test func aNativeAppWithAFrameworkOfItsOwnNameIsNotToldAsChromium() throws {
        let folder = try ChromiumAppsTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let id = "com.example.native"
        let known = try Self.known(id, "Foo Framework.framework/Versions/147.0.7727.149/Resources", in: folder)
        #expect(!known.isChromium(id))
    }
}
