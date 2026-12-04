import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

/// `AllInOneIME --showcase OUT-DIR [dark] [zh]`: the menu bar panel as it looks on screen, for the release
/// notes and the wiki. The real panel with the self-test's sample data (English; `zh`: Chinese) drops down over a
/// colorful window, so its frosted glass has something to blur, and is captured with `screencapture`:
/// `panel.png` as it opens, `panel-swipe.png` with a task swiped open to its Remove button, and the candidate
/// panel under a line being typed: `candidates.png` in a column, `candidates-horizontal.png` in a row; then two
/// settings menus open (`captureLanguageMenu`): `language-menu.png` and `note-save-to-menu.png`. An
/// offscreen render can't show the glass (nothing is behind it). Needs the screen unlocked; the windows
/// are up for about four seconds. Nothing real is read: Notes, Reminders and Claude Code are stand-ins.
@MainActor
enum PanelShowcase {
    static let backdrop = CGRect(x: 120, y: 160, width: 760, height: 450)

    /// `options`, the command's words: `style=A|B` among them draws the panel as widgets instead, a design only
    /// (`PanelWidgetsShowcase`).
    static func run(output: URL, dark: Bool, chinese: Bool, options: [String]) -> Never {
        if let style = PanelWidgetsShowcase.style(in: options) {
            PanelWidgetsShowcase.run(output: output, dark: dark, chinese: chinese, style: style, options: options)
        }
        run(output: output, dark: dark, chinese: chinese)
    }

    static func run(output: URL, dark: Bool, chinese: Bool) -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        UIText.choice = chinese ? "zh" : "en"
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)

        let back = NSWindow(contentRect: backdrop, styleMask: [.borderless], backing: .buffered, defer: false)
        back.contentView = NSHostingView(rootView: Backdrop(chinese: chinese))
        back.level = .normal
        back.orderFrontRegardless()

        // This week's row on top: the design's sample week, never the user's counts.
        let week = FileManager.default.temporaryDirectory.appendingPathComponent("allinoneime-week-\(UUID().uuidString)")
        WeekStatsShared.use(WeekStatsSamples.store(in: week), icons: WeekStatsSamples.icon)
        let stand = PanelStandIns()
        stand.sample(chinese: chinese)
        let panel = FloatingPanel(sources: stand.sources)
        panel.prepareWindow = { $0.appearance = appearance }
        // Under an icon near the backdrop's top right, as from the menu bar.
        let anchor = CGRect(x: backdrop.maxX - 120, y: backdrop.maxY - 40, width: 22, height: 24)
        panel.show(below: anchor)

        func capture(_ name: String) {
            let height = NSScreen.screens[0].frame.height  // screencapture counts from the top
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            task.arguments = ["-x", "-R", "\(Int(backdrop.minX)),\(Int(height - backdrop.maxY)),\(Int(backdrop.width)),\(Int(backdrop.height))",
                              output.appendingPathComponent(name).path]
            try? task.run()
            task.waitUntilExit()
            print("  \(output.appendingPathComponent(name).path)")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            MainActor.assumeIsolated {
                capture("panel.png")
                // The candidate panel, as under a line being typed at the backdrop's left.
                panel.closeDropDown()
                let rows = (chinese ? ["哦", "噢", "喔", "欧", "偶"] : ["oh", "ok", "of", "on", "out"]).enumerated().map {
                    PanelModel.Row(label: "\($0.offset + 1)", text: $0.element, kind: .candidate)
                }
                let line = NSRect(x: backdrop.minX + 60, y: backdrop.maxY - 150, width: 2, height: 20)
                CandidatePanel.shared.appearance = appearance
                CandidatePanel.shared.show(PanelModel(rows: rows, highlighted: 0,
                                                      footer: chinese ? "空格 选词 · 开头打 @ 用命令" : "Space picks · @ for commands"),
                                           anchor: line)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) {
            MainActor.assumeIsolated {
                capture("candidates.png")
                // The same in a row (`candidateLayout`), the second highlighted as → would.
                let rows = (chinese ? ["我们", "我门", "握们", "沃们", "卧"] : ["we", "well", "were", "went", "west"]).enumerated().map {
                    PanelModel.Row(label: "\($0.offset + 1)", text: $0.element, kind: .candidate)
                }
                let line = NSRect(x: backdrop.minX + 60, y: backdrop.maxY - 150, width: 2, height: 20)
                CandidatePanel.shared.show(PanelModel(rows: rows, highlighted: 1,
                                                      footer: chinese ? "空格 选词 · 开头打 @ 用命令" : "Space picks · @ for commands",
                                                      detail: chinese ? "第 1 页" : "page 1", horizontal: true),
                                           anchor: line)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.6) {
            MainActor.assumeIsolated {
                capture("candidates-horizontal.png")
                CandidatePanel.shared.hide()
                panel.show(below: anchor)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.2) {
            MainActor.assumeIsolated {
                if case let .list(rows) = panel.tasks, let row = rows.first { panel.showSwiped(.task(row.id)) }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    MainActor.assumeIsolated {
                        capture("panel-swipe.png")
                        panel.closeDropDown()
                        captureLanguageMenu(output: output, appearance: appearance)
                    }
                }
            }
        }
        app.run()
        exit(0)
    }

    /// A settings menu clicked open on screen and captured: Settings → More Settings → Interface and sync's interface language menu, each language
    /// in its own (`language-menu.png`), then Settings → Commands → Notes (@note)'s "Save to" (`note-save-to-menu.png`).
    /// The settings window from a config of its own (the defaults; nothing saved, no key looked up); run it with a
    /// sample home (CFFIXED_USER_HOME) so the Commands page lists no plugins of the user's. Exits when done.
    static func captureLanguageMenu(output: URL, appearance: NSAppearance?) {
        let config = FileManager.default.temporaryDirectory.appendingPathComponent("allinoneime-showcase-\(UUID().uuidString).json")
        try? Config.default.write(to: config)
        SettingsModel.looksUpKeys = false
        // Each found by the item it shows (its menu is filled as it opens).
        let menus: [(page: SettingsPage, item: String, file: String, setUp: (SettingsModel) -> Void)] = [
            (.interface, tr("跟随系统", "Follow the system"), "language-menu.png", { _ in }),
            (.commands, tr("文件夹（Obsidian 等）", "Folder (Obsidian or any)"), "note-save-to-menu.png",
             { $0.config.notes = NoteSettings(destination: .folder, folder: "~/Vault/Inbox") }),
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
            // A plain backdrop under the window and the margin captured around it, wider below and on the right where
            // the menu may reach past the window: nothing else on the screen shows.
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
                          let button = popUps(in: view).first(where: { $0.title == menu.item }) else {
                        print("  no menu with \(menu.item) found")
                        window.close()
                        plain.close()
                        return capture(index + 1)
                    }
                    // Room under it for the menu, which drops from the item checked.
                    button.scrollToVisible(button.bounds.insetBy(dx: 0, dy: -60).offsetBy(dx: 0, dy: button.isFlipped ? 340 : -340)
                        .union(button.bounds))
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        MainActor.assumeIsolated {
                            // The window and the plain margin around it; screencapture counts from the top.
                            let height = NSScreen.screens[0].frame.height
                            let path = output.appendingPathComponent(menu.file).path
                            let open = button.menu
                            Thread.detachNewThread {
                                Thread.sleep(forTimeInterval: 1.0)
                                let task = Process()
                                task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                                task.arguments = ["-x", "-R", "\(Int(shot.minX)),\(Int(height - shot.maxY)),\(Int(shot.width)),\(Int(shot.height))", path]
                                try? task.run()
                                task.waitUntilExit()
                                print("  \(path)")
                                RunLoop.main.perform(inModes: [.eventTracking, .common, .default]) { open?.cancelTracking() }
                            }
                            button.performClick(nil)  // tracks the menu until it's cancelled above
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

    /// A busy, colorful screen: the glass blurs it.
    private struct Backdrop: View {
        let chinese: Bool
        var body: some View {
            ZStack {
                LinearGradient(colors: [Color(red: 0.98, green: 0.6, blue: 0.3), Color(red: 0.92, green: 0.3, blue: 0.45),
                                        Color(red: 0.6, green: 0.3, blue: 0.9), Color(red: 0.25, green: 0.55, blue: 0.95)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                VStack(alignment: .leading, spacing: 14) {
                    Text(chinese ? "第四季度计划" : "Q4 Planning").font(.system(size: 44, weight: .heavy))
                    ForEach(chinese ? ["上线新手引导", "改版价格页", "招两位工程师", "用户访谈", "进入欧洲市场"]
                                    : ["Ship the onboarding flow", "Review the pricing page", "Hire two engineers",
                                       "Customer interviews", "Launch in Europe"], id: \.self) {
                        Text("• " + $0).font(.system(size: 24, weight: .semibold))
                    }
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(40)
            }
            .frame(width: PanelShowcase.backdrop.width, height: PanelShowcase.backdrop.height)
        }
    }
}

/// `AllInOneIME --settings-image OUT-DIR [zh] [dark]`: every page of the settings window drawn offscreen,
/// `settings-<page>.png`, from the config file as it is (nothing is saved), with sample apps and hidden words; and the custom
/// command editor (`renderCommandEditor`). The long lists (`CollapsedRows`; `lists`, the command line's words):
/// `mcp=many` Settings → AI with Claude Code chosen and twelve sample MCP servers, three checked (`MCPServerLister.crowded`);
/// `commands=many` Your Commands with nine sample commands of five kinds (`CommandEditor.examples`), not the user's;
/// `plugins=many` Plugins with eight made-up plugins, two with preferences (`PluginSamples`), in memory: the user's plugins
/// folder is neither read nor written; `expand=1` these lists shown whole (Show less ▴), else collapsed as a page starts
/// (Show all N ▸): 3 rows, then the toggle.
@MainActor
enum SettingsPageImages {
    /// The command's `options` (what follows `--settings-image`): `zh` and `dark`, and
    /// - `extensions=<folder>[,<found folder>…]`: the Custom Commands page shows those folders' extensions instead of the
    ///   user's (the first as added, the others as found by Spotlight);
    /// - `update=available|current|downloading|failed`: the About page's Updates card in that state;
    /// - `agent=gemini|kiro|custom:<command>`: the agent `@agent` hands the text to;
    /// - `doctor=fine`: About → Troubleshoot's checks with nothing wrong (else made-up problems); `doctor=open` or
    ///   `doctor=fine,open`: what is fine opened (else folded); `noax` with either: Accessibility not allowed;
    /// - `start=N`: the start's step N instead of the settings' pages, and nothing else (`StartImages`);
    /// - `width=N`: the window N points wide instead of 880 (760, the narrowest it can be);
    /// - `magickey=…`: Common's magic key card open (`open`), with the keyboard focus on ! as when picking a key with ← →
    ///   (`picking`), a key turning into the magic key (`effect:0.5`), another key in use (`key:#`), any of them
    ///   comma-separated (`MagicKeyCard.showForImages`); else closed, as a page starts.
    static func run(output: URL, options: [String]) -> Never {
        func value(_ name: String) -> String? { options.first { $0.hasPrefix(name + "=") }.map { String($0.dropFirst(name.count + 1)) } }
        let (chinese, dark) = (options.contains("zh"), options.contains("dark"))
        if let step = value("start").flatMap(Int.init) { StartImages.run(output: output, step: step, chinese: chinese, dark: dark) }
        run(output: output, chinese: chinese, dark: dark, extensions: value("extensions"), update: value("update"),
            agent: value("agent"), doctor: value("doctor"), lists: options,
            width: value("width").flatMap(Double.init).map { CGFloat($0) } ?? 880)
    }

    static func run(output: URL, chinese: Bool, dark: Bool, extensions: String? = nil, update: String? = nil,
                    agent: String? = nil, doctor: String? = nil, lists: [String] = [], width: CGFloat = 880) -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        UIText.choice = chinese ? "zh" : "en"
        let model = SettingsModel(configURL: Config.defaultURL, persists: false)
        model.profileShownAs = "default"  // not the user's own profile name
        // AWS profiles: samples of every kind in a folder of their own, never the user's ~/.aws (`AWSProfileSamples`).
        AWSProfileSamples.use(in: model)
        // Fuzzy pinyin shown on, with its pairs (the model saves nothing).
        if !model.config.inputLanguages.contains(.chinese) { model.config.setOrder(model.config.inputLanguages + [.chinese]) }
        if model.config.fuzzyPinyin.isEmpty { model.config.fuzzyPinyin = SettingsModel.fuzzyDefaults }
        // Code shown added, in Python (the model saves nothing).
        if model.config.codingLanguage == nil { model.config.codingLanguage = "python" }
        // Sample apps (Insert's, Apps without AI, the previous per-app settings), never the user's own (the images go into
        // docs and release notes).
        model.config.appProfiles = AppProfileSamples.profiles
        // Hiding sensitive information shown on, with its switches and sample words, never the user's own.
        model.config.redaction = RedactionSettings(enabled: true, customWords: ["Project Atlas", "Phoenix"])
        // What is learned (Privacy → Learned…): samples, in memory, never the user's.
        let learnedSamples = FileManager.default.temporaryDirectory.appendingPathComponent("allinoneime-learned-\(UUID().uuidString)")
        LearnedShared.store = LearnedSamples.store(in: learnedSamples)
        // This week's stats (This Week, Privacy → Learned…): the design's sample week, never the user's counts.
        WeekStatsShared.use(WeekStatsSamples.store(in: learnedSamples.appendingPathComponent("week-stats")), icons: WeekStatsSamples.icon)
        // Extension sources: samples, never the user's (their statuses only shown, never saved).
        model.config.extensionSources = ExtensionSourceSamples.sources
        for source in model.config.extensionSources { ExtensionSources.enable(source, in: &model.config) }
        ExtensionSourceController.shared.show(ExtensionSourceSamples.statuses())
        ExtensionSourcesSection.shownLoaded = ExtensionSourceSamples.loaded
        // Public examples rather than the user's own folders, when given (`extensions=<folder>[,<found folder>…]`:
        // the first as added, any others as if Spotlight had found them).
        if let extensions {
            let paths = extensions.split(separator: ",").map { ExtensionStore.abbreviated((String($0) as NSString).expandingTildeInPath) }
            model.config.extensionFolders = Array(paths.prefix(1))
            model.config.findRaycastScripts = paths.count > 1
            model.config.hiddenExtensionFolders = []
            LiveExtensions.shownFound = Array(paths.dropFirst())
            // Their completion sources shown turned on (`bookmarks`' `bm.`): the switch under the command, what it does.
            for command in LiveExtensions.load(model.config).commands {
                guard case let .success(source)? = command.completion else { continue }
                model.config.setCompletionSource(source, of: command, enabled: true)
            }
        }
        if let agent { useAgent(agent, in: model) }
        // Sync through iCloud shown on, synced a while ago (nothing is read or synced).
        model.config.iCloudSync = ICloudSyncSettings(enabled: true)
        // …with its "API keys and passwords" row as a build with the provisioning profile shows it, turned on.
        ICloudSyncSection.shownEntitled = true
        model.config.iCloudSync.keys = true
        ICloudSyncController.shared.show(status: .synced(Date().addingTimeInterval(-120)), lastSync: Date().addingTimeInterval(-120))
        // The Updates card in a state of its own (nothing is checked or downloaded).
        if let update {
            let updates = UpdateController.shared
            updates.lastChecked = Date().addingTimeInterval(-2 * 3600)
            updates.updatesInPlace = true  // as the installed copy shows it (Update, not Download)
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
        // The checks and the search's Change: a sample request and findings from stand-ins and a config file of their own
        // (no probe of this Mac, no AI, nothing of the user's): the pages with nothing wrong, then made-up problems (unless
        // `doctor=fine`) on a page's banner and in Troubleshoot (`doctor=open`: what is fine opened there; `doctor=noax`:
        // Accessibility not allowed too).
        let samples = FileManager.default.temporaryDirectory.appendingPathComponent("allinoneime-assistant-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: samples, withIntermediateDirectories: true)
        let rig = SelfTest.AssistantRig(samples, name: "config.json", config: SelfTest.assistantSampleConfig)
        let shownChecks = doctor?.split(separator: ",") ?? []
        let fine = SelfTest.sampleAssistant(rig, fine: true)
        fine.dismissPreview()
        // The AI page's CLIs: as the owner's design shows them (Antigravity not signed in), never this Mac's.
        model.sessionAvailability = [.claude: .ready, .codex: .ready, .antigravity: .signedOut, .kiro: .ready]
        func render(_ page: SettingsPage, _ name: String, assistant: AssistantModel = fine, query: String = "",
                    troubleshoot: Bool = false) {
            SettingsImage.render(model, page: page, assistant: assistant, query: query, troubleshoot: troubleshoot,
                                 to: output.appendingPathComponent("settings-\(name).png"),
                                 appearance: dark ? .darkAqua : .aqua, width: width) { RunLoop.main.run(until: Date().addingTimeInterval($0)) }
        }
        useLongLists(lists, in: model)
        for page in SettingsPage.allCases { render(page, page.rawValue) }
        // Settings no longer shown, set otherwise than their default: their rows with Restore Default.
        let saved = model.config
        model.config.maxTokens = 3000
        model.config.redaction.phones = false
        model.config.suggestionsInsert = .id
        render(.ai, "restore-default")
        render(.privacy, "restore-default-privacy")
        render(.suggestions, "restore-default-insert")
        // …and those whose rows went in 0.7.4 (the owner's simplification): how many the clipboard history keeps, iCloud's
        // learned words, a new version's notification.
        model.config.clipboardHistoryLimit = 50
        model.config.iCloudSync.learnedWords = false
        model.config.notifiesUpdates = false
        for (page, name) in [(SettingsPage.common, "restore-default-common"), (.interface, "restore-default-interface")] { render(page, name) }
        render(.about, "restore-default-about")
        // …and the one whose switch went in 0.7.5 (learned per app now): "Use the selected text".
        model.config.useSelection = false
        render(.advanced, "restore-default-advanced")
        // What is folded, folded: Suggestions' More… (no app with its own Insert) and Commands' Folders and sources… (no
        // source); Words to hide gone with hiding off.
        model.config = saved
        model.config.appProfiles = [:]
        model.config.extensionSources = []
        model.config.redaction.enabled = false
        render(.suggestions, "suggestions-folded")
        render(.commands, "commands-folded")
        render(.privacy, "privacy-not-hiding")
        // Insert set to Markdown link, everywhere (0.6.7.1).
        model.config = saved
        model.config.suggestionsInsert = .markdownLink
        render(.suggestions, "insert-markdown-link")
        // Caps Lock switching the input language (0.7.4), with what it says under it.
        model.config = saved
        model.config.switchKey = .capsLock
        render(.common, "common-caps-lock")
        model.config = saved
        // The AI page with Claude Code chosen, with where what has to be fast goes, its card In use, and its MCP servers
        // (0.7.5: a sample's, never this Mac's).
        model.config.ai = .cli(.claude)
        MCPServerLister.withSample(model) { render(.ai, "ai-claude-code") }
        model.config = saved
        let troubled = SelfTest.sampleAssistant(rig, fine: shownChecks.contains("fine"), noAccessibility: shownChecks.contains("noax"))
        troubled.showsFine = shownChecks.contains("open")
        // The sample request's preview where the search's "Change: …" shows it, the search typed.
        render(.common, "search", assistant: troubled, query: troubled.request)
        troubled.dismissPreview()
        render(.ai, "problem", assistant: troubled)
        render(.about, "troubleshoot", assistant: troubled, troubleshoot: true)
        rig.restore()
        // Privacy → Learned…: the list with the samples, then empty (all forgotten, in memory).
        SettingsImage.render(model, page: .privacy, assistant: fine, learned: true, to: output.appendingPathComponent("settings-learned.png"),
                             appearance: dark ? .darkAqua : .aqua) { RunLoop.main.run(until: Date().addingTimeInterval($0)) }
        model.forgetAllLearned()
        SettingsImage.render(model, page: .privacy, assistant: fine, learned: true,
                             to: output.appendingPathComponent("settings-learned-empty.png"),
                             appearance: dark ? .darkAqua : .aqua) { RunLoop.main.run(until: Date().addingTimeInterval($0)) }
        try? FileManager.default.removeItem(at: learnedSamples)
        try? FileManager.default.removeItem(at: samples)
        // AI Provider's key row with a key saved (its last 4 shown) and without one, and the key sheet for another
        // provider: sample states, no keychain asked.
        let (provider, cli) = (model.config.provider, model.config.questionBackend)
        model.showKeys([.openai: .keychain, .anthropic: .none, .gemini: .none], endings: [.openai: "a1b2"])
        for (shown, sheet, name) in [(Provider.openai, nil, "key-saved"), (.gemini, nil, "key-missing"), (.bedrock, Provider.gemini, "key-sheet")] {
            model.config.ai = .provider(shown)
            SettingsImage.render(model, page: .ai, keySheet: sheet, to: output.appendingPathComponent("settings-provider-\(name).png"),
                                 appearance: dark ? .darkAqua : .aqua) { RunLoop.main.run(until: Date().addingTimeInterval($0)) }
        }
        (model.config.provider, model.config.questionBackend) = (provider, cli)
        // Bedrock with a role, an SSO profile, and an SSO sign-in that expired.
        AWSProfileSamples.render(model, to: output, appearance: dark ? .darkAqua : .aqua)
        // Input with its options under the chips (each input's options under its name).
        for input in model.config.inputs {
            SettingsImage.render(model, page: .inputAndKeys, inputTab: input,
                                 to: output.appendingPathComponent("settings-input-\(input.rawValue).png"),
                                 appearance: dark ? .darkAqua : .aqua) { RunLoop.main.run(until: Date().addingTimeInterval($0)) }
        }
        renderCommandEditor(to: output, chinese: chinese, appearance: dark ? .darkAqua : .aqua)
        exit(0)
    }

    /// `@agent` handing the text to another agent (`agent=gemini`, `agent=custom:muse --`).
    private static func useAgent(_ agent: String, in model: SettingsModel) {
        let (kind, command) = agent.firstIndex(of: ":").map { (String(agent[..<$0]), String(agent[agent.index(after: $0)...])) }
            ?? (agent, "")
        model.config.agent = AgentKind(rawValue: kind) ?? .claude
        model.config.agentCommand = CustomCommand.arguments(fromCommandLine: command) ?? []
    }

    /// The long lists' samples, never the user's (`mcp=many`, `commands=many`, `plugins=many`, `expand=1`: `run`'s doc).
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
            model.config.pluginPreferences = [:]  // the samples' rows show no value of the user's
            model.refreshPlugins()
        }
        if lists.contains("expand=1") { model.expandedLists = Set(CollapsedRows.Kind.allCases) }
        if let magicKey = lists.first(where: { $0.hasPrefix("magickey=") }) {
            MagicKeyCard.showForImages(String(magicKey.dropFirst("magickey=".count)), in: model)
        }
    }

    /// Settings → Commands → a command's Edit: a program with its icon and color chosen and a Test run done
    /// (`settings-command-editor.png`), an AI instruction with an emoji and a failed run (`settings-command-editor-ai.png`),
    /// and the Icon's picker (`settings-command-icon-picker.png`). Sample commands and outcomes: nothing is run or saved.
    static func renderCommandEditor(to output: URL, chinese: Bool, appearance: NSAppearance.Name) {
        let shout = CustomCommand(name: "shout", type: .run, summary: chinese ? "转成大写" : "Uppercase", argv: ["tr", "a-z", "A-Z"],
                                  stdin: CustomCommand.placeholder + "\n", icon: "bolt", color: "purple")
        render(CommandEditor(edit: CommandEdit(index: 0, command: shout), others: [], sample: "hello, world",
                             trial: .passed("HELLO, WORLD")) { _ in true },
               size: NSSize(width: 560, height: 600), to: output.appendingPathComponent("settings-command-editor.png"), appearance: appearance)
        let polite = CustomCommand(name: "polite", type: .prompt, summary: chinese ? "礼貌回复" : "Polite reply",
                                   prompt: "Write a short, polite reply to the user's message.", icon: "🙏", color: "teal")
        var config = Config.default
        config.provider = .anthropic
        render(CommandEditor(edit: CommandEdit(index: 0, command: polite), others: [], config: config, sample: "Can we move the call?",
                             trial: .failed(UIText.describe(ProviderError.missingKey(.anthropic)))) { _ in true },
               size: NSSize(width: 560, height: 600), to: output.appendingPathComponent("settings-command-editor-ai.png"), appearance: appearance)
        render(CommandIconPicker(icon: .constant("bolt"), type: .run, color: "purple"),
               size: NSSize(width: 330, height: 300), to: output.appendingPathComponent("settings-command-icon-picker.png"), appearance: appearance)
    }

    /// `view` drawn offscreen in `appearance` into a PNG of `size`, on the window's background (a sheet's).
    static func render<V: View>(_ view: V, size: NSSize, to url: URL, appearance: NSAppearance.Name) {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: size.width, height: size.height),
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
