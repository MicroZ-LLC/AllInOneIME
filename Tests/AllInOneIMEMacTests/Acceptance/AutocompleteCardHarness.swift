enum AutocompleteCardHarness {
    static let swift = #"""

@MainActor
enum CardChild {
    static let tallest: (inout Config) -> Void = {
        $0.modelId = "us.anthropic.claude-haiku-5-5"
        ($0.redaction.enabled, $0.autocomplete, $0.agentPageContext) = (true, true, true)
    }

    static let states: [(name: String, change: (inout Config) -> Void)] = [
        ("on", { _ in }),
        ("again", { _ in }),
        ("off", { $0.autocomplete = false }),
        ("hiddenWords", { $0.redaction = RedactionSettings(enabled: true, customWords: ["Project Atlas"]) }),
        ("otherModel", { $0.modelId = "us.anthropic.claude-sonnet-4-5-20250929-v1:0" }),
        ("claude", { $0.provider = .anthropic }),
        ("noModel", { $0.modelId = "" }),
        ("tallest", tallest),
        ("apple", { ($0.provider, $0.autocomplete) = (.apple, false) }),
        ("cloud", { ($0.provider, $0.autocomplete) = (.hosted, false) }),
    ]

    static func panel(_ change: (inout Config) -> Void, in stand: PanelStandIns? = nil) -> FloatingPanel {
        var config = Config.default
        (config.provider, config.modelId, config.autocomplete) = (.bedrock, "us.anthropic.claude-haiku-4-5-20251001-v1:0", true)
        config.redaction.enabled = false
        change(&config)
        let url = URL(fileURLWithPath: testHome).appendingPathComponent("card-\(UUID().uuidString).json")
        do { try JSONEncoder().encode(config).write(to: url) } catch { stop("no config: \(error)") }
        Config.selfTestURL = url
        let live = DashboardSources.live
        var sources = (stand ?? PanelStandIns()).sources
        (sources.autocompleteOn, sources.autocompleteAvailable) = (live.autocompleteOn, live.autocompleteAvailable)
        (sources.autocompleteModel, sources.autocompleteDestination) = (live.autocompleteModel, live.autocompleteDestination)
        let panel = FloatingPanel(sources: sources)
        panel.setAutocomplete(nil)
        return panel
    }

    static func nodes(_ node: NSObject, _ depth: Int = 0) -> [NSObject] {
        guard depth < 60 else { return [] }
        return [node] + ((ax(node, "accessibilityChildren") as? [NSObject]) ?? []).flatMap { nodes($0, depth + 1) }
    }

    static func ax(_ node: NSObject, _ key: String) -> Any? { node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil }

    static func heard(_ node: NSObject) -> String {
        for key in ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"] {
            let value = ax(node, key)
            if let text = value as? String ?? (value as? NSAttributedString)?.string, !text.isEmpty { return text }
        }
        return ""
    }

    static func views(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(views) }

    static func tips(_ window: NSWindow) -> [String] {
        let said = nodes(window).compactMap { ax($0, "accessibilityHelp") as? String }
        return (said + (window.contentView.map(views) ?? []).compactMap(\.toolTip)).filter { !$0.isEmpty }
    }

    static func written(_ value: Any, _ depth: Int = 0) -> [String] {
        func strings(_ value: Any, _ depth: Int) -> [String] {
            if let text = value as? String { return [text] }
            let mirror = Mirror(reflecting: value)
            guard depth < 30, mirror.displayStyle != .class else { return [] }
            return mirror.children.flatMap { strings($0.value, depth + 1) }
        }
        if let text = value as? Text { return [strings(text, 0).joined()] }
        let mirror = Mirror(reflecting: value)
        guard depth < 80, mirror.displayStyle != .class else { return [] }
        return mirror.children.flatMap { written($0.value, depth + 1) }
    }

    static func picture(_ view: NSView) -> String {
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { stop("no picture of the card") }
        view.effectiveAppearance.performAsCurrentDrawingAppearance { view.cacheDisplay(in: view.bounds, to: rep) }
        return rep.representation(using: .png, properties: [:])?.base64EncodedString() ?? ""
    }

    static func show(_ place: String, _ panel: FloatingPanel) {
        let card = AutocompleteWidget(panel: panel), host = NSHostingView(rootView: card.frame(width: FloatingPanelView.narrowColumn))
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: host.fittingSize), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        let nodes = nodes(window).map { ($0, NSAccessibility.Role(rawValue: ax($0, "accessibilityRole") as? String ?? "")) }
        emit("\(place).heard", nodes.filter { $0.1 == .staticText }.map { heard($0.0) }.joined(separator: "\u{1E}"))
        emit("\(place).switch", nodes.filter { $0.1 == .checkBox }.map { "\(ax($0.0, "accessibilityValue") ?? "")" }.joined(separator: "\u{1E}"))
        emit("\(place).written", written(card.body).joined(separator: "\u{1E}"))
        emit("\(place).sentence", panel.autocompleteDestination ?? "")
        emit("\(place).tips", tips(window).joined(separator: "\u{1E}"))
        emit("\(place).picture", picture(host))
        window.contentView = nil
        window.close()
    }

    static func isLoaded(_ panel: FloatingPanel) -> Bool {
        guard case .list = panel.reminders, case let .list(tasks) = panel.tasks, tasks.allSatisfy({ $0.reply != nil }) else { return false }
        return panel.listHeight > 0 && panel.window?.frame.height == panel.height
    }

    static func showWhole(_ language: String, _ contents: String) {
        let stand = PanelStandIns(), chinese = language.hasPrefix("zh"), place = "\(language).\(contents)"
        stand.sample(chinese: chinese)
        let samples = PanelWidgetSamples(stand: stand, chinese: chinese)
        if contents == "least" { samples.empty() }
        ScriptTasks.shared.showSamples(samples.runs(long: false))
        let whole = panel(states.first { $0.name == contents }?.change ?? { _ in }, in: stand)
        whole.checksOcclusion = false
        whole.prepareWindow = { ($0.alphaValue, $0.ignoresMouseEvents, $0.appearance) = (0, true, NSAppearance(named: .aqua)) }
        whole.visibleFrames = { [CGRect(x: 0, y: 0, width: 1440, height: 800)] }
        whole.show(below: CGRect(x: 1200, y: 800, width: 22, height: 24))
        let end = Date().addingTimeInterval(5)
        while Date() < end, !isLoaded(whole) { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        guard isLoaded(whole), let window = whole.window, let view = window.contentView else { stop("\(place): the panel never had its contents") }
        let rows = nodes(window).compactMap { node -> String? in
            guard let frame = (ax(node, "accessibilityFrame") as? NSValue)?.rectValue, !heard(node).isEmpty else { return nil }
            return [heard(node), "\(window.frame.maxY - frame.maxY)", "\(window.frame.maxY - frame.minY)"].joined(separator: "\u{1F}")
        }
        emit("\(place).rows", rows.joined(separator: "\u{1E}"))
        emit("\(place).heights", [whole.listHeight, whole.height, whole.heightCap].map { "\($0)" }.joined(separator: "\u{1E}"))
        emit("\(place).scrolls", views(view).compactMap { $0 as? NSScrollView }
            .map { "\($0.documentView?.frame.height ?? -1)\u{1F}\($0.contentView.bounds.height)" }.joined(separator: "\u{1E}"))
        emit("\(place).wholePicture", picture(view))
        whole.closeDropDown()
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.finishLaunching()
    _ = app.perform(Selector(("accessibilitySetValue:forAttribute:")), with: true as NSNumber, with: "AXEnhancedUserInterface")
    for language in ["en", "zh-Hans"] {
        speak(language)
        for state in CardChild.states { CardChild.show("\(language).\(state.name)", CardChild.panel(state.change)) }
        for contents in ["least", "usual", "tallest", "hiddenWords"] { CardChild.showWhole(language, contents) }
    }
}
fflush(stdout)
_exit(0)

"""#
}
