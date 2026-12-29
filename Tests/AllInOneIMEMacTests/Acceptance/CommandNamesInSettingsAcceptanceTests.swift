import AllInOneIMECore
import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct CommandNamesInSettingsAcceptanceTests {
    typealias Names = SettingsNames

    static let pages = ["common", "inputs", "inputs.caps", "candidates", "autocomplete", "voice", "clipboard", "ai", "ai.cli", "connection",
                        "connection.cli", "privacy", "general", "troubleshoot", "language", "words", "aiCommands",
                        "aiCommands.improve", "scripts", "scripts.all", "scripts.insert", "agent", "notes", "week", "week.empty", "updates", "advanced", "about"].map { "page." + $0 }
    static let searches = ["search.improve", "search.imessage", "search.magicKey", "search.places", "spots"]
    static let tiles = ["plugin:calculator", "plugin:define", "plugin:stock", "plugin:people", "plugin:projects", "plugin:projects.settings", "plugin:team",
                        "plugin:xe", "plugin:rates", "addon:imessage", "unloaded:broken-plugin", "builtin:improve", "builtin:translate", "builtin:question",
                        "builtin:agent", "builtin:note", "builtin:reply", "builtin:tasks", "builtin:js", "own:weekly", "own:lunch", "own:tickets",
                        "refused:0", "add"].map { "tile." + $0 }
    static let commands = ["commands.list", "commands.search"] + tiles
    static let questions = ["own", "suggestions", "refused", "plugin", "addon", "builtin", "ai"].map { "question." + $0 }
    static let places = pages + searches + commands + questions + ["editor", "editor.examples", "review"]
    static let open = ["agent", "notes", "privacy", "common", "aiCommands", "advanced", "about", "week", "commands", "scripts"]
    static let namesNoCommand = ["notes"]
    static let recorded = ["ai", "commands", "privacy", "general", "inputs", "candidates", "autocomplete", "voice", "clipboard", "language", "words", "connection",
                           "aiCommands", "agent", "notes", "scripts", "updates", "week", "advanced", "about"]

    @Test func everyPlaceOfSettingsIsRead() throws {
        let told = try Names.runs.pages.get()
        for item in [Names.chord, Names.tilde, Names.at] {
            for language in Names.languages {
                #expect(Set(Self.places).subtracting(told.places(item, language)).isEmpty, "\(item), \(language)")
                for place in Self.places { #expect(!told.texts(item, language, place).isEmpty, "\(item), \(language), \(place): no text") }
            }
        }
    }

    @Test(arguments: places)
    func withACombinationNoTextHoldsTheCharacter(_ place: String) throws {
        let told = try Names.runs.pages.get()
        for language in Names.languages {
            let wrong = told.texts(Names.chord, language, place).filter { Names.names($0, "~") || Names.names($0, "@") }
            #expect(wrong.isEmpty, "\(language): \(wrong)")
        }
    }

    @Test(arguments: places)
    func withACombinationTheTextsNameTheCommandsAloneAndTheCombinationItself(_ place: String) throws {
        let told = try Names.runs.pages.get()
        for language in Names.languages {
            let shown = told.texts(Names.chord, language, place), key = MagicChord.name(Names.optionSpace, language: language)
            let today = told.texts(Names.at, language, place)
            let expected = today.filter { Names.names($0, "@") }.map { Self.title(thatSays: $0, among: today) ?? Self.withCombination($0, language) }
            let missing = expected.filter { wanted in !shown.contains { $0 == wanted || wanted.contains(key) && $0.contains(wanted) } }
            #expect(missing.isEmpty, "\(language): \(missing)\nshown: \(shown)")
        }
    }

    @Test(arguments: places)
    func withAnotherCharacterEveryTextNamesItInsteadOfTheAtSign(_ place: String) throws {
        let told = try Names.runs.pages.get()
        for language in Names.languages {
            let today = Set(told.texts(Names.at, language, place).filter { Names.names($0, "@") }.map { Names.written($0, with: "~") })
            let shown = Set(told.texts(Names.tilde, language, place).filter { Names.names($0, "~") })
            #expect(today == shown, "\(language): \(today.symmetricDifference(shown))")
            #expect(!told.texts(Names.tilde, language, place).contains { Names.names($0, "@") }, "\(language)")
        }
    }

    static func title(thatSays name: String, among texts: [String]) -> String? {
        texts.first { title in "@" + title.lowercased() == name && texts.contains { ($0 + ", ").hasPrefix("\(title), \(name), ") } }
    }

    static func withCombination(_ text: String, _ language: String) -> String {
        let once = text.replacingOccurrences(of: "^([A-Za-z-]+)(?:, |，|\\n)@(?i:\\1)(?=$|, |，|\\n)", with: "$1", options: .regularExpression)
        return Names.withCombination(SettingsNamesExpected.aboutTheKey.reduce(once) { $0.replacingOccurrences(of: $1.0, with: $1.1) }, in: language)
    }

    @Test(arguments: SettingsNamesExpected.all)
    func theTextsAreTodaysWithTheAtSignAndFollowTheMagicKey(_ expected: SettingsNamesText) throws {
        let told = try Names.runs.pages.get()
        for language in Names.languages {
            let text = expected.text(language), alone = (language == "en" ? expected.title : nil) ?? Self.withCombination(text, language)
            for (item, wanted) in [(Names.at, text), (Names.tilde, Names.written(text, with: "~")), (Names.chord, alone)] {
                let shown = told.texts(item, language, expected.place)
                #expect(shown.contains { $0.contains(wanted) }, "\(item), \(language), wanted: \(wanted)\nshown: \(shown)")
            }
        }
    }

    @Test(arguments: open)
    func anOpenPageFollowsACombinationThatComesWithTheFile(_ page: String) throws {
        let told = try Names.runs.pages.get()
        for language in Names.languages {
            let before = told.texts(Names.chord, language, "open.\(page).before"), after = told.texts(Names.chord, language, "open.\(page).after")
            #expect(before.contains { Names.names($0, "~") } || Self.namesNoCommand.contains(page), "the premise: the page names the character first")
            let wrong = after.filter { Names.names($0, "~") }
            #expect(!after.isEmpty && wrong.isEmpty, "\(language): \(wrong)")
        }
    }

    @Test(arguments: recorded)
    func theOtherPagesFollowACombinationRecordedInTheSameWindow(_ page: String) throws {
        let told = try Names.runs.pages.get()
        for language in Names.languages {
            let texts = told.texts(Names.chord, language, "recorded.\(page)")
            let wrong = texts.filter { Names.names($0, "~") }
            #expect(!texts.isEmpty && wrong.isEmpty, "\(language): \(wrong)")
        }
    }
}

@Suite(.serialized, .removesItsScratch)
struct PluginSummaryKeptWholeAcceptanceTests {
    typealias Names = SettingsNames

    static let summaries = [
        (place: "tile.plugin:people", en: "like %define, mail help@example.com for access", zh: "和 %define 一样查，申请权限写信到 help@example.com"),
        (place: "tile.plugin:rates", en: "like %stock, questions to help@example.com", zh: "和 %stock 一样，问题写信到 help@example.com"),
    ]

    @Test(arguments: [Names.at, Names.tilde, Names.chord], [0, 1])
    func aPluginsSummaryChangesOnlyItsCommandNames(_ item: Names.Case, _ index: Int) throws {
        let told = try Names.runs.pages.get(), summary = Self.summaries[index]
        for language in Names.languages {
            let wanted = (language == "en" ? summary.en : summary.zh).replacingOccurrences(of: "%", with: item.prefix)
            let shown = told.texts(item, language, summary.place)
            #expect(shown.contains { $0.contains(wanted) }, "\(language), wanted: \(wanted)\nshown: \(shown)")
            let addresses = shown.filter { $0.contains("example.com") && $0.contains("help") }
            #expect(!addresses.isEmpty && addresses.allSatisfy { $0.contains("help@example.com") }, "\(language): \(addresses)")
        }
    }
}

@Suite(.serialized, .removesItsScratch)
struct ExtensionListNamesAcceptanceTests {
    typealias Names = SettingsNames

    static let names = ["converttimestamp", "improve", "bm", "deploy", "addr", "sign"]

    static func listed(_ item: Names.Case) throws -> [[String]] {
        try Names.runs.pages.get().list(item).map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
            .filter { $0.first != "skipped" && $0.count == 3 }
    }

    @Test(arguments: [Names.at, Names.tilde, Names.chord])
    func theNamesHaveTheCharacterOnlyWithoutACombination(_ item: Names.Case) throws {
        let listed = try Self.listed(item)
        #expect(Set(listed.map { $0[0] }) == Set(Self.names.map { item.prefix + $0 }), "\(listed)")
    }

    @Test func theNotesFollowTheMagicKeyToo() throws {
        for (item, taken, list) in [(Names.at, "@improve is a built-in command", "[not in the @ list: suggestions only]"),
                                    (Names.tilde, "~improve is a built-in command", "[not in the ~ list: suggestions only]"),
                                    (Names.chord, "[left out: improve is a built-in command", "[not in the ⌥␣ list: suggestions only]")] {
            let listed = try Self.listed(item)
            func note(_ name: String) -> String { listed.first { $0[0] == item.prefix + name }?[2] ?? "" }
            #expect(note("improve").contains(taken) && note("bm").hasSuffix(list) && note("deploy").hasSuffix("[off]"), "\(item): \(listed)")
        }
    }

    @Test func onlyTheMagicKeyDiffers() throws {
        let told = try Names.runs.pages.get()
        let today = told.list(Names.at)
        #expect(today.count >= Self.names.count)
        #expect(told.list(Names.tilde) == today.map { Names.written($0, with: "~") })
        #expect(told.list(Names.chord) == today.map { Names.withCombination($0, in: "en") })
    }
}
