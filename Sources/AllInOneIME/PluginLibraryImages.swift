import AllInOneIMECore
import AppKit
import SwiftUI

@MainActor
enum PluginLibraryImages {
    static func run(output: URL, options: [String]) -> Never {
        func either(_ yes: String, _ no: String) -> [Bool] {
            let asked = [(yes, true), (no, false)].filter { options.contains($0.0) }.map(\.1)
            return asked.isEmpty ? [true, false] : asked
        }
        NSApplication.shared.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        SettingsModel.looksUpKeys = false
        PluginSamples.shown = installed
        let model = SettingsModel(configURL: Config.defaultURL, persists: false)
        model.refreshPlugins()
        model.config.customCommands = [
            CustomCommand(name: "weekly", type: .prompt, summary: "Turn my notes into a weekly report", prompt: "Write a weekly report."),
            CustomCommand(name: "lunch", type: .link, summary: "Places nearby", url: "https://maps.example.com/?q={input}"),
        ]
        plain = model.config
        let hant = options.contains("zh-Hant")
        for chinese in hant ? [true] : either("zh", "en") {
            UIText.choice = hant ? "zh-Hant" : chinese ? "zh" : "en"
            for dark in either("dark", "light") {
                let name = { (page: String) in "\(page)-\(hant ? "zh-Hant" : chinese ? "zh" : "en")-\(dark ? "dark" : "light")" }
                for (size, suffix) in [(NSSize(width: 880, height: 760), ""), (NSSize(width: 760, height: 480), "-small")] {
                    show(model, .library())
                    for tab in CommandShelf.Tab.allCases {
                        model.commandsPlace.open(tab)
                        snapshot(model, size, dark, output, name("tab-" + tab.rawValue) + suffix)
                    }
                }
                if options.contains("tabs") { continue }
                atList(chinese: chinese, dark: dark, output, name("at-list"))
                for state in State.all { snapshot(state, model, dark, output, name("state-" + state.name)) }
            }
        }
        exit(0)
    }

    private static var plain = Config.default

    @MainActor
    private struct State {
        var name: String
        var plugin: String?
        var tile: CommandShelf.Tile?
        var shown = CommandsShown()
        var entries: [PluginIndex.Entry]? = PluginLibraryImages.entries
        var installing: String?
        var fails = false
        var small = false
        var change: (SettingsModel) -> Void = { _ in }

        @MainActor private static func waits(_ model: SettingsModel) {
            let tickets = CustomCommand(name: "tickets", type: .suggestions, summary: "Open tickets", argv: ["~/bin/tickets"], prefix: "#")
            model.config.customCommands.append(tickets)
            model.config.unconfirmedCommands = [CustomCommand.Unconfirmed(name: "tickets", argv: ["~/bin/tickets"])]
        }

        private static var refusedConfig: Config? {
            try? JSONDecoder().decode(Config.self, from: Data(#"{"customCommands": [{"name": "broken", "type": "run", "argv": 3}]}"#.utf8))
        }

        static func library() -> State { State(name: "library") }

        static var all: [State] {
            let offline = CommandsShown(typed: "12 * 3", run: { _, _, _ in .success("12 * 3 = 36") })
            let waiting = CommandsShown(typed: "AAPL")
            let failing = CommandsShown(
                typed: "12 *",
                run: { _, _, _ in .failure(PluginStageModel.failure(CommandRunner.RunError.failed(status: 1, message: "Unexpected end"))) })
            return [
                State(name: "trial", plugin: "calculator", shown: offline),
                State(name: "trial-small", plugin: "calculator", shown: offline, small: true),
                State(name: "trial-error", plugin: "calculator", shown: failing), State(name: "update", plugin: "days"),
                State(name: "online", plugin: "stock", shown: waiting),
                State(name: "settings", plugin: "stock", shown: CommandsShown(settings: true)),
                State(name: "local", plugin: "team"), State(name: "prompt", plugin: "emoji"),
                State(name: "link", plugin: "define", shown: CommandsShown(typed: "serendipity")),
                State(name: "installing", plugin: "xe", installing: "xe"),
                State(name: "failed", plugin: "xe", fails: true),
                State(name: "offline", entries: nil, fails: true),
                State(name: "not-fetched", entries: nil), State(name: "not-fetched-small", entries: nil, small: true),
                State(name: "scrolled", plugin: "x", small: true), State(name: "scrolled-first-row", plugin: "bsky", small: true),
                State(name: "settings-small", plugin: "stock", shown: CommandsShown(settings: true), small: true),
                State(name: "prompt-small", plugin: "emoji", small: true),
                State(name: "unloaded", tile: .unloaded("broken-plugin")),
                State(name: "addon", tile: .addon("imessage")), State(name: "addon-small", tile: .addon("imessage"), small: true),
                State(name: "addon-installed", tile: .addon("imessage")) { $0.config.setAddon("imessage", installed: true) },
                State(name: "builtin-translate", tile: .builtin("translate")),
                State(name: "builtin-translate-small", tile: .builtin("translate"), small: true),
                State(name: "builtin-agent", tile: .builtin("agent")), State(name: "builtin-js", tile: .builtin("js")),
                State(name: "builtin-removed", tile: .builtin("improve")) {
                    $0.config.presetCommands["improve"] = PresetOverride(deleted: true)
                },
                State(name: "mine-link", tile: .own("lunch")), State(name: "mine-add", tile: .add),
                State(name: "mine-refused", tile: .refused(0)) { $0.config = refusedConfig ?? $0.config },
                State(name: "mine-waiting", tile: .own("tickets"), change: waits),
                State(name: "mine-waiting-small", tile: .own("tickets"), small: true, change: waits),
                State(name: "mine-empty", tile: .add) { $0.config.customCommands = [] },
                State(name: "mine-empty-small", tile: .add, small: true) { $0.config.customCommands = [] },
                State(name: "search-message", shown: CommandsShown(query: UIText.chinese ? "短信" : "imessage")),
                State(name: "search-all", shown: CommandsShown(query: "e")),
                State(name: "search-all-small", shown: CommandsShown(query: "e"), small: true),
                State(name: "search-builtin", shown: CommandsShown(query: "translate")),
                State(name: "search-nothing", shown: CommandsShown(query: "qwertz")),
            ]
        }
    }

    private static func show(_ model: SettingsModel, _ state: State) {
        CommandsShown.forImage = state.shown
        model.config = plain
        state.change(model)
        PluginSamples.skipped = state.tile == .unloaded("broken-plugin") ? broken : []
        model.refreshPlugins()
        let failures = state.fails ? offlineMessages() : nil
        model.showLibrary(state.entries, status: ["days": .update(from: "1.0.0")], error: state.plugin == nil ? failures?.library : nil)
        model.commandsPlace = CommandShelfPlace()
        if let tile = state.tile ?? state.plugin.map({ .plugin($0) }) { model.commandsPlace.land(on: tile) }
        model.installingPlugin = state.installing
        model.installError = state.plugin.flatMap { plugin in
            failures.map { SettingsModel.InstallFailure(plugin: plugin, message: $0.install) }
        }
    }

    private struct OfflineMessages: Sendable {
        var library = ""
        var install = ""
    }

    private static func offlineMessages() -> OfflineMessages {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [NoNetwork.self]
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("allinoneime-sample-library-\(UUID().uuidString)")
        let library = PluginLibrary(session: URLSession(configuration: configuration), directory: folder)
        let entry = PluginIndex.Entry(name: "xe", version: "1.0.0", base: "xe/", files: ["plugin.json": String(repeating: "0", count: 64)])
        var messages: OfflineMessages?
        Task {
            var told = OfflineMessages()
            if case let .failure(error) = await SettingsStore.libraryEntries(library) { told.library = error.message }
            told.install = await SettingsStore.install(entry, from: library) ?? ""
            messages = told
        }
        let deadline = Date().addingTimeInterval(5)
        while messages == nil, Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        try? FileManager.default.removeItem(at: folder)
        return messages ?? OfflineMessages()
    }

    private final class NoNetwork: URLProtocol {
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
        override func stopLoading() {}
    }

    private static func snapshot(_ state: State, _ model: SettingsModel, _ dark: Bool, _ output: URL, _ name: String) {
        show(model, state)
        snapshot(model, state.small ? NSSize(width: 760, height: 480) : NSSize(width: 880, height: 640), dark, output, name)
    }

    private static func snapshot(_ model: SettingsModel, _ size: NSSize, _ dark: Bool, _ output: URL, _ name: String) {
        let host = NSHostingView(rootView: SettingsView(model: model, page: .commands).environment(\.controlActiveState, .key))
        let window = KeyLookingWindow(
            contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size),
            styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.alphaValue = 0
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        window.setContentSize(size)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.9))
        defer {
            window.contentView = nil
            window.close()
        }
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: output.appendingPathComponent(name + ".png"))
        print("  \(name) (\(Int(host.bounds.width))×\(Int(host.bounds.height)))")
    }

    private final class KeyLookingWindow: NSWindow {
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
    }

    private static func atList(chinese: Bool, dark: Bool, _ output: URL, _ name: String) {
        let rows = Command.catalog([], plugins: installed).enumerated().map { index, command in
            PanelModel.Row(
                label: index < 9 ? "\(index + 1)" : "", text: "@" + command.name, comment: UIText.summary(command), kind: .candidate,
                icon: IconToken.command(command))
        }
        CandidatePanel.shared.show(PanelModel(rows: rows, highlighted: 0), anchor: NSRect(x: 100, y: 600, width: 2, height: 20))
        SelfTest.snapshot(name, in: output, appearance: dark ? .darkAqua : .aqua)
        CandidatePanel.shared.hide()
    }

    private static let installed: [InstalledPlugin] = read(installedJSON, as: [PluginManifest].self).map { manifest in
        let nowhere = FileManager.default.temporaryDirectory.appendingPathComponent("allinoneime-sample-plugins/\(manifest.name)")
        return InstalledPlugin(manifest: manifest, directory: nowhere, isLocal: manifest.name == "team")
    }

    private static let broken: [PluginStore.Skipped] = {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("allinoneime-broken-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let plugin = folder.appendingPathComponent("broken-plugin")
        try? FileManager.default.createDirectory(at: plugin, withIntermediateDirectories: true)
        try? Data("{".utf8).write(to: plugin.appendingPathComponent("plugin.json"))
        return PluginStore.load(from: folder).skipped
    }()

    private static let entries: [PluginIndex.Entry] = read(entriesJSON, as: [PluginIndex.Entry].self)

    private static func read<Value: Decodable>(_ json: String, as type: [Value].Type) -> [Value] {
        do {
            return try JSONDecoder().decode(type, from: Data(json.utf8))
        } catch {
            print("the samples can't be read: \(error)")
            exit(1)
        }
    }

    private static let installedJSON = """
        [{"name": "calculator", "version": "1.0.0", "api": 1, "type": "script", "script": "index.js", "author": "AllInOneIME",
          "summary": {"en": "Calculator: offline", "zh": "计算器：本机离线"}, "icon": "plus.forwardslash.minus", "color": "gray",
          "category": "calculate", "sample": {"en": [["12 * 3", "12 * 3 = 36"], ["15% of 80", "15% of 80 = 12"]]}},
         {"name": "days", "version": "1.0.0", "api": 1, "type": "script", "script": "index.js", "author": "AllInOneIME",
          "summary": {"en": "Date math: days until, days from now", "zh": "日期计算：还有几天、几天后"}, "icon": "calendar", "color": "red",
          "category": "calculate", "sample": {"en": [["2027-01-01 + 100", "2027-04-11"]]}},
         {"name": "define", "version": "1.0.0", "api": 1, "type": "link", "url": "https://dictionary.example.com/search?q={input}",
          "author": "AllInOneIME", "summary": {"en": "Dictionary: look up a word", "zh": "查词典：在网页词典里查"}, "icon": "book.closed",
          "color": "brown", "category": "lookup", "sample": {"en": [["serendipity"]]}},
         {"name": "emoji", "version": "1.0.0", "api": 1, "type": "prompt", "prompt": "Add fitting emoji.", "author": "AllInOneIME",
          "summary": {"en": "Emoji: adds fitting ones", "zh": "加表情：加上合适的表情"}, "icon": "face.smiling", "color": "yellow", "category": "text"},
         {"name": "stock", "version": "1.0.0", "api": 1, "type": "script", "script": "index.js", "hosts": ["quotes.example.com"],
          "author": "AllInOneIME", "summary": {"en": "Stock quotes: a symbol becomes its price", "zh": "股票行情：代码换成现价"},
          "icon": "chart.line.uptrend.xyaxis", "color": "green", "category": "lookup", "sample": {"en": [["AAPL", "AAPL 201.50"]]},
          "preferences": [{"name": "apiKey", "type": "password", "title": {"en": "API key", "zh": "API 密钥"}},
                          {"name": "market", "type": "text", "title": {"en": "Market", "zh": "市场"}, "default": "US"}]},
         {"name": "team", "version": "0.1.0", "api": 1, "type": "script", "script": "index.js",
          "summary": {"en": "Team lookup: who is on call", "zh": "值班表：今天谁值班"}, "icon": "person.2", "color": "teal"}]
        """

    private static let entriesJSON = """
        [{"name": "xe", "version": "1.0.0", "api": 1, "type": "script", "hosts": ["open.er-api.com", "api.frankfurter.dev"],
          "author": "AllInOneIME", "summary": {"en": "Currency: live rates", "zh": "汇率换算：实时汇率"}, "icon": "dollarsign.arrow.circlepath",
          "color": "green", "category": "lookup", "base": "xe/", "files": {},
          "sample": {"en": [["100 USD CNY", "100 USD = 670.69 CNY"], ["50 EUR JPY", "50 EUR = 8,120 JPY"]]}},
         {"name": "github", "version": "1.0.0", "api": 1, "type": "script", "hosts": ["api.github.com"], "author": "AllInOneIME",
          "summary": {"en": "GitHub issue: number to link", "zh": "GitHub issue：编号变链接"}, "icon": "number", "color": "indigo",
          "category": "developer", "base": "github/", "files": {}},
         {"name": "bsky", "version": "1.0.0", "api": 1, "type": "link", "url": "https://bsky.example.com/compose?text={input}",
          "summary": {"en": "Post to Bluesky: opens the browser", "zh": "发到 Bluesky：打开浏览器"}, "icon": "paperplane", "color": "blue", "category": "post",
          "base": "bsky/", "files": {}},
         {"name": "threads", "version": "1.0.0", "api": 1, "type": "link", "url": "https://threads.example.com/post?text={input}",
          "summary": {"en": "Post to Threads: opens the browser", "zh": "发到 Threads：打开浏览器"}, "icon": "at", "color": "gray", "category": "post",
          "base": "threads/", "files": {}},
         {"name": "weibo", "version": "1.0.0", "api": 1, "type": "link", "url": "https://weibo.example.com/share?title={input}",
          "summary": {"en": "Post to Weibo: opens the browser", "zh": "发微博：打开浏览器"}, "icon": "megaphone", "color": "orange", "category": "post",
          "base": "weibo/", "files": {}},
         {"name": "x", "version": "1.0.0", "api": 1, "type": "link", "url": "https://x.example.com/post?text={input}",
          "summary": {"en": "Post to X: opens the browser", "zh": "发到 X：打开浏览器"}, "icon": "square.and.arrow.up", "color": "gray", "category": "post",
          "base": "x/", "files": {}},
         {"name": "days", "version": "1.1.0", "api": 1, "type": "script", "summary": {"en": "Date math", "zh": "日期计算"},
          "icon": "calendar", "color": "red", "base": "days/", "files": {}}]
        """
}
