import AllInOneIMETestSupport
import Foundation
import Testing

// PR #211 ("WeChat: a command takes the selection and never loses it"), its review's ask: what the keys of a command
// leave in the field, app by app, as the input method's controller answers them (the real one: Sources/AllInOneIME
// compiled into a child with main.swift's dispatch replaced, as ControllerOffMainTests and Review076P2MacTests do it).
// Written from the behaviour (CHANGELOG 0.7.6, the core's WeChatSelectionAcceptanceTests and
// SelectionCollapsedByKeyMarkAcceptanceTests), not from the controller's code:
//
// 1. Slack (an Electron app, not WeChat), "hello" selected: the trigger key, then Esc. The draft starts on the
//    selection; Esc ends it and is the input method's (the session takes it); nothing is left marked in the field, no
//    marked space took the selected text's place, "hello" is there as it was. In an empty field the same: nothing left.
// 2. The same with the trigger, a command (a snippet, `@bold`: `**{selection}**`, nothing leaves the Mac) and Return:
//    the result in place of the selection, nothing left marked.
// 3. WeChat (Accessibility tells no field; its field types a key the input method took when nothing went in during
//    it): the trigger (`@`, or `~` as the trigger) with "hello" selected marks the selected text in its own place during
//    the key and commits it as it was (the cursor right after it), the key not typed; Esc leaves "hello" as it is. In an
//    empty message box (no range told) the trigger marks one space during the key and nothing is left after it, nor
//    after Esc.
// 4. TextEdit (a native field): nothing is marked for any of those keys, the selection stays selected; as before.
//
// The fields are the child's own objects (`MarkField`), each modelling its app: marked or inserted text goes in place of
// the replacement range given, else of the marked text, else of the selection; a key the input method doesn't take is
// typed by the app; WeChat's field also types a key the input method took during which nothing was marked or put in.
// The child's home is a folder of the test's; no key tap, no Accessibility, the panel drawn invisible: nothing is typed
// into another app, nothing leaves the Mac.

@Suite(.serialized)
struct CommandKeyMarkAcceptanceTests {
    typealias Report = CommandKeyMarkChild.Report

    /// Nothing marked in the field after the key, and no space marked during it.
    static func noMarkedSpace(_ report: Report, _ step: String) -> Bool {
        report[step + ".markedAfter"] == "" && !(report[step + ".marks"] ?? "").contains("\" \"@")
    }

    // MARK: 1. Slack: trigger, then Esc

    @Test func slackEscOnACommandOnTheSelectionLeavesTheTextAndNoMarkedSpace() throws {
        let report = try CommandKeyMarkChild.run("slack-selection-esc")
        #expect(report["trigger.handled"] == "true" && report["trigger.onSelection"] == "hello"
                && report["trigger.draftInPanel"] == "true", "the draft didn't start on the selection: \(report)")
        #expect(report["trigger.text"] == "hello" && Self.noMarkedSpace(report, "trigger"), "\(report)")
        #expect(report["esc.handled"] == "true", "Esc ends the draft and is the input method's: \(report)")
        #expect(Self.noMarkedSpace(report, "esc"), "a space marked during Esc, or text left marked: \(report)")
        #expect(report["esc.text"] == "hello", "the selected text isn't as it was: \(report)")
        #expect(report["esc.composing"] == "false" && report["esc.draftInPanel"] == "false", "\(report)")
    }

    @Test func slackEscOnADraftInAnEmptyFieldLeavesNothing() throws {
        let report = try CommandKeyMarkChild.run("slack-empty-esc")
        #expect(report["trigger.handled"] == "true" && report["trigger.composing"] == "true", "\(report)")
        #expect(report["trigger.text"] == "" && report["trigger.markedAfter"] == "", "\(report)")
        #expect(report["esc.handled"] == "true" && report["esc.composing"] == "false", "\(report)")
        #expect(report["esc.text"] == "" && report["esc.markedAfter"] == "", "something left in the field: \(report)")
    }

    // MARK: 2. Slack: trigger, a command, Return

    @Test func slackReturnOnACommandOnTheSelectionPutsTheResultInAndNoMarkedSpace() throws {
        let report = try CommandKeyMarkChild.run("slack-selection-return")
        #expect(report["trigger.onSelection"] == "hello" && report["trigger.text"] == "hello", "\(report)")
        #expect(report["typed.text"] == "hello" && report["typed.markedAfter"] == "", "\(report)")
        #expect(report["return.handled"] == "true", "\(report)")
        #expect(report["return.text"] == "**hello**", "the result isn't in place of the selection: \(report)")
        #expect(Self.noMarkedSpace(report, "return"), "a space marked during Return, or text left marked: \(report)")
        #expect(report["return.composing"] == "false", "\(report)")
    }

    @Test func slackReturnOnACommandInAnEmptyFieldLeavesNoMarkedSpace() throws {
        let report = try CommandKeyMarkChild.run("slack-empty-return")
        #expect(report["return.handled"] == "true" && report["return.composing"] == "false", "\(report)")
        #expect(report["return.text"] == "****" && report["return.markedAfter"] == "", "\(report)")
    }

    // MARK: 3. WeChat

    @Test(arguments: ["@", "~"])
    func weChatTriggerMarksTheSelectionAndEscLeavesItUnchanged(_ trigger: String) throws {
        let report = try CommandKeyMarkChild.run("wechat-selection-esc", trigger: trigger)
        #expect(report["trigger.handled"] == "true" && report["trigger.onSelection"] == "hello"
                && report["trigger.draftInPanel"] == "true", "the draft didn't start on the selection: \(report)")
        #expect(report["trigger.marks"] == "\"hello\"@0+5", "the selection isn't what was marked during the key: \(report)")
        #expect(report["trigger.typedByApp"] == "", "WeChat typed the key: \(report)")
        #expect(report["trigger.text"] == "hello" && report["trigger.markedAfter"] == "", "not committed as it was: \(report)")
        #expect(report["trigger.selection"] == "5,0", "the cursor isn't right after the selected text: \(report)")
        #expect(report["esc.handled"] == "true", "\(report)")
        #expect(report["esc.text"] == "hello" && report["esc.markedAfter"] == "", "the selected text changed: \(report)")
        #expect(report["esc.typedByApp"] == "" && report["esc.composing"] == "false", "\(report)")
    }

    @Test(arguments: ["@", "~"])
    func weChatTriggerInAnEmptyBoxMarksOneSpaceAndEscLeavesNothing(_ trigger: String) throws {
        let report = try CommandKeyMarkChild.run("wechat-empty-esc", trigger: trigger)
        #expect(report["trigger.handled"] == "true" && report["trigger.composing"] == "true", "\(report)")
        #expect(report["trigger.marks"] == "\" \"@none", "not one space marked during the key: \(report)")
        #expect(report["trigger.typedByApp"] == "", "WeChat typed the key: \(report)")
        #expect(report["trigger.text"] == "" && report["trigger.markedAfter"] == "", "something left: \(report)")
        #expect(report["esc.handled"] == "true" && report["esc.composing"] == "false", "\(report)")
        #expect(report["esc.text"] == "" && report["esc.markedAfter"] == "", "something left after Esc: \(report)")
    }

    @Test func weChatReturnOnACommandOnTheSelectionPutsTheResultIn() throws {
        let report = try CommandKeyMarkChild.run("wechat-selection-return")
        #expect(report["trigger.onSelection"] == "hello" && report["trigger.text"] == "hello", "\(report)")
        #expect(report["typed.text"] == "hello" && report["typed.markedAfter"] == "", "a letter of the command leaked: \(report)")
        #expect(report["return.handled"] == "true", "\(report)")
        #expect(report["return.text"] == "**hello**" && report["return.markedAfter"] == "", "\(report)")
    }

    // MARK: 4. TextEdit: nothing marked, as before

    @Test func textEditMarksNothingForTheKeysOfACommandOnTheSelection() throws {
        let report = try CommandKeyMarkChild.run("native-selection-esc")
        #expect(report["trigger.handled"] == "true" && report["trigger.onSelection"] == "hello"
                && report["trigger.draftInPanel"] == "true", "\(report)")
        #expect(report["trigger.marks"] == "" && report["trigger.markedAfter"] == "", "marked during the trigger: \(report)")
        #expect(report["trigger.text"] == "hello" && report["trigger.selection"] == "0,5", "the selection changed: \(report)")
        #expect(report["esc.handled"] == "true" && report["esc.marks"] == "" && report["esc.markedAfter"] == "", "\(report)")
        #expect(report["esc.text"] == "hello" && report["esc.selection"] == "0,5", "the selection changed: \(report)")
    }

    @Test func textEditMarksNothingForTheTriggerInAnEmptyField() throws {
        let report = try CommandKeyMarkChild.run("native-empty-esc")
        #expect(report["trigger.handled"] == "true" && report["trigger.composing"] == "true", "\(report)")
        #expect(report["trigger.calls"] == "", "the field was written to during the trigger: \(report)")
        #expect(report["esc.calls"] == "" && report["esc.text"] == "", "\(report)")
    }

    @Test func textEditReturnOnACommandOnTheSelectionPutsTheResultIn() throws {
        let report = try CommandKeyMarkChild.run("native-selection-return")
        #expect(report["typed.marks"] == "" && report["typed.text"] == "hello", "\(report)")
        #expect(report["return.marks"] == "" && report["return.text"] == "**hello**", "\(report)")
    }
}

enum CommandKeyMarkChild {
    struct Failure: Error, CustomStringConvertible { var description: String }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    /// What the child told: its "KV key value" lines (the value base64), and all it wrote.
    struct Report: CustomStringConvertible {
        var values: [String: String]
        var output: String
        subscript(key: String) -> String? { values[key] }
        var description: String { values.keys.sorted().map { "\($0)=\(values[$0] ?? "")" }.joined(separator: ", ") }
    }

    /// The child run in `way`, `trigger` the command trigger.
    static func run(_ way: String, trigger: String = "@") throws -> Report {
        let executable = try compiled.get()
        let fm = FileManager.default
        let home = TestScratch.temporary("keymark-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        let log = home.appendingPathComponent("output.log")
        fm.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = executable
        process.arguments = [way, trigger]
        process.environment = ProcessInfo.processInfo.environment.merging([
            "CFFIXED_USER_HOME": home.path, "HOME": home.path,
            "AWS_CONFIG_FILE": "/nonexistent", "AWS_SHARED_CREDENTIALS_FILE": "/nonexistent",
        ]) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(90)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        let output = { (try? String(contentsOf: log, encoding: .utf8)) ?? "" }
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.5)
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            throw Failure(description: "the child (\(way)) didn't finish in 90 s:\n\(output())")
        }
        let status = process.terminationReason == .uncaughtSignal ? 128 + process.terminationStatus : process.terminationStatus
        guard status == 0 else { throw Failure(description: "the child (\(way)) failed (\(status)):\n\(output())") }
        var values: [String: String] = [:]
        for line in output().split(separator: "\n") {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard fields.count == 3, fields[0] == "KV", let decoded = Data(base64Encoded: fields[2]) else { continue }
            values[fields[1]] = String(decoding: decoded, as: UTF8.self)
        }
        guard values["done"] == "true" else { throw Failure(description: "the child (\(way)) didn't finish its way:\n\(output())") }
        return Report(values: values, output: output())
    }

    private static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("keymark-child-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `\(dispatch.dropFirst().dropLast())`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + harness).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("keymark")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else {
            let errors = swift.output.split(separator: "\n").filter { $0.contains("error:") }
            throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n"
                          + (errors.isEmpty ? swift.output : errors.joined(separator: "\n")))
        }
        return executable
    }

    /// After main.swift's `let arguments = …`: the child's field and its ways.
    static let harness = #"""

    // MARK: - CommandKeyMark child (in place of main.swift's dispatch)

    /// A text field of `app`, as its app answers the input method: marked or inserted text goes in place of the
    /// replacement range given, else of the marked text, else of the selection; the cursor after what went in (marked
    /// text: where its selection puts it). Each call is kept, with whether it came during the key (`duringKey`).
    /// `tellsNoRangeWhenEmpty`: empty, it tells no range and reads nothing back (WeChat's empty message box).
    final class MarkField: NSObject, IMKTextInput {
        struct Call {
            var duringKey: Bool
            var marks: Bool
            var range: NSRange
            var text: String
            var said: String {
                let where_ = range.location == NSNotFound ? "none" : "\(range.location)+\(range.length)"
                return "\(duringKey ? "key" : "after"):\(marks ? "mark" : "insert"):\(String(reflecting: text))@\(where_)"
            }
        }

        let app: String
        var tellsNoRangeWhenEmpty = false
        private(set) var text = ""
        private(set) var selection = NSRange(location: 0, length: 0)
        private(set) var marked: NSRange?
        private(set) var calls: [Call] = []
        var duringKey = false

        init(app: String) { self.app = app }

        func start(_ text: String, selected: NSRange) { (self.text, selection, marked) = (text, selected, nil) }

        var markedText: String { marked.map { (text as NSString).substring(with: $0) } ?? "" }

        /// The app types `characters` in place of the selection (or of the marked text).
        func typed(_ characters: String) {
            let at = put(characters, replacing: NSRange(location: NSNotFound, length: 0))
            (marked, selection) = (nil, NSRange(location: at.location + (characters as NSString).length, length: 0))
        }

        private static func plain(_ value: Any?) -> String { (value as? NSAttributedString)?.string ?? value as? String ?? "" }

        private func put(_ string: String, replacing given: NSRange) -> NSRange {
            let whole = text as NSString
            var range = given.location != NSNotFound ? given : marked ?? selection
            if range.location == NSNotFound || NSMaxRange(range) > whole.length { range = NSRange(location: whole.length, length: 0) }
            text = whole.replacingCharacters(in: range, with: string)
            return range
        }

        func insertText(_ string: Any!, replacementRange: NSRange) {
            let s = Self.plain(string)
            calls.append(Call(duringKey: duringKey, marks: false, range: replacementRange, text: s))
            let at = put(s, replacing: replacementRange)
            (marked, selection) = (nil, NSRange(location: at.location + (s as NSString).length, length: 0))
        }
        func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
            let s = Self.plain(string)
            calls.append(Call(duringKey: duringKey, marks: true, range: replacementRange, text: s))
            let at = put(s, replacing: replacementRange)
            let length = (s as NSString).length
            marked = length == 0 ? nil : NSRange(location: at.location, length: length)
            selection = NSRange(location: at.location + min(selectionRange.location, length), length: 0)
        }
        func selectedRange() -> NSRange {
            tellsNoRangeWhenEmpty && text.isEmpty ? NSRange(location: NSNotFound, length: 0) : selection
        }
        func markedRange() -> NSRange { marked ?? NSRange(location: NSNotFound, length: 0) }
        func attributedSubstring(from range: NSRange) -> NSAttributedString! {
            let whole = text as NSString
            guard range.location != NSNotFound, NSMaxRange(range) <= whole.length else { return nil }
            return NSAttributedString(string: whole.substring(with: range))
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
        func uniqueClientIdentifierString() -> String! { "keymark-\(app)" }
        func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { nil }
        func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect {
            NSRect(x: 420, y: 560, width: 1, height: 18)
        }
    }

    @MainActor
    enum KeyMarks {
        static let slack = "com.tinyspeck.slackmacgap", weChat = "com.tencent.xinWeChat", textEdit = "com.apple.TextEdit"
        static var controller: AllInOneIMEInputController!

        static func say(_ key: String, _ value: Any) {
            print("KV\t\(key)\t" + Data("\(value)".utf8).base64EncodedString())
            fflush(stdout)
        }

        static func pump(_ seconds: TimeInterval) {
            let deadline = Date().addingTimeInterval(seconds)
            while Date() < deadline { RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.002)) }
        }

        /// A controller of English only, `trigger` the command trigger, the snippet `@bold` (`**{selection}**`) its own
        /// command; Slack and WeChat told as Chromium or Electron apps (WeChat is: #193), TextEdit not. Slack and
        /// TextEdit tell no password field; WeChat's Accessibility tells nothing (unknown); secure input is off.
        static func make(trigger: String) {
            guard let made = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else {
                print("FAIL no input controller")
                exit(3)
            }
            controller = made
            var config = Config.default
            config.setOrder([Language.english])
            config.autocomplete = false
            config.findRaycastScripts = false
            config.commandTrigger = trigger
            var bold = CustomCommand(name: "bold", type: .snippet)
            bold.text = "**{selection}**"
            config.customCommands = [bold]
            LiveExtensions.shownFound = []
            controller.services.loadSettings = { config }
            controller.services.secureInputActive = { false }
            controller.applySettings()
            LearnedShared.store = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
            (GhostOverlay.invisible, CandidatePanel.invisible) = (true, true)
            KeyGuard.shared.disabled = true
            _ = NSApplication.shared
            controller.selectionByAccessibility = false
            controller.chromiumApp = { $0 == slack || $0 == weChat }
            controller.electronApp = { $0 == slack }  // Slack's tree woken as Slack's is, installed or not
            AllInOneIMEInputController.focusedFieldReaders.isSecure = { _ in nil }
        }

        /// `field` focused: the password field's answer in (`passwordField`: false; nil, WeChat's, Accessibility's
        /// "can't tell"), English typed.
        static func focus(_ field: MarkField) {
            if field.app == weChat {
                controller.passwordField = nil
            } else {
                controller.passwordField = { false }
            }
            controller.clientOverride = field
            controller.activateServer(field)
            pump(0.3)
            controller.composer.setInputMode(.english)
        }

        static let codes: [Character: UInt16] = ["b": 11, "o": 31, "l": 37, "d": 2]

        /// A key into `field` as its app hands it over, then the run loop's next turns: the app types it where the input
        /// method doesn't take it, and WeChat where it took it and nothing was marked or put in during it. What it did,
        /// told under `step` (only the last key of a step: its calls are all of the step's).
        static func press(_ characters: String, code: UInt16, flags: NSEvent.ModifierFlags = [], into field: MarkField,
                          step: String, from first: Int? = nil) {
            guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                               timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
                                               characters: characters, charactersIgnoringModifiers: characters,
                                               isARepeat: false, keyCode: code) else {
                print("FAIL no key event")
                exit(4)
            }
            let before = field.calls.count
            field.duringKey = true
            let handled = controller.handle(event, client: field)
            field.duringKey = false
            let during = field.calls[before...]
            let printable = characters.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value != 0x7F && $0.value < 0xF700 }
            var typedByApp = ""
            if printable, !handled || field.app == weChat && !during.contains(where: { !$0.text.isEmpty }) {
                field.typed(characters)
                typedByApp = characters
            }
            pump(0.2)
            let calls = field.calls[(first ?? before)...]
            say(step + ".handled", handled)
            say(step + ".calls", calls.map(\.said).joined(separator: "; "))
            say(step + ".marks", calls.filter { $0.duringKey && $0.marks && !$0.text.isEmpty }.map { call in
                String(reflecting: call.text) + "@" + (call.range.location == NSNotFound ? "none" : "\(call.range.location)+\(call.range.length)")
            }.joined(separator: "|"))
            say(step + ".typedByApp", typedByApp)
            say(step + ".text", field.text)
            say(step + ".markedAfter", field.markedText)
            let selected = field.selectedRange()
            say(step + ".selection", selected.location == NSNotFound ? "none" : "\(selected.location),\(selected.length)")
            say(step + ".composing", controller.composer.isComposing)
            say(step + ".draftInPanel", controller.composer.draftInPanel)
            say(step + ".onSelection", controller.composer.selection?.text ?? "")
        }

        static func trigger(_ trigger: String, into field: MarkField) {
            if trigger == "~" {
                press("~", code: 50, flags: .shift, into: field, step: "trigger")
            } else {
                press("@", code: 19, flags: .shift, into: field, step: "trigger")
            }
        }

        /// "bold" typed into the draft, then Return.
        static func boldThenReturn(into field: MarkField) {
            let first = field.calls.count
            for (index, letter) in "bold".enumerated() {
                press(String(letter), code: codes[letter] ?? 0, into: field, step: index == 3 ? "typed" : "letter\(index)",
                      from: index == 3 ? first : nil)
            }
            press("\r", code: 36, into: field, step: "return")
        }

        static func run(_ way: String, trigger: String) {
            make(trigger: trigger)
            let parts = way.split(separator: "-").map(String.init)
            guard parts.count == 3 else {
                print("FAIL unknown way \(way)")
                exit(2)
            }
            let app = ["slack": slack, "wechat": weChat, "native": textEdit][parts[0]] ?? textEdit
            let field = MarkField(app: app)
            field.tellsNoRangeWhenEmpty = app == weChat
            if parts[1] == "selection" { field.start("hello", selected: NSRange(location: 0, length: 5)) }
            focus(field)
            self.trigger(trigger, into: field)
            if parts[2] == "esc" {
                press("\u{1B}", code: 53, into: field, step: "esc")
            } else {
                boldThenReturn(into: field)
            }
            say("done", true)
        }
    }

    MainActor.assumeIsolated {
        KeyMarks.run(arguments.first ?? "", trigger: arguments.count > 1 ? arguments[1] : "@")
    }
    exit(0)
    """#
}
