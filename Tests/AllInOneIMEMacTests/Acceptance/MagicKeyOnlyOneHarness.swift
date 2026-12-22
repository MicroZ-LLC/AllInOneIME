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
        case .recordingCharacter: return "recordingCharacter"
        case .characterRefused: return "characterRefused"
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

        func tell(_ step: String) {
            let file = try? Config.load(from: url)
            emit("\(step).character", model.config.commandTrigger)
            emit("\(step).chord", name(model.config.magicChord))
            emit("\(step).uiChord", name(UIText.magicChord))
            emit("\(step).fileCharacter", file?.commandTrigger ?? "unreadable")
            emit("\(step).fileChord", file.map { name($0.magicChord) } ?? "unreadable")
            emit("\(step).fileUntouched", "\((try? Data(contentsOf: url)) == original)")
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
                   original: try? Data(contentsOf: url))
    }

    static func press(_ code: UInt16, _ characters: String, _ flags: NSEvent.ModifierFlags = []) {
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: 0, context: nil, characters: characters, charactersIgnoringModifiers: characters,
                                           isARepeat: false, keyCode: code) else { return }
        NSApp.postEvent(event, atStart: false)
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

    static func tellPart(_ part: String, _ label: String, _ step: String, _ window: NSWindow, _ rep: NSBitmapImageRep) {
        guard let node = button(label, in: window), let frame = (ax(node, "accessibilityFrame") as? NSValue)?.rectValue else {
            emit("\(step).\(part)Value", "no \(label) button")
            return
        }
        emit("\(step).\(part)Value", ax(node, "accessibilityValue") as? String ?? "")
        emit("\(step).\(part)Selected", "\((node as? NSAccessibilityProtocol)?.isAccessibilitySelected() ?? (ax(node, "isAccessibilitySelected") as? Bool ?? false))")
        let place = window.convertFromScreen(frame)
        let border = stride(from: place.minX - 1, through: place.minX + 2.5, by: 0.5).compactMap { color(rep, window, x: $0, y: place.midY) }
        emit("\(step).\(part)Accent", accent.map { accent in "\(border.contains { distance($0, accent) < 0.05 })" } ?? "no accent colour")
        emit("\(step).\(part)Fill", color(rep, window, x: place.minX + 5, y: place.midY).map {
            String(format: "%.2f %.2f %.2f", $0.redComponent, $0.greenComponent, $0.blueComponent)
        } ?? "none")
    }

    static func look(_ state: String, _ rig: Rig, stage: MagicKeyDialog.Stage = .idle) {
        rig.dialog.stage = stage
        let window = host(MagicKeyPopover(dialog: rig.dialog))
        defer { window.close() }
        guard let rep = bitmap(window) else { return }
        emit("look.\(state).buttons", buttons(window).map { words($0).first ?? "" }.joined(separator: "|"))
        tellPart("tile", "Character", "look.\(state)", window, rep)
        tellPart("field", "Key combination", "look.\(state)", window, rep)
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

    static func recordings(_ home: URL) throws {
        let character = try rig(home, character: "~", chord: optionF5)
        character.tell("character.before")
        clickTile(character)
        character.tell("character.clicked")
        press(0x14, "#", .shift)
        character.tell("character.recorded")

        let same = try rig(home, character: "~", chord: optionF5)
        clickTile(same)
        press(0x32, "~", .shift)
        same.tell("same.recorded")

        let escape = try rig(home, character: "~", chord: optionF5)
        clickTile(escape)
        escape.tell("escape.clicked")
        press(0x35, "\u{1B}")
        escape.tell("escape.cancelled")

        let elsewhere = try rig(home, character: "~", chord: optionF5)
        clickTile(elsewhere)
        elsewhere.tell("elsewhere.clicked")
        elsewhere.dialog.cancelEitherRecording()
        settle()
        elsewhere.tell("elsewhere.cancelled")

        let refused = try rig(home, character: "~", chord: optionF5)
        clickTile(refused)
        press(0x00, "a")
        refused.tell("refused.typed")
    }

    static func combinations(_ home: URL) throws {
        let recorded = try rig(home, character: "#", chord: nil)
        recorded.tell("combination.before")
        recorded.dialog.startRecording()
        press(0x60, "\u{F708}", [.option, .function])
        recorded.tell("combination.recorded")

        let recommended = try rig(home, character: "#", chord: nil)
        recommended.dialog.recordRecommended()
        settle()
        recommended.tell("recommended.saved")

        let anyway = try rig(home, character: "#", chord: nil, takers: [raycast])
        anyway.dialog.recordRecommended()
        settle()
        anyway.tell("anyway.asked")
        anyway.dialog.useAnyway()
        settle()
        anyway.tell("anyway.saved")

        let remove = try rig(home, character: "#", chord: optionF5)
        remove.tell("remove.before")
        remove.dialog.removeChord()
        settle()
        remove.tell("remove.removed")
        look("removed", remove)
        look("character#", try rig(home, character: "#", chord: nil))
    }

    static func clickTile(_ rig: Rig) {
        let window = host(MagicKeyPopover(dialog: rig.dialog))
        let tile = button("Character", in: window), press = NSSelectorFromString("accessibilityPerformPress")
        if let tile, tile.responds(to: press) { _ = tile.perform(press) }
        pump()
        let stage = rig.dialog.stage
        emit("clicked", name(stage))
        windows.append(window)
    }

    static var windows: [NSWindow] = []

    static func looks(_ home: URL) throws {
        for (state, chord) in [("character", nil), ("combination", optionF5)] as [(String, KeyShortcut?)] {
            look(state, try rig(home, character: "~", chord: chord, takers: [raycast]))
            look(state + "RecordingCharacter", try rig(home, character: "~", chord: chord, takers: [raycast]), stage: .recordingCharacter)
            look(state + "RecordingCombination", try rig(home, character: "~", chord: chord, takers: [raycast]), stage: .recording)
        }
        func popover(_ chord: KeyShortcut?) throws -> String {
            try followsTheCharacter { picture(MagicKeyPopover(dialog: try rig(home, character: $0, chord: chord, takers: [raycast]).dialog)) }
        }
        emit("tile.characterShows", try popover(nil))
        emit("tile.combinationShows", try popover(optionF5))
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

    static func run() {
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
            try recordings(home)
            try combinations(home)
            try looks(home)
            try cards(home)
        } catch {
            print("FAIL \(error)")
            exit(4)
        }
        fflush(stdout)
        _exit(0)
    }
}

MainActor.assumeIsolated { OnlyOneChild.run() }
"""#
}
