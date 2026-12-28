import Foundation
import Testing

struct TextReplacementsWiringTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    func code(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.range(of: "//").map { line[..<$0.lowerBound] } ?? line }
            .joined(separator: "\n")
    }

    func block(_ code: String, _ start: String) throws -> String {
        let begin = try #require(code.range(of: start), "no \(start)")
        let lineStart = code[..<begin.lowerBound].lastIndex(of: "\n").map { code.index(after: $0) } ?? code.startIndex
        let indent = String(code[lineStart..<begin.lowerBound].prefix { $0 == " " })
        let rest = code[begin.lowerBound...]
        let end = rest.range(of: "\n" + indent + "}")?.upperBound ?? rest.endIndex
        return String(rest[..<end])
    }

    @Test func theSessionReadsTheSpellCheckersList() throws {
        let services = try code("Sources/AllInOneIME/SessionServices+Mac.swift")
        #expect(services.contains("services.textReplacements = { MainActor.assumeIsolated { MacTextReplacements.read() } }"))
        let settings = try code("Sources/AllInOneIME/TextReplacementsSettings.swift")
        let read = try block(settings, "static func read()")
        #expect(read.contains("NSSpellChecker.shared.userReplacementsDictionary"), "\(read)")
        #expect(!settings.contains("log.") && !settings.contains("print("), "the list is logged")
    }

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

    @Test func theSwitchIsUnderChinese() throws {
        let language = try code("Sources/AllInOneIME/SettingsLanguage.swift")
        let options = try block(language, "@ViewBuilder func inputOptions(")
        let chinese = try block(options, "if language == .chinese {")
        #expect(chinese.contains("TextReplacementsSection(model: model)"), "\(chinese)")
        let section = try block(try code("Sources/AllInOneIME/TextReplacementsSettings.swift"), "struct TextReplacementsSection")
        #expect(section.contains("Toggle(isOn: $model.config.textReplacements)"), "\(section)")
        let window = try code("Sources/AllInOneIME/SettingsWindow.swift")
        #expect(window.contains(".onChange(of: model.config.textReplacements) { model.save() }"))
        #expect(section.contains(#"tr("显示 macOS 文本替换", "Show macOS Text Replacements")"#), "\(section)")
        #expect(section.contains(".settingsRow(.textReplacements, shown: model.spot)"), "\(section)")
        let menu = try code("Sources/AllInOneIME/InputMenu.swift")
        #expect(menu.components(separatedBy: "textReplacements").count == 2, "\(menu)")
    }
}
