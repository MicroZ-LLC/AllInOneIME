import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct CloudAutocompleteSignInAcceptanceTests {
    static let told: Result<[String: String], Error> = Result {
        let child = try MagicKeyNamed.compile("AllInOneIME", harness: MagicKeyNamedHarness.shared + CloudAutocompleteSignInHarness.swift,
                                              until: "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n")
        let result = try ReviewUI076Process.run(child, try MagicKeyNamed.arguments([]), repository: MagicKeyNamed.repository, timeout: 480)
        guard result.status == 0 else {
            let said = result.output.split(separator: "\n").filter { !$0.hasPrefix("KV\t") }.suffix(20).joined(separator: "\n")
            throw MagicKeyNamed.Failure(description: "the child failed (exit \(result.status)):\n\(said)")
        }
        return ReviewUI076Process.values(result.output)
    }

    static func value(_ key: String) throws -> String { try #require(try told.get()[key], "the child never told \(key)") }

    static func list(_ key: String) throws -> [String] { try value(key).components(separatedBy: "\u{1E}").filter { !$0.isEmpty } }

    static func saysAllOfTheSignIn(_ page: [String]) {
        for text in ["Sign in to AllInOneIME to use it", "Each pause sends the text near the caret to AllInOneIME Cloud",
                     "In chat apps it can read, such as Slack and WhatsApp, the last messages go too, other people's included",
                     "Sign in / Sign up with Email"] {
            #expect(page.contains { $0.contains(text) }, "Autocomplete's page doesn't say \(text): \(page)")
        }
    }

    static let switches = ["menuSwitch", "cardSwitch", "settingsSwitch"]
    static let ways = switches + ["menuLine", "cardButton", "settingsButton", "search"]
    static let ais = ["cli": "bedrock true", "bedrock": "bedrock false", "apple": "apple false"]
    static let starts = ["off", "cli", "bedrock", "apple", "present"]

    static func opens(_ key: String) throws {
        #expect(try value(key + ".clicked") == "true", "\(key): it can't be clicked")
        #expect(try value(key + ".opened") == "1", "\(key): sign-ins opened")
    }

    static func staysOff(_ key: String, control: Bool) throws {
        #expect(try value(key + ".shown") == "false", "\(key)")
        #expect(try value(key + ".saved").hasSuffix(" false"), "\(key): autocomplete, allowed")
        if control { #expect(try value(key + ".control").hasPrefix("false "), "\(key): the switch itself") }
    }

    @Test(arguments: ways, starts)
    func u2_aClickWhileSignedOutOpensTheSignInAndChangesNothingYet(_ way: String, _ start: String) throws {
        let key = "\(way).\(start).success"
        try Self.opens(key)
        #expect(try Self.value(key + ".during.untouched") == "true", "the settings changed before the sign-in ended")
        try Self.staysOff(key + ".during", control: Self.switches.contains(way))
    }

    @Test(arguments: ways, starts)
    func u2_theSignInItOpenedTurnsAutocompleteOnForThisMac(_ way: String, _ start: String) throws {
        let key = "\(way).\(start).success"
        try Self.opens(key)
        #expect(try Self.value(key + ".after.saved") == "true true", "autocomplete, allowed")
        #expect(try Self.value(key + ".after.shown") == "true")
        if Self.switches.contains(way) { #expect(try Self.value(key + ".after.control") == "true true", "the switch itself") }
    }

    @Test(arguments: ways)
    func u2l2_theAIForTheCommandsStaysChosen(_ way: String) throws {
        for (name, ai) in Self.ais { #expect(try Self.value("\(way).\(name).success.after.ai") == ai, "\(name)") }
        #expect(try Self.value("\(way).off.success.after.ai") == "hosted false")
    }

    @Test(arguments: ways)
    func u2_aCancelledSignInLeavesItOff(_ way: String) throws {
        let key = "\(way).off.cancelled"
        try Self.opens(key)
        #expect(try Self.value(key + ".after.untouched") == "true")
        #expect(try Self.value(key + ".after.said") == "false", "an error for a sign-in the user cancelled")
        try Self.staysOff(key + ".after", control: Self.switches.contains(way))
    }

    @Test(arguments: ["menuSwitch", "settingsSwitch"], ["browserFailed", "anotherState", "tokenRefused", "loginRefused", "notOpened"])
    func u2_aFailedSignInLeavesItOff(_ way: String, _ end: String) throws {
        let key = "\(way).off.\(end)"
        try Self.opens(key)
        #expect(try Self.value(key + ".after.untouched") == "true")
        #expect(try Self.value(key + ".after.said") == "true", "nothing says that it failed")
        let page = try Self.list(key + ".after.page"), error = try Self.value(key + ".after.error")
        #expect(!error.isEmpty && page.contains(error), "Autocomplete's page doesn't say \(error): \(page)")
        Self.saysAllOfTheSignIn(page)
        try Self.staysOff(key + ".after", control: true)
    }

    @Test(arguments: ["off", "present", "ended"])
    func u2_aSignInStartedAtTheAccountNeverTurnsItOn(_ start: String) throws {
        let key = "accountCard.\(start).success"
        try Self.opens(key)
        try Self.staysOff(key + ".after", control: false)
    }

    @Test(arguments: ["menuSwitch", "settingsSwitch"], ["cancelled", "loginRefused"])
    func u2_aSignInAtTheAccountAfterOneThatEndedAtTheSwitchDoesNotTurnItOn(_ way: String, _ end: String) throws {
        let key = "\(way).then.\(end)"
        try Self.opens(key)
        try Self.staysOff(key + ".after", control: true)
        try Self.opens(key + ".elsewhere")
        try Self.staysOff(key + ".elsewhere.after", control: false)
    }

    @Test func u2_aSettingChangedWhileTheSignInIsOpenIsKept() throws {
        #expect(try Self.value("meanwhile.kept") == "true")
        #expect(try Self.value("settingsSwitch.meanwhile.success.after.saved") == "true true")
    }

    @Test(arguments: ["on", "cli", "bedrock", "apple"])
    func u3_signingOutTurnsEverySwitchOff(_ name: String) throws {
        for place in ["menu", "card", "settings"] {
            #expect(try Self.value("signOut.\(name).before.\(place)") == "true true", "the premise: \(place)")
            #expect(try Self.value("signOut.\(name).after.\(place)") == "false true", "\(place)")
        }
        #expect(try Self.value("signOut.\(name).reason") == "true")
    }

    @Test(arguments: ["on", "cli", "bedrock", "apple"])
    func u2u3_signingInAgainAtTheAccountDoesNotTurnItOn(_ name: String) throws {
        try Self.opens("signOut.\(name).again")
        try Self.staysOff("signOut.\(name).again.after", control: false)
    }

    static let help = "What Autocomplete (Beta) does", more = "More settings for Autocomplete (Beta)"
    static let blocks: [(name: String, reason: String)] = [
        ("signedOut", "signIn"), ("offSignedOut", "signIn"), ("revoked", "signIn"), ("bedrockSignedOut", "signIn"), ("cliSignedOut", "signIn"),
        ("notAgreed", "again"), ("bedrockNotAgreed", "again"), ("usedUp", "usedUp"),
    ]

    static func onlyOpensThePage(_ key: String) throws {
        #expect(try value(key + ".used") == "true", "\(key): it can't be used")
        #expect(try value(key + ".went") == "1", "\(key): it doesn't open Autocomplete's page once")
        #expect(try value(key + ".signIns") == "0 false", "\(key): a sign-in began")
        #expect(try value(key + ".untouched") == "true", "\(key): the settings changed")
    }

    @Test(arguments: blocks)
    func withAReasonNothingOnTypingsBlockSignsInOrTurnsItOn(_ state: (name: String, reason: String)) throws {
        let key = "block.\(state.name)", buttons = [Self.more] + (state.reason == "signIn" ? ["Sign In"] : [])
        #expect(try Self.list(key + ".pressables") == (buttons + [Self.help]).sorted(), "all that can be pressed")
        #expect(try Self.value(key + ".switches") == "1")
        for button in buttons { try Self.onlyOpensThePage("\(key).press.\(button)") }
        guard state.reason != "usedUp" else { return }
        #expect(try Self.value(key + ".switch.before") == "false true")
        try Self.onlyOpensThePage(key + ".switch")
        #expect(try Self.value(key + ".switch.again") == "false true")
    }

    @Test(arguments: blocks)
    func theAutocompletePageSaysWhatTypingsBlockLeavesOut(_ state: (name: String, reason: String)) throws {
        let page = try Self.list("block.\(state.name).page")
        guard state.reason != "signIn" else { return Self.saysAllOfTheSignIn(page) }
        let reason = state.reason == "again" ? "Autocomplete now uses AllInOneIME Cloud; turn it on again" : "Today's suggestions are used up"
        for text in [reason, "Each pause sends the text near the caret to AllInOneIME Cloud"] {
            #expect(page.contains { $0.contains(text) }, "it doesn't say \(text): \(page)")
        }
    }

    @Test(arguments: ["Sign In", more])
    func onTheTypingPageTheBlocksButtonsLeadToTheAutocompletePage(_ button: String) throws {
        let key = "typing.\(button)"
        #expect(try Self.value(key + ".before") == "false", "the premise")
        #expect(try Self.value(key + ".pressed") == "true")
        #expect(try Self.value(key + ".after") == "true", "Autocomplete's page isn't there")
        #expect(try Self.value(key + ".signIns") == "0")
        #expect(try Self.value(key + ".untouched") == "true")
    }

    @Test(arguments: ["on", "bedrockOn", "cliOn", "appleOn", "usedUp"])
    func typingsBlockAlwaysTurnsItOff(_ name: String) throws {
        let key = "blockOff.\(name)"
        #expect(try Self.value(key + ".before") == "true true", "the premise")
        #expect(try Self.value(key + ".used") == "true")
        #expect(try Self.value(key + ".saved") == "false false", "autocomplete, allowed")
        #expect(try Self.value(key + ".again") == "false true")
        #expect(try Self.value(key + ".went") == "0")
        #expect(try Self.value(key + ".signIns") == "0 false")
    }

    @Test(arguments: ["on", "bedrockOn", "cliOn", "appleOn"])
    func withNothingWrongTypingsBlockTurnsItOnThere(_ name: String) throws {
        let key = "blockOn.\(name)"
        #expect(try Self.value(key + ".before") == "false true", "the premise")
        #expect(try Self.value(key + ".used") == "true")
        #expect(try Self.value(key + ".saved") == "true true", "autocomplete, allowed")
        #expect(try Self.value(key + ".again") == "true true")
        #expect(try Self.value(key + ".went") == "0")
        #expect(try Self.value(key + ".signIns") == "0 false")
    }

    @Test func u4_usedUpStaysOnAndComesBackByItself() throws {
        #expect(try Self.value("usedUp.today") == "true true")
        #expect(try Self.value("usedUp.tomorrow") == "true true true")
    }

    @Test(arguments: switches + ["search"], ["cloud", "cli", "bedrock", "apple"])
    func u5l2_signedInOneClickTurnsItOnWhateverTheAIForTheCommands(_ way: String, _ ai: String) throws {
        for (start, before) in [("again", "false true"), ("off", "false false")] {
            let key = "oneClick.\(way).\(ai).\(start)"
            #expect(try Self.value(key + ".before") == before, "off, and says to turn it on again only if it was on before")
            #expect(try Self.value(key + ".clicked") == "true")
            #expect(try Self.value(key + ".after.saved") == "true true", "autocomplete, allowed")
            #expect(try Self.value(key + ".after.shown") == "true")
            #expect(try Self.value(key + ".after.ai") == Self.ais[ai] ?? "hosted false", "the AI for the commands")
            if way != "search" { #expect(try Self.value(key + ".after.control") == "true true", "the switch itself") }
        }
        #expect(try Self.value("oneClick.opened") == "0", "a sign-in opened for someone who is signed in")
    }

    @Test(arguments: ["en", "zh-Hans"], [("signedOut", 1), ("offSignedOut", 1), ("cliSignedOut", 1), ("bedrockSignedOut", 1), ("notAgreed", 0), ("on", 0)])
    func u7_oneProblemRowAsksForTheSignIn(_ language: String, _ state: (name: String, rows: Int)) throws {
        let key = "rows.\(language).\(state.name)", words = try Self.value(key + ".words").components(separatedBy: "\u{1E}")
        #expect(try Self.value(key + ".findings") == "true", "the premise")
        #expect(try Self.value(key) == "\(state.rows)", "\(words)")
    }

    @Test(arguments: [("en", ["Now uses AllInOneIME Cloud. Each pause sends the text near the caret to AllInOneIME Cloud", "Turn On"]),
                      ("zh-Hans", ["现在用 AllInOneIME Cloud。每次停顿会把光标附近的文字发给 AllInOneIME Cloud", "打开"])])
    func u7_theRowToTurnItOnAgainSaysWhereTheTextGoesAndTurnsItOn(_ language: String, _ texts: [String]) throws {
        let words = try Self.value("rows.\(language).notAgreed.words")
        for text in texts { #expect(words.contains(text), "\(words)") }
    }

    @Test func theTestsReachNoServerAndNoBrowser() throws {
        #expect(try Self.value("wire").split(separator: " ").allSatisfy { ["/oauth2/token", "/login", "/me"].contains($0) })
    }

    @Test func u2_theMenuAndTheCardOpenTheSignInOfTheSettingsWindow() throws {
        let source = try AuditCSource.code("Sources/AllInOneIME/AutocompleteSwitch+Reason.swift")
        let show = try AuditCSource.block(source, "static func showSignIn()")
        #expect(show.contains("spot: .autocomplete") && show.contains("SettingsWindow.shared.settings.signInAtTheSwitch()"), "\(show)")
        #expect(try AuditCSource.code("Sources/AllInOneIME/AutocompleteOverlay.swift").contains("{ showSignIn() }"))
    }
}
