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
    @Test @MainActor func theBrandedShapeReadsNeverRunOnTheMainThread() async throws {
        let folder = try LarkChromiumRecognitionAcceptanceTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let lark = try LarkChromiumRecognitionAcceptanceTests.brandedChromium("Lark", name: "Lark", version: "147.0.7727.149", in: folder)
        let id = LarkChromiumRecognitionAcceptanceTests.larkID
        let reads = ProbeThreads()
        let known = ChromiumApps.Known(
            now: { 100 },
            listFrameworks: ChromiumApps.frameworkNames(in:),
            brandedChromium: { bundle, names in
                reads.record()
                Thread.sleep(forTimeInterval: 0.4)
                return ChromiumApps.hasBrandedChromium(bundle: bundle, frameworks: names)
            }
        ) { $0 == id ? lark : nil }
        #expect(ProbeThreads.onMainThread(), "premise: this test runs on the main thread")
        #expect(!known.isChromium(id), "a Lark-shaped app not yet probed was told as Chromium on the main thread (its old-path answer is no)")
        #expect(!known.isChromium(id) && !known.isElectron(id) && !known.isWebViewHost(id), "the pending answer is not the old path's")
        let deadline = Date().addingTimeInterval(10)
        while !known.isChromium(id), Date() < deadline { try await Task.sleep(nanoseconds: 20_000_000) }
        #expect(known.isChromium(id), "the main thread never got the cached answer after the probe")
        #expect(!known.isElectron(id) && !known.isWebViewHost(id), "the cached kind is not Chromium only")
        #expect(reads.count == 1, "the branded-shape probe ran \(reads.count) times, not once")
        #expect(!reads.onMain, "the branded-shape reads (Versions folders, helper app paths) ran on the main thread")
        _ = known.isChromium(id)
        #expect(reads.count == 1, "a cached app was probed again")
    }

    @Test @MainActor func anElectronNamedAppIsToldAtOnceWhileTheBrandedProbeRuns() async throws {
        let folder = try LarkChromiumRecognitionAcceptanceTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try LarkChromiumRecognitionAcceptanceTests.bundle("Elec", directories: ["Electron Framework.framework"], in: folder)
        let reads = ProbeThreads()
        let known = ChromiumApps.Known(
            now: { 100 },
            brandedChromium: { _, _ in
                reads.record()
                Thread.sleep(forTimeInterval: 0.4)
                return false
            }
        ) { $0 == "com.example.elec" ? app : nil }
        #expect(known.isElectron("com.example.elec"), "an app with Electron Framework.framework was not told at once, as release-0.7.9 did")
        #expect(known.isChromium("com.example.elec"), "an Electron app is not told as Chromium at once")
        try await Task.sleep(nanoseconds: 800_000_000)
        #expect(known.isElectron("com.example.elec"), "the answer changed once the probe was done")
        #expect(!reads.onMain, "the branded-shape reads ran on the main thread")
    }
}
