import Foundation

/// An input language's data beyond English, which needs none: dictionaries and schemas for an engine the
/// app carries (librime for pinyin). The app ships English only; the user downloads a pack in Settings →
/// Input (`LanguagePackLibrary`). Data, but for the Chinese pack's `lua/` (since its 1.1.0): rime-ice's Lua scripts,
/// which its schemas use (GPL-3.0: the app carries none since 0.7.7), and nothing else that runs
/// (`LanguagePackStore.validate`); the app's own Lua is linked in beside them (`LanguagePackStore.linkCode`).
public struct LanguagePack: Sendable, Equatable, Hashable, Identifiable {
    /// Folder and index name: "zh-pinyin".
    public let id: String
    /// The input language it makes available.
    public let language: Language
    /// Files that must be there for the engine to start: a pack without them isn't installed.
    public let requiredFiles: [String]
    public let name: LocalizedText

    public static let chinesePinyin = LanguagePack(
        id: "zh-pinyin", language: .chinese,
        requiredFiles: ["pack.json", "default.yaml", "rime_ice.schema.yaml", "build/rime_ice.table.bin"],
        name: LocalizedText(en: "Chinese", zh: "中文"))

    /// Korean: the 2-set layout's keys and how jamo make syllables (`HangulTables`).
    public static let koreanHangul = LanguagePack(
        id: "ko-hangul", language: .korean, requiredFiles: ["pack.json", HangulTables.fileName],
        name: LocalizedText(en: "Korean", zh: "韩语"))

    /// Hindi: Latin letters as they sound in Devanagari, and common words (`HindiTables`).
    public static let hindiPhonetic = LanguagePack(
        id: "hi-phonetic", language: .hindi, requiredFiles: ["pack.json", HindiTables.fileName],
        name: LocalizedText(en: "Hindi", zh: "印地语"))

    /// Every pack this app knows how to use. Japanese, … come here as new engines are added.
    public static let catalog = [chinesePinyin, koreanHangul, hindiPhonetic]

    /// The pack `language` needs; nil when it needs none (English).
    public static func `for`(_ language: Language) -> LanguagePack? {
        catalog.first { $0.language == language }
    }

    /// The files of the pack's own that what `config` picks needs beyond `requiredFiles` (a pack without them is installed,
    /// and its language types): for Chinese, Quick's data (`PinyinScheme.quickData`) with Quick picked, and the Cangjie
    /// shape codes' table (`ShapeCode.isPackTable`) with them on while pinyin is typed. The pack has them since its 1.1.0
    /// (what they are made from has a GPL header: the app carries none); an earlier one lacks them
    /// (`LanguagePackStore.lacksFiles`), and what needs them leaves typing as it was until the newer one is there.
    public func filesNeeded(by config: Config) -> [String] {
        guard self == .chinesePinyin else { return [] }
        let scheme = config.typedPinyin
        if scheme == .quick { return PinyinScheme.quickData }
        guard scheme.isPinyin, let code = config.typedShapeCode, code.isPackTable else { return [] }
        return [code.tablePath]
    }

    /// The files the pack has of its own from a version on, whatever the settings pick (`filesNeeded` names those they
    /// need): for Chinese, Quick's data and the Cangjie shape codes' table since 1.1.0. An installed pack of that version
    /// or later without one of them is damaged (`LanguagePackStore.lacksOwnFiles`), not outdated: no newer version is
    /// needed, the same one downloaded again has them.
    public var ownFiles: (since: String, files: [String])? {
        guard self == .chinesePinyin else { return nil }
        return ("1.1.0", PinyinScheme.quickData + ShapeCode.allCases.filter(\.isPackTable).map(\.tablePath))
    }
}

/// A pack's `pack.json`, at the top of its archive: which pack and version the data is.
public struct LanguagePackManifest: Codable, Equatable, Sendable {
    public var id: String
    public var version: String
    /// What the data was built from, for the settings and bug reports: "rime-ice 2026.06.30".
    public var upstream: String?

    public init(id: String, version: String, upstream: String? = nil) {
        self.id = id
        self.version = version
        self.upstream = upstream
    }
}

/// `install.json` in an installed pack's folder.
public struct LanguagePackRecord: Codable, Equatable, Sendable {
    public enum Source: String, Codable, Sendable {
        /// Downloaded from the pack library (checked against the signed index).
        case library
        /// Taken over from an earlier app version that bundled the data (`LanguagePackStore.adopt`).
        case app
    }

    public var id: String
    public var version: String
    public var source: Source
    /// The archive's sha256, for a library install.
    public var sha256: String?

    public init(id: String, version: String, source: Source, sha256: String? = nil) {
        self.id = id
        self.version = version
        self.source = source
        self.sha256 = sha256
    }
}

public enum LanguagePackError: Error, LocalizedError, Equatable {
    case unreachable(String)
    case http(status: Int, file: String)
    case tooLarge(String)
    case missingSignature
    case badSignature
    case unsupportedSchema(Int)
    case malformedIndex
    /// The library has no version of the pack this app can use.
    case notOffered(String)
    /// The pack is installed, and the library has no newer version of it this app can use (an update asked for before
    /// it is published): the installed one stays. Said in the interface language, under the pack's name (Settings'
    /// failed download), so without its id.
    case noNewerVersion(String)
    case invalidEntry(String)
    case hashMismatch
    case unpack(String)
    /// The archive holds something a pack may not: code, links, a file outside it, or misses a required file.
    case invalidContent(String)
    case cancelled
    /// The pack an automatic update was for is no longer installed (the user removed it meanwhile): nothing was put in
    /// its place (`LanguagePackAutoUpdate`, which counts it as no failure).
    case removed(String)

    public var errorDescription: String? {
        switch self {
        case let .unreachable(host): return "Can't reach \(host)"
        case let .http(status, file): return "The download server answered HTTP \(status) for \(file)"
        case let .tooLarge(file): return "\(file) is larger than the index says"
        case .missingSignature: return "The language pack index isn't signed"
        case .badSignature:
            return "The language pack index failed its signature check (it may be mid-update: try again in a few minutes)"
        case let .unsupportedSchema(schema): return "The language packs need a newer AllInOneIME (index schema \(schema))"
        case .malformedIndex: return "The language pack index can't be read"
        case let .notOffered(id): return "No version of \(id) for this AllInOneIME is available yet"
        case .noNewerVersion:
            return tr("语言包库里还没有更新的版本，装着的这个照常用", "The language library has no newer version yet; the installed one stays in use")
        case let .invalidEntry(detail): return "The language pack index has a bad entry: \(detail)"
        case .hashMismatch: return "The download doesn't match the signed index; nothing was changed"
        case let .unpack(detail): return "Couldn't unpack the language pack: \(detail)"
        case let .invalidContent(detail): return "The language pack isn't valid: \(detail)"
        case .cancelled: return "Cancelled"
        case let .removed(id): return "\(id) was removed meanwhile; nothing was installed"
        }
    }

    init(_ error: PluginLibraryError) {
        switch error {
        case .missingSignature: self = .missingSignature
        default: self = .badSignature
        }
    }
}

/// Where packs are installed: one folder per pack (`<id>/`), which is the engine's data folder as it is
/// (librime's shared data directory), with `install.json` saying where it came from.
public struct LanguagePackStore: Sendable {
    public static var defaultDirectory: URL {
        CorePaths.dataDir.appendingPathComponent("LanguagePacks", isDirectory: true)
    }

    public var directory: URL

    public init(directory: URL = LanguagePackStore.defaultDirectory) {
        self.directory = directory
    }

    public func folder(_ pack: LanguagePack) -> URL {
        directory.appendingPathComponent(pack.id, isDirectory: true)
    }

    /// The install record of `pack`, if it is installed and complete (its required files are there). What an
    /// interrupted install left aside is put right first (`FileOps.recoverInterruptedSwaps`).
    public func installed(_ pack: LanguagePack) -> LanguagePackRecord? {
        Platform.current.files.recoverInterruptedSwaps(in: directory)
        let folder = folder(pack)
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("install.json")),
              let record = try? JSONDecoder().decode(LanguagePackRecord.self, from: data), record.id == pack.id,
              pack.requiredFiles.allSatisfy({ FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) })
        else { return nil }
        return record
    }

    /// Bytes on disk of an installed pack (shown before removing it).
    public func size(_ pack: LanguagePack) -> Int64 {
        let folder = folder(pack)
        guard let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey, .isSymbolicLinkKey]) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in walker {
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isSymbolicLinkKey])
            if values?.isSymbolicLink == true { walker.skipDescendants(); continue }
            total += Int64(values?.fileSize ?? 0)
        }
        return total
    }

    /// Deletes an installed pack, and what its automatic update kept (`LanguagePackAutoUpdate`). The engine may still
    /// have it open: it keeps working until it's started anew. Gone once this returns (its folder renamed away); its
    /// files, thousands of them (Settings removes it on the main thread), are deleted after, off the calling thread.
    public func remove(_ pack: LanguagePack) throws {
        let folder = folder(pack)
        keepAutoUpdate(pack, nil)
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        let away = try Self.moveAway(folder, id: pack.id, beside: directory)
        DispatchQueue.global(qos: .utility).async { try? FileManager.default.removeItem(at: away) }
    }

    /// `folder` renamed away, so that it is gone in one step even if deleting its files takes a while: on the Mac into
    /// the system's folder for items being replaced, on its volume, which the system empties in time if the app quits
    /// first; else beside it (`directory`). What to delete then.
    private static func moveAway(_ folder: URL, id: String, beside directory: URL) throws -> URL {
        let fm = FileManager.default
        #if canImport(Darwin)
        if let replacing = try? fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: folder, create: true) {
            if (try? fm.moveItem(at: folder, to: replacing.appendingPathComponent(id))) != nil { return replacing }
            try? fm.removeItem(at: replacing)
        }
        #endif
        let trash = directory.appendingPathComponent(".\(id).removing-\(UUID().uuidString)")
        try fm.moveItem(at: folder, to: trash)
        return trash
    }

    /// Installs `pack` from a data folder an earlier app bundled (`Contents/SharedSupport/rime`): copied
    /// without its code (Lua) and checked like a download, then put in place in one step. An existing
    /// install is left alone. For upgrades: a user who typed pinyin keeps it without a download. `withLua`: a pack's data
    /// as `make pack` makes it (`--adopt-pack`, `make install-pack`), its `lua/` kept and checked as a download's is.
    @discardableResult
    public func adopt(_ pack: LanguagePack, from source: URL, version: String, withLua: Bool = false) throws -> LanguagePackRecord {
        if let record = installed(pack) { return record }
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let temporary = directory.appendingPathComponent(".\(pack.id).tmp-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: temporary) }
        try fm.copyItem(at: source, to: temporary)
        for item in Self.codeFolders where !(withLua && item == Self.luaFolder && pack.mayHaveLua) {
            try? fm.removeItem(at: temporary.appendingPathComponent(item))
        }
        // What the app bundled had no pack.json: written for it, like a download's.
        let manifest = LanguagePackManifest(id: pack.id, version: version, upstream: nil)
        try JSONEncoder().encode(manifest).write(to: temporary.appendingPathComponent("pack.json"))
        let record = LanguagePackRecord(id: pack.id, version: version, source: .app)
        try finish(pack, temporary: temporary, record: record)
        return record
    }

    /// Checks an unpacked pack in `temporary`, writes its record and swaps it into place. `replacingOnly` (the automatic
    /// update): only in the place of the pack there, swapped with it in one step; with none there any more (the user
    /// removed it meanwhile) nothing is put in its place, and it throws `LanguagePackError.removed`.
    func finish(_ pack: LanguagePack, temporary: URL, record: LanguagePackRecord, replacingOnly: Bool = false) throws {
        try Self.validate(temporary, pack: pack)
        try JSONEncoder().encode(record).write(to: temporary.appendingPathComponent("install.json"))
        let destination = folder(pack)
        guard replacingOnly else { return try PluginLibrary.moveIntoPlace(temporary, destination) }
        Platform.current.files.recoverInterruptedSwaps(in: directory)
        do {
            // A swap needs both folders: when the user's Remove got there first it fails, and nothing takes its place.
            try Platform.current.files.swap(temporary, into: destination, exists: true)
        } catch {
            if (try? FileManager.default.attributesOfItem(atPath: destination.path)) == nil { throw LanguagePackError.removed(pack.id) }
            throw error
        }
        try? FileManager.default.removeItem(at: temporary)  // now holds the old version
    }

    /// Folders of code an engine's data may come with (rime-ice's Lua): never taken from what an old app bundled
    /// (`adopt`), and from a pack only where `validate` lets it (`luaFolder`).
    static let codeFolders = [luaFolder]
    /// Extensions of files that are code (scripts, libraries, executables; Windows' too, as a pack is the same everywhere):
    /// a pack with one is refused (a Lua script but in the Chinese pack's `lua/`: `validateLua`).
    static let codeExtensions: Set<String> = ["lua", "dylib", "so", "bundle", "app", "framework", "sh", "py", "js", "rb", "pl", "command", "plugin",
                                              "exe", "dll", "com", "bat", "cmd", "ps1", "psm1", "vbs", "wsf", "hta", "msi", "scr", "lnk"]

    /// A pack folder that is data only: plain files and folders (no links, no special files), nothing with code's
    /// extension, no code folder but the Chinese pack's `lua/` of Lua scripts (`validateLua`), every required file present,
    /// and a pack.json naming this pack.
    static func validate(_ folder: URL, pack: LanguagePack) throws {
        let fm = FileManager.default
        let lua = folder.appendingPathComponent(luaFolder, isDirectory: true)
        if (try? fm.attributesOfItem(atPath: lua.path)) != nil, !pack.mayHaveLua {
            throw LanguagePackError.invalidContent("it has code (\(luaFolder)/)")
        }
        let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .isExecutableKey]
        guard let walker = fm.enumerator(at: folder, includingPropertiesForKeys: keys) else {
            throw LanguagePackError.invalidContent("unreadable")
        }
        #if os(Windows)
        try refuseLinks(in: folder)
        #endif
        for case let url as URL in walker {
            let values = try url.resourceValues(forKeys: Set(keys))
            let name = url.lastPathComponent
            if values.isSymbolicLink == true { throw LanguagePackError.invalidContent("it has a link (\(name))") }
            if values.isDirectory == true {
                // The Chinese pack's lua/ (the only one there may be, above): checked by its own rules.
                if name == luaFolder, isTop(url, of: folder) {
                    walker.skipDescendants()
                    try validateLua(url)
                }
                continue
            }
            guard values.isRegularFile == true else { throw LanguagePackError.invalidContent("it has a special file (\(name))") }
            if codeExtensions.contains(url.pathExtension.lowercased()) {
                throw LanguagePackError.invalidContent("it has code (\(name))")
            }
            // Data never needs to run: whatever the archive said, nothing in it is executable.
            if values.isExecutable == true { try fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path) }
        }
        for file in pack.requiredFiles where !fm.fileExists(atPath: folder.appendingPathComponent(file).path) {
            throw LanguagePackError.invalidContent("\(file) is missing")
        }
        guard let manifest = try? JSONDecoder().decode(LanguagePackManifest.self, from: Data(contentsOf: folder.appendingPathComponent("pack.json"))),
              manifest.id == pack.id else {
            throw LanguagePackError.invalidContent("pack.json doesn't name \(pack.id)")
        }
    }

    #if os(Windows)
    /// Foundation's walk on Windows leaves out a link whose target isn't there (tar writes "/etc" as "\etc", which
    /// isn't): every folder is listed as well, and a link anywhere refused.
    private static func refuseLinks(in folder: URL) throws {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: folder.path) else { throw LanguagePackError.invalidContent("unreadable") }
        for name in names {
            let item = folder.appendingPathComponent(name)
            guard let attributes = try? fm.attributesOfItem(atPath: item.path) else { throw LanguagePackError.invalidContent("unreadable") }
            let type = attributes[.type] as? FileAttributeType
            if type == .typeSymbolicLink { throw LanguagePackError.invalidContent("it has a link (\(name))") }
            if type == .typeDirectory { try refuseLinks(in: item) }
        }
    }
    #endif

    /// Links in the pack's folder to the data files `names` the app carries in `folder` beside the pack's (Zhuyin's,
    /// `PinyinScheme.zhuyinData`, in `Contents/SharedSupport/rime-zhuyin`; Wubi's, `PinyinScheme.wubiData`, in
    /// `Contents/SharedSupport/rime-wubi`; the shape codes' tables, `ShapeCode.appTables`, in
    /// `Contents/SharedSupport/rime-aux-code`), where librime reads its shared data; a link to a file the app doesn't have
    /// (`folder` nil, or without it) removed. Called before every engine start, as `linkCode`, so a moved or updated app
    /// is followed. Only links are ever replaced or removed (the pack holds none, `validate`): a file of the pack's own
    /// with the name stays. A name in a folder ("aux_code/moqi_aux_code.txt") is linked into the pack's folder of that
    /// name, beside the pack's own files there (its Cangjie table), the folder made when the pack has none; where an
    /// earlier app linked that folder whole (`aux_code`, up to 0.7.6), its link goes first.
    public func linkData(_ pack: LanguagePack, from folder: URL?, names: [String]) throws {
        let fm = FileManager.default
        for name in names {
            let link = self.folder(pack).appendingPathComponent(name)
            try unlinkFolders(of: name, in: pack)
            let source = folder?.appendingPathComponent(name)
            let wanted = source.flatMap { fm.fileExists(atPath: $0.path) ? $0 : nil }
            if let current = try? fm.destinationOfSymbolicLink(atPath: link.path) {
                if (CorePaths.isSeparator("\\") ? current.replacingOccurrences(of: "\\", with: "/") : current) == wanted?.path { continue }
                try fm.removeItem(at: link)
            } else if (try? fm.attributesOfItem(atPath: link.path)) != nil {
                continue  // the pack's own
            }
            guard let wanted else { continue }
            if name.contains("/") { try fm.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true) }
            try fm.createSymbolicLink(at: link, withDestinationURL: wanted)
        }
    }

    /// The folders `name` is in, inside the pack's: one that is a link (an earlier app's, to its own folder: the pack
    /// holds no link) removed, so that what is linked into it never lands in the app's folder.
    private func unlinkFolders(of name: String, in pack: LanguagePack) throws {
        var folder = self.folder(pack)
        for part in name.split(separator: "/").dropLast() {
            folder.appendPathComponent(String(part), isDirectory: true)
            if (try? FileManager.default.destinationOfSymbolicLink(atPath: folder.path)) != nil {
                try FileManager.default.removeItem(at: folder)
            }
        }
    }

    /// Whether the installed `pack` lacks a file `config` needs (`LanguagePack.filesNeeded`): a pack from before those
    /// files were its own. Its newer version has them (`Doctor.Facts.Pack.outdated`, whose fix downloads it).
    public func lacksFiles(_ pack: LanguagePack, for config: Config) -> Bool {
        let folder = folder(pack)
        return pack.filesNeeded(by: config).contains { !FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) }
    }

    /// Whether the installed `pack` is of a version that has files of its own (`LanguagePack.ownFiles`) and lacks one of
    /// them (removed by hand, or a copy made without them): damaged, which the same version downloaded again repairs
    /// (`LanguagePackLibrary.install`).
    public func lacksOwnFiles(_ pack: LanguagePack) -> Bool {
        guard let own = pack.ownFiles, let record = installed(pack), SemVer.compare(record.version, own.since) >= 0 else { return false }
        let folder = folder(pack)
        return own.files.contains { !FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) }
    }
}

/// Upgrades from versions that bundled the Chinese data: who keeps pinyin.
public enum LanguagePackMigration {
    /// Whether this user typed Chinese before packs existed: their settings have Chinese among the input
    /// languages (a file from before input languages counts: it decodes with Chinese), or, with no
    /// settings file at all, librime has deployed for them (the default had Chinese then).
    public static func wantsChinese(configFile: URL = Config.defaultURL, rimeUserFolder: URL) -> Bool {
        if FileManager.default.fileExists(atPath: configFile.path) {
            guard let data = try? Data(contentsOf: configFile), let config = try? JSONDecoder().decode(Config.self, from: data) else {
                return true  // unreadable: keep what they may have had rather than take pinyin away
            }
            return config.inputLanguages.contains(.chinese)
        }
        return hasDeployed(rimeUserFolder)
    }

    /// librime has deployed in this user folder (it writes `installation.yaml` and `build/` then).
    public static func hasDeployed(_ rimeUserFolder: URL) -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: rimeUserFolder.appendingPathComponent("installation.yaml").path)
            || fm.fileExists(atPath: rimeUserFolder.appendingPathComponent("build").path)
    }
}
