import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

@MainActor
enum PanelShowcase {
    static let backdrop = CGRect(x: 120, y: 160, width: 760, height: 450)

    static func run(output: URL, dark: Bool, chinese: Bool, options: [String]) -> Never {
        if options.contains("contrast") { PanelContrastShowcase.run(output: output) }
        if options.contains("screen") { runOnScreen(output: output, dark: dark, chinese: chinese) }
        PanelWidgetsShowcase.run(output: output, dark: dark, chinese: chinese, options: options)
    }

    static func runOnScreen(output: URL, dark: Bool, chinese: Bool) -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        UIText.choice = chinese ? "zh" : "en"
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)

        let back = NSWindow(contentRect: backdrop, styleMask: [.borderless], backing: .buffered, defer: false)
        back.contentView = NSHostingView(rootView: Backdrop(chinese: chinese))
        back.level = .normal
        back.orderFrontRegardless()

        func capture(_ name: String) {
            let height = NSScreen.screens[0].frame.height
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            task.arguments = [
                "-x", "-R", "\(Int(backdrop.minX)),\(Int(height - backdrop.maxY)),\(Int(backdrop.width)),\(Int(backdrop.height))",
                output.appendingPathComponent(name).path,
            ]
            try? task.run()
            task.waitUntilExit()
            print("  \(output.appendingPathComponent(name).path)")
        }
        let footer = chinese ? "空格 选词 · 开头打 @ 用命令" : "Space picks · @ for commands"
        let line = NSRect(x: backdrop.minX + 60, y: backdrop.maxY - 150, width: 2, height: 20)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            MainActor.assumeIsolated {
                let rows = (chinese ? ["哦", "噢", "喔", "欧", "偶"] : ["oh", "ok", "of", "on", "out"]).enumerated().map {
                    PanelModel.Row(label: "\($0.offset + 1)", text: $0.element, kind: .candidate)
                }
                CandidatePanel.shared.appearance = appearance
                CandidatePanel.shared.show(PanelModel(rows: rows, highlighted: 0, footer: footer), anchor: line)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            MainActor.assumeIsolated {
                capture("candidates.png")
                let rows = (chinese ? ["我们", "我门", "握们", "沃们", "卧"] : ["we", "well", "were", "went", "west"]).enumerated().map {
                    PanelModel.Row(label: "\($0.offset + 1)", text: $0.element, kind: .candidate)
                }
                CandidatePanel.shared.show(
                    PanelModel(
                        rows: rows, highlighted: 1, footer: footer,
                        detail: chinese ? "第 1 页" : "page 1", horizontal: true),
                    anchor: line)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
            MainActor.assumeIsolated {
                capture("candidates-horizontal.png")
                CandidatePanel.shared.hide()
                back.orderOut(nil)
                captureLanguageMenu(output: output, appearance: appearance)
            }
        }
        app.run()
        exit(0)
    }

    static func captureLanguageMenu(output: URL, appearance: NSAppearance?) {
        let config = FileManager.default.temporaryDirectory.appendingPathComponent("allinoneime-showcase-\(UUID().uuidString).json")
        try? Config.default.write(to: config)
        SettingsModel.looksUpKeys = false
        let menus: [(page: SettingsPage, item: String, file: String, setUp: (SettingsModel) -> Void)] = [
            (.interface, tr("跟随系统", "Follow the system"), "language-menu.png", { _ in }),
            (
                .notes, tr("文件夹（Obsidian 等）", "Folder (Obsidian or any)"), "note-save-to-menu.png",
                { $0.config.notes = NoteSettings(destination: .folder, folder: "~/Vault/Inbox") }
            ),
        ]
        func capture(_ index: Int) {
            guard index < menus.count else {
                try? FileManager.default.removeItem(at: config)
                exit(0)
            }
            let menu = menus[index]
            let model = SettingsModel(configURL: config, persists: false)
            menu.setUp(model)
            let frame = NSRect(x: backdrop.minX, y: backdrop.minY + 10, width: 880, height: 640)
            let shot = NSRect(x: frame.minX - 24, y: frame.minY - 150, width: frame.width + 24 + 60, height: frame.height + 150 + 24)
            let plain = NSWindow(contentRect: shot, styleMask: [.borderless], backing: .buffered, defer: false)
            plain.backgroundColor = NSColor(calibratedWhite: appearance?.name == .darkAqua ? 0.16 : 0.93, alpha: 1)
            plain.isReleasedWhenClosed = false
            plain.orderFrontRegardless()
            let window = NSWindow(contentRect: frame, styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.appearance = appearance
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: SettingsView(model: model, page: menu.page))
            window.orderFrontRegardless()
            NSApp.activate()
            window.makeKey()
            func popUps(in view: NSView) -> [NSPopUpButton] {
                (view as? NSPopUpButton).map { [$0] } ?? view.subviews.flatMap(popUps)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                MainActor.assumeIsolated {
                    guard let view = window.contentView,
                        let button = popUps(in: view).first(where: { $0.title == menu.item })
                    else {
                        print("  no menu with \(menu.item) found")
                        window.close()
                        plain.close()
                        return capture(index + 1)
                    }
                    button.scrollToVisible(
                        button.bounds.insetBy(dx: 0, dy: -60).offsetBy(dx: 0, dy: button.isFlipped ? 340 : -340)
                            .union(button.bounds))
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        MainActor.assumeIsolated {
                            let height = NSScreen.screens[0].frame.height
                            let path = output.appendingPathComponent(menu.file).path
                            let open = button.menu
                            Thread.detachNewThread {
                                Thread.sleep(forTimeInterval: 1.0)
                                let task = Process()
                                task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                                task.arguments = [
                                    "-x", "-R", "\(Int(shot.minX)),\(Int(height - shot.maxY)),\(Int(shot.width)),\(Int(shot.height))", path,
                                ]
                                try? task.run()
                                task.waitUntilExit()
                                print("  \(path)")
                                RunLoop.main.perform(inModes: [.eventTracking, .common, .default]) { open?.cancelTracking() }
                            }
                            button.performClick(nil)
                            window.close()
                            plain.close()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { MainActor.assumeIsolated { capture(index + 1) } }
                        }
                    }
                }
            }
        }
        capture(0)
    }

    private struct Backdrop: View {
        let chinese: Bool
        var body: some View {
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.98, green: 0.6, blue: 0.3), Color(red: 0.92, green: 0.3, blue: 0.45),
                        Color(red: 0.6, green: 0.3, blue: 0.9), Color(red: 0.25, green: 0.55, blue: 0.95),
                    ],
                    startPoint: .topLeading, endPoint: .bottomTrailing)
                VStack(alignment: .leading, spacing: 14) {
                    Text(chinese ? "第四季度计划" : "Q4 Planning").font(.system(size: 44, weight: .heavy))
                    Text("• " + (chinese ? "上线新手引导" : "Ship the onboarding flow")).font(.system(size: 24, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(40)
            }
            .frame(width: PanelShowcase.backdrop.width, height: PanelShowcase.backdrop.height)
        }
    }
}

@MainActor
enum SettingsPageImages {
    static func run(output: URL, options: [String]) -> Never {
        func value(_ name: String) -> String? { options.first { $0.hasPrefix(name + "=") }.map { String($0.dropFirst(name.count + 1)) } }
        let (chinese, dark) = (options.contains("zh"), options.contains("dark"))
        if options.contains("plugin-library") { PluginLibraryImages.run(output: output, options: options) }
        if options.contains("magickey-images") { MagicKeyImages.run(output: output, chinese: chinese, dark: dark, language: value("lang")) }
        if options.contains("sidebar-images") { SettingsSidebarImages.run(output: output, chinese: chinese, dark: dark) }
        if let step = value("start").flatMap(Int.init) { StartImages.run(output: output, step: step, chinese: chinese, dark: dark) }
        run(
            output: output, chinese: chinese, dark: dark, extensions: value("extensions"), update: value("update"),
            agent: value("agent"), doctor: value("doctor"), lists: options,
            width: value("width").flatMap(Double.init).map { CGFloat($0) } ?? 880)
    }

    private static func useLearnedSamples(in folder: URL) {
        LearnedShared.store = LearnedSamples.store(in: folder)
        WeekStatsShared.use(WeekStatsSamples.store(in: folder.appendingPathComponent("week-stats")), icons: WeekStatsSamples.icon)
    }

    static func run(
        output: URL, chinese: Bool, dark: Bool, extensions: String? = nil, update: String? = nil,
        agent: String? = nil, doctor: String? = nil, lists: [String] = [], width: CGFloat = 880
    ) -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        UIText.choice = chinese ? "zh" : "en"
        let model = SettingsModel(configURL: Config.defaultURL, persists: false)
        model.profileShownAs = "default"
        AWSProfileSamples.use(in: model)
        if !model.config.inputLanguages.contains(.chinese) { model.config.setOrder(model.config.inputLanguages + [.chinese]) }
        if model.config.fuzzyPinyin.isEmpty { model.config.fuzzyPinyin = SettingsModel.fuzzyDefaults }
        if model.config.codingLanguage == nil { model.config.codingLanguage = "python" }
        model.config.appProfiles = AppProfileSamples.profiles
        model.config.redaction = RedactionSettings(enabled: true, customWords: ["Project Atlas", "Phoenix"])
        let learnedSamples = output.appendingPathComponent(".samples-learned-\(UUID().uuidString)")
        useLearnedSamples(in: learnedSamples)
        model.config.extensionSources = ExtensionSourceSamples.sources
        for source in model.config.extensionSources { ExtensionSources.enable(source, in: &model.config) }
        ExtensionSourceController.shared.show(ExtensionSourceSamples.statuses())
        ExtensionSourcesSection.shownLoaded = ExtensionSourceSamples.loaded
        if let extensions {
            let paths = extensions.split(separator: ",").map { ExtensionStore.abbreviated((String($0) as NSString).expandingTildeInPath) }
            model.config.extensionFolders = Array(paths.prefix(1))
            model.config.findRaycastScripts = paths.count > 1
            model.config.hiddenExtensionFolders = []
            LiveExtensions.shownFound = Array(paths.dropFirst())
            for command in LiveExtensions.load(model.config).commands {
                guard case let .success(source)? = command.completion else { continue }
                model.config.setCompletionSource(source, of: command, enabled: true)
            }
        }
        if let agent { useAgent(agent, in: model) }
        model.config.iCloudSync = ICloudSyncSettings(enabled: true)
        ICloudSyncSection.shownEntitled = true
        model.config.iCloudSync.keys = true
        ICloudSyncController.shared.show(status: .synced(Date().addingTimeInterval(-120)), lastSync: Date().addingTimeInterval(-120))
        if let update {
            let updates = UpdateController.shared
            updates.lastChecked = Date().addingTimeInterval(-2 * 3600)
            updates.updatesInPlace = true
            switch update {
            case "available": updates.state = .available(.sample())
            case "downloading": updates.state = .downloading(.sample(), 0.42)
            case "failed": updates.state = .failed(UpdateText.describe(UpdateError.hashMismatch), .sample())
            case "updated":
                updates.state = .upToDate
                updates.lastResult = UpdateResult(from: "0.6.2", to: AppVersion.string, ok: true)
            default: updates.state = .upToDate
            }
        }
        let samples = output.appendingPathComponent(".samples-assistant-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: samples, withIntermediateDirectories: true)
        let rig = SelfTest.AssistantRig(samples, name: "config.json", config: SelfTest.assistantSampleConfig)
        let shownChecks = doctor?.split(separator: ",") ?? []
        let fine = SelfTest.sampleAssistant(rig, fine: true)
        fine.dismissPreview()
        model.sessionAvailability = [.claude: .ready, .codex: .ready, .antigravity: .signedOut, .kiro: .ready]
        func render(
            _ page: SettingsPage, _ name: String, assistant: AssistantModel = fine, query: String = "",
            troubleshoot: Bool = false
        ) {
            SettingsImage.render(
                model, page: page, assistant: assistant, query: query, troubleshoot: troubleshoot,
                to: output.appendingPathComponent("settings-\(name).png"),
                appearance: dark ? .darkAqua : .aqua, width: width
            ) { RunLoop.main.run(until: Date().addingTimeInterval($0)) }
        }
        useLongLists(lists, in: model)
        SettingsList.writeOrExit(to: output.appendingPathComponent("settings.json"))
        for page in SettingsPage.allCases { render(page, page.rawValue) }
        let saved = model.config
        model.config.maxTokens = 3000
        model.config.redaction.phones = false
        model.config.suggestionsInsert = .id
        render(.ai, "restore-default")
        render(.privacy, "restore-default-privacy")
        render(.suggestions, "restore-default-insert")
        model.config.clipboardHistoryLimit = 50
        model.config.iCloudSync.learnedWords = false
        model.config.notifiesUpdates = false
        for (page, name) in [(SettingsPage.common, "restore-default-common"), (.interface, "restore-default-interface")] {
            render(page, name)
        }
        render(.about, "restore-default-about")
        model.config.useSelection = false
        render(.advanced, "restore-default-advanced")
        model.config = saved
        model.config.appProfiles = [:]
        model.config.extensionSources = []
        model.config.redaction.enabled = false
        render(.suggestions, "suggestions-folded")
        render(.commands, "commands-folded")
        render(.privacy, "privacy-not-hiding")
        model.config = saved
        model.config.suggestionsInsert = .markdownLink
        render(.suggestions, "insert-markdown-link")
        model.config = saved
        model.config.switchKey = .capsLock
        render(.common, "common-caps-lock")
        model.config = saved
        model.config.ai = .cli(.claude)
        MCPServerLister.withSample(model) { render(.ai, "ai-claude-code") }
        model.config = saved
        let troubled = SelfTest.sampleAssistant(rig, fine: shownChecks.contains("fine"), noAccessibility: shownChecks.contains("noax"))
        troubled.showsFine = shownChecks.contains("open")
        render(.common, "search", assistant: troubled, query: troubled.request)
        troubled.dismissPreview()
        render(.ai, "problem", assistant: troubled)
        render(.about, "troubleshoot", assistant: troubled, troubleshoot: true)
        rig.restore()
        SettingsImage.render(
            model, page: .privacy, assistant: fine, learned: true, to: output.appendingPathComponent("settings-learned.png"),
            appearance: dark ? .darkAqua : .aqua
        ) { RunLoop.main.run(until: Date().addingTimeInterval($0)) }
        model.forgetAllLearned()
        SettingsImage.render(
            model, page: .privacy, assistant: fine, learned: true,
            to: output.appendingPathComponent("settings-learned-empty.png"),
            appearance: dark ? .darkAqua : .aqua
        ) { RunLoop.main.run(until: Date().addingTimeInterval($0)) }
        try? FileManager.default.removeItem(at: learnedSamples)
        try? FileManager.default.removeItem(at: samples)
        let (provider, cli) = (model.config.provider, model.config.questionBackend)
        model.showKeys([.openai: .keychain, .anthropic: .none, .gemini: .none], endings: [.openai: "a1b2"])
        for (shown, sheet, name) in [
            (Provider.openai, nil, "key-saved"), (.gemini, nil, "key-missing"), (.bedrock, Provider.gemini, "key-sheet"),
        ] {
            model.config.ai = .provider(shown)
            SettingsImage.render(
                model, page: .ai, keySheet: sheet, to: output.appendingPathComponent("settings-provider-\(name).png"),
                appearance: dark ? .darkAqua : .aqua
            ) { RunLoop.main.run(until: Date().addingTimeInterval($0)) }
        }
        (model.config.provider, model.config.questionBackend) = (provider, cli)
        AWSProfileSamples.render(model, to: output, appearance: dark ? .darkAqua : .aqua)
        for input in model.config.inputs {
            SettingsImage.render(
                model, page: .inputAndKeys, inputTab: input,
                to: output.appendingPathComponent("settings-input-\(input.rawValue).png"),
                appearance: dark ? .darkAqua : .aqua
            ) { RunLoop.main.run(until: Date().addingTimeInterval($0)) }
        }
        renderCommandEditor(to: output, chinese: chinese, appearance: dark ? .darkAqua : .aqua)
        exit(0)
    }

    private static func useAgent(_ agent: String, in model: SettingsModel) {
        let (kind, command) =
            agent.firstIndex(of: ":").map { (String(agent[..<$0]), String(agent[agent.index(after: $0)...])) }
            ?? (agent, "")
        model.config.agent = AgentKind(rawValue: kind) ?? .claude
        model.config.agentCommand = CustomCommand.arguments(fromCommandLine: command) ?? []
    }

    private static func useLongLists(_ lists: [String], in model: SettingsModel) {
        if lists.contains("mcp=many") {
            model.config.ai = .cli(.claude)
            model.config.sessionMCP = ["claude": MCPServerLister.crowdedChecked]
            MCPServerLister.preview = .crowded
        }
        if lists.contains("commands=many") {
            model.config.customCommands = CommandEditor.examples.filter { $0.type != .suggestions }
            (model.config.refusedCustomCommands, model.config.unconfirmedCommands) = ([], [])
        }
        if lists.contains("plugins=many") {
            PluginSamples.shown = PluginSamples.plugins
            model.config.pluginPreferences = [:]
            model.refreshPlugins()
        }
        if lists.contains("expand=1") { model.expandedLists = Set(CollapsedRows.Kind.allCases) }
        if let magicKey = lists.first(where: { $0.hasPrefix("magickey=") }) {
            MagicKeyCard.showForImages(String(magicKey.dropFirst("magickey=".count)), in: model)
        }
    }

    static func renderCommandEditor(to output: URL, chinese: Bool, appearance: NSAppearance.Name) {
        let shout = CustomCommand(
            name: "shout", type: .run, summary: chinese ? "转成大写" : "Uppercase", argv: ["tr", "a-z", "A-Z"],
            stdin: CustomCommand.placeholder + "\n", icon: "bolt", color: "purple")
        render(
            CommandEditor(
                edit: CommandEdit(index: 0, command: shout), others: [], sample: "hello, world",
                trial: .passed("HELLO, WORLD")
            ) { _ in true },
            size: NSSize(width: 560, height: 600), to: output.appendingPathComponent("settings-command-editor.png"), appearance: appearance)
        let polite = CustomCommand(
            name: "polite", type: .prompt, summary: chinese ? "礼貌回复" : "Polite reply",
            prompt: "Write a short, polite reply to the user's message.", icon: "🙏", color: "teal")
        var config = Config.default
        config.provider = .anthropic
        render(
            CommandEditor(
                edit: CommandEdit(index: 0, command: polite), others: [], config: config, sample: "Can we move the call?",
                trial: .failed(UIText.describe(ProviderError.missingKey(.anthropic)))
            ) { _ in true },
            size: NSSize(width: 560, height: 600), to: output.appendingPathComponent("settings-command-editor-ai.png"),
            appearance: appearance)
        render(
            CommandIconPicker(icon: .constant("bolt"), type: .run, color: "purple"),
            size: NSSize(width: 330, height: 300), to: output.appendingPathComponent("settings-command-icon-picker.png"),
            appearance: appearance)
    }

    static func render<V: View>(_ view: V, size: NSSize, to url: URL, appearance: NSAppearance.Name) {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        let window = NSWindow(
            contentRect: NSRect(x: -20000, y: -20000, width: size.width, height: size.height),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance)
        window.alphaValue = 0
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        defer { window.close() }
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        print("  \(url.path) (\(Int(size.width))×\(Int(size.height)))")
    }
}
