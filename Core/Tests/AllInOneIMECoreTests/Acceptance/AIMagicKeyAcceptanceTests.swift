import Foundation
import Testing
@testable import AllInOneIMECore

// Settings → Common's "Say what to change" (the request field, `AIConfig`) changes the magic key (`Config.commandTrigger`):
// the owner's decision of 2026-12-02. Acceptance tests written from the owner's words by an author other than the
// implementation's (whose changes don't edit them).
//
// The owner's spec, the points seen here:
//   1. A sentence such as "把魔法键换成 #" or "use ~ as the magic key" gives a preview: a row, old → new, for the magic key,
//      as for the other settings. The model's answer names it "commandTrigger", its value a string.
//   2. The AI sets it only to one of the ten symbols (`Config.commandTriggers`: ~ ! @ # $ % ^ & * +). Anything else (the
//      symbols typing needs, letters, digits, a space, nothing, two characters, another script's, and | though an older
//      config may hold it) is refused with a clear message ending with the ten after a colon, as
//      `Config.CommandTriggerProblem.message(language:)` ends, in the interface language (Chinese and English): the one
//      line shown instead of a preview (`AIConfig.failureLine`), nothing applied.
//   3. Applying the preview (`AIConfig.apply`; the Settings page's `applying`) sets the magic key at once; undo (the
//      edits `apply` hands back; the page's `undoing`) puts the old one back. Set to what it is already: "already set"
//      (`.alreadySet`), as for the other settings. A value that isn't a string (a number, true or false, a list, null) is
//      refused or not understood, never applied.
//   4. The request (`AIConfigPrompt`) names the setting, the ten symbols and its current value, so the model can answer.
//      And, from 1: the on-device model, held to a schema, can write only what the schema offers, so the schema it is
//      given for the owner's sentences offers "commandTrigger" with exactly the ten.
//   5. Sync through iCloud is as it was: not seen here.
//
// Nothing here goes out or reads the user's config: the on-device model is a stub (`AICAppleStub`), every config file a
// temporary one (`AIC.tempConfig`).

struct AIMagicKeyAcceptanceTests {
    /// The ten symbols, in the number row's order.
    static let ten = MagicKeyRowAcceptanceTests.choosable
    /// What the request field refuses: what Settings refuses, and | (an older config's, never chosen).
    static let refused = MagicKeyRowAcceptanceTests.refused + ["|"]
    /// The owner's two sentences: the symbol each asks for, and whether the interface is in Chinese.
    static let sentences: [(sentence: String, symbol: String, chinese: Bool)] = [
        ("把魔法键换成 #", "#", true), ("use ~ as the magic key", "~", false),
    ]

    // MARK: 1. A preview row, old → new

    /// Each of the owner's sentences, asked through the service as the Settings page asks it, comes back as a preview of one
    /// row: the magic key, as Settings labels it, old → new.
    @Test func theOwnersSentencesGiveAPreviewRowOldToNew() async throws {
        for (sentence, symbol, chinese) in Self.sentences {
            let config = AIC.base
            #expect(config.commandTrigger == "@")
            let apple = AICAppleStub([AIC.answer([("commandTrigger", symbol)])])
            let answer = try await AIC.service(apple).ask(sentence, context: AIC.context(config))
            let env = AIC.env(chinese: chinese, typed: sentence)
            let proposal = try AIConfig.parse(answer.text)
            guard case let .success(preview) = AIConfig.preview(proposal, config: config, environment: env) else {
                let result = AIConfig.preview(proposal, config: config, environment: env)
                Issue.record("\(sentence): no preview (\(result)): \(Self.line(answer.text, config: config, env: env) ?? "")")
                continue
            }
            #expect(preview.rows.count == 1 && preview.edits.count == 1, "\(sentence): \(preview.rows)")
            let row = try #require(preview.rows.first)
            #expect(row.status == .change && row.key == "commandTrigger", "\(sentence): \(row)")
            #expect(row.old == "@" && row.new == symbol, "\(sentence): \(row.old ?? "-") → \(row.new ?? "-")")
            #expect(row.label == (chinese ? "魔法键" : "Magic key"), "\(sentence): labelled \(row.label)")
            #expect(row.text(language: env.language) == (chinese ? "魔法键：@ → #" : "Magic key: @ → ~"),
                    "\(sentence): shown as \(row.text(language: env.language))")
        }
    }

    // MARK: 2. Only the ten

    /// Each of the ten is previewed, one row old → new, and applied: the magic key is then that symbol and nothing else
    /// changed; from @, from another of the ten and from an older |; with the interface in English and in Chinese.
    @Test func eachOfTheTenIsPreviewedAndApplied() throws {
        for chinese in [false, true] {
            let env = AIC.env(chinese: chinese)
            for symbol in Self.ten {
                for before in ["@", symbol == "~" ? "#" : "~", "|"] where before != symbol {
                    let what = "\(chinese ? "zh" : "en"): \(before) → \(symbol)"
                    var config = AIC.base
                    config.commandTrigger = before
                    guard case let .success(preview) = try AIC.preview([("commandTrigger", symbol)], config: config, env: env) else {
                        Issue.record("\(what): no preview: \(Self.line(AIC.answer([("commandTrigger", symbol)]), config: config, env: env) ?? "")")
                        continue
                    }
                    #expect(preview.rows.count == 1 && preview.edits.count == 1 && preview.rows.allSatisfy { $0.status == .change },
                            "\(what): \(preview.rows)")
                    #expect(preview.rows.first?.old == before && preview.rows.first?.new == symbol, "\(what): \(preview.rows)")
                    var applied = config
                    AIConfig.apply(preview.edits, to: &applied)
                    var expected = config
                    expected.commandTrigger = symbol
                    #expect(applied.commandTrigger == symbol, "\(what): applied as \(applied.commandTrigger)")
                    #expect(applied == expected, "\(what): something else changed")
                }
            }
        }
    }

    /// Everything else is refused: no preview; the one line shown instead names the magic key, is in the interface's
    /// language, and ends with exactly the ten after a colon; nothing to apply.
    @Test func everythingElseIsRefusedWithTheTenInOneLine() throws {
        for chinese in [false, true] {
            let env = AIC.env(chinese: chinese)
            var config = AIC.base
            config.commandTrigger = "$"
            for value in Self.refused {
                let what = "\(chinese ? "zh" : "en"): \(String(reflecting: value))"
                let proposal = try AIConfig.parse(AIC.answer([("commandTrigger", value)]))
                let result = AIConfig.preview(proposal, config: config, environment: env)
                #expect(result == .failure(.notAllowed), "\(what): \(result)")
                let rows = AIConfig.check(proposal, config: config, environment: env).rows
                #expect(rows.count == 1 && rows.allSatisfy { $0.isRefused && $0.edit == nil }, "\(what): \(rows)")
                let line = AIConfig.failureLine(.notAllowed, proposal: proposal, config: config, environment: env)
                let listed = MagicKeyRowAcceptanceTests.listedSymbols(line)
                #expect(listed.count == 10 && Set(listed) == Set(Self.ten), "\(what): lists \(listed) in \(line)")
                #expect(!line.contains("\n"), "\(what): more than one line: \(line)")
                // In the interface's language: Chinese with the interface in Chinese, none in English (but the value).
                let words = value.isEmpty ? line : line.replacingOccurrences(of: value, with: "")
                #expect(Self.hasHan(words) == chinese, "\(what): \(line)")
                #expect(chinese ? line.contains("魔法键") : line.lowercased().contains("magic key"), "\(what): \(line)")
            }
        }
    }

    /// Beside another change, a refused magic key is refused in a row of its own that says which symbols work (the ten),
    /// as any refused part is; the other change still applies, and the magic key stays as it was.
    @Test func aRefusedMagicKeyBesideAnotherChangeIsRefusedInItsRow() throws {
        for chinese in [false, true] {
            let env = AIC.env(chinese: chinese)
            for value in ["|", "(", "a", "＠", "##", ""] {
                let what = "\(chinese ? "zh" : "en"): \(String(reflecting: value))"
                let changes: [(String, Any)] = [("commandTrigger", value), ("candidateLayout", "vertical")]
                let preview = try #require(try? AIC.preview(changes, env: env).get(), "\(what): no preview")
                #expect(preview.edits == [.candidateLayout(.vertical)], "\(what): \(preview.edits)")
                let row = try #require(preview.rows.first { $0.key == "commandTrigger" }, "\(what): no row: \(preview.rows)")
                #expect(row.isRefused && row.edit == nil, "\(what): \(row)")
                let listed = MagicKeyRowAcceptanceTests.listedSymbols(row.text(language: env.language))
                #expect(listed.count == 10 && Set(listed) == Set(Self.ten), "\(what): lists \(listed) in \(row.text(language: env.language))")
                var config = AIC.base
                AIConfig.apply(preview.edits, to: &config)
                #expect(config.commandTrigger == AIC.base.commandTrigger && config.candidateLayout == .vertical, "\(what)")
            }
        }
    }

    // MARK: 3. Applied at once, undone, already set; never a value that isn't a string

    /// Applied in memory, the magic key is the new one, and the edits `apply` hands back put the old one back (an older |
    /// too). Applied as the Settings page applies it (`applying`, the config file), the file holds the new one at once, as
    /// Settings reads it, every other setting as it was; undo (`undoing`) puts the old one back. With another change
    /// beside it, both apply and both are undone.
    @Test func applyingSetsItAtOnceAndUndoPutsTheOldOneBack() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        for (before, symbol) in [("@", "#"), ("|", "!"), ("^", "+"), ("+", "@")] {
            for alsoLayout in [false, true] {
                let what = "\(before) → \(symbol)\(alsoLayout ? " with the layout" : "")"
                var config = AIC.base
                config.commandTrigger = before
                let changes: [(String, Any)] = [("commandTrigger", symbol)] + (alsoLayout ? [("candidateLayout", "vertical")] : [])
                guard case let .success(preview) = try AIC.preview(changes, config: config) else {
                    Issue.record("\(what): no preview: \(Self.line(AIC.answer(changes), config: config, env: AIC.env()) ?? "")")
                    continue
                }
                #expect(preview.edits.count == changes.count, "\(what): \(preview.rows)")
                var expected = config
                expected.commandTrigger = symbol
                if alsoLayout { expected.candidateLayout = .vertical }

                // In memory.
                var applied = config
                let undo = AIConfig.apply(preview.edits, to: &applied)
                #expect(applied == expected, "\(what): applied as \(applied.commandTrigger)")
                AIConfig.apply(undo, to: &applied)
                #expect(applied == config, "\(what): undone as \(applied.commandTrigger)")

                // The config file, as the Settings page applies and undoes.
                let url = try AIC.tempConfig(config)
                defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
                let done = try AIConfig.applying(preview.edits, at: url, now: now)
                let written = try Config.load(from: url)
                #expect(written.commandTrigger == symbol, "\(what): the file has \(written.commandTrigger)")
                #expect(SettingsStore(configURL: url).config.commandTrigger == symbol, "\(what): Settings reads it otherwise")
                #expect(try written == AIC.roundTrip(expected), "\(what): the file differs otherwise")
                let report = try #require(try AIConfig.undoing(done, at: url, now: now), "\(what): nothing to undo")
                #expect(report.undone == changes.count && report.skipped.isEmpty, "\(what): \(report)")
                let undone = try Config.load(from: url)
                #expect(undone.commandTrigger == before, "\(what): undone as \(undone.commandTrigger)")
                #expect(try undone == AIC.roundTrip(config), "\(what): undo left the file otherwise")
            }
        }
    }

    /// Set to what it is already, as the owner's sentences put it: "already set", as for any other setting; nothing to
    /// apply.
    @Test func settingItToWhatItIsIsAlreadySet() throws {
        for chinese in [false, true] {
            for symbol in Self.ten {
                let sentence = chinese ? "把魔法键换成 \(symbol)" : "use \(symbol) as the magic key"
                let env = AIC.env(chinese: chinese, typed: sentence)
                var config = AIC.base
                config.commandTrigger = symbol
                let result = try AIC.preview([("commandTrigger", symbol)], config: config, env: env)
                #expect(result == .failure(.alreadySet), "\(sentence): \(result)")
                let line = Self.line(AIC.answer([("commandTrigger", symbol)]), config: config, env: env)
                #expect(line == (chinese ? "已经是这样设置的了" : "Already set that way"), "\(sentence): \(line ?? "previewed")")
            }
        }
    }

    /// A value that isn't a string (a number, even #'s code; true or false; a list, even of #; null; an object) is refused or
    /// not understood: never previewed, never applied. The same answer with the string "#" is.
    @Test func aValueThatIsNotAStringIsNeverApplied() throws {
        var config = AIC.base
        config.commandTrigger = "%"
        let values: [Any] = [35, 1, 0, 1.5, -1, true, false, ["#"], ["~", "!"], [String](), NSNull(), ["symbol": "#"]]
        for chinese in [false, true] {
            let env = AIC.env(chinese: chinese)
            let control = try AIC.preview([("commandTrigger", "#")], config: config, env: env)
            #expect((try? control.get())?.edits.count == 1, "the string \"#\" isn't applied: \(control)")
            for value in values {
                let what = "\(chinese ? "zh" : "en"): \(String(describing: value))"
                switch try AIC.preview([("commandTrigger", value)], config: config, env: env) {
                case let .success(preview):
                    Issue.record("\(what): previewed: \(preview.rows)")
                case let .failure(failure):
                    #expect(failure == .notAllowed || failure == .notUnderstood, "\(what): \(failure)")
                }
                let rows = AIConfig.check(try AIConfig.parse(AIC.answer([("commandTrigger", value)])), config: config, environment: env).rows
                #expect(rows.allSatisfy { $0.edit == nil }, "\(what): \(rows)")
            }
        }
    }

    // MARK: 4. The request

    /// The request as a provider gets it (not compact) lists the magic key: its line names "commandTrigger", each of the
    /// ten symbols, and the value now (an older | as it is); | isn't offered.
    @Test func theRequestNamesTheMagicKeyTheTenAndItsValue() throws {
        for current in ["^", "@", "|"] {
            var config = AIC.base
            config.commandTrigger = current
            let system = AIConfigPrompt.request("use # as the magic key", context: AIC.context(config)).system.map(\.text).joined()
            let line = try #require(system.split(separator: "\n").map(String.init).first { $0.hasPrefix("- commandTrigger:") },
                                    "now \(current): no line for commandTrigger among the settings")
            for symbol in Self.ten { #expect(line.contains(symbol), "now \(current): \(symbol) isn't offered: \(line)") }
            #expect(line.contains("now \"\(current)\"") || line.contains("now \(current)"), "now \(current): not shown: \(line)")
            if current != "|" { #expect(!line.contains("|"), "| is offered: \(line)") }
        }
    }

    /// The on-device model is held to a schema and can write only what it offers: for each of the owner's sentences, the
    /// schema the service gives it offers "commandTrigger" with exactly the ten as its values, and the instructions name
    /// it.
    @Test func theOnDeviceModelIsOfferedTheMagicKeyWithTheTen() async throws {
        for (sentence, symbol, _) in Self.sentences {
            let apple = AICAppleStub([AIC.answer([("commandTrigger", symbol)])])
            _ = try await AIC.service(apple).ask(sentence, context: AIC.context(AIC.base))
            let call = try #require(apple.calls.first, "\(sentence): the on-device model wasn't asked")
            let schema = try #require(call.schema, "\(sentence): no schema")
            let values = Self.valueSchemas(for: "commandTrigger", in: schema)
            #expect(values.count == 1, "\(sentence): commandTrigger offered \(values.count) times")
            for value in values {
                guard case let .strings(_, symbols) = value else {
                    Issue.record("\(sentence): its value isn't one of the ten: \(value)")
                    continue
                }
                #expect(symbols.count == 10 && Set(symbols) == Set(Self.ten), "\(sentence): offers \(symbols)")
            }
            #expect(call.request.instructions.contains("commandTrigger"), "\(sentence): the instructions don't name it")
        }
    }

    // MARK: Helpers

    /// The one line the request field shows for `answer` instead of a preview; nil when it is previewed.
    static func line(_ answer: String, config: Config, env: AIConfig.Environment) -> String? {
        MagicKeyRowAcceptanceTests.requestRefusal(answer, config: config, env: env)
    }

    static func hasHan(_ text: String) -> Bool { text.range(of: #"\p{Han}"#, options: .regularExpression) != nil }

    /// The value schemas of every change in `schema` whose key may be `key`.
    static func valueSchemas(for key: String, in schema: GuidedSchema) -> [GuidedSchema] {
        switch schema {
        case let .object(_, properties):
            var found: [GuidedSchema] = []
            if case let .strings(_, keys)? = properties.first(where: { $0.name == "key" })?.schema, keys.contains(key),
               let value = properties.first(where: { $0.name == "value" })?.schema {
                found.append(value)
            }
            return found + properties.flatMap { valueSchemas(for: key, in: $0.schema) }
        case let .choice(_, choices):
            return choices.flatMap { valueSchemas(for: key, in: $0) }
        case let .array(item, _, _), let .optional(item):
            return valueSchemas(for: key, in: item)
        case .strings, .string, .bool, .number:
            return []
        }
    }
}
