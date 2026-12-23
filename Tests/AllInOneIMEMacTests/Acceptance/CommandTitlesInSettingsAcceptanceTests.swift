import Testing

@Suite(.serialized, .removesItsScratch)
struct CommandTitlesInSettingsAcceptanceTests {
    typealias Names = SettingsNames

    struct Titled: Sendable, CustomTestStringConvertible {
        var tile: String
        var en: (title: String, state: String?)
        var zh: (title: String, state: String?)
        var name: String
        var testDescription: String { tile }
    }

    static let parts = ["tile", "stage", "spoken"]
    static let characters = [Names.at, Names.tilde]
    static let theirOwnTitles = [
        Titled(tile: "own:lunch", en: ("lunch", nil), zh: ("lunch", nil), name: "lunch"),
        Titled(tile: "own:weekly", en: ("weekly", nil), zh: ("weekly", nil), name: "weekly"),
        Titled(tile: "refused:0", en: ("broken", "Not loaded"), zh: ("broken", "没有加载"), name: "broken"),
    ]
    static let suggestions = Titled(tile: "own:tickets", en: ("tickets", "Needs attention"), zh: ("tickets", "需要处理"), name: "tickets")
    static let titledOtherwise = [
        Titled(tile: "builtin:question", en: ("Ask", nil), zh: ("提问", nil), name: "question"),
        Titled(tile: "plugin:define", en: ("Dictionary", "Installed"), zh: ("查词典", "已安装"), name: "define"),
    ]

    static let titledWithACapital = [
        Titled(tile: "plugin:calculator", en: ("Calculator", "Update available"), zh: ("计算器", "有更新"), name: "calculator"),
        Titled(tile: "builtin:translate", en: ("Translate", nil), zh: ("翻译", nil), name: "translate"),
    ]
    static let looks = [("capital", ["Tasks"]), ("same", ["tasks"]), ("at", ["Tasks", "@tasks"]), ("tilde", ["Tasks", "~tasks"]),
                        ("otherLanguage", ["任务", "tasks"]), ("otherWord", ["Team tasks", "tasks"])]

    private func expect(_ command: Titled, _ part: String, name: String?, _ item: Names.Case, in languages: [String] = Names.languages,
                        sourceLocation: SourceLocation = #_sourceLocation) throws {
        let told = try Names.runs.pages.get()
        for (language, words, comma) in [("en", command.en, ", "), ("zh-Hans", command.zh, "，")] where languages.contains(language) {
            let lines = [words.title, name].compactMap { $0 }
            let wanted = part == "spoken" ? [(lines + [words.state].compactMap { $0 }).joined(separator: comma)] : lines
            let shown = told.texts(item, language, "titles.\(command.tile).\(part)")
            #expect(shown == wanted, "\(item), \(language)", sourceLocation: sourceLocation)
        }
    }

    @Test(arguments: theirOwnTitles + [suggestions], parts)
    func withACombinationACommandThatIsItsOwnTitleShowsItOnce(_ command: Titled, _ part: String) throws {
        try expect(command, part, name: nil, Names.chord)
    }

    @Test(arguments: titledWithACapital, parts)
    func withACombinationATitleThatIsTheNameWithACapitalShowsItOnce(_ command: Titled, _ part: String) throws {
        try expect(command, part, name: nil, Names.chord, in: ["en"])
        try expect(command, part, name: command.name, Names.chord, in: ["zh-Hans"])
    }

    @Test(arguments: looks, parts)
    func theNameStandsUnderTheTitleOnlyWhenItSaysMore(_ look: (name: String, lines: [String]), _ part: String) throws {
        let told = try Names.runs.pages.get()
        for (language, comma) in [("en", ", "), ("zh-Hans", "，")] {
            let shown = told.texts(Names.at, language, "looks.\(look.name).\(part)")
            #expect(shown == (part == "spoken" ? [look.lines.joined(separator: comma)] : look.lines), "\(language)")
        }
    }

    @Test(arguments: theirOwnTitles + titledWithACapital, parts)
    func withACharacterTheNameStaysUnderTheTitle(_ command: Titled, _ part: String) throws {
        for item in Self.characters { try expect(command, part, name: item.prefix + command.name, item) }
    }

    @Test(arguments: parts)
    func aSuggestionsCommandHasNoCharacterBeforeItsNameAndShowsItOnce(_ part: String) throws {
        for item in Self.characters { try expect(Self.suggestions, part, name: nil, item) }
    }

    @Test(arguments: titledOtherwise, parts)
    func aCommandWithATitleOfItsOwnKeepsItsNameToo(_ command: Titled, _ part: String) throws {
        for item in Self.characters + [Names.chord] { try expect(command, part, name: item.prefix + command.name, item) }
    }
}
