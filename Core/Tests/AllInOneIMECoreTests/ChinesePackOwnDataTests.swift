import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// What the Chinese pack has of its own since its 1.1.0 (Quick's data and the Cangjie shape codes' table: what has a GPL
/// header, never in the app), beside what the app links in: the app's tables linked file by file into the pack's own
/// `aux_code` (never in place of its Cangjie table, never into the app's folder an earlier version linked whole), the
/// settings that need the newer pack (`LanguagePack.filesNeeded`, the Doctor's `outdated`), its update (only a newer
/// version replaces an installed pack, or the same one a pack of it without its own files: the Doctor's `damaged`), and
/// the schema list without a schema the pack hasn't.
struct ChinesePackOwnDataTests {
    let root = TestScratch.temporary("pack-own-\(UUID().uuidString)", isDirectory: true)
    var store: LanguagePackStore { LanguagePackStore(directory: root.appendingPathComponent("packs", isDirectory: true)) }
    var pack: URL { store.folder(.chinesePinyin) }
    /// The app's `Contents/SharedSupport/rime-aux-code`, its three tables.
    var app: URL { root.appendingPathComponent("App.app/Contents/SharedSupport/rime-aux-code", isDirectory: true) }

    private func write(_ text: String, _ url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func type(_ url: URL) -> FileAttributeType? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType
    }

    /// A pack installed (1.0.0 or 1.1.0), its own files `own` (path → text), the app's tables in `app`.
    private func setUp(version: String = "1.0.0", own: [String: String] = [:]) throws {
        for (path, text) in ["default.yaml": "1", "rime_ice.schema.yaml": "1", "build/rime_ice.table.bin": "1"].merging(own) { $1 } {
            try write(text, pack.appendingPathComponent(path))
        }
        try write(#"{"id":"zh-pinyin","version":"\#(version)"}"#, pack.appendingPathComponent("pack.json"))
        try JSONEncoder().encode(LanguagePackRecord(id: "zh-pinyin", version: version, source: .library))
            .write(to: pack.appendingPathComponent("install.json"))
        for path in ShapeCode.appTables { try write("table", app.appendingPathComponent(path)) }
    }

    @Test func theAppCarriesEveryTableButCangjies() {
        #expect(ShapeCode.appTables == ["aux_code/moqi_aux_code.txt", "aux_code/flypy_full.txt", "aux_code/wubi86-code.txt"])
        #expect(ShapeCode.allCases.filter(\.isPackTable) == [.cangjie])
        #expect(ShapeCode.cangjie.tablePath == "aux_code/cangjie5_quick_code.txt")
        #expect(!LanguagePack.chinesePinyin.requiredFiles.contains { PinyinScheme.quickData.contains($0) || $0.hasPrefix(ShapeCode.folder) })
    }

    /// The new pack's own `aux_code` (its Cangjie table): the app's tables linked in beside it, file by file, and followed
    /// when the app moves; the pack's own table stays; without the app's, their links go and the pack's own stays.
    @Test func theAppsTablesAreLinkedBesideThePacksOwn() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try setUp(version: "1.1.0", own: [ShapeCode.cangjie.tablePath: "日\ta\n"])
        try store.linkData(.chinesePinyin, from: app, names: ShapeCode.appTables)
        #expect(type(pack.appendingPathComponent(ShapeCode.folder)) == .typeDirectory)
        #expect(type(pack.appendingPathComponent(ShapeCode.cangjie.tablePath)) == .typeRegular, "the pack's own table stays")
        for path in ShapeCode.appTables {
            #expect(try FileManager.default.destinationOfSymbolicLink(atPath: pack.appendingPathComponent(path).path)
                    == app.appendingPathComponent(path).path)
        }
        let moved = root.appendingPathComponent("Moved.app/Contents/SharedSupport/rime-aux-code", isDirectory: true)
        for path in ShapeCode.appTables { try write("table", moved.appendingPathComponent(path)) }
        try store.linkData(.chinesePinyin, from: moved, names: ShapeCode.appTables)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: pack.appendingPathComponent(ShapeCode.appTables[0]).path)
                == moved.appendingPathComponent(ShapeCode.appTables[0]).path)
        // Every table there, the pack's and the app's: each shape code's patch has its table.
        for code in ShapeCode.allCases {
            #expect(FileManager.default.fileExists(atPath: pack.appendingPathComponent(code.tablePath).path), "\(code)")
        }
        try store.linkData(.chinesePinyin, from: nil, names: ShapeCode.appTables)
        #expect(ShapeCode.appTables.allSatisfy { type(pack.appendingPathComponent($0)) == nil })
        #expect(type(pack.appendingPathComponent(ShapeCode.cangjie.tablePath)) == .typeRegular)
    }

    /// Pack 1.0.0 as 0.7.6 left it: `aux_code` a link to that app's whole folder. The link goes (nothing is ever linked
    /// into the app's folder), a folder of the pack's own takes its place with the app's three tables; Cangjie's isn't
    /// there (the pack lacks it), and the app's folder is as it was.
    @Test func anEarlierAppsWholeFolderLinkIsReplaced() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try setUp()
        let old = root.appendingPathComponent("Old.app/Contents/SharedSupport/rime-aux-code/aux_code", isDirectory: true)
        for path in ShapeCode.allCases.map(\.tablePath) { try write("table", old.deletingLastPathComponent().appendingPathComponent(path)) }
        try FileManager.default.createSymbolicLink(at: pack.appendingPathComponent(ShapeCode.folder), withDestinationURL: old)

        try store.linkData(.chinesePinyin, from: app, names: ShapeCode.appTables)
        #expect(type(pack.appendingPathComponent(ShapeCode.folder)) == .typeDirectory, "the pack's own folder, not a link")
        for path in ShapeCode.appTables { #expect(type(pack.appendingPathComponent(path)) == .typeSymbolicLink, "\(path)") }
        #expect(type(pack.appendingPathComponent(ShapeCode.cangjie.tablePath)) == nil, "pack 1.0.0 has no Cangjie table")
        #expect(try FileManager.default.contentsOfDirectory(atPath: old.path).count == ShapeCode.allCases.count, "the old app's folder untouched")

        // The same with no app tables at all: the old link goes, nothing is made.
        try FileManager.default.removeItem(at: pack.appendingPathComponent(ShapeCode.folder))
        try FileManager.default.createSymbolicLink(at: pack.appendingPathComponent(ShapeCode.folder), withDestinationURL: old)
        try store.linkData(.chinesePinyin, from: nil, names: ShapeCode.appTables)
        #expect(type(pack.appendingPathComponent(ShapeCode.folder)) == nil)
    }

    /// What the settings pick that only the newer pack has: Quick's data, the Cangjie table while pinyin is typed.
    @Test func whatNeedsTheNewerPack() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var config = Config.fresh
        #expect(LanguagePack.chinesePinyin.filesNeeded(by: config).isEmpty)
        config.shapeCode = ShapeCode.moqi.rawValue
        #expect(LanguagePack.chinesePinyin.filesNeeded(by: config).isEmpty, "the app's table")
        config.shapeCode = ShapeCode.cangjie.rawValue
        #expect(LanguagePack.chinesePinyin.filesNeeded(by: config) == [ShapeCode.cangjie.tablePath])
        config.pinyinScheme = PinyinScheme.wubi.rawValue
        #expect(LanguagePack.chinesePinyin.filesNeeded(by: config).isEmpty, "no shape codes with Wubi")
        config.pinyinScheme = PinyinScheme.quick.rawValue
        #expect(LanguagePack.chinesePinyin.filesNeeded(by: config) == PinyinScheme.quickData)
        #expect(LanguagePack.koreanHangul.filesNeeded(by: config).isEmpty)

        try setUp()
        #expect(store.lacksFiles(.chinesePinyin, for: config), "pack 1.0.0 has no Quick")
        for name in PinyinScheme.quickData { try write("# \(name)", pack.appendingPathComponent(name)) }
        #expect(!store.lacksFiles(.chinesePinyin, for: config))
        config.pinyinScheme = nil
        #expect(store.lacksFiles(.chinesePinyin, for: config), "nor the Cangjie table")
    }

    /// The pack lacks what the settings pick: a warning (pinyin types on) whose fix downloads the Chinese pack, which
    /// names what waits for it; the pack still counts as installed.
    @Test func theDoctorOffersTheUpdate() {
        func findings(scheme: PinyinScheme?, shapeCode: ShapeCode?, language: String) -> [Doctor.Finding] {
            var config = Config.fresh
            config.setOrder([Language.chinese, .english])
            config.pinyinScheme = scheme?.rawValue
            config.shapeCode = shapeCode?.rawValue
            var facts = Doctor.Facts()
            facts.config = config
            facts.packs = [.chinese: .outdated]
            return Doctor.findings(facts, language: language).filter { $0.area == .languagePacks }
        }
        let quick = findings(scheme: .quick, shapeCode: nil, language: "en")
        let update = quick.first { $0.status == .warning }
        #expect(update?.title == "The Chinese language pack needs an update")
        #expect(update?.detail == "Quick (Sucheng) needs a newer Chinese language pack; until then pinyin types as before")
        #expect(update?.fix == .downloadPack(.chinese))
        #expect(quick.contains { $0.status == .ok && $0.title.contains("Chinese") }, "still installed")
        let cangjie = findings(scheme: nil, shapeCode: .cangjie, language: "zh-Hans").first { $0.status == .warning }
        #expect(cangjie?.title == "中文语言包需要更新")
        #expect(cangjie?.detail == "仓颉辅助码要用新版的中文语言包，更新以前照常打拼音")
        let cangjieInEnglish = findings(scheme: nil, shapeCode: .cangjie, language: "en").first { $0.status == .warning }
        #expect(cangjieInEnglish?.detail == "Cangjie shape codes need a newer Chinese language pack; until then pinyin types as before")
    }

    /// Quick picked with a pack without its schema: the schema list names full pinyin's alone (nothing librime would fail
    /// to find), and Quick's once the pack has it.
    @Test func theSchemaListNamesOnlyWhatThePackHas() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try setUp()
        let user = root.appendingPathComponent("Rime", isDirectory: true)
        let list = user.appendingPathComponent("default.custom.yaml")
        #expect(try PinyinScheme.applySchemaList(.quick, userDir: user, sharedData: pack) == .unchanged, "full pinyin's, as with none")
        #expect(!FileManager.default.fileExists(atPath: list.path))
        try write("schema:\n  schema_id: quick5\n", pack.appendingPathComponent("quick5.schema.yaml"))
        #expect(try PinyinScheme.applySchemaList(.quick, userDir: user, sharedData: pack) == .written)
        #expect(PinyinScheme.listedSchemas(try String(contentsOf: list, encoding: .utf8)) == ["rime_ice", "quick5"])
        try FileManager.default.removeItem(at: pack.appendingPathComponent("quick5.schema.yaml"))
        #expect(try PinyinScheme.applySchemaList(.quick, userDir: user, sharedData: pack) == .written)
        #expect(PinyinScheme.listedSchemas(try String(contentsOf: list, encoding: .utf8)) == ["rime_ice"])
        // A Shuangpin scheme rime-ice's data has is listed as before.
        try write("schema:\n  schema_id: double_pinyin_flypy\n", pack.appendingPathComponent("double_pinyin_flypy.schema.yaml"))
        #expect(try PinyinScheme.applySchemaList(.xiaohe, userDir: user, sharedData: pack) == .written)
        #expect(PinyinScheme.listedSchemas(try String(contentsOf: list, encoding: .utf8)) == ["rime_ice", "double_pinyin_flypy"])
    }

    /// An installed pack is replaced only by a newer version: asked for again with the same one on offer (before the
    /// newer is published), nothing is downloaded and it stays; once the newer one is, it replaces it.
    @Test(.enabled(if: Available.packArchives, "no language packs on Linux yet"))
    func onlyANewerVersionReplacesAnInstalledPack() async throws {
        let lib = TestPackLibrary()
        defer { lib.cleanUp() }
        try lib.serveIndex([lib.publish(try lib.archive())])
        let first = try await lib.library().install(.chinesePinyin)
        await #expect(throws: LanguagePackError.noNewerVersion("zh-pinyin")) { try await lib.library().install(.chinesePinyin) }
        #expect(lib.store.installed(.chinesePinyin) == first)

        let files = Self.packFiles(version: "2")
        try lib.serveIndex([lib.publish(try lib.archive()), lib.publish(try lib.archive(version: "1.1.0", files: files), version: "1.1.0")])
        #expect(try await lib.library().install(.chinesePinyin).version == "1.1.0")
        let folder = lib.store.folder(.chinesePinyin)
        #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent(ShapeCode.cangjie.tablePath).path))
        // A newer one for later apps only (its minimum app version): nothing newer for this one, which keeps 1.1.0.
        try lib.serveIndex([lib.publish(try lib.archive(version: "1.1.0", files: files), version: "1.1.0"),
                            lib.publish(try lib.archive(version: "1.2.0", files: files), version: "1.2.0", minAppVersion: "9.0.0")])
        await #expect(throws: LanguagePackError.noNewerVersion("zh-pinyin")) { try await lib.library().install(.chinesePinyin) }
        #expect(lib.store.installed(.chinesePinyin)?.version == "1.1.0")
    }

    /// What a 1.1.0 pack's archive has: rime-ice's files and its own (`LanguagePack.ownFiles`).
    static func packFiles(version text: String) -> [String: String] {
        var files = ["default.yaml": text, "rime_ice.schema.yaml": text, "build/rime_ice.table.bin": text]
        for path in LanguagePack.chinesePinyin.ownFiles?.files ?? [] { files[path] = "# \(path)" }
        return files
    }

    /// A pack of 1.1.0 or later without one of its own files (removed by hand, a copy made without them) is damaged, not
    /// outdated: whatever the settings pick, and the Doctor's fix downloads the same version again, which repairs it. One
    /// of 1.0.0 without them is only outdated, and only for what needs them.
    @Test func aPackOfTheNewVersionWithoutItsOwnFilesIsDamaged() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let own = try #require(LanguagePack.chinesePinyin.ownFiles)
        #expect(own.since == "1.1.0")
        #expect(Set(own.files) == Set(PinyinScheme.quickData + [ShapeCode.cangjie.tablePath]))
        #expect(LanguagePack.koreanHangul.ownFiles == nil)
        var quick = Config.fresh
        quick.pinyinScheme = PinyinScheme.quick.rawValue

        try setUp(version: "1.0.0")
        #expect(!store.lacksOwnFiles(.chinesePinyin), "1.0.0 never had them")
        #expect(Doctor.Facts.Pack.of(.chinesePinyin, in: store, for: .fresh) == .installed)
        #expect(Doctor.Facts.Pack.of(.chinesePinyin, in: store, for: quick) == .outdated)

        try setUp(version: "1.1.0", own: Dictionary(uniqueKeysWithValues: own.files.map { ($0, "x") }))
        #expect(!store.lacksOwnFiles(.chinesePinyin))
        #expect(Doctor.Facts.Pack.of(.chinesePinyin, in: store, for: quick) == .installed)
        try FileManager.default.removeItem(at: pack.appendingPathComponent("quick5.dict.yaml"))
        #expect(store.lacksOwnFiles(.chinesePinyin))
        #expect(store.installed(.chinesePinyin) != nil, "still installed: pinyin types on")
        #expect(Doctor.Facts.Pack.of(.chinesePinyin, in: store, for: .fresh) == .damaged, "whatever the settings pick")
        #expect(Doctor.Facts.Pack.of(.chinesePinyin, in: store, for: quick) == .damaged)

        var config = quick
        config.setOrder([Language.chinese, .english])
        var facts = Doctor.Facts()
        facts.config = config
        facts.packs = [.chinese: .damaged]
        let damaged = Doctor.findings(facts, language: "en").first { $0.area == .languagePacks && $0.status == .problem }
        #expect(damaged?.title == "The Chinese language pack is damaged")
        #expect(damaged?.fix == .downloadPack(.chinese))
    }

    /// The Doctor's fix for such a pack: the same version, downloaded again, replaces it, its files back; a whole one of
    /// that version isn't downloaded again.
    @Test(.enabled(if: Available.packArchives, "no language packs on Linux yet"))
    func theSameVersionAgainRepairsAPackWithoutItsOwnFiles() async throws {
        let lib = TestPackLibrary()
        defer { lib.cleanUp() }
        try lib.serveIndex([lib.publish(try lib.archive(version: "1.1.0", files: Self.packFiles(version: "1")), version: "1.1.0")])
        let first = try await lib.library().install(.chinesePinyin)
        let folder = lib.store.folder(.chinesePinyin)
        let removed = folder.appendingPathComponent(ShapeCode.cangjie.tablePath)
        try FileManager.default.removeItem(at: removed)
        #expect(lib.store.lacksOwnFiles(.chinesePinyin))

        let repaired = try await lib.library().install(.chinesePinyin)
        #expect(repaired.version == "1.1.0" && repaired == first)
        #expect(FileManager.default.fileExists(atPath: removed.path))
        #expect(!lib.store.lacksOwnFiles(.chinesePinyin))
        await #expect(throws: LanguagePackError.noNewerVersion("zh-pinyin")) { try await lib.library().install(.chinesePinyin) }
    }

    /// Settings' failed download says there is no newer version in the interface language, without the pack's id.
    @Test func noNewerVersionIsSaidInTheInterfaceLanguage() {
        let error = LanguagePackError.noNewerVersion("zh-pinyin")
        let english = UIText.$scopedLanguage.withValue("en") { error.errorDescription }
        let chinese = UIText.$scopedLanguage.withValue("zh-Hans") { error.errorDescription }
        #expect(english == "The language library has no newer version yet; the installed one stays in use")
        #expect(chinese == "语言包库里还没有更新的版本，装着的这个照常用")
        #expect(![english, chinese].contains { $0?.contains("zh-pinyin") ?? true })
    }
}
