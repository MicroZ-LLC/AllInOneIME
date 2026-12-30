import Foundation
import Testing

struct ScriptMakerPageTests {
    static let output = Result { try SettingsOffMainTests.run("script") }

    private func lines() throws -> [String] { try Self.output.get().split(separator: "\n").map(String.init) }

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

    @Test func aFailedChangeKeepsTheVersionThatWorked() throws {
        let lines = try lines()
        #expect(lines.contains("CHANGE ready=true change=true problem=No email"), "\(lines)")
        #expect(lines.contains("KEPT stopped=true refused=true"), "\(lines)")
        #expect(lines.last == "DONE", "\(lines)")
    }

    static let childSource = #"""
        import AllInOneIMECore
        import AppKit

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

            static func run() {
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
