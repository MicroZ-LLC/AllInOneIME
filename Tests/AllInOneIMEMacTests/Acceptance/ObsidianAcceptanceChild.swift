extension ObsidianChild {

    static let swift = #"""

import OSLog

signal(SIGTERM, SIG_DFL)
Platform.current.secrets = .inMemory()

@_silgen_name("aio_ax_put_string") func obsPutString(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ value: UnsafePointer<CChar>)
@_silgen_name("aio_ax_put_range") func obsPutRange(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ location: Int, _ length: Int)
@_silgen_name("aio_ax_put_pid") func obsPutPid(_ element: UnsafePointer<CChar>, _ pid: Int32)
@_silgen_name("aio_ax_remove") func obsRemove(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>)
@_silgen_name("aio_ax_sleeps") func obsSleeps(_ app: UnsafePointer<CChar>, _ wakeAfter: Double)
@_silgen_name("aio_ax_trusted") func obsTrusted(_ on: Int32)
@_silgen_name("aio_ax_calls") func obsCalls() -> UnsafeMutablePointer<CChar>?

struct ObsModel: AppleModelBackend {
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
Platform.current.onDeviceModel = ObsModel()

final class ObsField: NSObject, IMKTextInput {
    enum Tells { case readable, unreadable, noRange }
    let app: String
    var tells: Tells
    var text = ""
    var selection = NSRange(location: 0, length: 0)
    var marked: NSRange?
    var tellsLength = true
    private(set) var calls: [String] = []

    init(app: String, tells: Tells = .readable) {
        self.app = app
        self.tells = tells
        super.init()
    }

    var markedText: String { marked.map { (text as NSString).substring(with: $0) } ?? "" }
    static func shown(_ range: NSRange) -> String {
        range.location == NSNotFound ? "{NotFound}" : "{\(range.location), \(range.length)}"
    }
    static func plain(_ value: Any?) -> String { (value as? NSAttributedString)?.string ?? value as? String ?? "" }
    private func fits(_ range: NSRange) -> Bool {
        range.location != NSNotFound && range.length != NSNotFound && NSMaxRange(range) <= (text as NSString).length
    }
    private func place(for range: NSRange) -> NSRange { fits(range) ? range : marked ?? selection }

    func insertText(_ string: Any!, replacementRange: NSRange) {
        let s = Self.plain(string)
        calls.append("insert \(s)@\(Self.shown(replacementRange))")
        let range = place(for: replacementRange)
        text = (text as NSString).replacingCharacters(in: range, with: s)
        marked = nil
        selection = NSRange(location: range.location + (s as NSString).length, length: 0)
    }
    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
        let s = Self.plain(string)
        calls.append("mark \(s)@\(Self.shown(replacementRange))")
        let range = place(for: replacementRange)
        text = (text as NSString).replacingCharacters(in: range, with: s)
        let length = (s as NSString).length
        marked = length == 0 ? nil : NSRange(location: range.location, length: length)
        selection = NSRange(location: range.location + min(max(selectionRange.location, 0), length), length: 0)
    }
    func selectedRange() -> NSRange { tells == .noRange ? NSRange(location: NSNotFound, length: NSNotFound) : selection }
    func markedRange() -> NSRange { marked ?? NSRange(location: NSNotFound, length: 0) }
    func attributedSubstring(from range: NSRange) -> NSAttributedString! {
        guard tells == .readable, fits(range) else { return nil }
        return NSAttributedString(string: (text as NSString).substring(with: range))
    }
    func length() -> Int { tellsLength ? (text as NSString).length : 0 }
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
    func uniqueClientIdentifierString() -> String! { "obsidian-tests-\(app)" }
    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { nil }
    func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect {
        NSRect(x: 420, y: 560, width: 1, height: 18)
    }
}

@MainActor
enum Obs {
    static let electron = "com.apple.dock"
    static let native = "com.example.obsidian-tests.native"
    static let textEdit = "com.apple.TextEdit"
    static var controller: AllInOneIMEInputController!
    static var field: ObsField!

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

    static let arrivalLimit: TimeInterval = 10

    static func pump(atLeast seconds: TimeInterval, until arrived: () -> Bool) {
        pump(seconds)
        guard !arrived() else { return }
        pump(arrivalLimit, until: arrived)
        pump(seconds)
    }

    static var identityReads = 0

    static func passwordFieldAnswered(in app: String) -> Bool {
        let trigger = KeyEvent(keyCode: 0x32, characters: controller.services.loadSettings().commandTrigger, modifiers: .shift)
        let context = FieldContext(read: [.secure, .beforeCaret], field: FieldInfo(app: app), beforeCaret: .nothing)
        let wants = controller.session.fieldWants(for: trigger, given: context)
        return wants.contains(.beforeCaret) && !wants.contains(.passwordField)
    }

    static var pid: pid_t {
        var running: [NSRunningApplication] = []
        pump(arrivalLimit) {
            running = NSRunningApplication.runningApplications(withBundleIdentifier: electron)
            return running.count == 1
        }
        guard running.count == 1, let pid = running.first?.processIdentifier else {
            fail("no single process runs \(electron) (\(running.count)): the app the tests type in needs one")
        }
        return pid
    }
    static var app: String { "app:\(pid)" }

    static func focus(_ name: String, in owner: String, role: String = "AXTextArea", subrole: String? = nil, pid: pid_t? = nil) {
        obsPutString(owner, "AXFocusedUIElement", name)
        if owner == "sys" {
            let application = "app:\(pid ?? Obs.pid)"
            obsPutString(owner, "AXFocusedApplication", application)
            obsPutString(application, "AXFocusedUIElement", name)
        }
        obsPutString(name, "AXRole", role)
        if let subrole { obsPutString(name, "AXSubrole", subrole) } else { obsRemove(name, "AXSubrole") }
        if let pid { obsPutPid(name, pid) }
    }

    static func selected(_ text: String, at range: NSRange, in name: String) {
        obsPutString(name, "AXSelectedText", text)
        obsPutRange(name, "AXSelectedTextRange", range.location, range.length)
        obsPutString(name, "AXValue", text)
    }

    static func calls() -> [[String]] {
        guard let pointer = obsCalls() else { return [] }
        defer { free(pointer) }
        return String(cString: pointer).split(separator: "\n").map { $0.split(separator: "|", omittingEmptySubsequences: false).map(String.init) }
    }

    static func sayCalls() {
        let all = calls()
        let manual = all.filter { $0.count == 5 && $0[0] == "set" && $0[1] == app && $0[2] == "AXManualAccessibility" && $0[3] == "true" }
        say("manualSets", manual.count)
        say("manualSetsOnMain", manual.filter { $0[4] == "main" }.count)
        say("otherSets", all.filter { $0.count == 5 && $0[0] == "set" && !($0[1] == app && $0[2] == "AXManualAccessibility") }
            .map { $0.joined(separator: "|") }.joined(separator: " ; "))
        let appFocus = all.filter { $0.count == 5 && $0[0] == "copy" && $0[1] == app && $0[2] == "AXFocusedUIElement" }
        say("appFocusReads", appFocus.count)
        say("appFocusReadsOnMain", appFocus.filter { $0[4] == "main" }.count)
        say("axCalls", all.count)
        say("axCallsOnMain", all.filter { $0.last == "main" }.map { $0.joined(separator: "|") }.joined(separator: " ; "))
        say("axCallList", all.map { $0.joined(separator: "|") }.joined(separator: " ; "))
    }

    static func logLines() -> [String] {
        guard let store = try? OSLogStore(scope: .currentProcessIdentifier),
              let entries = try? store.getEntries(matching: NSPredicate(format: "subsystem == %@", "com.allinoneime.inputmethod.AllInOneIME"))
        else { return ["the log can't be read"] }
        return entries.compactMap { ($0 as? OSLogEntryLog)?.composedMessage }
    }

    static func make(passwordField: Bool?? = .none) {
        NSApplication.shared.setActivationPolicy(.accessory)
        KeyGuard.shared.disabled = true
        ClipboardHistoryShared.isolated = true
        AllInOneIMEInputController.microphoneAllowed = false
        (GhostOverlay.invisible, CandidatePanel.invisible) = (true, true)
        CandidatePanel.shared.ignoresMouseEvents = true
        LearnedShared.store = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
        if case let .some(told) = passwordField { AllInOneIMEInputController.focusedFieldReaders.isSecure = { _ in told } }
        let keeper = DraftKeeper.shared
        let readIdentity = keeper.readers.fieldIdentity
        keeper.readers.fieldIdentity = { app in
            defer { DispatchQueue.main.async { MainActor.assumeIsolated { Obs.identityReads += 1 } } }
            return readIdentity(app)
        }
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
        config.customCommands = [CustomCommand(name: "bold", type: .snippet, text: "**{selection}**")]
        config.typeOut = false
        let settings = config
        controller.services.loadSettings = { settings }
        controller.services.converter = Converter(loadConfig: { settings }, appleModel: ObsModel())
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
        controller.chromiumApp = { $0 == Obs.electron }
        controller.electronApp = { $0 == Obs.electron }
        controller.applySettings()
    }

    static var keysReachingPage: [String] = []

    static func press(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                                     windowNumber: 0, context: nil, characters: characters, charactersIgnoringModifiers: characters,
                                     isARepeat: false, keyCode: code)!
        let (markedBefore, before) = (field.marked != nil, field.calls.count)
        let took = controller.handle(event, client: field)
        let insertedWithNoRange = field.calls[before...].contains { call in
            guard call.hasPrefix("insert "), call.hasSuffix("@{NotFound}") else { return false }
            return call.dropFirst("insert ".count).dropLast("@{NotFound}".count).utf16.count > 1
        }
        if took, field.app == electron, !markedBefore, field.marked == nil, !insertedWithNoRange { keysReachingPage.append(characters) }
        if !took, characters.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value < 0xF700 }) {
            field.insertText(characters, replacementRange: NSRange(location: NSNotFound, length: 0))
        }
        pump(0.05)
    }
    static func trigger() { press("~", 0x32, .shift) }
    static func type(_ letters: String) { for ch in letters { press(String(ch), SelfTest.keyCodes[ch] ?? 0) } }

    static var panel: Bool { CandidatePanel.shared.isShowing }
    static var restored: Bool { !controller.session.keepsDraft && controller.composer.isComposing && panel }
    static var input: String { controller.session.panelModel().input?.text ?? "" }

    static func startDraft(inPasswordField: Bool = false) {
        controller.activateServer(field)
        controller.composer.setInputMode(.english)
        pump(0.3)
        if inPasswordField { say("passwordFieldAnswered", pump(arrivalLimit) { passwordFieldAnswered(in: field.app) }) }
        let readsBefore = identityReads
        trigger()
        press("q", 12)
        if inPasswordField {
            pump(atLeast: 0.4) { !controller.composer.isComposing || identityReads > readsBefore }
        } else {
            pump(atLeast: 0.4) { DraftKeeper.shared.elementTypedIn(by: controller) != nil }
        }
        say("inputBefore", input)
    }

    static func leaveAndReturn(_ round: String = "", meanwhile: () -> Void = {}) {
        controller.deactivateServer(field)
        say("keptOnLeave" + round, controller.session.keepsDraft)
        say("panelOnLeave" + round, panel)
        pump(0.2)
        meanwhile()
        controller.activateServer(field)
        pump(atLeast: 0.6) { !controller.session.keepsDraft }
        say("restored" + round, restored)
        say("input" + round, input)
        say("composing" + round, controller.composer.isComposing)
        say("kept" + round, controller.session.keepsDraft)
        say("panel" + round, panel)
        say("typed" + round, field.text)
    }

    static func kept(_ way: String) {
        obsTrusted(way.hasSuffix("-noax") ? 0 : 1)
        let (app, pid) = (Obs.app, Obs.pid)
        switch way {
        case "obsidian-wakes", "obsidian-focus-moves", "obsidian-other", "obsidian-password":
            obsSleeps(app, 0)
            if way == "obsidian-password" {
                focus("obsidian-password", in: app, role: "AXTextField", subrole: "AXSecureTextField", pid: pid)
            } else {
                focus("obsidian-note", in: app, pid: pid)
            }
        case "obsidian-never", "obsidian-never-noax", "obsidian-secure":
            obsSleeps(app, -1)
        case "chrome-same", "chrome-other":
            focus("chrome-field-a", in: "sys", role: "AXTextField", pid: pid)
            focus("chrome-field-a", in: app, role: "AXTextField", pid: pid)
        case "native-none":
            break
        default:
            fail("unknown way kept:\(way)")
        }
        make()
        if way.hasPrefix("chrome-") { controller.electronApp = { _ in false } }
        field = ObsField(app: way == "native-none" ? native : electron)
        startDraft(inPasswordField: way == "obsidian-password")
        switch way {
        case "obsidian-wakes":
            pump(0.5)
            leaveAndReturn()
            pump(0.5)
            leaveAndReturn("Again")
        case "obsidian-focus-moves":
            focus("obsidian-search", in: app, role: "AXTextField", pid: pid)
            pump(atLeast: 0.8) { !controller.composer.isComposing }
            say("composingAfterMove", controller.composer.isComposing)
            say("keptAfterMove", controller.session.keepsDraft)
            say("typedAfterMove", field.text)
        case "obsidian-other":
            leaveAndReturn { focus("obsidian-search", in: app, role: "AXTextField", pid: pid) }
        case "chrome-other":
            leaveAndReturn {
                focus("chrome-field-b", in: "sys", role: "AXTextField", pid: pid)
                focus("chrome-field-b", in: app, role: "AXTextField", pid: pid)
            }
        case "obsidian-secure":
            leaveAndReturn { controller.services.secureInputActive = { true } }
        default:
            leaveAndReturn()
        }
        say("drops", logLines().filter { $0.hasPrefix("the kept draft is dropped") || $0.hasPrefix("back in the field") }.joined(separator: " ¶ "))
        sayCalls()
    }

    static func selectionField(app: String, tells: ObsField.Tells, passwordField: Bool?? = .none) {
        make(passwordField: passwordField)
        field = ObsField(app: app, tells: tells)
        field.text = "hello"
        field.selection = NSRange(location: 0, length: 5)
        controller.clientOverride = field
        controller.apply(controller.session.handle(.focus(FieldInfo(app: app))).outputs, client: field)
        pump(atLeast: 0.6) { passwordFieldAnswered(in: app) }
        controller.composer.setInputMode(.english)
    }

    static func bold() {
        let start = ProcessInfo.processInfo.systemUptime
        trigger()
        say("triggerCalls", field.calls.joined(separator: " | "))
        pump(arrivalLimit) { !controller.composer.selectionPending }
        say("settled", String(format: "%.2f", ProcessInfo.processInfo.systemUptime - start))
        let typing = field.calls.count
        type("bold")
        pump(atLeast: 0.4) { field.marked == nil }
        say("typingCalls", field.calls[typing...].joined(separator: " | "))
        say("beforeReturn", "\(field.text)|\(ObsField.shown(field.selection))")
        say("selectionRead", controller.composer.selection?.text ?? "")
        say("header", SessionText.selectionHeader(controller.composer, language: "en") ?? "")
        say("rows", controller.panelModel().rows.map { "\($0.label)|\($0.text)" }.joined(separator: " ¦ "))
        let before = field.calls.count
        press("\r", VirtualKey.returnKey)
        pump(arrivalLimit) { field.marked == nil && field.text.contains("**") }
        pump(0.5)
        say("pickCalls", field.calls[before...].joined(separator: " | "))
        say("returnReachedPage", keysReachingPage.contains("\r"))
        say("document", field.text)
        say("marked", field.markedText)
        say("composing", controller.composer.isComposing)
        let logs = logLines()
        say("logs", logs.filter { $0.localizedCaseInsensitiveContains("selection") || $0.contains("inserted") || $0.contains("caret") }
            .joined(separator: " ¶ "))
        say("logSelectionReadAX", logs.contains { $0.hasPrefix("selection read (AX") })
        say("logSelectionReadIMK", logs.contains { $0.hasPrefix("selection read (IMK") })
        say("logSelectionReplacedByRange", logs.contains { $0.hasPrefix("selection replaced (its range") })
        say("logInsertedAtTheCaret", logs.contains { $0.contains("inserted at the caret, selection not told") })
        say("logHasTheText", logs.contains { $0.contains("hello") })
        sayCalls()
    }

    static func selection(_ way: String) {
        obsTrusted(1)
        let (app, pid) = (Obs.app, Obs.pid)
        switch way {
        case "obsidian-ax-awake":
            focus("obsidian-note", in: app, pid: pid)
            selected("hello", at: NSRange(location: 0, length: 5), in: "obsidian-note")
            selectionField(app: electron, tells: .unreadable)
        case "obsidian-ax-wakes", "obsidian-ax-wakes-real":
            obsSleeps(app, 0.2)
            focus("obsidian-note", in: app, pid: pid)
            selected("hello", at: NSRange(location: 0, length: 5), in: "obsidian-note")
            selectionField(app: electron, tells: .unreadable, passwordField: way == "obsidian-ax-wakes" ? .some(false) : .none)
        case "obsidian-none", "obsidian-none-real":
            obsSleeps(app, -1)
            selectionField(app: electron, tells: .unreadable, passwordField: way == "obsidian-none" ? .some(false) : .none)
        case "obsidian-no-range":
            obsSleeps(app, -1)
            selectionField(app: electron, tells: .noRange, passwordField: .some(false))
        case "obsidian-imk":
            focus("obsidian-note", in: app, pid: pid)
            selected("hello", at: NSRange(location: 0, length: 5), in: "obsidian-note")
            selectionField(app: electron, tells: .readable)
        case "textedit-imk":
            selectionField(app: textEdit, tells: .readable, passwordField: .some(false))
        case "textedit-unreadable":
            selectionField(app: textEdit, tells: .unreadable, passwordField: .some(false))
        case "native-ax-sys":
            focus("native-field", in: "sys", role: "AXTextArea", pid: pid)
            selected("hello", at: NSRange(location: 0, length: 5), in: "native-field")
            selectionField(app: native, tells: .noRange, passwordField: .some(false))
        default:
            fail("unknown way sel:\(way)")
        }
        bold()
    }

    static func bundle(_ name: String, _ frameworks: [String], in folder: URL) -> URL {
        let app = folder.appendingPathComponent(name + ".app", isDirectory: true)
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

    static func wakes() {
        make()
        guard let shipped = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else { fail("no input controller") }
        let weChat = "com.tencent.xinWeChat"
        let browsers = ["com.google.Chrome", "com.google.Chrome.canary", "org.chromium.Chromium", "com.brave.Browser",
                        "com.microsoft.edgemac", "company.thebrowser.Browser", "com.vivaldi.Vivaldi", "com.operasoftware.Opera",
                        "com.google.Chrome.app.abcdefghijklmnop"]
        say("browsers", browsers.count)
        say("shippedElectronBrowsers", browsers.filter { shipped.electronApp($0) }.joined(separator: ","))
        say("shippedWakesBrowsers", browsers.filter { shipped.wakesTree($0) }.joined(separator: ","))
        say("shippedChromiumBrowsers", browsers.filter { shipped.chromiumApp($0) }.count)
        say("shippedElectronWeChat", shipped.electronApp(weChat))
        say("shippedWakesWeChat", shipped.wakesTree(weChat))
        say("shippedChromiumWeChat", shipped.chromiumApp(weChat))
        say("shippedWakesNone", shipped.wakesTree(nil) || shipped.wakesTree(""))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("first-letter-wake-\(UUID().uuidString)",
                                                                                   isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let electron = bundle("Electron", ["Electron Framework.framework", "Squirrel.framework", "Mantle.framework"], in: folder)
        let bundles: [String: URL] = [
            "com.example.electron": electron,
            "com.example.chrome-like": bundle("Chrome", ["Google Chrome Framework.framework"], in: folder),
            "com.example.cef": bundle("CEF", ["Chromium Embedded Framework.framework"], in: folder),
            "com.example.native": bundle("Native", ["Sparkle.framework"], in: folder),
            "com.google.Chrome": electron, "com.brave.Browser": electron, weChat: electron,
        ]
        let known = ChromiumApps.Known(now: { 100 }) { bundles[$0] }
        controller.chromiumApp = { _ in true }
        controller.electronApp = { known.isElectron($0) }
        for id in bundles.keys.sorted() + ["com.example.gone"] {
            say("wakes " + id, controller.wakesTree(id))
            say("fieldAppWakes " + id, controller.fieldApp(id).chromium)
        }
        controller.chromiumApp = { _ in false }
        say("wakesElectronNotChromium", controller.wakesTree("com.example.electron"))
        controller.electronApp = { _ in true }
        say("wakesWeChatToldElectron", controller.wakesTree(weChat))
        say("fieldAppWakesWeChatToldElectron", controller.fieldApp(weChat).chromium)
    }


    static let lark = "com.larksuite.larkApp"
    static let larkBrowser = "com.google.Chrome"
    static let finder = "com.apple.finder"
    static let larkPlaceholder = "Message yourself to keep a memo\u{FEFF}"

    static func asChromiumNotElectron(_ id: String) {
        controller.chromiumApp = { $0 == id }
        controller.electronApp = { _ in false }
    }

    static func keyDown(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = [], on target: AllInOneIMEInputController,
                        in typed: ObsField) -> Bool {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                                     windowNumber: 0, context: nil, characters: characters, charactersIgnoringModifiers: characters,
                                     isARepeat: false, keyCode: code)!
        let took = target.handle(event, client: typed)
        if !took, characters.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value < 0xF700 }) {
            typed.insertText(characters, replacementRange: NSRange(location: NSNotFound, length: 0))
        }
        pump(0.05)
        return took
    }

    static func larkKept(_ way: String) {
        obsTrusted(1)
        make()
        let first = controller!
        make()
        let second = controller!
        controller = first
        let id = way == "browser" ? larkBrowser : lark
        asChromiumNotElectron(id)
        let firstField = ObsField(app: id)
        let secondField = ObsField(app: finder)
        field = firstField
        startDraft()
        if way == "caret-saved-unknown" { firstField.tells = .noRange }
        first.deactivateServer(firstField)
        say("keptOnLeave", first.session.keepsDraft)
        say("panelOnLeave", panel)
        pump(0.2)
        focus("finder-field", in: "sys", role: "AXTextField", pid: 1)
        second.activateServer(secondField)
        pump(0.3)
        say("keptAfterSettle", first.session.keepsDraft)
        if way == "key-elsewhere" {
            (controller, field) = (second, secondField)
            press("s", 1)
            (controller, field) = (first, firstField)
            say("keptAfterKey", first.session.keepsDraft)
        }
        second.deactivateServer(secondField)
        obsRemove("sys", "AXFocusedUIElement")
        obsRemove("sys", "AXFocusedApplication")
        if way == "caret" { firstField.insertText("zz", replacementRange: NSRange(location: NSNotFound, length: 0)) }
        if way == "secure" { first.services.secureInputActive = { true } }
        if way == "caret-saved-unknown" { firstField.tells = .readable }
        if way == "caret-now-unknown" { firstField.tells = .noRange }
        first.activateServer(firstField)
        pump(atLeast: 0.6) { !first.session.keepsDraft }
        say("restored", restored)
        say("input", input)
        say("composing", first.composer.isComposing)
        say("kept", first.session.keepsDraft)
        say("panel", panel)
        say("typed", firstField.text + secondField.text)
        say("drops", logLines().filter { $0.hasPrefix("the kept draft is dropped") || $0.hasPrefix("back in the field") }.joined(separator: " ¶ "))
    }

    static func larkKey(_ way: String) {
        obsTrusted(1)
        make(passwordField: Bool??.some(nil))
        let magic = way.hasPrefix("at-") ? "@" : "~"
        var settings = controller.services.loadSettings()
        settings.commandTrigger = magic
        let changed = settings
        controller.services.loadSettings = { changed }
        controller.applySettings()
        asChromiumNotElectron(lark)
        let typedIn = ObsField(app: lark)
        typedIn.tellsLength = false
        if way.hasSuffix("-ab") {
            typedIn.text = "ab"
            typedIn.selection = NSRange(location: 2, length: 0)
        } else {
            typedIn.text = larkPlaceholder
            typedIn.selection = NSRange(location: (larkPlaceholder as NSString).length, length: 0)
        }
        field = typedIn
        controller.clientOverride = typedIn
        say("textBefore", typedIn.text)
        controller.activateServer(typedIn)
        pump(atLeast: 0.6) { passwordFieldAnswered(in: lark) }
        controller.composer.setInputMode(.english)
        let took = magic == "@" ? keyDown("@", 0x13, .shift, on: controller, in: typedIn) : keyDown("~", 0x32, .shift, on: controller, in: typedIn)
        pump(atLeast: 0.6) { typedIn.marked == nil }
        say("took", took)
        say("panel", panel)
        say("draft", controller.composer.draft)
        say("text", typedIn.text)
        say("calls", typedIn.calls.joined(separator: " | "))
        say("composing", controller.composer.isComposing)
        say("drops", logLines().joined(separator: " ¶ "))
    }

    static func main() {
        let way = arguments.first ?? ""
        if way.hasPrefix("lark-kept:") {
            larkKept(String(way.dropFirst("lark-kept:".count)))
        } else if way.hasPrefix("lark-key:") {
            larkKey(String(way.dropFirst("lark-key:".count)))
        } else if way.hasPrefix("kept:") {
            kept(String(way.dropFirst("kept:".count)))
        } else if way.hasPrefix("sel:") {
            selection(String(way.dropFirst("sel:".count)))
        } else if way == "wake:apps" {
            wakes()
        } else {
            fail("unknown way \(way)")
        }
        exit(0)
    }
}

MainActor.assumeIsolated { Obs.main() }
exit(0)
"""#
}
