import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct SettingsFivePagesAcceptanceTests {
    typealias Names = SettingsNames
    typealias Ask = Settings120Child.Ask

    struct Words: Sendable {
        var english: String
        var chinese: String
        init(_ english: String, _ chinese: String) { (self.english, self.chinese) = (english, chinese) }
        func text(_ language: String) -> String { language == "en" ? english : chinese }
    }

    struct Hidden: Sendable, CustomTestStringConvertible {
        var row: String
        var page: String
        var title: Words
        var shown: Words
        var changed: Words
        var testDescription: String { row }

        init(_ row: String, _ page: String, _ title: Words, shown: Words, changed: Words? = nil) {
            (self.row, self.page, self.title, self.shown, self.changed) = (row, page, title, shown, changed ?? shown)
        }
    }

    static let hidden = [
        Hidden("actionKey", "common", Words("Action key", "执行键"),
               shown: Words("Return runs a command typed with @", "@ 命令写完按 ⏎ 执行"),
               changed: Words("Press either ⌥ and let go right away", "按一下 ⌥ 马上松开")),
        Hidden("textReplacements", "language", Words("Text Replacements", "文本替换"),
               shown: Words("Show macOS Text Replacements", "显示 macOS 文本替换")),
        Hidden("typeOut", "general", Words("Type results out", "逐字上屏"), shown: Words("Type results out", "逐字上屏")),
        Hidden("suggestionsInsert", "commands", Words("Insert", "插入"),
               shown: Words("What a suggestion row puts in", "建议的行插入什么")),
        Hidden("appInserts", "commands", Words("In these apps", "在这些 App 里"),
               shown: Words("An app here inserts its own choice", "这里的 App 用它自己的选择")),
    ]

    static let backToCommon = Words("Back to Common", "返回常用")
    static let backToCommands = Words("Back to Commands", "返回命令库")
    static let backToGeneral = Words("Back to General", "返回通用")
    static let dictionaries = Words("Dictionaries: ", "词库：")
    static let personalDictionaries = Words("Personal Dictionaries", "个人词库")
    static let removedCandidates = Words("Removed candidates", "删掉的候选词")
    static let autocomplete = Words("Autocomplete (Beta)", "续写（Beta）")
    static let installID = Words("Send an anonymous install ID with the daily update check", "每日检查更新时附带匿名安装 ID")

    static func texts(_ place: String, _ language: String) throws -> [String] {
        let texts = try Names.runs.pages.get().texts(Names.at, language, place)
        try #require(!texts.isEmpty, "\(language), \(place): no text")
        return texts
    }

    static func says(_ place: String, _ words: Words, _ language: String) throws -> Bool {
        try texts(place, language).contains { $0.contains(words.text(language)) }
    }

    @Test func theSidebarHasTheFivePagesInOrder() throws {
        let report = try Settings120Child.run([Ask(.fresh, "en", "facts"), Ask(.fresh, "en", "titles"), Ask(.fresh, "zh", "titles")])
        let sidebar = try #require(report.value("SIDEBAR")).split(separator: ",").map(String.init)
        #expect(sidebar == ["common", "ai", "commands", "privacy", "general"])
        #expect(sidebar.map { report.value("TITLE", "en", $0) } == ["Common", "AI", "Commands", "Privacy", "General"])
        #expect(sidebar.map { report.value("TITLE", "zh", $0) } == ["常用", "AI", "命令库", "隐私", "通用"])
    }

    @Test(arguments: [("language", "common"), ("words", "language"), ("aiCommands", "commands"), ("agent", "commands"),
                      ("notes", "commands"), ("week", "general")])
    func eachPageInsideAPageHasItsParentAndIsNotInTheSidebar(_ page: String, _ parent: String) throws {
        let report = try Settings120Child.run([Ask(.fresh, "en", "facts")])
        #expect(report.value("PARENT", page) == parent, "\(report)")
        #expect(report.value("SIDEBAR")?.split(separator: ",").contains(Substring(page)) == false, "\(report)")
    }

    @Test(arguments: hidden, Settings120MacTests.interfaces)
    func theSearchFindsAHiddenSettingAtItsDefault(_ hidden: Hidden, _ interface: String) throws {
        let ask = Ask(.fresh, interface, hidden.title.text(interface))
        let report = try Settings120Child.run([ask, Ask(.fresh, interface, "counts")])
        let found = try #require(report.found(ask), "\(ask) not searched: \(report)")
        #expect(found.contains(.init(hidden.row, hidden.page)), "\(ask): \(found)")
        #expect(!report.shown(.fresh).contains(hidden.row), "at its default it isn't hidden: \(report)")
    }

    @Test(arguments: hidden, Names.languages)
    func aHiddenSettingShowsOnlyOnceSearchedForOrChanged(_ hidden: Hidden, _ language: String) throws {
        #expect(!(try Self.says("hidden.\(hidden.row).default", hidden.shown, language)), "shown at its default")
        #expect(try Self.says("hidden.\(hidden.row).searched", hidden.shown, language), "not shown when the search opens it")
        #expect(try Self.says("hidden.\(hidden.row).changed", hidden.changed, language), "not shown once changed")
    }

    @Test(arguments: Names.languages)
    func chineseOpensFromCommonAndDictionariesFromChineseAndBothGoBack(_ language: String) throws {
        for place in ["walk.chinese", "walk.words.back"] {
            #expect(try Self.says(place, Self.backToCommon, language), "\(place) isn't Chinese's page")
            #expect(try Self.says(place, Self.dictionaries, language), "\(place) has no link to Dictionaries")
        }
        #expect(try Self.says("walk.words", Self.personalDictionaries, language))
        #expect(try Self.says("walk.words", Self.removedCandidates, language))
        #expect(!(try Self.says("walk.words", Self.dictionaries, language)), "Dictionaries didn't open")
        #expect(!(try Self.says("walk.words", Self.backToCommon, language)), "Dictionaries goes back to Chinese, not to Common")
        #expect(try Self.says("walk.chinese.back", Self.autocomplete, language), "back from Chinese isn't Common")
        #expect(!(try Self.says("walk.chinese.back", Self.backToCommon, language)))
    }

    @Test(arguments: Names.languages)
    func thisWeekOpensFromGeneralAndGoesBack(_ language: String) throws {
        #expect(try Self.says("walk.week", Self.backToGeneral, language))
        #expect(try Self.says("walk.week.back", Self.installID, language))
        #expect(!(try Self.says("walk.week.back", Self.backToGeneral, language)))
    }

    @Test(arguments: ["aiCommands", "agent", "notes"], Names.languages)
    func thePagesInsideCommandsGoBackToIt(_ page: String, _ language: String) throws {
        #expect(try Self.says("walk.\(page)", Self.backToCommands, language))
        let back = "walk.\(page).back"
        #expect(try Self.says(back, Words("Search commands", "搜索命令"), language))
        #expect(!(try Self.says(back, Self.backToCommands, language)))
    }

    @Test(arguments: Names.languages)
    func theSettingsThatMovedAreDrawnOnTheirNewPageOnly(_ language: String) throws {
        let moved = [
            ("page.aiCommands", "page.ai", Words("Your terms for @improve", "@improve 用的词表")),
            ("page.aiCommands", "page.ai", Words("@question with nothing after it lists your last ", "@question 后面不打字就列出最近 ")),
            ("page.general", "page.privacy", Self.installID),
            ("page.common", "page.ai", Self.autocomplete),
            ("page.common", "page.general", Words("Candidate layout", "候选排列")),
            ("page.words", "page.language", Words("UTF-8 Rime .dict.yaml", "UTF-8 Rime .dict.yaml")),
        ]
        for (new, old, words) in moved {
            #expect(try Self.says(new, words, language), "\(new) doesn't show \(words.text(language))")
            #expect(!(try Self.says(old, words, language)), "\(old) still shows \(words.text(language))")
        }
        let learning = Words("Learn English words", "学习英文词").text(language)
        #expect(!(try Self.texts("page.privacy", language).contains(learning)), "Privacy itself has the switch that belongs inside Learned…")
    }

    @Test(arguments: Names.languages)
    func noPageNamesMoreSettingsOrTheRequestField(_ language: String) throws {
        let gone = language == "en" ? ["More Settings", "Say what to change"] : ["更多设置", "想改什么，直接说"]
        for page in ["common", "ai", "commands.insert", "privacy", "general", "language", "words", "aiCommands", "agent", "notes", "week"] {
            for old in gone {
                let wrong = try Self.texts("page.\(page)", language).filter { $0.contains(old) }
                #expect(wrong.isEmpty, "\(page): \(wrong)")
            }
        }
    }

    @Test func theSearchFieldSaysThatItAlsoTakesAChange() throws {
        let field = try AuditCSource.code("Sources/AllInOneIME/SettingsSidebar.swift")
        #expect(field.contains(#"tr("搜索，或说想改什么", "Search or say a change")"#))
        #expect(!field.contains("Search settings…"))
    }
}
