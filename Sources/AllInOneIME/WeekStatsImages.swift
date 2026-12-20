import AllInOneIMECore
import AllInOneIMEMac
import AppKit

@MainActor
enum WeekStatsImages {
    static func run(output: URL) -> Never {
        NSApplication.shared.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let samples = FileManager.default.temporaryDirectory.appendingPathComponent("allinoneime-week-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: samples) }
        let full = WeekStatsSamples.store(in: samples.appendingPathComponent("full"))
        let first = WeekStatsSamples.store(in: samples.appendingPathComponent("first"), firstWeek: true)
        SettingsModel.looksUpKeys = false
        let language = UIText.choice
        defer { UIText.choice = language }
        for chinese in [true, false] {
            UIText.choice = chinese ? "zh" : "en"
            let suffix = chinese ? "" : "-en"
            for (appearance, dark) in [(NSAppearance.Name.aqua, ""), (.darkAqua, "-dark")] {
                let name = suffix + dark
                WeekStatsShared.use(full, icons: WeekStatsSamples.icon)
                settings("week-settings" + name, output, appearance)
                share("week-share" + name, full, output, appearance)
                menuBar("week-menubar" + name, full, output, appearance, chinese: chinese)
                atStats("week-atstats" + name, full, output, appearance)
                WeekStatsShared.use(first, icons: WeekStatsSamples.icon)
                settings("week-settings-first" + name, output, appearance)
                share("week-share-first" + name, first, output, appearance, hideNames: false)
            }
        }
        exit(0)
    }

    private static func settle(_ seconds: TimeInterval) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

    private static func settings(_ name: String, _ output: URL, _ appearance: NSAppearance.Name) {
        let model = SettingsModel(configURL: Config.defaultURL, persists: false)
        SettingsImage.render(model, page: .week, to: output.appendingPathComponent(name + ".png"), appearance: appearance,
                             settle: settle)
    }

    private static func share(_ name: String, _ store: WeekStatsStore, _ output: URL, _ appearance: NSAppearance.Name,
                              hideNames: Bool = true) {
        let url = output.appendingPathComponent(name + ".png")
        do {
            let png = try WeekStatsShareImage.render(week: store.stats.snapshot(for: .current), language: UIText.language,
                                                     hideOwnCommandNames: hideNames, appearance: appearance == .darkAqua ? .dark : .light,
                                                     icon: WeekStatsSamples.icon)
            try png.write(to: url)
            print("  \(url.path)")
        } catch {
            print("  \(name): \(error)")
        }
    }

    private static func menuBar(_ name: String, _ store: WeekStatsStore, _ output: URL, _ appearance: NSAppearance.Name,
                                chinese: Bool) {
        let stand = PanelStandIns()
        stand.sample(chinese: chinese)
        var sources = stand.sources
        sources.weekStats = { WeekStatsMenuBar.row(stats: store.stats, language: UIText.language) }
        let panel = FloatingPanel(sources: sources)
        panel.prepareWindow = { window in
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            window.appearance = NSAppearance(named: appearance)
        }
        panel.checksOcclusion = false
        let screen = NSScreen.screens.first?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 875)
        panel.toggleDropDown(below: CGRect(x: screen.maxX - 200, y: screen.maxY, width: 22, height: 24))
        defer { panel.closeDropDown() }
        _ = SelfTest.pump(timeout: 3) {
            guard case let .list(items) = panel.reminders, !items.isEmpty, case let .list(rows) = panel.tasks else { return false }
            return panel.weekStats != nil && rows.allSatisfy { $0.reply != nil }
        }
        guard let window = panel.window, let view = window.contentView else { return print("  \(name): no window") }
        FloatingPanelView.glass = false
        panel.objectWillChange.send()
        defer {
            FloatingPanelView.glass = true
            panel.objectWillChange.send()
        }
        _ = SelfTest.pump(timeout: 0.5) { false }
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        let url = output.appendingPathComponent(name + ".png")
        if let png = rep.representation(using: .png, properties: [:]), (try? png.write(to: url)) != nil { print("  \(url.path)") }
    }

    private static func atStats(_ name: String, _ store: WeekStatsStore, _ output: URL, _ appearance: NSAppearance.Name) {
        let composer = Composer(engine: LatinEngine())
        composer.messages.language = UIText.language
        composer.commands = Command.catalog([])
        composer.setInputMode(.english)
        for character in "@stats" { _ = composer.handleKeyDown(KeyEvent(keyCode: 0, characters: String(character))) }
        let presenter = PanelPresenter(config: .default, language: UIText.language,
                                       weekStats: { store.stats.snapshot(for: .current) })
        CandidatePanel.shared.appearance = NSAppearance(named: appearance)
        let model = presenter.model(for: composer)
        CandidatePanel.shared.show(model, anchor: NSRect(x: 240, y: 640, width: 2, height: 20))
        settle(0.3)
        SelfTest.snapshot(name, in: output, appearance: appearance)
        CandidatePanel.shared.hide()
        CandidatePanel.shared.appearance = nil
    }
}

enum WeekStatsSamples {
    static var calendar: Calendar {
        var calendar = WeekStats.defaultCalendar()
        calendar.firstWeekday = 2
        return calendar
    }

    static var friday: Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 13, hour: 12)) ?? Date()
    }

    static func icon(_ command: WeekStats.Snapshot.CommandCount) -> IconToken {
        switch command.id {
        case "sig", "addr": return IconToken.custom(CustomCommand(name: command.id, type: .snippet, text: "-"))
        case "todo", "mail": return IconToken.custom(CustomCommand(name: command.id, type: .prompt, prompt: "-"))
        case "bm": return IconToken(.symbol("bookmark.fill", fallback: .plugin), color: .blue)
        default: return WeekStatsCard.builtInIcon(command)
        }
    }

    static func store(in folder: URL, firstWeek: Bool = false) -> WeekStatsStore {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let clock = SampleClock(friday)
        let store = WeekStatsStore(applicationSupportDirectory: folder, now: { clock.now }, calendar: calendar)
        let stats = store.stats
        stats.clearHistory()
        let apps = ["com.apple.mail", "com.apple.notes", "com.tinyspeck.slackmacgap", "com.tencent.xinwechat",
                    "com.apple.safari", "com.microsoft.vscode", "com.apple.terminal", "notion.id"]
        var app = 0
        func run(_ id: String, _ source: WeekStats.CommandSource, ai: Bool, times: Int, on day: Int, in fixed: Int? = nil) {
            clock.now = calendar.date(byAdding: .day, value: day - 4, to: friday) ?? friday
            for _ in 0..<times {
                stats.recordCommand(id: id, source: source, bundleID: apps[(fixed ?? app) % apps.count], usedAI: ai)
                app += 1
            }
        }
        func typed(_ counts: [Int], week: Int = 0) {
            for (day, count) in counts.enumerated() where count > 0 {
                clock.now = calendar.date(byAdding: .day, value: 7 * week + day - 4, to: friday) ?? friday
                stats.recordTypedCharacters(count)
            }
        }
        if firstWeek {
            run("improve", .builtIn, ai: true, times: 4, on: 3, in: 0)
            run("sig", .own, ai: false, times: 2, on: 4, in: 2)
            run("open", .builtIn, ai: false, times: 1, on: 4, in: 4)
            typed([0, 0, 0, 1_460, 920])
            clock.now = friday
            for _ in 0..<3 { stats.recordClipboardPaste() }
            return store
        }
        for (day, count) in [25, 24, 20, 23, 20, 6, 3].enumerated() { run("improve", .builtIn, ai: true, times: count, on: day - 7) }
        let week: [(String, WeekStats.CommandSource, Bool, [Int])] = [
            ("sig", .own, false, [7, 6, 5, 7, 4]),
            ("improve", .builtIn, true, [5, 5, 4, 6, 3]),
            ("bm", .plugin, false, [4, 4, 3, 5, 3]),
            ("translate", .builtIn, true, [4, 3, 2, 4, 2]),
            ("addr", .own, false, [3, 3, 2, 4, 2]),
            ("todo", .own, false, [3, 2, 2, 2, 1]),
            ("mail", .own, true, [2, 2, 1, 2, 1]),
            ("question", .builtIn, true, [2, 1, 2, 2, 1]),
            ("open", .builtIn, false, [1, 1, 1, 2, 1]),
        ]
        for (id, source, ai, days) in week {
            for (day, count) in days.enumerated() { run(id, source, ai: ai, times: count, on: day) }
        }
        typed([2_610, 2_480, 2_150, 2_390, 1_840, 300, 100], week: -1)
        typed([2_840, 2_510, 1_960, 3_120, 1_910])
        clock.now = friday
        for _ in 0..<47 { stats.recordClipboardPaste() }
        return store
    }

    private final class SampleClock: @unchecked Sendable {
        var now: Date
        init(_ now: Date) { self.now = now }
    }
}
