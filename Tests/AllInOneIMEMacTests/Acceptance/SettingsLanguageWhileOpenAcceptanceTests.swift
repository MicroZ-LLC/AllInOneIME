import Testing

@Suite(.serialized, .removesItsScratch)
struct SettingsLanguageWhileOpenAcceptanceTests {
    typealias Names = SettingsNames

    static let ways = ["sync", "shownAgain", "page"]
    static let changes = [("en", "zh-Hans"), ("zh-Hans", "en")]
    static let pages = ["en": ["Common", "AI", "This Week", "Commands", "More Settings", "About"],
                        "zh-Hans": ["常用", "AI", "本周", "命令库", "更多设置", "关于"]]

    @Test(arguments: ways)
    func theSidebarNamesItsPagesInTheNewLanguageAtOnce(_ way: String) throws {
        let told = try Names.runs.pages.get()
        for (old, new) in Self.changes {
            let named = ["before", "after"].map { moment in
                told.texts(Names.at, old, "interface.\(way).\(moment)").map { String($0.prefix { !":：".contains($0) }) }
            }
            #expect(named[0] == Self.pages[old], "the premise: the window opened in \(old)")
            #expect(named[1] == Self.pages[new], "\(old) became \(new)")
        }
    }

    static func expectNothingOld(_ place: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let told = try Names.runs.pages.get()
        for (old, new) in changes {
            let shown = Set(told.texts(Names.at, old, "\(place).window.after")), opened = Set(told.texts(Names.at, new, "\(place).window.before"))
            #expect(!opened.isEmpty && shown == opened, "\(old) became \(new): \(shown.subtracting(opened)) instead of \(opened.subtracting(shown))",
                    sourceLocation: sourceLocation)
        }
    }

    @Test(arguments: ways.map { "interface." + $0 } + ["ai.sync", "plugins.sync", "mine.sync"])
    func nothingInTheWindowStaysInTheOldLanguage(_ place: String) throws { try Self.expectNothingOld(place) }
}
