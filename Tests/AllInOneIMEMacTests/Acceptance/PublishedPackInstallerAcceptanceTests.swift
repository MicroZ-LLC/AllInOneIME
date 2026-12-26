import AllInOneIMECore
import Foundation
import Testing

@Suite("The published Chinese pack: an old app's Chinese data stays, as the pack", .serialized, .removesItsScratch)
struct PublishedPackInstallerAcceptanceTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let testDescription: String
        var config: String?
        var typedChinese = false
        var hasPack = false
        let adopts: Bool
    }

    static let cases = [
        Case(testDescription: "Chinese was typed, no settings yet", typedChinese: true, adopts: true),
        Case(testDescription: "Chinese is in the settings", config: #"{"inputLanguages":["en","zh"]}"#, adopts: true),
        Case(testDescription: "English only", config: #"{"inputLanguages":["en"]}"#, typedChinese: true, adopts: false),
        Case(testDescription: "nothing typed yet", adopts: false),
        Case(testDescription: "the pack is there already", typedChinese: true, hasPack: true, adopts: false),
    ]
    static let data = ["default.yaml", "rime_ice.schema.yaml", "rime_ice.dict.yaml", "build/rime_ice.table.bin", "lua/date_translator.lua"]
    static let marker = "published-pack-test-home"
    static let installer: Result<URL, Error> = Result {
        try MagicKeyNamed.compile("AllInOneIMEInstaller", harness: harness, until: "\nswitch CommandLine.arguments")
    }

    @Test(arguments: cases)
    func theInstallerKeepsWhatTheOldAppCarried(_ item: Case) throws {
        let run = try ReviewUI076Process.run(try Self.installer.get(), ["Settings.app", "Old.app"], repository: BundleAuditRig.root, timeout: 120) { home in
            try BundleAuditRig.write("", to: home.appendingPathComponent(Self.marker))
            try BundleAuditRig.write("no Chinese data here", to: home.appendingPathComponent("Settings.app/Contents/Info.plist"))
            for name in Self.data {
                try BundleAuditRig.write("the old app's \(name)", to: home.appendingPathComponent("Old.app/Contents/SharedSupport/rime/\(name)"))
            }
            let support = home.appendingPathComponent("Library/Application Support/AllInOneIME", isDirectory: true)
            if item.typedChinese { try BundleAuditRig.write("", to: support.appendingPathComponent("Rime/installation.yaml")) }
            if let config = item.config { try BundleAuditRig.write(config, to: home.appendingPathComponent(".config/allinoneime/config.json")) }
            guard item.hasPack else { return }
            let pack = support.appendingPathComponent("LanguagePacks/zh-pinyin", isDirectory: true)
            for name in LanguagePack.chinesePinyin.requiredFiles { try BundleAuditRig.write("the pack's \(name)", to: pack.appendingPathComponent(name)) }
            let record = LanguagePackRecord(id: LanguagePack.chinesePinyin.id, version: "1.1.0", source: .library)
            try JSONEncoder().encode(record).write(to: pack.appendingPathComponent("install.json"))
        }
        try #require(run.status == 0, "the installer's part: \(run.output.suffix(1500))")
        let told = ReviewUI076Process.values(run.output)
        if item.adopts {
            #expect(told["pack"] == "zh-pinyin 1.0.0 app", "\(item.testDescription): the old app's data is the pack now, not \(told["pack"] ?? "none")")
            for name in Self.data where !name.hasPrefix("lua/") {
                #expect(told["file \(name)"] == "the old app's \(name)", "\(item.testDescription): \(name)")
            }
            #expect(told["code"] == "none", "the old app's scripts aren't the pack's: \(told["code"] ?? "")")
        } else {
            let expected = item.hasPack ? "zh-pinyin 1.1.0 library" : "none"
            #expect(told["pack"] == expected, "\(item.testDescription): \(told["pack"] ?? "nothing told")")
            let schema = item.hasPack ? "the pack's rime_ice.schema.yaml" : nil
            #expect(told["file rime_ice.schema.yaml"] == schema, "\(item.testDescription): the old app's data is left alone")
        }
    }

    @Test func itDoesSoBeforeTheOldAppIsDeleted() throws {
        let install = try Self.body(of: "install", in: try AuditCSource.code("Sources/AllInOneIMEInstaller/Installer.swift"))
        let swapped = try #require(install.range(of: "BundleSwap.perform("), "the installer swaps the apps")
        let adopted = try #require(install.range(of: "adoptChinesePack(from: swap.movedAside"), "the installer looks in the apps it moved aside")
        let deleted = try #require(install.range(of: "swap.commit()"), "the installer deletes them at the end")
        #expect(swapped.upperBound < adopted.lowerBound && adopted.upperBound < deleted.lowerBound, "from the old app, while it is still there")
    }

    private static func body(of function: String, in code: String) throws -> String {
        let head = try #require(code.range(of: "static func \(function)("), "no static func \(function)")
        var index = head.upperBound, open = 1
        while open > 0, index < code.endIndex {
            if code[index] == "(" { open += 1 }
            if code[index] == ")" { open -= 1 }
            index = code.index(after: index)
        }
        return try AuditCSource.block(code, from: index)
    }

    static let harness = #"""

        func tell(_ key: String, _ value: String) { print("KV\t\(key)\t" + Data(value.utf8).base64EncodedString()) }

        guard FileManager.default.fileExists(atPath: Installer.home.appendingPathComponent("published-pack-test-home").path) else {
            print("not the test's home: \(Installer.home.path)")
            exit(3)
        }
        Installer.adoptChinesePack(from: CommandLine.arguments.dropFirst().map { Installer.home.appendingPathComponent($0, isDirectory: true) })
        let packs = LanguagePackStore()
        tell("pack", packs.installed(.chinesePinyin).map { "\($0.id) \($0.version) \($0.source.rawValue)" } ?? "none")
        let packFolder = packs.folder(.chinesePinyin)
        let packFiles = (try? FileManager.default.subpathsOfDirectory(atPath: packFolder.path)) ?? []
        for name in packFiles {
            guard let text = try? String(contentsOf: packFolder.appendingPathComponent(name), encoding: .utf8) else { continue }
            tell("file \(name)", text)
        }
        let packCode = packFiles.filter { $0 == "lua" || $0.hasSuffix(".lua") }
        tell("code", packCode.isEmpty ? "none" : packCode.joined(separator: " "))
        exit(0)

        """#
}
