import Foundation
import Testing

struct MagicKeyOnlyOneTextAcceptanceTests {
    static let root = Cleanup079MacText.repository

    static func pages() throws -> [String] {
        var paths: [String] = []
        for folder in ["docs", "docs/zh-CN"] {
            let names = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(folder).path)
            paths += names.filter { $0.hasSuffix(".md") }.map { folder + "/" + $0 }
        }
        for folder in ["docs/guide", "docs/zh-CN/guide"] {
            let found = try #require(FileManager.default.enumerator(atPath: root.appendingPathComponent(folder).path), "no \(folder)")
            paths += found.compactMap { $0 as? String }.filter { $0.hasSuffix(".md") }.map { folder + "/" + $0 }
        }
        return paths.sorted()
    }

    @Test func theCatalogHasNoTextOfTheNoneChoiceLiveOrStale() throws {
        let strings = try MagicKeyRoundSevenCatalog.strings()
        for key in ["None", "Don't open the commands with a character"] {
            #expect(strings[key] == nil, "\"\(key)\" is still in the catalog")
        }
        #expect(try MagicKeyRoundSevenCatalog.liveEntry("magicKey.combination.none") != nil, "the VoiceOver value of the unused part is gone")
    }

    @Test func noSourceKnowsTheNoneChoiceOrTheCharacterBesideACombination() throws {
        let library = Self.root.appendingPathComponent("Sources/AllInOneIMEMac")
        let names = try FileManager.default.contentsOfDirectory(atPath: library.path).filter { $0.hasSuffix(".swift") }
        let all = try MagicKeyCapsWiringAcceptanceTests.sources().map { ($0.name, $0.text) }
            + names.map { ($0, try String(contentsOf: library.appendingPathComponent($0), encoding: .utf8)) }
        #expect(all.count > 100, "\(all.count) files")
        for (name, text) in all {
            for gone in ["noneChoice", "noneHelp", "chooseNone", "chooseCharacter", "cardTaken(", "cardTakenNext", "cardAlsoCharacter",
                         "fittingHead", "noneTileMinWidth"] {
                #expect(!text.contains(gone), "\(name) still has \(gone)")
            }
        }
    }

    @Test func theRenderToolHasNoShotOfACharacterThatIsOff() throws {
        let images = try InputMenuWritesTests.source("MagicKeyImages.swift")
        for gone in ["card-chord-none", "card-none-taken", "popover-none", "characterOff"] {
            #expect(!images.contains(gone), "MagicKeyImages.swift still has \(gone)")
        }
    }

    @Test func noPageDescribesANoneChoiceOrTheOldConfigKey() throws {
        let pages = try Self.pages()
        #expect(pages.contains("docs/settings.md") && pages.contains("docs/zh-CN/settings.md") && pages.contains { $0.hasPrefix("docs/guide/") }
                && pages.contains { $0.hasPrefix("docs/zh-CN/guide/") }, "\(pages)")
        for path in pages {
            let text = try MagicKeyDocsAcceptanceTests.read(path)
            #expect(!text.contains("commandTriggerOn"), "\(path) still names commandTriggerOn")
            for line in text.components(separatedBy: "\n") where line.range(of: "magic key", options: .caseInsensitive) != nil {
                let none = line.range(of: #"\bNone\b"#, options: .regularExpression)
                #expect(none == nil, "\(path) still describes the magic key's None: \(none.map { String(line[..<$0.upperBound].suffix(80)) } ?? "")")
            }
            for line in text.components(separatedBy: "\n") where line.contains("魔法键") {
                #expect(line.range(of: #"「无」|『无』|\*\*无\*\*"#, options: .regularExpression) == nil, "\(path) still describes the magic key's 无")
            }
        }
    }

    @Test func noPageSaysTheCharacterStillWorksBesideACombination() throws {
        for path in try Self.pages() {
            let text = try MagicKeyRoundNineDocsAcceptanceTests.squashed(path)
            for old in ["~stillworks", "atlinestartworkstoo", "也可在行首输入~", "仍可在行首输入~"] {
                #expect(!text.contains(old), "\(path) still says \(old)")
            }
        }
    }

    @Test func bothSettingsPagesSayThereIsOnlyOneMagicKey() throws {
        #expect(try MagicKeyRoundEightDocsAcceptanceTests.flat("docs/settings.md").contains("only one magic key"))
        #expect(try MagicKeyRoundNineDocsAcceptanceTests.squashed("docs/zh-CN/settings.md").contains("魔法键只有一个"))
    }
}
