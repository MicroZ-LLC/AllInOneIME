import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

struct AWSSharedConfigTests {
    let credentials = """
        # comment
        [default]
        aws_access_key_id = AKIADEFAULT
        aws_secret_access_key = secretdefault

        [work]
        aws_access_key_id=AKIAWORK
        aws_secret_access_key=  secret/with+chars=
        aws_session_token = tok
        ; another comment
        """

    let config = """
        [default]
        region = us-east-1

        [profile work]
        region = us-west-2
        s3 =
          max_concurrent_requests = 10
        output = json

        [profile sso]
        sso_session = corp
        region = eu-west-1

        [profile role]
        role_arn = arn:aws:iam::123456789012:role/x
        source_profile = default

        [profile inline]
        aws_access_key_id = AKIAINLINE
        aws_secret_access_key = inline
        """

    @Test func resolvesNamedProfileWithRegionFromConfig() throws {
        let r = try AWSSharedConfig.resolve(profile: "work", credentialsFile: credentials, configFile: config)
        #expect(r.credentials == AWSCredentials(
            accessKeyId: "AKIAWORK", secretAccessKey: "secret/with+chars=", sessionToken: "tok"))
        #expect(r.region == "us-west-2")
    }

    @Test func resolvesDefaultProfile() throws {
        let r = try AWSSharedConfig.resolve(profile: "default", credentialsFile: credentials, configFile: config)
        #expect(r.credentials.accessKeyId == "AKIADEFAULT")
        #expect(r.credentials.sessionToken == nil)
        #expect(r.region == "us-east-1")
    }

    @Test func keysMayLiveInConfigFile() throws {
        let r = try AWSSharedConfig.resolve(profile: "inline", credentialsFile: nil, configFile: config)
        #expect(r.credentials.accessKeyId == "AKIAINLINE")
    }

    @Test func reportsMissingAndUnsupportedProfiles() {
        #expect(throws: AWSConfigError.profileNotFound("nope")) {
            try AWSSharedConfig.resolve(profile: "nope", credentialsFile: credentials, configFile: config)
        }
        #expect(throws: AWSConfigError.unsupportedProfile(profile: "sso", kind: "SSO")) {
            try AWSSharedConfig.resolve(profile: "sso", credentialsFile: credentials, configFile: config)
        }
        #expect(throws: AWSConfigError.unsupportedProfile(profile: "role", kind: "assume-role")) {
            try AWSSharedConfig.resolve(profile: "role", credentialsFile: credentials, configFile: config)
        }
        #expect(throws: AWSConfigError.missingKeys(profile: "x")) {
            try AWSSharedConfig.resolve(profile: "x", credentialsFile: "[x]\nregion = us-east-1", configFile: nil)
        }
    }

    @Test func ignoresNestedSettings() {
        let parsed = AWSSharedConfig.parseINI(config, isConfigFile: true)
        #expect(parsed["work"]?["max_concurrent_requests"] == nil)
        #expect(parsed["work"]?["output"] == "json")
    }
}

struct ConfigTests {
    func decode(_ json: String) throws -> Config {
        try JSONDecoder().decode(Config.self, from: Data(json.utf8))
    }

    @Test func missingKeysUseDefaults() throws {
        let c = try decode(#"{"awsProfile": "work"}"#)
        #expect(c.awsProfile == "work")
        #expect(c.modelId == Config.default.modelId)
        #expect(c.temperature == 0.3)
        #expect(c.region == nil)
    }

    @Test func explicitNullTemperatureDisablesIt() throws {
        #expect(try decode(#"{"temperature": null}"#).temperature == nil)
    }

    /// The most output tokens: 2000 unless set. A file's 1000 is the default before 0.6.7 (every file of then has it,
    /// the default is written too) and reads as today's; any other value is the user's and stays.
    @Test func maxTokens() throws {
        #expect(Config.default.maxTokens == 2000 && Config.fresh.maxTokens == 2000)
        #expect(try decode("{}").maxTokens == 2000)
        #expect(try decode(#"{"maxTokens": 1000}"#).maxTokens == 2000)
        #expect(try decode(#"{"maxTokens": 1500}"#).maxTokens == 1500)
        #expect(try decode(#"{"maxTokens": 4000}"#).maxTokens == 4000)
        // Written and read again: still the default.
        let text = String(decoding: try JSONEncoder().encode(Config.default), as: UTF8.self)
        #expect(text.contains(#""maxTokens":2000"#))
        #expect(try decode(text).maxTokens == 2000)
    }

    @Test func rewriteStyles() throws {
        #expect(try decode("{}").rewriteStyles == ["润色", "简洁", "正式"])
        #expect(try decode(#"{"rewriteStyles": ["简洁", "委婉"]}"#).rewriteStyles == ["简洁", "委婉"])
        #expect(try decode(#"{"rewriteStyles": []}"#).rewriteStyles.isEmpty)
        #expect(RewriteStyle.resolve(["委婉", "nope", "CONCISE", "简洁"]).map(\.name) == ["委婉", "简洁"])
    }

    @Test func inputOutputAndVoiceSettings() throws {
        let missing = try decode("{}")
        #expect(missing.outputLanguage == .english && missing.defaultInput == .chinese)
        #expect(!missing.voiceInput, "voice input is a trial, off until turned on")
        let set = try decode(#"{"outputLanguage": "zh", "defaultInput": "en", "voiceInputOn": true}"#)
        #expect(set.outputLanguage == .chinese && set.defaultInput == .english)
        #expect(set.voiceInput)
        // Every file before 0.7.7 held "voiceInput": true, the old default, while voice input was switched off: it
        // doesn't turn it on, and isn't written back.
        let old = try decode(#"{"voiceInput": true}"#)
        #expect(!old.voiceInput)
        let written = String(decoding: try JSONEncoder().encode(set), as: UTF8.self)
        #expect(written.contains(#""voiceInputOn":true"#) && !written.contains(#""voiceInput":"#))
        #expect(Language.of("我check一下") == .chinese && Language.of("check it") == .english)
    }

    @Test func aNewUserTranslatesIntoTheirSystemsOtherLanguage() {
        // The first preferred language that isn't English and can be translated into.
        #expect(OutputLanguage.preferred(from: ["en-US", "zh-Hans-CN"]) == .chinese)
        #expect(OutputLanguage.preferred(from: ["zh-Hant-TW", "en"])?.code == "zh-Hant")
        #expect(OutputLanguage.preferred(from: ["zh-HK"])?.code == "zh-Hant" && OutputLanguage.preferred(from: ["zh_CN"]) == .chinese)
        #expect(OutputLanguage.preferred(from: ["en-GB", "ja-JP", "fr-FR"])?.code == "ja")
        #expect(OutputLanguage.preferred(from: ["en-US", "en-GB"]) == nil && OutputLanguage.preferred(from: []) == nil)
        #expect(OutputLanguage.preferred(from: ["eo", "de-DE"])?.code == "de")  // Esperanto isn't offered: the next one
        // A new install: English in, the system's other language out; English out until one is added.
        let chinese = Config.fresh(preferring: ["en-US", "zh-Hans-CN"])
        #expect(chinese.inputLanguages == [.english] && chinese.outputLanguages == [.chinese] && chinese.outputLanguage == .chinese)
        let english = Config.fresh(preferring: ["en-US"])
        #expect(english.outputLanguages == [.english])
    }

    /// `Config.fresh` reads the user's languages from the platform (`Platform.userLanguages`: Windows' own list on
    /// Windows, where Foundation's says "en-001"), so the shells and the command line agree.
    @Test func aNewUsersLanguagesComeFromThePlatform() {
        struct Fixed: UserLanguages { var preferred: [String] }
        Platform.$override.withValue(Platform(userLanguages: Fixed(preferred: ["ja-JP", "en-US"]))) {
            #expect(Config.fresh.outputLanguages.map(\.code) == ["ja"])
        }
        Platform.$override.withValue(Platform(userLanguages: Fixed(preferred: ["en-US"]))) {
            #expect(Config.fresh.outputLanguages == [.english])
        }
        #expect(!Platform.current.userLanguages.preferred.isEmpty)
    }

    @Test func addedLanguages() throws {
        // A new user: English in, English out (translations added in the settings).
        #expect(Config.default.inputLanguages == [.english] && Config.default.defaultInput == .english && Config.default.outputLanguages == [.english])
        // A file from before languages could be added keeps both, as the menu and Shift had them.
        let old = try decode(#"{"outputLanguage": "zh"}"#)
        // The chosen one comes first.
        #expect(old.inputLanguages == [.chinese, .english] && old.outputLanguages == [.chinese, .english] && old.outputLanguage == .chinese)
        let englishFirst = try decode(#"{"defaultInput": "en"}"#)
        #expect(englishFirst.inputLanguages == [.english, .chinese] && englishFirst.defaultInput == .english)
        // Any output language can be added; the chosen one is always among them.
        let japanese = try decode(#"{"outputLanguage": "ja", "outputLanguages": ["en"], "inputLanguages": ["en"], "defaultInput": "zh"}"#)
        #expect(japanese.outputLanguages == [OutputLanguage("ja"), .english] && japanese.outputLanguage.code == "ja")
        // The default input is one that's on; none on means English; no duplicates.
        #expect(japanese.inputLanguages == [.english] && japanese.defaultInput == .english)
        let none = try decode(#"{"inputLanguages": [], "outputLanguages": ["fr", "fr", "en"]}"#)
        #expect(none.inputLanguages == [.english] && none.outputLanguages.map(\.code) == ["fr", "en"] && none.outputLanguage.code == "fr")
        // Reordering (dragging in the settings): the first becomes the one in use, the default input.
        var dragged = none
        dragged.setOrder([OutputLanguage.english, OutputLanguage("fr")])
        dragged.setOrder([Language.english, .chinese])
        #expect(dragged.outputLanguage == .english && dragged.outputLanguages.map(\.code) == ["en", "fr"])
        #expect(dragged.defaultInput == .english && dragged.inputLanguages == [.english, .chinese])
        // Choosing one elsewhere (the menu) moves it to the front.
        dragged.defaultInput = .chinese
        dragged.outputLanguage = OutputLanguage("fr")
        dragged.normalizeLanguages()
        #expect(dragged.inputLanguages == [.chinese, .english] && dragged.outputLanguages.map(\.code) == ["fr", "en"])
        // Written back as codes.
        let text = String(decoding: try JSONEncoder().encode(japanese), as: UTF8.self)
        #expect(text.contains(#""outputLanguages":["ja","en"]"#) && text.contains(#""inputLanguages":["en"]"#))
        // Names, prompt names and tags.
        #expect(OutputLanguage("ja").name(chinese: true) == "日语" && OutputLanguage("ja").name(chinese: false) == "Japanese")
        #expect(OutputLanguage("zh-Hant").promptName == "Traditional Chinese" && OutputLanguage("zh-Hant").tag == "ZHHANT")
        #expect(Language.chinese.matches(.chinese) && !Language.chinese.matches(OutputLanguage("zh-Hant")))
    }

    @Test func actionKey() throws {
        #expect(try decode("{}").actionKey == .enter)
        #expect(try decode(#"{"translateKey": "optionTap"}"#).actionKey == .enter)  // the old name isn't read
        #expect(try decode(#"{"actionKey": "optionSpace"}"#).actionKey == .optionSpace)
        #expect(try decode(#"{"actionKey": "space"}"#).actionKey == .space)
        // One this version can't read is the default; the rest of the file still loads (`KeyShortcutTests`).
        #expect(try decode(#"{"actionKey": "fn"}"#).actionKey == .enter)
    }

    @Test func uiLanguage() throws {
        #expect(try decode("{}").uiLanguage == nil)
        #expect(try decode(#"{"uiLanguage": null}"#).uiLanguage == nil)
        #expect(try decode(#"{"uiLanguage": "zh"}"#).uiLanguage == "zh")
        #expect(try decode(#"{"uiLanguage": "en"}"#).uiLanguage == "en")
    }

    /// The menu bar icon is on unless turned off; the key is written either way (discoverable). An old
    /// file's `floatingPanel` (the floating window is gone) is ignored.
    @Test func menuBarIcon() throws {
        #expect(Config.default.menuBarIcon && Config.fresh.menuBarIcon)
        #expect(try decode("{}").menuBarIcon)
        #expect(try !decode(#"{"menuBarIcon": false}"#).menuBarIcon)
        #expect(throws: DecodingError.self) { try decode(#"{"menuBarIcon": "yes"}"#) }
        #expect(try decode(#"{"floatingPanel": true}"#) == decode("{}"))
        var c = Config.default
        c.menuBarIcon = false
        let text = String(decoding: try JSONEncoder().encode(c), as: UTF8.self)
        #expect(text.contains(#""menuBarIcon":false"#) && !text.contains("floatingPanel"))
    }

    @Test func fileRoundTripAndMissingFile() throws {
        let dir = TestScratch.temporary("allinoneime-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("config.json")
        // No file yet: a new user, on the hosted service once it is set up (an old file without
        // `provider` stays on Bedrock: ProviderTests.configKeepsProviderSettings).
        #expect(try Config.load(from: url) == .fresh)
        #expect(Config.fresh.provider == (HostedService.isConfigured ? .hosted : .bedrock))

        var c = Config.default
        c.awsProfile = "work"
        c.temperature = nil
        c.rewriteStyles = ["口语", "正式"]
        c.setOrder([OutputLanguage.chinese, .english, OutputLanguage("ja")])
        c.setOrder([Language.english, .chinese])
        c.voiceInput = false
        c.actionKey = .optionSpace
        c.uiLanguage = "zh"
        try c.write(to: url)
        #expect(try Config.load(from: url) == c)
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("\"口语\""))  // stays readable, not \u escapes
        #expect(text.contains("\"outputLanguage\" : \"zh\""))
        #expect(text.contains("\"actionKey\" : \"optionSpace\""))

        try Data("{not json".utf8).write(to: url)
        #expect(throws: ConfigError.self) { try Config.load(from: url) }
    }

    /// A file from an older version still loads: a key that is gone (here the old switch for English
    /// drafts; its name is split so a search for removed settings finds only the cleanup in main.swift)
    /// is ignored, and saving doesn't write it back.
    @Test func removedKeysInAnOldFileAreIgnored() throws {
        let dir = TestScratch.temporary("allinoneime-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("config.json")
        let removed = "english" + "AI"
        try Data(#"{"awsProfile": "work", "\#(removed)": false, "voiceInputOn": false, "actionKey": "space"}"#.utf8).write(to: url)
        var c = try Config.load(from: url)
        #expect(c.awsProfile == "work" && !c.voiceInput && c.actionKey == .space)
        c.outputLanguage = .chinese
        c.normalizeLanguages()  // the chosen one leads the list, as when it's picked in the menu: it reads back the same
        try c.write(to: url)
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(!text.contains(removed) && text.contains("\"outputLanguage\" : \"zh\""))
        #expect(try Config.load(from: url) == c)
    }
}
