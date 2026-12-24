import Foundation
import Testing

struct HangSuspectsWiringTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    func code(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.range(of: "//").map { line[..<$0.lowerBound] } ?? line }
            .joined(separator: "\n")
    }

    @Test func voiceInputIsGivenTheCharactersAndReadsNoConfig() throws {
        let voice = try code("Sources/AllInOneIME/VoiceInput.swift")
        #expect(!voice.contains("LiveConfig"), "VoiceInput.swift reads the config itself")
        #expect(voice.contains("static func locale(for language: Language, chinese: ChineseCharacters) -> Locale {"),
                "locale(for:chinese:) has a default for the characters, or isn't there")
    }

    @Test func theStartsModelIsWatchedAsItIsMade() throws {
        let start = try code("Sources/AllInOneIME/StartWindow.swift")
        #expect(start.contains("let model = OffMainPublishLog.watched(StartModel(defaults: .standard"), "\(start)")
        #expect(start.components(separatedBy: "StartModel(defaults:").count == 2, "a start's model made without a watch")
    }
}
