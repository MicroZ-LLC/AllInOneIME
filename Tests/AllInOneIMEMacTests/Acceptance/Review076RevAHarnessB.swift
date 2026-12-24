extension Review076RevAHarness {
    static let swiftB = #"""

@MainActor
extension RevA {

    /// A controller of English only, the command trigger "~", three snippets (no AI: `bold` wraps the selection, `mysig`
    /// a fixed text, `wrapc` the selection in brackets with the caret before the "!" after them); nothing of the user's.
    /// `typeOut`: results typed out. `accessibility`: keys posted reach the field (`selectBackwards` moves it) and a key
    /// comes at the key tap first; without it, the Mac's own say (`AXIsProcessTrusted`, stubbed off) and no tap. The
    /// field, `handling` ranges as `app`'s does, holds `text` with `selection` (all of it by default).
    static func make(app: String, handling: RangeHandling, text: String = selected, selection: NSRange? = nil,
                     typeOut: Bool = false, accessibility: Bool = true) {
        NSApplication.shared.setActivationPolicy(.accessory)
        KeyGuard.shared.disabled = true
        ClipboardHistoryShared.isolated = true
        AllInOneIMEInputController.microphoneAllowed = false
        CandidatePanel.shared.alphaValue = 0
        CandidatePanel.shared.ignoresMouseEvents = true
        LearnedShared.store = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
        AllInOneIMEInputController.focusedFieldReaders.isSecure = { $0 == RevA.weChat ? nil : false }
        let keeper = DraftKeeper.shared
        keeper.readers.identity = { nil }
        keeper.readers.sourceIsOurs = { true }
        keeper.readers.distributed = NotificationCenter()
        keeper.settle = 0.01
        field = RevAField(app: app, handling: handling)
        field.text = text
        field.selection = selection ?? NSRange(location: 0, length: (text as NSString).length)
        guard let made = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else {
            say("FAIL", "no input controller")
            exit(3)
        }
        controller = made
        var config = Config.default
        config.uiLanguage = "en"
        config.checkForUpdates = false
        config.autocomplete = false
        config.provider = .apple
        config.commandTrigger = "~"
        config.setOrder([Language.english])
        config.setOrder([OutputLanguage.english])
        config.customCommands = [
            CustomCommand(name: "bold", type: .snippet, text: "**{selection}**"),
            CustomCommand(name: "mysig", type: .snippet, text: RevA.signature),
            CustomCommand(name: "wrapc", type: .snippet, text: "[{selection}]{cursor}!"),
            CustomCommand(name: "hello", type: .snippet, text: "Hello, world."),
            CustomCommand(name: "sure", type: .snippet, text: "{selection}\nSure!"),
        ]
        config.typeOut = typeOut
        config.typeOutVaries = false
        config.typeOutMistakes = false
        let settings = config
        controller.services.loadSettings = { settings }
        controller.services.converter = Converter(loadConfig: { settings }, appleModel: RevAModel())
        controller.services.learned = LearnedShared.store
        controller.services.secureInputActive = { false }
        controller.services.pointerUsedWithin = { _ in false }
        controller.services.buttonUsedWithin = { _ in false }
        (controller.services.loadCommandUsage, controller.services.saveCommandUsage) = ({ CommandUsage() }, { _ in })
        (controller.services.loadExtensions, controller.services.plugins) = ({ _, _ in .empty }, { _ in [] })
        controller.services.takeRenameNotice = { _ in nil }
        controller.selectionByAccessibility = false
        controller.warmsUpVision = false
        controller.recordApp = { _ in }
        (controller.canPasteInTerminal, controller.pasteInTerminal) = ({ false }, { _ in true })
        (controller.passPasteKey, controller.passCommandV, controller.setCapsLock) = ({}, {}, { _ in })
        controller.readClipboard = { .text("Hello, world.") }
        controller.typeOutSleep = { _ in try? await Task.sleep(nanoseconds: 2_000_000) }
        // WeChat (#193, #197), Slack and the Electron app of the test's own are told as Chromium apps.
        controller.chromiumApp = { $0 == RevA.weChat || $0 == RevA.slack || $0 == RevA.appendsElectron }
        // Slack and the test's own Electron app are Electron's: their trees woken as Slack's is, installed or not.
        controller.electronApp = { $0 == RevA.slack || $0 == RevA.appendsElectron }
        RevA.accessibility = accessibility
        controller.selectBackwards = { count in
            RevA.backwards.append(count)
            let start: Double
            switch RevA.follow {
            case .never: return
            case .held:
                RevA.heldKeys += count
                return
            case .soon: start = 0.02
            case .late: start = 0.3
            }
            if !RevA.keysGoElsewhere { RevA.field.keysPosted(count, startingIn: start) }
        }
        // `keysReach` as the Mac has it with Accessibility: keys posted reach the field, unless a key is being answered
        // that the app handed over (it has that key too); at the tap, or with no key, they do. Without it, the Mac's own.
        if accessibility {
            controller.keysReachField = { _ in RevA.controller.atTap || !RevA.handedOver }
        } else {
            controller.keysReachField = nil
        }
        controller.applySettings()
        controller.clientOverride = field
        controller.apply(controller.session.handle(.focus(FieldInfo(app: app))).outputs, client: field)
        pump(0.3)
        say("passwordFieldAnswered", pump(10) { passwordFieldAnswered(in: app) })
        controller.composer.setInputMode(.english)
        say("tapClient", controller.client() != nil)
    }

    static func passwordFieldAnswered(in app: String) -> Bool {
        let trigger = KeyEvent(keyCode: 0x32, characters: "~", modifiers: .shift)
        let context = FieldContext(read: [.secure, .beforeCaret], field: FieldInfo(app: app), beforeCaret: .nothing)
        let wants = controller.session.fieldWants(for: trigger, given: context)
        return wants.contains(.beforeCaret) && !wants.contains(.passwordField)
    }

    static var turned = false

    static func pumpUntilTheResultWaits() {
        let reads = field.selectionReads
        turned = false
        Task { @MainActor in turned = true }
        guard pump(10, until: { turned && field.selectionReads > reads }), controller.pendingReplace != nil else {
            say("FAIL", "no result waits for the field to select the text again")
            exit(3)
        }
    }

    static func releaseHeldKeys() {
        let count = heldKeys
        heldKeys = 0
        if !keysGoElsewhere { field.keysPosted(count, startingIn: 0) }
    }

    static var outlasted = false

    static func outlast(_ seconds: TimeInterval) {
        outlasted = false
        Task { @MainActor in
            let end = Date().addingTimeInterval(seconds)
            while Date() < end { try? await Task.sleep(nanoseconds: 20_000_000) }
            outlasted = true
        }
        guard pump(seconds + 40, until: { outlasted }) else {
            say("FAIL", "the run loop didn't turn for \(seconds) s of waiting")
            exit(3)
        }
        pump(0.4)
    }

    static func outlastTheWait(for count: Int) {
        outlast(max(3, 2 * AllInOneIMEInputController.followWait(count) + 1))
    }

    static func kind(_ name: String) -> (String, RangeHandling) {
        switch name {
        case "wechat": return (weChat, .weChat)
        case "chromium": return (slack, .honours)
        case "native": return (textEdit, .honours)
        case "appends-native": return (appends, .appends)
        case "appends-electron": return (appendsElectron, .appends)
        default:
            say("FAIL", "unknown app \(name)")
            exit(2)
        }
    }

    /// The trigger and `name`, as typed on screen; what the field got for the trigger and the rows shown then.
    static func command(_ name: String) {
        let before = field.calls.count
        trigger()
        say("triggerCalls", field.calls[before...].joined(separator: " | "))
        say("selectionRead", controller.composer.selection?.text ?? "")
        type(name)
        pump(0.2)
        say("rows", controller.panelModel().rows.map { "\($0.label)|\($0.text)|\($0.comment)" }.joined(separator: " ¦ "))
        say("panelShowing", CandidatePanel.shared.isShowing)
    }

    /// What the field got since `before`, once it holds `expected` with nothing marked or typing out (or `wait` s), and a
    /// little after.
    static func settle(from before: Int, expecting expected: String, wait: TimeInterval = 30) {
        say("settled", pump(wait) { field.marked == nil && field.text == expected && !controller.isTypingOut })
        pump(0.4)
        report(from: before)
    }

    static func report(from before: Int) {
        let calls = field.calls.indices.dropFirst(before)
        say("pickCalls", calls.map { field.calls[$0] }.joined(separator: " | "))
        say("callsDuringKey", calls.filter(duringKey.contains).map { field.calls[$0] }.joined(separator: " | "))
        say("selectBackwards", backwards.map(String.init).joined(separator: ","))
        say("postedKeys", "→ \(postedRights), ← \(postedLefts)")
        say("returns", returns.joined(separator: ","))
        say("returnCalls", returnCalls.joined(separator: " ¦ "))
        say("composing", controller.composer.isComposing)
        say("typingOut", controller.isTypingOut)
        say("document", field.text)
        say("marked", field.markedText)
        say("selection", RevAField.shown(field.selection))
        say("selectionOff", LearnedShared.store.selectionOff(in: field.app))
    }

    /// Item 1: `return:<app>:<typeout|plain>:<ax|noax>:<selection|caret>`: `~bold` on the selection (or `~mysig` at the
    /// caret of "hi⏎there", the second line's start: the magic key opens the list only at a line's start, owner
    /// 2026-12-03), ⏎.
    static func returnKey(_ parts: [String]) {
        let (app, handling) = kind(parts[1])
        let typeOut = parts[2] == "typeout", ax = parts[3] == "ax", onSelection = parts[4] == "selection"
        if onSelection {
            make(app: app, handling: handling, typeOut: typeOut, accessibility: ax)
        } else {
            make(app: app, handling: handling, text: "hi\nthere", selection: NSRange(location: 3, length: 0), typeOut: typeOut,
                 accessibility: ax)
        }
        command(onSelection ? "bold" : "mysig")
        let before = field.calls.count
        press("\r", VirtualKey.returnKey)
        let expected = !onSelection ? "hi\n\(signature)there" : app == weChat && !ax ? selected + wrapped : wrapped
        settle(from: before, expecting: expected)
    }

    /// Item 1 with the AI: `improve:<app>:<typeout|plain>:<ax|noax>`: `~improve` ⏎ (⏎ again where it asks), the first
    /// version (chosen) picked with ⏎. How many ⏎ ran `~improve` before the pick: `returnsBeforePick`.
    static func improve(_ parts: [String]) {
        let (app, handling) = kind(parts[1])
        make(app: app, handling: handling, typeOut: parts[2] == "typeout", accessibility: parts[3] == "ax")
        command("improve")
        press("\r", VirtualKey.returnKey)
        if !controller.composer.isLevelTwo { press("\r", VirtualKey.returnKey) }
        say("returnsBeforePick", returns.count)
        say("choosing", pump(30) { controller.composer.phase == .choosing })
        let first = controller.composer.choices.first?.text ?? ""
        say("choices", controller.composer.choices.map(\.text).joined(separator: " | "))
        let before = field.calls.count
        press("\r", VirtualKey.returnKey)
        settle(from: before, expecting: app == weChat && parts[3] != "ax" ? selected + first : first)
    }

    /// Item 3: `learn:<case>`: `~bold` ⏎ on the selection, the field read back as a replace not taken is (0.3 and 1 s
    /// later), then the trigger on a new selection there.
    static func learn(_ way: String) {
        switch way {
        case "wechat-noax": make(app: weChat, handling: .weChat, accessibility: false)
        case "wechat-unmoved":
            make(app: weChat, handling: .weChat)
            follow = .never
        case "wechat-reselect": make(app: weChat, handling: .weChat)
        default:
            let (app, handling) = kind(way)
            make(app: app, handling: handling)
        }
        command("bold")
        let before = field.calls.count
        press("\r", VirtualKey.returnKey)
        let kept = way.hasPrefix("appends-") || way == "wechat-noax" || way == "wechat-unmoved"
        pump(30) { field.marked == nil && field.text == (kept ? selected + wrapped : wrapped) }
        if way.hasPrefix("appends-") { pump(30) { LearnedShared.store.selectionOff(in: field.app) } }
        outlast(2.5)
        report(from: before)
        field.text = "see you tomorow"
        field.selection = NSRange(location: 0, length: 15)
        trigger()
        pump(0.3)
        pump(10) { !controller.composer.selectionPending }
        say("againRead", controller.composer.selection?.text ?? "")
    }

    /// Item 4: `cancel:<what>:<typeout|plain>`: in WeChat with Accessibility, `~bold` ⏎ on the selection, the field
    /// following the Shift+← keys late; while the result waits for the selection, `what` happens.
    static func cancel(_ what: String, typeOut: Bool) {
        make(app: weChat, handling: .weChat, typeOut: typeOut)
        follow = .held
        command("bold")
        let before = field.calls.count
        press("\r", VirtualKey.returnKey, turnsRunLoop: false)
        pumpUntilTheResultWaits()
        say("beforeInterrupt", "\(field.text)|\(RevAField.shown(field.selection))|typing \(controller.isTypingOut)")
        let interrupted = field.calls.count
        switch what {
        case "click":
            // A click at the start of the field: its caret there, the mouse down told as the global monitor tells it.
            field.selection = NSRange(location: 0, length: 0)
            controller.pointerDown()
        case "commit":
            // A click in the app that asks for what is composed (IMK's `commitComposition`), the caret at the start.
            field.selection = NSRange(location: 0, length: 0)
            controller.commitComposition(field)
        case "esc": press("\u{1B}", VirtualKey.escape)
        case "up": press("\u{F700}", VirtualKey.up)
        case "letter": press("a", SelfTest.keyCodes["a"] ?? 0)
        case "focus":
            keysGoElsewhere = true
            controller.deactivateServer(field)
        default:
            say("FAIL", "unknown interruption \(what)")
            exit(2)
        }
        releaseHeldKeys()
        outlastTheWait(for: selected.count)
        say("afterInterrupt", field.calls[interrupted...].joined(separator: " | "))
        report(from: before)
    }

    /// Item 4's `{cursor}`: `cursor:<app>:<typeout|plain>`: `~wrapc` ⏎ on the selection; where the caret is once the
    /// result is in, and whether it was asked to go before the "!" (an empty mark there) after the result went in.
    static func cursor(_ parts: [String]) {
        let (app, handling) = kind(parts[1])
        make(app: app, handling: handling, typeOut: parts[2] == "typeout")
        command("wrapc")
        let before = field.calls.count
        press("\r", VirtualKey.returnKey)
        settle(from: before, expecting: cursorResult)
        let calls = Array(field.calls[before...]), texts = Array(field.texts[before...])
        let lastInsert = calls.indices.last { calls[$0].hasPrefix("insert ") && !texts[$0].isEmpty }
        let moved = lastInsert.map { last in calls.indices.contains { $0 > last && calls[$0].hasPrefix("mark @{13, 0}") } } ?? false
        say("caretMoveAskedAfterResult", moved)
    }

    static func main() {
        let way = arguments.first ?? ""
        let parts = way.components(separatedBy: ":")
        switch parts.first ?? "" {
        case "return" where parts.count == 5: returnKey(parts)
        case "improve" where parts.count == 4: improve(parts)
        case "learn" where parts.count == 2: learn(parts[1])
        case "cancel" where parts.count == 3: cancel(parts[1], typeOut: parts[2] == "typeout")
        case "cursor" where parts.count == 3: cursor(parts)
        case "fix1b" where parts.count == 5: fix1b(parts)
        case "late" where parts.count == 4: late(parts)
        default:
            say("FAIL", "unknown way \(way)")
            exit(2)
        }
        exit(0)
    }
}

MainActor.assumeIsolated { RevA.main() }
exit(0)
"""#
}
