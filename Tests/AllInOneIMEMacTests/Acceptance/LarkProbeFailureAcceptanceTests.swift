import AllInOneIMEMac
import Foundation
import Testing

struct LarkProbeFailureAcceptanceTests {
    typealias Recognition = LarkChromiumRecognitionAcceptanceTests
    typealias Clock = LarkBrandedProbeAcceptanceTests.Clock

    static let acme = "com.example.acme"

    struct Answers: Equatable {
        let unsettled: Bool
        let chromium: Bool
        let branded: Bool
        let failed: Bool
    }

    static func ask(_ known: ChromiumApps.Known) async -> Answers {
        await Task.detached {
            Answers(unsettled: known.isUnsettled(acme), chromium: known.isChromium(acme),
                    branded: known.isBrandedChromium(acme), failed: known.listingFailed(acme))
        }.value
    }

    static func permit(_ permissions: Int, _ folder: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: folder.path)
    }

    @Test func aVersionsFolderThatCannotBeListedKeepsTheProtectionAndIsProbedAgainOnlyAfterTheRetry() async throws {
        let folder = try Recognition.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try Recognition.brandedChromium("Acme", name: "Acme", version: "120.0.6099.71", in: folder)
        let versions = app.appendingPathComponent("Contents/Frameworks/Acme Framework.framework/Versions", isDirectory: true)
        try Self.permit(0o000, versions)
        defer { try? Self.permit(0o755, versions) }
        try #require((try? FileManager.default.contentsOfDirectory(atPath: versions.path)) == nil, "premise: Versions can still be listed")
        let clock = Clock()
        let known = ChromiumApps.Known(now: { clock.now }, locate: { $0 == Self.acme ? app : nil })
        let kept = Answers(unsettled: true, chromium: true, branded: false, failed: true)
        let first = await Self.ask(known)
        #expect(first == kept, "while Versions cannot be listed: \(first)")
        try Self.permit(0o755, versions)
        clock.advance(ChromiumApps.Known.retry - 1)
        let within = await Self.ask(known)
        #expect(within == kept, "within the retry interval the bundle was probed again: \(within)")
        clock.advance(2)
        let after = await Self.ask(known)
        #expect(after == Answers(unsettled: false, chromium: true, branded: true, failed: false), "after the retry interval: \(after)")
    }

    @Test func aFrameworkWithoutAVersionsFolderIsDefinitelyNotBranded() async throws {
        let folder = try Recognition.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try Recognition.bundle("Flat", directories: ["Acme Framework.framework/Resources"], in: folder)
        let known = ChromiumApps.Known(now: { 100 }, locate: { $0 == Self.acme ? app : nil })
        let answers = await Self.ask(known)
        #expect(answers == Answers(unsettled: false, chromium: false, branded: false, failed: false), "no Versions folder: \(answers)")
    }
}
