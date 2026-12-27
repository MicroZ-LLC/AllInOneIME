import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMERime
import AppKit
import Carbon
import InputMethodKit
import os

let log = Logger(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "ime")

let sharedConverter = Converter(
    loadUserGuide: { BundledUserGuide.text }, userGuideFile: BundledUserGuide.url,
    questionSessions: ClaudeSessionMac.managers,
    hasAWSProfile: { AWSCredentialResolver.shared.canAuthenticate(profile: $0) })

enum BundledUserGuide {
    static let url = Bundle.main.url(forResource: "user-guide", withExtension: "md")
    static let text = url.flatMap { try? String(contentsOf: $0, encoding: .utf8) }
}

struct MainThreadBox<T>: @unchecked Sendable {
    let value: T
    init(_ value: T) { self.value = value }
}

final class WeakBox<T: AnyObject>: @unchecked Sendable {
    weak var value: T?
    init(_ value: T) { self.value = value }
}

final class Leftovers: @unchecked Sendable {
    var copyText: (String) -> Void = { text in
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

@objc(AllInOneIMEInputController)
final class AllInOneIMEInputController: IMKInputController {
    lazy var session: InputSession = makeSession()
    var composer: Composer { session.composer }
    var services: SessionServices {
        get { session.services }
        set { session.services = newValue }
    }
    var notice: String? {
        get { session.notice }
        set { session.notice = newValue }
    }
    var lastHidden: Int { session.lastHidden }
    var lastShortened: Bool { session.lastShortened }
    var activeApp: String? { session.field.app }
    var appID: String? { (clientOverride ?? client())?.bundleIdentifier() }
    private var receivedKeys = false
    var selectionByAccessibility = true
    var clientOverride: IMKTextInput?
    private var keyComposes = false
    var draftInPanelBeforeKey = false
    var untoldSelection = UntoldSelection()
    var recordApp: (String) -> Void = { app in MainActor.assumeIsolated { RecentApps.record(app) } }
    var openItem: (String) -> Void = { path in
        MainActor.assumeIsolated { ReportPictures.whenTaken { FileOpenPolicy.open(path) } }
    }
    var openAgent: (String) -> Void = { id in MainActor.assumeIsolated { AgentMonitor.shared.open(id) } }
    var openSettings: @MainActor (SettingsPage, SettingsSpot?) -> Void = {
        SettingsWindow.shared.show(page: $0, spot: $1, activating: true)
    }
    var copyWeekStatsImage: (@escaping @MainActor (Bool) -> Void) -> Void = { done in
        MainActor.assumeIsolated { WeekStatsShared.copyImageSoon(then: done) }
    }
    var setCapsLock: @MainActor (Bool) -> Void = { $0 ? CapsLockKey.setLock(true) : CapsLockKey.keepOff() }
    var pageProcess: (String?) -> pid_t? = { app in
        PageContextReader.applies(app: app, enabled: true) ? app.flatMap(PageContextReader.runningPID) : nil
    }
    var readPageContext: @Sendable (pid_t, CGPoint) -> PageContext? = { PageContextReader.read(pid: $0, pointer: $1) }
    private(set) var fieldSession = 0
    static weak var activeController: AllInOneIMEInputController?
    lazy var scriptTasks: ScriptTasks = MainActor.assumeIsolated { ScriptTasks.shared }
    private let leftovers = Leftovers()
    var copyText: (String) -> Void {
        get { leftovers.copyText }
        set { leftovers.copyText = newValue }
    }
    var readClipboard: (() -> ClipboardContent)?
    var peekClipboard: (() -> ClipboardContent)?
    var warmsUpVision = true
    private(set) var appliedLayout: String?
    private var voiceSession: AnyObject?
    var voiceFile: (url: URL, speed: Double)?
    static var microphoneAllowed = true
    var hasMarkedText: Bool { markedRow != nil }
    private var markedRow: MarkedRow?
    private struct MarkedRow {
        let text: String
        let client: IMKTextInput
        let fieldSession: Int
        var takenOut = false
        var caret: (back: Int, after: String?)?
    }
    private var pastedOver: (range: NSRange, text: String, fieldSession: Int)?
    var selectionMarked: (range: NSRange, text: String)?
    var pendingReplace: Task<Void, Never>?
    var afterReplace: [@MainActor (AllInOneIMEInputController) -> Void]?
    private var keepAlive: AllInOneIMEInputController?
    var ghostToken = 0
    var ghostInPanel = false, ghostPanelText = ""
    var passwordField: (@MainActor () -> Bool)?
    var chromiumApp: (String?) -> Bool = { AllInOneIMEInputController.chromiumApps.isChromium($0) }
    var electronApp: (String?) -> Bool = { AllInOneIMEInputController.chromiumApps.isElectron($0) }
    static let chromiumApps = ChromiumApps.Known { id in
        NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.bundleURL
            ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
    }
    var ghostField: NSRect??
    var ghostFieldAsked = 0
    var fieldFrame: (@MainActor () -> NSRect?)?
    var panelAnchor = PanelAnchor.Memory()
    var anchorToken = 0
    var anchorReads = AnchorReads()
    var placements = 0
    var anchorSaid: String?

    static let notFound = NSRange(location: NSNotFound, length: NSNotFound)

    private func makeSession() -> InputSession {
        let box = WeakBox(self)
        var services = MainActor.assumeIsolated { MainThreadBox(SessionServices.mac) }.value
        services.pastesInTerminal = { MainActor.assumeIsolated { box.value?.canPasteInTerminal() ?? false } }
        services.keyTranslator = {
            MainActor.assumeIsolated { box.value?.appliedLayout.flatMap(KeyboardLayout.cached(id:)) ?? KeyboardLayout.current() }
        }
        services.translateChip = { MainActor.assumeIsolated { box.value?.translateChip() } }
        services.autocomplete = MainActor.assumeIsolated { MainThreadBox(AutocompleteSwitch.store) }.value;
        services.keptResults = SharedKeptResults.store
        services.learned = MainActor.assumeIsolated { LearnedShared.store }
        services.suggestions = MainActor.assumeIsolated { MainThreadBox(SuggestionsShared.services(field: box)) }.value
        services.clipboardHistory = MainActor.assumeIsolated { MainThreadBox(ClipboardHistoryShared.services) }.value
        services.appName = { app in MainActor.assumeIsolated { AppNames.name(for: app) } }
        services.page = { app in
            MainActor.assumeIsolated { () -> MainThreadBox<PageSource?> in
                guard let controller = box.value, let pid = controller.pageProcess(app) else { return MainThreadBox(nil) }
                let read = controller.readPageContext
                return MainThreadBox(
                    PageSource(wake: { PageContextReader.wake(pid: pid) }, release: { PageContextReader.release(pid: pid) }) {
                        let mouse = NSEvent.mouseLocation, height = NSScreen.screens.first?.frame.height ?? 0
                        let pointer = CGPoint(x: mouse.x, y: height - mouse.y)
                        return {
                            let context = read(pid, pointer)
                            PageContextReader.release(pid: pid)
                            return context
                        }
                    })
            }.value
        }
        let leftovers = leftovers
        return InputSession(
            services: services,
            deliver: { event in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        if let controller = box.value {
                            controller.received(event)
                        } else {
                            Self.receivedAfterClose(event, copy: leftovers.copyText)
                        }
                    }
                }
            })
    }

    @MainActor
    func received(_ event: SessionEvent) {
        commitRow()
        apply(session.handle(event).outputs, client: nil)
    }

    @MainActor
    func commandsChanged() {
        apply(session.commandsChanged(), client: nil)
    }

    @MainActor
    static func receivedAfterClose(_ event: SessionEvent, copy: (String) -> Void) {
        guard case let .task(_, update) = event else { return }
        switch update {
        case let .saved(outcome):
            let (notice, long, text) = outcome.elsewhere
            if let text { copy(text) }
            if let target = activeController {
                target.showNotice(notice, client: nil, long: long)
            } else {
                showLooseNotice(notice, long: long)
            }
        case let .notice(text):
            activeController?.showNotice(text, client: nil)
        default:
            break
        }
    }

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        IMKRecorder.shared.event("activate", client: sender)
        MainActor.assumeIsolated {
            commitRow()
            appliedLayout = nil
            fieldSession += 1
            Self.activeController = self
            attachKeyGuard()
            let app = (sender as? IMKTextInput)?.bundleIdentifier()
            if let app { recordApp(app); Self.chromiumApps.warm(app) }
            let field = FieldInfo(app: app, terminal: Self.isTerminal(app: app))
            takeFocus(field, client: sender as? IMKTextInput)
            translateModeFollow(services.loadSettings())
            RimeFuzzy.follow(LiveConfig.currentIfValid)
            translateModeActivated(app: app)
            apply(session.tellBuiltinRenames(), client: sender as? IMKTextInput)
            UpdateController.shared.checkIfDue()
            InputSourceStatus.shared.textFieldActivated()
        }
    }

    override func commitComposition(_ sender: Any!) {
        IMKRecorder.shared.event("commitComposition", client: sender)
        MainActor.assumeIsolated { leaveField(.commit, client: sender as? IMKTextInput, insertingRest: true) }
    }

    var typeOutSleep: @Sendable (Double) async -> Void = { try? await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000)) }
    var typeOutRandom: (() -> Double)?
    var typingTask: Task<Void, Never>?
    var typist = TypeOut.Typist([], start: 0)
    var stopsInsertingRest: Bool?
    var keysWhileStopping: [(event: NSEvent, client: IMKTextInput?)] = []
    var typingField: TypingField?
    var typingPastes = false
    var caretAfterTyping: Int?

    var canPasteInTerminal: @MainActor () -> Bool = { TerminalPaste.isAllowed() }
    var pasteInTerminal: @MainActor (String) async -> Bool? = { await TerminalPaste.paste($0) }
    var passPasteKey: @MainActor () -> Void = { TerminalPaste.postControlV() }
    var passCommandV: @MainActor () -> Void = { TerminalPaste.postCommandV() }
    var selectBackwards: (Int) -> Void = { n in MainActor.assumeIsolated { TerminalPaste.post(VirtualKey.left, .maskShift, times: n) } } {
        didSet { keysReachField = { _ in true } }
    }
    var keysReachField: (@MainActor (IMKTextInput) -> Bool)?
    var pasteImage: @MainActor (Data, Bool, pid_t?) async -> Void = { await TerminalPaste.pasteImage($0, controlV: $1, into: $2) }

    static func pastesOnControlV(_ client: IMKTextInput?) -> Bool {
        isTerminal(client) || CodeEditors.contains(client?.bundleIdentifier())
    }

    @MainActor
    func insert(_ text: String, into client: IMKTextInput?, replacing range: NSRange = AllInOneIMEInputController.notFound) {
        commitRow()
        if Composer.actsInTerminal(text), Self.isTerminal(client), canPasteInTerminal() {
            let paste = pasteInTerminal, session = fieldSession
            Task { @MainActor [weak self] in
                guard await paste(text) == false, self?.fieldSession == session else { return }
                client?.insertText(Composer.oneLine(text), replacementRange: Self.notFound)
            }
        } else {
            client?.insertText(text, replacementRange: range)
            insertedDuringKey = true
        }
    }

    private var insertedDuringKey = false

    @MainActor
    private func keepFromTerminal(_ target: IMKTextInput) {
        guard !atTap, Self.isTerminal(target), !hasMarkedText, !insertedDuringKey else { return }
        KeyGuard.shared.markedInstead()
        markRow(" ", replacing: nil, in: target, for: "a key the rows took in a terminal", takenOut: true)
    }

    @MainActor @discardableResult
    func stopTyping(insertingRest: Bool, waiting: Bool = true) -> Bool {
        cancelPendingReplace("typing out stopped")
        guard let task = typingTask else { return true }
        task.cancel()
        let insertingRest = stopsInsertingRest ?? insertingRest
        if let field = typingField {
            guard let rest = typist.stopping(insertingRest: insertingRest, in: field, waiting: waiting) else {
                settleStop(in: field, insertingRest: insertingRest)
                return false
            }
            if waiting { rememberFailure(field.client.bundleIdentifier() ?? "") }
            if !rest.isEmpty { insert(rest, into: field.client, replacing: field.firstRange ?? Self.notFound) }
        }
        log.notice("typing out stopped (\(insertingRest ? "the rest inserted" : "the rest dropped"), privacy: .public)")
        (typingTask, typist, typingField, typingPastes, stopsInsertingRest) = (nil, TypeOut.Typist([], start: 0), nil, false, nil)
        caretAfterTyping = nil
        typeHeldKeys()
        return true
    }

    var isTypingOut: Bool { typingTask != nil }

    override func deactivateServer(_ sender: Any!) {
        IMKRecorder.shared.event("deactivate", client: sender)
        MainActor.assumeIsolated {
            leaveFocus(client: sender as? IMKTextInput)
            fieldSession += 1
            panelAnchor.forget()
            (anchorToken, anchorSaid) = (anchorToken + 1, nil)
            if Self.activeController === self { Self.activeController = nil }
            KeyGuard.shared.detach(self)
            if Self.pointerOwner === self { Self.pointerOwner = nil }
            hideTranslateChip()
        }
        super.deactivateServer(sender)
    }

    override func composedString(_ sender: Any!) -> Any! {
        ""
    }

    override func inputControllerWillClose() {
        MainActor.assumeIsolated {
            commitRow()
            cancelVoiceSession()
            apply(session.handle(.close).outputs, client: nil)
            hidePanelIfOwned()
            fieldSession += 1
            if Self.activeController === self { Self.activeController = nil }
            KeyGuard.shared.detach(self)
        }
        super.inputControllerWillClose()
    }

    override func menu() -> NSMenu! {
        log.notice("input menu requested")
        return MainActor.assumeIsolated { MainThreadBox(addingSuggestions(to: addingAutocomplete(to: addingCode(to: makeMenu())))) }.value
    }

    @MainActor
    func applySettings(app: String? = nil) {
        apply(session.applySettings(app: app), client: nil)
        translateModeFollow(services.loadSettings())
    }

    @MainActor
    func ensureEngine() {
        apply(session.ensureEngine(), client: nil)
    }

    @MainActor
    func setCommands(_ commands: [Command], recheck: Bool = false) {
        apply(session.setCommands(commands, recheck: recheck), client: nil)
    }

    @MainActor
    func perform(_ effects: [Composer.Effect], client: IMKTextInput?) {
        apply(session.apply(effects), client: client)
    }

    @MainActor
    func handleKeyDown(_ event: NSEvent, client: IMKTextInput?) -> Bool {
        if !atTap, TerminalPaste.isOurs(event) { return false }
        if !atTap { handedOver(event) }
        commitRow()
        return answeredOnce(event) { handleNewKeyDown(event, client: client) }
    }

    var atTap = false

    @MainActor
    func handleNewKeyDown(_ event: NSEvent, client: IMKTextInput?) -> Bool {
        if let taken = keyWhileReplacing(event) { return taken }
        translateModeKeyDown()
        if typingTask != nil, let taken = keyWhileTypingOut(event, client: client) { return taken }
        anchorToken += 1
        if !receivedKeys {
            receivedKeys = true
            log.notice("receiving keys (engine ready: \(RimeService.shared.isReady))")
        }
        let target: IMKTextInput? = client ?? clientOverride ?? self.client()
        let key = MacKeyEvents.key(event)
        let context = fieldContext(in: target) { session.fieldWants(for: key, given: $0) }
        if !context.secure, !composer.isComposing { translateModeFollow(services.loadSettings()) }
        if !session.clipboardShown { pastedOver = nil }
        if !context.secure, session.isPasteAnywhere(key) { session.clipboardPanelAllowed = clipboardPanelFits(in: target) }
        let composing = composer.isComposing && !session.keepsDraft
        draftInPanelBeforeKey = composer.draftInPanel && !session.keepsDraft
        let response = withKeptDraftHeld(typing: true) { session.handle(.key(key, context)) }
        if !composing, composer.isComposing { draftStarted() }
        keyComposes = response.handled && (composing || composer.isComposing)
        apply(response.outputs, client: client)
        if !context.secure { warmUpScreenshotReading() }
        return response.handled
    }

    @MainActor
    private func fieldContext(in target: IMKTextInput?, wants: (FieldContext) -> FieldContext.Parts) -> FieldContext {
        fieldReading.context(in: target, wants: wants)
    }

    @MainActor
    var fieldReading: FieldReading {
        FieldReading(
            isTerminal: Self.isTerminal(app:), secureInputActive: services.secureInputActive,
            blocksComposing: SecureInput.blocksComposing, passwordField: { nil },
            selectionMayBeUntold: selectionByAccessibility ? { SelectedText.mayBeUntold(in: $0, chromium: $1) } : nil,
            chromiumApp: { [chromiumApp] in chromiumApp($0) && !Self.chromiumApps.isWebViewHost($0) })
    }

    static func fieldInfo(_ client: IMKTextInput?) -> FieldInfo {
        FieldReading.fieldInfo(client, isTerminal: isTerminal(app:))
    }

    static func range(_ range: NSRange) -> Range<Int>? { FieldReading.range(range) }

    static func beforeCaret(in target: IMKTextInput?) -> FieldContext.BeforeCaret { FieldReading.beforeCaret(in: target) }

    @MainActor
    func applyKeyboardLayout(config: Config? = nil, client: IMKTextInput? = nil) {
        let config = config ?? services.loadSettings()
        let language = composer.inputLanguage
        let id = config.keyboardLayout(for: language.isLatin ? language : .english) ?? Self.systemLayoutID
        guard let id, id != appliedLayout, let target = client ?? clientOverride ?? self.client() else { return }
        target.overrideKeyboard(withKeyboardNamed: id)
        appliedLayout = id
    }

    private static var systemLayoutID: String? {
        TISCopyCurrentASCIICapableKeyboardLayoutInputSource().flatMap { KeyboardLayout(source: $0.takeRetainedValue())?.id }
    }

    static let leftOptionBit = MacKeyEvents.leftOptionBit, rightOptionBit = MacKeyEvents.rightOptionBit

    @MainActor
    func apply(_ outputs: [SessionOutput], client: IMKTextInput?) {
        let keyComposes = self.keyComposes
        self.keyComposes = false
        let target: IMKTextInput? = client ?? clientOverride ?? self.client()
        var check: ReplacementCheck?
        var rowByKey: Bool? = keyComposes ? composingKeyMarks(in: target) : nil
        var keepKey = false
        var tookKey = keyComposes
        insertedDuringKey = false
        var opensHistory = false, panelChanged = false, waits = false
        for output in outputs {
            switch output {
            case .rowByKey:
                tookKey = true
                rowByKey = marksRow(in: target)
                if rowByKey == false {
                    let why =
                        target.map {
                            Self.isTerminal($0)
                                ? "a terminal" : hasMarkedText ? "marked text of ours in the field" : "an app that doesn't give it the key"
                        } ?? "no field"
                    log.notice("a row put in by a key: inserted, as 0.6.7.1 did (\(why, privacy: .public))")
                }
            case .rowsTookKey:
                tookKey = true
                keepKey = marksRow(in: target)
            case let .commit(text):
                waits = commitText(text, marking: rowByKey == true, pastedOver: !panelChanged, in: target) || waits
                rowByKey = nil
            case let .commitAfterKey(text):
                let session = fieldSession
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.fieldSession == session else { return }
                    self.insert(text, into: target)
                }
            case let .checkNextReplace(next):
                check = next
            case let .replace(text, range):
                if let next = check, let range, let target {
                    replaceToken(text, range: range, check: next, marking: rowByKey == true, in: target)
                } else {
                    waits = replaceRange(text, range: range, in: target, duringKey: keyComposes, marking: rowByKey == true)
                }
                (check, rowByKey) = (nil, nil)
            case let .typeOut(text):
                if let target { typeOutResult(text, waits: waits, in: target) }
            case let .moveCaret(back, inserted):
                onceReplaced(waits) { $0.placeCaret(back: back, after: inserted, in: target) }
            case let .panel(model):
                panelChanged = true
                showPanel(model, target)
            case let .notice(text):
                if !showTranslateChip(target), !showGhostAgain(target), let target {
                    let panel = CandidatePanel.shared
                    panel.take(by: self, .session({ [weak self] in self?.received($0) }))
                    show(.notice(text), anchoredIn: target)
                }
            case let .noticeElsewhere(text, long, progress):
                let field = Self.activeController
                if field !== self, let progress { endNotice(progress) }
                if let field { field.showNotice(text, client: nil, long: long) } else { Self.showLooseNotice(text, long: long) }
            case let .open(item):
                openItem(item)
            case let .openAgent(id):
                openAgent(id)
            case let .openSettings(place):
                switch place {
                case .translationLanguages?: openSettings(SettingsSpot.outputLanguages.page, .outputLanguages)
                case .weekStats?: openSettings(.week, nil)
                case nil: SettingsWindow.shared.show(activating: true)
                }
            case let .copy(text):
                copyText(text)
            case let .readClipboard(id):
                if id < 0 { opensHistory = true }
                readClipboardAfterKey(id: id)
            case .keyboardLayout:
                applyKeyboardLayoutAndMenuBarMark(client: target)
            case let .readField(id, focus): readFieldAfterPause(id: id, in: target, focus: focus)
            case let .readPasswordField(focus): readPasswordField(focus: focus, in: target)
            case let .readBeforeRun(id, focus): readBeforeRun(id: id, focus: focus, in: target)
            case let .readCaretOffset(id, focus): readCaretOffset(id: id, focus: focus, in: target)
            case let .readConversation(focus, parts): readConversation(focus: focus, parts: parts, in: target)
            case let .readSelection(id):
                readSelectionAfterKey(id: id, in: target)
            case let .ghost(text): showGhost(text, in: target)
            case let .offer(offer): showOffer(offer, in: target)
            case let .startTimer(.notice(token), seconds):
                let box = WeakBox(self)
                let timer = Timer(timeInterval: seconds, repeats: false) { _ in
                    MainActor.assumeIsolated { box.value?.received(.timer(.notice(token))) }
                }
                RunLoop.main.add(timer, forMode: .default)
            case let .startTimer(id, seconds):
                DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in self?.received(.timer(id)) }
            case let .platform(.startVoice(id, language)):
                startVoice(id: id, language: language)
            case let .platform(.stopVoice(id)):
                stopVoice(id: id)
            case let .platform(.cancelVoice(id)):
                cancelVoiceSession(id: id)
            case .platform(.passPasteKey): passPasteKeyOnceDone(target)
            case let .platform(.pasteImage(id)): pasteKeptImage(id, into: target)
            case let .platform(.reportPicture(step)): reportPicture(step)
            case .platform(.copyWeekStatsImage):
                let asked = fieldSession
                copyWeekStatsImage { [weak self] copied in
                    guard let self, self.fieldSession == asked else { return }
                    self.apply(self.session.weekStatsImageCopied(copied), client: nil)
                }
            case let .platform(.setCapsLock(on)):
                setCapsLock(on)
            }
        }
        if rowByKey == true, !keepKey, let target { markKeyAddingNothing(in: target, composes: keyComposes) }
        if keepKey, let target, case let .selection(range, text)? = markBeforeCaret(in: target, for: "a key the rows took"),
            opensHistory
        {
            pastedOver = (range, text, fieldSession)
        }
        if tookKey, let target { keepFromTerminal(target) }
        keepAlive = session.waitsForPage ? self : nil
        noteUntoldSelection()
        if composer.translateMode != nil { scheduleChipRefresh() }
    }

    @MainActor
    private func replaceToken(_ text: String, range: Range<Int>, check: ReplacementCheck, marking: Bool, in target: IMKTextInput) {
        let what = "a row put in by a key"
        let replaced = check.apply(
            text, range: range,
            read: { target.attributedSubstring(from: NSRange(location: $0.lowerBound, length: $0.count))?.string },
            replace: { text, range in
                let range = NSRange(location: range.lowerBound, length: range.count)
                if marking {
                    markRow(text, replacing: range, in: target, for: what)
                } else {
                    target.insertText(text, replacementRange: range)
                }
            },
            insert: { text in
                if marking, text.utf16.count < 2 {
                    markRow(text, replacing: nil, in: target, for: what)
                } else {
                    insert(text, into: target)
                }
            })
        guard !replaced else { return }
        if marking, check.otherwise.isEmpty { markBeforeCaret(in: target, for: what + ", adding nothing") }
        let instead = check.otherwise.isEmpty ? "nothing" : "its plain insertion"
        log.notice(
            "a row didn't take the token's place: other text in its range now (\(range.count, privacy: .public) UTF-16 units); \(instead, privacy: .public) put in instead"
        )
    }

    @MainActor
    func markRow(_ text: String, replacing range: NSRange?, in client: IMKTextInput, for what: String, takenOut: Bool = false) {
        let length = (text as NSString).length
        client.setMarkedText(text, selectionRange: NSRange(location: length, length: 0), replacementRange: range ?? Self.notFound)
        markedRow = MarkedRow(text: text, client: client, fieldSession: fieldSession, takenOut: takenOut)
        DispatchQueue.main.async { [weak self] in self?.commitRow() }
        let place = range.map { " in place of \($0.length)" } ?? " at the caret"
        log.notice(
            "\(what, privacy: .public): marked until the key is done (\(length, privacy: .public) UTF-16 units\(place, privacy: .public))")
    }

    @MainActor
    func placeCaret(back: Int, after inserted: String?, in target: IMKTextInput?) {
        if isTypingOut {
            caretAfterTyping = back
        } else if markedRow != nil {
            markedRow?.caret = (back, inserted)
        } else {
            moveCaret(back: back, after: inserted, in: target)
        }
    }

    @MainActor
    func commitRow() {
        guard let row = markedRow else { return }
        markedRow = nil
        guard row.fieldSession == fieldSession else { return }
        if row.takenOut {
            row.client.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: Self.notFound)
        } else {
            row.client.insertText(row.text, replacementRange: Self.notFound)
        }
        if let caret = row.caret { moveCaret(back: caret.back, after: caret.after, in: row.client) }
    }

    @MainActor
    private func clipboardPanelFits(in client: IMKTextInput?) -> Bool {
        guard let client, marksRow(in: client) else { return true }
        guard Self.keyMark(in: client) != nil else {
            log.notice(
                "⌃V in a Chromium or Electron app: no clipboard history here (the field tells no caret, or doesn't read back what is there)"
            )
            return false
        }
        return true
    }

    @MainActor
    func takePastedOver(in client: IMKTextInput) -> NSRange? {
        guard let over = pastedOver else { return nil }
        pastedOver = nil
        let caret = client.selectedRange()
        guard over.fieldSession == fieldSession, caret.location == NSMaxRange(over.range), caret.length == 0,
            client.attributedSubstring(from: over.range)?.string == over.text
        else {
            log.notice("a row of clipboard history: the selection its panel opened over changed since; at the caret instead")
            return nil
        }
        return over.range
    }

    @MainActor
    private func startVoice(id: Int, language: Language) {
        guard Features.voiceInput, #available(macOS 26.0, *), VoiceInput.isSupported else {
            received(.voice(.failed(UIText.describe(VoiceError.unsupportedSystem), id: id)))
            return
        }
        if voiceFile == nil {
            guard Self.microphoneAllowed else {
                received(
                    .voice(
                        .failed(
                            tr("（自检）没有音频文件，不使用麦克风", "(self-test) no audio file; the microphone stays off"),
                            id: id)))
                return
            }
            switch VoiceInput.microphoneAccess {
            case .granted:
                break
            case .notDetermined:
                received(
                    .voice(
                        .failed(
                            tr(
                                "请在弹窗里允许使用麦克风，然后再按住 fn 说话",
                                "Allow the microphone in the dialog, then hold fn again"), id: id)))
                Task { _ = await VoiceInput.requestMicrophoneAccess() }
                return
            case .denied:
                received(
                    .voice(
                        .failed(
                            tr(
                                "没有麦克风权限：系统设置 → 隐私与安全性 → 麦克风 → 打开 AllInOneIME",
                                "No microphone access: System Settings → Privacy & Security → Microphone → turn on AllInOneIME"),
                            id: id)))
                return
            }
        }
        if let progress = VoiceInput.downloads[language] {
            received(
                .voice(
                    .failed(
                        String(
                            format: tr(
                                "%@语音模型下载中 %.0f%%，好了会提示",
                                "Downloading the %@ speech model: %.0f%%. You'll be told when it's ready"),
                            UIText.name(language), progress * 100), id: id)))
            return
        }
        cancelVoiceSession()
        let session = DictationSession(
            id: id, language: language, chinese: services.loadSettings().typedChinese,
            onText: { [weak self] text in self?.received(.voice(.text(text, id: id))) },
            onFinish: { [weak self] result in
                self?.voiceDidFinish(result, id: id, language: language)
            })
        voiceSession = session
        log.notice("voice \(id) started (\(language.rawValue, privacy: .public))")
        session.start(source: voiceFile.map { .file($0.url, speed: $0.speed) } ?? .microphone)
    }

    @MainActor
    private func stopVoice(id: Int) {
        guard #available(macOS 26.0, *), let session = voiceSession as? DictationSession, session.id == id else { return }
        session.stop()
        scheduleVoiceFallback(id: id, heard: composer.voice.text, waited: 0)
    }

    @MainActor
    private func scheduleVoiceFallback(id: Int, heard: String, waited: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self, self.composer.voice.id == id else { return }
            let now = self.composer.voice.text
            if now != heard || now.isEmpty, waited < 15 {
                self.scheduleVoiceFallback(id: id, heard: now, waited: waited + 5)
                return
            }
            log.error("voice \(id): no final transcript after \(waited + 5)s")
            self.cancelVoiceSession(id: id)
            self.received(.voice(.finished(now, id: id)))
        }
    }

    @MainActor
    private func cancelVoiceSession(id: Int? = nil) {
        guard #available(macOS 26.0, *), let session = voiceSession as? DictationSession,
            id == nil || session.id == id
        else { return }
        session.cancel()
        voiceSession = nil
    }

    @MainActor
    private func voiceDidFinish(_ result: Result<String, Error>, id: Int, language: Language) {
        if #available(macOS 26.0, *), (voiceSession as? DictationSession)?.id == id { voiceSession = nil }
        switch result {
        case let .success(text):
            log.notice("voice \(id) finished (\(text.count) chars)")
            received(.voice(.finished(text, id: id)))
        case let .failure(VoiceError.modelMissing(missing)):
            let name = UIText.name(missing)
            received(
                .voice(
                    .failed(
                        tr(
                            "首次使用：正在下载\(name)语音模型，好了会提示",
                            "First use: downloading the \(name) speech model. You'll be told when it's ready"),
                        id: id)))
            VoiceInput.startDownload(missing, chinese: services.loadSettings().typedChinese) { [weak self] error in
                self?.showNotice(
                    error.map { tr("语音模型下载失败：", "Speech model download failed: ") + UIText.describe($0) }
                        ?? tr("\(name)语音模型已就绪：按住 fn 说话", "\(name) speech model ready: hold fn to talk"),
                    client: nil)
            }
        case let .failure(error):
            log.error("voice \(id) failed: \(String(describing: error), privacy: .public)")
            received(.voice(.failed(UIText.describe(error), id: id)))
        }
    }

    static func markedLength(_ client: IMKTextInput) -> Int? { FieldReading.markedLength(client) }

    static func isTerminal(_ client: IMKTextInput?) -> Bool {
        isTerminal(app: client?.bundleIdentifier())
    }

    static func isTerminal(app: String?) -> Bool {
        app.map(SecureInput.terminals.contains) ?? false
    }

    @MainActor
    func anchor(_ client: IMKTextInput) -> NSRect {
        (anchorToken, placements) = (anchorToken + 1, placements + 1)
        let placing = placements
        let app = client.bundleIdentifier()
        var (memory, lastByApp) = (panelAnchor, Self.lastAnchorByApp)
        let field = PanelAnchor.Field(client: ObjectIdentifier(self), app: app, session: fieldSession)
        memory.enter(field)
        if clientOverride == nil, !session.secureInputActive(), let app {
            memory.learnWindow { windowFrame(in: app, for: field, client: client) }
        }
        var asked = "Accessibility not asked"
        let placed = FieldAnchor.place(
            in: client, app: app, selection: composer.selection?.range, memory: &memory,
            lastByApp: &lastByApp, screens: NSScreen.screens.map(\.frame),
            pointer: { NSEvent.mouseLocation }
        ) { needsPage in
            let read = accessibilityCaret(in: app, page: needsPage, field: field, client: client)
            asked =
                read == nil
                ? "Accessibility read after the key"
                : read?.timedOut == true
                    ? "Accessibility timed out"
                    : read?.caret == nil ? "Accessibility told no caret" : "Accessibility's caret"
            return read
        }
        let (told, placement) = (placed.told, placed.placement)
        guard placements == placing else { return placement.rect }
        learnWindowTold(into: &memory, field: field, client: client)
        (panelAnchor, Self.lastAnchorByApp[app ?? ""]) = (
            memory,
            placement.source == .field ? placement.rect : Self.lastAnchorByApp[app ?? ""].flatMap { $0 == placed.dropped ? nil : $0 }
        )
        guard placement.reasks else {
            anchorSaid = nil
            log.debug(
                """
                panel anchor trusted: told \(Self.describe(told), privacy: .public), line \(Self.describe(self.toldAnchor(client)), privacy: .public), \
                caret \(Self.describe(FieldAnchor.caretRect(client)), privacy: .public), window \(Self.describe(self.panelAnchor.window), privacy: .public), \
                page \(Self.describe(self.panelAnchor.page), privacy: .public), screen \(Self.describe(NSScreen.screens.first?.frame), privacy: .public)
                """)
            return placement.rect
        }
        let said = "\(Self.describe(told)) \(placement.source.rawValue) \(Self.describe(placement.rect))"
        if said != anchorSaid {
            anchorSaid = said
            log.notice(
                """
                panel anchor not trusted in \(app ?? "", privacy: .private): told \(Self.describe(told), privacy: .public), \
                caret \(Self.describe(FieldAnchor.caretRect(client)), privacy: .public), window \(Self.describe(self.panelAnchor.window), privacy: .public); \
                \(placement.source.rawValue, privacy: .public) used, \(Self.describe(placement.rect), privacy: .public) (\(asked, privacy: .public)), \
                pointer \(Self.describe(NSRect(origin: NSEvent.mouseLocation, size: .zero)), privacy: .public)
                """)
        }
        reaskAnchor(client)
        return placement.rect
    }

    @MainActor
    func showPanel(_ model: PanelModel?, _ client: IMKTextInput?) {
        guard let model, let client, !translateChipListShown else {
            if !showTranslateChip(client), !showGhostAgain(client) { hidePanelIfOwned() }
            return
        }
        let panel = CandidatePanel.shared
        panel.take(
            by: self,
            .session(
                { [weak self] in self?.received($0) }, rows: true,
                chip: { [weak self] part in self?.translateChipClicked(part) }))
        show(model, anchoredIn: client)
        hideGhostBehindRows()
    }

    @MainActor
    func showPanel(_ client: IMKTextInput?) {
        showPanel(composer.wantsPanel ? session.panelModel() : nil, client)
    }

    @MainActor
    func showNotice(_ text: String, client: IMKTextInput?, long: Bool = false, lasting: TimeInterval? = nil) {
        apply(session.showNotice(text, long: long, lasting: lasting), client: client)
    }

    @MainActor
    func endNotice(_ text: String) {
        apply(session.endNotice(text), client: nil)
    }

    @MainActor
    func panelModel() -> PanelModel { session.panelModel() }

    static var progressNoticeLimit: TimeInterval {
        get { InputSession.progressNoticeLimit }
        set { InputSession.progressNoticeLimit = newValue }
    }

    static func errorKind(_ error: Error) -> String { SessionServices.macErrorKind(error) ?? InputSession.errorKind(error) }

    private static let looseNoticeOwner = NSObject()

    @MainActor
    static func showLooseNotice(_ text: String, long: Bool) {
        let panel = CandidatePanel.shared
        panel.take(by: looseNoticeOwner, .none)
        panel.show(.notice(text), anchor: .zero)
        DispatchQueue.main.asyncAfter(deadline: .now() + SessionText.noticeDuration(text, long: long)) {
            if panel.owner === looseNoticeOwner { panel.hide() }
        }
    }
}
