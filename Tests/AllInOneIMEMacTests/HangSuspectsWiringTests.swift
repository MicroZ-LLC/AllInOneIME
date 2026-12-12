import Foundation
import Testing

/// What of 0.7.8's hang suspects is read from the input method's sources (its executable target can't be linked into a
/// test). What each part does is tested where it runs: OffMainPublishLogTests, SettingsOffMainTests (Settings' key
/// window, the models watched), PanelWidgetsStateTests (the panel's height), KeyCapGeometryTests.
struct HangSuspectsWiringTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// The Swift source at `path` without comments.
    func code(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.range(of: "//").map { line[..<$0.lowerBound] } ?? line }
            .joined(separator: "\n")
    }

    /// Voice input never reads the config itself: what runs off the main thread (a model looked up or downloaded, a
    /// recording) is given the Chinese characters, read on the main thread by whoever starts it.
    @Test func voiceInputIsGivenTheCharactersAndReadsNoConfig() throws {
        let voice = try code("Sources/AllInOneIME/VoiceInput.swift")
        #expect(!voice.contains("LiveConfig"), "VoiceInput.swift reads the config itself")
        #expect(voice.contains("static func locale(for language: Language, chinese: ChineseCharacters) -> Locale {"),
                "locale(for:chinese:) has a default for the characters, or isn't there")
    }

    /// The start's model is watched as it's made, as the other models a window observes are (SettingsOffMainTests looks
    /// at those in the running code; the start can't be opened there: it follows this Mac's input source).
    @Test func theStartsModelIsWatchedAsItIsMade() throws {
        let start = try code("Sources/AllInOneIME/StartWindow.swift")
        #expect(start.contains("let model = OffMainPublishLog.watched(StartModel(defaults: .standard"), "\(start)")
        #expect(start.components(separatedBy: "StartModel(defaults:").count == 2, "a start's model made without a watch")
    }
}
