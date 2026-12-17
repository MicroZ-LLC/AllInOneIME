import AllInOneIMETestSupport
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(Glibc)
import Glibc
#endif
import Testing
@testable import AllInOneIMECore

// The 0.7.8 audit's waits with no end that a user can't get out of: a language pack install whose Cancel left tar
// running (H21), an update check held up by a server that trickles bytes (H25), and a screenshot's thumbnail made
// outside the OCR deadline (H29). Each test waits with a deadline of its own, so the code as it was fails in seconds
// instead of hanging the run.

/// A task's result, waited for with a deadline (`result(of:within:)`): nil if it hadn't ended by then.
enum AuditDeadline {
    static func result<T: Sendable>(of task: Task<T, any Error>, within seconds: TimeInterval) async -> Result<T, any Error>? {
        let ended = Locked<Result<T, any Error>?>(initialState: nil)
        Task {
            let result = await task.result
            ended.withLock { $0 = result }
        }
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if let result = ended.withLock({ $0 }) { return result }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return ended.withLock { $0 }
    }
}

// MARK: - H21: cancelling a language pack install stops tar

struct AuditLanguagePackCancelAcceptanceTests {
    /// Lose the notification in one run. Keep that reproduction finite even if cancellation waits for tar's timeout.
    struct LongTar: ProcessLauncher {
        let executable: URL
        let loseExit: Bool
        let base = FoundationProcessLauncher()
        var canLaunch: Bool { base.canLaunch }
        var environment: [String: String] {
            var environment = base.environment
            environment["ALLINONEIME_TAR_TIMEOUT"] = loseExit ? "5" : nil
            return environment
        }
        var loginEnvironment: [String: String] { base.loginEnvironment }
        func isRunnable(_ program: URL) -> Bool { base.isRunnable(program) }
        func launch(_ spec: LaunchSpec) throws -> any LaunchedProcess {
            var redirected = spec
            redirected.executable = executable
            if loseExit { redirected.onExit = nil }
            return try base.launch(redirected)
        }
    }

    #if !os(Windows)
    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func cancellingTheInstallStopsTarAndEndsTheUnpackAtOnce(loseExit: Bool) async throws {
        let directory = TestScratch.temporary("audit-tar-cancel-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let pidFile = directory.appendingPathComponent("tar.pid")
        defer {
            if let pid = Self.pid(in: pidFile) { kill(pid, SIGKILL) }
            try? FileManager.default.removeItem(at: directory)
        }
        // A tar that takes 10 s (a big pack on a slow disk), then succeeds: its own end keeps the old wait finite.
        let tar = directory.appendingPathComponent("tar")
        let script = """
            #!/bin/sh
            echo $$ > '\(pidFile.path)'
            exec sleep 10
            """
        try Data(script.utf8).write(to: tar)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: tar.path)
        let platform = Platform(processes: LongTar(executable: tar, loseExit: loseExit))
        let archive = directory.appendingPathComponent("pack.tar.xz")
        let unpacked = directory.appendingPathComponent("data", isDirectory: true)
        try FileManager.default.createDirectory(at: unpacked, withIntermediateDirectories: true)

        let install = Task {
            try await Platform.$override.withValue(platform) {
                try await LanguagePackLibrary.unpackUnlessCancelled(archive, into: unpacked)
            }
        }
        // Cancelled once tar runs (Settings' Cancel, Remove, the automatic update started over).
        let started = Date().addingTimeInterval(5)
        while Self.pid(in: pidFile) == nil, Date() < started { try await Task.sleep(nanoseconds: 20_000_000) }
        let pid = try #require(Self.pid(in: pidFile), "the fake tar started")
        let cancelled = Date()
        install.cancel()

        // The code as it was waits for tar to end (10 s here, up to 300 s for a real one).
        let result = await AuditDeadline.result(of: install, within: 15)
        let waited = Date().timeIntervalSince(cancelled)
        #expect(waited < 2, "the unpack went on \(String(format: "%.1f", waited)) s after the install was cancelled")
        switch result {
        case nil: Issue.record("the unpack hadn't ended 15 s after the install was cancelled")
        case .success: Issue.record("a cancelled install's unpack ended as if it had finished, not with .cancelled")
        case let .failure(error): #expect(error as? LanguagePackError == .cancelled, "\(error)")
        }
        // tar itself is stopped, not left unpacking.
        let gone = Date().addingTimeInterval(2)
        while kill(pid, 0) == 0, Date() < gone { try await Task.sleep(nanoseconds: 20_000_000) }
        #expect(kill(pid, 0) != 0, "tar (pid \(pid)) still runs after the install was cancelled")
    }
    #endif

    static func pid(in file: URL) -> Int32? {
        (try? String(contentsOf: file, encoding: .utf8)).flatMap { Int32($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }
}

// MARK: - H25: the update check's manifest and signature arrive within `manifestTimeout`

/// Serves an update server on "this Mac" by full URL: a file whole, or a trickle (200, then one byte every 0.2 s until
/// the request is stopped, two minutes at most). Anything else is a 404.
final class AuditTrickleProtocol: URLProtocol, @unchecked Sendable {
    enum Answer: Sendable {
        case whole(Data)
        case trickle(Locked<Int>)
    }

    private static let answers = Locked(initialState: [String: Answer]())
    private let isStopped = Locked(initialState: false)

    static func serve(_ url: String, _ answer: Answer) {
        answers.withLock { $0[url] = answer }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        let answer = Self.answers.withLock { $0[url.absoluteString] }
        #if canImport(Darwin)
        let stub = self
        #else
        nonisolated(unsafe) let stub = self  // URLProtocol isn't Sendable off Apple platforms
        #endif
        Thread { stub.play(answer, url: url) }.start()
    }

    private func play(_ answer: Answer?, url: URL) {
        guard let response = HTTPURLResponse(url: url, statusCode: answer == nil ? 404 : 200, httpVersion: "HTTP/1.1",
                                             headerFields: ["Content-Type": "application/json"]) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        switch answer {
        case let .whole(data):
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        case let .trickle(sent):
            let end = Date().addingTimeInterval(120)
            while Date() < end {
                Thread.sleep(forTimeInterval: 0.2)
                if isStopped.withLock({ $0 }) { return }
                client?.urlProtocol(self, didLoad: Data(" ".utf8))
                sent.withLock { $0 += 1 }
            }
            client?.urlProtocolDidFinishLoading(self)
        case nil:
            client?.urlProtocol(self, didLoad: Data("Not Found".utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {
        isStopped.withLock { $0 = true }
    }
}

struct AuditUpdateManifestTimeoutAcceptanceTests {
    /// An updater for `base` with the update check's own configuration (its 30 s request and 3600 s resource timeouts
    /// kept), answered by `AuditTrickleProtocol`, and a manifest timeout of one second.
    func updater(_ base: String) throws -> Updater {
        let configuration = Updater.makeConfiguration()
        configuration.protocolClasses = [AuditTrickleProtocol.self] + (configuration.protocolClasses ?? [])
        var updater = Updater(manifestURL: try #require(URL(string: base + "update.json")), configuration: configuration,
                              currentVersion: "0.7.7", allowsLocalHTTP: true)
        updater.manifestTimeout = 1
        return updater
    }

    /// How long the check may take to give up: far more than giving up takes, whatever the load (GitHub's runners took
    /// 3.3 s, then more than 8 s, running the core's tests in parallel), and half the trickle's 120 s, which the code as
    /// it was read to its end (else to the resource timeout: an hour).
    static let givesUpWithin: TimeInterval = 60

    func expectFailsWithinTheManifestTimeout(_ updater: Updater, _ what: String, sent: Locked<Int>) async {
        let started = Date()
        let check = Task { _ = try await updater.fetchManifest() }
        let result = await AuditDeadline.result(of: check, within: Self.givesUpWithin)
        let waited = Date().timeIntervalSince(started)
        switch result {
        case nil:
            check.cancel()
            Issue.record("the update check still waited for \(what) after \(Int(Self.givesUpWithin)) s, with manifestTimeout = 1")
        case .success:
            Issue.record("a \(what) that never ended was taken as complete")
        case let .failure(error):
            #expect(error as? UpdateError == .unreachable("127.0.0.1"), "\(error)")
            #expect(sent.withLock { $0 } >= 2, "the check never received a trickle from \(what)")
            #expect(waited >= 0.9, "the check gave up on \(what) before manifestTimeout = 1")
        }
    }

    @Test(.timeLimit(.minutes(3)))
    func aManifestThatTricklesInFailsWithinManifestTimeout() async throws {
        let base = "http://127.0.0.1/audit-trickle-\(UUID().uuidString.prefix(8).lowercased())/"
        let sent = Locked(initialState: 0)
        AuditTrickleProtocol.serve(base + "update.json", .trickle(sent))
        AuditTrickleProtocol.serve(base + "update.json.sig", .whole(Data("c2lnbmF0dXJl".utf8)))
        await expectFailsWithinTheManifestTimeout(try updater(base), "the manifest", sent: sent)
    }

    @Test(.timeLimit(.minutes(3)))
    func aSignatureThatTricklesInFailsWithinManifestTimeout() async throws {
        let base = "http://127.0.0.1/audit-trickle-\(UUID().uuidString.prefix(8).lowercased())/"
        AuditTrickleProtocol.serve(base + "update.json", .whole(Data(#"{"schema":1}"#.utf8)))
        let sent = Locked(initialState: 0)
        AuditTrickleProtocol.serve(base + "update.json.sig", .trickle(sent))
        await expectFailsWithinTheManifestTimeout(try updater(base), "the signature", sent: sent)
    }
}

// MARK: - H29: the screenshot's thumbnail is made within the OCR deadline

struct AuditScreenshotThumbnailDeadlineAcceptanceTests {
    /// Reads text at once, but takes long to make the image smaller (a huge screenshot, a busy Mac): `downscaled` blocks
    /// until released (`release`), 10 s at most.
    final class SlowThumbnails: TextRecognizer, @unchecked Sendable {
        private let gate = DispatchSemaphore(value: 0)

        func recognize(image: Data, languages: [String]) async throws -> [RecognizedLine] {
            [RecognizedLine(text: "See you at noon", box: CGRect(x: 0.05, y: 0.1, width: 0.5, height: 0.05), confidence: 0.9)]
        }

        func downscaled(_ image: Data, longSide: Int) -> PromptImage? {
            _ = gate.wait(timeout: .now() + 10)
            return nil
        }

        func release() {
            gate.signal()
            gate.signal()
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func aSlowThumbnailEndsTheReadAtItsTimeout() async {
        let recognizer = SlowThumbnails()
        defer { recognizer.release() }
        let started = Date()
        let read = Task {
            _ = try await ScreenText.recognizeWithImage(Data([0x89, 0x50, 0x4E, 0x47]), with: recognizer, languages: ["en-US"],
                                                        timeout: 1)
        }
        // The code as it was makes the thumbnail first, for as long as it takes (10 s here), and only then starts the clock.
        let result = await AuditDeadline.result(of: read, within: 4)
        let waited = Date().timeIntervalSince(started)
        recognizer.release()
        switch result {
        case nil: Issue.record("the screenshot was still being read 4 s after it started, with timeout = 1")
        case .success: Issue.record("the read ended without a timeout, after \(String(format: "%.1f", waited)) s")
        case let .failure(error):
            #expect(error as? ScreenText.Problem == .timedOut, "\(error)")
            #expect(waited < 2.5, "the read took \(String(format: "%.1f", waited)) s, with timeout = 1")
        }
    }
}
