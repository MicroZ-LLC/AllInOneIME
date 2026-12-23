import Foundation

enum BlankSelectionChild {
    struct Field: Codable {
        var app: String
        var text: String
        var start: Int
        var selected: String
        var typed = ""
    }

    struct Report: Codable {
        var native: String?
        var chromium: String?
        var browser: String?
        var text = ""
        var askedAfterTheKey = false
    }

    private static let compiled = Result { try CatalystChatChild.compile(program, named: "blank-selection") }

    static func read(_ fields: [Field]) throws -> [Report] { try CatalystChatChild.ask(try compiled.get(), fields) }

    static let program = #"""
    import AllInOneIMECore
    import AllInOneIMEMac
    import AppKit
    import ApplicationServices
    import InputMethodKit
    import ObjectiveC

    @_silgen_name("aio_ax_put_value") func putValue(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ value: CFTypeRef?)
    @_silgen_name("aio_ax_put_pid") func putPid(_ element: UnsafePointer<CChar>, _ pid: Int32)
    @_silgen_name("aio_ax_put_range") func putRange(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ location: Int, _ length: Int)

    struct Field: Codable {
        var app: String
        var text: String
        var start: Int
        var selected: String
        var typed: String

        var range: NSRange { NSRange(location: start, length: (selected as NSString).length) }
    }

    struct Report: Codable {
        var native: String?
        var chromium: String?
        var browser: String?
        var text = ""
        var askedAfterTheKey = false
    }

    func fail(_ why: String) -> Never {
        print("FAILED \(why)")
        exit(3)
    }

    func printError(_ message: String) { FileHandle.standardError.write(Data((message + "\n").utf8)) }

    func option(_ name: String, in arguments: [String]) -> String? { nil }

    @MainActor
    enum Stage {
        static let field = HarnessTextClient()

        @discardableResult
        static func pump(_ seconds: TimeInterval, until done: () -> Bool = { false }) -> Bool {
            let end = Date().addingTimeInterval(seconds)
            while !done() {
                guard Date() < end else { return false }
                RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.005))
            }
            return true
        }

        static func process() -> NSRunningApplication {
            var found: [NSRunningApplication] = []
            pump(5) {
                found = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock")
                return !found.isEmpty
            }
            guard let dock = found.first else { fail("no process to stand for the app typed in") }
            return dock
        }

        static func prepare(_ apps: Set<String>, runningAs process: NSRunningApplication) {
            _ = NSApplication.shared
            Platform.current = .mac
            Platform.current.secrets = .inMemory()
            UIText.choice = "en"
            KeyGuard.shared.disabled = true
            UpdateController.shared.checksInBackground = false
            (GhostOverlay.invisible, GhostOverlay.watchesPointer, CandidatePanel.invisible) = (true, false, true)
            (CandidatePanel.shared.alphaValue, CandidatePanel.shared.ignoresMouseEvents) = (0, true)
            LearnedShared.store = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
            let listing = #selector(NSRunningApplication.runningApplications(withBundleIdentifier:))
            guard let list = class_getClassMethod(NSRunningApplication.self, listing) else { fail("no list of the running apps") }
            guard let client = class_getInstanceMethod(IMKInputController.self, #selector(IMKInputController.client)) else { fail("no field typed in") }
            let running: @convention(block) (AnyObject, NSString) -> NSArray = { _, app in apps.contains(app as String) ? [process] : [] }
            let field = field, typedIn: @convention(block) (AnyObject) -> AnyObject? = { _ in field }
            method_setImplementation(list, imp_implementationWithBlock(running))
            method_setImplementation(client, imp_implementationWithBlock(typedIn))
        }

        static func hold(_ given: Field, pid: pid_t) {
            putPid("box", pid)
            putValue("app:\(pid)", "AXFocusedUIElement", "box" as NSString)
            putValue("app:\(pid)", "AXEnhancedUserInterface", kCFBooleanFalse)
            putValue("box", "AXRole", "AXTextArea" as NSString)
            putValue("box", "AXValue", given.text as NSString)
            putValue("box", "AXSelectedText", given.selected as NSString)
            putRange("box", "AXSelectedTextRange", given.start, given.range.length)
        }

        static func read(_ given: Field, pid: pid_t) -> Report {
            hold(given, pid: pid)
            nonisolated(unsafe) var report = Report()
            let reading = Thread {
                report.native = SelectedText.readWithAccessibility(in: given.app, chromium: false)
                report.chromium = SelectedText.readWithAccessibility(in: given.app, chromium: true)
                report.browser = SelectedText.readInBrowser(given.app)
            }
            reading.start()
            guard pump(20, until: { reading.isFinished }) else { fail("the selection was not read within 20 s") }
            if !given.typed.isEmpty { (report.text, report.askedAfterTheKey) = typed(given) }
            return report
        }

        static func controller() -> AllInOneIMEInputController {
            guard let made = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else { fail("no input controller") }
            var config = Config.default
            config.setOrder([Language.english])
            (config.autocomplete, config.typeOut, config.provider, config.findRaycastScripts) = (false, false, .apple, false)
            let settings = config
            var services = made.services
            services.loadSettings = { settings }
            services.converter = Converter(loadConfig: { settings }, appleModel: AutocompleteStubModel())
            (services.secureInputActive, services.keyPressedWithin, services.pointerMovedWithin) = ({ false }, { _ in false }, { _ in false })
            (services.pointerUsedWithin, services.buttonUsedWithin) = ({ _ in false }, { _ in false })
            (services.loadCommandUsage, services.saveCommandUsage) = ({ CommandUsage() }, { _ in })
            (services.takeRenameNotice, services.loadExtensions, services.plugins) = ({ _ in nil }, { _, _ in .empty }, { _ in [] })
            made.services = services
            (made.recordApp, made.warmsUpVision, made.passwordField, made.clientOverride) = ({ _ in }, false, { false }, field)
            return made
        }

        static func typed(_ given: Field) -> (text: String, asked: Bool) {
            let controller = controller()
            (field.bundleID, field.text) = (given.app, given.text)
            field.textView.setSelectedRange(given.range)
            controller.activateServer(field)
            controller.applySettings()
            pump(0.3)
            guard let first = given.typed.first else { fail("nothing typed") }
            press(String(first), in: controller)
            guard controller.composer.isComposing else { fail("\(first) started nothing: \"\(field.text)\"") }
            let asked = controller.composer.selectionPending
            guard pump(10, until: { !controller.composer.selectionPending }) else { fail("no answer about the selection") }
            for key in given.typed.dropFirst() where !press(String(key), in: controller) { fail("the key tap passed \(key) on") }
            pump(0.2)
            press("\u{1B}", in: controller)
            pump(0.3)
            let text = field.text
            controller.deactivateServer(field)
            pump(0.3)
            return (text, asked)
        }

        @discardableResult
        static func press(_ key: String, in controller: AllInOneIMEInputController) -> Bool {
            let code = key == "\u{1B}" ? VirtualKey.escape : key.first.flatMap { SelfTest.keyCodes[$0] } ?? 0, characters = Array(key.utf16)
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true) else { fail("no key for the key tap: \(key)") }
            event.flags = key == "@" ? .maskShift : []
            event.timestamp = CGEventTimestamp(ProcessInfo.processInfo.systemUptime * 1_000_000_000)
            event.keyboardSetUnicodeString(stringLength: characters.count, unicodeString: characters)
            if controller.keyAtTap(event) == true { return true }
            guard let handedOver = NSEvent(cgEvent: event) else { fail("no key for the app to hand over: \(key)") }
            if !controller.handle(handedOver, client: field), code != VirtualKey.escape { field.insertText(key, replacementRange: field.selectedRange()) }
            return false
        }
    }

    guard let text = CommandLine.arguments.last, let data = Data(base64Encoded: text),
          let fields = try? JSONDecoder().decode([Field].self, from: data) else { fail("no field given") }
    MainActor.assumeIsolated {
        let process = Stage.process()
        Stage.prepare(Set(fields.map(\.app)), runningAs: process)
        guard let told = try? JSONEncoder().encode(fields.map { Stage.read($0, pid: process.processIdentifier) }) else { fail("the report can't be told") }
        print("READ " + String(decoding: told, as: UTF8.self))
        exit(0)
    }
    """#
}
