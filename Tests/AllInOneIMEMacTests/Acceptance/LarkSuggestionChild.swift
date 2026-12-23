import AllInOneIMETestSupport
import Foundation

enum LarkSuggestionChild {
    struct Failure: Error, CustomStringConvertible { let description: String }

    private static let compiled = Result { try compile() }

    static func run(_ request: LarkSuggestion.Request) throws -> LarkSuggestion.Report {
        let home = TestScratch.temporary("lark-suggestion-home-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let settings = ["HOME=\(home.path)", "CFFIXED_USER_HOME=\(home.path)", "AWS_CONFIG_FILE=/nonexistent", "AWS_SHARED_CREDENTIALS_FILE=/nonexistent"]
        let asked = try JSONEncoder().encode(request).base64EncodedString()
        let result = try PinyinLineRender.command(URL(fileURLWithPath: "/usr/bin/env"), settings + [try compiled.get().path, asked], timeout: 90)
        guard result.status == 0, let line = result.output.split(separator: "\n").first(where: { $0.hasPrefix("SHOWN ") }) else {
            throw Failure(description: "the input method told nothing (\(result.status)):\n\(result.output)")
        }
        return try JSONDecoder().decode(LarkSuggestion.Report.self, from: Data(line.dropFirst("SHOWN ".count).utf8))
    }

    private static func compile() throws -> URL {
        let files = FileManager.default, sources = AuditCSource.root.appendingPathComponent("Sources/AllInOneIME")
        let folder = TestScratch.temporary("lark-suggestion-child-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let main = folder.appendingPathComponent("main.swift"), executable = folder.appendingPathComponent("lark-suggestion")
        try program.write(to: main, atomically: true, encoding: .utf8)
        let words = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("LarkSuggestion.swift")
        let app = try files.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let built = try SourceCompiler.compile(repository: AuditCSource.root, sources: [main.path, words.path] + app, executable: executable, timeout: 900)
        guard built.status == 0 else { throw Failure(description: "compiling the input method:\n\(built.output)") }
        return executable
    }

    static let program = #"""
    import AllInOneIMECore
    import AllInOneIMEMac
    import AppKit
    import InputMethodKit
    import ObjectiveC

    enum Times {
        nonisolated(unsafe) static var ahead: TimeInterval = 0
        nonisolated(unsafe) static var session: TimeInterval = 1000
    }

    func fail(_ why: String) -> Never {
        print("FAILED \(why)")
        exit(3)
    }

    func printError(_ message: String) { FileHandle.standardError.write(Data((message + "\n").utf8)) }

    func option(_ name: String, in arguments: [String]) -> String? { nil }

    func replace(_ method: Method?, _ what: String, with block: Any) {
        guard let method else { fail("no \(what) to stand in for") }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }

    @MainActor
    enum Stage {
        static let field = HarnessTextClient()
        static var sent: [String] = []
        static var reminders = 0
        static var wasAfterTheText = false

        static var isAnythingShown: Bool { GhostOverlay.shared.isVisible || CandidatePanel.shared.isShowing }

        static func prepare(_ hosts: [LarkSuggestion.Host]) {
            _ = NSApplication.shared
            Platform.current = .mac
            UIText.choice = "en"
            guard UIText.language == "en" else { fail("the interface speaks \(UIText.language)") }
            standIn(for: hosts)
            KeyGuard.shared.disabled = true
            UpdateController.shared.checksInBackground = false
            (GhostOverlay.invisible, GhostOverlay.watchesPointer, CandidatePanel.invisible) = (true, false, true)
            (CandidatePanel.shared.alphaValue, CandidatePanel.shared.ignoresMouseEvents) = (0, true)
            LiveExtensions.shownFound = []
            LearnedShared.store = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
        }

        private static func standIn(for hosts: [LarkSuggestion.Host]) {
            let bundles = Dictionary(uniqueKeysWithValues: hosts.map { ($0.app, URL(fileURLWithPath: $0.bundle, isDirectory: true) as NSURL) })
            let typedIn = field, uptime = #selector(getter: ProcessInfo.systemUptime)
            let running: @convention(block) (AnyObject, NSString) -> NSArray = { _, _ in NSArray() }
            let located: @convention(block) (AnyObject, NSString) -> NSURL? = { _, app in bundles[app as String] }
            let client: @convention(block) (AnyObject) -> AnyObject? = { _ in typedIn }
            let list = #selector(NSRunningApplication.runningApplications(withBundleIdentifier:))
            let locate = #selector(NSWorkspace.urlForApplication(withBundleIdentifier:))
            replace(class_getClassMethod(NSRunningApplication.self, list), "list of the running apps", with: running)
            replace(class_getInstanceMethod(object_getClass(NSWorkspace.shared), locate), "place of an app", with: located)
            replace(class_getInstanceMethod(IMKInputController.self, #selector(IMKInputController.client)), "field typed in", with: client)
            typealias Uptime = @convention(c) (AnyObject, Selector) -> TimeInterval
            guard let telling = class_getInstanceMethod(object_getClass(ProcessInfo.processInfo), uptime) else { fail("no uptime") }
            let real = unsafeBitCast(method_getImplementation(telling), to: Uptime.self)
            let told: @convention(block) (AnyObject) -> TimeInterval = { real($0, uptime) + Times.ahead }
            replace(telling, "uptime", with: told)
        }

        @discardableResult
        static func pump(_ seconds: TimeInterval, until done: () -> Bool = { false }) -> Bool {
            let end = Date().addingTimeInterval(seconds)
            while !done() {
                if GhostOverlay.shared.isVisible { wasAfterTheText = true }
                guard Date() < end else { return false }
                RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.005))
            }
            return true
        }

        static func look() -> LarkSuggestion.Shown {
            let (overlay, panel, line) = (GhostOverlay.shared, CandidatePanel.shared, field.lineRectangle)
            var shown = LarkSuggestion.Shown()
            if overlay.isVisible {
                let caret = AllInOneIMEInputController.caretRect(field) ?? .zero
                wasAfterTheText = true
                shown.afterTheText = overlay.text
                shown.atTheCaret = caret.height > 1 && abs(overlay.frame.minX - caret.maxX - 1) < 1.5
                    && overlay.frame.midY > line.minY && overlay.frame.midY < line.maxY
            }
            if panel.isShowing {
                shown.panelShows = true
                shown.panel = panel.view.model.rows.map { "\($0.label)  \($0.text)" }
                shown.footer = panel.view.model.footer
                shown.panelCoversTheLine = panel.frame.minY < line.maxY && panel.frame.maxY > line.minY
            }
            shown.wasAfterTheText = wasAfterTheText
            return shown
        }

        static func learn(_ app: String) -> String {
            let known = AllInOneIMEInputController.chromiumApps
            let asking = Thread { _ = known.isChromium(app) }
            asking.start()
            guard pump(10, until: { asking.isFinished }) else { fail("\(app) was not looked at within 10 s") }
            return known.isUnsettled(app) ? "not known yet" : known.isBrandedChromium(app) ? "like Chrome, under its own name" : "another build"
        }

        static func controller(in app: String) -> AllInOneIMEInputController {
            guard let made = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else { fail("no input controller") }
            var config = Config.default
            config.setOrder([Language.english])
            (config.autocomplete, config.typeOut, config.provider, config.findRaycastScripts) = (true, false, .apple, false)
            let settings = config
            var services = made.services
            services.loadSettings = { settings }
            services.converter = Converter(loadConfig: { settings }, appleModel: AutocompleteStubModel())
            (services.autocomplete, services.suggestions) = (AutocompleteStore(), SuggestionsServices())
            services.uptime = { Times.session }
            services.secureInputActive = { false }
            (services.pointerUsedWithin, services.buttonUsedWithin) = ({ _ in false }, { _ in false })
            (services.takeRenameNotice, services.loadExtensions) = ({ _ in nil }, { _, _ in .empty })
            services.addReminder = { _ in await MainActor.run { reminders += 1 } }
            made.services = services
            (made.recordApp, made.warmsUpVision, made.selectionByAccessibility) = ({ _ in }, false, false)
            (made.passwordField, made.fieldFrame, made.clientOverride) = ({ false }, { nil }, field)
            (field.bundleID, field.text) = (app, "")
            made.activateServer(field)
            made.applySettings()
            pump(0.1)
            guard pump(10, until: { !isAnythingShown }) else { fail("before anything was typed in \(app): \(look())") }
            return made
        }

        static func leave(_ controller: AllInOneIMEInputController) {
            controller.deactivateServer(field)
            guard pump(10, until: { !isAnythingShown }) else { fail("after the field was left: \(look())") }
        }

        static func placed(_ host: LarkSuggestion.Host) -> LarkSuggestion.Placed {
            let known = learn(host.app), controller = controller(in: host.app)
            field.text = "Hello wor"
            func shown(_ output: SessionOutput) -> LarkSuggestion.Shown {
                wasAfterTheText = false
                controller.apply([output], client: field)
                pump(3) { isAnythingShown }
                pump(0.2)
                let shown = look()
                controller.apply([.ghost(nil)], client: field)
                return shown
            }
            let suggestion = shown(.ghost(LarkSuggestion.suggestion))
            let reminder = shown(.offer(SessionOffer(kind: .reminder, text: LarkSuggestion.reminder)))
            leave(controller)
            return LarkSuggestion.Placed(app: host.app, known: known, suggestion: suggestion, reminder: reminder)
        }

        static func round(_ presses: [LarkSuggestion.Press], in app: String, after typed: String, atTheKeyTap: Bool) -> LarkSuggestion.Round {
            let controller = controller(in: app)
            (sent, reminders, wasAfterTheText) = ([], 0, false)
            SelfTest.harnessType(typed, controller, field)
            pump(5) { isAnythingShown }
            pump(0.2)
            let start = look()
            let steps = presses.map { key in
                Times.session += 0.5
                let taken = press(key, in: controller, atTheKeyTap: atTheKeyTap)
                if !taken { appActs(on: key) }
                let atOnce = look()
                pump(1)
                return LarkSuggestion.Step(taken: taken, text: field.text, sent: sent, reminders: reminders, atOnce: atOnce, later: look())
            }
            leave(controller)
            return LarkSuggestion.Round(start: start, steps: steps)
        }

        private static func press(_ key: LarkSuggestion.Press, in controller: AllInOneIMEInputController, atTheKeyTap: Bool) -> Bool {
            let now = ProcessInfo.processInfo.systemUptime
            guard atTheKeyTap else {
                guard let event = NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: key.flags), timestamp: now, windowNumber: 0,
                    context: nil, characters: key.characters, charactersIgnoringModifiers: key.characters, isARepeat: false, keyCode: key.code)
                else { fail("no key \(key.code)") }
                return controller.handle(event, client: field)
            }
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: key.code, keyDown: true) else { fail("no key \(key.code) for the key tap") }
            let characters = Array(key.characters.utf16)
            event.flags = CGEventFlags(rawValue: UInt64(key.flags))
            event.timestamp = CGEventTimestamp(now * 1_000_000_000)
            event.keyboardSetUnicodeString(stringLength: characters.count, unicodeString: characters)
            if controller.keyAtTap(event) == true { return true }
            guard let handedOver = NSEvent(cgEvent: event) else { fail("no key \(key.code) for the app to hand over") }
            return controller.handle(handedOver, client: field)
        }

        private static func appActs(on key: LarkSuggestion.Press) {
            switch key.code {
            case VirtualKey.returnKey, VirtualKey.keypadEnter:
                guard NSEvent.ModifierFlags(rawValue: key.flags).contains(.shift) else {
                    sent.append(field.text)
                    return field.text = ""
                }
                field.insertText("\n", replacementRange: field.selectedRange())
            case VirtualKey.tab, VirtualKey.escape: break
            default: field.insertText(key.characters, replacementRange: field.selectedRange())
            }
        }
    }

    guard let text = CommandLine.arguments.last, let data = Data(base64Encoded: text),
          let request = try? JSONDecoder().decode(LarkSuggestion.Request.self, from: data), let first = request.hosts.first else { fail("nothing asked") }
    MainActor.assumeIsolated {
        Stage.prepare(request.hosts)
        var report = LarkSuggestion.Report()
        if request.rounds.isEmpty {
            for host in request.hosts {
                report.placed.append(Stage.placed(host))
                guard let locked = host.locked else { continue }
                guard chmod(locked, 0o755) == 0 else { fail("\(locked) stays locked") }
                Times.ahead += ChromiumApps.Known.retry + 1
                report.placed.append(Stage.placed(host))
            }
        } else {
            let known = Stage.learn(first.app)
            guard known == "like Chrome, under its own name" else { fail("\(first.app) is taken for: \(known)") }
            report.rounds = request.rounds.map { Stage.round($0, in: first.app, after: request.typed, atTheKeyTap: request.atTheKeyTap) }
        }
        guard let told = try? JSONEncoder().encode(report) else { fail("the report can't be told") }
        print("SHOWN " + String(decoding: told, as: UTF8.self))
        exit(0)
    }
    """#
}
