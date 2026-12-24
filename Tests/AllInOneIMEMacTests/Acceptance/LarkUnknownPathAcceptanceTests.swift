import AllInOneIMEMac
import Foundation
import Testing

struct LarkUnknownPathAcceptanceTests {
    typealias Recognition = LarkChromiumRecognitionAcceptanceTests
    typealias Failure = LarkProbeFailureAcceptanceTests
    typealias Clock = LarkBrandedProbeAcceptanceTests.Clock

    static let framework = "Contents/Frameworks/Acme Framework.framework"
    static let version = "120.0.6099.71"

    static let denied: [(closed: String, asked: String, chromium: Bool)] = [
        ("Contents", "Contents/Frameworks", false),
        (framework, "\(framework)/Versions", true),
        ("\(framework)/Versions/\(version)", "\(framework)/Versions/\(version)/Helpers/Acme Helper.app", true),
    ]

    @Test(arguments: denied.indices)
    func aPathWhoseExistenceCannotBeToldStaysUnsettledAndIsAskedAgainOnlyAfterTheRetry(index: Int) async throws {
        let (closed, asked, chromium) = Self.denied[index]
        let folder = try Recognition.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try Recognition.brandedChromium("Acme", name: "Acme", version: Self.version, in: folder)
        let parent = app.appendingPathComponent(closed, isDirectory: true)
        try Failure.permit(0o000, parent)
        defer { try? Failure.permit(0o755, parent) }
        var info = stat()
        let status = stat(app.appendingPathComponent(asked).path, &info)
        let error = errno
        try #require(status != 0 && error == EACCES, "premise: \(asked) answered \(status), errno \(error)")
        let clock = Clock()
        let known = ChromiumApps.Known(now: { clock.now }, locate: { $0 == Failure.acme ? app : nil })
        func expectUnsettled(_ answers: Failure.Answers, _ when: String) {
            #expect(answers.unsettled && answers.failed && !answers.branded, "\(closed) closed, \(when): \(answers)")
            if chromium { #expect(answers.chromium, "\(closed) closed, \(when): the key protection is gone") }
        }
        expectUnsettled(await Failure.ask(known), "at first")
        try Failure.permit(0o755, parent)
        clock.advance(ChromiumApps.Known.retry - 1)
        expectUnsettled(await Failure.ask(known), "within the retry interval")
        clock.advance(2)
        let after = await Failure.ask(known)
        #expect(after == Failure.Answers(unsettled: false, chromium: true, branded: true, failed: false),
                "\(closed) open again, after the retry interval: \(after)")
    }

    static let absent: [(String, [String])] = [
        ("the Frameworks folder", []),
        ("the Versions folder", ["Acme Framework.framework/Resources"]),
        ("the helper", ["Acme Framework.framework/Versions/\(version)/Helpers"]),
    ]

    @Test(arguments: absent.indices)
    func aPathThatIsDefinitelyAbsentSettlesAsNative(index: Int) async throws {
        let (missing, directories) = Self.absent[index]
        let folder = try Recognition.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try Recognition.bundle("Native", directories: directories, in: folder)
        if directories.isEmpty { try FileManager.default.removeItem(at: app.appendingPathComponent("Contents/Frameworks")) }
        let known = ChromiumApps.Known(now: { 100 }, locate: { $0 == Failure.acme ? app : nil })
        let answers = await Failure.ask(known)
        #expect(answers == Failure.Answers(unsettled: false, chromium: false, branded: false, failed: false),
                "without \(missing): \(answers)")
    }
}
