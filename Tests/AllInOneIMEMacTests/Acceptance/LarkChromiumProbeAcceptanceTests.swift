import AllInOneIMEMac
import AllInOneIMETestSupport
import Foundation
import Testing

final class ProbeThreads: @unchecked Sendable {
    private let lock = NSLock()
    private var mains: [Bool] = []

    static func onMainThread() -> Bool { pthread_main_np() != 0 }

    func record() { lock.withLock { mains.append(ProbeThreads.onMainThread()) } }
    var count: Int { lock.withLock { mains.count } }
    var onMain: Bool { lock.withLock { mains.contains(true) } }
}

struct LarkChromiumProbeAcceptanceTests {
    @Test @MainActor func theFrameworkProbeNeverRunsOnTheMainThread() async throws {
        let folder = try LarkChromiumRecognitionAcceptanceTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let lark = try LarkChromiumRecognitionAcceptanceTests.brandedChromium("Lark", name: "Lark", version: "147.0.7727.149", in: folder)
        let id = LarkChromiumRecognitionAcceptanceTests.larkID
        let probes = ProbeThreads()
        let known = ChromiumApps.Known(
            now: { 100 },
            listFrameworks: { bundle in
                probes.record()
                return ChromiumApps.frameworkNames(in: bundle)
            }
        ) { $0 == id ? lark : nil }
        #expect(ProbeThreads.onMainThread(), "premise: this test runs on the main thread")
        #expect(!known.isChromium(id), "an app not yet probed was told as Chromium on the main thread")
        let deadline = Date().addingTimeInterval(10)
        while !known.isChromium(id), Date() < deadline { try await Task.sleep(nanoseconds: 20_000_000) }
        #expect(known.isChromium(id), "the main thread never got the cached answer after the probe")
        #expect(!known.isElectron(id) && !known.isWebViewHost(id), "the cached kind is not Chromium only")
        #expect(probes.count >= 1, "premise: the probe ran")
        #expect(!probes.onMain, "the framework probe (enumerating Frameworks and Versions) ran on the main thread")
        let runs = probes.count
        _ = known.isChromium(id)
        #expect(probes.count == runs, "a cached app was probed again")
    }
}
