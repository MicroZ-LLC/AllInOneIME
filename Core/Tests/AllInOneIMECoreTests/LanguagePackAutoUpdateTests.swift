import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// The Chinese pack's automatic update (`LanguagePackAutoUpdate`) on a stub library (`TestPackLibrary`): what each trigger
/// comes to, what is kept between them, and the Doctor's row. The spec's whole contract:
/// `AutomaticPackUpdateAcceptanceTests`.
@Suite(.serialized)
struct LanguagePackAutoUpdateTests {
    static let start = Date(timeIntervalSince1970: 1_796_000_000)
    static var config: Config {
        var config = Config.fresh
        config.setOrder([Language.chinese, .english])
        return config
    }

    static func installOld(_ lib: TestPackLibrary) async throws {
        try lib.serveIndex([lib.publish(try lib.archive(version: "1.0.0"), version: "1.0.0", minAppVersion: "0.7.6")])
        _ = try await lib.library(appVersion: "0.7.7").install(.chinesePinyin)
    }

    static func offer(_ lib: TestPackLibrary, _ version: String, badHash: Bool = false) throws {
        try lib.serveIndex([lib.publish(try lib.archive(version: "1.0.0"), version: "1.0.0", minAppVersion: "0.7.6"),
                            lib.publish(try lib.archive(version: version), version: version, minAppVersion: "0.7.7",
                                        sha256: badHash ? String(repeating: "b", count: 64) : nil)])
    }

    static func run(_ lib: TestPackLibrary, at time: Date, config: Config = config) async -> LanguagePackAutoUpdate.Outcome {
        await LanguagePackAutoUpdate.run(library: lib.library(appVersion: "0.7.7"), config: config, now: time)
    }

    @Test(.enabled(if: Available.packArchives, "no language packs on Linux yet"))
    func eachTriggerSaysWhatItCameTo() async throws {
        let lib = TestPackLibrary()
        defer { lib.cleanUp() }
        #expect(await Self.run(lib, at: Self.start) == .notInstalled)
        try await Self.installOld(lib)
        try Self.offer(lib, "1.1.0")
        var off = Self.config
        off.checkForUpdates = false
        #expect(await Self.run(lib, at: Self.start, config: off) == .off)
        guard case let .installed(record) = await Self.run(lib, at: Self.start) else {
            Issue.record("not installed")
            return
        }
        #expect(record.version == "1.1.0" && lib.store.installed(.chinesePinyin) == record)
        #expect(await Self.run(lib, at: Self.start + 60) == .upToDate)
        #expect(!FileManager.default.fileExists(atPath: lib.store.autoUpdateFile(.chinesePinyin).path))
    }

    /// Failures: kept beside the pack, never in its folder; a trigger within six hours of one waits (a date in the
    /// future, the clock set back, counts as long ago); the third in a row shows the Doctor's row with its own words;
    /// the pack removed forgets them.
    @Test(.enabled(if: Available.packArchives, "no language packs on Linux yet"))
    func failuresAreKeptBesideThePack() async throws {
        let lib = TestPackLibrary()
        defer { lib.cleanUp() }
        try await Self.installOld(lib)
        try Self.offer(lib, "1.1.0", badHash: true)
        #expect(await Self.run(lib, at: Self.start) == .failed)
        #expect(await Self.run(lib, at: Self.start + 3600) == .waiting)
        #expect(LanguagePackAutoUpdate.isRecent(Self.start, now: Self.start + 5.9 * 3600))
        #expect(!LanguagePackAutoUpdate.isRecent(Self.start + 3600, now: Self.start), "a failure in the future: long ago")
        #expect(await Self.run(lib, at: Self.start - 3600) == .failed, "the clock set back: tried")
        #expect(!lib.store.autoUpdateKeepsFailing(.chinesePinyin))
        #expect(await Self.run(lib, at: Self.start + 7 * 3600) == .failed)
        #expect(lib.store.autoUpdateKeepsFailing(.chinesePinyin))
        let folder = try FileManager.default.contentsOfDirectory(atPath: lib.store.folder(.chinesePinyin).path)
        #expect(!folder.contains { $0.contains("autoupdate") }, "nothing written into the pack's folder: \(folder)")

        var facts = Doctor.Facts()
        facts.config = Self.config
        facts.packs = [.chinese: .of(.chinesePinyin, in: lib.store, for: Self.config)]
        let row = Doctor.findings(facts, language: "en").first { $0.area == .languagePacks && $0.fix == .downloadPack(.chinese) }
        #expect(row?.title == "The Chinese language pack needs an update")
        #expect(row?.detail == "A newer Chinese language pack couldn't be installed automatically; the installed one stays in use")

        try lib.store.remove(.chinesePinyin)
        #expect(!FileManager.default.fileExists(atPath: lib.store.autoUpdateFile(.chinesePinyin).path))
    }

    /// The update only ever swaps the newer version in for the installed pack: with the pack removed before it goes in
    /// place, nothing is put there (`LanguagePackError.removed`), nothing is left aside; a user's download still installs
    /// where there is none. (The user's Remove while the archive downloads: AutoUpdateRemovedPackAcceptanceTests.)
    @Test(.enabled(if: Available.packArchives, "no language packs on Linux yet"))
    func anUpdateOnlyReplacesTheInstalledPack() async throws {
        let lib = TestPackLibrary()
        defer { lib.cleanUp() }
        try await Self.installOld(lib)
        try Self.offer(lib, "1.1.0")
        let library = lib.library(appVersion: "0.7.7")
        let old = try #require(lib.store.installed(.chinesePinyin))
        let entry = try #require(library.newest(.chinesePinyin, in: try await library.fetchIndex()))
        try lib.store.remove(.chinesePinyin)
        await #expect(throws: LanguagePackError.removed(LanguagePack.chinesePinyin.id)) {
            try await library.install(entry, pack: .chinesePinyin, replacing: old)
        }
        #expect(lib.store.installed(.chinesePinyin) == nil)
        #expect(!FileManager.default.fileExists(atPath: lib.store.folder(.chinesePinyin).path))
        let left = try FileManager.default.contentsOfDirectory(atPath: lib.store.directory.path).filter { $0.contains(".tmp-") }
        #expect(left.isEmpty, "nothing left aside: \(left)")
        #expect(await Self.run(lib, at: Self.start) == .notInstalled)
        #expect(try await library.install(entry, pack: .chinesePinyin).version == "1.1.0", "a download the user asks for installs it")
    }

    /// The index unreadable: no version tried, none counted, but waited for all the same.
    @Test(.enabled(if: Available.packArchives, "no language packs on Linux yet"))
    func anUnreadableIndexCountsForNoVersion() async throws {
        let lib = TestPackLibrary()
        defer { lib.cleanUp() }
        try await Self.installOld(lib)
        LibraryStubProtocol.serve(lib.base + "packs.json.sig", Data("not a signature".utf8))
        #expect(await Self.run(lib, at: Self.start) == .failed)
        #expect(lib.store.autoUpdateRecord(.chinesePinyin)?.target == nil)
        #expect(await Self.run(lib, at: Self.start + 60) == .waiting)
        #expect(!lib.store.autoUpdateKeepsFailing(.chinesePinyin))
    }
}
