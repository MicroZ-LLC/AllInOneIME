import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMETestSupport
import AppKit
import InputMethodKit

@MainActor
final class HostReplayer {
    let scenario: HostCase
    let profile: HostProfile
    let client: ProfiledTextClient
    let field: IMKTextInput
    let session: InputSession
    private var events: HostEvents
    private let clock: Locked<TimeInterval>
    private let inbox = Locked<[SessionEvent]>(initialState: [])

    private var keyEchoes = KeyEchoes()
    private var modifierEchoes = ModifierEchoes()
    private var capsLockCopies = CapsLockCopies()
    private var anchorMemory = PanelAnchor.Memory()
    private var lastAnchorByApp: [String: CGRect] = [:]
    private var fieldSession = 0
    private var nextTurn: [() -> Void] = []
    private var timers: [(id: TimerID, at: TimeInterval)] = []
    private var reasksAnchor = false

    var clipboard = ClipboardContent.none
    var selectionMayComeLate = false
    var selectionAfterKey: Composer.Selection?
    private var active = true
    private var capsLockOn = false

    private(set) var panel: PanelModel?
    private(set) var anchor: FieldAnchor.Placed?
    private(set) var failures: [String] = []
    private(set) var trace: [String] = []
    private(set) var settingsOpened: [SettingsPlace?] = []
    private var language: Language
    private var switches = 0
    private var keyCalls: [[String: Int]] = []
    private(set) var everyTurn: [(what: String, calls: [String: Int], spent: TimeInterval)] = []
    private var committed = ""
    private var expectedCounts: [Character: Int] = [:]
    private var pageFinished: String?

    init(_ scenario: HostCase, profile: HostProfile, recorder: IMKRecorder? = nil) {
        self.scenario = scenario
        self.profile = profile
        let text = scenario.field
        let client = ProfiledTextClient(profile, text: text.text, selection: text.selection, marked: text.marked)
        self.client = client
        field = recorder?.recording(client) ?? client
        events = HostEvents(profile: profile, seed: scenario.source + "/" + scenario.name)
        let clock = Locked(initialState: events.now)
        self.clock = clock
        var config = Config.default
        for (key, value) in scenario.settings {
            config = (try? HostScenarioSettings.applying(key, value, to: config)) ?? config
        }
        config.uiLanguage = "en"
        config.setOrder(scenario.language == .chinese ? [Language.chinese, .english] : [Language.english, .chinese])
        let settings = config
        var services = SessionServices(loadSettings: { settings })
        let engine = FakeEngine()
        services.levelOne = { .engine(engine) }
        services.uptime = { clock.withLock { $0 } }
        let inbox = inbox
        session = InputSession(services: services, deliver: { event in inbox.withLock { $0.append(event) } })
        language = session.composer.inputLanguage
        expectedCounts = Self.counts(client.doc)
    }

    var reading: FieldReading {
        FieldReading(isTerminal: { _ in false }, secureInputActive: { false }, blocksComposing: { _ in false },
                     passwordField: { false }, selectionMayBeUntold: selectionMayComeLate ? { _, _ in true } : nil,
                     chromiumApp: { [profile] _ in profile.isChromium })
    }

    func run() {
        activate()
        if scenario.language != session.composer.inputLanguage { session.composer.setInputMode(scenario.language) }
        (language, switches) = (session.composer.inputLanguage, 0)
        for step in scenario.steps where step.applies(to: profile) {
            perform(step)
        }
    }

    func clickTheGear() {
        advance(by: 0.05)
        note("a click on the gear")
        received(.openSettings)
        settle()
    }

    private func perform(_ step: HostCase.Step) {
        switch step.action {
        case let .type(text):
            for character in text {
                advance(by: 0.05)
                type(character)
            }
        case let .keys(keys):
            for key in keys {
                advance(by: 0.05)
                press(key)
            }
        case let .click(offset):
            advance(by: 0.05)
            click(offset)
        case let .focus(focus):
            advance(by: 0.05)
            self.focus(focus)
        case let .switchToABC(abc):
            advance(by: 0.05)
            switchSource(toABC: abc)
        case .appClears:
            advance(by: 0.05)
            note("the app empties the field")
            let marked = client.markedText != nil
            client.clear()
            if marked, profile.tellsWhenEmptied, active { commitComposition() }
            (committed, expectedCounts, pageFinished) = ("", [:], nil)
        case let .wait(seconds):
            advance(by: seconds)
        case let .expect(expectation):
            check(expectation, line: step.line)
        }
    }

    private func type(_ character: Character) {
        let key = HostKeys.key(for: character)
        if key.shift {
            modifier("shift", down: true)
            advance(by: 0.02)
        }
        let typed = capsLockOn && character.isLetter ? character.uppercased() : String(character)
        keyDown(code: key.code, characters: typed, ignoringModifiers: String(key.base), flags: heldFlags)
        if key.shift {
            advance(by: 0.02)
            modifier("shift", down: false)
        }
    }

    private func press(_ key: HostKey) {
        switch key.kind {
        case let .modifierTap(name):
            modifier(name, down: true)
            advance(by: 0.08)
            modifier(name, down: false)
        case .capsLock:
            capsLockOn.toggle()
            flagsChanged(code: UInt16(0x39), flags: capsLockOn ? [.capsLock] : [])
        case let .named(name):
            withModifiers(key.modifiers) { flags in
                guard let named = HostKeys.named[name] else { return }
                keyDown(code: named.code, characters: named.characters, ignoringModifiers: named.characters, flags: flags)
            }
        case let .character(character):
            withModifiers(key.modifiers) { flags in
                let found = HostKeys.key(for: character)
                let typed = flags.contains(.option) ? HostKeys.option[found.base] ?? String(character)
                    : flags.contains(.control) ? Self.control(found.base)
                    : flags.contains(.shift) && character.isLetter ? String(character).uppercased() : String(character)
                keyDown(code: found.code, characters: typed, ignoringModifiers: String(found.base), flags: flags)
            }
        }
    }

    private func withModifiers(_ modifiers: [String], _ body: (NSEvent.ModifierFlags) -> Void) {
        for name in modifiers {
            modifier(name, down: true)
            advance(by: 0.02)
        }
        body(heldFlags)
        for name in modifiers.reversed() {
            advance(by: 0.02)
            modifier(name, down: false)
        }
    }

    private var heldFlags: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = capsLockOn ? [.capsLock] : []
        for name in held {
            guard let modifier = HostKeys.modifiers[name] else { continue }
            flags.insert(modifier.flag)
            flags.insert(NSEvent.ModifierFlags(rawValue: modifier.side))
        }
        return flags
    }

    private var held: [String] = []

    private func modifier(_ name: String, down: Bool) {
        guard let modifier = HostKeys.modifiers[name] else { return }
        if down { held.append(name) } else { held.removeAll { HostKeys.modifiers[$0]?.code == modifier.code } }
        flagsChanged(code: modifier.code, flags: heldFlags)
    }

    private static func control(_ character: Character) -> String {
        guard let ascii = character.asciiValue, character.isLetter else { return String(character) }
        return String(UnicodeScalar(ascii & 0x1F))
    }

    private func keyDown(code: UInt16, characters: String, ignoringModifiers: String, flags: NSEvent.ModifierFlags) {
        guard client.focused else { return }
        guard let event = events.keyDown(keyCode: code, characters: characters, ignoringModifiers: ignoringModifiers, flags: flags) else {
            failures.append("couldn't make a key down for \(characters.debugDescription)")
            return
        }
        guard active else {
            appHandles(event)
            return
        }
        let handled = handleKeyDown(event)
        if !handled {
            appHandles(event)
            events.sendsCopy(of: event)
        }
    }

    private func flagsChanged(code: UInt16, flags: NSEvent.ModifierFlags) {
        guard active, client.focused, let event = events.flagsChanged(keyCode: code, flags: flags) else { return }
        handleFlagsChanged(event)
        events.sendsCopy(of: event)
    }

    @discardableResult
    private func handleKeyDown(_ event: NSEvent) -> Bool {
        let key = MacKeyEvents.echoKey(event)
        if let handled = keyEchoes.copy(of: key, now: events.now) {
            note("a key down came twice; the copy answered \(handled)")
            return handled
        }
        beginTurn()
        let keyEvent = MacKeyEvents.key(event)
        let context = reading.context(in: field) { session.fieldWants(for: keyEvent, given: $0) }
        let response = session.handle(.key(keyEvent, context))
        apply(response.outputs)
        keyEchoes.answered(key, now: events.now, handled: response.handled)
        note("key \(keyEvent.characters.debugDescription) \(response.handled ? "taken" : "left to the app")")
        everyTurn.append(("key", client.calls, client.spent))
        endTurn()
        return response.handled
    }

    private func handleFlagsChanged(_ event: NSEvent) {
        if let copy = MacKeyEvents.copy(event, now: events.now, echoes: &modifierEchoes, capsLock: &capsLockCopies,
                                        lockOn: { [capsLockOn] in capsLockOn }) {
            note("a modifier change came again (\(copy)); dropped")
            return
        }
        beginTurn()
        let change = MacKeyEvents.modifierChange(event, now: events.now)
        let context = reading.context(in: field) { session.fieldWants(forModifiers: change, given: $0) }
        apply(session.handle(.modifiers(change, context)).outputs)
        note("modifiers \(change.key) \(change.modifiers.rawValue)")
        everyTurn.append(("modifiers", client.calls, client.spent))
        endTurn()
    }

    private func appHandles(_ event: NSEvent) {
        let flags = event.modifierFlags
        let before = client.doc
        defer { appChanged(from: before) }
        switch Int(event.keyCode) {
        case 0x33: client.appDeletesBackward()
        case 0x7B: client.appMovesCaret(by: -1)
        case 0x7C: client.appMovesCaret(by: 1)
        case 0x35, 0x7D, 0x7E: break
        case 0x06 where flags.contains(.command): client.undo()
        case 0x00 where flags.contains(.command): client.appSelectsAll()
        default:
            guard !flags.contains(.command), !flags.contains(.control), let text = event.characters, !text.isEmpty else { return }
            client.appTypes(text == "\r" ? "\n" : text)
        }
    }

    private func click(_ offset: Int?) {
        mouseDown()
        if let offset {
            note("a click at \(offset)")
            if profile.clickCommitsMarkedText {
                let marked = client.markedText != nil
                pageFinishes { client.finishComposingText() }
                if marked, profile == .qt { cancelComposition() } else if marked { commitComposition() }
            } else if !client.isInsideMarkedText(offset), client.markedText != nil {
                commitComposition()
            }
            client.moveCaret(to: offset)
        } else {
            note("a click outside the field")
            if !profile.clickCommitsMarkedText, client.markedText != nil { commitComposition() }
            loseFocus()
        }
    }

    private func focus(_ focus: HostCase.Focus) {
        note("focus \(focus.rawValue)")
        switch focus {
        case .away, .otherapp:
            loseFocus()
        case .back:
            client.becomeFocused()
            if active { activate() }
        case .closewindow:
            loseFocus()
            if active { apply(session.handle(.close).outputs) }
        }
    }

    private func switchSource(toABC abc: Bool) {
        note(abc ? "the input source switched to ABC" : "back to AllInOneIME")
        if abc, active {
            commitComposition()
            deactivate()
            active = false
        } else if !abc, !active {
            active = true
            activate()
        }
    }

    private func mouseDown() {
        guard active else { return }
        apply(session.handle(.pointerDown).outputs)
        settle()
    }

    private func loseFocus() {
        pageFinishes { client.resign() }
        if active { deactivate() }
        client.deactivated()
    }

    private func activate() {
        fieldSession += 1
        apply(session.handle(.focus(FieldInfo(app: client.bundleIdentifier(), terminal: false))).outputs)
        apply(session.tellBuiltinRenames())
        settle()
    }

    private func deactivate() {
        apply(session.handle(.blur).outputs)
        fieldSession += 1
        anchorMemory.forget()
        settle()
    }

    private func commitComposition() {
        apply(session.handle(.commit).outputs)
        settle()
    }

    private func cancelComposition() {
        apply(session.handle(.cancel).outputs)
        settle()
    }

    private func beginTurn() {
        client.beginTurn()
        client.resetCalls()
    }

    private func endTurn() {
        keyCalls.append(client.calls)
        client.endTurn()
        settle()
    }

    private func settle() {
        while !nextTurn.isEmpty {
            let work = nextTurn
            nextTurn = []
            work.forEach { $0() }
        }
        if reasksAnchor { reaskAnchor() }
        let delivered = inbox.withLock { events -> [SessionEvent] in
            defer { events = [] }
            return events
        }
        for event in delivered { received(event) }
        noteLanguage()
    }

    private func advance(by seconds: TimeInterval) {
        let target = events.now + seconds
        while true {
            let copy = events.nextCopy.flatMap { $0 <= target ? $0 : nil }
            let timer = timers.min { $0.at < $1.at }.flatMap { $0.at <= target ? $0 : nil }
            if let timer, copy.map({ timer.at <= $0 }) ?? true {
                events.move(to: timer.at)
                syncClock()
                timers.removeAll { $0.id == timer.id && $0.at == timer.at }
                received(.timer(timer.id))
            } else if copy != nil, let event = events.takeCopy() {
                syncClock()
                guard active else { continue }
                if event.type == .keyDown { handleKeyDown(event) } else { handleFlagsChanged(event) }
            } else {
                break
            }
        }
        events.move(to: target)
        syncClock()
        settle()
    }

    private func syncClock() {
        let now = events.now
        clock.withLock { $0 = now }
    }

    private func received(_ event: SessionEvent) {
        apply(session.handle(event).outputs)
    }

    private func noteLanguage() {
        let now = session.composer.inputLanguage
        if now != language {
            switches += 1
            note("language \(now.rawValue)")
            language = now
        }
    }

    private func note(_ line: String) {
        trace.append(String(format: "%.3f ", events.now - 1_000) + line)
    }
}

extension HostReplayer {
    private func apply(_ outputs: [SessionOutput]) {
        var check: ReplacementCheck?
        for output in outputs {
            switch output {
            case let .commit(text):
                insert(text)
            case let .commitAfterKey(text):
                let session = fieldSession
                nextTurn.append { [weak self] in
                    guard let self, self.fieldSession == session else { return }
                    self.insert(text)
                }
            case let .checkNextReplace(next):
                check = next
            case let .replace(text, range):
                if let next = check, let range {
                    _ = next.apply(text, range: range,
                                   read: { self.field.attributedSubstring(from: NSRange(location: $0.lowerBound, length: $0.count))?.string },
                                   replace: { self.insert($0, replacing: NSRange(location: $1.lowerBound, length: $1.count)) },
                                   insert: { self.insert($0) })
                } else {
                    insert(text, replacing: range.map { NSRange(location: $0.lowerBound, length: $0.count) })
                }
                check = nil
            case let .typeOut(text):
                typeOut(text)
            case let .panel(model):
                showPanel(model)
            case let .startTimer(id, seconds):
                timers.append((id, events.now + seconds))
            case let .readField(id, focus):
                nextTurn.append { [weak self] in
                    guard let self else { return }
                    self.client.resetCalls()
                    let read = self.reading.contextAfterPause(in: self.field, id: id)
                    self.everyTurn.append(("pause", self.client.calls, self.client.spent))
                    self.received(.field(read, id: id, focus: focus))
                }
            case let .readPasswordField(focus):
                nextTurn.append { [weak self] in self?.received(.passwordField(false, focus: focus)) }
            case let .readSelection(id):
                nextTurn.append { [weak self] in
                    guard let self else { return }
                    self.received(.selection(self.selectionAfterKey, id: id))
                }
            case let .readClipboard(id):
                nextTurn.append { [weak self] in
                    guard let self else { return }
                    self.received(.clipboard(self.clipboard, id: id))
                }
            case let .platform(.setCapsLock(on)):
                capsLockOn = on
            case let .openSettings(place):
                settingsOpened.append(place)
            default:
                note("not done here: \(output)")
            }
        }
    }

    private func insert(_ text: String, replacing range: NSRange? = nil) {
        committed += text
        if pageFinished == text {
            pageFinished = nil
        } else {
            for character in text { expectedCounts[character, default: 0] += 1 }
        }
        for character in replacedText(by: range) { expectedCounts[character, default: 0] -= 1 }
        field.insertText(text, replacementRange: range ?? NSRange(location: NSNotFound, length: NSNotFound))
        note("committed \(text.debugDescription)")
    }

    private func replacedText(by range: NSRange?) -> String {
        let state = client.state, length = (state.text as NSString).length
        guard client.focused else { return "" }
        let target: NSRange
        if let range, range.location != NSNotFound {
            target = range
        } else if state.marked != nil {
            return ""
        } else {
            target = state.selection
        }
        guard NSMaxRange(target) <= length else { return "" }
        return (state.text as NSString).substring(with: target)
    }

    private func showPanel(_ model: PanelModel?) {
        guard let model else {
            (panel, anchor, reasksAnchor) = (nil, nil, false)
            return
        }
        let app = client.bundleIdentifier()
        anchorMemory.enter(PanelAnchor.Field(client: ObjectIdentifier(self), app: app, session: fieldSession))
        anchorMemory.learnWindow { (ProfiledTextClient.window, false) }
        let placed = FieldAnchor.place(in: field, app: app, selection: session.composer.selection?.range, memory: &anchorMemory,
                                       lastByApp: &lastAnchorByApp, screens: [ProfiledTextClient.screen],
                                       pointer: { CGPoint(x: 700, y: 500) }, accessibility: { _ in nil })
        (panel, anchor, reasksAnchor) = (model, placed, placed.placement.reasks)
    }

    private func reaskAnchor() {
        reasksAnchor = false
        guard panel != nil else { return }
        let (found, _) = FieldAnchor.reasked(in: field, selection: session.composer.selection?.range, memory: &anchorMemory,
                                             screens: [ProfiledTextClient.screen])
        if let found { anchor = FieldAnchor.Placed(told: found, placement: PanelAnchor.Placement(rect: found, source: .field)) }
    }

    private func typeOut(_ text: String) {
        let typing = TypingField(field, pastesControls: false)
        let plan = TypeOut.plan(for: text, rate: session.typeOutRate, varies: false, mistakes: false)
        var typist = TypeOut.Typist(plan, start: typing.caret ?? 0, length: typing.length)
        for _ in 0..<(text.count * 4 + 16) {
            let progress = typist.step(in: typing)
            if progress == .done { break }
            if progress == .waiting { client.endTurn() }
        }
        committed += text
        for character in text { expectedCounts[character, default: 0] += 1 }
        note("typed out \(text.debugDescription)")
    }

    private func pageFinishes(_ body: () -> Void) {
        let marked = client.markedText
        let before = client.doc
        body()
        guard client.doc != before, let marked else { return }
        appChanged(from: before)
        pageFinished = marked
    }

    private func appChanged(from before: String) {
        let (old, new) = (Self.counts(before), Self.counts(client.doc))
        for character in Set(old.keys).union(new.keys) {
            expectedCounts[character, default: 0] += new[character, default: 0] - old[character, default: 0]
        }
    }

    static func counts(_ text: String) -> [Character: Int] {
        text.reduce(into: [:]) { $0[$1, default: 0] += 1 }
    }

    static func unsplit(_ text: String) -> String {
        let characters = Array(text)
        var kept = ""
        for (index, character) in characters.enumerated() {
            if character == " ", index > 0, index + 1 < characters.count,
               characters[index - 1].isASCII && characters[index - 1].isLetter,
               characters[index + 1].isASCII && characters[index + 1].isLetter { continue }
            kept.append(character)
        }
        return kept
    }
}

extension HostReplayer {
    private func check(_ expectation: HostCase.Expectation, line: Int) {
        func fail(_ message: String) { failures.append("line \(line): \(message)") }
        switch expectation {
        case let .doc(expected):
            let markup = (try? HostText(markup: expected)) ?? HostText()
            if client.doc != markup.text {
                fail("doc is \(client.doc.debugDescription), expected \(markup.text.debugDescription)")
            } else if expected.contains("|") || expected.contains("["), client.state.marked == nil,
                      client.state.selection != markup.selection {
                fail("the selection is \(client.state.selection), expected \(markup.selection) (\(expected.debugDescription))")
            }
        case let .marked(expected):
            if client.markedText != expected {
                fail("marked is \(client.markedText?.debugDescription ?? "none"), expected \(expected?.debugDescription ?? "none")")
            }
        case let .preedit(expected, caret):
            let input = panel?.input
            let line = input.map { $0.prompt + $0.text }.flatMap { $0.isEmpty ? nil : $0 }
            if line.map(Self.unsplit) != expected.map(Self.unsplit) {
                fail("preedit is \(line?.debugDescription ?? "none"), expected \(expected?.debugDescription ?? "none")")
            } else if let caret, let expected, let line, let input {
                let before = input.caret.map { String(line.prefix(input.prompt.count + $0)) }
                if before.map(Self.unsplit) != Self.unsplit(String(expected.prefix(caret))) {
                    fail("the preedit's caret is after \(before?.debugDescription ?? "none"), expected after \(String(expected.prefix(caret)).debugDescription)")
                }
            }
        case let .panel(shown):
            checkPanel(shown: shown, fail: fail)
        case let .language(expected):
            let now = session.composer.inputLanguage
            if now != expected { fail("language is \(now.rawValue), expected \(expected.rawValue)") }
        case let .contextBefore(expected):
            let read = reading.contextAfterPause(in: client, id: 1).text?.before
            if read != expected {
                fail("context before is \(read?.debugDescription ?? "unreadable"), expected \(expected?.debugDescription ?? "unreadable")")
            }
        case let .switches(expected):
            if switches != expected { fail("\(switches) language switches, expected \(expected)") }
            switches = 0
        case let .calls(budgets):
            for budget in budgets {
                let counts = keyCalls.map { $0[budget.method, default: 0] }
                if let worst = counts.max(), !budget.holds(worst) {
                    fail("\(worst) calls of \(budget.method) in one key, expected \(budget) (per key: \(counts))")
                }
            }
            keyCalls = []
        case .noLost:
            let have = Self.counts(client.doc)
            let lost = Set(committed).filter { have[$0, default: 0] != expectedCounts[$0, default: 0] }
            if !lost.isEmpty {
                let detail = lost.sorted().map { "\($0) \(have[$0, default: 0])/\(expectedCounts[$0, default: 0])" }
                fail("committed characters not in the doc exactly once (have/expected): \(detail.joined(separator: ", ")); doc \(client.doc.debugDescription)")
            }
        }
    }

    private func checkPanel(shown: Bool, fail: (String) -> Void) {
        guard shown else {
            if panel != nil { fail("the panel is shown, expected hidden") }
            return
        }
        guard panel != nil else { return fail("the panel is hidden, expected shown") }
        guard let anchor else { return fail("the panel is shown with no anchor") }
        if !ProfiledTextClient.screen.insetBy(dx: -2, dy: -2).intersects(anchor.placement.rect.insetBy(dx: -1, dy: -1)) {
            fail("the panel is anchored off the screen: \(anchor.placement.rect) (\(anchor.placement.source))")
        }
    }
}
