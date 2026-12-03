import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// The magic key changed in a sentence (`AIConfig`, owner 2026-12-02): what the sentence is about, the refusal of |,
/// the request's line, the labels, and Settings reading it at once after Apply and Undo (the page posts
/// `allInOneIMEConfigChanged`, the window reads the file again: `SettingsStore.reloadIfChanged`).
struct AIConfigMagicKeyTests {
    func env(chinese: Bool = false, typed: String = "") -> AIConfig.Environment {
        AIConfig.Environment(chinese: chinese, typedText: typed)
    }

    func preview(_ value: Any, config: Config = .default, env: AIConfig.Environment? = nil) throws -> Result<AIConfig.Preview, AIConfig.Failure> {
        let data = try JSONSerialization.data(withJSONObject: ["changes": [["key": "commandTrigger", "value": value]]])
        return AIConfig.preview(try AIConfig.parse(String(decoding: data, as: UTF8.self)), config: config, environment: env ?? self.env())
    }

    // MARK: - What the sentence is about

    /// "the magic key" names the magic key's part, in the interface's languages, and isn't taken for privacy's "key"
    /// (the API keys hidden from the AI); another part named beside it still is.
    @Test func theMagicKeyIsItsOwnPartNotPrivacys() {
        let context = AIConfigPrompt.Context(config: .default)
        func parts(_ text: String) -> [AIConfigPrompt.Part] { AIConfigFit.relevance([text], context: context).parts }
        for sentence in ["use ~ as the magic key", "Use # as the Magic Key", "magic keys: #", "set commandTrigger to #", "把魔法键换成 #",
                         "魔法鍵改成 ~", "マジックキーを # に", "매직 키를 #로", "Magische Taste auf #", "touche magique #", "tecla mágica #"] {
            #expect(parts(sentence) == [.magicKey], "\(sentence): \(parts(sentence))")
        }
        #expect(parts("use # as the magic key and hide phone numbers") == [.magicKey, .privacy])
        #expect(parts("hide the API key") == [.privacy], "privacy's own key")
        #expect(!parts("magical keyboard").contains(.magicKey), "not inside other words")
    }

    /// Already the magic key, as the sentence asks: "already set" (its part is the sentence's).
    @Test func alreadyTheMagicKeyIsAlreadySet() throws {
        var config = Config.default
        config.commandTrigger = "#"
        #expect(try preview("#", config: config, env: env(typed: "use # as the magic key")) == .failure(.alreadySet))
        // A sentence about another setting answered with the magic key as it is: which setting wasn't understood.
        #expect(try preview("#", config: config, env: env(typed: "candidates in a column")) == .failure(.unclearSetting))
    }

    // MARK: - Only the ten

    /// The request field refuses | (Settings' file keeps it, `commandTriggerProblem`); the line says why and lists the ten,
    /// in the interface's language.
    @Test func pipeIsRefusedHereThoughAFileKeepsIt() throws {
        #expect(Config.commandTriggerProblem("|") == nil)
        #expect(Config.offeredCommandTriggerProblem("|") == .notOffered("|"))
        for symbol in Config.commandTriggers { #expect(Config.offeredCommandTriggerProblem(symbol) == nil, "\(symbol)") }
        #expect(Config.offeredCommandTriggerProblem("(") == .typingSymbol("(") && Config.offeredCommandTriggerProblem("ab") == .notASymbol)
        let ten = Config.commandTriggers.joined(separator: " ")
        #expect(Config.CommandTriggerProblem.notOffered("|").message(language: "en") == "| can't be chosen as the magic key any more. These work: \(ten)")
        #expect(Config.CommandTriggerProblem.notOffered("|").message(language: "zh-Hans") == "| 不能再选作魔法键了。可以用：\(ten)")
        let rows = AIConfig.check(try AIConfig.parse(#"{"changes": [{"key": "commandTrigger", "value": "|"}]}"#), config: .default,
                                  environment: env()).rows
        #expect(rows.map { $0.text(language: "en") } == ["✕ Magic key: | can't be chosen as the magic key any more. These work: \(ten)"])
    }

    /// A value that isn't a string is "not one symbol", with the ten.
    @Test func aValueThatIsNotAStringIsNotASymbol() throws {
        let rows = AIConfig.check(try AIConfig.parse(#"{"changes": [{"key": "commandTrigger", "value": 35}]}"#), config: .default,
                                  environment: env(chinese: true)).rows
        #expect(rows.map(\.status) == [.refused(Config.CommandTriggerProblem.notASymbol.message(language: "zh-Hans"))])
    }

    // MARK: - The request

    /// Its line names it, the ten (but for the on-device model, whose schema has them) and the one now; its part alone
    /// offers it in the schema, with the ten.
    @Test func theRequestsLineAndSchema() {
        var config = Config.default
        config.commandTrigger = "%"
        let full = AIConfigPrompt.settings(.init(config: config), compact: false).filter { $0.hasPrefix("commandTrigger:") }
        #expect(full == [##"commandTrigger: the magic key, one symbol: typed at the start of a sentence, it opens the command list — one of "~", "!", "@", "#", "$", "%", "^", "&", "*", "+" — now "%""##])
        let compact = AIConfigPrompt.settings(.init(config: config), compact: true, scope: .init(parts: [.magicKey]))
        #expect(compact == [#"commandTrigger: the magic key, one symbol: typed at the start of a sentence, it opens the command list — now "%""#])
        let schema = AIConfigPrompt.schema(.init(config: config), scope: .init(parts: [.magicKey]))
        let expected = GuidedSchema.object(name: "MagicKey", properties: [
            .init(name: "key", schema: .strings(name: "MagicKeyKey", ["commandTrigger"])),
            .init(name: "value", schema: .strings(name: "MagicKeySymbol", Config.commandTriggers)),
        ])
        #expect(String(describing: schema).contains(String(describing: expected)), "\(schema)")
    }

    /// The labels: the row's, and Undo's for one changed since.
    @Test func itsLabels() {
        let english = AIConfig.Text(chinese: false), chinese = AIConfig.Text(chinese: true)
        #expect(english.label(.commandTrigger) == "Magic key" && chinese.label(.commandTrigger) == "魔法键")
        #expect(english.label(for: .commandTrigger("#")) == "Magic key")
        #expect(english.undone(skipped: [.commandTrigger("@")]) == "Undone; changed since, left as is: Magic key")
    }

    // MARK: - Settings reads it at once

    /// Settings open on the file while the request field applies the magic key: read again (as the window does on the
    /// page's notification), it shows the new one at once and tells its observers; a save of another setting from there
    /// leaves it; Undo puts the old one back, shown as it is read again. A magic key picked in Settings since is left by
    /// Undo, and named.
    @Test func settingsShowsItAtOnceAfterApplyAndUndo() throws {
        let folder = TestScratch.temporary("ai-magic-key-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("config.json")
        try Data(#"{"inputLanguages": ["zh", "en"], "uiLanguage": "en"}"#.utf8).write(to: url)
        let store = SettingsStore(configURL: url)
        let service = SettingsService(store: store, platform: .mac, library: PluginLibrary(directory: folder.appendingPathComponent("plugins")),
                                      secrets: .inMemory())
        var changes = 0
        let observation = store.observe { if $0.contains(.config) { changes += 1 } }
        defer { observation.cancel() }
        #expect(service.document().field("commandTrigger")?.value == .string("@"))

        let now = Date(timeIntervalSince1970: 1_800_000_000)
        guard case let .success(shown) = try preview("#", config: store.config) else { Issue.record("no preview"); return }
        let applied = try AIConfig.applying(shown.edits, at: url, now: now)
        store.reloadIfChanged()
        #expect(store.config.commandTrigger == "#" && changes == 1, "Settings reads \(store.config.commandTrigger)")
        #expect(service.document().field("commandTrigger")?.value == .string("#"), "the magic key card shows it")

        // Another setting saved from Settings: the magic key stays as the request field set it.
        #expect((try? service.set("typeOut", to: .bool(true)).get()) != nil)
        #expect(try Config.load(from: url).commandTrigger == "#")

        let report = try #require(try AIConfig.undoing(applied, at: url, now: now))
        #expect(report.undone == 1 && report.skipped.isEmpty)
        store.reloadIfChanged()
        #expect(store.config.commandTrigger == "@" && service.document().field("commandTrigger")?.value == .string("@"))
        #expect(try Config.load(from: url).typeOut, "Undo leaves the other setting")

        // Picked in Settings after the request field set it: Undo leaves it, and says so.
        let again = try AIConfig.applying(shown.edits, at: url, now: now)
        store.reloadIfChanged()
        #expect((try? service.set("commandTrigger", to: .string("!")).get()) != nil)
        let left = try #require(try AIConfig.undoing(again, at: url, now: now))
        #expect(left.undone == 0 && left.skipped == [.commandTrigger("@")])
        #expect(try Config.load(from: url).commandTrigger == "!", "Settings' pick kept")
    }
}
