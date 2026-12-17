import AllInOneIMETestSupport
import Foundation
import Testing

// The field-change fix (FieldChangeEndsDraftAcceptanceTests, FieldChangeDropsNotCommitsAcceptanceTests) and Code's rows:
// another field of the same app taking the focus with no click (Google Chrome: one IMK client for every field of a page)
// ends a live draft (`AllInOneIMEInputController.fieldChanged`). In Code the word being typed is held in the panel
// (decision 33) and its rows show with the first chosen; Return and Tab put the chosen row in, ↓ and ↑ move the choice.
// Dropping the word alone (`SessionEvent.cancel`) leaves those rows and their token behind: Return in field B would then
// put field A's row (`print()`) into B, and ↓ would show A's rows again there.
//
// As the spec has it (0.7.6's CHANGELOG: a draft never shows in or goes into another field): with Code's word held in
// field A and its rows showing, Accessibility telling field B has the focus (`DraftKeeper.readers.identity`) and nothing
// else told (no click, no activation, no deactivation): the word goes, nothing of it in (not as typed either: the
// focus moved by a page's script is no choice of the user's, unlike a click), its rows go and the panel is hidden; then
// Return, Tab, ↓ and ↑ in B are the app's (not taken by A's rows), put nothing of A's in, and show no panel. Must stay:
// the focus still in A, Return puts the chosen row in; a real click puts the word in as typed and ends the rows; a word
// typed in B afterwards has its own rows.
//
// The ways run in a child of their own, as FieldChangeDropsNotCommitsAcceptanceTests' do (its harness, with IMK's
// `client()` the page's field so whatever goes in with no client named lands in it, FieldChangeEndsDraftAcceptanceTests',
// KeptDraftControllerTests' and ControllerOffMainTests' compiled in with Sources/AllInOneIME). Code is the child's own:
// a small Python pack of its own (`FieldCode.python`, as the core's test pack), the field told no password field; no
// pack, cache or setting of the user's is read, nothing is typed into another app, the panel is drawn invisible.

@Suite(.serialized)
struct FieldChangeEndsSuggestionsAcceptanceTests {
    static func run(_ way: String) throws -> [String: String] { try FieldChangeEndsSuggestionsChild.run(way) }

    /// The premise every way shares: Code the input in field A, "pr" held (nothing in the field), "print" its rows' first,
    /// chosen, the panel showing them, and the page's field IMK's client.
    static func expectWordShowing(_ report: [String: String], word: String = "pr", row: String = "print") {
        #expect(report["inCode"] == "true", "premise (Code is the input): \(report)")
        #expect(report["composingInA"] == "true" && report["wordInA"] == word && report["typedInA"] == "",
                "premise (Code holds \"\(word)\" in A, nothing in): \(report)")
        #expect(report["panelInA"] == "true" && (report["rowsInA"] ?? "").split(separator: ",").contains { $0 == row }
                && report["chosenInA"] == "0", "premise (A's rows show, the first chosen): \(report)")
        #expect(report["clientIsThePage"] == "true", "the harness: the controller's client is the page's field: \(report)")
    }

    /// The case: Code's word with its rows in A, the focus to B told by nothing but Accessibility. The word goes, nothing of
    /// it in (the drop, then the click's end of the rows, put nothing into the page); the rows go and the panel is hidden;
    /// the key then (Return, Tab, ↓ or ↑) is the app's, shows nothing, and a Return after it puts nothing of A's in.
    @Test(arguments: ["return", "tab", "down", "up"])
    func anotherFieldFocusedWithoutAClickEndsCodesRows(_ key: String) throws {
        let report = try Self.run("change:\(key)")
        Self.expectWordShowing(report)
        #expect(report["composing"] == "false" && report["word"] == "" && report["kept"] == "false",
                "the focus is in field B and Code's word from A is still held: \(report)")
        #expect(report["panel"] == "false" && report["rows"] == "",
                "the focus is in field B and A's rows still show (or are still held for its keys): \(report)")
        #expect(report["typedBeforeKey"] == "",
                "ending A's word and rows put something into field B (B holds \"\(report["typedBeforeKey"] ?? "?")\"): \(report)")
        #expect(report["keyHandled"] == "false", "\(key) in B was taken by A's rows, not the app's: \(report)")
        #expect(report["panelAfterKey"] == "false" && report["rowsAfterKey"] == "",
                "\(key) in B showed A's rows again: \(report)")
        #expect(report["typedAfterKey"] == "", "\(key) in B put A's row in (B holds \"\(report["typedAfterKey"] ?? "?")\"): \(report)")
        #expect(report["returnHandled"] == "false", "Return after \(key) in B was taken by A's rows: \(report)")
        let typed = report["typed"] ?? "?"
        #expect(!typed.contains("print") && !typed.contains("pr"), "Return in B put A's word or row in (B holds \"\(typed)\"): \(report)")
        #expect(typed.isEmpty, "B holds \"\(typed)\": \(report)")
        #expect(report["panelAfterReturn"] == "false" && report["composingAfterKeys"] == "false", "\(report)")
    }

    /// ↓ moved A's choice to its second row ("de": the `def` snippet first, the keyword second) before the focus moved:
    /// the moved choice goes with the rows, and Return in B puts in neither row.
    @Test func aChoiceMovedInTheOldFieldGoesWithItsRows() throws {
        let report = try Self.run("moved")
        Self.expectWordShowing(report, word: "de", row: "def")
        #expect(report["movedInA"] == "1", "premise (↓ chose A's second row): \(report)")
        #expect(report["composing"] == "false" && report["panel"] == "false" && report["rows"] == "",
                "the focus is in field B and A's rows still show: \(report)")
        #expect(report["typedBeforeKey"] == "", "B holds \"\(report["typedBeforeKey"] ?? "?")\": \(report)")
        #expect(report["returnHandled"] == "false" && report["typed"] == "",
                "Return in B put A's chosen row in (B holds \"\(report["typed"] ?? "?")\"): \(report)")
        #expect(report["panelAfterReturn"] == "false", "\(report)")
    }

    /// Must stay: the focus still in A (Accessibility telling the same element, each answer a new but equal value): the
    /// word and its rows stay, and Return puts the chosen row in, in place of the word. This is also what the case above
    /// would do in B if A's rows were left.
    @Test func theSameFieldKeepsCodesRows() throws {
        let report = try Self.run("same")
        Self.expectWordShowing(report)
        #expect(report["composing"] == "true" && report["word"] == "pr" && report["panel"] == "true"
                && (report["rows"] ?? "").split(separator: ",").contains("print"),
                "Code's rows ended with the focus still in their field: \(report)")
        #expect(report["typedBeforeKey"] == "", "\(report)")
        #expect(report["returnHandled"] == "true" && report["typed"] == "print()",
                "Return on A's chosen row in A (A holds \"\(report["typed"] ?? "?")\"): \(report)")
    }

    /// Must stay: a real click (the global mouse monitor's `pointerDown`) puts Code's word in as typed and ends its rows;
    /// Return then is the app's. It also shows that what the controller puts in with no client named reaches the page's
    /// field here, so the empty field above is not this harness missing a commit.
    @Test func aClickStillPutsTheWordInAsTypedAndEndsTheRows() throws {
        let report = try Self.run("click")
        Self.expectWordShowing(report)
        #expect(report["composing"] == "false" && report["panel"] == "false" && report["rows"] == "", "\(report)")
        #expect(report["typed"] == "pr", "a click puts Code's word in as typed (the field holds \"\(report["typed"] ?? "?")\"): \(report)")
        #expect(report["returnHandled"] == "false" && report["typedAfterReturn"] == "pr", "\(report)")
    }

    /// A word typed in B after A's rows ended is B's own: its rows ("de": `def`), none of A's ("print"), and Return puts
    /// B's chosen row in, nothing of A's.
    @Test func aWordTypedInTheNewFieldHasItsOwnRows() throws {
        let report = try Self.run("new-word")
        Self.expectWordShowing(report)
        #expect(report["endedInB"] == "true", "A's word or rows still live in B: \(report)")
        #expect(report["wordInB"] == "de" && report["panelInB"] == "true", "B's own word: \(report)")
        let rows = (report["rowsInB"] ?? "").split(separator: ",")
        #expect(rows.contains("def") && !rows.contains("print"), "B's rows: \(report)")
        let typed = report["typed"] ?? "?"
        #expect(typed.hasPrefix("def") && !typed.contains("print"), "Return in B (B holds \"\(typed)\"): \(report)")
    }

    /// After KeptDraftControllerTests' harness, before FieldChangeDropsNotCommitsAcceptanceTests',
    /// FieldChangeEndsDraftAcceptanceTests' and ControllerOffMainTests' (whose dispatches, after this one's, are never
    /// reached): the ways.
    static let harness = #"""

    @MainActor
    enum FieldCode {
        static var controller: AllInOneIMEInputController { OffMain.controller }
        static var composer: Composer { controller.composer }
        static var panel: Bool { CandidatePanel.shared.isShowing }
        static var rows: String { controller.session.panelModel().rows.map(\.text).joined(separator: ",") }
        static let codes: [Character: UInt16] = ["p": 35, "r": 15, "d": 2, "e": 14]
        static let keys: [String: (String, UInt16)] = ["return": ("\r", 36), "tab": ("\t", 48),
                                                       "down": ("\u{F701}", 125), "up": ("\u{F700}", 126)]

        /// Python, as the core's test pack (Tests/…/Fixtures/Suggestions/packs/python.json in the core's checkout),
        /// smaller.
        static let python = CodingLanguagePack(
            language: "python", title: "Python", version: "1.0.0", keywords: ["def", "class", "return", "import"],
            snippets: [CodingLanguagePack.Snippet(trigger: "def", body: "def ${1:name}(${2}):\n    $0", title: "function"),
                       CodingLanguagePack.Snippet(trigger: "print", body: "print($0)", title: "print")])

        /// FieldDrop's controller (IMK's client the page, element "A" told, English first) with Code: Python its coding
        /// language, the child's pack the one installed, suggestions on, the field no password field.
        static func make(for page: OffMainField) {
            FieldDrop.make(for: page, english: true)
            let made: AllInOneIMEInputController = controller
            let base = made.services.loadSettings
            made.services.loadSettings = {
                var config = base()
                config.codingLanguage = "python"
                return config
            }
            let pack = python
            made.services.suggestions.codingPacks = { [pack] }
            made.services.suggestions.settings = { SuggestionsSettings() }
            made.services.suggestions.cacheFolder = nil
            made.passwordField = { false }
            made.applySettings()
        }

        /// A key down as the app hands it over: whether the input method took it; one it didn't take, the app types (text
        /// only: never Return's, Tab's or an arrow's).
        @discardableResult
        static func press(_ name: String, into page: OffMainField) -> Bool {
            let (characters, code) = keys[name] ?? (name, name.first.flatMap { codes[$0] } ?? 0)
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                         timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
                                         characters: characters, charactersIgnoringModifiers: characters,
                                         isARepeat: false, keyCode: code)!
            let handled = controller.handle(event, client: page)
            let text = characters.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value != 0x7F && !(0xF700...0xF8FF).contains($0.value) }
            if !handled, text { page.insertText(characters, replacementRange: NSRange(location: NSNotFound, length: 0)) }
            return handled
        }

        static func type(_ letters: String, into page: OffMainField) {
            for letter in letters { press(String(letter), into: page) }
        }

        /// The page's field (Chrome's: one client for A and B) activated in Code, Accessibility telling "A" has the
        /// focus; a moment later `word` typed (held, its rows showing), and a while for the element to be told.
        static func word(_ word: String = "pr", row: String = "print") -> OffMainField {
            let page = OffMainField()
            page.app = "com.google.Chrome"
            make(for: page)
            KeptDrafts.element.set("A")
            controller.activateServer(page)
            composer.setInput(.code)
            // Whether the field is a password field is asked as it takes the focus, the answer back a moment later (Code
            // holds no word in a field not told yet): a person's first key comes after that.
            OffMain.pump(0.3)
            type(word, into: page)
            OffMain.pump(3) { panel && rows.split(separator: ",").contains { $0 == row } }
            OffMain.pump(0.3)
            OffMain.say("inCode", composer.input == .code)
            OffMain.say("composingInA", composer.isComposing)
            OffMain.say("wordInA", composer.codeWord ?? "")
            OffMain.say("panelInA", panel)
            OffMain.say("rowsInA", rows)
            OffMain.say("chosenInA", controller.session.panelModel().highlighted.map(String.init) ?? "none")
            OffMain.say("typedInA", page.document)
            OffMain.say("clientIsThePage", controller.client() === page)
            return page
        }

        /// What is left a moment after the focus moved (or not), before any key.
        static func afterAWhile(_ page: OffMainField) {
            FieldChange.personsPause()
            OffMain.say("composing", composer.isComposing)
            OffMain.say("word", composer.codeWord ?? "")
            OffMain.say("kept", controller.session.keepsDraft)
            OffMain.say("panel", panel)
            OffMain.say("rows", rows)
            OffMain.say("typedBeforeKey", page.document)
        }

        /// Return, and what it put in.
        static func pressReturn(_ page: OffMainField) {
            OffMain.say("returnHandled", press("return", into: page))
            OffMain.pump(0.3)
            OffMain.say("typed", page.document)
            OffMain.say("panelAfterReturn", panel)
            OffMain.say("composingAfterKeys", composer.isComposing)
        }

        /// The focus to B, told by nothing but Accessibility; what is left, then `key` in B, then Return.
        static func change(_ key: String) {
            let page = word()
            KeptDrafts.element.set("B")
            afterAWhile(page)
            OffMain.say("keyHandled", press(key, into: page))
            OffMain.pump(0.3)
            OffMain.say("panelAfterKey", panel)
            OffMain.say("rowsAfterKey", rows)
            OffMain.say("typedAfterKey", page.document)
            pressReturn(page)
        }

        /// "de" in A, ↓ (its second row chosen), the focus to B, then Return.
        static func moved() {
            let page = word("de", row: "def")
            press("down", into: page)
            OffMain.pump(0.1)
            OffMain.say("movedInA", controller.session.panelModel().highlighted.map(String.init) ?? "none")
            KeptDrafts.element.set("B")
            afterAWhile(page)
            pressReturn(page)
        }

        /// The focus still in A: what is there a while later, then Return.
        static func same() {
            let page = word()
            KeptDrafts.element.set("A")
            afterAWhile(page)
            pressReturn(page)
        }

        /// A real click (the global monitor's) with the word held in its own field, then Return.
        static func click() {
            let page = word()
            controller.pointerDown()
            OffMain.pump(0.3)
            OffMain.say("composing", composer.isComposing)
            OffMain.say("panel", panel)
            OffMain.say("rows", rows)
            OffMain.say("typed", page.document)
            OffMain.say("returnHandled", press("return", into: page))
            OffMain.pump(0.2)
            OffMain.say("typedAfterReturn", page.document)
        }

        /// A's word and rows ended in B; "de" typed in B, its rows, then Return.
        static func newWord() {
            let page = word()
            KeptDrafts.element.set("B")
            FieldChange.personsPause()
            OffMain.say("endedInB", !composer.isComposing && !panel && rows.isEmpty && page.document.isEmpty)
            type("de", into: page)
            OffMain.pump(3) { panel && rows.split(separator: ",").contains { $0 == "def" } }
            OffMain.say("wordInB", composer.codeWord ?? "")
            OffMain.say("panelInB", panel)
            OffMain.say("rowsInB", rows)
            press("return", into: page)
            OffMain.pump(0.3)
            OffMain.say("typed", page.document)
        }

        static func run(_ way: String) -> Bool {
            let parts = way.components(separatedBy: ":")
            switch parts.first {
            case "change" where parts.count == 2 && keys[parts[1]] != nil: change(parts[1])
            case "moved": moved()
            case "same": same()
            case "click": click()
            case "new-word": newWord()
            default: return false
            }
            return true
        }
    }

    MainActor.assumeIsolated {
        guard FieldCode.run(arguments.first ?? "") else {
            print("FAIL way \(arguments.first ?? "")")
            exit(3)
        }
        fflush(stdout)
        exit(0)
    }

    """#
}

/// The child this suite's ways run in: compiled once, run once for each.
enum FieldChangeEndsSuggestionsChild {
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
        let home = TestScratch.temporary("fieldcode-home-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(["CFFIXED_USER_HOME": home.path, "HOME": home.path]) { $1 }
        let log = TestScratch.temporary("fieldcode-\(UUID().uuidString).log")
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
    /// FieldChangeDropsNotCommitsAcceptanceTests' (IMK's client the page, its controller's set-up),
    /// FieldChangeEndsDraftAcceptanceTests' (its engine, the person's pause) and ControllerOffMainTests' (the fields and
    /// the controller's set-up they share).
    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("fieldcode-child-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `\(dispatch.dropFirst().dropLast())`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        let harnesses = KeptDraftControllerTests.harness + FieldChangeEndsSuggestionsAcceptanceTests.harness
            + FieldChangeDropsNotCommitsAcceptanceTests.harness + FieldChangeEndsDraftAcceptanceTests.harness
            + ControllerOffMainChild.harness
        try (String(main[..<cut.upperBound]) + harnesses).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("fieldcode")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else { throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n\(swift.output)") }
        return executable
    }
}
