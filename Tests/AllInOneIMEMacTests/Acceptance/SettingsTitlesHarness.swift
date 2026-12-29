enum SettingsTitlesHarness {
    static let swift = #"""

@MainActor protocol ButtonOfAView {}
extension SwiftUI.Button: ButtonOfAView {}

@MainActor protocol MenuOfAView {}
extension SwiftUI.Menu: MenuOfAView {}

extension NamesChild {
    static func first<Found>(in value: Any, _ depth: Int = 0, _ wanted: (Any, Mirror) -> Found?) -> Found? {
        if let each = value as? any RowsOfAView {
            for row in each.rowsOfAView { if let found = first(in: row, depth + 1, wanted) { return found } }
            return nil
        }
        let mirror = Mirror(reflecting: value)
        guard depth < 80, mirror.displayStyle != .class else { return nil }
        if let found = wanted(value, mirror) { return found }
        for child in mirror.children { if let found = first(in: child.value, depth + 1, wanted) { return found } }
        return nil
    }

    static func items(ofMenu title: String, in view: some View) -> [String] {
        first(in: view.body) { value, mirror in
            value is any MenuOfAView && mirror.descendant("label").map { strings($0) } == [title] ? mirror.descendant("content").map { strings($0) } : nil
        } ?? ["no menu: " + title]
    }

    static func lines(_ value: Any, _ depth: Int = 0) -> [String] {
        if let text = value as? Text { return [strings(text).joined()] }
        let mirror = Mirror(reflecting: value)
        guard depth < 80, mirror.displayStyle != .class else { return [] }
        return mirror.children.flatMap { lines($0.value, depth + 1) }
    }

    static func lines(ofTile id: String, in view: some View) -> [String] {
        let tile = first(in: view.body) { value, mirror in mirror.descendant("id") as? String == id ? value : nil }
        let drawn = tile.flatMap { first(in: $0) { value, _ in (value as? CommandTile)?.body } }
        let label = drawn.flatMap { first(in: $0) { value, mirror in value is any ButtonOfAView ? mirror.descendant("label") : nil } }
        return label.map { lines($0) } ?? ["no tile: " + id]
    }

    static func role(_ node: NSObject) -> NSAccessibility.Role? { (ax(node, "accessibilityRole") as? String).map(NSAccessibility.Role.init(rawValue:)) }

    static func heading(_ title: String, _ name: String, in window: NSWindow) -> [String] {
        let texts = nodes([window]).filter { role($0) == .staticText }.compactMap { node -> (text: String, place: NSRect)? in
            guard let text = words(node).first(where: { !$0.isEmpty }), [title, name].contains(text) else { return nil }
            return (ax(node, "accessibilityFrame") as? NSValue).map { (text, $0.rectValue) }
        }
        guard let shown = texts.filter({ $0.text == title }).max(by: { $0.place.minY < $1.place.minY })?.place else { return ["no title: " + title] }
        return texts.filter { $0.place.minY < shown.maxY && $0.place.maxY > shown.minY }.sorted { $0.place.minX < $1.place.minX }.map(\.text)
    }

    static func buttons(_ title: String, in window: NSWindow) -> [(label: String, tooltip: String)] {
        nodes([window]).filter { role($0) == .button }.compactMap { node in
            guard let label = words(node).first(where: { !$0.isEmpty }),
                  label == title || [", ", "，"].contains(where: { label.hasPrefix(title + $0) }) else { return nil }
            return (label, ax(node, "accessibilityHelp") as? String ?? "")
        }
    }

    static func spoken(_ title: String, in window: NSWindow) -> [String] { buttons(title, in: window).map(\.label) }

    static func tooltip(_ title: String, in window: NSWindow) -> [String] {
        buttons(title, in: window).flatMap { $0.tooltip.components(separatedBy: "\n") }
    }

    static func sidebar(of window: NSWindow) -> [String] {
        let split = window.contentView.map(views)?.compactMap { $0 as? NSSplitView }.first
        guard let table = split?.arrangedSubviews.first.map(views)?.compactMap({ $0 as? NSTableView }).first else { return ["no sidebar"] }
        return (0..<table.numberOfRows).compactMap { index in
            table.rowView(atRow: index, makeIfNecessary: true).flatMap { row in nodes(views(row)).flatMap(words).first { !$0.isEmpty } }
        }
    }

    static func choice(_ title: String, in view: some View) -> Binding<String?>? {
        first(in: view) { _, mirror in
            guard mirror.descendant("label").map({ strings($0) }) == [title] else { return nil }
            return mirror.descendant("selection").flatMap { first(in: $0) { value, _ in value as? Binding<String?> } }
        }
    }
}

extension NamesChild {
    static let titled: Set<CommandShelf.Tile> = [.own("lunch"), .own("weekly"), .own("tickets"), .refused(0), .builtin("question"), .plugin("define"),
                                                 .builtin("translate"), .plugin("calculator")]
    static let looks = [(name: "capital", title: "Tasks", below: "tasks"), ("same", "tasks", "tasks"), ("at", "Tasks", "@tasks"), ("tilde", "Tasks", "~tasks"),
                        ("otherLanguage", "任务", "tasks"), ("otherWord", "Team tasks", "tasks")]

    static func titles(_ tile: CommandShelf.Tile, _ model: SettingsModel, _ window: NSWindow) {
        guard titled.contains(tile) else { return }
        let contents = CommandsContents(model: model, query: "", filter: .all), look = contents.look(tile)
        let shelf = CommandTiles(shelf: contents.shelf, chosen: tile, look: contents.look, focused: false, compact: false, remove: { _ in nil }) { _ in }
        inOrder("titles.\(tile.id).tile", lines(ofTile: tile.id, in: shelf))
        inOrder("titles.\(tile.id).stage", heading(look.title, look.name, in: window))
        inOrder("titles.\(tile.id).spoken", spoken(look.title, in: window))
        inOrder("titles.\(tile.id).tooltip", tooltip(look.title, in: window))
    }

    static func looksOfATile() {
        let model = model(), tile = CommandShelf.Tile.builtin("tasks")
        model.commandsPlace.land(on: tile)
        let contents = CommandsContents(model: model, query: "", filter: .all), icon = contents.look(tile).icon
        for (name, title, below) in looks {
            let look = CommandTileLook(icon: icon, title: title, name: below)
            let shelf = CommandTiles(shelf: contents.shelf, chosen: nil, look: { $0 == tile ? look : contents.look($0) }, focused: false, compact: false,
                                     remove: { _ in nil }) { _ in }
            let stage = CommandStageFrame(icon: icon, title: title, name: below, compact: false) { EmptyView() } right: { EmptyView() } facts: { EmptyView() }
            let tiles = window(shelf.frame(width: 900, height: 1200, alignment: .top), NSSize(width: 900, height: 1200))
            let card = window(stage, NSSize(width: 900, height: 400))
            _ = (settled(tiles), settled(card))
            inOrder("looks.\(name).tile", lines(ofTile: tile.id, in: shelf))
            inOrder("looks.\(name).stage", heading(title, below, in: card))
            inOrder("looks.\(name).spoken", spoken(title, in: tiles))
            inOrder("looks.\(name).tooltip", tooltip(title, in: tiles))
            [tiles, card].forEach(close)
        }
    }

    static func changeLanguage(_ way: String, to other: String, _ model: SettingsModel, _ view: SettingsView) {
        var config = model.config
        (config.uiLanguage, config.refusedCustomCommands) = (InterfaceLanguage.setting(for: other), [])
        switch way {
        case "sync":
            write(config, to: model.configURL)
            var report = ICloudSyncEngine.Report(outcome: .synced)
            report.configKeys = ["uiLanguage"]
            ICloudSyncController.applyLive(report)
        case "shownAgain":
            write(config, to: model.configURL)
            model.reopened()
            SettingsWindow.shared.readAgain(model)
            NotificationCenter.default.post(name: .allInOneIMESettingsReopened, object: nil, userInfo: ["page": SettingsPage.general.rawValue])
        default:
            guard let choice = choice(SettingsSpot.interfaceLanguage.title, in: view.appearanceSection) else { stop("no choice of the interface language") }
            choice.wrappedValue = other
        }
        let deadline = Date().addingTimeInterval(15)
        while UIText.language != other || model.config.uiLanguage != config.uiLanguage, Date() < deadline { pump() }
        if UIText.language != other { stop("\(way): the interface language is still \(UIText.language)") }
    }

    static func checked(_ assistant: AssistantModel) {
        let deadline = Date().addingTimeInterval(10)
        repeat { pump(0.1) } while assistant.checking && Date() < deadline
    }

    static func answered(_ model: SettingsModel) {
        let deadline = Date().addingTimeInterval(20)
        func isKnown() -> Bool {
            (!Features.voiceInput || model.installedModels.count == 2) && model.aws.status(for: model.config.awsProfile) != nil
        }
        while !isKnown(), Date() < deadline { pump() }
    }

    static func turn(to page: SettingsPage) {
        NotificationCenter.default.post(name: .allInOneIMEShowSettingsPage, object: nil, userInfo: ["page": page.rawValue])
    }

    static func problems(_ assistant: AssistantModel) -> Set<String> {
        Set(assistant.issues.map(\.element).flatMap { [$0.title, $0.summary ?? $0.detail ?? $0.title] })
    }

    static func followed(_ window: NSWindow, after before: [String], without old: Set<String>) -> [String] {
        var last: [String] = []
        for _ in 0..<10 {
            pump(0.2)
            let now = texts(window)
            if now == last, now != before, old.isDisjoint(with: now) { return now }
            last = now
        }
        return last
    }

    static func holdACheck(_ assistant: AssistantModel) {
        let deadline = Date().addingTimeInterval(10)
        (checkIsHeld, heldIn) = (true, nil)
        assistant.probe(now: true)
        while heldIn == nil, Date() < deadline { pump() }
    }

    static func languageChange(_ way: String, on page: SettingsPage, as place: String, _ prepare: (SettingsModel) -> Void = { _ in }) {
        speak(language)
        let other = language == "en" ? "zh-Hans" : "en", url = home.appendingPathComponent("config-language-\(UUID().uuidString).json")
        write(config(), to: url)
        let model = given(url, persists: true), assistant = AssistantModel()
        model.libraryBusy = true
        prepare(model)
        let view = SettingsView(model: model, page: page, assistant: assistant), window = window(view)
        checked(assistant)
        answered(model)
        let elsewhere = ["page", "checking"].contains(way) && page != .general, old = problems(assistant)
        var last = settled(window)
        tell("\(place).window.before", last)
        inOrder("\(place).before", sidebar(of: window))
        if elsewhere {
            turn(to: .general)
            last = settled(window, after: last)
        }
        if way == "checking" { holdACheck(assistant) }
        changeLanguage(way, to: other, model, view)
        if elsewhere {
            last = settled(window, after: last)
            turn(to: page)
        }
        if way == "checking" {
            last = settled(window, after: last)
            inOrder("\(place).during", [assistant.checking ? heldIn ?? "not begun" : "no check"] + old.intersection(last).sorted())
            checkIsHeld = false
        }
        tell("\(place).window.after", followed(window, after: last, without: old))
        inOrder("\(place).after", sidebar(of: window))
        close(window)
        speak(language)
    }

    static func languageChanges() {
        for way in ["sync", "shownAgain", "page"] { languageChange(way, on: .general, as: "general.\(way)") }
        for way in ["sync", "page", "checking"] { languageChange(way, on: .common, as: "common.\(way)") }
        languageChange("page", on: .privacy, as: "privacy.page")
        languageChange("sync", on: .ai, as: "ai.sync")
        for (name, tile) in [("plugins", CommandShelf.Tile.plugin("define")), ("mine", .own("lunch"))] {
            languageChange("sync", on: .commands, as: "\(name).sync") { $0.commandsPlace.land(on: tile) }
        }
    }
}

"""#
}
