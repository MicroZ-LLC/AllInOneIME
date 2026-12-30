import Foundation
import Testing

struct ScriptMakerPageTests {
    static let output = Result { try SettingsOffMainTests.run("script") }

    private func lines() throws -> [String] { try Self.output.get().split(separator: "\n").map(String.init) }

    @Test func withTheTrialOffAddingACommandOpensTheEditorAsBefore() throws {
        let lines = try lines()
        #expect(lines.contains("TRIALS none adds=editor shown=false"), "\(lines)")
        #expect(lines.contains("TRIALS others adds=editor shown=true"), "\(lines)")
        #expect(lines.contains("TRIALS scriptMaker adds=maker shown=true"), "\(lines)")
        #expect(lines.contains("TRIALS opened shown=true"), "\(lines)")
    }

    @Test func nothingIsInstalledBeforeTheClick() throws {
        let lines = try lines()
        #expect(lines.contains("READY matches=true installs=0"), "\(lines)")
        #expect(lines.contains("INSTALLED meet installs=1 onMain=false"), "\(lines)")
    }

    @Test func aHostIsAskedAboutBeforeAnythingRuns() throws {
        let lines = try lines()
        #expect(lines.contains("NETWORK hosts=api.example.com runs=0"), "\(lines)")
        #expect(lines.contains("REFUSED asking=true runs=0"), "\(lines)")
        #expect(lines.contains("ALLOWED ready=true runs=2"), "\(lines)")
    }

    @Test func aFailureKeepsWhatWasWrittenAndSaysWhy() throws {
        let lines = try lines()
        #expect(lines.contains("FAILED asking=true wish=true problem=No email"), "\(lines)")
        #expect(lines.contains("STOPPED asking=true problem=nil"), "\(lines)")
    }

    @Test func anAIThatCannotWriteScriptsSaysSoBeforeAnythingIsTyped() throws {
        let lines = try lines()
        #expect(lines.contains("APPLE says=true canAsk=false asks=0"), "\(lines)")
    }

    @Test func aWrongOneMarkedIsFixedAndTheRightOnesAreHeld() throws {
        let lines = try lines()
        #expect(lines.contains("FIRST rows=a>A,b>B right=1 wrong=0 unseen=1"), "\(lines)")
        #expect(lines.contains("MARKED right=1 wrong=1 canFix=true"), "\(lines)")
        #expect(lines.contains("FIXED versions=2 rows=a>A,b>two right=2 wrong=0 unseen=0 asked=true"), "\(lines)")
        #expect(lines.contains("BACK chosen=0 rows=a>A,b>B wrong=1"), "\(lines)")
        #expect(lines.contains("KEEPS typed=a wanted=A checks=b>two"), "\(lines)")
    }

    @Test func aChangeAsksToLookAgainOnlyAtWhatItChanged() throws {
        let lines = try lines()
        #expect(lines.contains("CHANGED right=1 unseen=1 earlier=B"), "\(lines)")
        #expect(lines.contains("UNDONE right=2 earlier="), "\(lines)")
    }

    @Test func whatIsInstalledAfterAChangeKeepsWhatItGivesNow() throws {
        let lines = try lines()
        #expect(lines.contains("KEEPS typed=a wanted=NEW A checks=b>"), "\(lines)")
    }

    @Test func aRefusalCanBeTheRightAnswer() throws {
        let lines = try lines()
        #expect(lines.contains("REFUSAL right=2 unseen=0"), "\(lines)")
        #expect(lines.contains("KEEPS typed=a wanted=A checks=no>"), "\(lines)")
    }

    @Test func aResultThatChangesWithTheDayIsAskedAboutNotCalledWrong() throws {
        let lines = try lines()
        #expect(lines.contains("REOPENED Date gives=38 wrong=0 unseen=1 earlier=39"), "\(lines)")
        #expect(lines.contains("REOPENED Date gives=39 wrong=0 unseen=0 earlier="), "\(lines)")
        #expect(lines.contains("REOPENED input gives=38 wrong=1 unseen=0 earlier="), "\(lines)")
    }

    @Test func aFailedChangeKeepsTheVersionThatWorked() throws {
        let lines = try lines()
        #expect(lines.contains("CHANGE ready=true change=true problem=No email"), "\(lines)")
        #expect(lines.contains("KEPT stopped=true refused=true"), "\(lines)")
        #expect(lines.last == "DONE", "\(lines)")
    }

    static let childSource = #"""
        import AllInOneIMECore
        import AppKit
        import SwiftUI

        final class ScriptLog: @unchecked Sendable {
            private let lock = NSLock()
            private var counts: [String: Int] = [:]
            func add(_ what: String) { lock.withLock { counts[what, default: 0] += 1 } }
            func count(_ what: String) -> Int { lock.withLock { counts[what] ?? 0 } }
        }

        @MainActor
        enum ScriptMakerChild {
            nonisolated static func answer(hosts: String = "") -> String {
                let body = hosts.isEmpty ? "input" : "fetch('https://api.example.com/').text"
                return "{\"name\": \"meet\", \"title\": {\"en\": \"Meet\", \"zh\": \"会议\"}, \"icon\": \"calendar\", \"hosts\": [\(hosts)], \"tries\": [\"b\"]}\n"
                    + "```js\nfunction run(input) { return \(body); }\n```"
            }

            static func model(_ log: ScriptLog, _ answers: [Result<String, ScriptMaker.Failure>], slow: Bool = false, provider: Provider = .hosted) -> ScriptMakerModel {
                let maker = ScriptMaker(ask: { _ in
                    if slow { try await Task.sleep(for: .seconds(30)) }
                    log.add("asks")
                    return try answers[min(log.count("asks"), answers.count) - 1].get()
                }, run: { _, input in
                    log.add("runs")
                    return input.uppercased()
                })
                let model = ScriptMakerModel(provider: provider, maker: maker, taken: []) { draft, _, _ in
                    log.add(Thread.isMainThread ? "main" : "installs")
                    return InstalledPlugin(manifest: draft.manifest, directory: URL(fileURLWithPath: "/nonexistent"), isLocal: true)
                }
                (model.wish, model.typed, model.wanted) = ("Capitals", "a", "A")
                return model
            }

            static func ready(_ model: ScriptMakerModel) -> ScriptMaker.Ready? {
                if case let .ready(ready) = model.phase { return ready }
                return nil
            }

            static func rows(_ model: ScriptMakerModel) -> String {
                model.bench.rows.map { "\($0.typed)>\($0.result ?? "")" }.joined(separator: ",")
            }

            static func counts(_ model: ScriptMakerModel) -> String {
                "right=\(model.bench.count(.right)) wrong=\(model.bench.count(.wrong)) unseen=\(model.bench.count(.unseen))"
            }

            static func playing(_ log: ScriptLog, fails: Bool = false) -> ScriptMakerModel {
                let maker = ScriptMaker(ask: { messages in
                    log.add("asks")
                    if messages.last?.content.first?.text.contains("I type: b\nI get: two") == true { log.add("held") }
                    if fails, log.count("asks") > 1 { throw ScriptMaker.Failure.cannot("No email") }
                    return answer().replacingOccurrences(of: "return input", with: "return \(log.count("asks")) + input")
                }, run: { draft, input in input == "b" && draft.source.contains("return 2") ? "two" : input.uppercased() })
                let model = ScriptMakerModel(provider: .hosted, maker: maker, taken: []) { draft, idea, _ in
                    let checks = (idea.checks ?? []).map { "\($0.typed)>\($0.wanted)" }.joined(separator: ",")
                    print("KEEPS typed=\(idea.typed) wanted=\(idea.wanted) checks=\(checks)")
                    return InstalledPlugin(manifest: draft.manifest, directory: URL(fileURLWithPath: "/nonexistent"), isLocal: true)
                }
                (model.wish, model.typed, model.wanted) = ("Capitals", "a", "A")
                model.ask()
                SettingsOffMainChild.pump(0.5)
                return model
            }

            static func play() {
                let say = SettingsOffMainChild.say, pump = SettingsOffMainChild.pump
                var log = ScriptLog(), model = playing(log)
                say("FIRST rows=\(rows(model)) \(counts(model))")
                guard let second = model.bench.rows.last?.id else { return }
                model.bench.markWrong(second)
                model.bench.want("two", in: second)
                say("MARKED right=\(model.bench.count(.right)) wrong=\(model.bench.count(.wrong)) canFix=\(model.canFix)")
                model.fix()
                pump(0.5)
                say("FIXED versions=\(model.versions.count) rows=\(rows(model)) \(counts(model)) asked=\(log.count("held") == 1)")
                model.choose(0)
                pump(0.3)
                say("BACK chosen=\(model.chosen) rows=\(rows(model)) wrong=\(model.bench.count(.wrong))")
                model.install { _ in }
                pump(0.3)

                for fails in [false, true] {
                    log = ScriptLog()
                    model = playing(log, fails: fails)
                    if let last = model.bench.rows.last?.id { model.bench.markRight(last) }
                    model.change = "Words"
                    model.ask()
                    pump(0.5)
                    let earlier = model.bench.rows.compactMap(\.earlier).joined()
                    say(fails ? "UNDONE right=\(model.bench.count(.right)) earlier=\(earlier)"
                        : "CHANGED right=\(model.bench.count(.right)) unseen=\(model.bench.count(.unseen)) earlier=\(earlier)")
                }
            }

            static func install(_ gives: @escaping @Sendable (ScriptDraft, String) throws -> String, tries: String = "b",
                                _ steps: (ScriptMakerModel) -> Void) {
                let log = ScriptLog()
                let maker = ScriptMaker(ask: { _ in
                    log.add("asks")
                    return answer().replacingOccurrences(of: "return input", with: "return \(log.count("asks")) + input")
                        .replacingOccurrences(of: "[\"b\"]", with: "[\"\(tries)\"]")
                }, run: gives)
                let model = ScriptMakerModel(provider: .hosted, maker: maker, taken: []) { draft, idea, _ in
                    print("KEEPS typed=\(idea.typed) wanted=\(idea.wanted) checks=\((idea.checks ?? []).map { $0.typed + ">" }.joined())")
                    return InstalledPlugin(manifest: draft.manifest, directory: URL(fileURLWithPath: "/nonexistent"), isLocal: true)
                }
                (model.wish, model.typed, model.wanted) = ("Capitals", "a", "A")
                model.ask()
                SettingsOffMainChild.pump(0.5)
                steps(model)
                model.install { _ in }
                SettingsOffMainChild.pump(0.3)
            }

            static func installs() {
                install({ draft, input in (draft.source.contains("return 2") ? "NEW " : "") + input.uppercased() }) { model in
                    if let last = model.bench.rows.last?.id { model.bench.markRight(last) }
                    model.change = "Put NEW in front"
                    model.ask()
                    SettingsOffMainChild.pump(0.5)
                }
                install({ _, input in
                    if input == "no" { throw CommandRunner.RunError.failed(status: 1, message: "Type a letter") }
                    return input.uppercased()
                }, tries: "no") { model in
                    if let last = model.bench.rows.last?.id { model.bench.markRight(last) }
                    SettingsOffMainChild.say("REFUSAL right=\(model.bench.count(.right)) unseen=\(model.bench.count(.unseen))")
                }
            }

            static func reopen(_ body: String, gives: String) {
                let manifest = PluginManifest(name: "left", version: "1.0.0", type: .script, script: "main.js")
                let draft = ScriptDraft(manifest: manifest, source: "function run(input) { return \(body); }")
                let made = MadeScripts.Made(draft: draft, idea: ScriptIdea(wish: "Days left", typed: "a", wanted: "39"))
                let maker = ScriptMaker(ask: { _ in "" }, run: { _, _ in gives })
                let model = ScriptMakerModel(editing: made, provider: .hosted, maker: maker, taken: []) { draft, _, _ in
                    InstalledPlugin(manifest: draft.manifest, directory: URL(fileURLWithPath: "/nonexistent"), isLocal: true)
                }
                model.opened()
                SettingsOffMainChild.pump(0.3)
                let earlier = model.bench.rows.compactMap(\.earlier).joined()
                SettingsOffMainChild.say("REOPENED \(body) gives=\(gives) wrong=\(model.bench.count(.wrong)) unseen=\(model.bench.count(.unseen)) earlier=\(earlier)")
            }

            static func trials(_ name: String, _ trials: Set<Trial>) {
                var opened = "", config = Config.default
                config.trials = trials
                let page = CommandActions(add: { opened = "editor" }, edit: { _ in }, remove: { _ in }, removeRefused: { _ in AnyView(EmptyView()) },
                                          askToRemoveRefused: { _ in }, settings: { _ in nil }, languages: {}, scripts: {})
                page.addingByScript(config) { opened = "maker" }.add()
                SettingsOffMainChild.say("TRIALS \(name) adds=\(opened) shown=\(TrialsDoor.shared.shows(config))")
            }

            static func trials() {
                trials("none", [])
                trials("others", [.pinyinOffer, .reselect])
                trials("scriptMaker", [.scriptMaker])
                TrialsDoor.shared.isOpen = true
                SettingsOffMainChild.say("TRIALS opened shown=\(TrialsDoor.shared.shows(.default))")
                TrialsDoor.shared.isOpen = false
            }

            static func run() {
                trials()
                play()
                reopen("Date", gives: "38")
                reopen("Date", gives: "39")
                reopen("input", gives: "38")
                installs()
                let say = SettingsOffMainChild.say, pump = SettingsOffMainChild.pump
                var log = ScriptLog(), model = model(log, [.success(answer())])
                model.ask()
                pump(0.5)
                say("READY matches=\(ready(model)?.matches == true) installs=\(log.count("installs"))")
                model.install { say("INSTALLED \($0.name) installs=\(log.count("installs")) onMain=\(log.count("main") > 0)") }
                pump(0.5)

                log = ScriptLog()
                model = Self.model(log, [.success(answer(hosts: "\"api.example.com\""))])
                model.ask()
                pump(0.5)
                if case let .network(draft) = model.phase { say("NETWORK hosts=\(draft.hosts.joined()) runs=\(log.count("runs"))") }
                model.refuse()
                pump(0.2)
                say("REFUSED asking=\(model.phase == .asking) runs=\(log.count("runs"))")
                model.ask()
                pump(0.5)
                model.allow()
                pump(0.5)
                say("ALLOWED ready=\(ready(model) != nil) runs=\(log.count("runs"))")

                log = ScriptLog()
                model = Self.model(log, [.success(answer())], provider: .apple)
                model.ask()
                pump(0.2)
                say("APPLE says=\(model.cannotWrite != nil) canAsk=\(model.canAsk) asks=\(log.count("asks"))")

                model = Self.model(ScriptLog(), [.failure(.cannot("No email"))])
                model.ask()
                pump(0.5)
                say("FAILED asking=\(model.phase == .asking) wish=\(model.wish == "Capitals") problem=\(model.problem ?? "nil")")
                model = Self.model(ScriptLog(), [.success(answer())], slow: true)
                model.ask()
                pump(0.2)
                model.stop()
                pump(0.3)
                say("STOPPED asking=\(model.phase == .asking) problem=\(model.problem ?? "nil")")

                model = Self.model(ScriptLog(), [.success(answer()), .failure(.cannot("No email"))])
                model.ask()
                pump(0.5)
                model.change = "Send it"
                model.ask()
                pump(0.5)
                say("CHANGE ready=\(ready(model) != nil) change=\(!model.change.isEmpty) problem=\(model.problem ?? "nil")")

                model = Self.model(ScriptLog(), [.success(answer()), .success(answer(hosts: "\"api.example.com\""))])
                model.ask()
                pump(0.5)
                model.change = "Look it up"
                model.ask()
                model.stop()
                pump(0.3)
                let stopped = ready(model) != nil
                model.ask()
                pump(0.5)
                model.refuse()
                say("KEPT stopped=\(stopped) refused=\(ready(model)?.draft.hosts.isEmpty == true)")
            }
        }
        """#
}
