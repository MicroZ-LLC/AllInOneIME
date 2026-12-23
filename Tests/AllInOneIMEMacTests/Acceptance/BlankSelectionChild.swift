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
            let told: @convention(block) (AnyObject, NSString) -> NSArray = { _, app in apps.contains(app as String) ? [process] : [] }
            method_setImplementation(list, imp_implementationWithBlock(told))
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
            if !given.typed.isEmpty { report.text = typed(given) }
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

        static func typed(_ given: Field) -> String {
            let controller = controller()
            (field.bundleID, field.text) = (given.app, given.text)
            field.textView.setSelectedRange(given.range)
            controller.activateServer(field)
            controller.applySettings()
            pump(0.3)
            guard let first = given.typed.first else { return field.text }
            SelfTest.harnessType(String(first), controller, field)
            guard controller.composer.isComposing else { fail("\(first) started nothing: \"\(field.text)\"") }
            guard pump(10, until: { !controller.composer.selectionPending }) else { fail("no answer about the selection") }
            SelfTest.harnessType(String(given.typed.dropFirst()), controller, field)
            pump(0.2)
            SelfTest.harnessKey(controller, field, "\u{1B}", code: VirtualKey.escape)
            pump(0.3)
            let text = field.text
            controller.deactivateServer(field)
            pump(0.3)
            return text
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
