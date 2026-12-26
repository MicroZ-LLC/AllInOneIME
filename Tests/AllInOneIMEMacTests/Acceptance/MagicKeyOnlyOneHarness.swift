enum MagicKeyOnlyOneHarness {
    static let swift = #"""

Platform.current.secrets = .inMemory()
MainActor.assumeIsolated { SettingsModel.looksUpKeys = false }

struct OnlyOneTakers: MagicChordTakers {
    var answer: [MagicChordTaker]
    func takers(of chord: KeyShortcut) -> [MagicChordTaker] { answer }
}

@MainActor
enum OnlyOneChild {
    static let optionF5 = KeyShortcut(keyCode: 0x60, modifiers: .option, name: "⌥F5")
    static let spotlight = MagicChordTaker(kind: .systemHotkey(ids: [64]), name: "Spotlight")
    static let raycast = MagicChordTaker(kind: .app(bundleID: "com.raycast.macos"), name: "Raycast")

    static func emit(_ key: String, _ value: String) {
        print("KV\t\(key)\t" + Data(value.utf8).base64EncodedString())
        fflush(stdout)
    }

    static func pump(_ seconds: TimeInterval = 0.05) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

    static func settle() {
        for _ in 0..<2 {
            MagicChordStatus.queue.sync {}
            pump()
        }
    }

    static func name(_ chord: KeyShortcut?) -> String { chord.map { MagicChord.name($0, language: "en") } ?? "nil" }

    static func name(_ check: MagicChordCheck?) -> String {
        guard let check else { return "nil" }
        if case .taken = check { return "taken" }
        return "other"
    }

    static func name(_ stage: MagicKeyDialog.Stage) -> String {
        switch stage {
        case .idle: return "idle"
        case .recording: return "recording"
        case .refused: return "refused"
        case .checking: return "checking"
        case .verdict: return "verdict"
        }
    }

    @MainActor
    struct Rig {
        let url: URL
        let model: SettingsModel
        let dialog: MagicKeyDialog
        let original: Data?
        let writtenAt: Date?

        func tell(_ step: String) {
            let file = try? Config.load(from: url)
            emit("\(step).character", model.config.commandTrigger)
            emit("\(step).chord", name(model.config.magicChord))
            emit("\(step).uiChord", name(UIText.magicChord))
            emit("\(step).fileCharacter", file?.commandTrigger ?? "unreadable")
            emit("\(step).fileChord", file.map { name($0.magicChord) } ?? "unreadable")
            emit("\(step).fileUntouched", "\((try? Data(contentsOf: url)) == original && written(url) == writtenAt)")
            emit("\(step).check", name(MagicChordStatus.shared.check))
            emit("\(step).stage", name(dialog.stage))
            emit("\(step).finished", "\(dialog.finished)")
            emit("\(step).characterOpens", "\(model.config.commandTriggerOn)")
        }
    }

    static func rig(_ home: URL, character: String, chord: KeyShortcut?, takers: [MagicChordTaker] = []) throws -> Rig {
        let url = home.appendingPathComponent("config-\(UUID().uuidString).json")
        var config = Config.default
        config.uiLanguage = "en"
        config.commandTrigger = character
        config.magicChord = chord
        try config.write(to: url)
        let model = SettingsModel(configURL: url, persists: true)
        UIText.choice = "en"
        UIText.magicChord = chord
        MagicChordStatus.shared.check = chord == nil ? nil : .taken([spotlight])
        return Rig(url: url, model: model, dialog: MagicKeyDialog(settings: model, chordTakers: OnlyOneTakers(answer: takers)),
                   original: try? Data(contentsOf: url), writtenAt: written(url))
    }

    static func written(_ url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    static func isChecking(_ dialog: MagicKeyDialog) -> Bool {
        if case .checking = dialog.stage { return true }
        return false
    }

    static func deliver(_ code: UInt16, to dialog: MagicKeyDialog) {
        let deadline = Date().addingTimeInterval(20), listened = dialog.stage == .recording
        var arrived = false
        while !arrived || isChecking(dialog), Date() < deadline {
            if let next = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.05), inMode: .default, dequeue: true) {
                NSApp.sendEvent(next)
                if next.type == .keyDown, next.keyCode == code { arrived = true }
            }
            if listened, dialog.stage != .recording { arrived = true }
        }
        if !arrived { emit("missing", "the key press \(code), after 20 s") }
    }

    static func press(_ code: UInt16, _ characters: String, _ flags: NSEvent.ModifierFlags = [], in rig: Rig) {
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: 0, context: nil, characters: characters, charactersIgnoringModifiers: characters,
                                           isARepeat: false, keyCode: code) else { return }
        NSApp.postEvent(event, atStart: false)
        deliver(code, to: rig.dialog)
        while let next = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.05), inMode: .default, dequeue: true) { NSApp.sendEvent(next) }
        settle()
    }

    static func host<V: View>(_ view: V, size: NSSize? = nil) -> NSWindow {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size ?? host.fittingSize), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.alphaValue = 0
        window.contentView = host
        window.orderBack(nil)
        host.layoutSubtreeIfNeeded()
        pump(0.3)
        return window
    }

    static func ax(_ node: NSObject, _ key: String) -> Any? { node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil }

    static func nodes(_ root: NSObject) -> [NSObject] {
        var result: [NSObject] = []
        var seen: Set<ObjectIdentifier> = []
        func walk(_ node: NSObject, _ depth: Int) {
            guard depth < 40, seen.insert(ObjectIdentifier(node)).inserted else { return }
            result.append(node)
            for child in (ax(node, "accessibilityChildren") as? [NSObject]) ?? [] { walk(child, depth + 1) }
        }
        walk(root, 0)
        return result
    }

    static func words(_ node: NSObject) -> [String] {
        ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"].compactMap { ax(node, $0) as? String }.filter { !$0.isEmpty }
    }

    static func buttons(_ window: NSWindow) -> [NSObject] {
        guard let content = window.contentView else { return [] }
        return nodes(content).filter { ax($0, "accessibilityRole") as? String == NSAccessibility.Role.button.rawValue }
    }

    static func button(_ label: String, in window: NSWindow) -> NSObject? { buttons(window).first { words($0).contains(label) } }

    static func bitmap(_ window: NSWindow) -> NSBitmapImageRep? {
        guard let view = window.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep
    }

    static func color(_ rep: NSBitmapImageRep, _ window: NSWindow, x: CGFloat, y: CGFloat) -> NSColor? {
        let height = window.contentView?.bounds.height ?? 0, scale = CGFloat(rep.pixelsHigh) / max(1, height)
        return rep.colorAt(x: Int(x * scale), y: Int((height - y) * scale))?.usingColorSpace(.sRGB)
    }

    static func distance(_ one: NSColor, _ other: NSColor) -> CGFloat {
        max(abs(one.redComponent - other.redComponent), abs(one.greenComponent - other.greenComponent), abs(one.blueComponent - other.blueComponent))
    }

    static let accent: NSColor? = {
        let window = host(Color.accentColor.frame(width: 40, height: 40))
        defer { window.close() }
        return bitmap(window).flatMap { color($0, window, x: 20, y: 20) }
    }()

    static func frame(_ node: NSObject, in window: NSWindow) -> NSRect? {
        (ax(node, "accessibilityFrame") as? NSValue).map { window.convertFromScreen($0.rectValue) }
    }

    static func field(_ window: NSWindow) -> NSObject? { button(fieldName, in: window) }

    static var fieldName: String { tr("魔法键", "Magic key") }

    static func chip(_ window: NSWindow) -> NSObject? {
        buttons(window).first { words($0).contains { $0.contains(MagicKeyPopoverText.recommended) } }
    }

    static func look(_ state: String, _ window: NSWindow) {
        emit("\(state).buttons", buttons(window).map { words($0).first ?? "" }.joined(separator: "|"))
        emit("\(state).words", window.contentView.map { nodes($0).flatMap(words).joined(separator: "\n") } ?? "")
        guard let node = field(window) else { return emit("\(state).value", "no field") }
        emit("\(state).value", ax(node, "accessibilityValue") as? String ?? "")
        emit("\(state).hint", ax(node, "accessibilityHelp") as? String ?? "")
        emit("\(state).chip", "\(chip(window) != nil)")
        guard let rep = bitmap(window), let place = frame(node, in: window) else { return }
        let border = stride(from: place.minX - 1, through: place.minX + 2.5, by: 0.5).compactMap { color(rep, window, x: $0, y: place.midY) }
        emit("\(state).accent", accent.map { accent in "\(border.contains { distance($0, accent) < 0.05 })" } ?? "no accent colour")
    }

    static func open(_ rig: Rig) -> NSWindow {
        let window = host(MagicKeyPopover(dialog: rig.dialog))
        settle()
        windows.append(window)
        return window
    }

    static func click(_ node: NSObject?) {
        let press = NSSelectorFromString("accessibilityPerformPress")
        if let node, node.responds(to: press) { _ = node.perform(press) } else { emit("missing", "a button to press") }
        settle()
    }

    static func mouse(_ window: NSWindow, at point: NSPoint) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            guard let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                 windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { continue }
            window.sendEvent(event)
            pump()
        }
        settle()
    }

    static func picture<V: View>(_ view: V, size: NSSize? = nil) -> Data? {
        let window = host(view, size: size)
        defer { window.close() }
        return bitmap(window)?.representation(using: .png, properties: [:])
    }

    static func followsTheCharacter(_ picture: (String) throws -> Data?) throws -> String {
        guard let one = try picture("~"), let again = try picture("~"), let other = try picture("#") else { return "no picture" }
        guard one == again else { return "the same state draws two pictures" }
        return "\(one != other)"
    }

    static func characters(_ home: URL) throws {
        let character = try rig(home, character: "~", chord: optionF5)
        character.tell("character.before")
        _ = open(character)
        character.tell("character.opened")
        press(0x14, "#", .shift, in: character)
        character.tell("character.recorded")

        let option = try rig(home, character: "~", chord: optionF5)
        _ = open(option)
        press(0x14, "#", .option, in: option)
        option.tell("option.recorded")

        let stored = try rig(home, character: "~", chord: optionF5)
        _ = open(stored)
        press(0x32, "~", .shift, in: stored)
        stored.tell("stored.recorded")

        let same = try rig(home, character: "~", chord: nil)
        _ = open(same)
        press(0x32, "~", .shift, in: same)
        same.tell("sameCharacter.recorded")

        let refused = try rig(home, character: "~", chord: optionF5)
        let window = open(refused)
        press(0x00, "a", in: refused)
        refused.tell("refused.typed")
        look("refused.look", window)
        click(button(MagicKeyPopoverText.tryAnother, in: window))
        refused.tell("refused.another")
        press(0x14, "#", .shift, in: refused)
        refused.tell("refused.recorded")
    }

    static func cancels(_ home: URL) throws {
        let escape = try rig(home, character: "~", chord: optionF5)
        _ = open(escape)
        press(0x35, "\u{1B}", in: escape)
        escape.tell("escape.pressed")

        let elsewhere = try rig(home, character: "~", chord: optionF5)
        let window = open(elsewhere)
        elsewhere.tell("elsewhere.opened")
        elsewhere.dialog.cancelRecording()
        settle()
        elsewhere.tell("elsewhere.clicked")
        press(0x14, "#", .shift, in: elsewhere)
        elsewhere.tell("elsewhere.typed")
        field(window).flatMap { frame($0, in: window) }.map { mouse(window, at: NSPoint(x: $0.midX, y: $0.midY)) }
        elsewhere.tell("elsewhere.again")
        press(0x14, "#", .shift, in: elsewhere)
        elsewhere.tell("elsewhere.recorded")
    }

    static func reopenings(_ home: URL) throws {
        let kept = try rig(home, character: "~", chord: optionF5)
        let saved = MagicKeyVerdict(chord: optionF5, text: "Saved.", isProblem: true, buttons: [], opens: .keyboardShortcuts, saved: true, warning: true)
        kept.dialog.stage = .verdict(saved)
        let first = open(kept)
        kept.tell("kept.opened")
        first.contentView = NSView()
        settle()
        kept.tell("kept.closed")
        let second = open(kept)
        kept.tell("kept.reopened")
        press(0x14, "#", .shift, in: kept)
        kept.tell("kept.typed")
        click(field(second))
        kept.tell("kept.clicked")
        kept.dialog.stopListening()

        let unsaved = try rig(home, character: "~", chord: optionF5)
        let window = open(unsaved)
        press(0x26, "j", .command, in: unsaved)
        unsaved.tell("unsaved.refused")
        window.contentView = NSView()
        settle()
        unsaved.tell("unsaved.closed")
        _ = open(unsaved)
        unsaved.tell("unsaved.reopened")
        unsaved.dialog.stopListening()
    }

    static func combinations(_ home: URL) throws {
        let recorded = try rig(home, character: "#", chord: nil)
        recorded.tell("combination.before")
        _ = open(recorded)
        press(0x60, "\u{F708}", [.option, .function], in: recorded)
        recorded.tell("combination.recorded")

        let same = try rig(home, character: "#", chord: optionF5)
        _ = open(same)
        press(0x60, "\u{F708}", [.option, .function], in: same)
        same.tell("sameCombination.recorded")

        let recommended = try rig(home, character: "#", chord: nil)
        click(chip(open(recommended)))
        recommended.tell("recommended.saved")

        let anyway = try rig(home, character: "#", chord: nil, takers: [raycast])
        let window = open(anyway)
        press(0x31, "\u{A0}", .option, in: anyway)
        anyway.tell("anyway.asked")
        click(button(MagicKeyPopoverText.useAnyway, in: window))
        anyway.tell("anyway.saved")
    }

    static var windows: [NSWindow] = []

    static func looks(_ home: URL) throws {
        let optionSpace = MagicChord.recommended
        let states: [(String, KeyShortcut?, [MagicChordTaker])] = [
            ("character", nil, []), ("combination", optionF5, []), ("recommended", optionSpace, []), ("taken", nil, [raycast]),
        ]
        for (state, chord, takers) in states {
            let rig = try rig(home, character: "~", chord: chord, takers: takers)
            let window = open(rig)
            look("listening.\(state)", window)
            rig.dialog.cancelRecording()
            settle()
            look("idle.\(state)", window)
        }
        func popover(_ character: String, _ chord: KeyShortcut?, listening: Bool) throws -> Data? {
            let rig = try rig(home, character: character, chord: chord, takers: [raycast])
            let window = open(rig)
            if !listening { rig.dialog.cancelRecording() }
            settle()
            defer { rig.dialog.stopListening() }
            return bitmap(window)?.representation(using: .png, properties: [:])
        }
        for (way, listening) in [("idle", false), ("listening", true)] {
            emit("draws.\(way).character", try followsTheCharacter { try popover($0, nil, listening: listening) })
            emit("draws.\(way).characterBesideACombination", try followsTheCharacter { try popover($0, optionF5, listening: listening) })
            let one = try popover("~", optionF5, listening: listening), other = try popover("~", optionSpace, listening: listening)
            emit("draws.\(way).combination", "\(one != other)")
        }
    }

    static func rows(_ home: URL) throws {
        for language in ["en", "zh", "zh-Hant", "de", "es", "fr", "ja", "ko", "pt-BR"] {
            let rig = try rig(home, character: "~", chord: optionF5)
            UIText.choice = language
            let window = open(rig)
            defer { rig.dialog.stopListening() }
            guard let field = field(window).flatMap({ frame($0, in: window) }), let chip = chip(window).flatMap({ frame($0, in: window) }) else {
                emit("row.\(language)", "no field or no chip")
                continue
            }
            let limit = MagicKeyLayout.popoverWidth - MagicKeyLayout.popoverPadding + 0.5
            let fits = field.minX >= MagicKeyLayout.popoverPadding - 0.5 && field.maxX <= chip.minX && chip.maxX <= limit && abs(field.midY - chip.midY) < 2
            emit("row.\(language).recommended", MagicKeyPopoverText.recommended)
            emit("row.\(language)", fits ? "fits" : "field \(field), chip \(chip), limit \(limit)")
        }
        UIText.choice = "en"
    }

    static func cards(_ home: URL) throws {
        MagicChordStatus.shared.frozen = true
        func card(_ character: String, _ chord: KeyShortcut?, _ check: MagicChordCheck?) throws -> some View {
            let model = try rig(home, character: character, chord: chord).model
            MagicChordStatus.shared.check = check
            return Form { MagicKeyCard(model: model) }.formStyle(.grouped)
        }
        let size = NSSize(width: 720, height: 150)
        for (state, chord, check) in [("character", nil, nil), ("combination", optionF5, nil), ("taken", optionF5, .taken([spotlight]))]
            as [(String, KeyShortcut?, MagicChordCheck?)] {
            emit("card.\(state)Shows", try followsTheCharacter { picture(try card($0, chord, check), size: size) })
            let window = host(try card("~", chord, check), size: size)
            emit("card.\(state)Text", window.contentView.map { nodes($0).flatMap(words).joined(separator: "\n") } ?? "")
            window.close()
        }
    }

    static func dialogs(_ home: URL) throws {
        try characters(home)
        try cancels(home)
        try reopenings(home)
        try combinations(home)
        try looks(home)
        try rows(home)
        try cards(home)
    }

    static func run(_ part: String?) {
        let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? "/nonexistent")
        guard Config.defaultURL.standardizedFileURL.path.hasPrefix(home.standardizedFileURL.path),
              UserDefaults.standard.data(forKey: "magicChordTurnedOff") == nil else {
            print("FAIL the settings aren't the test's own")
            exit(3)
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        _ = app.perform(Selector(("accessibilitySetValue:forAttribute:")), with: true as NSNumber, with: "AXEnhancedUserInterface")
        do {
            switch part {
            case "places": try places(home)
            case "keys": try keys(home)
            default: try dialogs(home)
            }
        } catch {
            print("FAIL \(error)")
            exit(4)
        }
        fflush(stdout)
        _exit(0)
    }
}

MainActor.assumeIsolated { OnlyOneChild.run(arguments.first) }
"""#
}
