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
        let result = try PinyinLineRender.command(URL(fileURLWithPath: "/usr/bin/env"), settings + [try compiled.get().path, asked], timeout: 240)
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
        let standIns = folder.appendingPathComponent("StandIns.swift"), questions = folder.appendingPathComponent("Questions.swift")
        try program.write(to: main, atomically: true, encoding: .utf8)
        try LarkSuggestionStandIns.program.write(to: standIns, atomically: true, encoding: .utf8)
        try LarkSuggestionQuestions.program.write(to: questions, atomically: true, encoding: .utf8)
        let words = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("LarkSuggestion.swift")
        let app = try files.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let own = [main.path, standIns.path, questions.path, words.path]
        let built = try SourceCompiler.compile(repository: AuditCSource.root, sources: own + app, executable: executable, timeout: 900)
        guard built.status == 0 else { throw Failure(description: "compiling the input method:\n\(built.output)") }
        return executable
    }

    static let program = #"""
    import AllInOneIMECore
    import AllInOneIMEMac
    import AppKit
    import InputMethodKit
    import ObjectiveC
    import os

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
        nonisolated(unsafe) static var settings = Config.default
        static var sent: [String] = []
        static var reminders = 0
        static var wasAfterTheText = false
        static var lines: [String] = []
        static var left: [AllInOneIMEInputController] = []
        static let model = AutocompleteStubCloud.self
        static var store = AutocompleteStore()
        static var remindersFound = 0
        static var acting = false

        static var line: String? {
            let panel = CandidatePanel.shared
            return GhostOverlay.shared.isVisible ? GhostOverlay.shared.text : panel.isShowing ? panel.view.model.rows.first?.text : nil
        }

        static var notice: String? {
            guard CandidatePanel.shared.isShowing, case let .hint(text) = CandidatePanel.shared.view.model.status else { return nil }
            return text
        }

        static var isAnythingShown: Bool { GhostOverlay.shared.isVisible || CandidatePanel.shared.isShowing }

        static func prepare(_ hosts: [LarkSuggestion.Host], watchesThePointer: Bool) {
            _ = NSApplication.shared
            Platform.current = .mac
            UIText.choice = "en"
            guard UIText.language == "en" else { fail("the interface speaks \(UIText.language)") }
            standIn(for: hosts)
            Mouse.standIn()
            Questions.standIn()
            VoiceOver.standIn()
            KeyGuard.shared.disabled = true
            UpdateController.shared.checksInBackground = false
            (GhostOverlay.invisible, GhostOverlay.watchesPointer, CandidatePanel.invisible) = (true, watchesThePointer, true)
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
                if let line, lines.last != line { lines.append(line) }
                guard Date() < end else { return false }
                RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.005))
            }
            return true
        }

        static func look() -> LarkSuggestion.Shown { Questions.quietly { looked() } }

        private static func looked() -> LarkSuggestion.Shown {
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
                (shown.footer, shown.notice, shown.composed) = (panel.view.model.footer, notice, panel.view.model.input?.text)
                shown.panelCoversTheLine = panel.frame.minY < line.maxY && panel.frame.maxY > line.minY
            }
            shown.wasAfterTheText = wasAfterTheText
            shown.watchedOnThePanel = Mouse.watching.count { $0.own != nil }
            shown.watchedElsewhere = Mouse.watching.count { $0.elsewhere != nil }
            return shown
        }

        static func learn(_ app: String) -> String {
            let known = AllInOneIMEInputController.chromiumApps
            let asking = Thread { _ = known.isChromium(app) }
            asking.start()
            guard pump(10, until: { asking.isFinished }) else { fail("\(app) was not looked at within 10 s") }
            return known.isUnsettled(app) ? "not known yet" : known.isBrandedChromium(app) ? "like Chrome, under its own name" : "another build"
        }

        static var routeAsked = OSAllocatedUnfairLock(initialState: false)

        static func controller(in app: String, typed text: String = "", _ second: LarkSuggestion.Second = .french) -> AllInOneIMEInputController {
            guard let made = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else { fail("no input controller") }
            (settings, store) = (Config.default, AutocompleteStore())
            Platform.current.machineID = "test-mac-one"
            settings.turnAutocomplete(true)
            (settings.typeOut, settings.provider, settings.findRaycastScripts) = (false, .apple, false)
            settings.magicChord = KeyShortcut(keyCode: VirtualKey.space, modifiers: .option, name: "⌥Space")
            var services = made.services
            services.loadSettings = { settings }
            let asked = OSAllocatedUnfairLock(initialState: false)
            routeAsked = asked
            services.converter = AutocompleteStubCloud.converter {
                asked.withLock { $0 = true }
                return settings
            }
            (services.autocomplete, services.suggestions) = (store, SuggestionsServices())
            let parse = services.parseReminder
            services.parseReminder = { text in
                remindersFound += 1
                return parse(text)
            }
            services.uptime = { Times.session }
            services.secureInputActive = { false }
            services.pointerUsedWithin = { Times.session - max(Mouse.wheelAt, Mouse.buttonAt) < $0 }
            services.buttonUsedWithin = { Times.session - Mouse.buttonAt < $0 }
            (services.keyPressedWithin, services.pointerMovedWithin) = ({ _ in false }, { _ in false })
            (services.takeRenameNotice, services.loadExtensions, services.plugins) = ({ _ in nil }, { _, _ in .empty }, { _ in [] })
            services.addReminder = { _ in await MainActor.run { reminders += 1 } }
            second.standsIn(for: &settings, &services)
            made.services = services
            (made.recordApp, made.warmsUpVision, made.selectionByAccessibility) = ({ _ in }, false, false)
            (made.passwordField, made.fieldFrame, made.clientOverride) = ({ false }, { nil }, field)
            (field.bundleID, field.text) = (app, text)
            made.activateServer(field)
            made.applySettings()
            KeyGuard.shared.disabled = false
            made.watchPointerDowns()
            KeyGuard.shared.disabled = true
            return made
        }

        static func leave(_ controller: AllInOneIMEInputController) {
            controller.deactivateServer(field)
            guard pump(10, until: { !isAnythingShown }) else { fail("after the field was left: \(look())") }
        }

        static func placed(_ host: LarkSuggestion.Host) -> LarkSuggestion.Placed {
            let known = learn(host.app), controller = controller(in: host.app, typed: "Hello wor")
            pump(0.1)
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

        static func playAtEachQuestion(_ round: LarkSuggestion.Round, in app: String) -> [LarkSuggestion.Played] {
            var played: [LarkSuggestion.Played] = []
            repeat { played.append(play(round, in: app, keysFrom: played.count + 1)) } while Questions.keysCame > 0 && played.count < 40
            return played
        }

        static func play(_ round: LarkSuggestion.Round, in app: String, keysFrom question: Int = 0) -> LarkSuggestion.Played {
            Times.session += 100
            var controller = controller(in: app, round.second)
            guard pump(10, until: { routeAsked.withLock { $0 } }) else { fail("which model answers was not asked within 10 s in \(app)") }
            pump(0.1)
            guard !isAnythingShown else { fail("before anything was typed in \(app): \(look())") }
            (sent, reminders, wasAfterTheText, Questions.keysCame, Questions.placeIsTold, VoiceOver.announced) = ([], 0, false, 0, true, 0)
            round.first.forEach { _ = act($0, in: &controller, atTheKeyTap: round.atTheKeyTap) }
            SelfTest.harnessType(round.typed, controller, field)
            lines = []
            count(round.middle, during: nil, from: question, in: controller)
            pump(5) { line != nil || Questions.keysCame > 0 }
            pump(Questions.keysCame > 0 ? round.lookedAtAfterAKey : 0.2)
            var played = LarkSuggestion.Played(lines: lines, text: field.text, start: look(), steps: [])
            for (index, act) in round.acts.enumerated() {
                (Times.session, lines) = (Times.session + 0.5, [])
                count(round.middle, during: index, from: question, in: controller)
                acting = true
                let taken = self.act(act, in: &controller, atTheKeyTap: round.atTheKeyTap), atOnce = look()
                acting = false
                settle(act, afterAKey: round.lookedAtAfterAKey)
                played.steps.append(LarkSuggestion.Step(
                    taken: taken, text: field.text, sent: sent, reminders: reminders, lines: lines, atOnce: atOnce, later: look()))
            }
            Questions.counts = false
            (played.keysInTheMiddle, played.announced) = (Questions.keysCame, VoiceOver.announced)
            if round.middle == nil { leave(controller) } else { clear(controller) }
            return played
        }

        private static func count(_ middle: LarkSuggestion.KeysInTheMiddle?, during act: Int?, from question: Int, in controller: AllInOneIMEInputController) {
            Questions.counts = false
            guard let middle, middle.act == act else { return }
            let (asked, found, dismissed) = (model.prompts.count, remindersFound, store.metrics.dismissed)
            let begun: () -> Bool = {
                switch middle.counted {
                case .onceTheModelIsAsked: model.prompts.count > asked
                case .onceTheReminderIsFound: remindersFound > found
                case .onceTheSuggestionIsDismissed: store.metrics.dismissed > dismissed
                case .onceTheActBegins: true
                case .onceTheActIsOver: !acting
                }
            }
            Questions.count(once: begun, middle.keys, from: question) { key in
                if !press(key, in: controller, atTheKeyTap: false) { appActs(on: key) }
            }
        }

        private static func clear(_ controller: AllInOneIMEInputController) {
            controller.deactivateServer(field)
            pump(0.05)
            GhostOverlay.shared.hide()
            CandidatePanel.shared.hide()
        }

        private static func act(_ act: LarkSuggestion.Act, in controller: inout AllInOneIMEInputController, atTheKeyTap: Bool) -> Bool {
            switch act {
            case let .press(key):
                let taken = press(key, in: controller, atTheKeyTap: atTheKeyTap)
                if !taken { appActs(on: key) }
                return taken
            case let .macOSKey(key): return MacOSKeys.press(key, in: controller)
            case .tapShift:
                [NSEvent.ModifierFlags.shift, []].forEach { shift($0, in: controller) }
            case let .notice(text, seconds): controller.showNotice(text, client: nil, lasting: seconds)
            case let .pointer(pointer, onThePanel): Mouse.use(pointer, onThePanel: onThePanel)
            case let .turnAutocompleteOff(seconds):
                settings.autocomplete = false
                controller.applySettings()
                controller.showNotice("Autocomplete off", client: nil, lasting: seconds)
            case let .theFieldTellsItsPlace(told): Questions.placeIsTold = told
            case .theFieldIsKnownAgain: KnownField.standIn(in: controller)
            case .leaveTheField: controller.deactivateServer(field)
            case .enterTheField: controller.activateServer(field)
            case .goToAnotherApp:
                left.append(controller)
                controller = self.controller(in: "com.apple.TextEdit")
                left.last?.deactivateServer(field)
            case .untilTheNoticeIsOver, .wait: break
            }
            return false
        }

        private static func settle(_ act: LarkSuggestion.Act, afterAKey seconds: TimeInterval) {
            switch act {
            case .press, .macOSKey: pump(seconds)
            case let .wait(seconds): pump(seconds)
            case .untilTheNoticeIsOver:
                guard pump(15, until: { notice == nil }) else { fail("the notice \(notice ?? "") stays") }
                pump(0.3)
            default: pump(0.2)
            }
        }

        private static func shift(_ flags: NSEvent.ModifierFlags, in controller: AllInOneIMEInputController) {
            Times.ahead += 0.05
            guard let event = NSEvent.keyEvent(
                with: .flagsChanged, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0,
                context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: VirtualKey.leftShift)
            else { fail("no Shift") }
            _ = controller.handle(event, client: field)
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
            case VirtualKey.left: field.textView.moveLeft(nil)
            case VirtualKey.delete: field.textView.deleteBackward(nil)
            default: field.insertText(key.characters, replacementRange: field.selectedRange())
            }
        }
    }

    guard let text = CommandLine.arguments.last, let data = Data(base64Encoded: text),
          let request = try? JSONDecoder().decode(LarkSuggestion.Request.self, from: data), let first = request.hosts.first else { fail("nothing asked") }
    MainActor.assumeIsolated {
        Stage.prepare(request.hosts, watchesThePointer: request.watchesThePointer)
        var report = LarkSuggestion.Report()
        if request.rounds.isEmpty && request.atEachQuestion.isEmpty {
            for host in request.hosts {
                report.placed.append(Stage.placed(host))
                guard let locked = host.locked else { continue }
                guard chmod(locked, 0o755) == 0 else { fail("\(locked) stays locked") }
                Times.ahead += ChromiumApps.Known.retry + 1
                report.placed.append(Stage.placed(host))
            }
        } else {
            let known = Stage.learn(first.app)
            guard request.build == nil || known == request.build else { fail("\(first.app) is taken for: \(known)") }
            report.rounds = request.rounds.map { Stage.play($0, in: first.app) }
            report.atEachQuestion = request.atEachQuestion.map { Stage.playAtEachQuestion($0, in: first.app) }
        }
        guard let told = try? JSONEncoder().encode(report) else { fail("the report can't be told") }
        print("SHOWN " + String(decoding: told, as: UTF8.self))
        exit(0)
    }
    """#
}
