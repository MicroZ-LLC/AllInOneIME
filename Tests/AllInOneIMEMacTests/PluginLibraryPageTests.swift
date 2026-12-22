import Foundation
import Testing

struct PluginLibraryPageTests {
    static let output = Result { try SettingsOffMainTests.run("library") }

    private func lines() throws -> [String] { try Self.output.get().split(separator: "\n").map(String.init) }

    @Test func theLibraryIsFetchedOnlyWhenItsPageOpens() throws {
        let lines = try lines()
        let opened = try #require(lines.firstIndex(of: "OPENING"), "\(lines)")
        #expect(!lines[..<opened].contains { $0.hasPrefix("ASKED /index") }, "asked before the page opened: \(lines)")
        #expect(lines[opened...].contains { $0.hasPrefix("ASKED /index") }, "not asked as it opened: \(lines)")
        #expect(lines.contains("FAILURE shown=true installed=true"), "\(lines)")
        #expect(lines.last == "DONE", "\(lines)")
    }

    @Test func aScriptRunsOffTheMainThreadAndOnlyTheLastAnswerShows() throws {
        let lines = try lines()
        #expect(lines.contains("TYPED runs=1 onMain=false result=ran 12"), "\(lines)")
        #expect(lines.contains("LATE result=nil typed="), "\(lines)")
        #expect(lines.contains("LEFT result=nil"), "\(lines)")
    }

    @Test func textLeavesTheMacOnlyOnReturnAndAPromptAsksFirst() throws {
        let lines = try lines()
        #expect(lines.contains("ONLINE typed=0 returned=1"), "\(lines)")
        #expect(lines.contains("PROMPT returned=0 asks=true confirmed=1"), "\(lines)")
        #expect(lines.contains("LINK runs=0"), "\(lines)")
        #expect(lines.contains("DEMO typed= runs=0"), "\(lines)")
    }

    @Test func settingsSearchFindsEveryBuiltInAndTheLibrary() throws {
        let lines = try lines()
        #expect(lines.contains("SEARCH missing=[] library=true"), "\(lines)")
    }

    static let childSource = #"""
        import AllInOneIMECore
        import AppKit
        import SwiftUI

        final class RunLog: @unchecked Sendable {
            private let lock = NSLock()
            private var runs: [(text: String, onMain: Bool)] = []
            func add(_ text: String, onMain: Bool) { lock.withLock { runs.append((text, onMain)) } }
            var all: [(text: String, onMain: Bool)] { lock.withLock { runs } }
        }

        @MainActor
        enum PluginLibraryChild {
            nonisolated static var stubbed: PluginLibrary {
                let configuration = URLSessionConfiguration.ephemeral
                configuration.protocolClasses = [StubService.self]
                return PluginLibrary(session: URLSession(configuration: configuration))
            }

            nonisolated static func isMain() -> Bool { Thread.isMainThread }

            static func plugin(_ name: String, _ type: PluginManifest.PluginType, hosts: [String] = []) -> InstalledPlugin {
                let manifest = PluginManifest(name: name, version: "1.0.0", type: type, script: type == .script ? "index.js" : nil,
                                              prompt: type == .prompt ? "Shorten it." : nil, hosts: hosts,
                                              url: type == .link ? "https://example.com/?q={input}" : nil)
                return InstalledPlugin(manifest: manifest, directory: URL(fileURLWithPath: "/nonexistent/\(name)"), isLocal: true)
            }

            static func item(_ plugin: InstalledPlugin) -> PluginShelf.Item? {
                PluginShelf.build(installed: [plugin], entries: [], status: [:], chinese: false, query: "", category: nil, installedOnly: false)
                    .installed.first
            }

            static func stage(_ delay: TimeInterval = 0) -> (PluginStageModel, RunLog) {
                let log = RunLog()
                return (PluginStageModel { _, text, _ in
                    log.add(text, onMain: isMain())
                    if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
                    return .success("ran " + text)
                }, log)
            }

            static func run(_ settings: SettingsModel) {
                let say = SettingsOffMainChild.say, pump = SettingsOffMainChild.pump
                SettingsWindow.shared.show(page: .commands)
                pump(1.5)
                PluginSamples.shown = [plugin("offline", .script)]
                settings.refreshPluginsInBackground()
                pump(0.5)
                say("OPENING")
                SettingsWindow.shared.show(page: .plugins)
                pump(2)
                say("FAILURE shown=\(settings.libraryError != nil) installed=\(settings.plugins.count == 1)")

                let offline = plugin("offline", .script), online = plugin("online", .script, hosts: ["example.com"])
                let prompt = plugin("prompt", .prompt), link = plugin("link", .link)
                var (stage, log) = stage()
                stage.show(item(offline), plugin: offline)
                stage.typed = "1"
                stage.typed = "12"
                pump(0.6)
                say("TYPED runs=\(log.all.count) onMain=\(log.all.contains { $0.onMain }) result=\(stage.stage?.result ?? "nil")")

                (stage, log) = Self.stage(0.4)
                stage.show(item(offline), plugin: offline)
                stage.typed = "slow"
                pump(0.4)
                stage.show(item(online), plugin: online)
                pump(0.6)
                say("LATE result=\(stage.stage?.result ?? "nil") typed=\(stage.typed)")
                stage.show(item(offline), plugin: offline)
                stage.typed = "slow"
                pump(0.4)
                stage.leave()
                pump(0.6)
                say("LEFT result=\(stage.stage?.result ?? "nil")")

                (stage, log) = Self.stage()
                stage.show(item(online), plugin: online)
                stage.typed = "AAPL"
                pump(0.5)
                let typed = log.all.count
                stage.submit()
                pump(0.3)
                say("ONLINE typed=\(typed) returned=\(log.all.count)")

                (stage, log) = Self.stage()
                stage.show(item(prompt), plugin: prompt)
                stage.typed = "long text"
                stage.submit()
                pump(0.4)
                let (returned, asks) = (log.all.count, stage.asksBeforeAI)
                stage.send()
                pump(0.3)
                say("PROMPT returned=\(returned) asks=\(asks) confirmed=\(log.all.count)")

                (stage, log) = Self.stage()
                stage.show(item(link), plugin: link)
                stage.typed = "word"
                stage.submit()
                pump(0.4)
                say("LINK runs=\(log.all.count)")

                (stage, log) = Self.stage()
                let entry = PluginIndex.Entry(name: "new", version: "1.0.0", base: "new/", files: [:])
                let shelf = PluginShelf.build(installed: [], entries: [entry], status: [:], chinese: false, query: "", category: nil,
                                              installedOnly: false)
                stage.show(shelf.available.first, plugin: nil)
                stage.typed = "word"
                stage.submit()
                pump(0.4)
                say("DEMO typed=\(stage.typed) runs=\(log.all.count)")

                var missing: [String] = []
                for language in ["en", "zh"] {
                    UIText.choice = language
                    for command in Command.builtins {
                        for query in [command.name, "@" + command.name, BuiltinRow.title(of: command)]
                        where !SettingsSearchResult.search(query, config: .default).contains(.builtin(command)) {
                            missing.append(query)
                        }
                    }
                }
                let library = SettingsSearchResult.search("插件库", config: .default).first == .spot(.plugins)
                say("SEARCH missing=\(missing) library=\(library)")
            }
        }
        """#
}
