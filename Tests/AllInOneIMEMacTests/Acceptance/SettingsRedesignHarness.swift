enum SettingsRedesignHarness {
    static let swift = #"""

extension NamesChild {
    static func everything(_ window: NSWindow) -> [NSObject] {
        let shown = window.contentView.map(views) ?? []
        return nodes([window] + rows(shown).map { $0 as NSObject })
    }

    static func phrases(_ node: NSObject, _ keys: [String]) -> [String] {
        keys.compactMap { ax(node, $0) as? String }.filter { !$0.isEmpty }
    }

    static func drawn(_ window: NSWindow) -> [String] {
        var found = everything(window).flatMap { phrases($0, ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"]) }
        let shown = window.contentView.map(views) ?? []
        for view in shown + rows(shown) {
            if let field = view as? NSTextField { found.append(field.stringValue) }
            if let button = view as? NSButton, !(button is NSPopUpButton) { found.append(button.title) }
        }
        return found.filter { !$0.isEmpty }
    }

    static func name(_ node: NSObject) -> String { phrases(node, ["accessibilityLabel", "accessibilityTitle"]).first ?? "" }

    static func helpButtons(_ window: NSWindow) -> [NSObject] {
        everything(window).filter { node in
            guard role(node) == .button else { return false }
            return language == "en" ? name(node).hasPrefix("What ") && name(node).hasSuffix(" does") : name(node).hasSuffix("是做什么的")
        }
    }

    static func look(_ place: String, _ view: some View) {
        let window = window(view)
        _ = settled(window)
        tell("drawn.\(place)", drawn(window))
        tell("helps.\(place)", helpButtons(window).map { name($0) + "\u{1F}" + (phrases($0, ["accessibilityHelp", "accessibilityHint"]).first ?? "") })
        close(window)
    }

    static func everySetting(_ ai: AIChoice) -> SettingsModel {
        model { config in
            (config.textReplacements, config.useSelection, config.improveTranslates) = (false, false, true)
            (config.suggestionsInsert, config.codingLanguage, config.ai) = (.title, "python", ai)
        }
    }

    static func baseURL(_ url: String?, found: Bool = false) -> SettingsModel {
        let model = model { config in
            config.ai = .provider(.anthropic)
            config.anthropic.baseURL = url
        }
        if found { model.spot = .baseURL }
        return model
    }

    static func everyPage() {
        tell("spots.all", SettingsSpot.allCases.map(\.rawValue))
        let model = everySetting(.provider(.anthropic))
        for page in SettingsPage.allCases {
            look(page.rawValue, SettingsView(model: model, page: page, inputTab: .language(.chinese), assistant: AssistantModel()))
        }
        look("language.code", SettingsView(model: model, page: .language, inputTab: .code, assistant: AssistantModel()))
        look("connection.ownBaseURL", SettingsView(model: baseURL("https://relay.example.com/v1"), page: .connection, assistant: AssistantModel()))
        look("connection.foundBaseURL", SettingsView(model: baseURL(nil, found: true), page: .connection, assistant: AssistantModel()))
        look("connection.bedrock", SettingsView(model: everySetting(.provider(.bedrock)), page: .connection, assistant: AssistantModel()))
        let cli = everySetting(.cli(.claude))
        MCPServerLister.withSample(cli) { look("connection.cli", SettingsView(model: cli, page: .connection, assistant: AssistantModel())) }
        look("learned", LearnedSheet(model: model) {})
    }

    static func typingBlocks() {
        let model = atDefaults(), window = window(SettingsView(model: model, page: .common, assistant: AssistantModel()), visible: true)
        _ = settled(window)
        tell("drawn.typing", drawn(window))
        inOrder("typing.buttons", everything(window).filter { role($0) == .button }.compactMap { node in
            guard let place = (ax(node, "accessibilityFrame") as? NSValue)?.rectValue, !name(node).isEmpty else { return nil }
            return [String(Int(place.midX)), String(Int(place.midY)), name(node)].joined(separator: "\u{1F}")
        })
        for mark in helpButtons(window) {
            let before = model.config
            _ = mark.perform(NSSelectorFromString("accessibilityPerformPress"))
            pump(0.3)
            emit("press.\(language).\(name(mark))", "\(model.config == before)")
        }
        close(window)
    }

    static func helpBubbles() {
        inOrder("demos", SettingsSpot.allCases.filter { $0.help?.demo != nil }.map(\.rawValue))
        for spot in [SettingsSpot.magicKey, .autocomplete, .voiceInput, .clipboardHistory, .hideSensitive, .translateAsYouType, .keyHints] {
            guard let help = spot.help else { continue }
            let hover = HoverOpening()
            let window = window(HelpMark(help: help, hover: hover).frame(width: 200, height: 100), NSSize(width: 200, height: 100), visible: true)
            _ = settled(window)
            let closed = !hover.open
            for mark in helpButtons(window).prefix(1) { _ = mark.perform(NSSelectorFromString("accessibilityPerformPress")) }
            pump(0.3)
            inOrder("bubble.\(spot.rawValue).opens", ["\(closed)", "\(hover.open)"])
            close(window)
            let shut = HoverOpening()
            look("bubble.\(spot.rawValue)", HelpBubble(help: help, clock: { demo, _ in demo.still }, hover: shut))
        }
    }

    static func withItsLanguagePacks() {
        var facts = Doctor.Facts()
        (facts.config, facts.accessibility) = (LiveConfig.current, .denied)
        for pack in LanguagePack.catalog { facts.packs[pack.language] = .installed }
        let told = facts
        DoctorSession.probe = { _ in told }
    }

    static func promises() {
        for (name, checks, sends) in [("both", true, true), ("noID", true, false), ("off", false, true)] {
            let model = atDefaults { ($0.checkForUpdates, $0.sendsInstallID) = (checks, sends) }
            look("general.\(name)", SettingsView(model: model, page: .general, assistant: AssistantModel()))
        }
        for on in [true, false] {
            let model = atDefaults { config in
                config.voiceInput = on
                config.clipboardHistory = on ? nil : false
            }
            withItsLanguagePacks()
            let window = window(SettingsView(model: model, page: .common, assistant: AssistantModel()))
            pump(1)
            _ = settled(window)
            tell("drawn.typing.\(on ? "on" : "off")", drawn(window))
            let missing = [Language.chinese, .english].contains { model.installedModels[$0] == false }
            inOrder("typing.\(on ? "on" : "off").facts", ["\(VoiceInput.isSupported)", "\(missing)", "\(model.microphone == .granted)",
                                                         "\(ClipboardHistoryShared.access == .allowed)"])
            close(window)
        }
        for (name, ai) in [("ready", AIChoice.cli(.claude)), ("signedOut", .cli(.antigravity))] {
            let model = atDefaults { $0.ai = ai }
            look("ai.\(name)", SettingsView(model: model, page: .ai, assistant: AssistantModel()))
            look("connection.\(name)", SettingsView(model: model, page: .connection, assistant: AssistantModel()))
        }
    }

    static func tellShelf(_ place: String, _ model: SettingsModel) {
        for (index, section) in CommandsContents(model: model, query: "", filter: .all).shelf.sections.enumerated() {
            inOrder("\(place).\(index)", [section.heading.title] + section.tiles.map(\.id))
        }
    }

    static func tileNodes(_ tile: CommandShelf.Tile, _ model: SettingsModel, among shown: [NSObject]) -> [NSObject] {
        let look = CommandsContents(model: model, query: "", filter: .all).look(tile), comma = language == "en" ? ", " : "，"
        let start = [look.title, look.nameBelow].filter { !$0.isEmpty }.joined(separator: comma)
        return shown.filter { node in
            guard role(node) == .button, let label = words(node).first(where: { !$0.isEmpty }) else { return false }
            return label == start || label.hasPrefix(start + comma)
        }
    }

    static func customActions(_ node: NSObject) -> [NSAccessibilityCustomAction] {
        (ax(node, "accessibilityCustomActions") as? [NSAccessibilityCustomAction]) ?? []
    }

    static func tellOffers(_ place: String, _ model: SettingsModel, _ window: NSWindow) {
        let shown = nodes([window])
        for (index, section) in CommandsContents(model: model, query: "", filter: .all).shelf.sections.enumerated() {
            inOrder("offers.\(place).\(index)", section.tiles.map { tile -> String in
                let found = tileNodes(tile, model, among: shown)
                let names = found.isEmpty ? ["not drawn"] : found.flatMap(customActions).map { $0.name }
                return ([tile.id] + names).joined(separator: "\u{1F}")
            })
        }
    }

    static func act(_ name: String, on tile: CommandShelf.Tile, _ model: SettingsModel, _ window: NSWindow) -> Bool {
        let actions = tileNodes(tile, model, among: nodes([window])).flatMap(customActions)
        guard let action = actions.first(where: { $0.name == name }) else { return false }
        if let handler = action.handler { return handler() }
        guard let target = action.target as? NSObject, let selector = action.selector else { return false }
        _ = target.perform(selector, with: action)
        return true
    }

    static func isGone(_ tile: CommandShelf.Tile, _ model: SettingsModel) -> Bool {
        if case let .builtin(name) = tile {
            return Command.builtins.first { $0.name == name }.flatMap { BuiltinText.preset(of: $0, in: model) }?.deleted == true
        }
        let sections = CommandsContents(model: model, query: "", filter: .all).shelf.sections
        return !sections.contains { $0.heading == .removable && $0.tiles.contains(tile) }
    }

    static func chooseByPressing(_ tiles: [CommandShelf.Tile], _ model: SettingsModel, _ window: NSWindow) {
        for tile in tiles {
            let before = Set(NSApp.windows.map { ObjectIdentifier($0) })
            for node in tileNodes(tile, model, among: nodes([window])).prefix(1) { _ = node.perform(NSSelectorFromString("accessibilityPerformPress")) }
            pump(0.5)
            let asked = window.attachedSheet != nil || NSApp.windows.contains { $0.isVisible && !before.contains(ObjectIdentifier($0)) }
            inOrder("pressed.\(tile.id)", ["\(model.commandsPlace.picked(searching: false) == tile)", "\(asked)", "\(isGone(tile, model))"])
        }
    }

    static func askThenCancel(_ place: String, _ tile: CommandShelf.Tile, _ model: SettingsModel, asking: (NSWindow) -> Bool) {
        var gone: [Bool] = []
        question(place, "Remove…", SettingsView(model: model, page: .commands, assistant: AssistantModel()), asking: asking, answering: { _ in
            gone.append(isGone(tile, model))
        })
        gone.append(isGone(tile, model))
        inOrder("\(place).gone", gone.map { "\($0)" })
    }

    static func confirm(_ tile: CommandShelf.Tile, _ model: SettingsModel) {
        let (ask, remove) = language == "en" ? ("Remove…", "Remove") : ("移除…", "移除")
        let view = SettingsView(model: model, page: .commands, assistant: AssistantModel())
        question("confirmed.\(tile.id)", ask, view, asking: { act(ask, on: tile, model, $0) }, answering: { sheet in
            _ = button(remove, in: sheet)?.perform(NSSelectorFromString("accessibilityPerformPress"))
            let deadline = Date().addingTimeInterval(5)
            while !isGone(tile, model), Date() < deadline { pump() }
        })
        inOrder("confirmed.\(tile.id).gone", ["\(isGone(tile, model))"])
    }

    static func addBack(_ tile: CommandShelf.Tile, _ model: SettingsModel) {
        model.commandsPlace.land(on: tile)
        let window = window(SettingsView(model: model, page: .commands, assistant: AssistantModel()), visible: true)
        _ = settled(window)
        let found = button(language == "en" ? "Add Back" : "加回来", in: window)
        _ = found?.perform(NSSelectorFromString("accessibilityPerformPress"))
        pump(0.5)
        inOrder("addedBack.\(tile.id)", ["\(found != nil)", "\(isGone(tile, model))"])
        close(window)
    }

    static func removals() {
        let model = model { $0.setAddon("imessage", installed: true) }, remove = language == "en" ? "Remove…" : "移除…"
        let presets: [CommandShelf.Tile] = [.builtin("translate"), .builtin("improve")]
        let others: [CommandShelf.Tile] = [.own("weekly"), .refused(0), .plugin("define"), .addon("imessage"), .unloaded("broken-plugin")]
        tellShelf("shelf.installed", model)
        let window = window(SettingsView(model: model, page: .commands, assistant: AssistantModel()), visible: true)
        _ = settled(window)
        tellOffers("installed", model, window)
        chooseByPressing(presets + others, model, window)
        close(window)
        for tile in presets + others { askThenCancel("asks.\(tile.id)", tile, model) { act(remove, on: tile, model, $0) } }
        for tile in presets {
            model.commandsPlace.land(on: tile)
            askThenCancel("asks.top.\(tile.id)", tile, model) { pressButton(remove, in: $0) }
        }
        for tile in presets + [.own("weekly"), .refused(0), .addon("imessage")] { confirm(tile, model) }
        tellShelf("shelf.removed", model)
        let after = self.window(SettingsView(model: model, page: .commands, assistant: AssistantModel()))
        _ = settled(after)
        tellOffers("removed", model, after)
        close(after)
        for tile in presets { addBack(tile, model) }
    }

    static func pressButton(_ label: String, in window: NSWindow) -> Bool {
        guard let button = button(label, in: window) else { return false }
        _ = button.perform(NSSelectorFromString("accessibilityPerformPress"))
        return true
    }

    static func removeInTheEditor(_ tile: CommandShelf.Tile, confirms: Bool, _ model: SettingsModel) {
        let (edit, remove) = language == "en" ? ("Edit…", "Remove") : ("编辑…", "移除")
        let place = "editor.\(tile.id).\(confirms ? "confirmed" : "cancelled")"
        var steps: [Bool] = []
        model.route = SettingsRoute()
        model.commandsPlace.land(on: tile)
        question(place, remove, SettingsView(model: model, page: .commands, assistant: AssistantModel()), asking: { shown in
            let before = texts(shown)
            guard pressButton(edit, in: shown) else { return false }
            _ = settled(shown, after: before)
            let pressed = pressButton(remove, in: shown)
            steps.append(isGone(tile, model))
            return pressed
        }, answering: { sheet in
            steps.append(isGone(tile, model))
            steps.append((confirms ? [remove] : ["Cancel", "取消"]).contains { pressButton($0, in: sheet) })
            pump(1)
        })
        steps.append(isGone(tile, model))
        inOrder("\(place).steps", steps.map { "\($0)" })
    }

    static func removalsInTheEditor() {
        for tile in [CommandShelf.Tile.builtin("translate"), .builtin("improve")] {
            let model = model()
            for confirms in [false, true] { removeInTheEditor(tile, confirms: confirms, model) }
        }
    }

    static func removalsWhileInstalling() {
        let model = model(), remove = language == "en" ? "Remove…" : "移除…"
        let window = window(SettingsView(model: model, page: .commands, assistant: AssistantModel()), visible: true)
        for busy in ["calculator", "rates", "broken-plugin", nil] as [String?] {
            let place = "installing.\(busy ?? "none")"
            model.installingPlugin = busy
            pump(0.3)
            _ = settled(window)
            tellOffers(place, model, window)
            for name in ["calculator", "define"] {
                model.commandsPlace.land(on: .plugin(name))
                pump(0.3)
                _ = settled(window)
                let enabled = button(remove, in: window).map { "\(ax($0, "isAccessibilityEnabled") as? Bool == true)" }
                inOrder("\(place).top.\(name)", [enabled ?? "no button"])
            }
        }
        close(window)
    }

    static func shelf() {
        let model = model { $0.setAddon("imessage", installed: false) }
        tellShelf("shelf", model)
        inOrder("shelf.builtins", Command.included.map { CommandShelf.Tile.builtin($0.name).id })
        for query in ["translate", "lunch", "calculator", "rates"] {
            inOrder("shelf.found.\(query)", CommandsContents(model: model, query: query, filter: .all).shelf.tiles.map(\.id))
        }
        let window = window(SettingsView(model: model, page: .commands, assistant: AssistantModel()))
        _ = settled(window)
        let tabs = everything(window).compactMap(role).filter { [.radioGroup, .tabGroup, .radioButton].contains($0) }
        let segments = (window.contentView.map(views) ?? []).filter { $0 is NSSegmentedControl }
        emit("tabs.\(language)", "\(tabs.count + segments.count)")
        tellOffers("shelf", model, window)
        close(window)
        CommandsShown.forImage = CommandsShown(query: "bookmarks")
        look("commands.scripts", SettingsView(model: model, page: .commands, assistant: AssistantModel()))
        CommandsShown.forImage = CommandsShown()
    }

    static func links() {
        let english = language == "en"
        let more = ["Candidate layout": "候选排列", "Autocomplete (Beta)": "续写（Beta）", "Voice typing": "语音输入", "Clipboard history": "剪贴板历史"]
        var links: [(name: String, page: SettingsPage, start: String)] = more.map { title in
            (title.key, .common, english ? "More settings for \(title.key)" : "\(title.value)的更多设置")
        }
        links += [("Input languages", .common, english ? "Input languages: " : "输入语言："),
                  ("Model and Connection", .ai, english ? "Model and Connection" : "模型和连接"),
                  ("Scripts, Sources and Suggestions", .commands, english ? "Scripts, Sources and Suggestions" : "脚本、来源和建议"),
                  ("Software Update", .general, english ? "Software Update" : "软件更新"), ("This Week", .general, english ? "This Week" : "本周"),
                  ("Advanced", .general, english ? "Advanced" : "高级"), ("Version", .general, english ? "Version" : "版本")]
        for link in links {
            let window = window(SettingsView(model: atDefaults { $0.ai = .cli(.claude) }, page: link.page, assistant: AssistantModel()), visible: true)
            press(link.start, in: window, then: "link.\(link.name)")
            close(window)
        }
    }

    static func redesign(_ spoken: String) {
        (PluginSamples.shown, PluginSamples.skipped) = (NamesSamples.installed, NamesSamples.skipped)
        ICloudSyncSection.shownEntitled = true
        ICloudSyncController.shared.show(status: .synced(Date()), lastSync: Date())
        for program in ["claude", "gemini", "kiro-cli"] { AgentAvailability.pretend(program, installed: true) }
        NamesSamples.extensions()
        speak(spoken)
        guard let at = namedCases.first(where: { $0.chord == nil && $0.stored == "@" }) else { stop("no case with @ alone") }
        (item, language) = (at, spoken)
        timed("everyPage", everyPage)
        timed("typingBlocks", typingBlocks)
        timed("helpBubbles", helpBubbles)
        timed("promises", promises)
        timed("shelf", shelf)
        timed("removals", removals)
        timed("removalsInTheEditor", removalsInTheEditor)
        timed("removalsWhileInstalling", removalsWhileInstalling)
        timed("links", links)
        timed("foundRows", foundRowsOnTheirPages)
        timed("foundHeadings", foundHeadings)
        timed("codePage", codePage)
    }
}

"""#
}
