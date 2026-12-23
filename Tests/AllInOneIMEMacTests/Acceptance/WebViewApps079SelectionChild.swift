extension WebViewApps079SelectionChild {

    static let swift = #"""

// MARK: - WebViewApps079SelectionTests' child (in place of main.swift's dispatch)

import ObjectiveC

signal(SIGTERM, SIG_DFL)
Platform.current.secrets = .inMemory()

@_silgen_name("aio_ax_put_string") func wvPutString(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ value: UnsafePointer<CChar>)
@_silgen_name("aio_ax_put_range") func wvPutRange(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ location: Int, _ length: Int)
@_silgen_name("aio_ax_put_pid") func wvPutPid(_ element: UnsafePointer<CChar>, _ pid: Int32)
@_silgen_name("aio_ax_put_bool") func wvPutBool(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ on: Int32)
@_silgen_name("aio_ax_remove") func wvRemove(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>)
@_silgen_name("aio_ax_trusted") func wvTrusted(_ on: Int32)
@_silgen_name("aio_ax_calls") func wvCalls() -> UnsafeMutablePointer<CChar>?

/// The app's element (`app`) tells `field` as its focused element once `AXEnhancedUserInterface` has been set true on it,
/// not before: its page tree is built only then (Teams as measured, a Chromium browser). Watched on a thread of its own,
/// so that a read that waits for the tree (`FrontContextReader.builtFocus`) finds it once the switch is on, and only then.
func wvTellFocusOnceSwitched(app: String, field: String) {
    let switched = "set|\(app)|AXEnhancedUserInterface|true|"
    Thread.detachNewThread {
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline {
            if let pointer = wvCalls() {
                let calls = String(cString: pointer)
                free(pointer)
                if calls.contains(switched) {
                    wvPutString(app, "AXFocusedUIElement", field)
                    return
                }
            }
            Thread.sleep(forTimeInterval: 0.002)
        }
    }
}

/// The on-device model's stand-in (nothing sent anywhere; no run asks it).
struct WVModel: AppleModelBackend {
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
Platform.current.onDeviceModel = WVModel()

/// A text field at the IMK level: empty, the caret at its start. It tells IMK its caret (`tellsRange`: {0, 0}) or no
/// range at all (NSNotFound), as a Chromium page's field may.
final class WVField: NSObject, IMKTextInput {
    let app: String
    let tellsRange: Bool
    var text = ""
    var selection = NSRange(location: 0, length: 0)
    var marked: NSRange?

    init(app: String, tellsRange: Bool) {
        self.app = app
        self.tellsRange = tellsRange
        super.init()
    }

    static func plain(_ value: Any?) -> String { (value as? NSAttributedString)?.string ?? value as? String ?? "" }
    private func fits(_ range: NSRange) -> Bool {
        range.location != NSNotFound && range.length != NSNotFound && NSMaxRange(range) <= (text as NSString).length
    }
    private func place(for range: NSRange) -> NSRange { fits(range) ? range : marked ?? selection }

    func insertText(_ string: Any!, replacementRange: NSRange) {
        let s = Self.plain(string), range = place(for: replacementRange)
        text = (text as NSString).replacingCharacters(in: range, with: s)
        marked = nil
        selection = NSRange(location: range.location + (s as NSString).length, length: 0)
    }
    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
        let s = Self.plain(string), range = place(for: replacementRange)
        text = (text as NSString).replacingCharacters(in: range, with: s)
        let length = (s as NSString).length
        marked = length == 0 ? nil : NSRange(location: range.location, length: length)
        selection = NSRange(location: range.location + min(max(selectionRange.location, 0), length), length: 0)
    }
    func selectedRange() -> NSRange { tellsRange ? selection : NSRange(location: NSNotFound, length: NSNotFound) }
    func markedRange() -> NSRange { marked ?? NSRange(location: NSNotFound, length: 0) }
    func attributedSubstring(from range: NSRange) -> NSAttributedString! {
        guard fits(range) else { return nil }
        return NSAttributedString(string: (text as NSString).substring(with: range))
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
    func uniqueClientIdentifierString() -> String! { "webview-selection-tests-\(app)" }
    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { nil }
    func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect {
        NSRect(x: 420, y: 560, width: 1, height: 18)
    }
}

/// A value set once, off the main thread, and read on it.
final class WVBox<Value> {
    private let lock = NSLock()
    private var stored: Value?
    var value: Value? {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }
}

@MainActor
enum WV {
    /// The apps typed in, by kind: a web view host (Microsoft Teams's id, its bundle Teams's Contents/Frameworks as
    /// measured), a Chromium browser (Chrome's id: told by it, no bundle), an Electron app.
    static let apps: [String: (id: String, frameworks: [String]?)] = [
        "webview": ("com.microsoft.teams2", ["MSWebView2.framework"]),
        "chrome": ("com.google.Chrome", nil),
        "electron": ("com.example.electron", ["Electron Framework.framework", "Squirrel.framework"]),
    ]
    static let fieldElement = "wv-field"
    static var controller: AllInOneIMEInputController!
    static var field: WVField!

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

    // MARK: The app typed in, in the Dock's process

    /// The Dock's process: it runs on every Mac with a login, so the input method finds a process for the app typed in
    /// (`FocusedField.process(of:)`), as it finds Teams's on screen. Nothing is asked of the Dock itself: its pid only
    /// names the stand-ins' application element ("app:<pid>"), and no Accessibility call reaches it.
    static let dock: NSRunningApplication = {
        var running: [NSRunningApplication] = []
        WVClock.really(5) {
            running = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock")
            return running.count == 1
        }
        guard running.count == 1, let dock = running.first else { fail("no single process runs the Dock (\(running.count))") }
        return dock
    }()
    static var appElement: String { "app:\(dock.processIdentifier)" }

    /// `app` told to run in the Dock's process (`+[NSRunningApplication runningApplicationsWithBundleIdentifier:]`, which
    /// `FocusedField` and `AllInOneIMEInputController.chromiumApps`'s `locate` ask), and that process's bundle told as
    /// `bundle` where one is given (`-bundleURL`, which `locate` takes): the only two answers of the system the child
    /// changes. Checked before the run goes on.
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

    // MARK: Accessibility, as the stand-ins tell it

    /// The app's tree awake, as when its password check told no password field: its focused element `fieldElement`, a
    /// text area (no subrole), "hello" selected in it; `AXEnhancedUserInterface` readable and off on its application
    /// element, so that a wake takes it over (`PageContextReader.wake`) and its release reads it back off.
    static func standIns() {
        wvTrusted(1)
        let app = appElement, pid = dock.processIdentifier
        wvPutBool(app, "AXEnhancedUserInterface", 0)
        wvPutString(app, "AXFocusedUIElement", fieldElement)
        wvPutString(fieldElement, "AXRole", "AXTextArea")
        wvPutPid(fieldElement, pid)
        wvPutString(fieldElement, "AXSelectedText", "hello")
        wvPutRange(fieldElement, "AXSelectedTextRange", 0, 5)
        wvPutString(fieldElement, "AXValue", "hello")
    }

    /// The app's page tree let go (in a Chromium browser, before the key, and before the window's read): its own element
    /// tells no focused element until `AXEnhancedUserInterface` is set true on it (`wvTellFocusOnceSwitched`). The
    /// system-wide element tells the field all the while and the focused application, as macOS resolves the system-wide
    /// focus through that application (#362: it is the application's own answer, so it can't tell what the application's
    /// element doesn't). `ownElementTellsAllTheWhile` (a web view host, whose read after the key is a non-Chromium app's
    /// and goes through no page-tree switch): the application's element tells the field all the while too, so that a
    /// read without the switch (`SelectedText.readWithAccessibility`) finds it through the application.
    static func treeAsleep(ownElementTellsAllTheWhile: Bool = false) {
        wvPutString("sys", "AXFocusedApplication", appElement)
        wvPutString("sys", "AXFocusedUIElement", fieldElement)
        if ownElementTellsAllTheWhile { return }
        wvRemove(appElement, "AXFocusedUIElement")
        wvTellFocusOnceSwitched(app: appElement, field: fieldElement)
    }

    /// Every Accessibility call made so far: kind (copy, set, param, multiple, action), element, attribute, value, thread.
    static func calls() -> [[String]] {
        guard let pointer = wvCalls() else { return [] }
        defer { free(pointer) }
        return String(cString: pointer).split(separator: "\n").map { $0.split(separator: "|", omittingEmptySubsequences: false).map(String.init) }
    }

    /// What the calls say: the values `AXEnhancedUserInterface` was set to on the app's element, in order, and how often
    /// it was read there (the page-tree switch's path: `PageContextReader.wake` reads it first); how often
    /// `AXManualAccessibility` was set true there (an Electron app's wake); and, from call `since` on (the key), how often
    /// the app's focused element and a selected text were asked.
    static func sayCalls(since: Int) {
        let all = calls(), app = appElement
        let later = all.count > since ? Array(all[since...]) : []
        func on(_ call: [String], _ kind: String, _ attribute: String) -> Bool {
            call.count == 5 && call[0] == kind && call[1] == app && call[2] == attribute
        }
        say("enhancedSets", all.filter { on($0, "set", "AXEnhancedUserInterface") }.map { $0[3] }.joined(separator: ","))
        say("enhancedReads", all.filter { on($0, "copy", "AXEnhancedUserInterface") }.count)
        say("manualSets", all.filter { on($0, "set", "AXManualAccessibility") && $0[3] == "true" }.count)
        say("focusReadsAfterKey", later.filter { on($0, "copy", "AXFocusedUIElement") }.count)
        say("selectedTextReadsAfterKey", later.filter { $0.count == 5 && $0[0] == "copy" && $0[2] == "AXSelectedText" }.count)
        say("axCallList", all.map { $0.joined(separator: "|") }.joined(separator: " ; "))
    }

    // MARK: The controller

    /// A controller of English only, the command trigger "~" (Obsidian's harness's, which starts a draft as "@" does),
    /// nothing of the user's; the app kinds, the selection reads and the password check as shipped.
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
        controller.services.converter = Converter(loadConfig: { settings }, appleModel: WVModel())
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

    /// A key down as AppKit hands it over: whether the input method took it. The run loop isn't turned: what the key
    /// started after it (a read off the main thread) answers only once it is.
    static func press(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) -> Bool {
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                           timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
                                           characters: characters, charactersIgnoringModifiers: characters, isARepeat: false,
                                           keyCode: code) else { fail("no key event") }
        return controller.handle(event, client: field)
    }

    /// What the app is told to be (`AllInOneIMEInputController.chromiumApps`, as shipped, over the bundle told).
    static func sayKind(_ app: String) {
        let known = AllInOneIMEInputController.chromiumApps
        say("kind", "browser=\(ChromiumApps.isBrowser(app)) chromium=\(known.isChromium(app)) electron=\(known.isElectron(app)) "
            + "webViewHost=\(known.isWebViewHost(app))")
    }

    /// `select:<kind>:<caret|norange>`: the field of `kind`'s app focused (its password check answered by the
    /// stand-ins: none), its page tree let go (`treeAsleep`) but in an Electron app, the trigger key pressed, and what
    /// followed it.
    static func select(_ kind: String, _ tells: String) {
        guard let entry = apps[kind], ["caret", "norange"].contains(tells) else { fail("unknown way select:\(kind):\(tells)") }
        let (app, frameworks) = entry
        tell(app, bundle: frameworks.map { bundle(kind, $0) })
        standIns()
        make()
        let asked = WVBox<Int>()
        asked.value = 0
        let front = controller.services.frontContext
        controller.services.frontContext = { app in
            asked.value = (asked.value ?? 0) + 1
            return front?(app)
        }
        field = WVField(app: app, tellsRange: tells == "caret")
        controller.clientOverride = field
        controller.apply(controller.session.handle(.focus(FieldInfo(app: app))).outputs, client: field)
        pump(0.6)
        controller.composer.setInputMode(.english)
        sayKind(app)
        // An Electron app's tree, woken as its field took the focus, stays built.
        if kind != "electron" { treeAsleep(ownElementTellsAllTheWhile: kind == "webview") }
        let before = calls().count
        say("handled", press("~", 0x32, .shift))
        say("pendingAfterKey", controller.composer.selectionPending)
        say("composing", controller.composer.isComposing)
        pump(8) { !controller.composer.selectionPending }
        pump(0.8)  // the page let go, on its own queue
        say("pendingAtEnd", controller.composer.selectionPending)
        say("selection", controller.composer.selection?.text ?? "")
        say("frontAsked", asked.value ?? -1)
        sayCalls(since: before)
    }

    /// `front:webview`: the window in front read for a request that points at it, in a web view host, as the session
    /// asks the Mac for it (`SessionServices.frontContext`, `FrontContextReader`), off the main thread; what it set.
    static func front(_ kind: String) {
        guard kind == "webview", let entry = apps[kind] else { fail("unknown way front:\(kind)") }
        let (app, frameworks) = entry
        tell(app, bundle: frameworks.map { bundle(kind, $0) })
        standIns()
        treeAsleep()
        make()
        sayKind(app)
        guard let reader = controller.services.frontContext?(app) else { fail("no reader of the window in front for \(app)") }
        let outcome = WVBox<String>()
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                outcome.value = try reader() == nil ? "nothing" : "read"
            } catch {
                outcome.value = "refused: \(error)"
            }
        }
        pump(15) { outcome.value != nil }
        pump(0.8)  // the page let go, on its own queue
        say("front", outcome.value ?? "not done in 15 s")
        sayCalls(since: 0)
    }

    static func main() {
        let way = arguments.first ?? ""
        let parts = way.split(separator: ":").map(String.init)
        switch (parts.first, parts.count) {
        case ("select", 3): select(parts[1], parts[2])
        case ("front", 2): front(parts[1])
        case ("front", 3) where parts[1] == "lark": lark(parts[2])
        case ("front", 4) where parts[1] == "tree": tree(kind: parts[2], parts[3])
        case ("front", 5) where parts[1] == "script": scripted(kind: parts[2], tree: parts[3], script: parts[4])
        case ("wakes", 2): wakes(parts[1])
        case ("coldwakes", 2): coldWakes(parts[1])
        case ("gray", _): gray(Array(parts.dropFirst()))
        case ("hidden", 2): hiddenBox(parts[1])
        default: fail("unknown way \(way)")
        }
        exit(0)
    }
}

\#(LarkClockChild.source)
\#(LarkFrontContextChild.source)
\#(LarkWebAreaWaitChild.source)
\#(SuggestionGrayChild.source)
\#(HiddenEditorBoxChild.source)
MainActor.assumeIsolated { WV.main() }
exit(0)
"""#

    static let extraStubs = #"""

void aio_ax_put_bool(const char *element, const char *attribute, int on) {
    aio_ax_put_value(element, attribute, on ? kCFBooleanTrue : kCFBooleanFalse);
}
"""#
}
