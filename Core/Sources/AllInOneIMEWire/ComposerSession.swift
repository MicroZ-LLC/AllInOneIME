import AllInOneIMECore
import Foundation

/// What the engine does for a session that the wire doesn't carry (§6 "What the engine does itself"): the engine's
/// equivalent of the Mac input controller's `perform`. Called on the session's connection queue; what it starts that
/// answers later (level two's stream, a search) comes back through `ComposerSession.feed`.
public protocol WireHost: AnyObject, Sendable {
    /// An effect the adapter doesn't map to outputs: level two's requests (`startConversion` …), `cancelConversion`,
    /// notices, opening things, the clipboard, voice …
    func perform(_ effect: Composer.Effect, in session: ComposerSession)
    /// The engine's own panel for `session`: shown (or drawn again, from `session.composer`), or hidden.
    func panel(shown: Bool, in session: ComposerSession)
    /// A caret report (`session.caret`): where the panel goes.
    func caretMoved(in session: ComposerSession)
    /// Whether the client's process owns the foreground window now: what a privileged effect from a key needs (§8).
    func ownsForeground(_ peer: WirePeer) -> Bool
    /// The session is gone (closed, or its connection): stop what runs for it.
    func sessionClosed(_ session: ComposerSession)
    /// The session took the focus (not a `focus` re-sent while it has it): the Mac's `activateServer`, where the shell
    /// applies its settings to the Composer (and gives it its level-one engine once that is ready).
    func sessionFocused(_ session: ComposerSession)
    /// The session's field changed while it has the focus (a `focus` with a new field: a password field in the same
    /// document): what the shell keeps by the field (the Windows engine: whether librime learns).
    func fieldChanged(in session: ComposerSession)
}

extension WireHost {
    public func caretMoved(in session: ComposerSession) {}
    public func ownsForeground(_ peer: WirePeer) -> Bool { true }
    public func sessionClosed(_ session: ComposerSession) {}
    public func sessionFocused(_ session: ComposerSession) {}
    public func fieldChanged(in session: ComposerSession) {}
}

/// Who is at the other end of a connection (§2.1, §8), as the transport found out on connect.
public struct WirePeer: Equatable, Sendable {
    public enum Integrity: Int, Comparable, Sendable {
        case untrusted, low, medium, high, system
        public static func < (a: Integrity, b: Integrity) -> Bool { a.rawValue < b.rawValue }
    }

    /// The client's process (`GetNamedPipeClientProcessId`); nil where there is none (Android, tests).
    public var pid: UInt32?
    /// Its executable's name, worked out by the engine: overrides the client's `field.process`.
    public var process: String?
    /// "win:<exe>" or "win:<AUMID>", worked out by the engine: overrides the client's `field.app`.
    public var app: String?
    /// What the transport found (the pipe: the client's token). Untrusted unless it says otherwise: a transport that
    /// doesn't check gives no client the settings (§12) or what runs and sends (§8).
    public var integrity: Integrity
    public var appContainer: Bool

    public init(pid: UInt32? = nil, process: String? = nil, app: String? = nil, integrity: Integrity = .untrusted,
                appContainer: Bool = false) {
        self.pid = pid
        self.process = process
        self.app = app
        self.integrity = integrity
        self.appContainer = appContainer
    }

    /// Medium integrity or higher, outside an AppContainer (§8). An untrusted session only types and rewrites.
    public var trusted: Bool { integrity >= .medium && !appContainer }
}

/// One text field's session, run by the core's `Composer`: the adapter until `InputSession` (plan step 8) exists (§11).
/// It builds the Composer's key events from `WindowsKeyCodes`, feeds it the field's context, does the Mac input
/// controller's checks before a key, and maps the Composer's effects to outputs: the commits to `commit`, the panel to the
/// engine's own and to `panel` when that changes; the rest goes to the `WireHost`. What is being typed is never sent as a
/// `composition`: the panel's input line shows it, as on every platform (`InputSession+Preedit.swift`), so the panel is
/// up while there is any.
///
/// Only used on its connection's queue.
public final class ComposerSession: @unchecked Sendable {
    public let sid: UInt32
    public let peer: WirePeer
    public let composer: Composer
    /// The field, with the engine's own `app` and `process` where it knows them.
    public private(set) var field: WireField
    /// The latest `focus` serial.
    public private(set) var focusSerial: UInt32 = 0
    public private(set) var isFocused = false
    /// The document as the last key or `applied` told it.
    public private(set) var context: WireContext?
    /// The latest caret report: `[x, y, width, height]` in physical screen pixels, and whether it is the caret's own.
    public private(set) var caret: (rect: [Int], hwnd: UInt64?, exact: Bool)?
    /// The client asked for the `allowForeground` op (`hello.capabilities`).
    public let allowsForeground: Bool

    let host: WireHost
    /// Runs work on the connection's queue, later.
    let enqueue: @Sendable (@escaping @Sendable () -> Void) -> Void
    /// Sends outputs to the client on the session's own (`apply`): set by the server.
    var pushOutputs: ([Output]) -> Void = { _ in }
    /// Logs, sizes and kinds only (never text).
    let log: @Sendable (String) -> Void

    /// The client's panel state, as we last told it.
    private var panelShown = false
    private var secureNoticeShown = false
    private var alive = true
    /// Whether the client's process owned the foreground when the key being handled arrived (asked once, when needed).
    private var keyInForeground: Bool?

    public init(sid: UInt32, field: WireField, peer: WirePeer, composer: Composer, host: WireHost, allowsForeground: Bool,
                enqueue: @escaping @Sendable (@escaping @Sendable () -> Void) -> Void,
                log: @escaping @Sendable (String) -> Void = { _ in }) {
        self.sid = sid
        self.peer = peer
        self.composer = composer
        self.host = host
        self.allowsForeground = allowsForeground
        self.enqueue = enqueue
        self.log = log
        self.field = field
        composer.modifierRoles = .windows
        // Never where the field's text stays here (a terminal, a password manager: `textStaysHere`), as on the Mac.
        composer.readSelection = { [unowned self] in
            guard !self.textStaysHere, let context = self.context, !context.selText.isEmpty else { return nil }
            return Composer.Selection(text: context.selText, range: context.selection)
        }
        // `before` ends at the selection's start: with text selected nothing is before the caret, as on the Mac, so the
        // magic key opens the command on the selection whatever is before it.
        composer.characterBeforeCaret = { [weak self] in
            guard let context = self?.context, context.selText.isEmpty else { return nil }
            return context.before.last
        }
        composer.secureInputActive = { [unowned self] in self.field.secure }
        applyIdentity()
    }

    // MARK: - Focus

    /// `focus`: the session takes the focus (or keeps it, with a new field).
    func focus(serial: UInt32, field newField: WireField?) -> [Output] {
        var outputs: [Output] = []
        if let newField {
            let wasSecure = field.secure
            field = newField
            applyIdentity()
            // A field that turned into a password field: what is pending goes in as typed (a command goes), as the Mac does.
            if newField.secure, !wasSecure, isFocused, composer.isComposing { outputs = map(composer.passwordFieldTakesOver(), from: .async) }
            if isFocused { host.fieldChanged(in: self) }
        }
        focusSerial = serial
        if !isFocused {
            isFocused = true
            secureNoticeShown = false
            context = nil
            host.sessionFocused(self)
        }
        return outputs
    }

    /// `blur` (§4): the Composer's policy, `leaveField`: pinyin not yet confirmed goes, a command not run yet goes, the rest
    /// of what is pending goes in, running requests stop.
    func blur() -> [Output] {
        guard isFocused else { return [] }
        let outputs = map(composer.leaveField(), from: .async) + hidePanel()
        isFocused = false
        return outputs
    }

    /// `close`, or the connection gone: nothing more goes in, and whatever runs stops (§4 "Disconnects").
    func close() {
        guard alive else { return }
        for effect in composer.appTookMarkedText() {
            switch effect {
            case .hidePanel: host.panel(shown: false, in: self)
            default: host.perform(effect, in: self)
            }
        }
        alive = false
        isFocused = false
        host.sessionClosed(self)
    }

    /// `endComposition` (§5.5): the app ended our composition ("terminated": as the Mac's commit, `leaveField`: pinyin not
    /// yet confirmed and a command not run yet go, the rest of what is pending goes in), or the client gave up on a key
    /// ("timeout"). After a timeout the app has had the key: the draft starts over and the panel goes.
    func endComposition(reason: String) -> [Output] {
        guard reason == "timeout" else { return map(composer.leaveField(), from: .async) + hidePanel() }
        return map(composer.appTookMarkedText(), from: .async) + hidePanel()
    }

    /// `applied`'s document.
    func applied(context: WireContext?) {
        if let context { self.context = context }
    }

    /// A caret report. The client reports only while the panel is shown (§6), so the caret is forgotten when it hides:
    /// a panel shown later waits for the report that follows, rather than going where the last one was.
    func caretReported(rect: [Int], hwnd: UInt64?, exact: Bool) {
        caret = (rect, hwnd, exact)
        host.caretMoved(in: self)
    }

    // MARK: - Keys

    /// A key-down (§5): whether it was handled, and the outputs (applied whether or not it was).
    func keyDown(_ frame: KeyFrame) -> (handled: Bool, outputs: [Output]) {
        if let context = frame.ctx { self.context = context }
        keyInForeground = nil
        defer { keyInForeground = nil }
        guard let key = Self.read(frame.key) else { return (false, []) }  // a fake Shift: no key was pressed
        if case .modifier = key.key {
            // Held down, a modifier repeats its key-down: no change.
            if frame.key.isRepeat { return (false, []) }
            return (false, flagsChanged(key, t: frame.t))
        }
        var gate: [Output] = []
        // Password fields: never compose; anything typed already goes in as typed, a command never. (The DLL sends no keys from them.)
        if field.secure {
            if composer.isComposing { gate = map(composer.passwordFieldTakesOver(), from: .key) }
            if !secureNoticeShown, !key.text.isEmpty {
                secureNoticeShown = true
                host.perform(.notice(Self.secureNotice), in: self)
            }
            return (false, gate)
        }
        secureNoticeShown = false
        // The selection a command is written on changed (a click, the app's own keys): the command is given up.
        if let written = composer.selection?.range, let now = frame.ctx?.selection, now != written {
            log("session \(sid): the selection moved under a command: given up")
            gate += map(composer.selectionMoved(), from: .key)
        }
        let event = key.event(modifiers: key.modifiers.subtracting(.sides))
        let response = composer.handleKeyDown(event)
        return (response.handled, gate + map(response.effects, from: .key))
    }

    /// A key-up (§5.2): a modifier's is a modifier change; others (sent with the `keyUps` capability only) do nothing.
    func keyUp(_ frame: KeyFrame) -> (handled: Bool, outputs: [Output]) {
        if let context = frame.ctx { self.context = context }
        guard let key = Self.read(frame.key), case .modifier = key.key, !field.secure else { return (false, []) }
        return (false, flagsChanged(key, t: frame.t))
    }

    private func flagsChanged(_ key: ReadKey, t: UInt64) -> [Output] {
        guard !field.secure else { return [] }
        return map(composer.handleFlagsChanged(key: key.key, modifiers: key.modifiers, timestamp: Double(t) / 1000), from: .key)
    }

    // MARK: - From the engine's side

    /// Where effects come from: a key (privileged ones need the client in the foreground), a click in the engine's
    /// own panel (the user's act there), or later work (a stream, a search).
    public enum Origin: Sendable { case key, click, async }

    /// Runs `body` with the Composer on the connection's queue, later, and sends the outputs of the effects it returns
    /// to the client (`apply`), if the session still has the focus: level two's results, a click in the panel.
    public func feed(from origin: Origin = .async, _ body: @escaping @Sendable (Composer) -> [Composer.Effect]) {
        enqueue { [self] in
            guard alive else { return }
            run(from: origin, body)
        }
    }

    /// `feed`, now: on the connection's queue already.
    func run(from origin: Origin, _ body: (Composer) -> [Composer.Effect]) {
        let outputs = map(body(composer), from: origin)
        guard !outputs.isEmpty else { return }
        guard isFocused else {
            log("session \(sid): \(outputs.count) outputs for a field no longer focused: dropped")
            return
        }
        pushOutputs(outputs)
    }

    /// A row clicked in the engine's panel, by its `PanelModel.Row.choice` (`Composer.pickClicked`).
    public func choose(row: Int) {
        feed(from: .click) { $0.pickClicked(row) }
    }

    // MARK: - Effects → outputs

    func map(_ effects: [Composer.Effect], from origin: Origin) -> [Output] {
        var outputs: [Output] = []
        for effect in effects {
            switch effect {
            case .updateMarkedText:
                // Nothing goes in as a composition: the panel's input line shows what is typed, unless the panel follows.
                if !effects.contains(.showPanel), !effects.contains(.hidePanel) { outputs += panel(shown: composer.wantsPanel || composing) }
            case let .commit(text), let .replaceSelection(text, _):
                outputs.append(.commit(text: text))
            case let .commitAfterKey(text):
                outputs.append(.commit(text: text, afterKey: true))
            case let .typeOut(text):
                // Typed out step by step (`apply` pushes, each after the last `applied`) comes later: in one go now.
                outputs.append(.commit(text: text))
            case .showPanel:
                outputs += panel(shown: true)
            case .hidePanel:
                outputs += panel(shown: composing)  // the input line stays while something is typed
            default:
                if let refusal = refusal(of: effect, from: origin) {
                    outputs += refuse(effect, refusal, from: origin)
                } else {
                    if allowsForeground, Self.takesForeground(effect), !outputs.contains(.allowForeground) {
                        outputs.append(.allowForeground)
                    }
                    host.perform(effect, in: self)
                }
            }
        }
        return outputs
    }

    /// `panel` hidden, if the client still has it shown.
    private func hidePanel() -> [Output] {
        guard panelShown else { return [] }
        panelShown = false
        caret = nil
        host.panel(shown: false, in: self)
        return [.panel(shown: false)]
    }

    /// The engine's panel shown (drawn again) or hidden, and `panel` when that changes.
    private func panel(shown: Bool) -> [Output] {
        host.panel(shown: shown, in: self)
        guard shown != panelShown else { return [] }
        panelShown = shown
        if !shown { caret = nil }
        return [.panel(shown: shown)]
    }

    /// Something is being typed: the panel's input line shows it (`SessionText.panelInput`).
    private var composing: Bool { SessionText.panelInput(composer) != nil }

    // MARK: - Trust (§8)

    /// Why `effect` isn't done, if it isn't: an untrusted client gets no privileged effect, one from a key needs the
    /// client in the foreground, and a delayed window read (`.readFrontContext` after a typing pause) checks foreground
    /// ownership again right before it runs.
    private func refusal(of effect: Composer.Effect, from origin: Origin) -> String? {
        guard Self.isPrivileged(effect) else { return nil }
        if !peer.trusted { return Self.untrustedNotice }
        if origin == .key {
            if keyInForeground == nil { keyInForeground = host.ownsForeground(peer) }
            if keyInForeground == false { return Self.backgroundNotice }
        } else if case .readFrontContext = effect, !host.ownsForeground(peer) {
            return Self.backgroundNotice
        }
        return nil
    }

    private func refuse(_ effect: Composer.Effect, _ notice: String, from origin: Origin) -> [Output] {
        log("session \(sid): refused \(Self.kind(of: effect)) (\(peer.trusted ? "not in the foreground" : "untrusted client"))")
        host.perform(.notice(notice), in: self)
        switch effect {
        case let .startCommand(_, _, id), let .search(_, id), let .listAgents(id), let .previewReminder(_, id),
             let .startRun(_, _, id), let .startScript(_, _, _, id, _), let .reask(_, _, id), let .startPlan(_, _, id),
             let .startRefine(_, id):
            return map(composer.fail(notice, id: id), from: origin)
        case let .readClipboard(id):
            return map(composer.pasted(nil, id: id), from: origin)
        case let .readFrontContext(id):
            return map(composer.frontContextFailed(notice, id: id), from: origin)
        case let .recognizeText(_, id):
            return map(composer.recognitionFailed(notice, id: id), from: origin)
        case let .startVoice(id, _):
            return map(composer.voiceFailed(notice, id: id), from: origin)
        default:
            return []
        }
    }

    /// Effects that run, open, search files, read the clipboard, window context or history, send, record or keep (§8):
    /// an untrusted client gets none. Typing, and AI rewriting and translating its own text, are the rest. Exhaustive
    /// so every new effect is classified on purpose.
    static func isPrivileged(_ effect: Composer.Effect) -> Bool {
        switch effect {
        case let .startRefine(refinement, _):
            return isConversationRound(refinement)
        case .startCommand, .search, .open, .openLink, .runInTerminal, .continueInClaudeCode, .continueInAgent, .continueInCodex,
             .continueClaudeSession, .launchInTerminal, .startBackgroundAgent, .listAgents, .openSettings, .openSettingsAt, .saveNote,
             .previewReminder, .addReminder, .startRun, .startScript, .startBackgroundScript, .sendMessage,
             .rememberQuestion, .reask, .startPlan, .copy, .copyWeekStatsImage, .readClipboard, .readFrontContext,
             .recognizeText, .startVoice, .armVoice, .report:
            return true
        case .updateMarkedText, .commit, .commitAfterKey, .replaceSelection, .typeOut, .startConversion,
             .detachScript, .refreshList, .commandUsed, .candidateRemoved, .frontPause, .cancelConversion, .showPanel,
             .hidePanel, .notice, .inputLanguageChanged, .stopVoice, .cancelVoice, .startTranslateMode, .moveCaret:
            return false
        }
    }

    /// Whether `refinement` is a conversation's next round, as the converter runs it (`Converter.runCommand`): an AI
    /// command's (a preset's, the `writing` request's too) or `@question`'s. Since 0.7.8 it goes where `@question` goes
    /// (the CLI's session, with the web and its MCP servers), so it is privileged as `@question` is (`startCommand`);
    /// a command's refine (`@reply`'s) stays the client's own text rewritten.
    static func isConversationRound(_ refinement: Refinement) -> Bool {
        switch refinement.request {
        case .writing: return true
        case let .command(command, _): return command == .question || command.isAICommand
        }
    }

    /// Effects after which the engine's window or another program comes to the front (§6 `allowForeground`).
    static func takesForeground(_ effect: Composer.Effect) -> Bool {
        switch effect {
        case .open, .openLink, .runInTerminal, .continueInClaudeCode, .continueInAgent, .continueInCodex, .continueClaudeSession,
             .launchInTerminal, .openSettings, .openSettingsAt:
            return true
        default:
            return false
        }
    }

    /// An effect's name, for logs (never its text).
    public static func kind(of effect: Composer.Effect) -> String {
        String(String(describing: effect).prefix { $0 != "(" })
    }

    static let secureNotice = "Secure input: the input method is paused, keys go straight in"
    static let untrustedNotice = "Not available in this app (it runs sandboxed)"
    static let backgroundNotice = "Not run: the app isn't in the foreground"

    // MARK: - Fields

    /// The engine's own app identity over the client's (§4), and what the field's app is (a terminal).
    private func applyIdentity() {
        if let app = peer.app { field.app = app }
        if let process = peer.process { field.process = process }
        let terminal = Self.isTerminal(field.process)
        // Terminals send what is inserted during a key in its place, and paste on Ctrl+V themselves.
        composer.appTakesKeysAfterInsert = !terminal
        composer.pastesIntoDraft = !terminal
    }

    /// Windows' terminals (and their hosts), by executable name.
    static let terminals: Set<String> = [
        "windowsterminal.exe", "wt.exe", "openconsole.exe", "conhost.exe", "cmd.exe", "powershell.exe", "pwsh.exe",
        "mintty.exe", "alacritty.exe", "wezterm-gui.exe", "putty.exe", "kitty.exe", "tabby.exe", "hyper.exe",
        "conemu.exe", "conemu64.exe", "windterm.exe", "mobaxterm.exe", "warp.exe",
    ]

    public static func isTerminal(_ process: String) -> Bool { terminals.contains(process.lowercased()) }

    /// Whether the field's text stays on this device (`FieldInfo.textStaysHere`, the Mac's one check): a terminal, or a
    /// password manager by its program ("win:1password.exe"; `field.app` may be a packaged app's AUMID). A command never
    /// starts on its selection there; what is typed after it is sent as usual.
    public var textStaysHere: Bool {
        FieldInfo(app: field.app, terminal: Self.isTerminal(field.process)).textStaysHere
            || PasswordManagers.contains("win:" + field.process)
    }

    // MARK: - Reading a key

    /// A key as the Composer takes it: its `Key` and usage, worked out from the raw codes (`WindowsKeyCodes`) when the
    /// client sent them, and the modifiers normalized (§5.1).
    struct ReadKey {
        var key: Key
        var usage: UInt16
        var text: String
        var textIgnoringModifiers: String
        var modifiers: Modifiers
        var isRepeat: Bool
        var isDeadKey: Bool

        func event(modifiers: Modifiers) -> KeyEvent {
            var event = KeyEvent(key: key, usage: usage, characters: text, charactersIgnoringModifiers: textIgnoringModifiers,
                                 modifiers: modifiers, isRepeat: isRepeat)
            event.isDeadKey = isDeadKey
            return event
        }
    }

    /// Nil for a fake Shift (`WindowsKeyCodes.isFakeShift`): Windows' own, around a keypad key.
    static func read(_ wire: WireKey) -> ReadKey? {
        var modifiers = wire.modifiers
        let key: Key, usage: UInt16
        if let vk = wire.vk {
            let scan = UInt8(truncatingIfNeeded: wire.scan ?? 0)
            if [0x10, 0xA0, 0xA1].contains(vk), WindowsKeyCodes.isFakeShift(scanCode: scan, extended: wire.extended) { return nil }
            usage = wire.scan == nil ? 0 : WindowsKeyCodes.usage(scanCode: scan, extended: wire.extended)
            key = WindowsKeyCodes.key(virtualKey: vk, usage: usage)
            modifiers = WindowsKeyCodes.markingAltGraph(modifiers, rightAltDown: modifiers.contains(.rightOption))
        } else {
            usage = wire.usage ?? 0
            key = wire.key ?? .other
        }
        return ReadKey(key: key, usage: usage, text: wire.text, textIgnoringModifiers: wire.textIgnoringModifiers ?? wire.text,
                       modifiers: modifiers, isRepeat: wire.isRepeat, isDeadKey: wire.isDeadKey)
    }
}
