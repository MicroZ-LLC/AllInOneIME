import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Independent acceptance contract for "a pack the user removes while its automatic update downloads stays removed"
// (AllInOneIME 0.7.7, the review of 0.7.7/gpl-out-of-app, its blocker B2; the spec's A4: "A user who removed the pack
// gets no download (the pack is not installed)"), written from the review's text by a separate agent; the implementer
// doesn't edit it (AGENTS.md rule 11).
//
// The review: the silent update of the Chinese pack (installed 1.0.0, the signed index offering 1.1.0) is under way, its
// archive downloading, when the user removes the pack (Settings' Remove: `LanguagePackStore.remove`). When the update's
// run ends, the pack must not be installed: the update may only swap a newer version in for the installed one, never put
// one where there is none any more. That ending is no failed attempt of the update (no failure counted: the Doctor's
// "needs an update", shown after `LanguagePackAutoUpdate.failuresShown` failures in a row, never comes of removals). The
// shell's own half (cancelling its silent update on Remove) no test target reaches.
//
// How it is checked, offline: LanguagePackTests' library (`TestPackLibrary`: an index signed with a key made for the
// test, the archives the system's tar packs), served by a stub of this file's own that, when the newer archive is asked
// for, first does what the user does: removes the pack. The trigger is AutomaticPackUpdateAcceptanceTests'
// `AutoUpdateSeam.trigger` (the one place the automatic update's entry point is named).

/// Serves canned responses by full URL, per host (each test has its own), and runs a host's `onArchive` once, on the
/// first request for an archive (`/assets/`), before it answers: the user's Remove while the download is on its way.
final class PackRemovedMidUpdateStub: URLProtocol, @unchecked Sendable {
    struct Host {
        var responses: [String: Data] = [:]
        var onArchive: (@Sendable () -> Void)?
        var asked: [String] = []
    }

    private static let hosts = Locked<[String: Host]>(initialState: [:])

    static func serve(_ url: String, _ body: Data) {
        let host = URL(string: url)?.host ?? ""
        hosts.withLock { $0[host, default: Host()].responses[url] = body }
    }

    /// `action` runs once, on the next request for an archive of `host`.
    static func onNextArchive(host: String, _ action: @escaping @Sendable () -> Void) {
        hosts.withLock { $0[host, default: Host()].onArchive = action }
    }

    static func asked(host: String) -> [String] { hosts.withLock { $0[host]?.asked ?? [] } }

    static func forget(host: String) { _ = hosts.withLock { $0.removeValue(forKey: host) } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        let host = url.host ?? ""
        let (body, action) = Self.hosts.withLock { hosts -> (Data?, (@Sendable () -> Void)?) in
            hosts[host, default: Host()].asked.append(url.absoluteString)
            var action: (@Sendable () -> Void)?
            if url.path.contains("/assets/") {
                action = hosts[host]?.onArchive
                hosts[host]?.onArchive = nil
            }
            return (hosts[host]?.responses[url.absoluteString], action)
        }
        action?()
        let status = body == nil ? 404 : 200
        if let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: [:]) {
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        }
        client?.urlProtocol(self, didLoad: body ?? Data("Not Found".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@Suite("A pack removed during its automatic update stays removed", .serialized)
struct AutoUpdateRemovedPackAcceptanceTests {
    static let appVersion = "0.7.7"
    static let start = Date(timeIntervalSince1970: 1_796_000_000)
    /// More than the 6 hours an attempt waits after a failed one: each trigger here may try.
    static let later: TimeInterval = 6 * 3600 + 60

    /// A user who types Chinese (pinyin, no shape code), the update check on.
    static var config: Config {
        var config = Config.fresh
        config.setOrder([Language.chinese, .english])
        return config
    }

    /// The pack's data, its dictionary saying which version it is.
    static func data(_ version: String) -> [String: String] {
        ["default.yaml": "config_version: \(version)", "rime_ice.schema.yaml": "schema: {}", "build/rime_ice.table.bin": "table \(version)",
         "cn_dicts/8105.dict.yaml": "dictionary \(version)"]
    }

    /// The newer pack as 0.7.7's spec has it: also Quick's data, the Cangjie table and rime-ice's `lua/`.
    static func newPack(_ version: String) -> [String: String] {
        var files = data(version)
        for name in PinyinScheme.quickData { files[name] = "# \(name)" }
        files[ShapeCode.cangjie.tablePath] = "日\ta\n"
        files["lua/date_translator.lua"] = "-- date_translator (stand-in)\n"
        files["lua/lunar.db"] = "\u{0}lunar\u{0}"
        files["lua/LICENSE"] = "rime-ice's LICENSE (stand-in)\n"
        return files
    }

    /// The library of `lib` (its key, its packs folder), its server this file's stub.
    static func library(_ lib: TestPackLibrary) throws -> LanguagePackLibrary {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [PackRemovedMidUpdateStub.self]
        return LanguagePackLibrary(baseURL: try #require(URL(string: lib.base)), publicKey: lib.key.publicKey.rawRepresentation,
                                   configuration: configuration, appVersion: appVersion, store: lib.store)
    }

    /// Serves `archive` and returns its index entry.
    static func publish(_ lib: TestPackLibrary, _ archive: Data, version: String, minAppVersion: String) -> [String: Any] {
        let name = "zh-pinyin-\(version)-\(UUID().uuidString.prefix(4)).tar.xz"
        PackRemovedMidUpdateStub.serve(lib.base + "assets/" + name, archive)
        return ["id": "zh-pinyin", "version": version, "minAppVersion": minAppVersion, "url": "assets/" + name,
                "sha256": PluginLibrary.sha256(archive), "size": archive.count, "installedSize": 100]
    }

    /// Serves the signed index of `packs`.
    static func serveIndex(_ lib: TestPackLibrary, _ packs: [[String: Any]]) throws {
        let data = try JSONSerialization.data(withJSONObject: ["schema": 1, "packs": packs], options: [.sortedKeys])
        PackRemovedMidUpdateStub.serve(lib.base + "packs.json", data)
        PackRemovedMidUpdateStub.serve(lib.base + "packs.json.sig", Data(try lib.key.signature(for: data).base64EncodedString().utf8))
    }

    /// The user installs 1.0.0 (Settings' Download, the index offering only it), as a user of 0.7.6 has it.
    static func userInstallsOld(_ lib: TestPackLibrary, _ old: [String: Any]) async throws {
        try serveIndex(lib, [old])
        let record = try await library(lib).install(.chinesePinyin)
        try #require(record.version == "1.0.0" && lib.store.installed(.chinesePinyin)?.version == "1.0.0")
    }

    /// One trigger of the automatic update at `time`, the index offering `old` and `newer`, the user removing the pack
    /// as the newer archive is asked for. Returns whether the removal happened during the run.
    static func triggerWhileTheUserRemoves(_ lib: TestPackLibrary, old: [String: Any], newer: [String: Any], at time: Date) async throws -> Bool {
        try serveIndex(lib, [old, newer])
        let removal = Locked<Result<Void, Error>?>(initialState: nil)
        let store = lib.store
        PackRemovedMidUpdateStub.onNextArchive(host: lib.host) {
            let result = Result { try store.remove(.chinesePinyin) }
            removal.withLock { $0 = result }
        }
        await AutoUpdateSeam.trigger(try library(lib), config: config, now: time)
        guard let result = removal.withLock({ $0 }) else { return false }
        try result.get()  // the user's Remove itself must work
        return true
    }

    static func leftovers(_ lib: TestPackLibrary) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: lib.store.directory.path)) ?? []).filter { $0.contains(".tmp-") }
    }

    /// 1.0.0 installed, the index offering 1.1.0 for this app; the user removes the pack while the automatic update
    /// downloads 1.1.0. When the run ends the pack is not installed: no record, no folder, no 1.1.0 data, nothing left
    /// aside.
    @Test(.enabled(if: Available.packArchives, "no language packs on Linux yet"))
    func aPackRemovedWhileItsUpdateDownloadsStaysRemoved() async throws {
        let lib = TestPackLibrary()
        defer { lib.cleanUp(); PackRemovedMidUpdateStub.forget(host: lib.host) }
        let old = Self.publish(lib, try lib.archive(version: "1.0.0", files: Self.data("1.0.0")), version: "1.0.0", minAppVersion: "0.7.6")
        let newer = Self.publish(lib, try lib.archive(version: "1.1.0", files: Self.newPack("1.1.0")), version: "1.1.0", minAppVersion: Self.appVersion)
        try await Self.userInstallsOld(lib, old)

        let removed = try await Self.triggerWhileTheUserRemoves(lib, old: old, newer: newer, at: Self.start)
        try #require(removed, "the newer archive was never asked for (the update didn't run): \(PackRemovedMidUpdateStub.asked(host: lib.host))")

        let installed = lib.store.installed(.chinesePinyin)
        #expect(installed == nil, "the pack the user removed came back: \(installed.map { "\($0.version) (\($0.source))" } ?? "")")
        let folder = lib.store.folder(.chinesePinyin)
        #expect(!FileManager.default.fileExists(atPath: folder.path), "the removed pack's folder is back: \(folder.path)")
        #expect(Self.leftovers(lib).isEmpty, "nothing left aside: \(Self.leftovers(lib))")
    }

    /// Removals during the update are no failed attempts: after three of them in a row (each more than 6 hours after the
    /// last, the user installing 1.0.0 again in between), 1.0.0 installed again shows no "needs an update" (the Doctor's
    /// row comes after three failures in a row); the next trigger, nobody removing anything, updates it to 1.1.0.
    @Test(.enabled(if: Available.packArchives, "no language packs on Linux yet"))
    func removalsDuringTheUpdateAreNoFailures() async throws {
        let lib = TestPackLibrary()
        defer { lib.cleanUp(); PackRemovedMidUpdateStub.forget(host: lib.host) }
        let old = Self.publish(lib, try lib.archive(version: "1.0.0", files: Self.data("1.0.0")), version: "1.0.0", minAppVersion: "0.7.6")
        let newer = Self.publish(lib, try lib.archive(version: "1.1.0", files: Self.newPack("1.1.0")), version: "1.1.0", minAppVersion: Self.appVersion)
        var time = Self.start

        for round in 1...LanguagePackAutoUpdate.failuresShown {
            try await Self.userInstallsOld(lib, old)
            let removed = try await Self.triggerWhileTheUserRemoves(lib, old: old, newer: newer, at: time)
            try #require(removed, "round \(round): the newer archive was never asked for")
            #expect(lib.store.installed(.chinesePinyin) == nil, "round \(round): the pack the user removed came back")
            time += Self.later
        }

        try await Self.userInstallsOld(lib, old)
        let library = try Self.library(lib)
        #expect(!lib.store.autoUpdateKeepsFailing(.chinesePinyin), "removals were counted as failed updates")
        #expect(AutoUpdateSeam.doctorFact(library, config: Self.config) == .installed,
                "1.0.0 installed again: no \"needs an update\" after the user's removals")

        try Self.serveIndex(lib, [old, newer])
        await AutoUpdateSeam.trigger(library, config: Self.config, now: time)
        #expect(lib.store.installed(.chinesePinyin)?.version == "1.1.0",
                "nobody removing it, the update installs 1.1.0: \(lib.store.installed(.chinesePinyin)?.version ?? "nothing installed")")
    }
}
