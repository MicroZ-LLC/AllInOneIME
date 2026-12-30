enum SettingsSidebarHarness {
    static let swift = #"""

Platform.current.secrets = .inMemory()
MainActor.assumeIsolated { SettingsModel.looksUpKeys = false }

@MainActor
enum SidebarChild {
    static let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? "/nonexistent")
    static let key = "settingsSidebarCompact"

    static func emit(_ key: String, _ value: String) {
        print("KV\t\(key)\t" + Data(value.utf8).base64EncodedString())
        fflush(stdout)
    }

    static func pump(_ seconds: TimeInterval = 0.1) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

    static func suite() -> (name: String, defaults: UserDefaults)? {
        let name = "sidebar-tests-\(UUID().uuidString)"
        return UserDefaults(suiteName: name).map { (name, $0) }
    }

    static func tell(_ step: String, _ model: SettingsSidebarModel, _ defaults: UserDefaults) {
        emit("\(step).look", model.isFull ? "full" : "compact")
        emit("\(step).choice", model.compact ? "compact" : "full")
        emit("\(step).stored", (defaults.object(forKey: key) as? Bool).map { "\($0)" } ?? "nothing")
        emit("\(step).query", model.query)
        emit("\(step).title", model.toggleTitle)
    }

    static func model(_ step: String, compact: Bool, _ act: (SettingsSidebarModel) -> Void) {
        guard let (name, defaults) = suite() else { return emit("\(step).look", "no defaults") }
        if compact { defaults.set(true, forKey: key) }
        let model = SettingsSidebarModel(defaults: defaults)
        act(model)
        tell(step, model, defaults)
        defaults.removePersistentDomain(forName: name)
    }

    static func models() {
        model("new", compact: false) { _ in }
        model("toggled", compact: false) { $0.toggle() }
        model("toggledTwice", compact: false) { $0.toggle(); $0.toggle() }
        model("kept", compact: true) { _ in }
        if let (name, defaults) = suite() {
            SettingsSidebarModel(defaults: defaults).toggle()
            tell("nextLaunch", SettingsSidebarModel(defaults: defaults), defaults)
            SettingsSidebarModel(defaults: defaults).toggle()
            tell("launchAfter", SettingsSidebarModel(defaults: defaults), defaults)
            defaults.removePersistentDomain(forName: name)
        }
        for (choice, compact) in [("compact", true), ("full", false)] {
            model("\(choice).opened", compact: compact) { $0.openSearch() }
            model("\(choice).typed", compact: compact) { $0.openSearch(); $0.query = "font" }
            model("\(choice).leftTyped", compact: compact) { $0.openSearch(); $0.query = "font"; $0.searchLeft() }
            model("\(choice).cleared", compact: compact) { $0.openSearch(); $0.query = "font"; $0.query = "" }
            model("\(choice).leftEmpty", compact: compact) { $0.openSearch(); $0.searchLeft() }
            model("\(choice).ended", compact: compact) { $0.openSearch(); $0.query = "font"; $0.endSearch() }
            model("\(choice).endedEmpty", compact: compact) { $0.openSearch(); $0.endSearch() }
            model("\(choice).picked", compact: compact) { $0.openSearch(); $0.query = "font"; $0.pagePicked() }
            model("\(choice).pickedEmpty", compact: compact) { $0.openSearch(); $0.pagePicked() }
            model("\(choice).toggledTyped", compact: compact) { $0.openSearch(); $0.query = "font"; $0.toggle() }
            model("\(choice).toggledEmpty", compact: compact) { $0.openSearch(); $0.toggle() }
        }
    }

    @MainActor
    struct Rig {
        let window: NSWindow
        let sidebar: SettingsSidebarModel
        let defaults: UserDefaults
        let config: URL
        let written: Data?

        var split: NSSplitView? { window.contentView.flatMap(SidebarChild.split) }

        var width: CGFloat { split?.arrangedSubviews.first?.frame.width ?? -1 }

        var standsAtItsWidth: Bool { sidebar.isFull != (width.rounded() == SettingsSidebarModel.compactWidth) }

        func settle(within limit: TimeInterval = 5) {
            let deadline = Date().addingTimeInterval(limit)
            var last = width, still = 0
            while Date() < deadline, !standsAtItsWidth || still < 3 {
                pump(0.05)
                still = width == last ? still + 1 : 0
                last = width
            }
        }

        func measure(_ step: String) {
            settle()
            emit("\(step).width", "\(width.rounded())")
            emit("\(step).window", "\(window.frame.width)x\(window.frame.height)")
            emit("\(step).look", sidebar.isFull ? "full" : "compact")
            emit("\(step).collapsed", "\((split?.delegate as? NSSplitViewController)?.splitViewItems.first?.isCollapsed ?? true)")
        }
    }

    static func split(_ view: NSView) -> NSSplitView? { (view as? NSSplitView) ?? view.subviews.lazy.compactMap(split).first }

    static func rig(_ assistant: AssistantModel, sources: Bool) -> Rig? {
        guard let (_, defaults) = suite() else { return nil }
        let config = home.appendingPathComponent("config-\(UUID().uuidString).json")
        try? Config.default.write(to: config)
        let model = SettingsModel(configURL: config, persists: true)
        if sources { model.config.extensionSources = ExtensionSourceSamples.sources }
        let sidebar = SettingsSidebarModel(defaults: defaults)
        let window = SettingsWindow.makeWindow(model, page: .common, assistant: assistant, sidebar: sidebar)
        window.appearance = NSAppearance(named: .aqua)
        window.alphaValue = 0
        window.setContentSize(NSSize(width: 880, height: 700))
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.orderFrontRegardless()
        pump(1)
        return Rig(window: window, sidebar: sidebar, defaults: defaults, config: config, written: try? Data(contentsOf: config))
    }

    static func ax(_ node: NSObject, _ key: String) -> Any? { node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil }

    static func nodes(_ root: NSObject) -> [NSObject] {
        var result: [NSObject] = []
        var seen: Set<ObjectIdentifier> = []
        func walk(_ node: NSObject, _ depth: Int) {
            guard depth < 60, seen.insert(ObjectIdentifier(node)).inserted else { return }
            result.append(node)
            for child in (ax(node, "accessibilityChildren") as? [NSObject]) ?? [] { walk(child, depth + 1) }
        }
        walk(root, 0)
        return result
    }

    static func words(_ node: NSObject) -> [String] {
        ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"].compactMap { ax(node, $0) as? String }.filter { !$0.isEmpty }
    }

    static func accessory(_ rig: Rig) -> NSView? { rig.window.titlebarAccessoryViewControllers.first?.view }

    static func button(_ root: NSObject, _ label: String? = nil) -> NSObject? {
        nodes(root).first { node in
            ax(node, "accessibilityRole") as? String == NSAccessibility.Role.button.rawValue && (label.map { words(node).contains($0) } ?? true)
        }
    }

    static func press(_ node: NSObject?, _ what: String) {
        let press = NSSelectorFromString("accessibilityPerformPress")
        if let node, node.responds(to: press) { _ = node.perform(press) } else { emit("missing.\(what)", "no button") }
        pump(0.7)
    }

    static func shortcut(_ rig: Rig) -> Bool {
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.control, .command], timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: rig.window.windowNumber, context: nil, characters: "\u{13}", charactersIgnoringModifiers: "s",
                                           isARepeat: false, keyCode: 1) else { return false }
        let taken = rig.window.performKeyEquivalent(with: event)
        pump(0.7)
        return taken
    }

    static func toggle(_ rig: Rig, _ step: String) {
        guard let accessory = accessory(rig), let button = button(accessory) else { return emit("\(step).toggle", "no button") }
        emit("\(step).toggle", words(button).first ?? "")
        emit("\(step).tip", ax(button, "accessibilityHelp") as? String ?? "")
    }

    static func widths(_ assistant: AssistantModel) {
        guard let rig = rig(assistant, sources: false) else { return }
        rig.measure("opened")
        toggle(rig, "opened")
        if let accessory = accessory(rig), let zoom = rig.window.standardWindowButton(.zoomButton) {
            let place = accessory.convert(accessory.bounds, to: nil), last = zoom.convert(zoom.bounds, to: nil)
            emit("opened.toggleRightOfTheLights", "\(place.minX >= last.maxX && place.minX < last.maxX + 40 && abs(place.midY - last.midY) < 16)")
        }
        press(accessory(rig).flatMap { button($0) }, "toggle")
        rig.measure("pressed")
        toggle(rig, "pressed")
        press(accessory(rig).flatMap { button($0) }, "toggle")
        rig.measure("pressedAgain")
        emit("shortcut.taken", "\(shortcut(rig))")
        rig.measure("shortcut")
        rig.split?.setPosition(240, ofDividerAt: 0)
        pump(0.4)
        rig.measure("compactDragged")
        _ = shortcut(rig)
        rig.measure("shortcutAgain")
        for (name, position) in [("dragged", 262), ("draggedWide", 400), ("draggedNarrow", 90), ("draggedShut", 0), ("draggedBack", 262)] as [(String, CGFloat)] {
            rig.split?.setPosition(position, ofDividerAt: 0)
            pump(0.4)
            rig.measure(name)
        }
        rig.sidebar.toggle()
        pump(0.7)
        rig.measure("roundTripCompact")
        rig.sidebar.toggle()
        pump(0.7)
        rig.measure("roundTrip")
        (rig.split?.delegate as? NSSplitViewController)?.toggleSidebar(nil)
        pump(0.7)
        rig.measure("systemToggle")
        rig.sidebar.toggle()
        pump(0.7)
        (rig.split?.delegate as? NSSplitViewController)?.toggleSidebar(nil)
        pump(0.7)
        rig.measure("systemToggleCompact")
        emit("config.untouched", "\((try? Data(contentsOf: rig.config)) == rig.written)")
        emit("config.stored", "\(rig.defaults.object(forKey: key) as? Bool ?? false)")
        rig.window.close()
    }

    static func subviews(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(subviews) }

    static func rows(_ rig: Rig, _ step: String) {
        guard let table = rig.split?.arrangedSubviews.first.flatMap(table) else { return }
        let views = (0..<table.numberOfRows).compactMap { table.rowView(atRow: $0, makeIfNecessary: true) }.flatMap(subviews)
        let all = views.flatMap(nodes)
        emit("\(step).labels", all.flatMap(words).joined(separator: "\n"))
        let tips = all.compactMap { ax($0, "accessibilityHelp") as? String } + views.compactMap(\.toolTip)
        emit("\(step).tips", tips.filter { !$0.isEmpty }.joined(separator: "\n"))
    }

    static func searches(_ assistant: AssistantModel) {
        guard let rig = rig(assistant, sources: true) else { return }
        emit("pages", SettingsPage.sidebar.map(\.title).joined(separator: "\n"))
        rows(rig, "rows.full")
        rig.sidebar.toggle()
        pump(0.7)
        rows(rig, "rows.compact")
        guard let column = rig.split?.arrangedSubviews.first else { return }
        emit("search.fieldWhileCompact", "\(textField(column) != nil)")
        press(button(column, "Search or say a change"), "magnifying glass")
        rig.measure("search.clicked")
        emit("search.focused", "\((rig.window.firstResponder as? NSTextView)?.isFieldEditor ?? false)")
        type("f", 3, in: rig)
        emit("search.query", rig.sidebar.query)
        rig.measure("search.typed")
        type("\u{1B}", 53, in: rig)
        rig.measure("search.escaped")
        emit("search.queryAfterEsc", rig.sidebar.query)

        press(button(column, "Search or say a change"), "magnifying glass")
        type("\u{1B}", 53, in: rig)
        rig.measure("search.escapedEmpty")

        press(button(column, "Search or say a change"), "magnifying glass")
        rig.window.makeFirstResponder(nil)
        pump(0.7)
        rig.measure("search.leftEmpty")

        press(button(column, "Search or say a change"), "magnifying glass")
        if let table = table(column) {
            let old = table.selectedRow
            table.selectRowIndexes(IndexSet(integer: old + 1), byExtendingSelection: false)
            pump(0.7)
            emit("search.pickedAnother", "\(table.selectedRow != old)")
        } else {
            emit("search.pickedAnother", "no list")
        }
        rig.measure("search.picked")
        rig.window.close()
    }

    static func textField(_ view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable { return field }
        return view.subviews.lazy.compactMap(textField).first
    }

    static func table(_ view: NSView) -> NSTableView? { (view as? NSTableView) ?? view.subviews.lazy.compactMap(table).first }

    static func type(_ characters: String, _ code: UInt16, in rig: Rig) {
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: rig.window.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters,
                                           isARepeat: false, keyCode: code) else { return }
        rig.window.sendEvent(event)
        pump(0.7)
    }

    static func picture(_ worst: Doctor.Status?, _ updates: Int) -> Data? {
        let host = NSHostingView(rootView: SettingsSidebarRow(page: .commands, worst: worst, updates: updates, full: false)
            .frame(width: SettingsSidebarModel.compactWidth, height: 40).background(Color.white))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.alphaValue = 0
        window.contentView = host
        window.orderBack(nil)
        pump(0.2)
        defer { window.close() }
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: rep)
        return rep.representation(using: .png, properties: [:])
    }

    static func pictures() {
        let plain = picture(nil, 0)
        emit("draws.same", "\(plain != nil && plain == picture(nil, 0))")
        emit("draws.dot", "\(plain != picture(.problem, 0))")
        emit("draws.count", "\(plain != picture(nil, 3))")
        emit("draws.countChanges", "\(picture(nil, 2) != picture(nil, 3))")
        emit("draws.dotBesideTheCount", "\(picture(nil, 3) != picture(.problem, 3))")
    }

    static func run() {
        guard Config.defaultURL.standardizedFileURL.path.hasPrefix(home.standardizedFileURL.path) else {
            print("FAIL the settings aren't the test's own")
            exit(3)
        }
        UIText.choice = "en"
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        _ = app.perform(Selector(("accessibilitySetValue:forAttribute:")), with: true as NSNumber, with: "AXEnhancedUserInterface")
        models()
        let samples = SelfTest.AssistantRig(home, name: "assistant.json", config: SelfTest.assistantSampleConfig)
        let assistant = SelfTest.sampleAssistant(samples, fine: false)
        assistant.dismissPreview()
        ExtensionSourceController.shared.show(ExtensionSourceSamples.statuses())
        pictures()
        widths(assistant)
        searches(assistant)
        glass(assistant)
        samples.restore()
        fflush(stdout)
        _exit(0)
    }
}

MainActor.assumeIsolated { SidebarChild.run() }
"""#
}
