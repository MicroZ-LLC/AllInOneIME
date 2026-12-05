import Foundation
import Testing

/// The Mac's side of Text Replacements among the candidates (#249), read from the input method's sources (the executable
/// target can't be linked into a test; what the candidates do with the list is tested in the core:
/// TextReplacementsAcceptanceTests, TextReplacementsTests): where the session gets the list, that the spell checker is
/// made by the first read and never at launch (0.7.7; TextReplacementsSpellCheckerMacTests sees it in a running
/// process), and the switch in Settings.
struct TextReplacementsWiringTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// The Swift source at `path` without comments.
    func code(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.range(of: "//").map { line[..<$0.lowerBound] } ?? line }
            .joined(separator: "\n")
    }

    /// `code` from `start` to the end of its block (the first line closing at `start`'s indentation).
    func block(_ code: String, _ start: String) throws -> String {
        let begin = try #require(code.range(of: start), "no \(start)")
        let lineStart = code[..<begin.lowerBound].lastIndex(of: "\n").map { code.index(after: $0) } ?? code.startIndex
        let indent = String(code[lineStart..<begin.lowerBound].prefix { $0 == " " })
        let rest = code[begin.lowerBound...]
        let end = rest.range(of: "\n" + indent + "}")?.upperBound ?? rest.endIndex
        return String(rest[..<end])
    }

    /// The session reads NSSpellChecker's list (what System Settings > Keyboard > Text Replacements keeps) through the
    /// core's seam, and nothing of it is logged where it is read.
    @Test func theSessionReadsTheSpellCheckersList() throws {
        let services = try code("Sources/AllInOneIME/SessionServices+Mac.swift")
        #expect(services.contains("services.textReplacements = { MainActor.assumeIsolated { MacTextReplacements.read() } }"))
        let settings = try code("Sources/AllInOneIME/TextReplacementsSettings.swift")
        let read = try block(settings, "static func read()")
        #expect(read.contains("NSSpellChecker.shared.userReplacementsDictionary"), "\(read)")
        #expect(!settings.contains("log.") && !settings.contains("print("), "the list is logged")
    }

    /// The spell checker is made by the first read, which the session asks for only while the switch is on: never at
    /// launch, and nothing else in the input method makes it.
    @Test func theSpellCheckerIsMadeByTheFirstReadNeverAtLaunch() throws {
        let warmUp = try block(try code("Sources/AllInOneIME/LaunchWarmUp.swift"), "static func run()")
        #expect(!warmUp.contains("MacTextReplacements") && !warmUp.contains("NSSpellChecker"), "\(warmUp)")
        let settings = try code("Sources/AllInOneIME/TextReplacementsSettings.swift")
        #expect(!settings.contains("static func prepare()"), "\(settings)")
        let sources = Self.root.appendingPathComponent("Sources/AllInOneIME")
        for file in try FileManager.default.contentsOfDirectory(atPath: sources.path) where file.hasSuffix(".swift") {
            let text = try code("Sources/AllInOneIME/" + file)
            let uses = text.components(separatedBy: "NSSpellChecker.shared").count - 1
            #expect(uses == (file == "TextReplacementsSettings.swift" ? 1 : 0), "\(file) uses the spell checker \(uses) times")
        }
    }

    /// Settings → More Settings → Input and keys → Chinese: its switch, saved as it changes, after the candidates removed;
    /// a row of its own in the search (`SettingsSpot.textReplacements`, 0.7.7: TextReplacementsSearchMacTests), the
    /// switch the place it points at; no item in the input menu.
    @Test func theSwitchIsUnderChinese() throws {
        let window = try code("Sources/AllInOneIME/SettingsWindow.swift")
        let options = try block(window, "@ViewBuilder func inputOptions(")
        let chinese = try block(options, "if language == .chinese {")
        #expect(chinese.contains("RemovedCandidatesSection(model: model)\n                TextReplacementsSection(model: model)"), "\(chinese)")
        let section = try block(try code("Sources/AllInOneIME/TextReplacementsSettings.swift"), "struct TextReplacementsSection")
        #expect(section.contains("Toggle(isOn: $model.config.textReplacements)"), "\(section)")
        #expect(section.contains(".onChange(of: model.config.textReplacements) { model.save() }"), "\(section)")
        #expect(section.contains(#"tr("显示 macOS 文本替换", "Show macOS Text Replacements")"#), "\(section)")
        #expect(section.contains(".settingsRow(.textReplacements, shown: model.spot)"), "\(section)")
        // InputMenu.swift names it once: its case of `SettingsSpot`, no item of the menu.
        let menu = try code("Sources/AllInOneIME/InputMenu.swift")
        #expect(menu.components(separatedBy: "textReplacements").count == 2, "\(menu)")
    }
}
