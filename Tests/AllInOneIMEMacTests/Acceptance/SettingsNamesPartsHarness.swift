enum SettingsNamesPartsHarness {
    static let swift = #"""

@MainActor protocol RowsOfAView { var rowsOfAView: [Any] { get } }
extension ForEach: RowsOfAView { var rowsOfAView: [Any] { data.map { content($0) } } }

extension NamesChild {
    static func button(_ label: String, in window: NSWindow) -> NSObject? {
        let buttons = nodes([window]).filter { ax($0, "accessibilityRole") as? String == NSAccessibility.Role.button.rawValue }
        return buttons.first { words($0).contains(label) } ?? buttons.first { words($0).contains { $0.hasPrefix(label + " ") } }
    }

    static func question(_ place: String, _ label: String, _ view: some View) {
        question(place, label, view) { window in
            guard let button = button(label, in: window) else { return false }
            _ = button.perform(NSSelectorFromString("accessibilityPerformPress"))
            return true
        }
    }

    static func question(_ place: String, _ label: String, _ view: some View, asking: (NSWindow) -> Bool, answering: (NSWindow) -> Void = { _ in }) {
        let window = window(view, NSSize(width: 900, height: 1400), visible: true)
        defer { close(window) }
        _ = settled(window)
        let before = Set(NSApp.windows.map { ObjectIdentifier($0) })
        func asked() -> NSWindow? {
            window.attachedSheet ?? NSApp.windows.first { $0.isVisible && !before.contains(ObjectIdentifier($0)) }
        }
        guard asking(window) else { return tell(place, ["no button: " + label]) }
        let deadline = Date().addingTimeInterval(10)
        while asked() == nil, Date() < deadline { pump() }
        guard let sheet = asked() else { return tell(place, ["no question after: " + label]) }
        tell(place, settled(sheet))
        answering(sheet)
        if window.attachedSheet === sheet { window.endSheet(sheet) } else if sheet.isVisible { sheet.close() }
        pump(0.2)
    }

    static func questions() {
        let model = model { $0.setAddon("imessage", installed: true) }
        let tiles: [(String, CommandShelf.Tile)] = [
            ("own", .own("weekly")), ("suggestions", .own("tickets")), ("refused", .refused(0)), ("plugin", .plugin("define")), ("addon", .addon("imessage")),
            ("builtin", .builtin("translate")),
        ]
        for (name, tile) in tiles {
            model.commandsPlace.land(on: tile)
            question("question.\(name)", language == "en" ? "Remove…" : "移除…", SettingsView(model: model, page: .commands, assistant: AssistantModel()))
        }
        AICommandsList.openedForImage = "weekly"
        question("question.ai", language == "en" ? "Remove" : "移除", Form { Section { AICommandsList(model: model) } }.formStyle(.grouped))
        AICommandsList.openedForImage = nil
    }

    static func strings(_ value: Any, _ depth: Int = 0) -> [String] {
        if let text = value as? String { return [text] }
        if let each = value as? any RowsOfAView { return each.rowsOfAView.flatMap { strings($0, depth + 1) } }
        let mirror = Mirror(reflecting: value)
        guard depth < 30, mirror.displayStyle != .class else { return [] }
        return mirror.children.flatMap { strings($0.value, depth + 1) }
    }

    static func editor(_ config: Config) {
        let view = CommandEditor(edit: CommandEdit(index: 0, command: NamesSamples.commands[0]), others: [], config: config, onSave: { _ in true })
        show("editor", view, NSSize(width: 560, height: 600))
        tell("editor.examples", items(ofMenu: language == "en" ? "Start from an Example" : "从例子开始", in: view))
    }

    static func parts() {
        let config = model().config, source = NamesSamples.source
        editor(config)
        let review = ExtensionSourceReview.make(bundleFolder: ExtensionSources.bundleFolder(for: source), path: "", url: source.url,
                                                commit: String(repeating: "a1", count: 20), commitDate: nil, config: config)
        show("review", ExtensionSourceReviewView(review: review), NSSize(width: 640, height: 1000))
    }

    static func list() {
        var config = config()
        let commands = LiveExtensions.load(config).commands
        for command in commands where command.name == "bm" { config.setShownInCommandList(command.id, false) }
        config.disabledExtensions = commands.filter { $0.name == "deploy" }.map(\.id)
        let url = home.appendingPathComponent("config-list-\(item.name).json")
        write(config, to: url)
        print("LIST\t\(item.name)\tbegin")
        let status = ExtensionSourceCommands.list(["--config", url.path])
        print("LIST\t\(item.name)\tend\t\(status)")
        fflush(stdout)
        speak(language)
    }

    static func waitForChord(_ model: SettingsModel) {
        let deadline = Date().addingTimeInterval(15)
        while model.config.magicChord?.keyCode != item.chord?.keyCode, Date() < deadline { pump() }
        if model.config.magicChord?.keyCode != item.chord?.keyCode { stop("the open window never took the combination") }
    }

    static func fileChanges() {
        WeekStatsShared.use(WeekStatsStore(applicationSupportDirectory: home.appendingPathComponent("no-week-\(UUID().uuidString)")))
        CommandsShown.forImage = CommandsShown(settings: true)
        for page in [SettingsPage.agent, .notes, .privacy, .common, .aiCommands, .advanced, .about, .week, .commands, .scripts] {
            var config = config()
            config.magicChord = nil
            let url = home.appendingPathComponent("config-open-\(UUID().uuidString).json")
            write(config, to: url)
            let model = given(url, persists: true)
            model.libraryBusy = true
            model.commandsPlace.land(on: .plugin("projects"))
            let window = window(SettingsView(model: model, page: page, assistant: AssistantModel()))
            let before = settled(window)
            tell("open.\(page.rawValue).before", before)
            config.magicChord = item.chord
            write(config, to: url)
            NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
            waitForChord(model)
            tell("open.\(page.rawValue).after", settled(window, after: before, atMost: 5))
            close(window)
        }
        CommandsShown.forImage = CommandsShown()
    }

    static func recorded() {
        let model = model { $0.magicChord = nil }
        let window = window(SettingsView(model: model, page: .common, assistant: assistant()))
        var last = settled(window)
        let dialog = MagicKeyDialog(settings: model, chordTakers: NobodyTakes())
        dialog.recordRecommended()
        waitForChord(model)
        for page in SettingsPage.allCases where page != .common {
            NotificationCenter.default.post(name: .allInOneIMEShowSettingsPage, object: nil, userInfo: ["page": page.rawValue])
            last = settled(window, after: last)
            tell("recorded.\(page.rawValue)", last)
        }
        close(window)
    }

    static func timed(_ name: String, _ work: @MainActor () -> Void) {
        let start = Date()
        StepWatch.reached("the start", of: "\(item.name).\(language).\(name)")
        work()
        emit("time.\(item.name).\(language).\(name)", String(format: "%.1f", Date().timeIntervalSince(start)))
        fflush(stdout)
    }

    static func run(_ spoken: String) {
        (PluginSamples.shown, PluginSamples.skipped) = (NamesSamples.installed, NamesSamples.skipped)
        ICloudSyncSection.shownEntitled = true
        ICloudSyncController.shared.show(status: .synced(Date()), lastSync: Date())
        for program in ["claude", "gemini", "kiro-cli"] { AgentAvailability.pretend(program, installed: true) }
        NamesSamples.extensions()
        speak(spoken)
        for given in namedCases {
            (item, language) = (given, spoken)
            timed("pages", pages)
            timed("variants", variants)
            timed("commands", commands)
            timed("questions", questions)
            timed("parts", parts)
            if spoken == "en" { timed("list", list) }
            guard given.chord != nil else { continue }
            timed("fileChanges", fileChanges)
            timed("recorded", recorded)
        }
        timed("looksOfATile", looksOfATile)
        timed("languageChanges", languageChanges)
        timed("addMenus", addMenus)
        timed("hiddenAtDefault", hiddenAtDefault)
        timed("walk", walk)
    }
}

MainActor.assumeIsolated {
    StepWatch.start()
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.finishLaunching()
    _ = app.perform(Selector(("accessibilitySetValue:forAttribute:")), with: true as NSNumber, with: "AXEnhancedUserInterface")
    LiveExtensions.shownFound = []
    let way = (try? String(contentsOf: NamesSamples.home.appendingPathComponent("way"), encoding: .utf8)) ?? ""
    switch way {
    case "en", "zh-Hans": NamesChild.run(way)
    case "shift": ShiftChild.run()
    case "redesign-en", "redesign-zh-Hans": NamesChild.redesign(String(way.dropFirst("redesign-".count)))
    default: stop("no way to go: \(way)")
    }
}
fflush(stdout)
_exit(0)

"""#
}
