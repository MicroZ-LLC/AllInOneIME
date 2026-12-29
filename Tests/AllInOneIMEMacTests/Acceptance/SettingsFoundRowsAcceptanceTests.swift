import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct SettingsFoundRowsAcceptanceTests {
    typealias Names = SettingsNames
    typealias Words = SettingsFivePagesAcceptanceTests.Words

    struct Page: Sendable, CustomTestStringConvertible {
        var name: String
        var rows: [(spot: String, title: Words)]
        var others: [Words] = []
        var testDescription: String { name }

        var steps: [(place: String, spot: String)] {
            let spots = rows.map(\.spot)
            return (spots + spots.reversed().dropFirst()).enumerated().map { ("\($0.offset).\($0.element)", $0.element) }
        }
    }

    static let model = Words("Model", "模型"), test = Words("Test Connection", "测试连接")
    static let pages = [
        Page(name: "key", rows: [("model", model), ("apiKey", Words("API key", "API key"))], others: [test]),
        Page(name: "bedrock", rows: [("model", model), ("awsProfile", Words("AWS Profile", "AWS profile"))], others: [Words("Region", "区域"), test]),
        Page(name: "words", rows: [("personalDictionaries", Words("Personal Dictionaries", "个人词库")), ("englishWords", Words("English Words", "英文词")),
                                   ("removedCandidates", Words("Removed candidates", "删掉的候选词"))]),
        Page(name: "advanced", rows: [("rimeFolder", Words("Rime user folder", "Rime 用户目录")), ("configFile", Words("Config file", "配置文件"))],
             others: [Words("Action key", "执行键")]),
    ]

    static func list(_ place: String, _ language: String) throws -> [String] {
        let told = try Names.runs.redesign.get()
        try #require(told.places(Names.at, language).contains("ring.\(place)"), "\(language), \(place): nothing told")
        return told.texts(Names.at, language, "ring.\(place)")
    }

    static func onlyRings(_ spot: String, of page: Page, at place: String, _ language: String) throws {
        let edges = try list("\(page.name).\(place).edges", language).map(NSRectFromString), texts = try list("\(page.name).\(place).texts", language)
        guard edges.count == 2, let top = edges.first, let bottom = edges.last else {
            Issue.record("\(place): not one ring, its top and bottom lines are \(edges)")
            return
        }
        #expect(abs(top.minX - bottom.minX) <= 8 && abs(top.maxX - bottom.maxX) <= 8 && top.minY - bottom.maxY >= 10, "\(place): not one ring: \(edges)")
        for row in page.rows {
            #expect(texts.contains(row.title.text(language)) == (row.spot == spot), "\(place), \(row.title.text(language)): the ring holds \(texts)")
        }
        for other in page.others { #expect(!texts.contains(other.text(language)), "\(place): the ring holds \(texts)") }
    }

    @Test(arguments: pages, Names.languages)
    func theSearchOffersThemAndNothingIsRingedBeforeOneIsChosen(_ page: Page, _ language: String) throws {
        #expect(try Self.list("\(page.name).offered", language) == page.rows.map { _ in "true" })
        #expect(try Self.list("\(page.name).none.edges", language).isEmpty)
    }

    @Test(arguments: pages, Names.languages)
    func aResultRingsItsRowAloneAlsoAfterAnotherOnTheSamePage(_ page: Page, _ language: String) throws {
        for step in page.steps { try Self.onlyRings(step.spot, of: page, at: step.place, language) }
    }

    @Test(arguments: pages, Names.languages)
    func aResultOpensItsPageInASmallWindowWithTheRowInSight(_ page: Page, _ language: String) throws {
        for row in page.rows { try Self.onlyRings(row.spot, of: page, at: "opened.\(row.spot)", language) }
    }

    static let removable = Words("Can be removed", "可以移除"), available = Words("Available", "可以安装")
    static let commands = Page(name: "heading", rows: [("removable", removable), ("available", available)],
                               others: [Words("Built in, can't be removed", "自带，不能移除")])

    static func result(_ place: String, _ language: String) throws -> [String] {
        #expect(try list("heading.\(place).before.edges", language).isEmpty, "\(place): a ring before the result was chosen")
        let page = try Names.runs.redesign.get().texts(Names.at, language, "heading.\(place).page")
        try #require(!page.isEmpty && !page.contains { $0.hasPrefix("no button") }, "\(place): the search doesn't offer it: \(page)")
        return page
    }

    @Test(arguments: ["tall", "small"], Names.languages)
    func pluginLibraryRingsTheHeadingOfWhatCanBeInstalled(_ size: String, _ language: String) throws {
        _ = try Self.result("library.\(size)", language)
        try Self.onlyRings("available", of: Self.commands, at: "library.\(size)", language)
        try Self.onlyRings("removable", of: Self.commands, at: "library.\(size).own", language)
        try Self.onlyRings("available", of: Self.commands, at: "library.\(size).again", language)
    }

    @Test(arguments: ["tall", "small"], Names.languages)
    func myCommandsRingsTheHeadingOfWhatCanBeRemoved(_ size: String, _ language: String) throws {
        _ = try Self.result("own.\(size)", language)
        try Self.onlyRings("removable", of: Self.commands, at: "own.\(size)", language)
    }

    @Test(arguments: ["tall", "small"], Names.languages)
    func pluginLibraryRingsTheFirstHeadingWhenNothingCanBeInstalled(_ size: String, _ language: String) throws {
        let page = try Self.result("nothing.\(size)", language)
        #expect(!page.contains(Self.available.text(language)), "something can be installed: \(page)")
        try Self.onlyRings("removable", of: Self.commands, at: "nothing.\(size)", language)
    }
}
