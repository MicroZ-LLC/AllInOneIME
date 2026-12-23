import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct AutocompleteCardAcceptanceTests {
    static let told: Result<[String: String], Error> = Result {
        let child = try MagicKeyNamed.compile("AllInOneIME", harness: MagicKeyNamedHarness.shared + AutocompleteCardHarness.swift,
                                              until: "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n")
        let result = try ReviewUI076Process.run(child, try MagicKeyNamed.arguments([]), repository: MagicKeyNamed.repository, timeout: 120)
        guard result.status == 0 else {
            let said = result.output.split(separator: "\n").filter { !$0.hasPrefix("KV\t") }.suffix(20).joined(separator: "\n")
            throw MagicKeyNamed.Failure(description: "the child failed (exit \(result.status)):\n\(said)")
        }
        return ReviewUI076Process.values(result.output)
    }

    static let languages = ["en", "zh-Hans"]
    static let services = [("on", "Amazon Bedrock", "us.anthropic.claude-haiku-4-5-20251001-v1:0"),
                           ("otherModel", "Amazon Bedrock", "us.anthropic.claude-sonnet-4-5-20250929-v1:0"),
                           ("hiddenWords", "Amazon Bedrock", "us.anthropic.claude-haiku-4-5-20251001-v1:0"),
                           ("claude", "Claude API", "claude-")]

    static func value(_ language: String, _ state: String, _ part: String) throws -> String {
        try #require(try told.get()["\(language).\(state).\(part)"], "the child never told \(language).\(state).\(part)")
    }

    static func texts(_ language: String, _ state: String, _ part: String) throws -> [String] {
        try value(language, state, part).components(separatedBy: "\u{1E}")
    }

    static func places(_ language: String, _ contents: String) throws -> [(text: String, top: Double, bottom: Double)] {
        try texts(language, contents, "rows").compactMap { row in
            let parts = row.components(separatedBy: "\u{1F}")
            guard parts.count == 3, let top = Double(parts[1]), let bottom = Double(parts[2]) else { return nil }
            return (parts[0], top, bottom)
        }
    }

    static func times(_ name: String, in texts: [String]) -> Int { texts.joined(separator: "\n").components(separatedBy: name).count - 1 }

    static func looksTheSame(_ language: String, _ state: String, _ other: String) throws -> Bool {
        let picture = try value(language, state, "picture")
        return try !picture.isEmpty && picture == value(language, other, "picture")
    }

    @Test(arguments: languages, services)
    func theModelIsNamedOnceAndTheSentenceAboutTheTextIsWhole(_ language: String, _ service: (state: String, name: String, model: String)) throws {
        let heard = try Self.texts(language, service.state, "heard"), sentence = try Self.value(language, service.state, "sentence")
        #expect(sentence.contains(service.name + " · " + service.model), "the premise: the sentence says where the text goes: \(sentence)")
        #expect(heard.contains(sentence), "\(heard)")
        #expect(Self.times(service.model, in: heard) == 1 && Self.times(service.name, in: heard) == 1, "\(heard)")
    }

    @Test(arguments: languages)
    func theEyeSeesWhichModelTheTextGoesTo(_ language: String) throws {
        let again = try Self.looksTheSame(language, "on", "again"), other = try Self.looksTheSame(language, "on", "otherModel")
        #expect(again, "the premise: the same card is the same picture")
        #expect(!other, "the card looks the same with another model")
    }

    @Test(arguments: languages)
    func theEyeSeesTheEndOfTheSentence(_ language: String) throws {
        let same = try Self.looksTheSame(language, "on", "hiddenWords")
        #expect(!same, "the card looks the same when hidden words are taken out before the text goes")
    }

    @Test(arguments: [("en", "Model: Apple Intelligence on this Mac"), ("zh-Hans", "模型：本机 Apple Intelligence")], ["apple", "cloud"])
    func whatRunsOnThisMacKeepsItsModelLine(_ words: (language: String, line: String), _ state: String) throws {
        let heard = try Self.texts(words.language, state, "heard")
        #expect(heard.filter { $0 == words.line }.count == 1, "\(state): \(heard)")
    }

    @Test(arguments: [("en", "Background Commands"), ("zh-Hans", "后台命令")], ["least", "usual"])
    func theCardHasItsPlaceInThePanelAndNothingUnderItIsPushedOut(_ words: (language: String, under: String), _ contents: String) throws {
        let places = try Self.places(words.language, contents)
        let card = try Self.texts(words.language, "on", "heard").map { text in
            try #require(places.first { $0.text == text }, "the panel doesn't say \(text): \(places.map(\.text))")
        }
        for (upper, lower) in zip(card, card.dropFirst()) { #expect(lower.top >= upper.bottom - 0.5, "\(upper) \(lower)") }
        let last = try #require(card.last), under = try #require(places.first { $0.text == words.under }, "\(places.map(\.text))")
        #expect(card.count > 1 && under.top >= last.bottom + 10, "the card's last text ends at \(last.bottom), the next card begins at \(under.top)")
        let heights = try Self.texts(words.language, contents, "heights").compactMap(Double.init)
        #expect(heights.count == 3 && heights[0] <= heights[2], "the panel needs, shows, can show at most: \(heights)")
        #expect(places.allSatisfy { $0.bottom <= heights[1] + 0.5 }, "\(places.filter { $0.bottom > heights[1] })")
    }

    @Test(arguments: [("en", "On", "Off"), ("zh-Hans", "开", "关")])
    func theWordBesideTheSwitchSaysItsState(_ language: String, _ on: String, _ off: String) throws {
        for (state, word, value) in [("on", on, "1"), ("off", off, "0")] {
            let written = try Self.texts(language, state, "written").filter { ["On", "Off", "开", "关"].contains($0) }
            #expect(written == [word], "\(state)")
            #expect(try Self.texts(language, state, "switch") == [value], "\(state)")
        }
    }
}
