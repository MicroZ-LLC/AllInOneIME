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
}
