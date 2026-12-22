import AllInOneIMEMac
import Foundation
import Testing

struct LarkBrandedProbeAcceptanceTests {
    typealias Recognition = LarkChromiumRecognitionAcceptanceTests

    static let acme = "com.example.acme"

    static func known(_ app: URL, id: String = acme) -> ChromiumApps.Known {
        ChromiumApps.Known(now: { 100 }) { $0 == id ? app : nil }
    }

    static func knownHoldingBackgroundProbe(_ app: URL, until gate: DispatchSemaphore) -> ChromiumApps.Known {
        ChromiumApps.Known(now: {
            if pthread_main_np() == 0, gate.wait(timeout: .now() + 30) == .success { gate.signal() }
            return 100
        }, locate: { $0 == acme ? app : nil })
    }

    @MainActor
    @Test func onTheMainThreadTheFirstQuestionAboutABrandedAppKeepsTheProtectionWithoutRunningTheProbeAndItIsWokenOnceTheBackgroundProbeIsDone() async throws {
        let folder = try Recognition.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try Recognition.brandedChromium("Acme", name: "Acme", version: "120.0.6099.71", in: folder)
        let gate = DispatchSemaphore(value: 0)
        defer { gate.signal() }
        let known = Self.knownHoldingBackgroundProbe(app, until: gate)
        #expect(pthread_main_np() != 0, "premise: the test is not on the main thread")
        let wokenAtOnce = known.isBrandedChromium(Self.acme)
        #expect(!wokenAtOnce, "the first question on the main thread ran the branded probe: woken at once")
        #expect(!known.wakesWithEnhancedUserInterface(Self.acme), "a branded app is woken by the release's rule")
        gate.signal()
        var settled = false
        for _ in 0..<100 where !settled {
            try await Task.sleep(for: .milliseconds(50))
            settled = known.isBrandedChromium(Self.acme)
        }
        #expect(settled, "within 5 s the background probe did not make the app woken")
        #expect(known.isChromium(Self.acme), "after the probe the app is not Chromium")
        #expect(!known.isElectron(Self.acme) && !known.isWebViewHost(Self.acme), "the stored kind is Electron or a web view host")
    }

    @MainActor
    @Test func aBundleThatTurnsOutNotBrandedIsChromiumWhileTheProbeIsPendingAndNeitherAfter() async throws {
        let folder = try Recognition.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try Recognition.bundle("Plain", directories: ["Acme Framework.framework/Versions/A/Resources"], in: folder)
        let known = Self.known(app)
        let chromiumAtOnce = known.isChromium(Self.acme)
        #expect(chromiumAtOnce, "the first isChromium on the main thread answered false for a bundle that may be branded")
        var cleared = false
        for _ in 0..<100 where !cleared {
            try await Task.sleep(for: .milliseconds(50))
            cleared = !known.isChromium(Self.acme)
        }
        #expect(cleared, "within 5 s the probe did not settle the bundle as not Chromium")
        #expect(!known.wakesWithEnhancedUserInterface(Self.acme), "a bundle that is not branded is woken")
        #expect(!known.isBrandedChromium(Self.acme), "a bundle that is not branded is told as branded")
    }

    @MainActor
    @Test func manyBundlesAskedFromTheMainThreadAndFromBackgroundQueuesAllEndWokenAndStaySo() async throws {
        let folder = try Recognition.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        var apps: [String: URL] = [:]
        for index in 0..<12 {
            apps["com.example.app\(index)"] = try Recognition.brandedChromium("App\(index)", name: "App\(index)", version: "120.0.6099.71", in: folder)
        }
        let ids = apps.keys.sorted()
        let known = ChromiumApps.Known(now: { 100 }) { apps[$0] }
        let background = Task.detached {
            DispatchQueue.concurrentPerform(iterations: 48) { step in
                _ = known.isChromium(ids[step % ids.count])
                _ = known.isBrandedChromium(ids[(step * 5) % ids.count])
            }
        }
        for id in ids { _ = known.isBrandedChromium(id) }
        await background.value
        var all = false
        for _ in 0..<100 where !all {
            try await Task.sleep(for: .milliseconds(50))
            all = ids.allSatisfy { known.isBrandedChromium($0) }
        }
        #expect(all, "within 5 s not every bundle ended woken: \(ids.filter { !known.isBrandedChromium($0) })")
        try await Task.sleep(for: .milliseconds(500))
        #expect(ids.allSatisfy { known.isBrandedChromium($0) && known.isChromium($0) }, "a stored kind was undone")
    }

    @Test func offTheMainThreadTheAnswerIsRightAtOnce() async throws {
        let folder = try Recognition.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try Recognition.brandedChromium("Acme", name: "Acme", version: "120.0.6099.71", in: folder)
        let known = Self.known(app)
        let answers = await Task.detached { (known.isChromium(Self.acme), known.isBrandedChromium(Self.acme)) }.value
        #expect(answers.0 && answers.1, "off the main thread the first answer was Chromium \(answers.0), woken \(answers.1)")
    }

    static let named: [(String, String, String)] = [
        ("an Electron bundle with a numbered version and an Electron Helper", "Electron Framework.framework/Versions/1.2.3.4/Helpers/Electron Helper.app/Contents/MacOS", "electron"),
        ("a CEF bundle with a numbered version and a helper of its name", "Chromium Embedded Framework.framework/Versions/1.2.3.4/Helpers/Chromium Embedded Helper.app/Contents/MacOS", "cef"),
        ("a browser framework with a numbered version and a helper of its name", "Google Chrome Framework.framework/Versions/1.2.3.4/Helpers/Google Chrome Helper.app/Contents/MacOS", "chrome"),
    ]

    @MainActor
    @Test(arguments: named.map(\.0))
    func aBundleWhoseFrameworkNamesAlreadyTellAKindIsNeverToldAsBrandedAndNeverWoken(name: String) async throws {
        let (_, directory, kind) = try #require(Self.named.first { $0.0 == name })
        let folder = try Recognition.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try Recognition.bundle("Named", directories: [directory, "Squirrel.framework"], in: folder)
        let known = Self.known(app, id: "com.example.\(kind)")
        let id = "com.example.\(kind)"
        #expect(known.isChromium(id), "\(name): the kind was not told at once on the main thread")
        #expect(known.isElectron(id) == (kind == "electron"), "\(name): Electron answered wrongly")
        try await Task.sleep(for: .milliseconds(300))
        #expect(!known.isBrandedChromium(id), "\(name): told as branded")
        #expect(!known.wakesWithEnhancedUserInterface(id), "\(name): told as branded and woken with AXEnhancedUserInterface")
    }

    final class Clock: @unchecked Sendable {
        private let lock = NSLock()
        private var seconds: TimeInterval = 100
        private var listings = 0
        var count: Int { lock.withLock { listings } }
        var now: TimeInterval { lock.withLock { seconds } }
        func advance(_ by: TimeInterval) { lock.withLock { seconds += by } }
        func listing(_ names: [String]) -> [String]? {
            lock.withLock {
                listings += 1
                return listings == 1 ? nil : names
            }
        }
    }

    @Test func aFailedFrameworkListingIsNotAKindAndTheBundleIsAskedAgainAfterTheRetry() async throws {
        let folder = try Recognition.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try Recognition.brandedChromium("Acme", name: "Acme", version: "120.0.6099.71", in: folder)
        let clock = Clock()
        let known = ChromiumApps.Known(retry: 30, now: { clock.now }, listFrameworks: { clock.listing(BrandedChromium.frameworkNames(in: $0) ?? []) },
                                       locate: { $0 == Self.acme ? app : nil })
        let first = await Task.detached { known.isChromium(Self.acme) }.value
        #expect(!first, "the first answer after a failed listing was Chromium")
        clock.advance(31)
        let later = await Task.detached { (known.isChromium(Self.acme), known.isBrandedChromium(Self.acme)) }.value
        #expect(later.0 && later.1, "after the retry the answer is Chromium \(later.0), woken \(later.1): the failed listing was stored as a kind")
    }

    @Test func aBundleWithoutAFrameworksFolderIsListedOnceAndStaysNeither() async throws {
        let folder = try Recognition.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = folder.appendingPathComponent("Plain.app", isDirectory: true)
        try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
        let clock = Clock()
        let counter = Clock()
        let known = ChromiumApps.Known(retry: 30, now: { clock.now }, listFrameworks: { bundle in
            _ = counter.listing([])
            return BrandedChromium.frameworkNames(in: bundle)
        }, locate: { $0 == Self.acme ? app : nil })
        for _ in 0..<3 {
            let answer = await Task.detached { (known.isChromium(Self.acme), known.wakesWithEnhancedUserInterface(Self.acme)) }.value
            #expect(!answer.0 && !answer.1, "a bundle with no frameworks is Chromium \(answer.0), woken \(answer.1)")
            #expect(!known.isBrandedChromium(Self.acme), "a bundle with no frameworks is told as branded")
            clock.advance(31)
        }
        #expect(counter.count == 1, "the bundle was listed \(counter.count) times: an app without a Frameworks folder is asked again every retry")
    }
}
