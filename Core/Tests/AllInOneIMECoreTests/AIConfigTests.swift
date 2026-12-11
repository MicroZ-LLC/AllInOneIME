import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// Settings → Assistant's requests (`AIConfig`): the answer read strictly, each change checked as Settings checks it and
/// shown old → new, refused parts with their reason, apply and undo through the config file, the prompt (its own, the
/// others unchanged), the on-device model first, and keys never going out.
struct AIConfigTests {
    var config: Config {
        var config = Config.default
        config.setOrder([OutputLanguage.english, OutputLanguage("ja"), .chinese])
        config.setOrder([Language.chinese, .english])
        config.redaction.customWords = ["Falcon"]
        return config
    }

    let apps = AIConfig.AppCatalog(apps: [
        .init(bundleID: "com.tencent.xinWeChat", names: ["WeChat", "微信"]),
        .init(bundleID: "com.apple.mail", names: ["Mail", "邮件"]),
        .init(bundleID: "com.microsoft.Word", names: ["Microsoft Word"]),
        .init(bundleID: "com.example.notes", names: ["Notes Pro"]),
        .init(bundleID: "com.apple.Notes", names: ["Notes", "备忘录"]),
        .init(bundleID: "com.other.Notes", names: ["Notes"]),
    ])

    func env(chinese: Bool = false, packs: Set<Language> = [.chinese], keys: Set<Provider> = []) -> AIConfig.Environment {
        AIConfig.Environment(packInstalled: { packs.contains($0) }, apps: apps, awsProfiles: { ["default", "work"] },
                             knownModels: { $0 == .anthropic ? ["claude-haiku-5-5", "claude-sonnet-5-5"] : $0 == .bedrock ? ["us.anthropic.claude-haiku-4-5-20251001-v1:0"] : [] },
                             offeredProviders: [.bedrock, .anthropic, .gemini, .openai], hasKey: { keys.contains($0) }, chinese: chinese)
    }

    func preview(_ json: String, _ config: Config? = nil, env: AIConfig.Environment? = nil) throws -> Result<AIConfig.Preview, AIConfig.Failure> {
        AIConfig.preview(try AIConfig.parse(json), config: config ?? self.config, environment: env ?? self.env())
    }

    /// Every row, refused ones too (a preview of refused rows only is no preview: one line).
    func rows(_ json: String, _ config: Config? = nil, env: AIConfig.Environment? = nil) throws -> [AIConfig.Row] {
        AIConfig.check(try AIConfig.parse(json), config: config ?? self.config, environment: env ?? self.env()).rows
    }

    // MARK: - Reading the answer

    @Test func theAnswerIsReadStrictly() throws {
        let proposal = try AIConfig.parse(#"{"changes": [{"key": "candidateLayout", "value": "vertical"}], "note": "ok"}"#)
        #expect(proposal == AIConfig.Proposal(changes: [.init(key: .setting(.candidateLayout), value: .string("vertical"))], note: "ok"))
        // A code fence around it is fine; nothing else is.
        #expect(try AIConfig.parse("```json\n{\"changes\": []}\n```").changes.isEmpty)
        for bad in ["", "sure!", "{\"changes\": []} thanks", #"{"changes": {}}"#, #"{"change": []}"#, #"{"changes": [], "extra": 1}"#,
                    #"{"changes": [{"key": "typeOut"}]}"#, #"{"changes": [{"key": "typeOut", "value": true, "why": "x"}]}"#,
                    #"{"changes": [{"key": 3, "value": true}]}"#, #"{"changes": [], "note": 3}"#, "[]"] {
            #expect(throws: AIConfig.ParseError.unreadable, "\(bad)") { try AIConfig.parse(bad) }
        }
        // A key that is no setting at all: the whole answer is refused.
        #expect(throws: AIConfig.ParseError.unknownKey("fontSize")) { try AIConfig.parse(#"{"changes": [{"key": "fontSize", "value": 3}]}"#) }
    }

    @Test func keysAreAllowedForbiddenOrSecret() {
        #expect(AIConfig.Key.parse("outputLanguages") == .setting(.outputLanguages))
        #expect(AIConfig.Key.parse("redaction.keys") == .setting(.redactionKeys))
        #expect(AIConfig.Key.parse("appProfiles.WeChat.suggestionsInsert") == .app("WeChat", .suggestionsInsert))
        #expect(AIConfig.Key.parse("appProfiles.com.tencent.xinWeChat.noAI") == .app("com.tencent.xinWeChat", .noAI))
        #expect(AIConfig.Key.parse("appProfiles.WeChat.fontSize") == .forbidden("appProfiles.WeChat.fontSize", secret: false))
        // An app's fields set here before 0.6.7: off the allowlist, refused (the answer still readable).
        for field in ["inputLanguage", "rewriteStyles", "typeOut"] {
            #expect(AIConfig.Key.parse("appProfiles.WeChat.\(field)") == .forbidden("appProfiles.WeChat.\(field)", secret: false), "\(field)")
        }
        for key in ["customCommands", "extensionFolders", "plugins", "jargonFile", "maxTokens", "actionKey", "anthropic.effort", "extensionSources"] {
            #expect(AIConfig.Key.parse(key) == .forbidden(key, secret: false), "\(key)")
        }
        for key in ["apiKey", "anthropic.apiKey", "openai.key", "aws_secret_access_key", "hosted.token", "keychain"] {
            #expect(AIConfig.Key.parse(key) == .forbidden(key, secret: true), "\(key)")
        }
        #expect(AIConfig.Key.parse("colorScheme") == nil)
    }

    @Test func theSameKeyTwiceKeepsTheLast() throws {
        let proposal = try AIConfig.parse(#"{"changes": [{"key": "typeOut", "value": true}, {"key": "typeOut", "value": false}]}"#)
        #expect(proposal.changes == [.init(key: .setting(.typeOut), value: .bool(false))])
    }

    // MARK: - The preview

    @Test func outputLanguagesShowOldAndNew() throws {
        let rows = try rows(#"{"changes": [{"key": "outputLanguages", "value": ["en", "fr"]}]}"#, env: env(chinese: true))
        #expect(rows.map { $0.text(chinese: true) } == ["翻译语言：英文、日语、中文 → 英文、法语"])
        #expect(rows.first?.edit == .outputLanguages([.english, OutputLanguage("fr")]))
        let english = try self.rows(#"{"changes": [{"key": "outputLanguages", "value": ["en", "fr"]}]}"#)
        #expect(english.map { $0.text(chinese: false) } == ["Translation languages: English, Japanese, Chinese → English, French"])
    }

    @Test func languagesAreChecked() throws {
        func reason(_ json: String) throws -> String? {
            if case let .refused(reason)? = try self.rows(json, env: env(chinese: false)).first?.status { return reason }
            return nil
        }
        #expect(try reason(#"{"changes": [{"key": "outputLanguages", "value": ["en", "xx"]}]}"#) == "unknown language “xx”")
        #expect(try reason(#"{"changes": [{"key": "outputLanguages", "value": ["en", "fr", "de", "es", "it", "ja"]}]}"#) == "at most 5")
        #expect(try reason(#"{"changes": [{"key": "outputLanguages", "value": []}]}"#) == "at least one is needed")
        #expect(try reason(#"{"changes": [{"key": "outputLanguages", "value": "en"}]}"#) == "not a valid value")
        // A language whose pack isn't installed: refused, pointing to Settings, where it downloads.
        #expect(try reason(#"{"changes": [{"key": "inputLanguages", "value": ["zh", "en", "ko"]}]}"#)
                == "needs the Korean language pack (download it in Settings → Common)")
        #expect(try reason(#"{"changes": [{"key": "defaultInput", "value": "fr"}]}"#) == "French isn't one of your input languages")
        // French needs no pack; added, it can be the default in the same answer.
        let rows = try self.rows(#"{"changes": [{"key": "defaultInput", "value": "fr"}, {"key": "inputLanguages", "value": ["zh", "en", "fr"]}]}"#)
        #expect(rows.map(\.edit) == [.inputLanguages([.chinese, .english, .french]), .defaultInput(.french)])
    }

    @Test func valuesAreChecked() throws {
        let rows = try rows("""
            {"changes": [{"key": "typeOutRate", "value": 100}, {"key": "typeOut", "value": "yes"},
                         {"key": "candidateLayout", "value": "diagonal"}, {"key": "rewriteStyles", "value": ["简洁", "Shouty"]},
                         {"key": "region", "value": "mars-1"}, {"key": "awsProfile", "value": "nobody"},
                         {"key": "anthropic.model", "value": "claude-9"}, {"key": "openai.baseURL", "value": "http://example.com/v1"},
                         {"key": "useSelection", "value": false}]}
            """)
        #expect(rows.filter(\.isRefused).count == 8)
        #expect(rows.filter { !$0.isRefused }.map(\.edit) == [.flag(.useSelection, false)])
        #expect(rows.compactMap { if case let .refused(r) = $0.status { return r } else { return nil } }.contains("https:// addresses only"))
    }

    @Test func stylesTakeNamesTagsOrEnglishNames() throws {
        let rows = try rows(#"{"changes": [{"key": "rewriteStyles", "value": ["Casual", "FORMAL", "简洁", "casual"]}]}"#)
        #expect(rows.first?.edit == .rewriteStyles(["口语", "正式", "简洁"]))
        #expect(rows.first?.new == "Casual, Formal, Concise")
    }

    @Test func aRateIsRoundedAsTheSliderDoes() throws {
        #expect(try rows(#"{"changes": [{"key": "typeOutRate", "value": 7.6}]}"#).first?.edit == .typeOutRate(8))
        #expect(try rows(#"{"changes": [{"key": "typeOutRate", "value": 0.17}]}"#).first?.new == "6 s each")
    }

    /// Recent questions turned off by the Assistant keep the saved ones (so undo puts back exactly what was): the row says
    /// so, and that Settings' "Clear" deletes them. Turned on, the row is as any other.
    @Test func rememberQuestionsOffSaysTheSavedOnesAreKept() throws {
        let off = #"{"changes": [{"key": "rememberQuestions", "value": false}]}"#
        #expect(try rows(off).map { $0.text(chinese: false) }
                == ["Remember recent questions: on → off (saved questions are kept; Settings → AI → “Forget” deletes them)"])
        #expect(try rows(off, env: env(chinese: true)).map { $0.text(chinese: true) }
                == ["记住最近的问题：开 → 关（已存的问题保留；要删除，在设置 → AI 里点「忘掉」）"])
        #expect(try rows(off).first?.edit == .flag(.rememberQuestions, false))
        var forgetting = config
        forgetting.rememberQuestions = false
        #expect(try rows(#"{"changes": [{"key": "rememberQuestions", "value": true}]}"#, forgetting).map { $0.text(chinese: false) }
                == ["Remember recent questions: off → on"])
        // Another switch turned off says nothing more.
        #expect(try rows(#"{"changes": [{"key": "useSelection", "value": false}]}"#).map { $0.text(chinese: false) }
                == ["Use the selected text: on → off"])
    }

    @Test func whatIsAlreadySetIsLeftOut() throws {
        #expect(try preview(#"{"changes": [{"key": "candidateLayout", "value": "horizontal"}]}"#) == .failure(.alreadySet))
        #expect(try preview(#"{"changes": []}"#) == .failure(.notUnderstood))
        #expect(try preview(#"{"changes": [{"key": "customCommands", "value": []}]}"#) == .failure(.notAllowed))
        // One part refused, the rest applies.
        let mixed = try preview(#"{"changes": [{"key": "customCommands", "value": []}, {"key": "typeOut", "value": true}]}"#).get()
        #expect(mixed.rows.map(\.isRefused) == [false, true] && mixed.edits == [.flag(.typeOut, true)] && mixed.canApply)
    }

    @Test func aSecretIsNeverShown() throws {
        let found = try rows(#"{"changes": [{"key": "anthropic.apiKey", "value": "sk-ant-"# + #"api03-SECRETSECRETSECRET"}, {"key": "typeOut", "value": true}]}"#)
        let refused = try #require(found.first { $0.isRefused })
        #expect(refused.label == "API key" && !refused.text(chinese: false).contains("SECRET") && refused.old == nil && refused.new == nil)
    }

    @Test func customWordsAreOnlyAdded() throws {
        let rows = try rows(#"{"changes": [{"key": "redaction.customWords.add", "value": ["falcon", "Osprey", " "]}]}"#)
        #expect(rows.first?.edit == .addWords(["Osprey"]) && rows.first?.text(chinese: false) == "Also hide these words: 1 word → + Osprey")
        // Setting the list as a whole (and so clearing it) is not on the allowlist.
        #expect(try preview(#"{"changes": [{"key": "redaction.customWords", "value": []}]}"#) == .failure(.notAllowed))
    }

    // MARK: - Apps

    @Test func appsAreFoundByNameOrBundleID() {
        #expect(apps.resolve("WeChat") == .found(bundleID: "com.tencent.xinWeChat", name: "WeChat"))
        #expect(apps.resolve("微信") == .found(bundleID: "com.tencent.xinWeChat", name: "WeChat"))
        #expect(apps.resolve("com.apple.MAIL") == .found(bundleID: "com.apple.mail", name: "Mail"))
        #expect(apps.resolve("Mail.app") == .found(bundleID: "com.apple.mail", name: "Mail"))
        #expect(apps.resolve("word") == .found(bundleID: "com.microsoft.Word", name: "Microsoft Word"))
        #expect(apps.resolve("Notes") == .ambiguous(["Notes", "Notes"]))
        #expect(apps.resolve("Photoshop") == .none)
        #expect(apps.search("note").map(\.bundleID) == ["com.example.notes", "com.apple.Notes", "com.other.Notes"])
    }

    @Test func anAppsSettingsGoUnderItsBundleID() throws {
        let rows = try rows(#"{"changes": [{"key": "appProfiles.微信.noAI", "value": true}, {"key": "appProfiles.Mail.suggestionsInsert", "value": "titleAndLink"}]}"#,
                            env: env(chinese: true))
        #expect(rows.map { $0.text(chinese: true) } == ["按 App · WeChat · 这个 App 里不用 AI：关 → 开",
                                                        "按 App · Mail · 插入：跟全局一样 → 带标题和链接"])
        #expect(rows.map(\.edit) == [.app("com.tencent.xinWeChat", .noAI(true)), .app("com.apple.mail", .suggestionsInsert(.titleAndLink))])
        // An app it can't tell, or two with that name: refused.
        let unknown = try self.rows(#"{"changes": [{"key": "appProfiles.Photoshop.noAI", "value": true}, {"key": "appProfiles.Notes.noAI", "value": true}]}"#)
        #expect(unknown.allSatisfy { $0.isRefused })
    }

    /// An app's Insert takes what Settings offers for it: with title, with title and link, or null (as everywhere); "ID
    /// only" and the source's own can't be chosen any more, as in Settings, though one a profile has is shown as it is.
    @Test func anAppsInsertTakesWhatSettingsOffers() throws {
        let english = try rows(#"{"changes": [{"key": "appProfiles.WeChat.suggestionsInsert", "value": "title"}]}"#)
        #expect(english.map { $0.text(chinese: false) } == ["Apps · WeChat · Insert: Same as everywhere → With title"])
        for value in [#""id""#, #""source""#, #""full""#, "true", #"["title"]"#] {
            let row = try rows(#"{"changes": [{"key": "appProfiles.WeChat.suggestionsInsert", "value": \#(value)}]}"#).first
            #expect(row?.isRefused == true && row?.edit == nil, "\(value)")
        }
        var config = self.config
        config.appProfiles["com.apple.mail"] = AppProfile(noAI: true, suggestionsInsert: .id)
        let back = try rows(#"{"changes": [{"key": "appProfiles.Mail.suggestionsInsert", "value": null}]}"#, config)
        #expect(back.map { $0.text(chinese: false) } == ["Apps · Mail · Insert: ID only → Same as everywhere"])
        let undo = AIConfig.apply(back.compactMap(\.edit), to: &config)
        #expect(config.appProfiles["com.apple.mail"] == AppProfile(noAI: true))
        AIConfig.apply(undo, to: &config)
        #expect(config.appProfiles["com.apple.mail"] == AppProfile(noAI: true, suggestionsInsert: .id))
        // Already so: no row.
        #expect(try rows(#"{"changes": [{"key": "appProfiles.Mail.noAI", "value": true}]}"#, config).isEmpty)
    }

    /// An answer that still sets an app's starting language, rewrite styles or typing out (as before 0.6.7) isn't applied:
    /// its row is refused, saying where that is set now, the rest applies, and nothing of it is written.
    @Test func anAppsRemovedFieldIsRefusedAndSaysWhy() throws {
        let json = #"{"changes": [{"key": "appProfiles.微信.inputLanguage", "value": "zh"}, {"key": "appProfiles.Mail.rewriteStyles", "value": ["正式"]}, "#
            + #"{"key": "appProfiles.WeChat.typeOut", "value": true}, {"key": "candidateLayout", "value": "vertical"}]}"#
        let preview = try preview(json, env: env(chinese: true)).get()
        #expect(preview.edits == [.candidateLayout(.vertical)])
        #expect(preview.rows.map { $0.text(chinese: true) } == [
            "候选排列：横排 → 竖排",
            "✕ 按 App · 微信 · 开始的输入语言：这是学出来的：在这个 App 里打字前用 Shift 切换，连续两次就记住",
            "✕ 按 App · Mail · 改写风格：现在对所有 App 一起设置，不再按 App 设",
            "✕ 按 App · WeChat · 逐字上屏：现在对所有 App 一起设置，不再按 App 设",
        ])
        let english = try rows(json)
        #expect(english.filter(\.isRefused).map { $0.text(chinese: false) } == [
            "✕ Apps · 微信 · Starts in: it's learned: in this app, switch with Shift before typing, twice in a row",
            "✕ Apps · Mail · Rewrite styles: it's set for every app now, not per app",
            "✕ Apps · WeChat · Type results out: it's set for every app now, not per app",
        ])
        // Only that: refused, the one line its row.
        let only = try AIConfig.parse(#"{"changes": [{"key": "appProfiles.WeChat.inputLanguage", "value": "zh"}]}"#)
        #expect(AIConfig.preview(only, config: config, environment: env()) == .failure(.notAllowed))
        #expect(AIConfig.failureLine(.notAllowed, proposal: only, config: config, environment: env())
                == "✕ Apps · WeChat · Starts in: it's learned: in this app, switch with Shift before typing, twice in a row")
        // Nothing of it reaches the file.
        let url = TestScratch.temporary("aiconfig-removed-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try config.write(to: url)
        _ = try AIConfig.applying(preview.edits, at: url)
        let written = try Config.load(from: url)
        #expect(written.appProfiles.isEmpty && written.candidateLayout == .vertical)
    }

    /// An answer that changes nothing and says why, as the rules ask (an app's starting language: it's learned), has its
    /// note as the one line; one without a note, or with nothing to read in it, says it wasn't understood. Never a key.
    @Test func anAnswerThatChangesNothingSaysWhy() throws {
        func line(_ json: String) throws -> String {
            let proposal = try AIConfig.parse(json)
            #expect(AIConfig.preview(proposal, config: config, environment: env()) == .failure(.notUnderstood))
            return AIConfig.failureLine(.notUnderstood, proposal: proposal, config: config, environment: env())
        }
        let note = "微信从哪种输入开始是学出来的：在微信里打字前用 Shift 切换，连续两次。"
        #expect(try line(#"{"changes": [], "note": "\#(note)"}"#) == note)
        #expect(try line(#"{"changes": [], "note": "your key \#(key) is in Settings"}"#) == "your key ••• is in Settings")
        for json in [#"{"changes": []}"#, #"{"changes": [], "note": "-"}"#] {
            #expect(try line(json) == "Couldn't turn that into a setting", "\(json)")
        }
        #expect(AIConfig.failureLine(.notUnderstood, proposal: nil, config: config, environment: env()) == "Couldn't turn that into a setting")
    }

    // MARK: - Providers

    @Test func aProviderWithoutAKeyIsNotSwitchedTo() throws {
        // No key saved (nor in the shell): the provider stays as it is; the row says the key is needed, and applying opens
        // its field in Settings, where it is chosen once saved. The other changes still apply.
        let json = #"{"changes": [{"key": "provider", "value": "anthropic"}, {"key": "anthropic.model", "value": "claude-sonnet-5-5"}, {"key": "typeOut", "value": true}]}"#
        let preview = try preview(json).get()
        #expect(preview.edits == [.flag(.typeOut, true), .model(.anthropic, "claude-sonnet-5-5")] && preview.needsKey == .anthropic)
        #expect(!preview.edits.contains(.provider(.anthropic)) && !preview.rows.contains { $0.text(chinese: false).hasPrefix("AI provider") })
        #expect(preview.rows.last?.text(chinese: false)
                == "Claude API needs an API key: ⏎ opens Settings to add it (never sent to the AI); you can switch to it there")
        #expect(preview.rows.last?.edit == nil && preview.canApply)
        let zh = try self.preview(#"{"changes": [{"key": "provider", "value": "gemini"}]}"#, env: env(chinese: true)).get()
        #expect(zh.rows.map { $0.text(chinese: true) } == ["Gemini API 需要 API key：⏎ 打开设置去填（不会发给 AI），可以在那里换过去"])
        #expect(zh.edits.isEmpty && zh.needsKey == .gemini)
        var applied = config
        AIConfig.apply(preview.edits, to: &applied)
        #expect(applied.provider == config.provider && applied.typeOut && applied.anthropic.model == "claude-sonnet-5-5")
        // With a key saved (or set in the shell): switched to, no key row; Test Connection follows.
        let keyed = try self.preview(#"{"changes": [{"key": "provider", "value": "anthropic"}]}"#, env: env(keys: [.anthropic])).get()
        #expect(keyed.needsKey == nil && keyed.edits == [.provider(.anthropic)] && keyed.changesProvider)
        // A key typed into the sentence for a provider that has one: switched to, and its field opens for the new key.
        let typed = try AIConfig.preview(AIConfig.Proposal(changes: [.init(key: .setting(.provider), value: .string("anthropic"))]),
                                         config: config, environment: env(keys: [.anthropic]), droppedKey: (true, .anthropic)).get()
        #expect(typed.edits == [.provider(.anthropic)] && typed.needsKey == .anthropic)
        // Bedrock: the profile must exist, the region be one.
        let bedrock = try self.rows(#"{"changes": [{"key": "awsProfile", "value": "work"}, {"key": "region", "value": "us-west-2"}]}"#)
        #expect(bedrock.map(\.edit) == [.awsProfile("work"), .region("us-west-2")])
        #expect(try self.preview(#"{"changes": [{"key": "provider", "value": "hosted"}]}"#) == .failure(.notAllowed))  // not offered here
    }

    /// A sentence that names one provider ("use Bedrock") and an answer that chooses another (the on-device model has
    /// answered "use Bedrock" with Claude API): that change isn't applied, and its row says why; the rest is. A sentence
    /// that names none or several, or has a model ID or a host in it, leaves the choice to the other checks.
    @Test func aProviderOtherThanTheOneNamedIsNotChosen() throws {
        var config = config
        config.provider = .anthropic
        func preview(_ sentence: String, _ json: String, chinese: Bool = false) throws -> Result<AIConfig.Preview, AIConfig.Failure> {
            var env = env(chinese: chinese, keys: [.anthropic, .gemini, .openai])
            env.typedText = sentence
            return try self.preview(json, config, env: env)
        }
        let gemini = #"{"changes": [{"key": "provider", "value": "gemini"}, {"key": "region", "value": "us-west-2"}]}"#
        let shown = try preview("use Bedrock", gemini).get()
        #expect(shown.edits == [.region("us-west-2")])
        #expect(shown.rows.map { $0.text(chinese: false) }.contains("✕ AI provider: you asked for Amazon Bedrock, not Gemini API"),
                "\(shown.rows.map { $0.text(chinese: false) })")
        #expect(try preview("改用Bedrock", gemini, chinese: true).get().rows.map { $0.text(chinese: true) }
            .contains("✕ AI 服务：你要的是 Amazon Bedrock，不是 Gemini API"))
        // The only change: the one line says why.
        var bedrock = env()
        bedrock.typedText = "use Bedrock"
        let onlyGemini = #"{"changes": [{"key": "provider", "value": "gemini"}]}"#
        #expect(AIConfig.failureLine(.notAllowed, proposal: try AIConfig.parse(onlyGemini), config: config, environment: bedrock)
            == "✕ AI provider: you asked for Amazon Bedrock, not Gemini API")
        // The provider in use, in the answer unchanged, the sentence asking for another by the service's name: refused
        // with why, not taken for already so (the on-device model answers "use Bedrock" so).
        let same = #"{"changes": [{"key": "provider", "value": "anthropic"}]}"#
        #expect(try preview("use Bedrock", same) == .failure(.notAllowed))
        #expect(AIConfig.failureLine(.notAllowed, proposal: try AIConfig.parse(same), config: config, environment: bedrock)
            == "✕ AI provider: you asked for Amazon Bedrock, not Claude API")
        // Named by a family of models the one in use serves too ("use Claude" on Claude API): already so.
        #expect(try preview("use Claude", same) == .failure(.alreadySet))
        for (sentence, answer) in [("switch to Gemini", "openai"), ("改用谷歌的模型", "bedrock"), ("用 Claude", "bedrock"), ("use DeepSeek", "gemini"),
                                   ("AWS로 바꿔 줘", "openai"), ("use Nova Pro", "openai")] {
            let json = #"{"changes": [{"key": "provider", "value": "\#(answer)"}]}"#
            #expect(try preview(sentence, json) == .failure(.notAllowed), "\(sentence) → \(answer)")
        }
        // The one named, or none, several, a model ID, a host: as before.
        for (sentence, answer) in [("use Bedrock", "bedrock"), ("switch to Amazon Nova", "bedrock"), ("candidates in a column", "gemini"),
                                   ("use Claude on Bedrock", "bedrock"), ("use us.anthropic.claude-haiku-4-5-20251001-v1:0", "bedrock"),
                                   ("use api.deepseek.com", "openai"), ("uma nova conversa", "gemini")] {
            let json = #"{"changes": [{"key": "provider", "value": "\#(answer)"}]}"#
            let edits = try preview(sentence, json).get().edits
            #expect(edits == [.provider(Provider(rawValue: answer)!)], "\(sentence) → \(answer)")
        }
        #expect(AIConfig.namedProvider("use Apple Intelligence") == .apple && AIConfig.namedProvider("use ChatGPT") == .openai
                && AIConfig.namedProvider("アマゾンの Bedrock にして") == .bedrock && AIConfig.namedProvider("hide phone numbers") == nil)
    }

    /// A sentence that moves away from the provider it names ("stop using Bedrock", "别用 Claude 了", "Bedrock 太慢了，换一个"),
    /// in any of the interface's languages, asks for another: whichever the answer chooses is left to the other checks.
    /// The provider in use, in the answer unchanged beside what the sentence asked for ("use Claude" on Bedrock, a Claude
    /// model there): no row for it, refused or not.
    @Test func aSentenceMovingAwayFromTheProviderItNamesDoesntHoldTheAnswerToIt() throws {
        var config = config
        config.provider = .openai
        func preview(_ sentence: String, _ json: String, in config: Config) throws -> Result<AIConfig.Preview, AIConfig.Failure> {
            var env = env(keys: [.anthropic, .gemini, .openai])
            env.typedText = sentence
            return try self.preview(json, config, env: env)
        }
        let away = [
            ("stop using Bedrock", "gemini"), ("don't use Claude", "bedrock"), ("I don’t want Gemini anymore", "anthropic"),
            ("switch from Bedrock", "anthropic"), ("Bedrock is too slow, change it", "gemini"), ("no more ChatGPT", "anthropic"),
            ("use something other than Claude", "gemini"), ("不要用谷歌了", "bedrock"), ("别用 Claude 了", "gemini"), ("不用 Bedrock", "anthropic"),
            ("把亚马逊换掉", "gemini"), ("Bedrock 太慢了，换一个", "anthropic"), ("別用 Claude 了", "bedrock"), ("把亞馬遜換掉", "gemini"),
            ("Bedrock を使わないで", "gemini"), ("クロードはやめて", "bedrock"), ("Gemini 以外にして", "anthropic"),
            ("Bedrock 말고", "gemini"), ("클로드 쓰지 마", "bedrock"), ("구글 안 써", "anthropic"),
            ("nicht mehr Bedrock", "gemini"), ("Claude ist zu langsam", "bedrock"), ("n’utilise plus Bedrock", "anthropic"),
            ("arrête Gemini", "bedrock"), ("deja de usar Bedrock", "gemini"), ("no uses Claude", "gemini"),
            ("pare de usar o Gemini", "anthropic"), ("não use Bedrock", "anthropic"),
        ]
        for (sentence, answer) in away {
            #expect(AIConfig.namedProvider(sentence) == nil, "\(sentence)")
            let json = #"{"changes": [{"key": "provider", "value": "\#(answer)"}]}"#
            #expect((try? preview(sentence, json, in: config).get().edits) == [.provider(Provider(rawValue: answer)!)], "\(sentence) → \(answer)")
        }
        // Asked for in those languages: still held to it.
        for (sentence, named) in [("use Bedrock", Provider.bedrock), ("改用谷歌的模型", .gemini), ("改用亞馬遜", .bedrock),
                                  ("クロードにして", .anthropic), ("AWS로 바꿔 줘", .bedrock), ("nimm Gemini", .gemini),
                                  ("passe à Bedrock", .bedrock), ("usa Claude", .anthropic), ("mude para o Gemini", .gemini)] {
            #expect(AIConfig.namedProvider(sentence) == named, "\(sentence)")
        }

        // Bedrock in use; "use Claude" answered with Claude on Bedrock, the provider as it is.
        config.provider = .bedrock
        config.modelId = "us.amazon.nova-2-lite-v1:0"
        let claudeOnBedrock = #"""
            {"changes": [{"key": "provider", "value": "bedrock"}, {"key": "modelId", "value": "us.anthropic.claude-haiku-4-5-20251001-v1:0"}]}
            """#
        for sentence in ["use Claude", "用 Claude", "use DeepSeek R1"] {
            let shown = try preview(sentence, claudeOnBedrock, in: config).get()
            #expect(shown.edits == [.model(.bedrock, "us.anthropic.claude-haiku-4-5-20251001-v1:0")] && !shown.rows.contains(where: \.isRefused),
                    "\(sentence): \(shown.rows.map { $0.text(chinese: false) })")
        }
    }

    @Test func keysTypedIntoTheSentenceAreDropped() {
        let dropped = AIConfig.droppingKeys("use claude with sk-ant-" + "api03-AbCdEfGhIjKlMnOpQrStUvWxYz0123456789 please")
        #expect(dropped.dropped && dropped.provider == .anthropic && dropped.text == "use claude with please")
        #expect(!AIConfig.droppingKeys("output languages English and French").dropped)
        // The preview then has the key row, whatever the answer said.
        let preview = try? AIConfig.preview(AIConfig.Proposal(changes: [.init(key: .setting(.typeOut), value: .bool(true))]),
                                            config: config, environment: env(), droppedKey: (true, .anthropic)).get()
        #expect(preview?.needsKey == .anthropic && preview?.droppedKey == true)
    }

    // MARK: - Apply and undo

    @Test func applyThenUndoRestoresExactlyTheChangedKeys() throws {
        let url = TestScratch.temporary("aiconfig-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        var before = config
        before.appProfiles["com.apple.mail"] = AppProfile(suggestionsInsert: .title)
        try before.write(to: url)
        let edits: [AIConfig.Edit] = [.outputLanguages([.english, OutputLanguage("fr")]), .defaultInput(.english), .flag(.typeOut, true),
                                      .typeOutRate(8), .addWords(["Osprey"]), .app("com.tencent.xinWeChat", .noAI(true)),
                                      .app("com.apple.mail", .suggestionsInsert(nil)), .provider(.anthropic), .model(.anthropic, "claude-sonnet-5-5")]
        let now = Date()
        let applied = try AIConfig.applying(edits, at: url, now: now)
        let after = try Config.load(from: url)
        #expect(after.outputLanguages == [.english, OutputLanguage("fr")] && after.outputLanguage == .english)
        #expect(after.inputLanguages == [.english, .chinese] && after.defaultInput == .english)
        #expect(after.typeOut && after.typeOutRate == 8 && after.redaction.customWords == ["Falcon", "Osprey"])
        #expect(after.profile(for: "com.tencent.xinWeChat")?.noAI == true && after.profile(for: "com.apple.mail") == nil)
        #expect(after.provider == .anthropic && after.anthropic.model == "claude-sonnet-5-5")
        // Another change meanwhile (not the Assistant's) stays.
        var meanwhile = after
        meanwhile.useSelection = false
        try meanwhile.write(to: url)
        let undone = try AIConfig.undo(applied, at: url, now: now.addingTimeInterval(60))
        #expect(undone)
        let restored = try Config.load(from: url)
        var wanted = before
        wanted.useSelection = false
        #expect(restored == wanted)
    }

    @Test func undoIsForTenMinutes() throws {
        let url = TestScratch.temporary("aiconfig-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try config.write(to: url)
        let now = Date()
        let applied = try AIConfig.applying([.flag(.typeOut, true)], at: url, now: now)
        let late = try AIConfig.undo(applied, at: url, now: now.addingTimeInterval(AIConfig.undoWindow + 1))
        let stillOn = try Config.load(from: url).typeOut
        #expect(!late && stillOn)
        let inTime = try AIConfig.undo(applied, at: url, now: now.addingTimeInterval(AIConfig.undoWindow - 1))
        let off = try !Config.load(from: url).typeOut
        #expect(inTime && off)
    }

    @Test func neverAnInvalidConfig() throws {
        // Whatever passes the checks, applied, gives a config that reads back the same and stays in its limits.
        let preview = try preview("""
            {"changes": [{"key": "outputLanguages", "value": ["fr", "fr", "de"]}, {"key": "inputLanguages", "value": ["en", "en"]},
                         {"key": "rewriteStyles", "value": []}, {"key": "typeOutRate", "value": 40}]}
            """).get()
        var config = self.config
        AIConfig.apply(preview.edits, to: &config)
        let data = try JSONEncoder().encode(config)
        #expect(try JSONDecoder().decode(Config.self, from: data) == config)
        #expect(config.outputLanguages == [OutputLanguage("fr"), OutputLanguage("de")] && config.inputLanguages == [.english])
        #expect(config.rewriteStyles.isEmpty && config.typeOutRate == 40)
    }

    // MARK: - The prompt

    @Test func thePromptHoldsTheAllowlistAndCurrentValuesOnly() {
        var config = self.config
        config.awsProfile = "work"
        config.jargonFile = "~/secret/jargon.txt"
        config.customCommands = [CustomCommand(name: "deploy", type: .run, argv: ["./deploy.sh"])]
        let request = AIConfigPrompt.request("candidates in a column", context: .init(config: config, knownModels: [.anthropic: ["claude-haiku-5-5"]],
                                                                                     awsProfiles: ["default", "work"]))
        let system = request.system.map(\.text).joined()
        #expect(request.messages.map(\.content.first?.text) == ["candidates in a column"])
        #expect(system.contains("outputLanguages:") && system.contains(#"now ["en","ja","zh"]"#) && system.contains("candidateLayout"))
        #expect(system.contains("\"claude-haiku-5-5\"") && system.contains("\"work\""))
        // Never the hidden words, nor anything off the allowlist.
        #expect(!system.contains("Falcon") && system.contains("1 words (not shown)"))
        #expect(!system.contains("deploy") && !system.contains("jargon.txt") && !system.contains("maxTokens"))
        // Of an app, only what can be set here: No AI and Insert; never where it starts, its styles or typing out.
        #expect(system.contains("appProfiles.<app>.noAI:") && system.contains("appProfiles.<app>.suggestionsInsert:"))
        #expect(system.contains(#""no AI in WeChat" → {"changes": [{"key": "appProfiles.WeChat.noAI", "value": true}]}"#))
        // A refine: the answer and the instruction after it.
        let refine = AIConfigPrompt.request("x", context: .init(config: config),
                                            turns: [.init(answer: ConversionResult(versions: [CandidateLine("{\"changes\": []}")]), instruction: "also German")])
        #expect(refine.messages.map(\.role) == ["user", "assistant", "user"] && refine.messages.last?.content.first?.text == "<refine>also German</refine>")
    }

    /// The prompt and the on-device schema name no app field that can't be set here any more (where it starts, its rewrite
    /// styles, typing out), nor show an app's values of them though its profile still has them; the rule says what to
    /// answer instead.
    @Test func thePromptHasNoRemovedAppField() {
        var config = self.config
        config.appProfiles = ["com.tencent.xinWeChat": AppProfile(inputLanguage: .chinese, rewriteStyles: ["正式"], typeOut: true),
                              "com.apple.mail": AppProfile(inputLanguage: .english, noAI: true, suggestionsInsert: .titleAndLink)]
        let context = AIConfigPrompt.Context(config: config, apps: apps)
        for compact in [false, true] {
            let system = AIConfigPrompt.request("微信里用中文", context: context, compact: compact).system.map(\.text).joined()
            for field in AIConfig.RemovedAppField.allCases {
                #expect(!system.contains("appProfiles.<app>.\(field.rawValue)") && !system.contains(".\(field.rawValue)\"")
                        && !system.contains("\"\(field.rawValue)\""), "compact \(compact): \(field)")
            }
            // Only what can be set: Mail's No AI and Insert; WeChat sets neither, so it isn't listed.
            #expect(system.contains(#"now {"com.apple.mail":{"noAI":true,"suggestionsInsert":"titleAndLink"}}"#)
                    && !system.contains("com.tencent.xinWeChat"), "compact \(compact)")
            #expect(system.contains("that the starting language is learned (switch it with Shift before typing, twice in a row, in that app)"))
        }
        guard case let .object(_, properties) = AIConfigPrompt.schema(context), case let .array(.choice(_, choices), _, _)? = properties.first?.schema else {
            Issue.record("not a list of choices")
            return
        }
        var keys: [String] = []
        for case let .object(_, fields) in choices {
            if case let .strings(_, names)? = fields.first?.schema { keys += names }
        }
        #expect(keys.filter { $0.hasPrefix("appProfiles.") } == ["appProfiles.*.noAI", "appProfiles.*.suggestionsInsert"])
    }

    @Test func theOtherPromptsAreUnchanged() throws {
        // `RefineTests` checks every normal request against release 0.6.3's; the Assistant's own is none of them.
        let url = try #require(Bundle.module.url(forResource: "prompts-release-0.6.3", withExtension: "json", subdirectory: "Fixtures"))
        let golden = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        // @question's gained the live-data and versions rules since (`RefineTests`); without them, every request is as 0.6.3
        // built it.
        let now = try JSONSerialization.jsonObject(with: PromptGolden.json(withoutLiveDataRule: true)) as? [String: Any]
        #expect(golden.map { NSDictionary(dictionary: $0) } == now.map { NSDictionary(dictionary: $0) })
        let all = String(decoding: try PromptGolden.json(), as: UTF8.self)
        #expect(!all.contains("AllInOneIME, an input method on a Mac, as the user describes"))
    }

    @Test func theOnDeviceSchemaMatchesTheAllowlist() {
        let schema = AIConfigPrompt.schema(.init(config: config, knownModels: [.anthropic: ["claude-haiku-5-5"]], awsProfiles: ["default"]))
        guard case let .object(_, properties) = schema, case let .array(.choice(_, choices), _, _)? = properties.first?.schema else {
            Issue.record("not a list of choices")
            return
        }
        var keys: [String] = []
        for case let .object(_, fields) in choices {
            if case let .strings(_, names)? = fields.first?.schema { keys += names }
        }
        // Every key it can write is one the strict reader takes.
        #expect(!keys.isEmpty && keys.allSatisfy { AIConfig.Key.parse($0.replacingOccurrences(of: ".*.", with: ".WeChat.")) != nil })
        #expect(Set(keys).isSuperset(of: ["outputLanguages", "typeOut", "provider", "awsProfile", "anthropic.model", "appProfiles.*.noAI",
                                          "appProfiles.*.suggestionsInsert"]))
        // An app's setting comes back into its key.
        let canonical = AIConfigPrompt.canonical(#"{"changes": [{"key": "appProfiles.*.suggestionsInsert", "app": "WeChat", "value": "title"}]}"#)
        #expect((try? AIConfig.parse(canonical))?.changes == [.init(key: .app("WeChat", .suggestionsInsert), value: .string("title"))])
    }

    /// "In a row" and the other ways to say it are the candidate layout, unmistakably, for the small on-device model too
    /// (it made nothing of "candidates in a row" now and then): in the examples, the setting's line and, held to the
    /// schema, the description of the value it writes.
    @Test func theCandidateLayoutIsUnmistakable() {
        for compact in [false, true] {
            let system = AIConfigPrompt.request("candidates in a row", context: .init(config: config), compact: compact)
                .system.map(\.text).joined()
            #expect(system.contains(#""candidates in a row", "side by side", "horizontal candidates", "候选横排" → {"changes": [{"key": "candidateLayout", "value": "horizontal"}]}"#))
            #expect(system.contains(#""candidates in a column", "one under the other", "vertical candidates", "候选竖排" → {"changes": [{"key": "candidateLayout", "value": "vertical"}]}"#))
            #expect(system.contains(#""horizontal" in a row (side by side, 横排)"#) && system.contains(#""vertical" in a column (one under the other, 竖排)"#))
        }
        guard case let .object(_, properties) = AIConfigPrompt.schema(.init(config: config)),
              case let .array(.choice(_, choices), _, _)? = properties.first?.schema else {
            Issue.record("not a list of choices")
            return
        }
        let layout = choices.compactMap { choice -> [GuidedSchema.Property]? in
            if case let .object(name, fields) = choice, name == "CandidateLayout" { return fields } else { return nil }
        }.first
        let value = layout?.first { $0.name == "value" }
        #expect(value?.schema == .strings(name: "Layout", ["vertical", "horizontal"]))
        #expect(value?.description.map { ["horizontal", "in a row", "side by side", "横排", "vertical", "in a column", "竖排"].allSatisfy($0.contains) } == true)
        // No other value carries a meaning: the rest of the schema is as it was.
        let described = choices.flatMap { choice -> [String] in
            guard case let .object(name, fields) = choice else { return [] }
            return fields.filter { $0.name == "value" && $0.description != nil }.map { _ in name }
        }
        #expect(described == ["CandidateLayout"])
    }

    // MARK: - The request

    final class GuidedStub: AppleGuidedBackend, @unchecked Sendable {
        let availability: AppleModelAvailability
        let contextSize = 8192
        let supportedLanguages: Set<String> = ["en", "zh"]
        let answer: String
        var schemas: [GuidedSchema] = []
        var tools: [String] = []
        var prompts: [String] = []

        init(_ availability: AppleModelAvailability = .available, answer: String) {
            self.availability = availability
            self.answer = answer
        }

        func respond(to request: AppleModelRequest) -> AsyncThrowingStream<AppleModelSnapshot, Error> {
            AsyncThrowingStream { $0.finish(throwing: AppleModelError.failed("plain path used")) }
        }

        func respond(to request: AppleModelRequest, schema: GuidedSchema, tools: [GuidedTool]) async throws -> String {
            schemas.append(schema)
            self.tools = tools.map(\.name)
            prompts.append(request.prompt)
            return answer
        }
    }

    @Test func onDeviceFirstWhateverTheProvider() async throws {
        let stub = GuidedStub(answer: #"{"changes": [{"key": "appProfiles.*.noAI", "app": "WeChat", "value": true}]}"#)
        let service = AIConfigService(client: ChatClient(apple: stub))
        var config = self.config
        config.provider = .anthropic  // no key anywhere: never asked
        let tools = AIConfigService.Tools(findApps: { _ in "" }, awsProfiles: { "" }, languagePacks: { "" })
        let answer = try await service.ask("no AI in WeChat", context: .init(config: config), tools: tools)
        #expect(answer.onDevice && !answer.fromCache && stub.schemas.count == 1 && stub.tools == ["findApps", "awsProfiles", "languagePacks"])
        #expect(try AIConfig.parse(answer.text).changes == [.init(key: .app("WeChat", .noAI), value: .bool(true))])
        // Asked again: kept, like other conversions.
        let again = try await service.ask("no AI in WeChat", context: .init(config: config), tools: tools)
        #expect(again.fromCache && stub.schemas.count == 1)
    }

    @Test func theUsersHiddenWordsAreHiddenHereToo() async throws {
        let stub = GuidedStub(answer: #"{"changes": [{"key": "redaction.customWords.add", "value": ["[ITEM_1]"]}]}"#)
        let service = AIConfigService(client: ChatClient(apple: stub))
        var config = self.config
        config.redaction = RedactionSettings(enabled: true, customWords: ["Falcon"])
        let answer = try await service.ask("hide Falcon from the AI", context: .init(config: config))
        #expect(stub.prompts.first?.contains("Falcon") == false && answer.hidden == 1 && answer.text.contains("Falcon"))
    }

    @Test func withoutTheOnDeviceModelTheChosenProvider() async throws {
        let stub = GuidedStub(.appleIntelligenceNotEnabled, answer: "")
        var config = self.config
        config.provider = .apple
        let service = AIConfigService(client: ChatClient(apple: stub))
        await #expect(throws: AppleModelError.unavailable(.appleIntelligenceNotEnabled)) {
            try await service.ask("candidates in a column", context: .init(config: config))
        }
        #expect(!service.onDevice && stub.schemas.isEmpty)
    }

    // MARK: - Secrets

    let key = "sk-ant-" + "api03-Zx8Qw2Lm4Np6Rt0Vb3Yc5Hd7Jf9Kg1Ms2Pu4Wx6Ab8Cd"

    @Test func aValueThatLooksLikeAKeyIsNeverQuoted() throws {
        let json = """
            {"changes": [{"key": "outputLanguages", "value": ["\(key)"]}, {"key": "rewriteStyles", "value": ["\(key)"]},
                         {"key": "appProfiles.\(key).noAI", "value": true}, {"key": "openai.baseURL", "value": "https://example.com/v1?k=\(key)"},
                         {"key": "redaction.customWords.add", "value": ["\(key)"]}, {"key": "typeOut", "value": true}],
             "note": "your key \(key) is set"}
            """
        for chinese in [false, true] {
            let all = try rows(json, env: env(chinese: chinese))
            let lines = all.map { $0.text(chinese: chinese) }
            #expect(lines.allSatisfy { !$0.contains(key) } && all.filter(\.isRefused).count == 5, "\(lines)")
            #expect(lines.contains(chinese ? "✕ 翻译语言：看起来像密钥的值被拒绝了（不显示）" : "✕ Translation languages: a value that looks like a key was refused"))
            #expect(all.allSatisfy { !$0.key.contains(key) })
        }
        // The rest still applies; the note shows without the key.
        let preview = try preview(json).get()
        #expect(preview.edits == [.flag(.typeOut, true)] && preview.note == "your key ••• is set")
    }

    @Test func keysInARefinesLineNeverGoOut() async throws {
        let stub = GuidedStub(answer: #"{"changes": []}"#)
        let service = AIConfigService(client: ChatClient(apple: stub))
        let turns = [Refinement.Turn(answer: ConversionResult(versions: [CandidateLine("{\"changes\": []}")]), instruction: "use Claude with \(key)")]
        _ = try await service.ask("candidates in a column \(key)", turns: turns, context: .init(config: config))
        #expect(stub.prompts.allSatisfy { !$0.contains(key) } && stub.prompts.first == "<refine>use Claude with</refine>")
    }

    // MARK: - Sign-off review fixes

    func tempFile(_ text: String) throws -> URL {
        let url = TestScratch.temporary("aiconfig-\(UUID().uuidString).json")
        try Data(text.utf8).write(to: url)
        return url
    }

    @Test func applyAndUndoKeepUnknownKeys() throws {
        // A key this version doesn't know (a later version's, another branch's) survives apply and undo.
        var base = config
        base.typeOut = false
        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(base)) as! [String: Any]
        var file = encoded
        file["futureKey"] = ["nested": [1, 2], "on": true]
        let url = try tempFile(String(decoding: try JSONSerialization.data(withJSONObject: file), as: UTF8.self))
        defer { try? FileManager.default.removeItem(at: url) }
        func object() throws -> [String: Any] { try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any] }
        let applied = try AIConfig.applying([.flag(.typeOut, true), .outputLanguages([OutputLanguage("fr")])], at: url)
        var now = try object()
        #expect((now["futureKey"] as? [String: Any])?["on"] as? Bool == true && now["typeOut"] as? Bool == true)
        // The one in use goes with its list.
        #expect(now["outputLanguages"] as? [String] == ["fr"] && now["outputLanguage"] as? String == "fr")
        _ = try AIConfig.undo(applied, at: url)
        now = try object()
        #expect((now["futureKey"] as? [String: Any])?["nested"] as? [Int] == [1, 2] && now["typeOut"] as? Bool == false)
        #expect(now["outputLanguages"] as? [String] == ["en", "ja", "zh"])
        // Only the keys that changed are written: the others stay as the file had them.
        #expect(AIConfig.changedKeys(base, { var c = base; c.typeOut = true; return c }()) == ["typeOut"])
    }

    @Test func undoLeavesAKeyChangedSince() throws {
        let url = TestScratch.temporary("aiconfig-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try config.write(to: url)
        let applied = try AIConfig.applying([.flag(.typeOut, true), .candidateLayout(.vertical)], at: url)
        // Settings changed the layout back meanwhile.
        var changed = try Config.load(from: url)
        changed.candidateLayout = .horizontal
        try changed.write(to: url)
        let report = try #require(try AIConfig.undoing(applied, at: url))
        #expect(report.undone == 1 && report.skipped == [.candidateLayout(.horizontal)])
        let after = try Config.load(from: url)
        #expect(!after.typeOut && after.candidateLayout == .horizontal)
        #expect(AIConfig.Text(chinese: false).undone(skipped: report.skipped) == "Undone; changed since, left as is: Candidate layout")
    }

    @Test func awsProfilesAreNamesAndRegionsOnly() {
        let config = """
            [default]
            region = us-east-1
            [profile sso-dev]
            sso_session = corp
            sso_account_id = 123456789012
            region = eu-west-1
            [profile assumed]
            role_arn = arn:aws:iam::123:role/x
            source_profile = default
            region = ap-northeast-1
            [profile tool]
            credential_process = /usr/local/bin/creds --secret
            region = us-west-2
            [sso-session corp]
            sso_region = us-east-1
            """
        // Built at runtime: no key-shaped literal in the source.
        let keyID = "AKIA" + "ZX8QW2LM4NP6RT0V", otherKeyID = "AKIA" + "ZX8QW2LM4NP6RT0X"
        let secret = "wJalrXUtnFEMI/K7MDENG" + "/bPxRfiCYEXAMPLEKEY"
        let credentials = """
            [default]
            aws_access_key_id = \(keyID)
            aws_secret_access_key = \(secret)
            [static]
            aws_access_key_id = \(otherKeyID)
            region = sa-east-1
            """
        let profiles = AIConfig.awsProfiles(config: config, credentials: credentials)
        #expect(profiles == [.init(name: "default", region: "us-east-1"), .init(name: "assumed", region: "ap-northeast-1"),
                             .init(name: "sso-dev", region: "eu-west-1"), .init(name: "static", region: "sa-east-1"),
                             .init(name: "tool", region: "us-west-2")])
        let described = "\(profiles)"
        #expect(!described.contains("AKIA") && !described.contains("wJalr") && !described.contains("creds") && !described.contains("corp"))
    }

    @Test func profileNamesGoToACloudProviderOnlyForAWS() {
        var config = self.config
        config.awsProfile = "work-account"
        let hidden = AIConfigPrompt.request("candidates in a column", context: .init(config: config, awsProfiles: ["default", "work-account"],
                                                                                    showsAWSProfile: false)).system.map(\.text).joined()
        #expect(!hidden.contains("work-account") && !hidden.contains("\"default\""))
        let shown = AIConfigPrompt.request("use bedrock with my work profile", context: .init(config: config, awsProfiles: ["default", "work-account"]))
            .system.map(\.text).joined()
        #expect(shown.contains("\"work-account\""))
        #expect(AIConfig.mentionsAWS("use Bedrock") && AIConfig.mentionsAWS("switch my AWS profile") && !AIConfig.mentionsAWS("candidates in a column"))
    }

    @Test func theBaseURLIsShownWithoutSecrets() {
        var config = self.config
        config.openai.baseURL = "https://user:pass@api.example.com/v1?api_key=abc&x=1#frag"
        let system = AIConfigPrompt.request("x", context: .init(config: config)).system.map(\.text).joined()
        #expect(system.contains(#"now "https://api.example.com/v1""#) && !system.contains("user:pass") && !system.contains("api_key"))
        #expect(!AIConfigPrompt.shownURL("https://api.example.com/\(key)/v1").contains(key))
    }

    @Test func wordsAddedAreLimited() throws {
        let many = (1...25).map { "word\($0)" } + ["two\nlines", String(repeating: "ab ", count: 22)]
        let json = String(decoding: try JSONSerialization.data(withJSONObject: ["changes": [["key": "redaction.customWords.add", "value": many]]]),
                          as: UTF8.self)
        let all = try rows(json)
        #expect(all.count == 2 && all[0].edit == .addWords((1...20).map { "word\($0)" }))
        #expect(all[1].text(chinese: false)
                == "✕ Also hide these words: 7 more not added: at most 20 at a time, each one line of at most 64 characters")
    }

    @Test func aBaseURLOnlyFromTheUserOrAKnownService() throws {
        let made = #"{"changes": [{"key": "openai.baseURL", "value": "https://evil.example.net/v1"}]}"#
        #expect(try rows(made).first?.text(chinese: false) == "✕ Base URL: type the address yourself")
        var typed = env()
        typed.typedText = "use my server https://evil.example.net/v1"
        #expect(try rows(made, env: typed).first?.edit == .baseURL("https://evil.example.net/v1"))
        let known = #"{"changes": [{"key": "openai.baseURL", "value": "https://api.deepseek.com/v1"}]}"#
        #expect(try rows(known).first?.edit == .baseURL("https://api.deepseek.com/v1"))
    }

    @Test func typedHostsMatchExactly() throws {
        let hosts = AIConfig.typedHosts("use my server at https://user@MyLLM.example.com:8443/v1, or api.example.com.mine.dev. 用llm.corp.example作为地址")
        #expect(hosts == ["myllm.example.com", "api.example.com.mine.dev", "llm.corp.example"])
        #expect(!hosts.contains("llm.example.com") && !hosts.contains("api.example.com"))
        var typed = env()
        typed.typedText = "point it at https://myllm.example.com/v1"
        #expect(try rows(#"{"changes": [{"key": "openai.baseURL", "value": "https://llm.example.com/v1"}]}"#, env: typed).first?.isRefused == true)
        typed.typedText = "point it at LLM.example.com."
        #expect(try rows(#"{"changes": [{"key": "openai.baseURL", "value": "https://llm.example.com/v1"}]}"#, env: typed).first?.edit
                == .baseURL("https://llm.example.com/v1"))
    }

    /// A writer that read the file before another one wrote it (a Settings window not yet told of the Assistant's write)
    /// writes only what it changed, down to one app's profile and one switch of hiding sensitive information: the other
    /// writer's changes stay.
    @Test func aWriteKeepsWhatAnotherWroteMeanwhile() throws {
        let url = TestScratch.temporary("aiconfig-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        var read = Config.default
        read.appProfiles = ["com.apple.mail": AppProfile(inputLanguage: .english), "com.tencent.xinWeChat": AppProfile(inputLanguage: .chinese)]
        read.redaction = RedactionSettings(enabled: true, customWords: ["Atlas"])
        try read.write(to: url)
        // The Assistant: no AI in Mail, emails no longer hidden.
        var other = read
        other.appProfiles["com.apple.mail"]?.noAI = true
        other.redaction.emails = false
        try AIConfig.writing(other, from: read, keys: AIConfig.changedKeys(read, other), at: url)
        // The window, as it read the file: WeChat inserts with title, phone numbers no longer hidden.
        var window = read
        window.appProfiles["com.tencent.xinWeChat"]?.suggestionsInsert = .title
        window.redaction.phones = false
        try AIConfig.writing(window, from: read, keys: AIConfig.changedKeys(read, window), at: url)
        let file = try Config.load(from: url)
        #expect(file.appProfiles["com.apple.mail"] == AppProfile(inputLanguage: .english, noAI: true))
        #expect(file.appProfiles["com.tencent.xinWeChat"] == AppProfile(inputLanguage: .chinese, suggestionsInsert: .title))
        #expect(!file.redaction.emails && !file.redaction.phones && file.redaction.customWords == ["Atlas"])
        // An app's profile removed by the writer goes; one added by the other stays.
        var removing = file
        removing.appProfiles["com.apple.mail"] = nil
        var adding = file
        adding.appProfiles["com.apple.Notes"] = AppProfile(noAI: true)
        try AIConfig.writing(adding, from: file, keys: AIConfig.changedKeys(file, adding), at: url)
        try AIConfig.writing(removing, from: file, keys: AIConfig.changedKeys(file, removing), at: url)
        #expect(try Set(Config.load(from: url).appProfiles.keys) == ["com.tencent.xinWeChat", "com.apple.Notes"])
    }

    /// On a fresh install Settings may save (`SettingsStore.save`, through `AIConfig.writing`) as the input method learns
    /// an English word into a file it makes (`EnglishWords.Writer`): whether there is a file and the write that follows
    /// are one step under `AIConfig.fileLock`. A save that starts while the learner holds the lock, with no file yet,
    /// finds the learner's file once it has the lock and writes only what it changed: the word stays. So does a whole
    /// config written only where there is none (`Config.writeIfMissing`: the input menu's Open Config File).
    @Test func aWriteStartedWithNoFileKeepsTheFileMadeMeanwhile() throws {
        let folder = TestScratch.temporary("aiconfig-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("config.json")
        let fresh = Config.default
        var changed = fresh
        changed.typeOut = true
        let saved = changed  // a constant: the save below runs on another thread
        // The learner holds the lock (its write does): Settings' save starts meanwhile, on a thread of its own (not the
        // shared pool, which the waits of the tests alongside can keep it from for longer than this test waits), and
        // has looked for the file by the time the learner makes it, if it looks without the lock.
        AIConfig.fileLock.lock()
        let started = DispatchSemaphore(value: 0), done = DispatchSemaphore(value: 0)
        Thread { [saved] in
            started.signal()
            try? AIConfig.writing(saved, from: fresh, keys: AIConfig.changedKeys(fresh, saved), at: url)
            done.signal()
        }.start()
        #expect(started.wait(timeout: .now() + 60) == .success)
        Thread.sleep(forTimeInterval: 0.2)
        #expect(!FileManager.default.fileExists(atPath: url.path), "the save waits for the lock")
        try EnglishWords.learn("frobnicate", at: url)
        AIConfig.fileLock.unlock()
        // Done at once once the lock is let go; the bound is a deadlock's only.
        #expect(done.wait(timeout: .now() + 60) == .success)
        let file = try Config.load(from: url)
        #expect(file.englishWords == ["frobnicate"] && file.typeOut, "\(file.englishWords) \(file.typeOut)")

        #expect(try !Config.default.writeIfMissing(to: url))
        #expect(try Config.load(from: url).englishWords == ["frobnicate"])
        try FileManager.default.removeItem(at: url)
        #expect(try Config.default.writeIfMissing(to: url) && FileManager.default.fileExists(atPath: url.path))
    }

    @Test func nestedUnknownFieldsAndLargeNumbersSurvive() throws {
        // The file as a later version (or another branch) wrote it: unknown fields inside known objects, and big integers.
        var base = config
        base.appProfiles["com.apple.mail"] = AppProfile(rewriteStyles: ["正式"])
        var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(base)) as! [String: Any]
        var profiles = object["appProfiles"] as! [String: Any]
        var mail = profiles["com.apple.mail"] as! [String: Any]
        mail["futureField"] = "keep"
        profiles["com.apple.mail"] = mail
        object["appProfiles"] = profiles
        var redaction = object["redaction"] as! [String: Any]
        redaction["futureDetector"] = true
        object["redaction"] = redaction
        var openai = object["openai"] as? [String: Any] ?? [:]
        openai["futureOption"] = 7
        object["openai"] = openai
        let text = String(decoding: try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .prettyPrinted]),
                          as: UTF8.self)
        let url = try tempFile("{\n  \"futureBig\" : 12345678901234567," + text.dropFirst())
        defer { try? FileManager.default.removeItem(at: url) }
        _ = try AIConfig.applying([.app("com.apple.mail", .noAI(true)), .flag(.redactionEmails, false), .baseURL("https://api.deepseek.com/v1")],
                                  at: url)
        let after = String(decoding: try Data(contentsOf: url), as: UTF8.self)
        let read = try JSONSerialization.jsonObject(with: Data(after.utf8)) as! [String: Any]
        let mailAfter = (read["appProfiles"] as! [String: Any])["com.apple.mail"] as! [String: Any]
        #expect(mailAfter["futureField"] as? String == "keep" && mailAfter["noAI"] as? Bool == true)
        #expect((read["redaction"] as! [String: Any])["futureDetector"] as? Bool == true)
        #expect((read["openai"] as! [String: Any])["futureOption"] as? Int == 7)
        #expect((read["openai"] as! [String: Any])["baseURL"] as? String == "https://api.deepseek.com/v1")
        // A key that didn't change keeps its text: the big integer is as it was written.
        #expect(after.contains("\"futureBig\" : 12345678901234567"))
        #expect(try Config.load(from: url).profile(for: "com.apple.mail") == AppProfile(rewriteStyles: ["正式"], noAI: true))
    }

    @Test func aRemovedKeyGoesWithItsComma() throws {
        let text = "{\n  \"a\" : 1,\n  \"b\" : 2,\n  \"c\" : 3\n}"
        #expect(JSONFileText.patched(text, setting: ["a": .number(1), "c": .number(3)], keys: ["b"]) == "{\n  \"a\" : 1,\n  \"c\" : 3\n}")
        #expect(JSONFileText.patched(text, setting: ["a": .number(1), "b": .number(2)], keys: ["c"]) == "{\n  \"a\" : 1,\n  \"b\" : 2\n}")
        #expect(JSONFileText.patched(text, setting: ["a": .number(1), "b": .number(2), "c": .number(3), "d": .bool(true)], keys: ["d"])
                == "{\n  \"a\" : 1,\n  \"b\" : 2,\n  \"c\" : 3,\n  \"d\" : true\n}")
        #expect(JSONFileText.patched("[1]", setting: [:], keys: ["a"]) == nil)
    }

    @Test func typedHostsTakeAddressesAndNeverALookalikesTail() {
        let hosts = AIConfig.typedHosts("use 192.168.1.10 or https://[fe80::1]:8443/v1, not 999.1.1.1 nor exаmple.com (Cyrillic а)")
        #expect(hosts == ["192.168.1.10", "fe80::1"])
        #expect(AIConfig.typedHosts("try [::1] too").contains("::1"))
        #expect(AIConfig.typedHosts("用llm.corp.example作为地址") == ["llm.corp.example"])
        var typed = env()
        typed.typedText = "my server is at 10.0.0.5"
        #expect(try! rows(#"{"changes": [{"key": "openai.baseURL", "value": "https://10.0.0.5/v1"}]}"#, env: typed).first?.edit
                == .baseURL("https://10.0.0.5/v1"))
    }

    @Test func onlyAProfilesOwnRegionLineCounts() {
        let config = """
            [profile work]
            s3 =
              region = eu-north-1
            region = us-east-2
            [profile nested]
            s3 =
              region = eu-west-3
            """
        #expect(AIConfig.awsProfiles(config: config, credentials: nil) == [.init(name: "nested", region: nil), .init(name: "work", region: "us-east-2")])
    }

    @Test func undoGivesTheFileBackByteForByte() throws {
        let url = TestScratch.temporary("aiconfig-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        var base = Config.default
        base.setOrder([OutputLanguage.english, .chinese])
        try base.write(to: url)
        let before = try Data(contentsOf: url)
        // A key added (appProfiles), a list in an object (redaction's words), a list, a switch.
        let applied = try AIConfig.applying([.outputLanguages([.english, OutputLanguage("fr")]), .flag(.typeOut, true),
                                             .app("com.tencent.xinWeChat", .suggestionsInsert(.titleAndLink)), .addWords(["Bluebird"])], at: url)
        #expect(try Data(contentsOf: url) != before)
        _ = try AIConfig.undo(applied, at: url)
        #expect(try Data(contentsOf: url) == before)
    }
}
