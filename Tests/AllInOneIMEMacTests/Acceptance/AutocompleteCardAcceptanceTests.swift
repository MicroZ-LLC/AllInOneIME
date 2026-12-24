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
                           ("tallest", "Amazon Bedrock", "us.anthropic.claude-haiku-5-5"),
                           ("claude", "Claude API", "claude-")]

    static func opening(_ language: String, _ name: String) -> String {
        language == "en" ? "Each pause sends the text near the caret to \(name). In chat apps it can read, such as Slack and WhatsApp, the last messages go too, other people's included."
                         : "每次停顿会把光标附近的文字发给 \(name)。在读得到消息的聊天 App（如 Slack、WhatsApp）里，最近的几条消息也一起发，包括别人发的。"
    }

    static func whole(_ language: String, _ name: String, hiding: Bool) -> String {
        opening(language, name) + (hiding ? (language == "en" ? " Hidden words are removed first." : "隐藏词会先去掉。") : "")
    }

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
    func theServiceIsNamedOnceWithoutItsModelAndTheSentenceAboutTheTextIsWhole(_ language: String, _ service: (state: String, name: String, model: String)) throws {
        let heard = try Self.texts(language, service.state, "heard"), sentence = try Self.value(language, service.state, "sentence")
        #expect(sentence.contains(service.name + " · " + service.model), "the premise: the sentence says where the text goes: \(sentence)")
        let hiding = ["hiddenWords", "tallest"].contains(service.state)
        #expect(heard.contains(Self.whole(language, service.name, hiding: hiding)), "\(heard)")
        #expect(Self.times(service.model, in: heard) == 0 && Self.times(service.name, in: heard) == 1, "\(heard)")
    }

    @Test(arguments: languages, services)
    func theTooltipSaysTheServiceWithItsModel(_ language: String, _ service: (state: String, name: String, model: String)) throws {
        let tips = try Self.texts(language, service.state, "tips"), full = service.name + " · " + service.model
        #expect(tips.contains { service.model.hasSuffix("-") ? $0.hasPrefix(full) && $0.count > full.count : $0 == full }, "\(tips)")
    }

    @Test(arguments: languages)
    func aServiceWithoutAModelStaysAsItIs(_ language: String) throws {
        let heard = try Self.texts(language, "noModel", "heard"), sentence = try Self.value(language, "noModel", "sentence")
        #expect(sentence == Self.whole(language, "Amazon Bedrock", hiding: false), "the premise: no model is named: \(sentence)")
        #expect(heard.contains(sentence) && Self.times("Amazon Bedrock", in: heard) == 1, "\(heard)")
    }

    @Test(arguments: languages)
    func theEyeSeesWhichServiceTheTextGoesToAndNotItsModel(_ language: String) throws {
        let again = try Self.looksTheSame(language, "on", "again"), other = try Self.looksTheSame(language, "on", "otherModel")
        let service = try Self.looksTheSame(language, "on", "claude")
        #expect(again, "the premise: the same card is the same picture")
        #expect(other, "the card looks different with another model of the same service")
        #expect(!service, "the card looks the same with another service")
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
        let sentence = try Self.value(words.language, state, "sentence")
        #expect(sentence.isEmpty == (state == "apple") && (sentence.isEmpty || heard.contains(sentence)), "\(state): \(heard)")
    }

    @Test(arguments: [("en", "Background Commands"), ("zh-Hans", "后台命令")], ["least", "usual", "tallest", "hiddenWords"])
    func theCardHasItsPlaceInThePanelAndNothingUnderItIsPushedOut(_ words: (language: String, under: String), _ contents: String) throws {
        let places = try Self.places(words.language, contents)
        let card = try Self.texts(words.language, ["least", "usual"].contains(contents) ? "on" : contents, "heard").map { text in
            try #require(places.first { $0.text == text }, "the panel doesn't say \(text): \(places.map(\.text))")
        }
        for (upper, lower) in zip(card, card.dropFirst()) { #expect(lower.top >= upper.bottom - 0.5, "\(upper) \(lower)") }
        let last = try #require(card.last), under = try #require(places.first { $0.text == words.under }, "\(places.map(\.text))")
        #expect(card.count > 1 && under.top >= last.bottom + 10, "the card's last text ends at \(last.bottom), the next card begins at \(under.top)")
        let heights = try Self.texts(words.language, contents, "heights").compactMap(Double.init)
        #expect(heights.count == 3 && heights[0] <= heights[2], "the panel needs, shows, can show at most: \(heights)")
        #expect(places.allSatisfy { $0.bottom <= heights[1] + 0.5 }, "\(places.filter { $0.bottom > heights[1] })")
        #expect(heights.last == 600, "the premise: the panel's cap on a screen with room: \(heights)")
        let end = try #require(places.filter { $0.top >= under.bottom - 0.5 }.map(\.bottom).max(), "nothing in the last card: \(places)")
        let cardPadding = 12.0, panelPadding = 12.0, rowHover = 2.0
        #expect(heights[1] - end >= cardPadding + panelPadding - rowHover - 0.5, "the last card's row ends at \(end), the panel at \(heights[1])")
        let scrolls = try Self.texts(words.language, contents, "scrolls").map { $0.components(separatedBy: "\u{1F}").compactMap(Double.init) }
        #expect(!scrolls.isEmpty && scrolls.allSatisfy { $0.count == 2 && $0[0] > 0 && $0[0] <= $0[1] + 0.5 },
                "what scrolls is this high, in this room: \(scrolls); the panel needs, shows, can show at most: \(heights)")
        print("PANEL \(words.language) \(contents): needs, shows, cap \(heights); last row ends \(end); scrolls \(scrolls)")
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
