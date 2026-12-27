import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct AddMenusInSettingsAcceptanceTests {
    typealias Names = SettingsNames

    struct Menu: Equatable, CustomStringConvertible {
        var name, tooltip, state, id: String
        var description: String { "\"\(name)\", tooltip \"\(tooltip)\", \(state)" }
    }

    struct Words: Sendable {
        var add, full: [String: String]
    }

    static let add = ["en": "Add…", "zh-Hans": "添加…"]
    static let inputs = Words(add: ["en": "Add an input language", "zh-Hans": "添加输入语言"],
                              full: ["en": "Up to 5 input languages", "zh-Hans": "最多 5 种输入语言"])
    static let outputs = Words(add: ["en": "Add a translation language", "zh-Hans": "添加翻译语言"],
                               full: ["en": "Up to 5 translation languages", "zh-Hans": "最多 5 种翻译语言"])

    static func menus(_ language: String, _ place: String) throws -> [Menu] {
        try Names.runs.pages.get().texts(Names.at, language, "menus.\(place)").map { line in
            let parts = line.components(separatedBy: "\u{1F}") + ["", "", "", ""]
            return Menu(name: parts[0], tooltip: parts[1], state: parts[2], id: parts[3])
        }
    }

    static func inputMenu(_ language: String, _ place: String) throws -> Menu {
        let menus = try menus(language, place), words = [inputs.add[language], inputs.full[language]]
        return try #require(menus.first { words.contains($0.name) || words.contains($0.tooltip) }, "\(language), \(place): \(menus)")
    }

    static func outputMenu(_ language: String, _ place: String) throws -> Menu {
        let menus = try menus(language, place)
        return try #require(menus.first { $0.id == "outputLanguages.add" }, "\(language), \(place): \(menus)")
    }

    @Test(arguments: Names.languages)
    func withFiveLanguagesToTranslateIntoAddIsOffAndSaysWhy(_ language: String) throws {
        let five = try Self.outputMenu(language, "into.five"), four = try Self.outputMenu(language, "into.four")
        #expect(five.state == "off" && five.tooltip == Self.outputs.full[language], "five: \(five)")
        #expect(four.state == "on" && four.tooltip != Self.outputs.full[language], "four: \(four)")
    }

    @Test(arguments: Names.languages)
    func withFiveInputLanguagesAndCodeAddIsOffAndSaysWhy(_ language: String) throws {
        let five = try Self.inputMenu(language, "five"), four = try Self.inputMenu(language, "four")
        #expect(five.state == "off" && five.tooltip == Self.inputs.full[language], "five: \(five)")
        #expect(four.state == "on" && four.tooltip == Self.inputs.add[language], "four: \(four)")
    }

    @Test(arguments: Names.languages)
    func withFiveInputLanguagesCodeCanStillBeAdded(_ language: String) throws {
        let five = try Self.inputMenu(language, "five.noCode")
        #expect(five.state == "on" && five.tooltip == Self.inputs.full[language], "\(five)")
    }

    @Test(arguments: MagicKeyRoundSevenCatalog.languages)
    func everyAddMenuHasItsOwnNameForVoiceOver(_ language: String) throws {
        let named = [("inputs", "添加输入语言", "Add an input language"), ("aiCommands", "添加翻译语言", "Add a translation language"),
                     ("aiCommands", "添加接着聊的地方", "Add a place to continue")]
        for (page, chinese, english) in named {
            let names = try Self.menus(language, page).map(\.name), wanted = try MagicKeyNamed.text(chinese, english, in: language)
            #expect(names.contains(wanted), "\(page): \(names) without \(wanted)")
        }
    }

    @Test(arguments: Names.languages)
    func nothingOnAPageOfSettingsIsOnlyCalledAdd(_ language: String) throws {
        let told = try Names.runs.pages.get()
        for item in [Names.at, Names.tilde, Names.chord] {
            let unnamed = told.places(item, language).filter { told.texts(item, language, $0).contains(Self.add[language] ?? "") }
            #expect(unnamed.isEmpty, "\(item): \(unnamed.sorted())")
        }
    }
}
