import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct CloudAutocompletePlacesAcceptanceTests {
    static let told: Result<[String: String], Error> = Result {
        let child = try MagicKeyNamed.compile("AllInOneIME", harness: MagicKeyNamedHarness.shared + CloudAutocompletePlacesHarness.swift,
                                              until: "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n")
        let result = try ReviewUI076Process.run(child, try MagicKeyNamed.arguments([]), repository: MagicKeyNamed.repository, timeout: 120)
        guard result.status == 0 else {
            let said = result.output.split(separator: "\n").filter { !$0.hasPrefix("KV\t") }.suffix(20).joined(separator: "\n")
            throw MagicKeyNamed.Failure(description: "the child failed (exit \(result.status)):\n\(said)")
        }
        return ReviewUI076Process.values(result.output)
    }

    static func value(_ key: String) throws -> String { try #require(try told.get()[key], "the child never told \(key)") }
    static func texts(_ key: String) throws -> [String] { try value(key).components(separatedBy: "\u{1E}").filter { !$0.isEmpty } }

    static let languages = ["en", "zh-Hans"]
    static let near = ["en": "Each pause sends the text near the caret to AllInOneIME Cloud", "zh-Hans": "每次停顿会把光标附近的文字发给 AllInOneIME Cloud"]
    static let messages = ["en": "In chat apps it can read, such as Slack and WhatsApp, the last messages go too, other people's included",
                           "zh-Hans": "在读得到消息的聊天 App（如 Slack、WhatsApp）里，最近的几条消息也一起发，包括别人发的"]
    static let signIn = ["en": "Sign in to AllInOneIME to use it", "zh-Hans": "登录 AllInOneIME 后才能用"]
    static let signInFirst = ["en": "Sign in first", "zh-Hans": "要先登录"]
    static let again = ["en": "Autocomplete now uses AllInOneIME Cloud; turn it on again", "zh-Hans": "续写现在用 AllInOneIME Cloud，请重新打开"]
    static let usedUp = ["en": "Today's suggestions are used up", "zh-Hans": "今天的续写次数用完了"]
    static let blockSends = [
        "en": "Each pause sends the text near the caret, and a chat's last messages, to AllInOneIME Cloud",
        "zh-Hans": "每次停顿把光标附近的文字和聊天里最近几条消息发给 AllInOneIME Cloud",
    ]
    static let blockButton = ["en": "Sign In", "zh-Hans": "登录"]
    static let button = ["en": "Sign In…", "zh-Hans": "登录…"]
    static let settingsButton = ["en": "Sign in / Sign up with Email", "zh-Hans": "用邮箱登录 / 注册"]
    static let privacyLine = ["en": "While autocomplete is on, each pause also sends a chat app's last messages, other people's included. Turn this off to stop that.",
                              "zh-Hans": "续写打开时，每次停顿还会发送聊天 App 里最近的几条消息，包括别人发的。关掉这个开关就不发。"]
    static let title = ["en": "Autocomplete (Beta)", "zh-Hans": "续写（Beta）"]

    struct State: Sendable, CustomTestStringConvertible {
        var name: String
        var on: Bool
        var available: Bool
        var reason: [String: String]?
        var testDescription: String { name }
    }

    static let signedOut = [State(name: "signedOut", on: false, available: true, reason: signIn),
                            State(name: "offSignedOut", on: false, available: true, reason: signIn),
                            State(name: "cliSignedOut", on: false, available: true, reason: signIn),
                            State(name: "bedrockSignedOut", on: false, available: true, reason: signIn),
                            State(name: "ownSignedOut", on: false, available: true, reason: signIn),
                            State(name: "appleSignedOut", on: false, available: true, reason: signIn)]
    static let notAgreed = ["notAgreed", "cliNotAgreed", "bedrockNotAgreed", "appleNotAgreed"].map {
        State(name: $0, on: false, available: true, reason: again)
    }
    static let withAReason = signedOut + notAgreed + [State(name: "usedUp", on: true, available: true, reason: usedUp)]
    static let fine = ["on", "cliOn", "bedrockOn", "appleOn"].map { State(name: $0, on: true, available: true) }
        + [State(name: "off", on: false, available: true)]
    static let all = withAReason + fine
    static let cloudIsTheAI = ["signedOut", "offSignedOut", "notAgreed", "usedUp", "on", "off"]
    static let changeTheAI = ["en": "Change", "zh-Hans": "更换"]
    static let testConnection = ["en": ["Test Connection"], "zh-Hans": ["测试连接"]]
    static let agentsRows = ["en": ["Continue in Terminal", "How to sign in", "Not installed"], "zh-Hans": ["终端里接着聊", "怎么登录", "没装"]]
    static let signOut = ["en": "Sign Out", "zh-Hans": "退出"]

    @Test(arguments: languages, all)
    func u1u2_everySwitchShowsWhatIsTrueAndCanBeClicked(_ language: String, _ state: State) throws {
        let key = "\(language).\(state.name)", expected = "\(state.on) \(state.available)"
        #expect(try Self.value(key + ".expected") == expected, "the Core")
        #expect(try Self.value(key + ".shown") == expected, "the switch")
        #expect(try Self.value(key + ".menuSwitch") == expected, "the input menu")
        #expect(try Self.value(key + ".cardSwitch") == expected, "the menu bar card")
        #expect(try Self.value(key + ".blockSwitch") == expected, "Settings, Typing")
        #expect(try Self.value(key + ".pageSwitch") == expected, "Settings, its own page")
    }

    static func says(_ texts: [String], _ first: String, before second: String) -> Bool {
        let all = texts.joined(separator: "\n")
        guard let first = all.range(of: first), let second = all.range(of: second) else { return false }
        return first.lowerBound < second.lowerBound
    }

    @Test(arguments: languages, withAReason)
    func r3r4r6_everyPlaceSaysWhyAndThenWhereTheTextGoes(_ language: String, _ state: State) throws {
        let reason = try #require(state.reason?[language]), near = try #require(Self.near[language]), key = "\(language).\(state.name)"
        for place in ["menuLines", "card", "page"] {
            let texts = try Self.texts("\(key).\(place)")
            #expect(Self.says(texts, reason, before: near), "\(place): \(texts)")
            #expect(texts.joined(separator: "\n").components(separatedBy: reason).count == 2, "\(place) says it once: \(texts)")
        }
    }

    @Test(arguments: languages, all)
    func typingsBlockSaysWhatIsMissingOrElseWhereTheTextGoes(_ language: String, _ state: State) throws {
        let texts = try Self.texts("\(language).\(state.name).block"), block = texts.joined(separator: "\n")
        #expect(block.contains(try #require(Self.blockSends[language])) == (state.reason == nil), "\(block)")
        #expect(texts.filter { $0 == Self.blockButton[language] }.count == (state.reason == Self.signIn ? 1 : 0), "\(texts)")
        #expect(!texts.contains(try #require(Self.settingsButton[language])), "the block signs in by itself: \(texts)")
        for (reason, said) in [(Self.signIn, Self.signInFirst), (Self.again, Self.again), (Self.usedUp, Self.usedUp)] {
            #expect(block.contains(try #require(said[language])) == (reason == state.reason), "\(block)")
        }
    }

    @Test(arguments: languages)
    func typingsBlockNamesNoMessagesWhereNoneGo(_ language: String) throws {
        let block = try Self.texts("\(language).onWithoutMessages.block").joined(separator: "\n")
        #expect(block.contains(try #require(Self.near[language])), "\(block)")
        #expect(!block.contains(language == "en" ? "messages" : "消息"), "\(block)")
    }

    @Test(arguments: languages, all)
    func theAIPagesHaveNothingOfAutocomplete(_ language: String, _ state: State) throws {
        let own = try Self.texts("\(language).\(state.name).ai"), inner = try Self.texts("\(language).\(state.name).connection")
        let ai = own + inner, title = try #require(Self.title[language])
        #expect(own.contains(try #require(Self.changeTheAI[language])), "the AI in use isn't read: \(own)")
        let rows = try #require((state.name.hasPrefix("cli") ? Self.agentsRows : Self.testConnection)[language])
        #expect(inner.contains { rows.contains($0) }, "the connection of the AI in use isn't read: \(inner)")
        for text in [Self.near, Self.messages, Self.signIn, Self.again, Self.usedUp] {
            let words = try #require(text[language])
            #expect(!ai.contains { $0.contains(words) }, "AI says \(words): \(ai)")
        }
        #expect(!ai.contains(title), "AI still has the switch: \(ai)")
    }

    @Test(arguments: languages, all)
    func u7_theAIPageAsksForTheSignInOnceAndOnlyWhereCloudIsTheAI(_ language: String, _ state: State) throws {
        let ai = try Self.texts("\(language).\(state.name).ai"), button = try #require(Self.settingsButton[language])
        #expect(ai.filter { $0 == button }.count == (state.reason == Self.signIn && Self.cloudIsTheAI.contains(state.name) ? 1 : 0), "\(ai)")
    }

    @Test(arguments: languages, all)
    func l2_theSignOutStandsByTheSwitchOnlyWhereCloudIsNotTheAI(_ language: String, _ state: State) throws {
        let key = "\(language).\(state.name)", button = try #require(Self.signOut[language]), signedIn = state.reason != Self.signIn
        let (page, account) = (try Self.texts(key + ".page"), try Self.texts(key + ".connection"))
        #expect(page.filter { $0 == button }.count == (signedIn && !Self.cloudIsTheAI.contains(state.name) ? 1 : 0), "Autocomplete: \(page)")
        #expect(account.filter { $0 == button }.count == (signedIn && Self.cloudIsTheAI.contains(state.name) ? 1 : 0), "Model and Connection: \(account)")
    }

    @Test(arguments: languages, fine)
    func r7_whereNothingIsWrongEveryPlaceSaysOnlyWhereTheTextGoes(_ language: String, _ state: State) throws {
        let key = "\(language).\(state.name)", near = try #require(Self.near[language]), messages = try #require(Self.messages[language])
        for place in ["menuLines", "card", "page"] {
            let texts = try Self.texts("\(key).\(place)").joined(separator: "\n")
            #expect(texts.contains(near) && texts.contains(messages), "\(place): \(texts)")
            for reason in [Self.signIn, Self.again, Self.usedUp] { #expect(!texts.contains(try #require(reason[language])), "\(place): \(texts)") }
        }
        let card = try Self.texts(key + ".card").joined(separator: "\n")
        for hint in ["Tab takes it", "按 Tab 接受"] { #expect(!card.contains(hint), "\(card)") }
    }

    @Test(arguments: languages, all)
    func r7_noPlaceSaysThatAppleOrThisMacWritesIt(_ language: String, _ state: State) throws {
        let key = "\(language).\(state.name)"
        for place in ["menuLines", "menuTips", "card", "block", "page"] {
            let texts = try Self.value("\(key).\(place)")
            for old in ["Apple Intelligence", "free requests", "免费次数"] { #expect(!texts.contains(old), "\(place): \(texts)") }
        }
    }

    @Test(arguments: languages, all)
    func r3_theSignInIsOfferedOnlyWhereItIsNeeded(_ language: String, _ state: State) throws {
        let key = "\(language).\(state.name)", needed = state.reason == Self.signIn
        let (button, inSettings) = (try #require(Self.button[language]), try #require(Self.settingsButton[language]))
        #expect(try Self.texts(key + ".menuLines").contains("true " + button) == needed, "the input menu")
        #expect(try Self.texts(key + ".card").contains(button) == needed, "the menu bar card")
        #expect(try Self.texts(key + ".page").contains(inSettings) == needed, "Settings")
    }

    @Test(arguments: languages, all)
    func r7_theLineInPrivacyStandsOnlyWhileMessagesCanGo(_ language: String, _ state: State) throws {
        guard state.name != "usedUp" else { return }
        let line = try #require(Self.privacyLine[language])
        #expect(try Self.texts("\(language).\(state.name).privacy").contains(line) == state.on)
    }

    @Test(arguments: [("menuNotAgreed", "true true"), ("menuOff", "true true"), ("menuOn", "false false"), ("menuSignedOut", "false false"),
                      ("cardNotAgreed", "true true"), ("cardOn", "false false"), ("cardSignedOut", "false false"),
                      ("settingsNotAgreed", "true true"), ("settingsOff", "true true"),
                      ("aiChangedCloudAgreed", "true true"), ("aiChangedBedrockAgreed", "true true"), ("aiChangedCLIAgreed", "true true"),
                      ("aiChangedCloudNotAgreed", "true false"), ("aiChangedBedrockNotAgreed", "true false"), ("aiChangedCLINotAgreed", "true false")])
    func r4l3_everySwitchGivesTheConsentAndTakesItBackAndAnotherAIDoesNeither(_ way: String, _ after: String) throws {
        #expect(try Self.value("consent." + way) == after, "autocomplete, allowed")
    }

    @Test func r4_theAppTellsTheCoreWhichMacThisIs() throws {
        #expect(try Self.value("machine") == "true")
    }

    @Test func r4_noPlaceOfTheAppSetsTheSwitchPastTheConsent() throws {
        let folder = AuditCSource.root.appendingPathComponent("Sources/AllInOneIME")
        for file in try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
        where file.hasSuffix(".swift") && !file.contains("SelfTest") && file != "main.swift" {
            let code = try AuditCSource.code("Sources/AllInOneIME/\(file)")
            #expect(code.range(of: #"(config|\$0|settings)\.autocomplete = "#, options: .regularExpression) == nil, "\(file)")
        }
    }

    @Test func r7_settingsSearchFindsTheSwitchByTheServiceAndTheSignIn() throws {
        let search = try String(contentsOf: AuditCSource.root.appendingPathComponent("Sources/AllInOneIME/SettingsSearch.swift"), encoding: .utf8)
        let line = try #require(search.components(separatedBy: "\n").first { $0.contains("case .autocomplete: return \"autocomplete ") })
        for word in ["cloud", "sign in", "云", "登录"] { #expect(line.contains(word), "\(word): \(line)") }
    }
}
