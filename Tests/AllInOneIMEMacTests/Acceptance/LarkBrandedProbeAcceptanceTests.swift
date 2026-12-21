import AllInOneIMEMac
import Foundation
import Testing

struct LarkBrandedProbeAcceptanceTests {
    typealias Recognition = LarkChromiumRecognitionAcceptanceTests

    static let acme = "com.example.acme"

    static func known(_ app: URL, id: String = acme) -> ChromiumApps.Known {
        ChromiumApps.Known(now: { 100 }) { $0 == id ? app : nil }
    }

    @MainActor
    @Test func onTheMainThreadTheFirstQuestionAboutABrandedAppAnswersWithoutTheProbeAndTheBackgroundProbeThenStoresTheKind() async throws {
        let folder = try Recognition.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try Recognition.brandedChromium("Acme", name: "Acme", version: "120.0.6099.71", in: folder)
        let known = Self.known(app)
        #expect(pthread_main_np() != 0, "premise: the test is not on the main thread")
        #expect(!known.isChromium(Self.acme), "the first question on the main thread ran the branded probe: Chromium at once")
        #expect(!known.wakesWithEnhancedUserInterface(Self.acme), "the first question on the main thread answered woken at once")
        var settled = false
        for _ in 0..<100 where !settled {
            try await Task.sleep(for: .milliseconds(50))
            settled = known.isChromium(Self.acme)
        }
        #expect(settled, "within 5 s the background probe did not store Chromium")
        #expect(known.wakesWithEnhancedUserInterface(Self.acme), "after the background probe the app is not woken")
        #expect(!known.isElectron(Self.acme) && !known.isWebViewHost(Self.acme), "the stored kind is Electron or a web view host")
    }

    @Test func offTheMainThreadTheAnswerIsRightAtOnce() async throws {
        let folder = try Recognition.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try Recognition.brandedChromium("Acme", name: "Acme", version: "120.0.6099.71", in: folder)
        let known = Self.known(app)
        let answers = await Task.detached { (known.isChromium(Self.acme), known.wakesWithEnhancedUserInterface(Self.acme)) }.value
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
        #expect(!known.wakesWithEnhancedUserInterface(id), "\(name): told as branded and woken with AXEnhancedUserInterface")
    }
}
