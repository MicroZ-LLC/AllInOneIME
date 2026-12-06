import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Independent acceptance contract for "the Chinese pack updates itself" (AllInOneIME 0.7.7, owner decision 2026-12-05,
// A1–A5; the spec's T6), written from the spec's text by a separate agent; the implementer doesn't edit it (AGENTS.md
// rule 11) but for the body of `AutoUpdateSeam`, below.
//
// The spec: at app start and on the app's normal update check, if the Chinese pack is installed (any source: a download,
// or `source: .app`, taken from an old app's bundle) and the signed index offers a newer version this app can use
// (`minAppVersion` <= the app's version), it is downloaded and installed in the background with today's signature and
// sha256 checks, swapped in atomically. Silent: no new setting. With the app's network use off (the update check's
// switch, `Config.checkForUpdates`: the one switch there is), nothing is downloaded; a pack the user removed (or never
// installed) is never downloaded. On a failure the old pack stays, untouched and usable; one log line per failed attempt
// (assumed: in the core's log, naming the pack and the version tried; nothing logged by a trigger too soon to try); the
// next attempt comes at the next trigger, never sooner than 6 hours after the last; after 3 failed attempts in a row
// for the same target version the existing "needs an update" row shows (`Doctor.Facts.Pack.outdated`, its fix the
// Download button), nothing before; a success clears it.
//
// The spec leaves open the entry point's name and where the failures are kept: this file names neither, but for
// `AutoUpdateSeam`. Offline: the library is LanguagePackTests' (`TestPackLibrary`: a stub https server, an index
// signed with a key made for the test). Not covered here (the shell's, which no test target reaches): that
// `LanguagePackManager.states` never shows `.downloading` for it, the Rime redeploy, typing never blocked.

/// THE ONE PLACE this file names the automatic update's API, which the spec leaves to the implementer. Before the change
/// there is none: `trigger` does nothing, and every test below fails on that. The implementer replaces the body of
/// `trigger` with a call to the entry point (and, only if the failures are kept elsewhere than where
/// `Doctor.Facts.Pack.of` reads them, the body of `doctorFact`; only if the failure's log line is worded otherwise, the
/// body of `isAboutTheAttempt`); nothing else in this file.
enum AutoUpdateSeam {
    /// One trigger, an app start or the app's normal update check, at `now`, for the packs of `library.store`, from
    /// `library` (its index, its key, its app version), with the settings `config`. Returns once what it started has ended
    /// (the pack installed, or the failure recorded and logged). The failures it keeps must be per packs folder
    /// (`library.store.directory`), as each test here has its own.
    static func trigger(_ library: LanguagePackLibrary, config: Config, now: Date) async {
        await LanguagePackAutoUpdate.run(library: library, config: config, now: now)
    }

    /// What the Doctor (and Settings' "needs an update" row with its Download button) is told of the Chinese pack.
    static func doctorFact(_ library: LanguagePackLibrary, config: Config) -> Doctor.Facts.Pack {
        Doctor.Facts.Pack.of(.chinesePinyin, in: library.store, for: config)
    }

    /// Whether a line of the core's log (`CoreLog`) is about an attempt to update the Chinese pack to `version`: it names
    /// the pack and the version tried (the tests run beside others that may log about the pack: each test here tries a
    /// version of its own).
    static func isAboutTheAttempt(_ line: String, version: String) -> Bool {
        line.contains(LanguagePack.chinesePinyin.id) && line.contains(version)
    }
}

@Suite("The Chinese pack updates itself", .serialized)
struct AutomaticPackUpdateAcceptanceTests {
    static let appVersion = "0.7.7"
    static let start = Date(timeIntervalSince1970: 1_796_000_000)
    static let hour: TimeInterval = 3600

    /// The settings of a user who types Chinese (pinyin, no shape code: nothing of 1.1.0's own files needed).
    static var config: Config {
        var config = Config.fresh
        config.setOrder([Language.chinese, .english])
        return config
    }

    // MARK: Packs

    /// Pack data whose dictionary says which version it is.
    static func data(_ version: String) -> [String: String] {
        ["default.yaml": "config_version: \(version)", "rime_ice.schema.yaml": "schema: {}", "build/rime_ice.table.bin": "table \(version)",
         "cn_dicts/8105.dict.yaml": "dictionary \(version)"]
    }

    /// The new pack as the spec has it: rime-ice's data, Quick's and the Cangjie table (its own since 1.1.0), its `lua/`.
    static func newPack(_ version: String) -> [String: String] {
        var files = data(version)
        for name in PinyinScheme.quickData { files[name] = "# \(name)" }
        files[ShapeCode.cangjie.tablePath] = "日\ta\n"
        files["lua/date_translator.lua"] = "-- date_translator (stand-in)\n"
        files["lua/cold_word_drop/filter.lua"] = "-- cold_word_drop (stand-in)\n"
        files["lua/lunar.db"] = "\u{0}lunar\u{0}"
        files["lua/LICENSE"] = "rime-ice's LICENSE (stand-in)\n"
        return files
    }

    /// 1.0.0 installed through the library, as a user of 0.7.6 has it.
    static func installOld(_ lib: TestPackLibrary) async throws {
        try lib.serveIndex([lib.publish(try lib.archive(version: "1.0.0", files: data("1.0.0")), version: "1.0.0", minAppVersion: "0.7.6")])
        let record = try await lib.library(appVersion: appVersion).install(.chinesePinyin)
        try #require(record.version == "1.0.0")
    }

    /// The index offering 1.0.0 and `newer` entries.
    static func offer(_ lib: TestPackLibrary, _ newer: [[String: Any]]) throws {
        try lib.serveIndex([lib.publish(try lib.archive(version: "1.0.0", files: data("1.0.0")), version: "1.0.0", minAppVersion: "0.7.6")] + newer)
    }

    static func entry(_ lib: TestPackLibrary, _ version: String, minAppVersion: String = appVersion, badHash: Bool = false) throws -> [String: Any] {
        lib.publish(try lib.archive(version: version, files: newPack(version)), version: version, minAppVersion: minAppVersion,
                    sha256: badHash ? String(repeating: "a", count: 64) : nil)
    }

    // MARK: What happened

    static func version(_ lib: TestPackLibrary) -> String? { lib.store.installed(.chinesePinyin)?.version }

    static func dictionary(_ lib: TestPackLibrary) -> String? {
        try? String(contentsOf: lib.store.folder(.chinesePinyin).appendingPathComponent("cn_dicts/8105.dict.yaml"), encoding: .utf8)
    }

    /// The archives asked for of the library's server so far (each a download).
    static func downloads(_ lib: TestPackLibrary) -> Int {
        LibraryStubProtocol.asked(host: lib.host).filter { $0.contains("/assets/") }.count
    }

    static func requests(_ lib: TestPackLibrary) -> Int { LibraryStubProtocol.asked(host: lib.host).count }

    /// What an interrupted or failed install left beside the packs (their temporary folders).
    static func leftovers(_ lib: TestPackLibrary) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: lib.store.directory.path)) ?? []).filter { $0.contains(".tmp-") }
    }

    /// The Doctor's language-pack findings for `fact`.
    static func findings(_ fact: Doctor.Facts.Pack) -> [Doctor.Finding] {
        var facts = Doctor.Facts()
        facts.config = config
        facts.packs = [.chinese: fact]
        return Doctor.findings(facts, language: "en").filter { $0.area == .languagePacks }
    }

    static func needsAnUpdate(_ lib: TestPackLibrary) -> Bool {
        let fact = AutoUpdateSeam.doctorFact(lib.library(appVersion: appVersion), config: config)
        let shown = findings(fact).contains { $0.title.contains("needs an update") && $0.fix == .downloadPack(.chinese) }
        return fact == .outdated && shown
    }

    /// The core's log lines about an attempt to update the Chinese pack to `version` while `body` runs.
    static func logged(_ version: String, _ body: () async -> Void) async -> [String] {
        let heard = Locked<[String]>(initialState: [])
        let stop = CoreLog.listen { line in
            if AutoUpdateSeam.isAboutTheAttempt(line, version: version) { heard.withLock { $0.append(line) } }
        }
        await body()
        stop()
        return heard.withLock { $0 }
    }

    static func trigger(_ lib: TestPackLibrary, at time: Date, config: Config = config, appVersion: String = appVersion) async {
        await AutoUpdateSeam.trigger(lib.library(appVersion: appVersion), config: config, now: time)
    }

    // MARK: Updating

    /// 1.0.0 installed, the index offering 1.1.0 for this app: one trigger installs it, with no user action; checked as a
    /// download is (its sha256), nothing left aside. The next trigger, with nothing newer, downloads nothing.
    @Test(.enabled(if: Available.packArchives, "no language packs on Linux yet"))
    func anInstalledPackIsUpdatedWithoutAUserAction() async throws {
        let lib = TestPackLibrary()
        defer { lib.cleanUp() }
        try await Self.installOld(lib)
        let newer = try Self.entry(lib, "1.1.0")
        try Self.offer(lib, [newer])

        await Self.trigger(lib, at: Self.start)
        let record = lib.store.installed(.chinesePinyin)
        #expect(record?.version == "1.1.0", "updated by the trigger alone: \(record?.version ?? "nothing installed")")
        #expect(record?.source == .library && record?.sha256 == (newer["sha256"] as? String), "installed as a download, its sha256 the index's")
        #expect(Self.dictionary(lib) == "dictionary 1.1.0", "the new pack's data in place")
        #expect(FileManager.default.fileExists(atPath: lib.store.folder(.chinesePinyin).appendingPathComponent("lua/date_translator.lua").path),
                "with its lua/")
        #expect(Self.leftovers(lib).isEmpty, "nothing left aside: \(Self.leftovers(lib))")
        #expect(AutoUpdateSeam.doctorFact(lib.library(appVersion: Self.appVersion), config: Self.config) == .installed)

        let downloaded = Self.downloads(lib)
        await Self.trigger(lib, at: Self.start + 7 * Self.hour)
        #expect(Self.downloads(lib) == downloaded, "nothing newer: nothing downloaded again")
        #expect(Self.version(lib) == "1.1.0")
    }

    /// A pack taken over from an old app's bundle (`source: .app`) counts as installed: it is updated too.
    @Test(.enabled(if: Available.packArchives, "no language packs on Linux yet"))
    func aPackFromAnOldAppsBundleIsUpdatedToo() async throws {
        let lib = TestPackLibrary()
        defer { lib.cleanUp() }
        let bundled = lib.root.appendingPathComponent("Old.app/Contents/SharedSupport/rime", isDirectory: true)
        for (path, text) in Self.data("1.0.0") {
            let url = bundled.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url)
        }
        #expect(try lib.store.adopt(.chinesePinyin, from: bundled, version: "1.0.0").source == .app)
        try Self.offer(lib, [try Self.entry(lib, "1.1.0")])

        await Self.trigger(lib, at: Self.start)
        #expect(Self.version(lib) == "1.1.0", "the adopted pack is updated: \(Self.version(lib) ?? "nothing installed")")
        #expect(lib.store.installed(.chinesePinyin)?.source == .library)
    }

    /// A newer version only for a newer app (`minAppVersion` above this one) is left alone: nothing downloaded, the pack
    /// as it was, nothing shown. The app that may use it updates to it.
    @Test(.enabled(if: Available.packArchives, "no language packs on Linux yet"))
    func aNewerPackForANewerAppIsLeftAlone() async throws {
        let lib = TestPackLibrary()
        defer { lib.cleanUp() }
        try await Self.installOld(lib)
        let newer = "1.1.\(Int.random(in: 100...999))"
        try Self.offer(lib, [try Self.entry(lib, newer, minAppVersion: "0.7.8")])
        let downloaded = Self.downloads(lib)

        let lines = await Self.logged(newer) { await Self.trigger(lib, at: Self.start) }
        #expect(Self.version(lib) == "1.0.0" && Self.downloads(lib) == downloaded, "not for this app: nothing downloaded")
        #expect(lines.isEmpty, "nothing failed, nothing logged as a failure: \(lines)")
        #expect(!Self.needsAnUpdate(lib))

        await Self.trigger(lib, at: Self.start + 7 * Self.hour, appVersion: "0.7.8")
        #expect(Self.version(lib) == newer, "an app of 0.7.8 takes it: \(Self.version(lib) ?? "nothing installed")")
    }

    /// With the app's network use for updates off (`Config.checkForUpdates`), a trigger asks the server for nothing; on,
    /// the pack is updated.
    @Test(.enabled(if: Available.packArchives, "no language packs on Linux yet"))
    func noDownloadWithTheUpdateCheckOff() async throws {
        let lib = TestPackLibrary()
        defer { lib.cleanUp() }
        try await Self.installOld(lib)
        try Self.offer(lib, [try Self.entry(lib, "1.1.0")])
        var off = Self.config
        off.checkForUpdates = false
        let asked = Self.requests(lib)

        await Self.trigger(lib, at: Self.start, config: off)
        #expect(Self.requests(lib) == asked, "nothing asked of the network with it off")
        #expect(Self.version(lib) == "1.0.0")

        await Self.trigger(lib, at: Self.start + Self.hour)
        #expect(Self.version(lib) == "1.1.0", "with it on: updated (\(Self.version(lib) ?? "nothing installed"))")
    }

    /// No pack, never installed or removed by the user: nothing is downloaded. Installed again by the user, it is updated.
    @Test(.enabled(if: Available.packArchives, "no language packs on Linux yet"))
    func aPackNotInstalledIsNeverDownloaded() async throws {
        let lib = TestPackLibrary()
        defer { lib.cleanUp() }
        try Self.offer(lib, [try Self.entry(lib, "1.1.0")])
        await Self.trigger(lib, at: Self.start)
        #expect(Self.version(lib) == nil && Self.downloads(lib) == 0, "never installed: nothing downloaded")

        try await Self.installOld(lib)
        try lib.store.remove(.chinesePinyin)
        try Self.offer(lib, [try Self.entry(lib, "1.1.0")])
        let downloaded = Self.downloads(lib)
        await Self.trigger(lib, at: Self.start + 7 * Self.hour)
        #expect(Self.version(lib) == nil && Self.downloads(lib) == downloaded, "removed by the user: nothing downloaded")

        try await Self.installOld(lib)
        try Self.offer(lib, [try Self.entry(lib, "1.1.0")])
        await Self.trigger(lib, at: Self.start + 14 * Self.hour)
        #expect(Self.version(lib) == "1.1.0", "installed again: updated (\(Self.version(lib) ?? "nothing installed"))")
    }

    // MARK: Failing

    /// The newer pack fails its check (its sha256 isn't the index's): the old one stays, as it was and usable, nothing
    /// left aside, one log line. The next trigger within 6 hours downloads nothing and logs nothing; 6 hours on it tries
    /// again. Nothing is shown before the third failure in a row; after it, the Doctor's "needs an update" with its
    /// Download fix. A success then installs it and clears that.
    @Test(.enabled(if: Available.packArchives, "no language packs on Linux yet"))
    func aFailedUpdateKeepsTheOldPackAndTriesAgainEverySixHours() async throws {
        let lib = TestPackLibrary()
        defer { lib.cleanUp() }
        try await Self.installOld(lib)
        let target = "1.1.\(Int.random(in: 100...999))"
        try Self.offer(lib, [try Self.entry(lib, target, badHash: true)])
        var time = Self.start

        for failure in 1...3 {
            let downloaded = Self.downloads(lib)
            let lines = await Self.logged(target) { await Self.trigger(lib, at: time) }
            #expect(Self.downloads(lib) == downloaded + 1, "attempt \(failure) downloads the newer pack")
            #expect(lines.count == 1, "attempt \(failure): one log line, got \(lines)")
            #expect(Self.version(lib) == "1.0.0" && Self.dictionary(lib) == "dictionary 1.0.0", "attempt \(failure): the old pack stays as it was")
            #expect(lib.store.installed(.chinesePinyin)?.source == .library)
            #expect(Self.leftovers(lib).isEmpty, "attempt \(failure): nothing left aside: \(Self.leftovers(lib))")
            #expect(Self.needsAnUpdate(lib) == (failure == 3), "after \(failure) failure(s): the Doctor's \"needs an update\" \(failure == 3 ? "shows" : "doesn't show yet")")
            #expect(AutoUpdateSeam.doctorFact(lib.library(appVersion: Self.appVersion), config: Self.config) == (failure == 3 ? .outdated : .installed))

            // Sooner than 6 hours after it: no new attempt, nothing logged.
            for later in [1.0, 5.9] {
                let skipped = await Self.logged(target) { await Self.trigger(lib, at: time + later * Self.hour) }
                #expect(Self.downloads(lib) == downloaded + 1, "\(later) h after attempt \(failure): nothing downloaded")
                #expect(skipped.isEmpty, "\(later) h after attempt \(failure): nothing logged, got \(skipped)")
            }
            time += 6 * Self.hour + 60
        }

        // Published right: the next attempt installs it, and the row goes.
        try Self.offer(lib, [try Self.entry(lib, target)])
        await Self.trigger(lib, at: time)
        #expect(Self.version(lib) == target, "a success installs it: \(Self.version(lib) ?? "nothing installed")")
        #expect(!Self.needsAnUpdate(lib), "a success clears \"needs an update\"")
        #expect(AutoUpdateSeam.doctorFact(lib.library(appVersion: Self.appVersion), config: Self.config) == .installed)
    }

    /// The failures counted are those in a row for the same target version: two of 1.1.0, then one of 1.1.1 (published
    /// meanwhile, failing too) shows nothing; the third of 1.1.1 does.
    @Test(.enabled(if: Available.packArchives, "no language packs on Linux yet"))
    func threeFailuresOfTheSameVersionInARow() async throws {
        let lib = TestPackLibrary()
        defer { lib.cleanUp() }
        try await Self.installOld(lib)
        try Self.offer(lib, [try Self.entry(lib, "1.1.0", badHash: true)])
        var time = Self.start
        for _ in 1...2 {
            await Self.trigger(lib, at: time)
            time += 6 * Self.hour + 60
        }
        try Self.offer(lib, [try Self.entry(lib, "1.1.0", badHash: true), try Self.entry(lib, "1.1.1", badHash: true)])
        for failure in 1...3 {
            let downloaded = Self.downloads(lib)
            await Self.trigger(lib, at: time)
            #expect(Self.downloads(lib) == downloaded + 1, "1.1.1, attempt \(failure), downloads it")
            #expect(Self.needsAnUpdate(lib) == (failure == 3), "1.1.1 failed \(failure) time(s): \(failure == 3 ? "shown" : "not shown yet")")
            time += 6 * Self.hour + 60
        }
        #expect(Self.version(lib) == "1.0.0")
    }
}
