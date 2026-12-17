import AllInOneIMEMac
import AppKit
import ApplicationServices
import os

/// Keys a panel of ours takes are kept from every app (0.6.8.1, the owner: "所有 app 都应该进行拦截，输入优先级最高"). An
/// input method is handed a key through the app, and only tells it whether it took it: AppKit's and WebKit's fields
/// honor that, but Chromium's pages, terminals and other toolkits act on a key the input method took unless marked text
/// is in the field during it. While nothing is marked, suggestion rows and clipboard history's panel take keys (↓ ↑ →
/// Esc ⏎ Tab, ⌃V opening the panel), so those keys went to Slack's page and to the shell.
///
/// So the keys are taken before any app sees them: a session event tap (`CGEvent.tapCreate`), on while this input
/// method is the one in use (`AllInOneIMEInputController.activeController`), hands each key down to the input
/// controller itself (`keyAtTap`) while a panel or its field's autocomplete suggestion (Esc, Tab) shows with nothing
/// marked, and ⌃V always; the key goes no further when the controller took it (and its key up neither), and on as usual
/// when it didn't (the controller answers the same key handed over again by the app as it did here: `KeyEchoes`). Every
/// app, whatever it's built with, the same.
///
/// The tap runs on a thread of its own (0.7.8, the owner's decision after the input method froze a Mac: on the main run
/// loop, every key of every app waited on this process's main thread). Its callback answers each key at once from what
/// the main thread publishes (`KeyTapState`: whether something of ours that takes keys shows, the keys taken), and hands
/// the main thread only a key that something may want, and ⌃V, waiting at most `askLimit` for its answer
/// (`MainQueueAsk`). The tap keeps the key that timed out (its handler may have started), then only ⌃V, ⌘V while
/// something wants keys, and plain panel keys until the main thread catches up: a ⌘V kept then is handed to it once it
/// does (`answerLater`), and goes on to the app while only an autocomplete suggestion shows. What a key's handler sets
/// off is for the field the key was pressed in (`field`), though it may run on into another.
///
/// The tap is on only while this input method is in use (a field of its own attached): with another input method no key
/// of any app waits on this process.
///
/// The tap needs the Accessibility permission (as terminal paste does). Without it there is none, and what keeps the
/// keys is the marked text of 0.6.7.3 and 0.6.8.1 (Chromium and Electron apps: `ChromiumApps`; terminals:
/// `keepFromTerminal`). Keys we post ourselves (marked: `TerminalPaste.passesTap`) pass untouched.
@MainActor
final class KeyGuard {
    static let shared = KeyGuard()
    private let log = Logger(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "KeyGuard")

    /// How long the tap's thread waits for the main thread to answer a key: well under the time macOS
    /// gives a tap's callback before it turns the tap off, well over what a key takes the main thread when it isn't
    /// held up.
    nonisolated static let askLimit: TimeInterval = 0.5

    private var tap: CFMachPort?
    /// Asked for each key down: nil, not one for the input method now (it goes on untouched); true, the input method took
    /// it (it goes no further); false, the input method had it and left it to the app.
    private var handler: ((CGEvent) -> Bool?)?
    /// Whether something of `owner`'s that takes keys at the tap shows now (`KeyTapState.wantsKeys`).
    private var wantsKeys: (() -> Bool)?
    private var saidUntrusted = false
    private weak var owner: AnyObject?
    /// AppKit can run the loop again while ordering a window in, before isVisible changes.
    private var presenting = false
    /// Tells the tap's thread what shows each time the main run loop has done a round of work (`publish`).
    private var publisher: CFRunLoopObserver?
    /// While a key the tap handed over is answered (`answer`): the generation of the field it was pressed in.
    private var answering: UInt64?

    /// Off for the self-test: its controller drives fake fields, and the user's real keys meanwhile are no keys for it.
    var disabled = false

    /// `owner`'s handler, from its field's activation: the tap made first if it isn't yet and Accessibility allows it.
    /// `wantsKeys`: whether a key down may be `handler`'s now (asked on the main thread as it goes idle).
    func attach(_ owner: AnyObject, wantsKeys: @escaping () -> Bool, handler: @escaping (CGEvent) -> Bool?) {
        guard !disabled else { return }
        self.owner = owner
        self.handler = handler
        self.wantsKeys = wantsKeys
        CandidatePanel.publishKeys = { preparing in
            KeyGuard.shared.presenting = preparing
            KeyGuard.shared.publish()
        }
        let wanted = presenting || wantsKeys()
        keyTap.state.withLock { $0.attach(wantsKeys: wanted) }
        publish()
        if tap != nil { keyTap.enable() } else { makeTap() }
    }

    /// Whether `owner`'s handler is the one asked (a field typed in without an activation of its own first: the input
    /// method started again while the field had the focus, after an update).
    func isAttached(_ owner: AnyObject) -> Bool { disabled || self.owner === owner }

    /// `owner`'s handler gone (its field deactivated); another's, set since, stays.
    func detach(_ owner: AnyObject) {
        guard self.owner === owner else { return }
        self.owner = nil
        handler = nil
        wantsKeys = nil
        keyTap.state.withLock { $0.detach() }
        // Off while another input method (or none) is in use: no key of any app waits on this process then.
        if tap != nil { keyTap.enable() }
    }

    /// The field what a key does is for (`KeyTapState.generation`; nil, none): while a key the tap handed over is
    /// answered, the one it was pressed in, though its handler may run on past the tap's wait into another (a stall,
    /// then ⌘Tab); else the one attached now. Kept by what the key does after it's done (`isField`).
    var field: UInt64? { answering ?? keyTap.state.withLock { $0.attached ? $0.generation : nil } }

    /// Whether `field` (`field` as a key set something off) is still the field attached; the self-test's always is.
    func isField(_ field: UInt64?) -> Bool {
        disabled || field != nil && field == keyTap.state.withLock { $0.attached ? $0.generation : nil }
    }

    /// Publish before ordering a window in: the next key may arrive while AppKit is still showing it.
    private func publish() {
        let wanted = handler != nil && (presenting || wantsKeys?() == true)
        let suggestionOnly = wanted && !presenting && suggestionAlone
        keyTap.state.withLock { if $0.attached { ($0.wantsKeys, $0.suggestionOnly) = (wanted, suggestionOnly) } }
    }

    /// Only the field's autocomplete suggestion shows: no panel, no command not run yet (they may take ⌘V).
    private var suggestionAlone: Bool {
        GhostOverlay.shared.isVisible && !CandidatePanel.shared.isShowing
            && (owner as? AllInOneIMEInputController)?.composer.isCommandDraft == false
    }

    /// The main thread's answer to a key down the tap's thread asked about: whether the input method took it. What shows
    /// after it is told the tap's thread before its next key (⌃V opened clipboard history: the ↓ after it is the panel's).
    fileprivate func answer(_ event: CGEvent, generation: UInt64) -> Bool {
        guard owner != nil, keyTap.state.withLock({ $0.attached && $0.generation == generation }) else { return true }
        let outer = answering
        answering = generation
        defer {
            answering = outer
            publish()
        }
        return handler?(event) == true
    }

    private func makeTap() {
        guard AXIsProcessTrusted() else {
            if !saidUntrusted {
                saidUntrusted = true
                log.notice("the key tap is off: Accessibility isn't allowed (keys a panel takes are kept from apps by marked text)")
            }
            return
        }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue) | CGEventMask(1 << CGEventType.keyUp.rawValue)
        guard let made = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: mask, callback: keyGuardCallback, userInfo: nil) else {
            log.error("the key tap couldn't be made: keys a panel takes are kept from apps by marked text only")
            return
        }
        tap = made
        keyTap.port = made
        keyTap.start(CFMachPortCreateRunLoopSource(nil, made, 0))  // on there, as it starts
        publishEachRound()
        log.notice("the key tap is on, on a thread of its own: keys a panel takes are kept from every app")
    }

    /// `publish` each time the main run loop has done a round of work (a key handed over by an app, a panel shown or
    /// hidden by a timer or an answer that came), before it waits or starts the next: an observer of this run loop (made
    /// on the main thread), not the tap's source.
    private func publishEachRound() {
        let activities = CFRunLoopActivity([.beforeTimers, .beforeWaiting]).rawValue
        let observer = CFRunLoopObserverCreateWithHandler(nil, activities, true, 0) { _, _ in
            MainActor.assumeIsolated { KeyGuard.shared.publish() }
        }
        CFRunLoopAddObserver(CFRunLoopGetCurrent(), observer, .commonModes)
        publisher = observer
    }

    /// Marked text had to keep a key from an app (a Chromium page, a terminal): the tap isn't on. Made now where
    /// Accessibility allows it (macOS may tell a process just started that it isn't allowed yet: the tap is tried again
    /// here, for the next key); else Accessibility asked for once, ever (macOS shows its own prompt then).
    func markedInstead() {
        guard !disabled, tap == nil, handler != nil else { return }
        if AXIsProcessTrusted() { makeTap(); return }
        let key = "keyGuardAskedForAccessibility"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        log.notice("Accessibility asked for, once: keys a panel takes are kept from apps by marked text until it's allowed")
    }
}

/// Retain the event for the main thread even if its handler outlives the tap's wait.
private final class TapEvent: @unchecked Sendable {
    let event: CGEvent
    init(_ event: CGEvent) { self.event = event }
}

/// The tap's side: its thread, and what the main thread publishes for it (`KeyTapState`).
private final class KeyTap: @unchecked Sendable {  // `port` is set once, on the main thread, before the thread starts
    let state = OSAllocatedUnfairLock(initialState: KeyTapState())
    var port: CFMachPort?
    private let log = Logger(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "KeyGuard")
    /// The tap's thread's run loop, once it runs (`start`): where the tap is turned on and off (`enable`).
    private var loop: CFRunLoop?
    private let loopLock = NSLock()

    /// The tap's thread: `source` on its own run loop, run for as long as the input method runs.
    func start(_ source: CFRunLoopSource?) {
        let thread = Thread { [self] in
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            loopLock.withLock { loop = CFRunLoopGetCurrent() }
            setEnabled()
            CFRunLoopRun()
        }
        thread.name = "com.allinoneime.key-tap"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    /// On the tap's thread: what becomes of `event`.
    func callback(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // macOS turned the tap off: a key waited too long (the main thread didn't answer in time, or this thread
            // didn't get to it), or secure input's user input. On again, while it's wanted.
            if type == .tapDisabledByTimeout { log.error("the key tap timed out: macOS turned it off") }
            reEnableIfAttached()
            return pass
        }
        if TerminalPaste.passesTap(type, event) { return pass }
        let code = event.getIntegerValueField(.keyboardEventKeycode), flags = event.flags.rawValue
        let (route, generation) = state.withLock {
            ($0.route(keyDown: type == .keyDown, keyCode: code, flags: flags), $0.generation)
        }
        switch route {
        case .pass: return pass
        case .take:
            // ⌘ alone of the four, with V (as `keyAtTap` reads it).
            let held = event.flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift])
            if type == .keyDown, code == 9, held == .maskCommand { answerLater(event, generation: generation) }
            return nil
        case .askMain: return ask(event, code: code, generation: generation) ? nil : pass
        }
    }

    /// ⌘V kept from the app while the main thread is behind (`KeyTapState.route`): handed to the main thread once it gets
    /// to it, in the field it was pressed in (a conversation's line, a command, take it there); else the app's then,
    /// posted (marked as ours) as the key was; dropped only where its field lost the focus meanwhile.
    private func answerLater(_ event: CGEvent, generation: UInt64) {
        let key = TapEvent(event)
        DispatchQueue.main.async {
            guard !KeyGuard.shared.answer(key.event, generation: generation) else { return }
            // Once no modifier is held, and only if that field still has the focus (⌘-Tab switches apps as ⌘ is let go:
            // `TerminalPaste.switchSettle`), as `passPasteKeyOnceDone`: never into another app.
            Task { @MainActor in
                if await TerminalPaste.modifiersUp() { try? await Task.sleep(nanoseconds: UInt64(TerminalPaste.switchSettle * 1e9)) }
                if KeyGuard.shared.isField(generation) { TerminalPaste.postCommandV() }
            }
        }
    }

    /// The tap on while a field of ours is attached, off while none is (`attach`, `detach`), on the tap's thread: a
    /// `CGEvent.tapEnable` that stalls holds up neither the main thread nor its keys. Before the thread runs, it does
    /// so as it starts.
    func enable() {
        guard let loop = loopLock.withLock({ loop }) else { return }
        CFRunLoopPerformBlock(loop, CFRunLoopMode.commonModes.rawValue) { [self] in setEnabled() }
        CFRunLoopWakeUp(loop)
    }

    /// Re-enable outside `state`'s lock so a stalled `CGEvent.tapEnable` can't block main-thread publication or
    /// detachment, then reconcile if `attached` changed while enabling.
    private func reEnableIfAttached() {
        guard state.withLock({ $0.attached }) else { return }
        setEnabled()
    }

    /// On or off as `attached` says, until it stays the same while the tap is told.
    private func setEnabled() {
        guard let port else { return }
        var desired = state.withLock { $0.attached }
        while true {
            CGEvent.tapEnable(tap: port, enable: desired)
            let attached = state.withLock { $0.attached }
            guard attached != desired else { return }
            desired = attached
        }
    }

    /// A key routed to a panel stays with it on timeout or a change of field. Only that field can keep its release.
    private func ask(_ event: CGEvent, code: Int64, generation: UInt64) -> Bool {
        let key = TapEvent(event), asked = ProcessInfo.processInfo.systemUptime
        let late: @Sendable @MainActor () -> Void = { [log] in
            let seconds = ProcessInfo.processInfo.systemUptime - asked
            log.notice("the main thread got to a key at the key tap \(seconds, format: .fixed(precision: 1), privacy: .public) s late")
        }
        let answer = MainQueueAsk.ask(within: KeyGuard.askLimit, late: late) {
            KeyGuard.shared.answer(key.event, generation: generation)
        }
        let took = state.withLock { state in
            guard state.attached, state.generation == generation else { return true }
            if answer == nil { state.mainDidNotAnswer() }
            if answer != false { state.took(keyCode: code) }
            return answer != false
        }
        if answer == nil {
            // Queued behind the request, including one still inside a synchronous call to the client.
            DispatchQueue.main.async { [state] in
                state.withLock { if $0.generation == generation { $0.mainAnswers() } }
            }
            log.error("the key tap kept a key: no answer in \(KeyGuard.askLimit, privacy: .public) s")
        }
        return took
    }
}

private let keyTap = KeyTap()

/// The tap's callback (a C function: no captures). It runs on the tap's own thread (`KeyTap.start`).
private let keyGuardCallback: CGEventTapCallBack = { _, type, event, _ in keyTap.callback(type, event) }
