import Foundation
import Testing

struct MagicKeyFixRoundWiringAcceptanceTests {
    @Test func theSettingsSearchNoteUsesTheRealCharacterAndChord() throws {
        let search = try InputMenuWritesTests.source("SettingsSearch.swift")
        let line = try #require(search.components(separatedBy: "\n").first { $0.contains("MagicKeyText.cardLine(") }, "no cardLine")
        #expect(line.contains("UIText.commandTrigger"), "\(line)")
        #expect(line.contains("UIText.magicChord"), "\(line)")
        #expect(!line.contains("Config.default"), "\(line)")
        #expect(!search.contains("trigger: Config.default.commandTrigger"))
    }

    @Test func theStatusLogNamesTheChordWithTheSpokenName() throws {
        let status = try InputMenuWritesTests.source("MagicChordStatus.swift")
        #expect(status.contains("MagicChord.spokenName(chord, language: \"en\")"))
        #expect(!status.contains("MagicChord.name(chord, language: \"en\")"))
    }
}
