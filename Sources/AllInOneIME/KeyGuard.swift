import AllInOneIMEMac
import AppKit
import ApplicationServices
import os

@MainActor
final class KeyGuard {
    static let shared = KeyGuard()
    private let log = Logger(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "KeyGuard")

    nonisolated static let askLimit: TimeInterval = 0.5
    private static let focusReadDelays: [TimeInterval] = [0.1, 1.0]
    private static let focusQueue = DispatchQueue(label: "com.allinoneime.key-tap-focus", qos: .userInitiated)

    private var tap: CFMachPort?
    private var handler: ((CGEvent) -> Bool?)?
    private var wantsKeys: (() -> Bool)?
    private var saidUntrusted = false
    private weak var owner: AnyObject?
    private var presenting = false
    private var publisher: CFRunLoopObserver?
    private var launches: NSKeyValueObservation?
    private var answering: UInt64?

    var disabled = false
    var recordingChord = false {
        didSet { publish() }
    }

    func attach(_ owner: AnyObject, sameField: Bool = false, wantsKeys: @escaping () -> Bool, handler: @escaping (CGEvent) -> Bool?) {
        guard !disabled else { return }
        self.owner = owner
        self.handler = handler
        self.wantsKeys = wantsKeys
        CandidatePanel.publishKeys = { preparing in
            KeyGuard.shared.presenting = preparing
            KeyGuard.shared.publish()
        }
        let wanted = presenting || wantsKeys()
        keyTap.state.withLock { sameField ? $0.handOff(wantsKeys: wanted) : $0.attach(wantsKeys: wanted) }
        publish()
        focusMayMove()
        if tap != nil { keyTap.enable() } else { makeTap() }
    }

    func isAttached(_ owner: AnyObject) -> Bool { disabled || self.owner === owner }

    func handedOver(_ event: NSEvent) {
        keyTap.handedOver(Int64(event.keyCode), flags: UInt64(event.modifierFlags.rawValue), pressedAt: event.timestamp)
    }

    func detach(_ owner: AnyObject) {
        guard self.owner === owner else { return }
        self.owner = nil
        handler = nil
        wantsKeys = nil
        keyTap.state.withLock { $0.detach() }
        if tap != nil { keyTap.enable() }
    }

    var isAnswering: Bool { answering != nil }

    var field: UInt64? { answering ?? keyTap.state.withLock { $0.attached ? $0.field : nil } }

    func isField(_ field: UInt64?) -> Bool {
        disabled || field != nil && field == keyTap.state.withLock { $0.attached ? $0.field : nil }
    }

    func focusMayMove() {
        guard !disabled else { return }
        let epoch = keyTap.state.withLock { $0.focusMayMove() }
        for delay in Self.focusReadDelays {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { KeyGuard.shared.readFocus(epoch: epoch) }
        }
    }

    private func readFocus(epoch: UInt64) {
        guard keyTap.state.withLock({ $0.attached && $0.focusEpoch == epoch }),
              let owner = owner as? AllInOneIMEInputController, owner.chordAtTap != nil,
              let app = owner.appTellingFocus else { return }
        Self.focusQueue.async { Self.tellFocus(in: app, epoch: epoch) }
    }

    nonisolated private static func tellFocus(in app: String, epoch: UInt64) {
        guard let chord = keyTap.state.withLock({ $0.attached && $0.focusEpoch == epoch ? $0.chord : nil }),
              LauncherHotkeys.runningUses(keyCode: chord.keyCode, flags: chord.flags) || MagicChordSharing.shares(chord) else { return }
        let none = FocusedField.tellsNoTextField(in: app)
        keyTap.state.withLock { $0.focusTold(noTextField: none, epoch: epoch) }
    }

    private func publish() {
        let wanted = handler != nil && (presenting || wantsKeys?() == true)
        let suggestionOnly = wanted && !presenting && suggestionAlone
        let chord = recordingChord ? nil : (owner as? AllInOneIMEInputController)?.chordAtTap
        let takesOption = handler != nil && !recordingChord && (owner as? AllInOneIMEInputController)?.clipboardAtTap == true
        keyTap.state.withLock {
            if $0.attached { ($0.wantsKeys, $0.suggestionOnly, $0.chord, $0.takesOption) = (wanted, suggestionOnly, chord, takesOption) }
        }
    }

    private var suggestionAlone: Bool {
        GhostOverlay.shared.isVisible && !CandidatePanel.shared.isShowing
            && (owner as? AllInOneIMEInputController)?.composer.isCommandDraft == false
    }

    fileprivate func answer(_ event: CGEvent, generation: UInt64) -> Bool {
        guard owner != nil, let field = keyTap.state.withLock({ $0.attached && $0.generation == generation ? $0.field : nil }) else { return true }
        let outer = answering
        answering = field
        defer {
            answering = outer
            publish()
        }
        return handler?(event) == true
    }

    fileprivate func answer(_ event: CGEvent, generation: UInt64, turn: MainTurn) -> Bool {
        guard turn.begin() else { return false }
        let taken = answer(event, generation: generation)
        guard turn.end(taken: taken), !taken, KeyTapState.typesText(event), keyTap.state.withLock({ $0.mayTypeLate(generation) }) else { return taken }
        (owner as? AllInOneIMEInputController)?.typeLate(event, askedAt: turn.askedAt)
        return true
    }

    private func makeTap() {
        guard AXIsProcessTrusted() else {
            if !saidUntrusted {
                saidUntrusted = true
                log.notice("the key tap is off: Accessibility isn't allowed (keys a panel takes are kept from apps by marked text)")
            }
            return
        }
        let mask = [CGEventType.keyDown, .keyUp, .flagsChanged].reduce(CGEventMask(0)) { $0 | CGEventMask(1 << $1.rawValue) }
        guard let made = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: mask, callback: keyGuardCallback, userInfo: nil) else {
            log.error("the key tap couldn't be made: keys a panel takes are kept from apps by marked text only")
            return
        }
        tap = made
        keyTap.port = made
        keyTap.start(CFMachPortCreateRunLoopSource(nil, made, 0))
        publishEachRound()
        watchLaunchers()
        log.notice("the key tap is on, on a thread of its own: keys a panel takes are kept from every app")
    }

    private func watchLaunchers() {
        launches = NSWorkspace.shared.observe(\.runningApplications, options: .new) { _, change in
            guard change.kind == .insertion, change.newValue?.contains(where: { LauncherHotkeys.isLauncher($0.bundleIdentifier) }) == true
            else { return }
            DispatchQueue.main.async { KeyGuard.shared.focusMayMove() }
        }
    }

    private func publishEachRound() {
        let activities = CFRunLoopActivity([.beforeTimers, .beforeWaiting]).rawValue
        let observer = CFRunLoopObserverCreateWithHandler(nil, activities, true, 0) { _, _ in
            MainActor.assumeIsolated { KeyGuard.shared.publish() }
        }
        CFRunLoopAddObserver(CFRunLoopGetCurrent(), observer, .commonModes)
        publisher = observer
    }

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

private final class TapEvent: @unchecked Sendable {
    let event: CGEvent
    init(_ event: CGEvent) { self.event = event }
}

private final class KeyTap: @unchecked Sendable {
    let state = OSAllocatedUnfairLock(initialState: KeyTapState())
    var port: CFMachPort?
    private let log = Logger(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "KeyGuard")
    private var loop: CFRunLoop?
    private let loopLock = NSLock()
    private let handOver = DispatchSemaphore(value: 0)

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

    func callback(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if type == .tapDisabledByTimeout { log.error("the key tap timed out: macOS turned it off") }
            reEnableIfAttached()
            return pass
        }
        if TerminalPaste.passesTap(type, event) { return pass }
        if type == .flagsChanged { return takes(modifier: event) ? nil : pass }
        let code = event.getIntegerValueField(.keyboardEventKeycode), flags = event.flags.rawValue
        let keyDown = type == .keyDown
        if keyDown { RecentInput.shared.seen(.key) }
        let (route, generation, moved) = state.withLock { state -> (KeyTapState.Route, UInt64, Bool) in
            let route = state.route(keyDown: keyDown, keyCode: code, flags: flags)
            if keyDown, route == .pass { state.wentOn(keyCode: code, flags: flags, at: ProcessInfo.processInfo.systemUptime) }
            let moved = keyDown && state.mayMoveFocus(keyCode: code, flags: flags)
            if moved { state.focusMayMove() }
            return (route, state.generation, moved)
        }
        if moved { DispatchQueue.main.async { KeyGuard.shared.focusMayMove() } }
        switch route {
        case .pass: return pass
        case .take:
            let held = event.flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift])
            if type == .keyDown, code == 9, held == .maskCommand { answerLater(event, generation: generation) }
            return nil
        case .askMain:
            guard mayAsk(code, flags: flags, pressedAt: event.timestamp) else { return pass }
            return ask(event, code: code, generation: generation) ? nil : pass
        }
    }

    func handedOver(_ keyCode: Int64, flags: UInt64, pressedAt pressed: TimeInterval) {
        let awaited = state.withLock { state in
            state.handedOver(keyCode: keyCode, flags: flags, pressedAt: pressed)
            return state.handOverAwaited
        }
        if awaited { handOver.signal() }
    }

    private func mayAsk(_ code: Int64, flags: UInt64, pressedAt time: UInt64) -> Bool {
        let pressed = KeyTapState.pressed(eventTime: time, now: ProcessInfo.processInfo.systemUptime)
        while true {
            switch state.withLock({ $0.order(keyCode: code, flags: flags, since: pressed, at: ProcessInfo.processInfo.systemUptime) }) {
            case .ask: return true
            case .follow: return false
            case let .wait(seconds): _ = handOver.wait(timeout: .now() + seconds)
            }
        }
    }

    private func answerLater(_ event: CGEvent, generation: UInt64) {
        let key = TapEvent(event), field = state.withLock { $0.field }
        DispatchQueue.main.async {
            guard KeyGuard.shared.isField(field), !KeyGuard.shared.answer(key.event, generation: generation) else { return }
            Task { @MainActor in
                if await TerminalPaste.modifiersUp() { try? await Task.sleep(nanoseconds: UInt64(TerminalPaste.switchSettle * 1e9)) }
                if KeyGuard.shared.isField(field) { TerminalPaste.postCommandV() }
            }
        }
    }

    func enable() {
        guard let loop = loopLock.withLock({ loop }) else { return }
        CFRunLoopPerformBlock(loop, CFRunLoopMode.commonModes.rawValue) { [self] in setEnabled() }
        CFRunLoopWakeUp(loop)
    }

    private func reEnableIfAttached() {
        guard state.withLock({ $0.attached }) else { return }
        setEnabled()
    }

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

    private func takes(modifier event: CGEvent) -> Bool {
        let code = event.getIntegerValueField(.keyboardEventKeycode), flags = event.flags.rawValue
        let now = ProcessInfo.processInfo.systemUptime, pressed = KeyTapState.pressed(eventTime: event.timestamp, now: now)
        let (route, release, generation) = state.withLock { state -> (KeyTapState.Route, Bool, UInt64) in
            let release = state.takenOptions.contains(code)
            let route = state.routeModifier(keyCode: code, flags: flags)
            state.modifierWentOn(keyCode: code, flags: flags, pressedAt: pressed, at: now)
            return (route, release, state.generation)
        }
        guard route == .askMain else { return false }
        let answer = answerFromMain(event, generation: generation)
        if release { return true }
        return state.withLock { state in
            guard answer == true, state.attached, state.generation == generation else {
                state.passed(flags: flags)
                return false
            }
            state.tookOption(keyCode: code)
            return true
        }
    }

    private func answerFromMain(_ event: CGEvent, generation: UInt64, turn: MainTurn = MainTurn()) -> Bool? {
        let key = TapEvent(event), asked = ProcessInfo.processInfo.systemUptime
        let late: @Sendable @MainActor () -> Void = { [log] in
            let seconds = ProcessInfo.processInfo.systemUptime - asked
            log.notice("the main thread got to a key at the key tap \(seconds, format: .fixed(precision: 1), privacy: .public) s late")
        }
        let answer = MainQueueAsk.ask(within: KeyGuard.askLimit, late: late) {
            KeyGuard.shared.answer(key.event, generation: generation, turn: turn)
        }
        if answer == nil {
            state.withLock { if $0.generation == generation { $0.mainDidNotAnswer() } }
            DispatchQueue.main.async { [state] in
                state.withLock { if $0.generation == generation { $0.mainAnswers() } }
            }
        }
        return answer
    }

    private func ask(_ event: CGEvent, code: Int64, generation: UInt64) -> Bool {
        let turn = MainTurn(), flags = event.flags.rawValue
        let answer = answerFromMain(event, generation: generation, turn: turn)
        let standing = answer.map { MainTurn.Standing.ended(taken: $0) } ?? turn.leaveAlone()
        let took = state.withLock { state in
            guard state.attached, state.generation == generation else { return true }
            let now = ProcessInfo.processInfo.systemUptime
            return state.answered(late: standing, keyCode: code, flags: flags, at: now)
        }
        if answer == nil {
            log.error("no answer in \(KeyGuard.askLimit, privacy: .public) s: the key tap \(took ? "kept the key" : "left the key to the app", privacy: .public)")
        }
        return took
    }
}

private let keyTap = KeyTap()

private let keyGuardCallback: CGEventTapCallBack = { _, type, event, _ in keyTap.callback(type, event) }
