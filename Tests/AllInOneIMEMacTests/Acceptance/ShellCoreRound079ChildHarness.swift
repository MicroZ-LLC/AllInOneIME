extension ShellCoreRound079Child {

    static let swift = #"""

// MARK: - ShellCoreRound079Child's harness (in place of main.swift's dispatch)

import ObjectiveC

signal(SIGTERM, SIG_DFL)
Platform.current.secrets = .inMemory()

@_silgen_name("aio_ax_put_string") func l2PutString(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ value: UnsafePointer<CChar>)
@_silgen_name("aio_ax_put_range") func l2PutRange(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ location: Int, _ length: Int)
@_silgen_name("aio_ax_put_pid") func l2PutPid(_ element: UnsafePointer<CChar>, _ pid: Int32)
@_silgen_name("aio_ax_trusted") func l2Trusted(_ on: Int32)
@_silgen_name("aio_ax_calls") func l2Calls() -> UnsafeMutablePointer<CChar>?
@_silgen_name("l2_put_number") func l2PutNumber(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ number: Int)
@_silgen_name("l2_put_error") func l2PutError(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ error: Int32)
@_silgen_name("l2_slow") func l2Slow(_ element: UnsafePointer<CChar>, _ seconds: Double)

/// The on-device model's stand-in (nothing sent anywhere; no run asks it).
struct L2Model: AppleModelBackend {
    var availability: AppleModelAvailability { .available }
    var contextSize: Int { 4096 }
    var supportedLanguages: Set<String> { ["en"] }
    func respond(to request: AppleModelRequest) -> AsyncThrowingStream<AppleModelSnapshot, Error> {
        AsyncThrowingStream { continuation in
            continuation.yield(AppleModelSnapshot(text: "EN: Hello."))
            continuation.finish()
        }
    }
}
Platform.current.onDeviceModel = L2Model()

/// A text field at the IMK level, telling its text and caret truthfully (`tellsRange`), or no range at all (NSNotFound,
/// as a Chromium page's field may). What it holds is told the stand-ins' `element` too, kept in step (its value, its
/// caret, its length), as Accessibility tells the same field. Counts the text read of it through IMK
/// (`attributedSubstring`, `string(from:)`) while asked to, by thread.
final class L2Field: NSObject, IMKTextInput {
    let app: String
    let tellsRange: Bool
    let element: String?
    private(set) var text: String
    private(set) var selection: NSRange
    var marked: NSRange?
    private let lock = NSLock()
    private var counting = false
    private var reads: [String] = []

    init(app: String, text: String, tellsRange: Bool, element: String?) {
        self.app = app
        self.text = text
        self.tellsRange = tellsRange
        self.element = element
        selection = NSRange(location: (text as NSString).length, length: 0)
        super.init()
        sync()
    }

    /// The text read through IMK from now on, by thread ("main", "off"), counted afresh (`on`), or no longer.
    func countReads(_ on: Bool) {
        lock.lock()
        counting = on
        if on { reads = [] }
        lock.unlock()
    }
    var textReads: [String] {
        lock.lock()
        defer { lock.unlock() }
        return reads
    }
    private func noteRead() {
        lock.lock()
        if counting { reads.append(Thread.isMainThread ? "main" : "off") }
        lock.unlock()
    }

    /// What the app does with a key the input method left it: ⌫ takes the character before the caret out (or the
    /// selection), any other types its characters at the caret.
    func appTypes(_ characters: String) {
        if characters == "\u{7F}" {
            if selection.length > 0 {
                replace(selection, with: "")
            } else if selection.location > 0 {
                replace((text as NSString).rangeOfComposedCharacterSequence(at: selection.location - 1), with: "")
            }
        } else {
            replace(selection, with: characters)
        }
    }

    private func replace(_ range: NSRange, with string: String) {
        text = (text as NSString).replacingCharacters(in: range, with: string)
        selection = NSRange(location: range.location + (string as NSString).length, length: 0)
        sync()
    }

    /// The stand-ins tell what the field holds: its value, its caret, its length.
    func sync() {
        guard let element else { return }
        l2PutString(element, "AXValue", text)
        l2PutRange(element, "AXSelectedTextRange", selection.location, selection.length)
        l2PutNumber(element, "AXNumberOfCharacters", (text as NSString).length)
    }

    static func plain(_ value: Any?) -> String { (value as? NSAttributedString)?.string ?? value as? String ?? "" }
    private func fits(_ range: NSRange) -> Bool {
        range.location != NSNotFound && range.length != NSNotFound && NSMaxRange(range) <= (text as NSString).length
    }
    private func place(for range: NSRange) -> NSRange { fits(range) ? range : marked ?? selection }

    func insertText(_ string: Any!, replacementRange: NSRange) {
        let range = place(for: replacementRange)
        marked = nil
        replace(range, with: Self.plain(string))
    }
    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
        let s = Self.plain(string), range = place(for: replacementRange)
        text = (text as NSString).replacingCharacters(in: range, with: s)
        let length = (s as NSString).length
        marked = length == 0 ? nil : NSRange(location: range.location, length: length)
        selection = NSRange(location: range.location + min(max(selectionRange.location, 0), length), length: 0)
        sync()
    }
    func selectedRange() -> NSRange { tellsRange ? selection : NSRange(location: NSNotFound, length: NSNotFound) }
    func markedRange() -> NSRange { marked ?? NSRange(location: NSNotFound, length: 0) }
    func attributedSubstring(from range: NSRange) -> NSAttributedString! {
        noteRead()
        guard fits(range) else { return nil }
        return NSAttributedString(string: (text as NSString).substring(with: range))
    }
    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! {
        noteRead()
        return nil
    }
    func length() -> Int { (text as NSString).length }
    func characterIndex(for point: NSPoint, tracking mappingMode: IMKLocationToOffsetMappingMode,
                        inMarkedRange: UnsafeMutablePointer<ObjCBool>!) -> Int { NSNotFound }
    func attributes(forCharacterIndex index: Int, lineHeightRectangle lineRect: UnsafeMutablePointer<NSRect>!) -> [AnyHashable: Any]! {
        lineRect?.pointee = NSRect(x: 420, y: 560, width: 1, height: 18)
        return [:]
    }
    func validAttributesForMarkedText() -> [Any]! { [] }
    func overrideKeyboard(withKeyboardNamed keyboardUniqueName: String!) {}
    func selectMode(_ modeIdentifier: String!) {}
    func supportsUnicode() -> Bool { true }
    func bundleIdentifier() -> String! { app }
    func windowLevel() -> CGWindowLevel { CGWindowLevelForKey(.normalWindow) }
    func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { false }
    func uniqueClientIdentifierString() -> String! { "shell079-lane2-\(app)" }
    func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect {
        NSRect(x: 420, y: 560, width: 1, height: 18)
    }
}

/// A value set off the main thread and read on it.
final class L2Box<Value> {
    private let lock = NSLock()
    private var stored: Value?
    var value: Value? {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }
}

@MainActor
enum L2 {
    /// The focused element of the app typed in, as the stand-ins tell it.
    static let fieldElement = "l2-field"
    static var controller: AllInOneIMEInputController!
    static var field: L2Field!
    /// The session's count for the field focused (`SessionOutput.readPasswordField`'s, as the focus asked it).
    static var focus = -1

    static func say(_ key: String, _ value: Any) {
        print("KV\t\(key)\t" + Data("\(value)".utf8).base64EncodedString())
        fflush(stdout)
    }
    static func fail(_ why: String) -> Never {
        say("FAIL", why)
        exit(3)
    }

    @discardableResult
    static func pump(_ seconds: TimeInterval, until done: () -> Bool = { false }) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if done() { return true }
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.005))
        }
        return done()
    }

    // MARK: The app typed in, in the Dock's process (as WebViewApps079SelectionChild does it)

    static let dock: NSRunningApplication = {
        var running: [NSRunningApplication] = []
        pump(10) {
            running = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock")
            return running.count == 1
        }
        guard running.count == 1, let dock = running.first else { fail("no single process runs the Dock (\(running.count))") }
        return dock
    }()
    static var appElement: String { "app:\(dock.processIdentifier)" }

    /// `app` told to run in the Dock's process, and that process's bundle told as `bundle` where one is given: the only
    /// two answers of the system the child changes. Checked before the run goes on.
    static func tell(_ app: String, bundle: URL?) {
        let running = dock, pid = dock.processIdentifier
        let type: AnyClass = NSRunningApplication.self
        let listing = #selector(NSRunningApplication.runningApplications(withBundleIdentifier:))
        guard let list = class_getClassMethod(type, listing) else { fail("no +runningApplicationsWithBundleIdentifier:") }
        typealias List = @convention(c) (AnyObject, Selector, NSString) -> NSArray
        let listed = unsafeBitCast(method_getImplementation(list), to: List.self)
        let told: @convention(block) (AnyObject, NSString) -> NSArray = { type, id in
            (id as String) == app ? NSArray(object: running) : listed(type, listing, id)
        }
        method_setImplementation(list, imp_implementationWithBlock(told))
        if let bundle {
            let getter = #selector(getter: NSRunningApplication.bundleURL)
            guard let url = class_getInstanceMethod(type, getter) else { fail("no -bundleURL") }
            typealias Getter = @convention(c) (AnyObject, Selector) -> NSURL?
            let real = unsafeBitCast(method_getImplementation(url), to: Getter.self)
            let toldURL: @convention(block) (NSRunningApplication) -> NSURL? = { app in
                app.processIdentifier == pid ? bundle as NSURL : real(app, getter)
            }
            method_setImplementation(url, imp_implementationWithBlock(toldURL))
        }
        let found = NSRunningApplication.runningApplications(withBundleIdentifier: app)
        guard found.map(\.processIdentifier) == [pid] else { fail("\(app) isn't told to run in the Dock's process: \(found)") }
        guard bundle == nil || found.first?.bundleURL == bundle else { fail("\(app)'s bundle isn't told: \(String(describing: found.first?.bundleURL))") }
    }

    /// A bundle `name`.app with `frameworks` in its Contents/Frameworks, in the child's home (the test removes it).
    static func bundle(_ name: String, _ frameworks: [String]) -> URL {
        let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOME"] ?? NSTemporaryDirectory(), isDirectory: true)
        let app = home.appendingPathComponent("Apps/\(name).app", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
            for framework in frameworks {
                try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents/Frameworks/" + framework),
                                                        withIntermediateDirectories: true)
            }
        } catch {
            fail("the bundle \(name) wasn't made: \(error)")
        }
        return app
    }

    /// The stand-ins: Accessibility allowed, the app's focused element (and the system-wide one) `fieldElement`, a text
    /// area of the Dock's process with no subrole: no password field.
    static func standIns() {
        l2Trusted(1)
        l2PutString(appElement, "AXFocusedUIElement", fieldElement)
        l2PutString("sys", "AXFocusedUIElement", fieldElement)
        l2PutString(fieldElement, "AXRole", "AXTextArea")
        l2PutPid(fieldElement, dock.processIdentifier)
    }

    // MARK: Accessibility's calls

    /// Every Accessibility call made so far: kind (copy, set, param, multiple, action), element, attribute, value (a
    /// parameterized read's range: "location,length"), thread ("main", "off").
    static func calls() -> [[String]] {
        guard let pointer = l2Calls() else { return [] }
        defer { free(pointer) }
        return String(cString: pointer).split(separator: "\n").map { $0.split(separator: "|", omittingEmptySubsequences: false).map(String.init) }
    }
    static func since(_ mark: Int) -> [[String]] {
        let all = calls()
        return all.count > mark ? Array(all[mark...]) : []
    }

    /// The calls of `calls` that read the field's text: its value, its selected text, a string for a range of it (any
    /// parameterized read of a text), several attributes at once.
    static func textReads(_ calls: [[String]]) -> [[String]] {
        calls.filter { call in
            guard call.count == 5, call[1] == fieldElement else { return false }
            switch call[0] {
            case "copy": return ["AXValue", "AXSelectedText"].contains(call[2])
            case "param": return ["AXStringForRange", "AXAttributedStringForRange", "AXRTFForRange"].contains(call[2])
            case "multiple": return true
            default: return false
            }
        }
    }

    /// What `window` (the calls since a key) and `imk` (the IMK text reads meanwhile) say of the read: how many text
    /// reads, how many of them on the main thread, how many Accessibility calls of any kind on the main thread, the
    /// ranges asked for (`AXStringForRange`, `AXAttributedStringForRange`), and every call.
    static func sayReads(_ window: [[String]], imk: [String], prefix: String = "") {
        let reads = textReads(window)
        say(prefix + "textReads", reads.count)
        say(prefix + "textReadsOnMain", reads.filter { $0[4] == "main" }.count)
        say(prefix + "axCallsOnMain", window.filter { $0.count == 5 && $0[4] == "main" }.map { $0.joined(separator: "|") }.joined(separator: " ; "))
        say(prefix + "ranges", reads.filter { $0[0] == "param" }.map { $0[3] }.joined(separator: " "))
        say(prefix + "imkTextReads", imk.count)
        say(prefix + "imkTextReadsOnMain", imk.filter { $0 == "main" }.count)
        say(prefix + "axCallList", window.map { $0.joined(separator: "|") }.joined(separator: " ; "))
    }

    // MARK: The controller

    /// A controller of English only, the command trigger "~" (the magic key; Obsidian's and the web view suites' harness
    /// key, which starts a draft as "@" does), nothing of the user's; the reads after a key and the password check as
    /// shipped.
    static func make() {
        NSApplication.shared.setActivationPolicy(.accessory)
        KeyGuard.shared.disabled = true
        ClipboardHistoryShared.isolated = true
        AllInOneIMEInputController.microphoneAllowed = false
        (GhostOverlay.invisible, CandidatePanel.invisible) = (true, true)
        CandidatePanel.shared.ignoresMouseEvents = true
        LearnedShared.store = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
        let keeper = DraftKeeper.shared
        keeper.readers.sourceIsOurs = { true }
        keeper.readers.distributed = NotificationCenter()
        keeper.settle = 0.01
        guard let made = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else { fail("no input controller") }
        controller = made
        var config = Config.default
        config.uiLanguage = "en"
        config.checkForUpdates = false
        config.autocomplete = false
        config.findRaycastScripts = false
        config.provider = .apple
        config.commandTrigger = "~"
        config.setOrder([Language.english])
        config.setOrder([OutputLanguage.english])
        config.typeOut = false
        let settings = config
        controller.services.loadSettings = { settings }
        controller.services.converter = Converter(loadConfig: { settings }, appleModel: L2Model())
        controller.services.learned = LearnedShared.store
        controller.services.secureInputActive = { false }
        controller.services.pointerUsedWithin = { _ in false }
        controller.services.buttonUsedWithin = { _ in false }
        (controller.services.loadCommandUsage, controller.services.saveCommandUsage) = ({ CommandUsage() }, { _ in })
        (controller.services.loadExtensions, controller.services.plugins) = ({ _, _ in .empty }, { _ in [] })
        controller.services.takeRenameNotice = { _ in nil }
        controller.warmsUpVision = false
        controller.recordApp = { _ in }
        (controller.canPasteInTerminal, controller.pasteInTerminal) = ({ false }, { _ in true })
        (controller.passPasteKey, controller.passCommandV, controller.setCapsLock) = ({}, {}, { _ in })
        controller.applySettings()
    }

    /// A key down as AppKit hands it over: whether the input method took it, and how long it took to answer it. The run
    /// loop isn't turned: what the key started after it (a read off the main thread) answers only once it is.
    static func press(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) -> (handled: Bool, seconds: TimeInterval) {
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                           timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
                                           characters: characters, charactersIgnoringModifiers: characters, isARepeat: false,
                                           keyCode: code) else { fail("no key event") }
        let start = ProcessInfo.processInfo.systemUptime
        let handled = controller.handle(event, client: field)
        return (handled, ProcessInfo.processInfo.systemUptime - start)
    }

    /// `press`, and what the app does with a key the input method left it (`L2Field.appTypes`).
    @discardableResult
    static func typeKey(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) -> (handled: Bool, seconds: TimeInterval) {
        let pressed = press(characters, code, flags)
        if !pressed.handled { field.appTypes(characters) }
        return pressed
    }
    static func zeroKey() -> (handled: Bool, seconds: TimeInterval) { typeKey("0", 29) }
    static func backspaceKey() -> (handled: Bool, seconds: TimeInterval) { typeKey("\u{7F}", 0x33) }
    static func magicKey() -> (handled: Bool, seconds: TimeInterval) { typeKey("~", 0x32, .shift) }

    /// The field focused as the session hears it (`SessionEvent.focus`) and its outputs done (the password check: off
    /// the main thread, of the stand-ins), its count kept (`focus`); then the password check's answer waited for.
    static func focusField(_ app: String) {
        controller.clientOverride = field
        let outputs = controller.session.handle(.focus(FieldInfo(app: app))).outputs
        focus = outputs.lazy.compactMap { output -> Int? in
            if case let .readPasswordField(focus) = output { return focus }
            return nil
        }.first ?? -1
        controller.apply(outputs, client: field)
        let subroleRead = { calls().contains { $0.count == 5 && $0[0] == "copy" && $0[1] == fieldElement && $0[2] == "AXSubrole" } }
        pump(3, until: subroleRead)
        pump(0.3)
        say("passwordFieldAnswered", pump(10) { passwordFieldAnswered(in: app) })
        say("passwordAsked", focus)
        say("subroleReadsAtFocus", calls().filter { $0.count == 5 && $0[0] == "copy" && $0[1] == fieldElement && $0[2] == "AXSubrole" }.count)
        controller.composer.setInputMode(.english)
    }

    static func passwordFieldAnswered(in app: String) -> Bool {
        let trigger = KeyEvent(keyCode: 0x32, characters: "~", modifiers: .shift)
        let context = FieldContext(read: [.secure, .beforeCaret], field: FieldInfo(app: app), beforeCaret: .nothing)
        let wants = controller.session.fieldWants(for: trigger, given: context)
        return wants.contains(.beforeCaret) && !wants.contains(.passwordField)
    }

    /// What the app is told to be (`AllInOneIMEInputController.chromiumApps`, as shipped, over the bundle told).
    static func sayKind(_ app: String) {
        let known = AllInOneIMEInputController.chromiumApps
        say("kind", "browser=\(ChromiumApps.isBrowser(app)) chromium=\(known.isChromium(app)) electron=\(known.isElectron(app)) "
            + "webViewHost=\(known.isWebViewHost(app))")
    }

    // MARK: A. What is before a run (`SessionOutput.readBeforeRun`)

    /// An app of no special kind (its bundle the Dock's own: no Chromium, no Electron).
    static let plainApp = "com.example.lane2"

    /// A field of `plainApp` holding `there`, the caret at its end, told no password field as it took the focus.
    static func beforeRig(_ there: String) {
        tell(plainApp, bundle: nil)
        standIns()
        make()
        field = L2Field(app: plainApp, text: there, tellsRange: true, element: fieldElement)
        focusField(plainApp)
        sayKind(plainApp)
    }

    /// `before:<way>` (see ShellCoreRound079BeforeRunReadTests).
    static func before(_ way: String) {
        switch way {
        case "control", "start":
            beforeRig(way == "control" ? "100" : "")
            let tilde = magicKey()
            pump(0.5)
            say("tildeHandled", tilde.handled)
            say("composing", controller.composer.isComposing)
            say("text", field.text)
        case "answered":
            beforeRig("100")
            let mark = calls().count
            field.countReads(true)
            let zero = zeroKey()
            pump(5) { !textReads(since(mark)).isEmpty }
            pump(0.8)
            let window = since(mark), imk = field.textReads
            field.countReads(false)
            let back = backspaceKey()
            pump(0.3)
            let tilde = magicKey()
            pump(0.5)
            say("zeroHandled", zero.handled)
            say("backHandled", back.handled)
            say("tildeHandled", tilde.handled)
            say("composing", controller.composer.isComposing)
            say("text", field.text)
            sayReads(window, imk: imk)
        case "slow":
            beforeRig("100")
            l2Slow(fieldElement, 2.5)
            let mark = calls().count
            field.countReads(true)
            let zero = zeroKey()
            pump(10) { !textReads(since(mark)).isEmpty }
            pump(1.5)
            say("zeroHandled", zero.handled)
            say("keySeconds", String(format: "%.3f", zero.seconds))
            sayReads(since(mark), imk: field.textReads)
        case "direct":
            beforeRig("100")
            // Secure input on (the app turned it on since: a password prompt), the session's request done as it comes.
            var mark = calls().count
            field.countReads(true)
            controller.services.secureInputActive = { true }
            controller.apply([.readBeforeRun(id: 1, focus: focus)], client: field)
            pump(1.5)
            sayReads(since(mark), imk: field.textReads, prefix: "secure.")
            // Off again: the same request read (the premise).
            controller.services.secureInputActive = { false }
            mark = calls().count
            field.countReads(true)
            controller.apply([.readBeforeRun(id: 2, focus: focus)], client: field)
            pump(5) { !textReads(since(mark)).isEmpty }
            pump(0.3)
            sayReads(since(mark), imk: field.textReads, prefix: "plain.")
        case "password":
            beforeRig("100")
            // The focused element is a password field now (a page's: its app turns no secure input on), the session still
            // told none (it was told as the field took the focus).
            l2PutString(fieldElement, "AXSubrole", "AXSecureTextField")
            let mark = calls().count
            field.countReads(true)
            let zero = zeroKey()
            pump(2)
            let window = since(mark), imk = field.textReads
            field.countReads(false)
            let back = backspaceKey()
            pump(0.3)
            let tilde = magicKey()
            pump(0.5)
            say("zeroHandled", zero.handled)
            say("backHandled", back.handled)
            say("tildeHandled", tilde.handled)
            say("composing", controller.composer.isComposing)
            say("text", field.text)
            sayReads(window, imk: imk)
        default:
            fail("unknown way before:\(way)")
        }
    }

    // MARK: B. The selection read after the key in an app whose tree the shell wakes

    /// The apps, by kind: an Electron app (its bundle Electron's frameworks: Slack, Obsidian alike) and a web view host
    /// (Microsoft Teams's id, its bundle Teams's Contents/Frameworks as measured: MSWebView2.framework).
    static let selectApps: [String: (id: String, frameworks: [String])] = [
        "electron": ("com.example.electron", ["Electron Framework.framework", "Squirrel.framework"]),
        "webview": ("com.microsoft.teams2", ["MSWebView2.framework"]),
    ]

    /// `select:<kind>:<known|unknown>`: the field of `kind`'s app focused, told no password field as it took the focus
    /// (its focused element a text area with no subrole), "hello" selected in it as Accessibility tells it (the field
    /// tells IMK no range: the selection is read after the key); then, for `unknown`, its subrole can't be read any more
    /// (no answer in time: `kAXErrorCannotComplete`), so that whether it is a password field can't be told; the trigger
    /// key pressed, and what followed it.
    static func select(_ kind: String, _ password: String) {
        guard let entry = selectApps[kind], ["known", "unknown"].contains(password) else { fail("unknown way select:\(kind):\(password)") }
        let (app, frameworks) = entry
        tell(app, bundle: bundle(kind, frameworks))
        standIns()
        l2PutString(fieldElement, "AXSelectedText", "hello")
        l2PutRange(fieldElement, "AXSelectedTextRange", 0, 5)
        l2PutString(fieldElement, "AXValue", "hello")
        make()
        let asked = L2Box<Int>()
        asked.value = 0
        let front = controller.services.frontContext
        controller.services.frontContext = { app in
            asked.value = (asked.value ?? 0) + 1
            return front?(app)
        }
        field = L2Field(app: app, text: "", tellsRange: false, element: nil)
        focusField(app)
        sayKind(app)
        if password == "unknown" { l2PutError(fieldElement, "AXSubrole", -25204) }  // kAXErrorCannotComplete
        let mark = calls().count
        let pressed = press("~", 0x32, .shift)
        say("handled", pressed.handled)
        say("pendingAfterKey", controller.composer.selectionPending)
        say("composing", controller.composer.isComposing)
        pump(30) { !controller.composer.selectionPending }
        pump(0.8)
        say("pendingAtEnd", controller.composer.selectionPending)
        say("selection", controller.composer.selection?.text ?? "")
        say("frontAsked", asked.value ?? -1)
        let later = since(mark)
        func reads(_ attribute: String) -> Int { later.filter { $0.count == 5 && $0[0] == "copy" && $0[1] == fieldElement && $0[2] == attribute }.count }
        say("selectedTextReadsAfterKey", reads("AXSelectedText"))
        say("subroleReadsAfterKey", reads("AXSubrole"))
        say("axCallList", later.map { $0.joined(separator: "|") }.joined(separator: " ; "))
    }

    static func main() {
        let way = arguments.first ?? ""
        let parts = way.split(separator: ":").map(String.init)
        switch (parts.first, parts.count) {
        case ("before", 2): before(parts[1])
        case ("select", 3): select(parts[1], parts[2])
        default: fail("unknown way \(way)")
        }
        exit(0)
    }
}

MainActor.assumeIsolated { L2.main() }
exit(0)
"""#
}
