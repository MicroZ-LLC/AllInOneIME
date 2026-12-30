import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct SettingsRedesignAcceptanceTests {
    typealias Names = SettingsNames
    typealias Words = SettingsFivePagesAcceptanceTests.Words

    static func list(_ place: String, _ language: String) throws -> [String] {
        try Names.runs.redesign.get().texts(Names.at, language, place)
    }

    static func texts(_ place: String, _ language: String) throws -> [String] {
        let texts = try list(place, language)
        try #require(!texts.isEmpty, "\(language), \(place): nothing told")
        return texts
    }

    static func draws(_ place: String, _ words: Words, _ language: String) throws -> Bool {
        try texts("drawn.\(place)", language).contains { $0.contains(words.text(language)) }
    }

    static func fields(_ line: String) -> [String] {
        line.split(separator: "\u{1F}", omittingEmptySubsequences: false).map(String.init)
    }

    static func helps(_ page: String, _ language: String) throws -> [(name: String, sentence: String)] {
        try list("helps.\(page)", language).map(fields).filter { $0.count == 2 }.map { ($0[0], $0[1]) }
    }

    static func help(_ title: Words, _ language: String) -> String {
        language == "en" ? "What \(title.english) does" : "\(title.chinese)是做什么的"
    }

    static let magicKey = Words("Magic key", "魔法键"), autocomplete = Words("Autocomplete (Beta)", "续写（Beta）")
    static let voice = Words("Voice typing", "语音输入"), clipboard = Words("Clipboard history", "剪贴板历史")
    static let layout = Words("Candidate layout", "候选排列")
    static let hideSensitive = Words("Hide sensitive information before sending", "发送前隐藏敏感信息")
    static let translate = Words("Translate as You Type (hold Shift 2 seconds)", "边打边译（长按 Shift 2 秒）")
    static let modelAndConnection = Words("Model and Connection", "模型和连接")

    static func more(_ title: Words) -> Words { Words("More settings for \(title.english)", "\(title.chinese)的更多设置") }

    static func readingOrder(_ language: String, of starts: [String]) throws -> [String] {
        struct Button { var x: Int, y: Int, start: Int }
        let found = Set(try texts("typing.buttons", language)).map(fields).compactMap { parts -> Button? in
            guard parts.count == 3, let x = Int(parts[0]), let y = Int(parts[1]),
                  let start = starts.firstIndex(where: { parts[2].hasPrefix($0) }) else { return nil }
            return Button(x: x, y: y, start: start)
        }.sorted { $0.y > $1.y }
        var rows: [[Button]] = []
        for button in found {
            if let first = rows.last?.first, first.y - button.y < 70 { rows[rows.count - 1].append(button) } else { rows.append([button]) }
        }
        return rows.flatMap { row in row.sorted { $0.x < $1.x } }.map { starts[$0.start] }
    }

    @Test(arguments: Names.languages)
    func theFirstPageIsTheMagicKeyThenSixBlocksInOrder(_ language: String) throws {
        let colon = language == "en" ? ": " : "："
        let blocks = [Words("Input languages", "输入语言").text(language) + colon, Words("Chinese", "中文").text(language) + colon]
            + [Self.layout, Self.autocomplete, Self.voice, Self.clipboard].map { Self.more($0).text(language) }
        let wanted = [Self.help(Self.magicKey, language)] + blocks, buttons = try Self.texts("typing.buttons", language)
        #expect(try Self.readingOrder(language, of: wanted) == wanted, "\(buttons)")
        let others = buttons.map { Self.fields($0).last ?? "" }.filter { name in
            (language == "en" ? name.hasPrefix("More settings for ") : name.hasSuffix("的更多设置")) && !blocks.contains(name)
        }
        #expect(others.isEmpty, "more than six blocks: \(others)")
    }

    @Test(arguments: Names.languages)
    func theChineseBlockSaysItsSchemeAndItsCharacters(_ language: String) throws {
        let start = Words("Chinese: ", "中文：").text(language)
        let block = try #require(try Self.texts("drawn.typing", language).first { $0.hasPrefix(start) }, "no block for Chinese")
        #expect(block.contains(Words("Full pinyin", "全拼").text(language)) && block.contains(Words("Simplified", "简体").text(language)), "\(block)")
    }

    @Test(arguments: Names.languages)
    func whatBelongsToOtherPagesIsNotOnTheFirst(_ language: String) throws {
        for words in [Words("Translate to", "翻译成"), Words("Action key", "执行键"), Words("Text Replacements", "文本替换"),
                      Words("Software Update", "软件更新"), Words("Checked daily", "每天检查"), Words("so the magic key doesn't work", "魔法键现在不能用")] {
            #expect(!(try Self.draws("typing", words, language)), "the first page has \(words.text(language))")
        }
    }

    @Test(arguments: Names.languages)
    func theFeaturesHaveTheirHelpButtonsWithASentenceAsTheHint(_ language: String) throws {
        for (page, titles) in [("common", [Self.magicKey, Self.autocomplete, Self.voice, Self.clipboard]), ("autocomplete", [Self.autocomplete]),
                               ("voice", [Self.voice]), ("clipboard", [Self.clipboard]), ("candidates", [Self.layout]),
                               ("inputs", [Self.translate]), ("privacy", [Self.hideSensitive]), ("advanced", [Words("Type results out", "逐字上屏")]),
                               ("aiCommands", [Words("Remember recent questions", "记住最近的问题")])] {
            let helps = try Self.helps(page, language)
            for title in titles {
                let name = Self.help(title, language)
                let sentences = helps.filter { $0.name == name }.map { $0.sentence }
                #expect(!sentences.isEmpty && sentences.allSatisfy { $0.count >= 5 }, "\(page): \(name) has \(sentences); the page's help: \(helps.map { $0.name })")
            }
        }
    }

    @Test(arguments: Names.languages)
    func noPageShowsTheSentenceThatIsBehindItsHelpButton(_ language: String) throws {
        for page in SettingsFivePagesAcceptanceTests.titles.keys.sorted() + SettingsFivePagesAcceptanceTests.inner.map({ $0.page }) {
            let drawn = try Self.texts("drawn.\(page)", language)
            for help in try Self.helps(page, language) where help.sentence.count >= 5 {
                let shown = drawn.filter { $0.contains(help.sentence) || ($0.count >= (language == "en" ? 30 : 12) && help.sentence.contains($0)) }
                #expect(shown.isEmpty, "\(page) shows what is behind \(help.name): \(shown)")
            }
        }
    }

    @Test(arguments: Names.languages)
    func pressingAHelpButtonLeavesTheSettingsAlone(_ language: String) throws {
        let told = try Names.runs.redesign.get().values
        for title in [Self.magicKey, Self.autocomplete, Self.voice, Self.clipboard] {
            #expect(told["press.\(language).\(Self.help(title, language))"] == "true", "\(title.text(language)): not pressed, or a setting changed")
        }
    }

    @Test(arguments: ["magicKey", "autocomplete", "voiceInput", "clipboardHistory", "hideSensitive", "translateAsYouType", "keyHints"], Names.languages)
    func pressingAHelpButtonOpensItsPopover(_ spot: String, _ language: String) throws {
        #expect(try Self.texts("bubble.\(spot).opens", language) == ["true", "true"], "closed before, open after")
        #expect(try Self.texts("drawn.bubble.\(spot)", language).contains { $0.count >= 5 }, "the popover has no sentence")
    }

    @Test(arguments: Names.languages)
    func sixFeaturesPlayADemo(_ language: String) throws {
        let demos = try Self.texts("demos", language)
        let wanted: Set = ["magicKey", "autocomplete", "voiceInput", "clipboardHistory", "hideSensitive", "translateAsYouType"]
        #expect(Set(demos) == wanted && demos.count == 6, "\(demos)")
    }

    @Test(arguments: Names.languages)
    func thePrivacyPromisesStayInSight(_ language: String) throws {
        #expect(try Self.draws("typing.off", Words("Kept on this Mac only", "只存在这台 Mac 上"), language))
        let supported = try Self.texts("typing.off.facts", language)[0] == "true"
        let voice = supported ? Words("Recognized on this Mac, never uploaded", "在这台 Mac 上识别，不上传") : Words("Needs macOS 26", "需要 macOS 26")
        #expect(try Self.draws("typing.off", voice, language))
        #expect(try Self.draws("privacy", Words("send text as typed", "照原样发送文字"), language))
        for part in [Words("After @", "打 @ 以后"), Words("sent to the AI when a request needs it", "需要时随请求发给 AI")] {
            #expect(try Self.draws("privacy", part, language), "\(part.text(language))")
        }
    }

    @Test(arguments: Names.languages)
    func theUpdateRowSaysThatTheInstallIDGoesAlongOnlyWhileBothAreOn(_ language: String) throws {
        let both = Words("Checked daily, with an anonymous install ID", "每天检查，附匿名安装 ID"), daily = Words("Checked daily", "每天检查")
        #expect(try Self.draws("general.both", both, language))
        #expect(try Self.draws("general.noID", daily, language))
        #expect(!(try Self.draws("general.noID", both, language)))
        #expect(!(try Self.draws("general.off", daily, language)))
    }

    @Test(arguments: Names.languages)
    func voiceTypingShowsOnlyItsNextMissingStep(_ language: String) throws {
        let facts = try Self.texts("typing.on.facts", language).map { $0 == "true" }
        try #require(facts.count == 4)
        let (supported, missing, allowed) = (facts[0], facts[1], facts[2])
        let drawn = try Self.texts("drawn.typing.on", language)
        let download = drawn.contains(Words("Download", "下载").text(language)), allow = drawn.contains(Words("Allow", "允许").text(language))
        #expect(download == (supported && missing), "Download is \(download ? "" : "not ")shown: \(facts)")
        #expect(allow == (supported && !missing && !allowed), "Allow is \(allow ? "" : "not ")shown: \(facts)")
        let off = try Self.texts("drawn.typing.off", language)
        #expect(!off.contains(Words("Download", "下载").text(language)) && !off.contains(Words("Allow", "允许").text(language)), "steps for a feature that is off")
    }

    @Test(arguments: Names.languages)
    func theClipboardBlockSaysThatPastingIsNotAllowedOnlyWhileItIsNot(_ language: String) throws {
        let facts = try Self.texts("typing.on.facts", language), allowed = facts.last == "true"
        let missing = Words("pasting isn't allowed yet", "还没允许粘贴")
        #expect(try Self.draws("typing.on", missing, language) == !allowed)
        #expect(!(try Self.draws("typing.off", missing, language)))
    }

    @Test(arguments: Names.languages)
    func theAIPageHasTheConnectionOnlyWhileTheAIInUseHasAProblem(_ language: String) throws {
        let change = Words("Change the AI", "更换 AI"), signIn = Words("How to sign in", "怎么登录"), session = Words("Continue in Terminal", "终端里接着聊")
        for state in ["ready", "signedOut"] { #expect(try Self.draws("ai.\(state)", change, language), "\(state): no Change") }
        #expect(try Self.draws("ai.ready", Self.modelAndConnection, language))
        #expect(!(try Self.draws("ai.ready", session, language)), "the connection is on the AI page without a problem")
        #expect(try Self.draws("connection.ready", session, language))
        #expect(try Self.draws("ai.signedOut", signIn, language), "the problem can't be fixed on the AI page")
        #expect(try Self.draws("connection.signedOut", signIn, language))
    }

    static let removable = Words("Can be removed", "可以移除"), fixed = Words("Built in, can't be removed", "自带，不能移除")
    static let available = Words("Available", "可以安装")

    @Test(arguments: Names.languages)
    func commandsAreOneListOfWhatCanBeRemovedWhatCantAndWhatIsAvailableWithoutTabs(_ language: String) throws {
        let told = try Names.runs.redesign.get().values
        #expect(told["tabs.\(language)"] == "0", "tabs: \(told["tabs.\(language)"] ?? "not told")")
        let headings = [Self.removable, Self.fixed, Self.available].map { $0.text(language) }
        for place in ["shelf", "shelf.installed"] {
            let shown = try (0..<headings.count).map { try Self.texts("\(place).\($0)", language).first ?? "" }
            #expect(shown == headings, "\(place)")
            let fourth = try Self.list("\(place).\(headings.count)", language)
            #expect(fourth.isEmpty, "\(place): a fourth heading: \(fourth)")
        }
        let drawn = try Self.texts("drawn.commands", language)
        for heading in headings { #expect(drawn.contains(heading), "\(heading) isn't drawn") }
        #expect(!drawn.contains(Words("Yours", "已有").text(language)), "the old heading is still drawn")
    }

    @Test(arguments: ["shelf", "shelf.installed"], Names.languages)
    func whatCanBeRemovedIsTranslateAndImproveYourOwnWhatIsInstalledThenAdd(_ place: String, _ language: String) throws {
        let removable = try Self.texts("\(place).0", language).dropFirst(), others = try [1, 2].flatMap { try Self.texts("\(place).\($0)", language) }
        let kinds = removable.map { $0.components(separatedBy: ":")[0] }
        let places = kinds.map { ["builtin": 0, "own": 1, "refused": 1, "add": 3][$0] ?? 2 }
        #expect(places == places.sorted(), "not translate and improve, your own, what is installed, add: \(removable)")
        #expect(Set(places) == [0, 1, 2, 3] && kinds.filter { $0 == "add" }.count == 1 && kinds.last == "add", "\(removable)")
        #expect(removable.filter { $0.hasPrefix("builtin:") }.sorted() == ["builtin:improve", "builtin:translate"], "\(removable)")
        for tile in ["own:lunch", "own:weekly", "own:tickets", "refused:0", "plugin:calculator", "plugin:define", "plugin:team", "unloaded:broken-plugin"] {
            #expect(removable.contains(tile), "\(tile) isn't in \(removable)")
        }
        #expect(removable.contains("addon:imessage") == (place == "shelf.installed"), "\(removable)")
        #expect(Set(removable).isDisjoint(with: others), "also under another heading: \(Set(removable).intersection(others))")
    }

    @Test(arguments: ["shelf", "shelf.installed"], Names.languages)
    func whatCantBeRemovedIsEveryOtherBuiltInCommandAndNothingElse(_ place: String, _ language: String) throws {
        let fixed = try Self.texts("\(place).1", language).dropFirst()
        let wanted = try Self.texts("shelf.builtins", language).filter { !["builtin:translate", "builtin:improve"].contains($0) }
        #expect(!wanted.isEmpty && fixed.sorted() == wanted.sorted(), "\(fixed)")
    }

    @Test(arguments: ["shelf", "shelf.installed"], Names.languages)
    func whatIsAvailableIsWhatIsNotInstalled(_ place: String, _ language: String) throws {
        let available = try Self.texts("\(place).2", language).dropFirst()
        #expect(available.contains("plugin:rates") && available.contains("plugin:xe") && !available.contains("plugin:calculator"), "\(available)")
        #expect(available.contains("addon:imessage") == (place == "shelf"), "\(available)")
        #expect(available.allSatisfy { $0.hasPrefix("plugin:") || $0.hasPrefix("addon:") }, "\(available)")
    }

    @Test(arguments: ["shelf", "installed"], Names.languages)
    func onlyATileThatCanBeRemovedOffersItAndAlwaysWithAQuestion(_ place: String, _ language: String) throws {
        let remove = Words("Remove…", "移除…").text(language)
        for heading in 0...2 {
            for tile in try Self.texts("offers.\(place).\(heading)", language).map(Self.fields) {
                let wanted = heading > 0 || tile[0] == "add" ? [] : [remove]
                #expect(Array(tile.dropFirst()) == wanted, "\(tile[0]) offers \(tile.dropFirst())")
            }
        }
    }

    static let presets: [(id: String, name: String)] = [("builtin:translate", "@translate"), ("builtin:improve", "@improve")]
    static let asking: [(id: String, name: String)] = presets + [
        ("own:weekly", "@weekly"), ("refused:0", "@broken"), ("plugin:define", "@define"), ("addon:imessage", "@imessage"),
        ("unloaded:broken-plugin", "broken-plugin"),
    ]

    @Test(arguments: asking, Names.languages)
    func pressingATileOnlyChoosesIt(_ tile: (id: String, name: String), _ language: String) throws {
        #expect(try Self.texts("pressed.\(tile.id)", language) == ["true", "false", "false"], "\(tile.id): chosen, asked, removed")
    }

    @Test(arguments: asking, Names.languages)
    func everyTileAsksBeforeItGoes(_ tile: (id: String, name: String), _ language: String) throws {
        let question = try Self.texts("asks.\(tile.id)", language)
        #expect(question.contains { $0.contains(tile.name) } && question.contains(Words("Remove", "移除").text(language)), "\(tile.id): \(question)")
        #expect(try Self.texts("asks.\(tile.id).gone", language) == ["false", "false"], "\(tile.id) went while it asked, or without a yes")
    }

    @Test(arguments: presets, Names.languages)
    func theQuestionOfTranslateAndImproveSaysThatTheyCanBeAddedBack(_ tile: (id: String, name: String), _ language: String) throws {
        for place in ["asks", "asks.top"] {
            let question = try Self.texts("\(place).\(tile.id)", language), back = Words("back", "加回来").text(language)
            #expect(question.contains { $0.contains(tile.name) && $0.contains(back) }, "\(place): \(question)")
        }
    }

    @Test(arguments: presets, Names.languages)
    func theButtonAtTheTopAsksForTranslateAndImproveToo(_ tile: (id: String, name: String), _ language: String) throws {
        #expect(try Self.texts("asks.top.\(tile.id)", language).contains(Words("Remove", "移除").text(language)))
        #expect(try Self.texts("asks.top.\(tile.id).gone", language) == ["false", "false"], "\(tile.id) went while it asked, or without a yes")
    }

    @Test(arguments: ["builtin:translate", "builtin:improve", "own:weekly", "refused:0", "addon:imessage"], Names.languages)
    func onceConfirmedItGoes(_ tile: String, _ language: String) throws {
        let question = try Self.texts("confirmed.\(tile)", language)
        #expect(try Self.texts("confirmed.\(tile).gone", language) == ["true"], "\(tile) is still there after: \(question)")
    }

    @Test(arguments: presets, Names.languages)
    func removedTranslateAndImproveStayInTheirPlaceOfferNothingAndComeBackFromTheTop(_ tile: (id: String, name: String), _ language: String) throws {
        let removable = try Self.texts("shelf.removed.0", language)
        #expect(removable.first == Self.removable.text(language) && removable.contains(tile.id), "\(removable)")
        let offers = try Self.texts("offers.removed.0", language).map(Self.fields).filter { $0[0] == tile.id }
        #expect(offers == [[tile.id]], "\(offers)")
        #expect(try Self.texts("addedBack.\(tile.id)", language) == ["true", "false"], "Add Back at the top, still removed")
    }

    @Test(arguments: presets, Names.languages)
    func removeInTheOpenEditorAsksTheSameQuestionAndCancelLeavesTheCommand(_ tile: (id: String, name: String), _ language: String) throws {
        let question = try Self.texts("editor.\(tile.id).cancelled", language), same = try Self.texts("asks.\(tile.id)", language)
        #expect(question == same, "the editor: \(question), the tile: \(same)")
        let steps = try Self.texts("editor.\(tile.id).cancelled.steps", language)
        #expect(steps == ["false", "false", "true", "false"], "removed by the click, removed while it asks, Cancel pressed, removed after: \(steps)")
    }

    @Test(arguments: presets, Names.languages)
    func removeInTheOpenEditorRemovesOnceConfirmed(_ tile: (id: String, name: String), _ language: String) throws {
        let steps = try Self.texts("editor.\(tile.id).confirmed.steps", language)
        #expect(steps == ["false", "false", "true", "true"], "removed by the click, removed while it asks, Remove pressed, removed after: \(steps)")
    }

    @Test(arguments: ["plugin:calculator", "plugin:rates", "unloaded:broken-plugin", "none"], Names.languages)
    func onlyTheTileOfThePluginBeingInstalledOffersNoRemoval(_ busy: String, _ language: String) throws {
        let remove = Words("Remove…", "移除…").text(language), name = busy.components(separatedBy: ":").last ?? busy
        let sections = try (0...2).map { try Self.texts("offers.installing.\(name).\($0)", language).map(Self.fields) }
        #expect(busy == "none" || sections.joined().contains { $0[0] == busy }, "\(busy) has no tile")
        for (heading, tiles) in sections.enumerated() {
            for tile in tiles {
                let wanted = heading > 0 || tile[0] == "add" || tile[0] == busy ? [] : [remove]
                #expect(Array(tile.dropFirst()) == wanted, "\(tile[0]) offers \(tile.dropFirst())")
            }
        }
    }

    @Test(arguments: ["calculator", "rates", "broken-plugin", "none"], Names.languages)
    func onlyThePluginBeingUpdatedHasItsRemoveButtonDisabled(_ busy: String, _ language: String) throws {
        for plugin in ["calculator", "define"] {
            let enabled = try Self.texts("installing.\(busy).top.\(plugin)", language)
            #expect(enabled == ["\(plugin != busy)"], "\(plugin)'s Remove… is enabled: \(enabled)")
        }
    }

    @Test(arguments: Names.languages)
    func theSearchOfCommandsCoversEveryKindAndScriptsToo(_ language: String) throws {
        for (query, tile) in [("translate", "builtin:translate"), ("lunch", "own:lunch"), ("calculator", "plugin:calculator"), ("rates", "plugin:rates")] {
            let found = try Self.list("shelf.found.\(query)", language)
            #expect(found.contains(tile), "\(query): \(found)")
        }
        #expect(try Self.draws("commands.scripts", Words("My bookmarks", "My bookmarks"), language), "the search doesn't find a script")
    }

    @Test(arguments: Names.languages)
    func generalHasReportAnIssueAndCheckAndTheLinksOfTheVersionAreOnAbout(_ language: String) throws {
        for words in [Words("Something wrong?", "哪里不对？"), Words("Report an Issue", "报告问题")] {
            #expect(try Self.draws("general", words, language), "\(words.text(language))")
        }
        #expect(try Self.texts("drawn.general", language).contains(Words("Check", "检查").text(language)))
        for words in [Words("Website", "网站"), Words("Documentation", "使用说明"), Words("Changelog", "更新日志"), Words("Source code", "源代码")] {
            #expect(try Self.draws("about", words, language), "\(words.text(language)) isn't on Version")
            #expect(!(try Self.draws("general", words, language)), "\(words.text(language)) is still on General")
        }
    }

    static let links: [(from: String, opens: String, shows: Words)] = [
        ("Typing", "Input languages", Words("Switch input language", "切换输入语言")), ("Typing", "Candidate layout", Words("Show key hints", "显示按键提示")),
        ("Typing", "Autocomplete (Beta)", autocomplete), ("Typing", "Voice typing", voice), ("Typing", "Clipboard history", clipboard),
        ("AI", "Model and Connection", Words("Start Over", "重新开始")), ("Commands", "Scripts, Sources and Suggestions", Words("Extension sources", "扩展来源")),
        ("General", "Software Update", Words("anonymous install ID", "匿名安装 ID")), ("General", "This Week", Words("This Week", "本周")),
        ("General", "Advanced", Words("Action key", "执行键")), ("General", "Version", Words("Source code", "源代码")),
    ]

    @Test(arguments: links, Names.languages)
    func everyLinkOpensItsPage(_ link: (from: String, opens: String, shows: Words), _ language: String) throws {
        let titles = SettingsFivePagesAcceptanceTests.titles.values
        let parent = try #require(titles.first { $0.english == link.from }), texts = try Self.texts("link.\(link.opens)", language)
        #expect(texts.contains { $0.contains(Words("Back to " + parent.english, "返回" + parent.chinese).text(language)) }, "\(link.opens) didn't open")
        #expect(texts.contains { $0.contains(link.shows.text(language)) }, "\(link.opens) has no \(link.shows.text(language))")
    }
}
