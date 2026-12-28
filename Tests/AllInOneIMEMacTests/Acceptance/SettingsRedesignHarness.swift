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
        for spot in [SettingsSpot.magicKey, .autocomplete, .voiceInput, .clipboardHistory, .hideSensitive, .keyHints] {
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

    static func shelf() {
        let model = model { $0.setAddon("imessage", installed: false) }
        for (index, section) in CommandsContents(model: model, query: "", filter: .all).shelf.sections.enumerated() {
            inOrder("shelf.\(index)", [section.heading.title] + section.tiles.map(\.id))
        }
        for query in ["translate", "lunch", "calculator", "rates"] {
            inOrder("shelf.found.\(query)", CommandsContents(model: model, query: query, filter: .all).shelf.tiles.map(\.id))
        }
        let window = window(SettingsView(model: model, page: .commands, assistant: AssistantModel()))
        _ = settled(window)
        let tabs = everything(window).compactMap(role).filter { [.radioGroup, .tabGroup, .radioButton].contains($0) }
        let segments = (window.contentView.map(views) ?? []).filter { $0 is NSSegmentedControl }
        emit("tabs.\(language)", "\(tabs.count + segments.count)")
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
        timed("links", links)
        timed("foundRows", foundRowsOnTheirPages)
        timed("foundHeadings", foundHeadings)
        timed("codePage", codePage)
    }
}

"""#
}
