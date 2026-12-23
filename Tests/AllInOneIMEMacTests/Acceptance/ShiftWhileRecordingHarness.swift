enum ShiftWhileRecordingHarness {
    static let swift = #"""

struct NobodyTakes: MagicChordTakers {
    func takers(of chord: KeyShortcut) -> [MagicChordTaker] { [] }
}

@MainActor
enum ShiftChild {
    final class Engine: PinyinEngine {
        private var ascii = false

        func processKey(_ keycode: Int32, mask: Int32) -> Bool { false }
        func takeCommit() -> String? { nil }
        func snapshot() -> EngineSnapshot { EngineSnapshot(isComposing: false, preedit: "", cursor: 0, candidates: [], isAsciiMode: ascii) }
        func selectCandidate(onPage index: Int) -> Bool { false }
        func commitComposition() -> String? { nil }
        var rawInput: String { "" }
        func clearComposition() {}
        func setAsciiMode(_ on: Bool) { ascii = on }
    }

    static let shiftKey: UInt16 = 56, capsLockKey: UInt16 = 57
    static let field = FakeTextClient()
    static var controller: AllInOneIMEInputController!
    static var lockIsOn = false

    static func pump(_ seconds: TimeInterval = 0.02) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

    static func begin(_ switchKey: SwitchKey) {
        controller?.deactivateServer(field)
        guard let made = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else { stop("no input controller") }
        var config = Config.default
        config.setOrder([Language.chinese, .english])
        (config.switchKey, config.autocomplete, config.findRaycastScripts) = (switchKey, false, false)
        let engine = Engine(), settings = config
        made.services.loadSettings = { settings }
        made.services.secureInputActive = { false }
        made.services.levelOne = { .engine(engine) }
        made.services.engineIsValid = { _ in true }
        made.services.usableLanguages = { $0 }
        made.services.englishDictionary = { nil }
        made.services.pointerUsedWithin = { _ in false }
        made.services.keyPressedWithin = { _ in false }
        made.services.pointerMovedWithin = { _ in false }
        made.setCapsLock = { lockIsOn = $0 }
        lockIsOn = false
        controller = made
        made.applySettings()
        made.ensureEngine()
        made.activateServer(field)
        pump()
    }

    static func dialog() -> MagicKeyDialog {
        let url = URL(fileURLWithPath: testHome).appendingPathComponent("config-\(UUID().uuidString).json")
        do { try Config.default.write(to: url) } catch { stop("no config: \(error)") }
        return MagicKeyDialog(settings: SettingsModel(configURL: url, persists: false), chordTakers: NobodyTakes())
    }

    static var language: String { controller.composer.inputLanguage == .chinese ? "Chinese" : "English" }

    static func change(_ code: UInt16, _ flags: UInt, after earlier: NSEvent? = nil) -> NSEvent {
        pump()
        let time = earlier.map { $0.timestamp + 0.2 } ?? ProcessInfo.processInfo.systemUptime
        while ProcessInfo.processInfo.systemUptime < time { pump(0.01) }
        guard let event = NSEvent.keyEvent(with: .flagsChanged, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: flags), timestamp: time,
                                           windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
                                           keyCode: code) else { stop("no event of the key \(code)") }
        return event
    }

    static func deliver(_ event: NSEvent) {
        NSApp.postEvent(event, atStart: false)
        while let next = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.03), inMode: .default, dequeue: true) { NSApp.sendEvent(next) }
        _ = controller.handle(event, client: field)
    }

    static func shiftDown() -> NSEvent {
        let event = change(shiftKey, 0x20102)
        deliver(event)
        return event
    }

    static func shiftUp(after down: NSEvent) { deliver(change(shiftKey, 0x100, after: down)) }

    static func tapShift() { shiftUp(after: shiftDown()) }

    static func pressCapsLock() {
        lockIsOn.toggle()
        deliver(change(capsLockKey, lockIsOn ? 0x10100 : 0x100))
    }

    static func type(_ characters: String, _ code: UInt16, into dialog: MagicKeyDialog) {
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .shift, timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: 0, context: nil, characters: characters, charactersIgnoringModifiers: characters,
                                           isARepeat: false, keyCode: code) else { stop("no event of \(characters)") }
        NSApp.postEvent(event, atStart: false)
        let deadline = Date().addingTimeInterval(20)
        while dialog.stage == .recording, Date() < deadline {
            if let next = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.05), inMode: .default, dequeue: true) { NSApp.sendEvent(next) }
        }
        if dialog.stage == .recording { stop("\(characters) wasn't recorded") }
    }

    static func tell(_ name: String, _ languages: [String]) {
        emit(name, languages.joined(separator: " "))
        fflush(stdout)
        StepWatch.reached(name, of: "shift")
    }

    static func flow(_ name: String, _ switchKey: SwitchKey, _ act: (MagicKeyDialog) -> Void) {
        begin(switchKey)
        let dialog = dialog(), before = language
        act(dialog)
        dialog.cancelRecording()
        pump()
        let after = language
        if switchKey == .shift { tapShift() } else { pressCapsLock() }
        tell(name, [before, after, language])
    }

    static func shift() {
        begin(.shift)
        var seen = [language]
        for _ in 0..<2 {
            tapShift()
            seen.append(language)
        }
        tell("shift.idle", seen)
        flow("shift.recordingOnly", .shift) { $0.startRecording() }
        flow("shift.tapped", .shift) { dialog in
            dialog.startRecording()
            tapShift()
        }
        flow("shift.tappedThreeTimes", .shift) { dialog in
            dialog.startRecording()
            for _ in 0..<3 { tapShift() }
        }
        for (name, characters, code) in [("exclamationMark", "!", 0x12), ("tilde", "~", 0x32)] as [(String, String, UInt16)] {
            flow("shift.\(name)", .shift) { dialog in
                dialog.startRecording()
                let down = shiftDown()
                type(characters, code, into: dialog)
                shiftUp(after: down)
            }
        }
        flow("shift.heldOverTheEnd", .shift) { dialog in
            dialog.startRecording()
            let down = shiftDown()
            dialog.cancelRecording()
            shiftUp(after: down)
        }
        flow("shift.heldBeforeTheStart", .shift) { dialog in
            let down = shiftDown()
            dialog.startRecording()
            shiftUp(after: down)
        }
    }

    static func copies() {
        begin(.shift)
        let recorded = dialog(), before = language
        recorded.startRecording()
        let down = shiftDown(), up = change(shiftKey, 0x100, after: down)
        deliver(up)
        recorded.cancelRecording()
        emit("copies.known", [down, up].map { "\(AllInOneIMEInputController.isModifierCopy($0))" }.joined(separator: " "))
        deliver(down)
        deliver(up)
        let after = language
        tapShift()
        tell("copies.languages", [before, after, language])
        let fresh = change(shiftKey, 0x20102)
        emit("copies.fresh", "\(AllInOneIMEInputController.isModifierCopy(fresh))")
    }

    static func capsLock() {
        begin(.capsLock)
        var seen = [language]
        for _ in 0..<2 {
            pressCapsLock()
            seen.append(language)
        }
        tell("capsLock.idle", seen)
        flow("capsLock.recordingOnly", .capsLock) { $0.startRecording() }
        flow("capsLock.pressed", .capsLock) { dialog in
            dialog.startRecording()
            pressCapsLock()
        }
        flow("capsLock.pressedTwice", .capsLock) { dialog in
            dialog.startRecording()
            for _ in 0..<2 { pressCapsLock() }
        }
    }

    static func run() {
        _ = NSApplication.shared
        LiveExtensions.shownFound = []
        LearnedShared.store = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
        (GhostOverlay.invisible, CandidatePanel.invisible) = (true, true)
        KeyGuard.shared.disabled = true
        UIText.choice = "en"
        shift()
        copies()
        capsLock()
    }
}

"""#
}
