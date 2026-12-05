import Foundation
import Testing
@testable import AllInOneIMECore

// Independent acceptance contract for "GPL-header data moves from the app bundle into the Chinese language pack"
// (AllInOneIME 0.7.7, owner decision 2026-12-05), written from the spec's text by a separate agent; the implementer
// doesn't edit it (AGENTS.md rule 11).
//
// The spec: rime-quick's folder (quick5.schema.yaml, quick5.dict.yaml, quick5.supplement.dict.yaml and
// cangjie5.base.dict.yaml, whose header says "License: GPL") and the Cangjie shape-code table (cangjie5_quick_code.txt)
// leave the app bundle and go in the Chinese pack (zh-pinyin). With the new pack, Quick and the Cangjie shape code work as
// today; without the pack, they show what every Chinese way shows before the pack is there (rule 1); with pack 1.0.0
// (from before), they behave as "the pack lacks the file": no crash, pinyin and the other ways keep working.
//
// What the core sees of this is the pack's folder, librime's shared data: what is in it is available, what isn't isn't.
// The spec leaves open how the shell links the app's other shape tables beside the pack's own `aux_code` table, so this
// file names no new API and states only what the core's existing API must keep doing with the files where the pack puts
// them (its top level for Quick's, `aux_code/` for the shape table, where librime and the filter read them). The build's
// side (what `make app` and `make pack` put where) is Tests/AllInOneIMEMacTests/Acceptance/
// QuickInLanguagePackRepositoryAcceptanceTests.swift.

@Suite("Quick and the Cangjie shape code in the Chinese pack", .serialized)
struct QuickInLanguagePackAcceptanceTests {
    /// Quick's files, as the spec lists them (rime-quick's folder, rime-cangjie's table it imports).
    static let quickFiles = ["quick5.schema.yaml", "quick5.dict.yaml", "quick5.supplement.dict.yaml", "cangjie5.base.dict.yaml"]
    /// Each repository's LICENSE and AUTHORS, which go with them.
    static let quickLicenses = ["rime-quick/LICENSE", "rime-quick/AUTHORS", "rime-cangjie/LICENSE", "rime-cangjie/AUTHORS"]
    /// The Cangjie shape-code table where the filter reads it, beside the pack's data.
    static var cangjieTable: String { "\(ShapeCode.folder)/\(ShapeCode.cangjie.table).txt" }

    /// A small rime-ice schema: its filter on "`" (which a shape code replaces) and its Traditional switch.
    static let iceSchema = """
        schema:
          schema_id: rime_ice
        switches:
          - name: ascii_mode
            states: [ 中, Ａ ]
          - name: traditionalization
            states: [ 简, 繁 ]
        engine:
          filters:
            - lua_filter@*search@radical_pinyin
            - simplifier@traditionalize
            - uniq
        speller:
          alphabet: abcdefghijklmnopqrstuvwxyz`
          algebra:
            - derive/^([nl])ue$/$1ve/
        translator:
          dictionary: rime_ice
        traditionalize:
          option_name: traditionalization
          opencc_config: s2t.json

        """

    /// A small quick5 schema (rime-quick's switches, its filter of the characters).
    static let quickSchema = """
        schema:
          schema_id: quick5
          name: 速成
        switches:
          - name: ascii_mode
            reset: 0
            states: [ 中文, 西文 ]
          - name: full_shape
            states: [ 半角, 全角 ]
          - name: simplification
            states: [ 漢字, 汉字 ]
        engine:
          filters:
            - simplifier
            - uniquifier
        translator:
          dictionary: quick5

        """

    private struct Folders {
        let root: URL
        let store: LanguagePackStore
        var pack: URL { store.folder(.chinesePinyin) }
        var user: URL { root.appendingPathComponent("user", isDirectory: true) }
        var schema: URL { pack.appendingPathComponent("rime_ice.schema.yaml") }
    }

    private static func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    /// The Chinese pack as 0.7.6's 1.0.0 has it, installed: rime-ice's data and nothing of Quick's or the Cangjie table.
    private static func oldPack() throws -> Folders {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("quick-pack-\(UUID().uuidString)", isDirectory: true)
        let folders = Folders(root: root, store: LanguagePackStore(directory: root.appendingPathComponent("packs", isDirectory: true)))
        let pack = folders.pack
        try write(#"{"id":"zh-pinyin","version":"1.0.0","upstream":"rime-ice 2026.06.30"}"#, to: pack.appendingPathComponent("pack.json"))
        try write("schema_list:\n  - schema: rime_ice\n", to: pack.appendingPathComponent("default.yaml"))
        try write(iceSchema, to: folders.schema)
        try write("table", to: pack.appendingPathComponent("build/rime_ice.table.bin"))
        try JSONEncoder().encode(LanguagePackRecord(id: "zh-pinyin", version: "1.0.0", source: .library, sha256: String(repeating: "0", count: 64)))
            .write(to: pack.appendingPathComponent("install.json"))
        try FileManager.default.createDirectory(at: folders.user, withIntermediateDirectories: true)
        return folders
    }

    /// The app's Lua beside the pack's data, as the shell links it before every start (`LanguagePackStore.linkCode`):
    /// the shape codes' filter among it.
    private static func linkTheAppsLua(_ folders: Folders) throws {
        let lua = folders.root.appendingPathComponent("app/rime-lua", isDirectory: true)
        try write("-- aux_code", to: lua.appendingPathComponent("\(ShapeCode.luaFilter).lua"))
        try folders.store.linkCode(.chinesePinyin, from: lua)
    }

    /// The new pack's own data: Quick's files at its top, their licenses, the Cangjie table in `aux_code/`.
    private static func addTheMovedFiles(to folder: URL) throws {
        try write(quickSchema, to: folder.appendingPathComponent("quick5.schema.yaml"))
        for name in quickFiles.dropFirst() { try write("# \(name)\n", to: folder.appendingPathComponent(name)) }
        for name in quickLicenses { try write(name, to: folder.appendingPathComponent(name)) }
        try write("日\ta\n", to: folder.appendingPathComponent(cangjieTable))
    }

    // MARK: Pack 1.0.0, from before: "the pack lacks the file"

    /// Pack 1.0.0 stays installed with the new app: nothing of Quick's or the Cangjie table is a file the pack must have,
    /// so pinyin and the other ways keep working until the new pack comes.
    @Test func theOldPackIsStillInstalled() throws {
        let folders = try Self.oldPack()
        defer { try? FileManager.default.removeItem(at: folders.root) }
        let record = try #require(folders.store.installed(.chinesePinyin), "pack 1.0.0 must stay installed: pinyin keeps working")
        #expect(record.version == "1.0.0")
        for name in Self.quickFiles + [Self.cangjieTable] {
            #expect(!LanguagePack.chinesePinyin.requiredFiles.contains(name), "\(name) is no file the pack must have")
        }
    }

    /// The Cangjie shape code with a pack without its table: typing stays as it was (no filter in the patch, rime-ice's
    /// own filter on "`" kept), nothing thrown; the other tables are unaffected.
    @Test func theCangjieShapeCodeWithoutItsTableLeavesPinyinAsItWas() throws {
        let folders = try Self.oldPack()
        defer { try? FileManager.default.removeItem(at: folders.root) }
        try Self.linkTheAppsLua(folders)
        #expect(ShapeCode.cangjie.patch(schema: Self.iceSchema, sharedData: folders.pack) == nil, "the pack lacks the table")

        _ = try FuzzyPinyin.apply([], scheme: .full, shapeCode: .cangjie, schema: folders.schema, userDir: folders.user)
        let patch = folders.user.appendingPathComponent(FuzzyPinyin.fileName)
        let text = (try? String(contentsOf: patch, encoding: .utf8)) ?? ""
        #expect(!text.contains(ShapeCode.cangjie.table), "no Cangjie table named: \(text)")
        #expect(!text.contains("lua_filter@*\(ShapeCode.luaFilter)"), "no shape-code filter without its table: \(text)")
    }

    /// Quick picked with a pack without its files: nothing thrown, no patch for a schema that isn't there, and full
    /// pinyin's patch exactly as with full pinyin picked (pinyin keeps working; nothing the user set is lost).
    @Test func quickWithoutItsFilesLeavesPinyinAsItWas() throws {
        let folders = try Self.oldPack()
        defer { try? FileManager.default.removeItem(at: folders.root) }
        try Self.linkTheAppsLua(folders)
        let fullUser = folders.root.appendingPathComponent("user-full", isDirectory: true)
        try FileManager.default.createDirectory(at: fullUser, withIntermediateDirectories: true)

        _ = try FuzzyPinyin.apply(["n-l"], characters: .hongkong, scheme: .quick, schema: folders.schema, userDir: folders.user)
        _ = try FuzzyPinyin.apply(["n-l"], characters: .hongkong, scheme: .full, schema: folders.schema, userDir: fullUser)

        let quickPatch = folders.user.appendingPathComponent("quick5.custom.yaml")
        #expect(!FileManager.default.fileExists(atPath: quickPatch.path), "no patch for a schema the pack lacks")
        let withQuick = try String(contentsOf: folders.user.appendingPathComponent(FuzzyPinyin.fileName), encoding: .utf8)
        let withFull = try String(contentsOf: fullUser.appendingPathComponent(FuzzyPinyin.fileName), encoding: .utf8)
        #expect(withQuick == withFull, "full pinyin's patch is the same whichever way is picked")
        #expect(withQuick.contains("derive/^n/l/"), "the user's fuzzy pinyin kept: \(withQuick)")
    }

    // MARK: The new pack, which has them

    /// The new pack's archive, with Quick's files, their licenses and the Cangjie table, is a valid pack (data only) and
    /// installs with them in place.
    @Test func theNewPackCarriesThemAsData() throws {
        let folders = try Self.oldPack()
        defer { try? FileManager.default.removeItem(at: folders.root) }
        let source = folders.root.appendingPathComponent("unpacked", isDirectory: true)
        try FileManager.default.copyItem(at: folders.pack, to: source)
        try? FileManager.default.removeItem(at: source.appendingPathComponent("install.json"))
        try Self.addTheMovedFiles(to: source)
        try folders.store.remove(.chinesePinyin)

        try LanguagePackStore.validate(source, pack: .chinesePinyin)
        let record = try folders.store.adopt(.chinesePinyin, from: source, version: "1.0.1")
        #expect(record.version == "1.0.1")
        #expect(folders.store.installed(.chinesePinyin) != nil)
        for name in Self.quickFiles + Self.quickLicenses + [Self.cangjieTable] {
            #expect(FileManager.default.fileExists(atPath: folders.pack.appendingPathComponent(name).path), "\(name) in the pack")
        }
    }

    /// With the new pack: the app, which no longer carries Quick's files, never takes the pack's own away when it links
    /// what it carries before a start (a file of the pack's own with the name stays).
    @Test func theAppCarryingNoneKeepsThePacksOwn() throws {
        let folders = try Self.oldPack()
        defer { try? FileManager.default.removeItem(at: folders.root) }
        try Self.addTheMovedFiles(to: folders.pack)
        let appWithout = folders.root.appendingPathComponent("app/rime-quick", isDirectory: true)
        try FileManager.default.createDirectory(at: appWithout, withIntermediateDirectories: true)

        try folders.store.linkData(.chinesePinyin, from: nil, names: Self.quickFiles)
        try folders.store.linkData(.chinesePinyin, from: appWithout, names: Self.quickFiles)
        for name in Self.quickFiles {
            let path = folders.pack.appendingPathComponent(name).path
            let type = try FileManager.default.attributesOfItem(atPath: path)[.type] as? FileAttributeType
            #expect(type == .typeRegular, "\(name): the pack's own file stays")
        }
    }

    /// With the new pack, the Cangjie shape code works as today: its filter in place of rime-ice's on "`", its table named.
    @Test func theCangjieShapeCodeWorksWithItsTableInThePack() throws {
        let folders = try Self.oldPack()
        defer { try? FileManager.default.removeItem(at: folders.root) }
        try Self.linkTheAppsLua(folders)
        try Self.addTheMovedFiles(to: folders.pack)
        #expect(ShapeCode.cangjie.patch(schema: Self.iceSchema, sharedData: folders.pack) != nil)

        _ = try FuzzyPinyin.apply([], scheme: .full, shapeCode: .cangjie, schema: folders.schema, userDir: folders.user)
        let text = try String(contentsOf: folders.user.appendingPathComponent(FuzzyPinyin.fileName), encoding: .utf8)
        #expect(text.contains("\(ShapeCode.folder)/dictionary: \(ShapeCode.cangjie.table)"), "\(text)")
        #expect(text.contains("lua_filter@*\(ShapeCode.luaFilter)"), "\(text)")
    }

    /// With the new pack, Quick works as today: its own patch written from the pack's schema.
    @Test func quickWorksWithItsFilesInThePack() throws {
        let folders = try Self.oldPack()
        defer { try? FileManager.default.removeItem(at: folders.root) }
        try Self.linkTheAppsLua(folders)
        try Self.addTheMovedFiles(to: folders.pack)

        #expect(try FuzzyPinyin.apply([], characters: .hongkong, scheme: .quick, schema: folders.schema, userDir: folders.user) == .written)
        let patch = try String(contentsOf: folders.user.appendingPathComponent("quick5.custom.yaml"), encoding: .utf8)
        #expect(patch.contains("simplifier/opencc_config: t2hk.json"), "\(patch)")
    }

    // MARK: Without the pack: what every Chinese way shows

    /// Chinese added, its pack not there (or on its way): with Quick picked and the Cangjie shape code chosen, the same
    /// language-pack finding, message and fix (download Chinese) as with full pinyin and no shape code. Nothing of its own.
    @Test func withoutThePackQuickShowsTheDownloadChineseState() {
        func packFindings(scheme: String?, shapeCode: String?, pack: Doctor.Facts.Pack) -> [Doctor.Finding] {
            var config = Config.fresh
            config.setOrder([Language.chinese, .english])
            config.pinyinScheme = scheme
            config.shapeCode = shapeCode
            var facts = Doctor.Facts()
            facts.config = config
            facts.packs = [.chinese: pack]
            return Doctor.findings(facts, language: "en").filter { $0.area == .languagePacks }
        }
        for pack in [Doctor.Facts.Pack.missing, .downloading] {
            let quick = packFindings(scheme: PinyinScheme.quick.rawValue, shapeCode: ShapeCode.cangjie.rawValue, pack: pack)
            let full = packFindings(scheme: nil, shapeCode: nil, pack: pack)
            #expect(!quick.isEmpty, "\(pack): the pack's state is shown")
            #expect(quick == full, "\(pack): the same state, message and flow as full pinyin's")
        }
        let missing = packFindings(scheme: PinyinScheme.quick.rawValue, shapeCode: ShapeCode.cangjie.rawValue, pack: .missing)
        #expect(missing.contains { $0.fix == .downloadPack(.chinese) }, "the fix downloads the Chinese pack")
    }
}
