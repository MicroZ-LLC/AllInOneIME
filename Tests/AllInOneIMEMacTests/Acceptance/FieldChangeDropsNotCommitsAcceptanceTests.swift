import AllInOneIMETestSupport
import Foundation
import Testing

// The review of the field-change fix (FieldChangeEndsDraftAcceptanceTests): another field of the same app taking the
// focus with no click (Google Chrome: one IMK client for every field of a page) must DROP a live draft, never put it into
// the field that has the focus now. A click (`pointerDown`) leaves a one-line `@note`, Translate as You Type's draft and
// a dead key's accent waiting for its letter as typed (`Composer.commitAll`; `Composer.leavesNothing` is false for them):
// in the field the click went to, that is where the user wanted it. The focus moved by the page's script, an AX press or
// `focus()` is no such choice: whatever goes in with no client named goes into the page's one client, so into field B,
// a field the user never typed it in.
//
// As the spec has it (0.7.6's CHANGELOG: a draft never shows in or goes into another field): with a one-line `@note`
// draft (English, or its text picked from pinyin), Translate as You Type's draft (你好, into English) or a dead key's
// accent (⌥E, "´") live in field A, Accessibility telling field B has the focus (`DraftKeeper.readers.identity`), and
// nothing else told (no click, no activation, no deactivation): the draft ends, the panel goes (Translate as You Type's
// chip alone may stay, as it does whenever nothing is typed with the mode on), nothing at all is put into the page's
// client, and a later Space and Return put nothing of the old draft in. Must stay: a real click on a
// one-line `@note` still puts it in as typed (the owner kept it so; CommandDraftKeysTests), which also shows a commit
// with no client named does reach this harness's field.
//
// The ways run in a child of their own, as FieldChangeEndsDraftAcceptanceTests' do (its harness, KeptDraftControllerTests'
// and ControllerOffMainTests' compiled in with Sources/AllInOneIME). IMK's `client()` answers the page's field there
// (`PageClient`: IMK takes only its own proxies when a controller is made for a client), as IMK's proxy for the page's one
// client does in Chrome, so whatever the controller puts in with no client named (`apply(_:client: nil)`) lands in it.
// Pinyin is the stand-in engine's (`FieldChangeEngine`); the dead key is a layout of the child's own (`FieldDropLayout`:
// ⌥E waits with "´", as ABC's does); nothing is typed into another app, the panel is drawn invisible, no AI is asked.

@Suite(.serialized)
struct FieldChangeDropsNotCommitsAcceptanceTests {
    static func run(_ way: String) throws -> [String: String] { try FieldChangeDropsNotCommitsChild.run(way) }

    /// The review's cases: the focus moves from A to B with nothing told but Accessibility's focused element, while a
    /// draft a click would leave as typed is live. Nothing of it goes into the page's client, then or with a later key.
    @Test(arguments: ["note-english", "note-pinyin", "translate", "accent"])
    func anotherFieldFocusedWithoutAClickDropsTheDraftAndPutsNothingIn(_ kind: String) throws {
        let report = try Self.run("change:\(kind)")
        #expect(report["composingInA"] == "true" && report["typedInA"] == "", "premise (the draft is live in A, nothing in): \(report)")
        #expect(report["clientIsThePage"] == "true", "the harness: the controller's client is the page's field: \(report)")
        switch kind {
        case "note-english": #expect(report["draftInA"] == "@note hi", "premise: \(report)")
        case "note-pinyin": #expect(report["draftInA"] == "@note 你好", "premise: \(report)")
        case "translate": #expect(report["draftInA"] == "你好" && report["modeInA"] == "true", "premise: \(report)")
        default: #expect(report["accentInA"] == "´", "premise (the accent waits for its letter): \(report)")
        }
        #expect(report["composing"] == "false" && report["panelHasDraft"] == "false" && report["kept"] == "false",
                "the focus is in field B and the draft from A is still live there: \(report)")
        // The panel hidden; with Translate as You Type on in the field, its chip alone may stay (it shows there whenever
        // nothing is being typed).
        #expect(report["panel"] == "false" || kind == "translate" && report["panelChipOnly"] == "true",
                "the panel still shows with the draft from A gone: \(report)")
        #expect(report["draft"] == "" && report["accent"] == "", "the draft from A is still held: \(report)")
        #expect(report["typedBeforeKey"] == "", "the draft from A went into field B as it ended (B holds \"\(report["typedBeforeKey"] ?? "?")\"): \(report)")
        let typed = report["typed"] ?? "?"
        #expect(typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                "Space and Return put the draft from A into B (B holds \"\(typed)\"): \(report)")
        #expect(report["composingAfterKeys"] == "false", "\(report)")
    }

    /// Must stay: a real click (the global mouse monitor's `pointerDown`) on a one-line `@note` puts it in as typed, as
    /// on every way out of its own field (the owner kept it so). Here it also shows that what the controller puts in with
    /// no client named reaches the page's field, so the drops above are not this harness missing a commit.
    @Test func aClickStillPutsAOneLineNoteInAsTyped() throws {
        let report = try Self.run("click:note-english")
        #expect(report["composingInA"] == "true" && report["draftInA"] == "@note hi" && report["typedInA"] == "", "premise: \(report)")
        #expect(report["clientIsThePage"] == "true", "the harness: the controller's client is the page's field: \(report)")
        #expect(report["composing"] == "false" && report["typed"] == "@note hi", "\(report)")
    }

    /// After KeptDraftControllerTests' harness, before FieldChangeEndsDraftAcceptanceTests' and ControllerOffMainTests'
    /// (whose dispatches, after this one's, are never reached): the ways.
    static let harness = #"""

    /// A layout of the child's own for the dead key (the Mac's would be whatever this machine has): ⌥E waits with "´",
    /// as ABC's does, E after it types "é", E alone "e"; any other key is none of its (the key as it comes).
    struct FieldDropLayout: KeyTranslator {
        func translate(usage: UInt16, _ modifiers: KeyModifiers, state: inout UInt32, deadKeys: Bool) -> String {
            let before = state
            state = 0
            guard usage == MacKeyCodes.usage(14) else { return "" }
            guard modifiers.contains(.option) else { return before != 0 && deadKeys ? "é" : "e" }
            guard deadKeys, before == 0 else { return "´" }
            state = 1
            return ""
        }
    }

    /// IMK's `client` (what the controller's `client()` asks of `super`): the page's field, as IMK's proxy for a page's
    /// one client is in Chrome. IMK takes only its own proxies when a controller is made for a client.
    enum PageClient {
        nonisolated(unsafe) static var page: OffMainField?

        static func install(_ field: OffMainField) {
            page = field
            guard let method = class_getInstanceMethod(IMKInputController.self, NSSelectorFromString("client")) else {
                print("FAIL no -[IMKInputController client]")
                exit(3)
            }
            let block: @convention(block) (AnyObject) -> AnyObject? = { _ in page }
            method_setImplementation(method, imp_implementationWithBlock(block))
        }
    }

    @MainActor
    enum FieldDrop {
        static var controller: AllInOneIMEInputController { OffMain.controller }
        static var composer: Composer { controller.composer }
        static var panel: Bool { CandidatePanel.shared.isShowing }
        /// The panel shows something of a draft: its input line, pinyin candidates or rows. Translate as You Type's chip
        /// alone, which shows while the mode is on in the field and nothing is typed, is none.
        static var panelHasDraft: Bool {
            let model = CandidatePanel.shared.view.model
            return panel && (model.input != nil || model.candidates != nil || !model.rows.isEmpty)
        }
        static var panelChipOnly: Bool { panel && !panelHasDraft && CandidatePanel.shared.view.model.chip != nil }
        static let codes: [Character: UInt16] = ["n": 45, "o": 31, "t": 17, "e": 14, "h": 4, "i": 34, "a": 0]

        /// The child's controller, IMK's client for it the page (`PageClient`), with the Mac's answers the child's own
        /// (KeptDrafts': element "A" told), the stand-in engine and the dead key's layout; English first or Chinese.
        static func make(for page: OffMainField, english: Bool) {
            OffMain.make()
            PageClient.install(page)
            KeptDrafts.configure()
            let made: AllInOneIMEInputController = controller
            var config = Config.default
            config.setOrder(english ? [Language.english, .chinese] : [Language.chinese, .english])
            config.typeOutMistakes = false
            config.autocomplete = false
            config.findRaycastScripts = false
            let settings = config
            let engine = FieldChangeEngine()
            made.services.loadSettings = { settings }
            made.services.secureInputActive = { false }
            made.services.levelOne = { .engine(engine) }
            made.services.engineIsValid = { _ in true }
            made.services.usableLanguages = { $0 }  // the Chinese pack as if installed: the stand-in is its engine
            made.services.englishDictionary = { nil }
            made.services.keyTranslator = { FieldDropLayout() }
            made.applySettings()
            made.ensureEngine()
        }

        /// A key down as the app hands it over; one the input method doesn't take, the app types (text only).
        static func press(_ characters: String, code: UInt16, flags: NSEvent.ModifierFlags = [], ignoring: String? = nil,
                          into field: OffMainField) {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                         timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
                                         characters: characters, charactersIgnoringModifiers: ignoring ?? characters,
                                         isARepeat: false, keyCode: code)!
            let handled = controller.handle(event, client: field)
            let text = characters.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value != 0x7F && !(0xF700...0xF8FF).contains($0.value) }
            if !handled, text { field.insertText(characters, replacementRange: NSRange(location: NSNotFound, length: 0)) }
        }

        static func type(_ letters: String, into field: OffMainField) {
            for letter in letters { press(String(letter), code: codes[letter] ?? 0, into: field) }
        }

        static func space(_ field: OffMainField) { press(" ", code: 49, into: field) }

        /// "@note " picked from the @ list with Tab, its text then typed: "hi" (English) or "nihao" and Space (你好).
        static func note(_ page: OffMainField, pinyin: Bool) {
            press("@", code: 19, flags: .shift, ignoring: "2", into: page)
            type("note", into: page)
            press("\t", code: 48, into: page)
            if pinyin {
                type("nihao", into: page)
                space(page)
            } else {
                type("hi", into: page)
            }
        }

        /// The page's field (Chrome's: one client for A and B) activated, Accessibility telling "A" has the focus; in it
        /// the draft of `kind`, and a while for the element to be told.
        static func draft(_ kind: String) -> OffMainField {
            let page = OffMainField()
            page.app = "com.google.Chrome"
            make(for: page, english: kind == "note-english" || kind == "accent")
            KeptDrafts.element.set("A")
            controller.activateServer(page)
            switch kind {
            case "note-english": note(page, pinyin: false)
            case "note-pinyin": note(page, pinyin: true)
            case "translate":
                // Translate as You Type on here, into English (as the chip's pick does): 你好 collects into its draft.
                controller.perform(composer.setTranslateMode(TranslateMode.Session(target: .english)), client: page)
                type("nihao", into: page)
                space(page)
            default:
                press("´", code: 14, flags: .option, ignoring: "e", into: page)  // ⌥E: the accent waits for its letter
            }
            OffMain.pump(0.3)
            OffMain.say("composingInA", composer.isComposing)
            OffMain.say("panelInA", panel)
            OffMain.say("draftInA", composer.draft)
            OffMain.say("accentInA", composer.pendingAccent ?? "")
            OffMain.say("modeInA", composer.inModeComposition)
            OffMain.say("typedInA", page.document)
            OffMain.say("clientIsThePage", controller.client() === page)
            return page
        }

        /// The focus to B, told by nothing but Accessibility; what is left a moment later, then Space and Return.
        static func change(_ kind: String) {
            let page = draft(kind)
            KeptDrafts.element.set("B")
            FieldChange.personsPause()
            OffMain.say("composing", composer.isComposing)
            OffMain.say("panel", panel)
            OffMain.say("panelHasDraft", panelHasDraft)
            OffMain.say("panelChipOnly", panelChipOnly)
            OffMain.say("kept", controller.session.keepsDraft)
            OffMain.say("draft", composer.draft)
            OffMain.say("accent", composer.pendingAccent ?? "")
            OffMain.say("typedBeforeKey", page.document)
            space(page)
            press("\r", code: 36, into: page)
            OffMain.pump(0.2)
            OffMain.say("typed", page.document)
            OffMain.say("composingAfterKeys", composer.isComposing)
        }

        /// A real click (the global monitor's) with the draft live in its own field.
        static func click(_ kind: String) {
            let page = draft(kind)
            controller.pointerDown()
            OffMain.pump(0.3)
            OffMain.say("composing", composer.isComposing)
            OffMain.say("panel", panel)
            OffMain.say("typed", page.document)
        }

        static func run(_ way: String) -> Bool {
            let parts = way.components(separatedBy: ":")
            guard parts.count == 2 else { return false }
            switch parts[0] {
            case "change": change(parts[1])
            case "click": click(parts[1])
            default: return false
            }
            return true
        }
    }

    MainActor.assumeIsolated {
        guard FieldDrop.run(arguments.first ?? "") else {
            print("FAIL way \(arguments.first ?? "")")
            exit(3)
        }
        fflush(stdout)
        exit(0)
    }

    """#
}

/// The child this suite's ways run in: compiled once, run once for each.
enum FieldChangeDropsNotCommitsChild {
    struct Failure: Error, CustomStringConvertible { var description: String }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    /// The child run in `way`: its "REPORT key=value" lines.
    static func run(_ way: String) throws -> [String: String] {
        let result = try launch([way])
        guard result.status == 0 else { throw Failure(description: "the child (\(way)) failed (\(result.status)):\n\(result.output)") }
        var report: [String: String] = [:]
        for line in result.output.split(separator: "\n") where line.hasPrefix("REPORT ") {
            let pair = line.dropFirst("REPORT ".count)
            guard let equals = pair.firstIndex(of: "=") else { continue }
            report[String(pair[..<equals])] = String(pair[pair.index(after: equals)...])
        }
        guard !report.isEmpty else { throw Failure(description: "the child (\(way)) reported nothing:\n\(result.output)") }
        return report
    }

    static func launch(_ arguments: [String]) throws -> (status: Int32, output: String) {
        let executable = try compiled.get()
        let home = TestScratch.temporary("fielddrop-home-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(["CFFIXED_USER_HOME": home.path, "HOME": home.path]) { $1 }
        let log = TestScratch.temporary("fielddrop-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer {
            try? handle.close()
            try? FileManager.default.removeItem(at: log)
        }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(90)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.5)
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            throw Failure(description: "the child (\(arguments.first ?? "")) didn't finish in 90 s:\n\((try? String(contentsOf: log, encoding: .utf8)) ?? "")")
        }
        let output = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        return (process.terminationReason == .uncaughtSignal ? 128 + process.terminationStatus : process.terminationStatus, output)
    }

    /// main.swift up to its dispatch, then KeptDraftControllerTests' harness, this suite's (with its dispatch),
    /// FieldChangeEndsDraftAcceptanceTests' (its engine and keys) and ControllerOffMainTests' (the fields and the
    /// controller's set-up they share).
    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("fielddrop-child-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `\(dispatch.dropFirst().dropLast())`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        let harnesses = KeptDraftControllerTests.harness + FieldChangeDropsNotCommitsAcceptanceTests.harness
            + FieldChangeEndsDraftAcceptanceTests.harness + ControllerOffMainChild.harness
        try (String(main[..<cut.upperBound]) + harnesses).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("fielddrop")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else { throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n\(swift.output)") }
        return executable
    }
}
