import Foundation
import Testing

struct PluginLibraryPageTests {
    static let output = Result { try SettingsOffMainTests.run("library") }

    private func lines() throws -> [String] { try Self.output.get().split(separator: "\n").map(String.init) }

    @Test func theLibraryIsFetchedWhenTheCommandsPageOpens() throws {
        let lines = try lines()
        let opened = try #require(lines.firstIndex(of: "COMMANDS"), "\(lines)")
        let shown = try #require(lines.firstIndex { $0.hasPrefix("OPENED ") }, "\(lines)")
        #expect(!lines[..<opened].contains { $0.hasPrefix("ASKED /index") }, "asked before the page opened: \(lines)")
        #expect(lines[opened..<shown].contains { $0.hasPrefix("ASKED /index") }, "Available stays without the library's plugins: \(lines)")
        #expect(lines[shown] == "OPENED error=false browse=true", "a failed fetch nobody asked for shows, or can't be tried again: \(lines)")
        let reopened = try #require(lines.firstIndex(of: "AGAIN"), "\(lines)"), tried = try #require(lines.firstIndex(of: "TRIED"), "\(lines)")
        #expect(lines[reopened..<tried].contains { $0.hasPrefix("ASKED /index") }, "back online, the page doesn't try again: \(lines)")
        let refused = try #require(lines.firstIndex(of: "AFTER failed=true"), "\(lines)")
        let back = try #require(lines.firstIndex(of: "BACK"), "\(lines)")
        let stayed = try #require(lines.firstIndex(of: "STAYED"), "\(lines)")
        #expect(lines[refused..<back].contains { $0.hasPrefix("ASKED /index") }, "a failed click stops the page from trying again: \(lines)")
        #expect(!lines[back..<stayed].contains { $0.hasPrefix("ASKED /index") }, "asked again though the list is there: \(lines)")
    }

    @Test func theLibraryIsFetchedOnAClick() throws {
        let lines = try lines()
        let clicked = try #require(lines.firstIndex(of: "BROWSING"), "\(lines)")
        #expect(lines[clicked...].contains { $0.hasPrefix("ASKED /index") }, "not asked on the click: \(lines)")
        let again = try #require(lines.firstIndex { $0.hasPrefix("REFRESHING fetched=") && $0 != "REFRESHING fetched=nil" }, "no button after a fetch: \(lines)")
        #expect(lines[again...].contains { $0.hasPrefix("ASKED /index") }, "not asked again: \(lines)")
        #expect(lines.contains("FAILURE shown=true installed=true"), "\(lines)")
        #expect(lines.contains("REMOVED available=true"), "a removed plugin isn't in Available: \(lines)")
        #expect(lines.last == "DONE", "\(lines)")
    }

    @Test func aTileIsDrawnAnewWhenItsPluginIsInstalledOrRemoved() throws {
        let lines = try lines()
        #expect(lines.contains(#"TILES before=["offline, Local plugin"] removed=["offline"] again=["offline, Local plugin"]"#),
                "a tile keeps its old look in its new group: \(lines)")
        #expect(lines.contains("CHOSEN then=1 left=0"), "a tile that moved stays chosen: \(lines)")
    }

    @Test func aScriptRunsOffTheMainThreadAndOnlyTheLastAnswerShows() throws {
        let lines = try lines()
        #expect(lines.contains("TYPED runs=1 onMain=false result=ran 12"), "\(lines)")
        #expect(lines.contains("LATE result=nil typed="), "\(lines)")
        #expect(lines.contains("LEFT result=nil running=false"), "\(lines)")
    }

    @Test func textLeavesTheMacOnlyOnReturnAndAPromptAsksFirst() throws {
        let lines = try lines()
        #expect(lines.contains("ONLINE typed=0 returned=1"), "\(lines)")
        #expect(lines.contains("PROMPT returned=0 asks=true confirmed=1"), "\(lines)")
        #expect(lines.contains("LINK runs=0"), "\(lines)")
        #expect(lines.contains("DEMO typed= runs=0"), "\(lines)")
    }

    @Test func aPluginsOwnErrorSaysItIsThePluginsInTheInterfacesWords() throws {
        let lines = try lines()
        #expect(lines.contains("ERROR zh 插件报错：Unexpected end | 找不到程序 node"), "\(lines)")
        #expect(lines.contains("ERROR en The plugin says: Unexpected end | Program not found: node"), "\(lines)")
    }

    @Test func settingsSearchFindsEveryBuiltInAndTheLibrary() throws {
        let lines = try lines()
        #expect(lines.contains("SEARCH missing=[] library=true"), "\(lines)")
        #expect(lines.contains("ADDON true plugins 命令 › @imessage"), "\(lines)")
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

            static func ax(_ node: NSObject, _ key: String) -> Any? { node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil }

            static func nodes(_ node: NSObject) -> [NSObject] {
                [node] + ((ax(node, "accessibilityChildren") as? [NSObject]) ?? []).flatMap(nodes)
            }

            static func offlineTiles(selected: Bool = false) -> [String] {
                let enhanced = NSSelectorFromString("accessibilitySetValue:forAttribute:")
                _ = NSApp.perform(enhanced, with: true as NSNumber, with: "AXEnhancedUserInterface")
                defer { _ = NSApp.perform(enhanced, with: false as NSNumber, with: "AXEnhancedUserInterface") }
                SettingsOffMainChild.pump(0.3)
                return NSApp.windows.filter(\.isVisible).flatMap(nodes).filter { node in
                    (ax(node, "accessibilityRole") as? String) == NSAccessibility.Role.button.rawValue
                        && (!selected || (node as? any NSAccessibilityProtocol)?.isAccessibilitySelected() == true)
                }
                .compactMap { ax($0, "accessibilityLabel") as? String }.filter { $0.hasPrefix("offline") }
            }

            static func run(_ settings: SettingsModel) {
                let say = SettingsOffMainChild.say, pump = SettingsOffMainChild.pump
                SettingsWindow.shared.show(page: .common)
                pump(1.5)
                settings.commandsPlace.open(.builtin)
                say("COMMANDS")
                SettingsWindow.shared.show(page: .commands)
                pump(2)
                say("OPENED error=\(settings.libraryError != nil) browse=\(settings.libraryEntries == nil && settings.libraryFetchTitle != nil)")
                PluginSamples.shown = [plugin("offline", .script)]
                settings.refreshPluginsInBackground()
                pump(0.5)
                SettingsWindow.shared.show(page: .common)
                pump(0.5)
                say("AGAIN")
                SettingsWindow.shared.show(page: .commands)
                pump(2)
                say("TRIED")
                settings.commandsPlace.open(.plugins)
                say("BROWSING")
                settings.refreshLibrary()
                pump(2)
                SettingsWindow.shared.show(page: .common)
                pump(0.5)
                say("AFTER failed=\(settings.libraryError != nil)")
                SettingsWindow.shared.show(page: .commands)
                pump(2)
                settings.showLibrary([PluginIndex.Entry(name: "offline", version: "1.0.0", base: "offline/", files: [:])], status: [:])
                say("BACK")
                SettingsWindow.shared.show(page: .common)
                pump(0.5)
                SettingsWindow.shared.show(page: .commands)
                pump(1)
                say("STAYED")
                let fetched = settings.libraryFetchTitle ?? "nil"
                say("REFRESHING fetched=\(fetched)")
                settings.refreshLibrary()
                pump(2)
                say("FAILURE shown=\(settings.libraryError != nil) installed=\(settings.plugins.count == 1)")
                let before = offlineTiles()
                PluginSamples.shown = []
                settings.refreshPluginsInBackground()
                pump(0.5)
                let removed = offlineTiles()
                PluginSamples.shown = [plugin("offline", .script)]
                settings.refreshPluginsInBackground()
                pump(0.5)
                let again = offlineTiles()
                say("TILES before=\(before) removed=\(removed) again=\(again)")
                settings.commandsPlace.choose(.plugin("offline"), searching: false)
                pump(0.3)
                let chosen = offlineTiles(selected: true).count
                settings.commandsPlace.choose(.builtin("translate"), searching: false)
                pump(0.3)
                say("CHOSEN then=\(chosen) left=\(offlineTiles(selected: true).count)")
                PluginSamples.shown = []
                settings.refreshPluginsInBackground()
                pump(0.5)
                let commands = CommandsContents(model: settings, query: "", filter: .all).shelf
                say("REMOVED available=\(commands.sections.first { $0.heading == .available }?.tiles.contains(.plugin("offline")) == true)")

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
                say("LEFT result=\(stage.stage?.result ?? "nil") running=\(stage.stage?.running == true)")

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

                for language in ["zh", "en"] {
                    UIText.choice = language
                    let own = PluginStageModel.failure(CommandRunner.RunError.failed(status: 1, message: "Unexpected end"))
                    let ours = PluginStageModel.failure(CommandRunner.RunError.notFound("node"))
                    say("ERROR \(language) \(own.message) | \(ours.message)")
                }

                var missing: [String] = []
                for language in ["en", "zh"] {
                    UIText.choice = language
                    for command in Command.builtins {
                        for query in [command.name, "@" + command.name, BuiltinText.title(of: command)]
                        where !SettingsSearchResult.search(query, config: .default).contains(.builtin(command)) {
                            missing.append(query)
                        }
                    }
                }
                UIText.choice = "zh"
                let addon = ["imessage", "信息", "短信"].allSatisfy { query in
                    SettingsSearchResult.search(query, config: .default).contains(.builtin(.imessage)) && !Command.included.contains(.imessage)
                }
                say("ADDON \(addon) \(CommandShelf.Tile.of(.imessage).tab) \(SettingsSearchResult.place(of: .imessage, .default, plugins: []))")
                let library = SettingsSearchResult.search("插件库", config: .default).first == .spot(.plugins)
                say("SEARCH missing=\(missing) library=\(library)")
            }
        }
        """#
}
