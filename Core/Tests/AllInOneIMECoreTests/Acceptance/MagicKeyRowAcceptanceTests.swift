import Foundation
import Testing
@testable import AllInOneIMECore

// The magic key is the whole Mac number row (owner, 2026-12-01; #237): the core's half. The acceptance tests, written
// from the owner's words by an author other than the implementation's (whose changes don't edit them).
//
// The owner's spec, the points seen here:
//   3. The magic key can be exactly ~ ! @ # $ % ^ & * + (`Config.commandTriggers`); @ is the default.
//   4. A config holding an older value, |, keeps it: it is read as |, written back as |, shown by Settings as |, sent to
//      iCloud as |; never reset to @ nor rewritten. It isn't one of the ten, but it is still a valid magic key.
//   5. ! $ ^ (new in 0.7.7) are taken everywhere the older symbols (~ @ # % & * +) are: the config file, the check
//      (`Config.validCommandTrigger`, `commandTriggerProblem`), Settings' field (`SettingsService`), sync through
//      iCloud (`ICloudSync.problem`, `applying`, `values`) and the request field ("Say what to change", `AIConfig`), which
//      changes the magic key since the owner's decision of 2026-12-02: there each of the ten, new or older, is previewed
//      and applied alike (the on-device model a stub; AIMagicKeyAcceptanceTests has the rest of that decision). Typed at
//      a sentence's start, each opens the command list. Everything else is refused, with a message that lists the ten
//      symbols that work: ( ) _ and the other symbols typing needs, letters, digits, a space, nothing, two characters,
//      another script's; the request field refuses | too (kept in a config that has it, never chosen there).
// Not seen here: the Settings window as drawn (the row of keys, its legends, the dimmed keys, VoiceOver's names), which
// is the Mac's (MagicKeyRowMacAcceptanceTests).
//
// Nothing here reads the user's config: every file is in a folder of the test's own.

struct MagicKeyRowAcceptanceTests {
    /// The ten symbols the magic key can be, left to right on the number row.
    static let choosable = ["~", "!", "@", "#", "$", "%", "^", "&", "*", "+"]
    /// New in 0.7.7.
    static let added = ["!", "$", "^"]
    /// Those an earlier version offered already.
    static let older = ["~", "@", "#", "%", "&", "*", "+"]
    /// What can't be the magic key: ( ) _ (on the row, dimmed), every other symbol typing needs, letters, digits, a space,
    /// nothing, two characters, characters outside ASCII.
    static let refused = [
        "(", ")", "_",
        "'", "`", "-", "=", "[", "]", ",", ".", ":", ";", "/", "\\", "?", "\"", "<", ">", "{", "}",
        "a", "Z", "m", "0", "1", "9", " ", "", "~~", "!$", "@a", "＠", "！", "中", "é", "\n", "\t",
    ]

    // MARK: 3. The ten, and the default

    /// "The choosable magic keys are exactly ~ ! @ # $ % ^ & * +": the list the row and the messages are made from, in the
    /// row's order, each one valid.
    @Test func theMagicKeyCanBeExactlyTheTenSymbols() {
        #expect(Config.commandTriggers == Self.choosable, "\(Config.commandTriggers)")
        for symbol in Self.choosable {
            #expect(Config.validCommandTrigger(symbol), "\(symbol) isn't a valid magic key")
            #expect(Config.commandTriggerProblem(symbol) == nil, "\(symbol) is refused")
        }
    }

    /// "@ is the default": a new config, and a file that names none.
    @Test func atSignIsTheDefault() throws {
        #expect(Config.default.commandTrigger == "@")
        let empty = try JSONDecoder().decode(Config.self, from: Data("{}".utf8))
        #expect(empty.commandTrigger == "@")
    }

    // MARK: 4. An older | is kept

    /// "A config holding an old value such as | keeps it": read as |, valid, not one of the ten; written again (JSON, the
    /// config file) as |; set in memory, kept.
    @Test func anOlderPipeLoadsAndIsWrittenBackAsIs() throws {
        #expect(Config.validCommandTrigger("|"), "| is no longer valid")
        #expect(Config.commandTriggerProblem("|") == nil, "| is refused")
        #expect(!Config.commandTriggers.contains("|"), "| is offered among the symbols")

        let decoded = try JSONDecoder().decode(Config.self, from: Data(#"{"commandTrigger": "|"}"#.utf8))
        #expect(decoded.commandTrigger == "|", "a file's | is read as \(decoded.commandTrigger)")
        let encoded = try JSONEncoder().encode(decoded)
        let object = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect(object["commandTrigger"] as? String == "|", "| isn't written back: \(object["commandTrigger"] ?? "nothing")")
        #expect(try JSONDecoder().decode(Config.self, from: encoded).commandTrigger == "|")

        var set = Config.default
        set.commandTrigger = "|"
        #expect(set.commandTrigger == "|", "| set is \(set.commandTrigger)")

        let folder = try Self.folder("pipe-file")
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("config.json")
        try Data(#"{"inputLanguages":["zh","en"],"commandTrigger":"|"}"#.utf8).write(to: file)
        let loaded = try Config.load(from: file)
        #expect(loaded.commandTrigger == "|", "the file's | is loaded as \(loaded.commandTrigger)")
        let again = folder.appendingPathComponent("again.json")
        try loaded.write(to: again)
        #expect(try Config.load(from: again).commandTrigger == "|", "| isn't kept through a save")
        #expect(Self.fileTrigger(again) == "|", "the saved file says \(Self.fileTrigger(again) ?? "nothing")")
    }

    /// Settings shows | as the magic key, and saving (nothing changed, or another setting changed) leaves it in the file;
    /// the file read again is still |.
    @Test func settingsShowsAnOlderPipeAndNeverRewritesIt() throws {
        let (service, store, file) = try Self.settings(language: "en", trigger: "|")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        #expect(store.config.commandTrigger == "|", "Settings reads | as \(store.config.commandTrigger)")
        let field = try #require(service.document().field("commandTrigger"), "no commandTrigger field")
        #expect(field.value == .string("|"), "the magic key is shown as \(String(describing: field.value))")

        store.save()
        #expect(Self.fileTrigger(file) == "|", "a save with nothing changed rewrote it: \(Self.fileTrigger(file) ?? "nothing")")
        let other = service.set("typeOut", to: .bool(!store.config.typeOut))
        #expect((try? other.get()) != nil, "another setting couldn't be changed: \(other)")
        #expect(Self.fileTrigger(file) == "|", "saving another setting rewrote it: \(Self.fileTrigger(file) ?? "nothing")")
        #expect(try Config.load(from: file).commandTrigger == "|")
        #expect(SettingsStore(configURL: file).config.commandTrigger == "|", "Settings opened again reads it otherwise")
        #expect(service.document().field("commandTrigger")?.value == .string("|"))
    }

    /// Sync through iCloud sends | as it is, not @.
    @Test func syncSendsAnOlderPipeAsItIs() {
        var config = Config.default
        config.commandTrigger = "|"
        let values = ICloudSync.values(of: config, in: Set(ICloudSync.Category.allCases))
        #expect(values["commandTrigger"] == .string("|"), "sent as \(String(describing: values["commandTrigger"]))")
    }

    // MARK: 5. ! $ ^ taken where the older symbols are

    /// The config file: each read, written and read back, as each older symbol is.
    @Test func theNewSymbolsLoadAndSaveLikeTheOlderOnes() throws {
        let folder = try Self.folder("new-symbols-file")
        defer { try? FileManager.default.removeItem(at: folder) }
        for symbol in Self.added + Self.older {
            #expect(Config.validCommandTrigger(symbol), "\(symbol) isn't valid")
            #expect(Config.commandTriggerProblem(symbol) == nil, "\(symbol) is refused")
            let json = try JSONSerialization.data(withJSONObject: ["commandTrigger": symbol])
            #expect(try JSONDecoder().decode(Config.self, from: json).commandTrigger == symbol, "\(symbol) isn't read")
            var config = Config.default
            config.commandTrigger = symbol
            #expect(config.commandTrigger == symbol, "\(symbol) isn't kept when set")
            let file = folder.appendingPathComponent("config-\(symbol.unicodeScalars.first?.value ?? 0).json")
            try config.write(to: file)
            #expect(try Config.load(from: file).commandTrigger == symbol, "\(symbol) isn't read back from the file")
        }
    }

    /// Settings' field takes each, saved to the file and shown, as it takes the older ones (with the interface in English
    /// and in Chinese).
    @Test func settingsTakesTheNewSymbolsLikeTheOlderOnes() throws {
        for language in ["en", "zh"] {
            let (service, store, file) = try Self.settings(language: language, trigger: nil)
            defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
            // Each differs from the one before it: every one is a change.
            for symbol in Self.added + Self.older + ["!"] {
                let result = service.set("commandTrigger", to: .string(symbol))
                #expect((try? result.get()) != nil, "\(language): \(symbol) refused: \(result)")
                #expect(store.config.commandTrigger == symbol, "\(language): \(symbol) set is \(store.config.commandTrigger)")
                #expect(service.document().field("commandTrigger")?.value == .string(symbol), "\(language): \(symbol) not shown")
                #expect(try Config.load(from: file).commandTrigger == symbol, "\(language): \(symbol) not saved")
            }
        }
    }

    /// Sync through iCloud: a value from another Mac is checked as Settings checks it, and goes in; this Mac's goes out.
    @Test func syncTakesTheNewSymbolsLikeTheOlderOnes() {
        #expect(ICloudSync.category(of: "commandTrigger") == .settings, "the magic key doesn't sync with the settings")
        let env = ICloudSync.Environment()
        for symbol in Self.added + Self.older {
            #expect(ICloudSync.problem("commandTrigger", .string(symbol), environment: env) == nil, "\(symbol) refused from iCloud")
            var base = Config.default
            base.commandTrigger = symbol == "~" ? "#" : "~"
            let result = ICloudSync.applying(["commandTrigger": .string(symbol)], to: base, environment: env)
            #expect(result.config.commandTrigger == symbol, "\(symbol) from iCloud is \(result.config.commandTrigger)")
            #expect(result.applied.contains("commandTrigger") && result.rejected.isEmpty, "\(symbol): \(result.rejected)")
            var mine = Config.default
            mine.commandTrigger = symbol
            #expect(ICloudSync.values(of: mine, in: [.settings])["commandTrigger"] == .string(symbol), "\(symbol) isn't sent")
        }
    }

    /// The request field ("Say what to change"): the model's answer that sets the magic key to one of the new symbols
    /// comes to what the same answer with an older symbol comes to, and since the owner's decision of 2026-12-02 that is
    /// previewed and applied, for every one of the ten, through the service as Settings asks it, the on-device model a
    /// stub (`AICAppleStub`): nothing goes out.
    @Test func theRequestFieldTreatsTheNewSymbolsLikeTheOlderOnes() async throws {
        var outcomes: [String: String] = [:]
        for symbol in Self.added + Self.older {
            var config = AIC.base
            config.commandTrigger = symbol == "~" ? "#" : "~"
            let apple = AICAppleStub([AIC.answer([("commandTrigger", symbol)])])
            let answer = try await AIC.service(apple).ask("use \(symbol) as the magic key", context: AIC.context(config))
            outcomes[symbol] = Self.requestOutcome(answer.text, symbol: symbol, config: config)
        }
        #expect(Set(outcomes.keys) == Set(Self.choosable), "asked for \(outcomes.keys.sorted())")
        let reference = try #require(outcomes["%"])
        // The request field changes the magic key (owner, 2026-12-02): every symbol is previewed and applied alike.
        #expect(reference == "applied", "the request field answers \(reference) for %")
        for symbol in Self.added {
            #expect(outcomes[symbol] == "applied", "\(symbol): \(outcomes[symbol] ?? "-"); % (older): \(reference)")
        }
        for symbol in Self.older {
            #expect(outcomes[symbol] == "applied", "older \(symbol): \(outcomes[symbol] ?? "-"); %: \(reference)")
        }
    }

    /// The request field refuses what Settings refuses, and | as well (an older config keeps it; it is never chosen): the
    /// one line shown instead of a preview says which symbols work, exactly the ten, with the interface in English and in
    /// Chinese; the magic key stays as it was. Through the service, the on-device model a stub: nothing goes out.
    @Test func theRequestFieldRefusesEverythingElseWithTheSymbolsThatWork() async throws {
        var config = AIC.base
        config.commandTrigger = "^"
        for value in Self.refused + ["|"] {
            let shown = String(reflecting: value)
            let apple = AICAppleStub([AIC.answer([("commandTrigger", value)])])
            let answer = try await AIC.service(apple).ask("use \(value) as the magic key", context: AIC.context(config))
            for chinese in [false, true] {
                let language = chinese ? "zh" : "en"
                guard let line = Self.requestRefusal(answer.text, config: config, env: AIC.env(chinese: chinese)) else {
                    Issue.record("\(language): \(shown) was previewed")
                    continue
                }
                let listed = Self.listedSymbols(line)
                #expect(listed.count == 10 && Set(listed) == Set(Self.choosable), "\(language): \(shown): lists \(listed) in \(line)")
            }
        }
    }

    /// Typed at a sentence's start, each new symbol, as the magic key, opens the command list (English typed, and Chinese
    /// with nothing composed), and a command is picked from it as with @.
    @Test func typingANewMagicKeyOpensTheCommandList() {
        for symbol in Self.added {
            for input in [Language.english, .chinese] {
                let composer = Self.composer(trigger: symbol, input: input)
                let response = composer.handleKeyDown(k(symbol))
                #expect(response.handled, "\(symbol) (\(input)) not taken")
                #expect(composer.draft == symbol, "\(symbol) (\(input)): draft \(composer.draft)")
                #expect(!composer.paletteMatches.isEmpty, "\(symbol) (\(input)) opened no command list")
            }
            let composer = Self.composer(trigger: symbol, input: .english)
            for key in [symbol, "i", "m"] { _ = composer.handleKeyDown(k(key)) }
            #expect(composer.paletteQuery == "im", "\(symbol): query \(composer.paletteQuery)")
            _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.tab, characters: "\t"))
            #expect(composer.draft == "\(symbol)improve ", "\(symbol): draft \(composer.draft)")
            #expect(composer.draftCommand == .improve, "\(symbol): \(String(describing: composer.draftCommand))")
        }
    }

    /// With @ the magic key, ! $ ^ typed in English stay ordinary text: no command list.
    @Test func theNewSymbolsAreOrdinaryTextWhenNotTheMagicKey() {
        for symbol in Self.added {
            let composer = Self.composer(trigger: "@", input: .english)
            let response = composer.handleKeyDown(k(symbol))
            #expect(!response.handled && composer.draft.isEmpty && composer.paletteMatches.isEmpty, "\(symbol) with @")
        }
    }

    /// Everything else is refused, and the message says which symbols work: exactly the ten (English and Chinese). A file
    /// that holds one is read as @.
    @Test func everythingElseIsRefusedWithTheSymbolsThatWork() throws {
        for value in Self.refused {
            let shown = String(reflecting: value)
            #expect(!Config.validCommandTrigger(value), "\(shown) is valid")
            let problem = try #require(Config.commandTriggerProblem(value), "\(shown) isn't refused")
            for language in ["en", "zh"] {
                let listed = Self.listedSymbols(problem.message(language: language))
                #expect(listed.count == 10 && Set(listed) == Set(Self.choosable),
                        "\(shown) (\(language)): lists \(listed) in \(problem.message(language: language))")
            }
            let json = try JSONSerialization.data(withJSONObject: ["commandTrigger": value])
            #expect(try JSONDecoder().decode(Config.self, from: json).commandTrigger == "@", "\(shown) in a file isn't @")
        }
    }

    /// Settings' field refuses each, saying which symbols work (exactly the ten), and the magic key stays as it was.
    @Test func settingsRefusesEverythingElseWithTheSymbolsThatWork() throws {
        for language in ["en", "zh"] {
            let (service, store, file) = try Self.settings(language: language, trigger: "^")
            defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
            for value in Self.refused {
                let shown = String(reflecting: value)
                guard case let .failure(problem) = service.set("commandTrigger", to: .string(value)) else {
                    Issue.record("\(language): \(shown) was taken")
                    continue
                }
                #expect(problem.code == .badValue && problem.field == "commandTrigger", "\(language): \(shown): \(problem)")
                let listed = Self.listedSymbols(problem.message)
                #expect(listed.count == 10 && Set(listed) == Set(Self.choosable),
                        "\(language): \(shown): lists \(listed) in \(problem.message)")
                #expect(store.config.commandTrigger == "^", "\(language): \(shown) changed it to \(store.config.commandTrigger)")
            }
            #expect(try Config.load(from: file).commandTrigger == "^", "\(language): the file's magic key changed")
        }
    }

    /// Sync through iCloud refuses the same values: the magic key here is left as it was.
    @Test func syncRefusesEverythingElse() {
        let env = ICloudSync.Environment()
        var base = Config.default
        base.commandTrigger = "$"
        for value in Self.refused {
            let shown = String(reflecting: value)
            #expect(ICloudSync.problem("commandTrigger", .string(value), environment: env) != nil, "\(shown) taken from iCloud")
            let result = ICloudSync.applying(["commandTrigger": .string(value)], to: base, environment: env)
            #expect(result.config.commandTrigger == "$", "\(shown) from iCloud changed it to \(result.config.commandTrigger)")
        }
    }

    // MARK: Helpers

    static func composer(trigger: String, input: Language) -> Composer {
        let composer = Composer(engine: FakeEngine(), actionKey: .enter)
        composer.inputLanguages = [.chinese, .english]
        composer.setInputMode(input)
        composer.commands = Command.builtins
        composer.commandTrigger = trigger
        composer.characterBeforeCaret = { nil }
        return composer
    }

    /// The symbols a refusal lists as the ones that work: what follows its last colon (`:` or `：`), split at spaces.
    static func listedSymbols(_ message: String) -> [String] {
        let colon = [message.range(of: ": ", options: .backwards), message.range(of: "：", options: .backwards)]
            .compactMap { $0 }.max { $0.upperBound < $1.upperBound }
        guard let colon else { return [] }
        return message[colon.upperBound...].split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// What the request field's answer comes to: previewed and applied (the magic key then `symbol`), or why not.
    static func requestOutcome(_ answer: String, symbol: String, config: Config) -> String {
        let proposal: AIConfig.Proposal
        do {
            proposal = try AIConfig.parse(answer)
        } catch {
            return "unreadable: \(error)"
        }
        switch AIConfig.preview(proposal, config: config, environment: AIC.env()) {
        case let .success(preview):
            var applied = config
            _ = AIConfig.apply(preview.edits, to: &applied)
            return applied.commandTrigger == symbol ? "applied" : "previewed, applied as \(applied.commandTrigger)"
        case let .failure(failure):
            return "no preview: \(failure)"
        }
    }

    /// The one line the request field shows for `answer` instead of a preview, as the Settings page reads it (an answer it
    /// can't read is not understood; `AIConfig.failureLine`); nil when it is previewed.
    static func requestRefusal(_ answer: String, config: Config, env: AIConfig.Environment) -> String? {
        let proposal = try? AIConfig.parse(answer)
        let outcome = proposal.map { AIConfig.preview($0, config: config, environment: env) } ?? .failure(.notUnderstood)
        guard case let .failure(failure) = outcome else { return nil }
        return AIConfig.failureLine(failure, proposal: proposal, config: config, environment: env)
    }

    /// A Settings service on a config file of its own: the interface in `language`, the magic key `trigger` (nil: none
    /// written, @).
    static func settings(language: String, trigger: String?) throws -> (SettingsService, SettingsStore, URL) {
        let folder = try folder("settings-\(language)")
        let file = folder.appendingPathComponent("config.json")
        var object: [String: Any] = ["inputLanguages": ["zh", "en"], "uiLanguage": language]
        if let trigger { object["commandTrigger"] = trigger }
        try JSONSerialization.data(withJSONObject: object).write(to: file)
        let store = SettingsStore(configURL: file)
        let library = PluginLibrary(directory: folder.appendingPathComponent("plugins"))
        return (SettingsService(store: store, platform: .mac, library: library, secrets: .inMemory()), store, file)
    }

    static func folder(_ name: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("magic-key-row-\(name)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// The magic key as the file at `url` holds it (nil: none written, or no file).
    static func fileTrigger(_ url: URL) -> String? {
        guard let data = try? Data(contentsOf: url),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        return object["commandTrigger"] as? String
    }
}
