enum SettingsNamesHarness {
    static let swift = #"""

Platform.current.secrets = .inMemory()
MainActor.assumeIsolated { SettingsModel.looksUpKeys = false }

enum StepWatch {
    static let limit: TimeInterval = 60
    private static let lock = NSLock()
    nonisolated(unsafe) private static var last = (step: "launch", place: "the start", time: ProcessInfo.processInfo.systemUptime)

    static func reached(_ place: String, of step: String? = nil) {
        lock.withLock { last = (step ?? last.step, place, ProcessInfo.processInfo.systemUptime) }
    }

    static func start() {
        Thread.detachNewThread {
            while true {
                Thread.sleep(forTimeInterval: 1)
                let (step, place, time) = lock.withLock { last }
                guard ProcessInfo.processInfo.systemUptime - time > limit else { continue }
                FileHandle.standardError.write(Data("STUCK in the step \(step): nothing for \(Int(limit)) s after \(place)\n".utf8))
                _exit(4)
            }
        }
    }
}

@MainActor
enum NamesChild {
    static let home = NamesSamples.home
    static var item = namedCases[0]
    static var language = "en"
    static var checkIsHeld = false, heldIn: String?

    static func pump(_ seconds: TimeInterval = 0.05) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

    static func tell(_ place: String, _ texts: [String]) {
        inOrder(place, Array(Set(texts)).sorted())
    }

    static func inOrder(_ place: String, _ texts: [String]) {
        emit("\(item.name).\(language).\(place)", texts.joined(separator: "\u{1E}"))
        fflush(stdout)
        StepWatch.reached(place)
    }

    static func ax(_ node: NSObject, _ key: String) -> Any? { node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil }

    static func nodes(_ roots: [NSObject]) -> [NSObject] {
        var result: [NSObject] = []
        var seen: Set<ObjectIdentifier> = []
        func walk(_ node: NSObject, _ depth: Int) {
            guard depth < 80, seen.insert(ObjectIdentifier(node)).inserted else { return }
            result.append(node)
            for key in ["accessibilityChildren", "accessibilityRows"] {
                for child in (ax(node, key) as? [NSObject]) ?? [] { walk(child, depth + 1) }
            }
        }
        for root in roots { walk(root, 0) }
        return result
    }

    static func words(_ node: NSObject) -> [String] {
        ["accessibilityLabel", "accessibilityTitle", "accessibilityValue", "accessibilityHelp", "accessibilityHint",
         "accessibilityPlaceholderValue"].compactMap { key in
            let value = ax(node, key)
            return value as? String ?? (value as? NSAttributedString)?.string
        }
    }

    static func views(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(views) }

    static func titles(_ menu: NSMenu?) -> [String] {
        guard let menu else { return [] }
        menu.delegate?.menuNeedsUpdate?(menu)
        return menu.items.flatMap { [$0.title, $0.toolTip ?? ""] + titles($0.submenu) }
    }

    static func written(_ view: NSView) -> [String] {
        var found = [view.toolTip ?? ""]
        if let field = view as? NSTextField { found += [field.stringValue, field.placeholderString ?? ""] }
        if let text = view as? NSTextView { found.append(text.string) }
        if let week = view as? WeekStatsCardNSView { found.append(week.card?.text.commandHint ?? "") }
        if let popUp = view as? NSPopUpButton { found += titles(popUp.menu) } else if let button = view as? NSButton { found.append(button.title) }
        return found
    }

    static func rows(_ shown: [NSView]) -> [NSView] {
        var rows: [NSView] = []
        for case let table as NSTableView in shown {
            for index in 0..<table.numberOfRows {
                if let row = table.rowView(atRow: index, makeIfNecessary: true) { rows += views(row) }
            }
        }
        return rows
    }

    static func texts(_ window: NSWindow) -> [String] {
        guard let content = window.contentView else { return [] }
        let shown = views(content), rows = rows(shown)
        var found: Set<String> = []
        for node in nodes([window] + rows.map { $0 as NSObject }) { found.formUnion(words(node)) }
        for view in shown + rows { found.formUnion(written(view)) }
        found.remove("")
        return found.sorted()
    }

    static func settled(_ window: NSWindow, after before: [String] = [], atMost: TimeInterval = 10) -> [String] {
        let deadline = Date().addingTimeInterval(atMost)
        var last: [String] = []
        repeat {
            pump(0.1)
            let now = texts(window)
            if now == last, !now.isEmpty, now != before { return now }
            last = now
        } while Date() < deadline
        return last
    }

    static func window(_ view: some View, _ size: NSSize = NSSize(width: 900, height: 3400), visible: Bool = false) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size), styleMask: [.titled, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = NSHostingView(rootView: view)
        window.setContentSize(size)
        window.contentView?.layoutSubtreeIfNeeded()
        if visible { window.orderFrontRegardless() }
        return window
    }

    static func close(_ window: NSWindow) {
        window.contentView = nil
        window.close()
    }

    static func show(_ place: String, _ view: some View, _ size: NSSize = NSSize(width: 900, height: 3400)) {
        let window = window(view, size)
        tell(place, settled(window))
        close(window)
    }

    static func config() -> Config {
        var config = Config.default
        (config.uiLanguage, config.commandTrigger, config.magicChord) = (InterfaceLanguage.setting(for: language), item.stored, item.chord)
        config.setOrder([Language.chinese, .english])
        config.findRaycastScripts = false
        config.customCommands = NamesSamples.commands
        config.jargonFile = home.appendingPathComponent("no-terms.txt").path
        config.appProfiles = AppProfileSamples.profiles
        config.redaction = RedactionSettings(enabled: true, customWords: ["Project Atlas"])
        ExtensionSources.enable(NamesSamples.source, in: &config)
        return config
    }

    static func write(_ config: Config, to url: URL) {
        do {
            var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(config)) as? [String: Any] ?? [:]
            let refused: [String: Any] = ["name": "broken", "type": "run", "argv": 3]
            object["customCommands"] = (object["customCommands"] as? [Any] ?? []) + [refused]
            try JSONSerialization.data(withJSONObject: object).write(to: url)
        } catch { stop("no config: \(error)") }
    }

    static func given(_ url: URL, persists: Bool = false) -> SettingsModel {
        Config.selfTestURL = url
        let read = LiveConfig.current
        guard read.commandTrigger == item.stored, read.refusedCustomCommands.count == 1 else {
            stop("the config of \(item.name) isn't kept: \(read.commandTrigger), \(read.refusedCustomCommands.count) refused")
        }
        (UIText.commandTrigger, UIText.magicChord) = (read.commandTrigger, read.magicChord)
        var facts = Doctor.Facts()
        (facts.config, facts.accessibility) = (read, .denied)
        let told = facts
        DoctorSession.probe = { _ in
            if checkIsHeld { heldIn = UIText.language }
            while checkIsHeld { try? await Task.sleep(for: .milliseconds(20)) }
            return told
        }
        let model = SettingsModel(configURL: url, persists: persists)
        model.config.unconfirmedCommands = [CustomCommand.Unconfirmed(name: "tickets", argv: ["~/bin/tickets"])]
        model.sessionAvailability = [.claude: .ready, .codex: .ready, .antigravity: .signedOut, .kiro: .ready]
        model.expandedLists = Set(CollapsedRows.Kind.allCases)
        model.refreshPlugins()
        for command in LiveExtensions.load(model.config).commands {
            guard case let .success(source)? = command.completion else { continue }
            model.config.setCompletionSource(source, of: command, enabled: true)
        }
        model.refreshExtensions()
        model.showLibrary(NamesSamples.entries, status: ["calculator": .update(from: "1.0.0")], error: nil)
        return model
    }

    static func model(_ change: (inout Config) -> Void = { _ in }) -> SettingsModel {
        var config = config()
        change(&config)
        let url = home.appendingPathComponent("config-\(UUID().uuidString).json")
        write(config, to: url)
        return given(url)
    }

    static func assistant() -> AssistantModel {
        let assistant = AssistantModel()
        assistant.probe(now: true)
        let deadline = Date().addingTimeInterval(10)
        while assistant.checking, Date() < deadline { pump(0.02) }
        return assistant
    }

    static func pages() {
        let model = model(), assistant = assistant()
        let window = window(SettingsView(model: model, page: .common, assistant: assistant))
        var last = settled(window)
        tell("page.common", last)
        for page in SettingsPage.allCases where ![.common, .week, .commands].contains(page) {
            NotificationCenter.default.post(name: .allInOneIMEShowSettingsPage, object: nil, userInfo: ["page": page.rawValue])
            last = settled(window, after: last)
            tell("page.\(page.rawValue)", last)
        }
        close(window)
        show("page.troubleshoot", SettingsView(model: model, page: .general, assistant: assistant, troubleshootShown: true))
        for (place, query) in [("search.improve", "improve"), ("search.imessage", "imessage"), ("search.magicKey", language == "en" ? "magic key" : "魔法键")] {
            show(place, SettingsView(model: model, page: .general, assistant: assistant, query: query))
        }
        tell("search.places", Command.builtins.map { SettingsSearchResult.place(of: $0, model.config, plugins: model.plugins.map(\.name)) })
        tell("spots", SettingsSpot.allCases.flatMap { [$0.title, $0.note ?? ""] })
    }

    static func variants() {
        let cli = model { ($0.ai, $0.improveTranslates) = (.cli(.claude), true) }
        MCPServerLister.withSample(cli) {
            show("page.ai.cli", SettingsView(model: cli, page: .ai, assistant: AssistantModel()))
            show("page.connection.cli", SettingsView(model: cli, page: .connection, assistant: AssistantModel()))
        }
        let improve = model { $0.improveTranslates = true }
        show("page.aiCommands.improve", SettingsView(model: improve, page: .aiCommands, assistant: AssistantModel()))
        let caps = model { $0.switchKey = .capsLock }
        show("page.inputs.caps", SettingsView(model: caps, page: .inputs, assistant: AssistantModel()))
        everyExtension()
        let insert = model { $0.suggestionsInsert = .id }
        show("page.scripts.insert", SettingsView(model: insert, page: .scripts, assistant: AssistantModel()))
        WeekStatsShared.use(WeekStatsSamples.store(in: home.appendingPathComponent("week-\(UUID().uuidString)")), icons: WeekStatsSamples.icon)
        show("page.week", SettingsView(model: insert, page: .week, assistant: AssistantModel()))
        WeekStatsShared.use(WeekStatsStore(applicationSupportDirectory: home.appendingPathComponent("no-week-\(UUID().uuidString)")))
        show("page.week.empty", SettingsView(model: insert, page: .week, assistant: AssistantModel()))
    }

    static func everyExtension() {
        let model = model()
        model.expandedLists = []
        let window = window(SettingsView(model: model, page: .scripts, assistant: AssistantModel()), visible: true)
        press(language == "en" ? "Show all " : "显示全部 ", in: window, then: "page.scripts.all")
        close(window)
    }

    static func commands() {
        let model = model { $0.setAddon("imessage", installed: false) }
        CommandsShown.forImage = CommandsShown()
        let window = window(SettingsView(model: model, page: .commands, assistant: AssistantModel()), NSSize(width: 900, height: 2600))
        var last = settled(window)
        tell("commands.list", last)
        let builtins = ["improve", "translate", "question", "agent", "note", "reply", "tasks", "js"].map(CommandShelf.Tile.builtin)
        let plugins = ["calculator", "define", "stock", "people", "projects", "team", "xe", "rates"].map(CommandShelf.Tile.plugin)
        let others: [CommandShelf.Tile] = [.addon("imessage"), .unloaded("broken-plugin"), .own("weekly"), .own("lunch"), .own("tickets"), .refused(0), .add]
        for tile in plugins + builtins + others {
            model.commandsPlace.land(on: tile)
            last = settled(window, after: last)
            tell("tile.\(tile.id)", last)
            titles(tile, model, window)
        }
        close(window)
        CommandsShown.forImage = CommandsShown(settings: true)
        model.commandsPlace.land(on: .plugin("projects"))
        show("tile.plugin:projects.settings", SettingsView(model: model, page: .commands, assistant: AssistantModel()), NSSize(width: 900, height: 2600))
        CommandsShown.forImage = CommandsShown(query: "e")
        model.commandsPlace = CommandShelfPlace()
        show("commands.search", SettingsView(model: model, page: .commands, assistant: AssistantModel()), NSSize(width: 900, height: 2600))
        CommandsShown.forImage = CommandsShown()
    }
}

"""#
}
