import AllInOneIMETestSupport
import Foundation
import Testing

// The review of PR #225 (Obsidian's kept draft and untold selection, 0.7.6), each test one finding:
// 1. Slack's empty message box tells "\n" selected: a command there goes in as before, in its place, never after it.
// 2. A tree woken a while ago that tells no element costs no wait on each "@" (the keys after it are parked meanwhile);
//    an app that tells no field (WeChat, among the Chromium apps) is never woken nor waited for, nor its keys marked
//    after an untold selection.
// 3. A result typed out (`typeOut`) on an untold selection starts after it, never in its place.
// 4. The system-wide focused element stands in for the app's only where it is that app's: as the focus moves from one
//    app to another it may be the app's before.
// 5. In a Chromium or Electron app, only "no element told at all" (Obsidian's tree asleep), then and now, brings a kept
//    draft back with no field told: an element told that is no text field (a page's web area), or whose subrole wasn't
//    read, drops it, as before 0.7.6.
// Round 2: a command whose ⏎ was parked for the selection read after its trigger, results typed out, in an Electron
// field whose inserts go in a moment later: read with a selection, its result typed from where the selection was,
// never after the range the field still tells for a moment; read with none, after the selection no one read.
//
// The child is the Obsidian acceptance tests' (Acceptance/ObsidianAcceptanceHarness.swift's C stand-ins for
// Accessibility, Acceptance/ObsidianAcceptanceChild.swift's controller, field and helpers), used as it is, with these
// ways in place of its dispatch: nothing under Acceptance/ is changed. Nothing is typed into another app.

@Suite(.serialized)
struct ObsidianFix1Tests {
    static func run(_ way: String) throws -> ObsidianChild.Report { try ObsidianFix1Child.run(way) }

    /// Finding 1: "~bold" in Slack's empty message box ("\n", all of it selected: no selection, `Selection.isNone`):
    /// nothing marked after the "\n", the result in its place as before 0.7.6 (no line break before it), and ⏎ kept from
    /// the page.
    @Test func aCommandInSlacksEmptyMessageBoxGoesInAsBefore() throws {
        let report = try Self.run("slack-empty")
        #expect(report["document"] == "****", "a line break left before the result: \(report)")
        #expect(report["logInsertedAtTheCaret"] == "false", "\(report)")
        #expect(!(report["typingCalls"] ?? "").contains("@{1, 0}"), "a key marked after the \"\\n\": \(report)")
        #expect(report["returnReachedPage"] == "false", "\(report)")
    }

    /// Finding 2: the tree woken as the field took the focus tells no element (no field focused there): the "@" read
    /// after it asks once and doesn't wait half a second for one (0.5 s before the fix, every "@").
    @Test func anAwakeTreeThatTellsNoElementIsNotWaitedFor() throws {
        let report = try Self.run("awake-no-element")
        let settled = Double(report["settled"] ?? "") ?? 9
        #expect(settled < 0.3, "the selection read waited \(settled) s: \(report)")
        #expect(report["manualSets"] == "1", "\(report)")
    }

    /// Finding 2: WeChat, told as a Chromium app, tells no field: its tree is never woken nor waited for (the password
    /// field, the selection, the kept draft's reads), and a key of a command there marks nothing after an untold
    /// selection; Obsidian's are.
    @Test func weChatIsNeitherWokenNorMarkedAfterAnUntoldSelection() throws {
        let report = try Self.run("awake-no-element")
        #expect(report["wakesElectron"] == "true" && report["wakesWeChat"] == "false", "\(report)")
        #expect(report["weChatFieldAppWakes"] == "false", "\(report)")
        #expect(report["untoldEndElectron"] == "{5, 0}" && report["untoldEndWeChat"] == "nil", "\(report)")
    }

    /// Finding 3: `hello` selected, no selection read (Obsidian's tree asleep, IMK telling none), results typed out, the
    /// keys handed over by the key tap (which marks nothing: the selection stays selected): the snippet is typed after
    /// `hello`, its first character with an empty range there, never in its place.
    @Test func aResultTypedOutOnAnUntoldSelectionKeepsIt() throws {
        let report = try Self.run("typeout")
        #expect(report["beforeReturn"] == "hello|{0, 5}", "the test missed its moment (the selection not there): \(report)")
        #expect(report["document"] == "hello****", "\(report)")
        #expect((report["typeOutCalls"] ?? "").hasPrefix("insert *@{5, 0}"), "\(report)")
        #expect(report["logInsertedAtTheCaret"] == "true", "\(report)")
    }

    /// Finding 4: Obsidian's tree asleep, the system-wide element still another app's text field (pid 1) with text
    /// selected: that text is never read as Obsidian's selection, and `hello` stays; the same element of Obsidian's own
    /// process is read.
    @Test func anotherAppsSystemWideElementIsNotReadAsTheSelection() throws {
        let other = try Self.run("other-app-sys")
        #expect(other["selectionRead"] == "" && other["logSelectionReadAX"] == "false", "\(other)")
        #expect(other["document"] == "hello****", "\(other)")
        let own = try Self.run("own-app-sys")
        #expect(own["selectionRead"] == "hello" && own["document"] == "**hello**", "\(own)")
    }

    /// Finding 4: Obsidian's tree asleep, the system-wide element another app's text field at the draft's start and
    /// another one of that app on return: neither is taken for Obsidian's field (no element told, either time), and the
    /// kept draft comes back (it was dropped as "another element has the focus").
    @Test func anotherAppsSystemWideElementIsNotTheKeptDraftsField() throws {
        let report = try Self.run("kept-other-app-sys")
        #expect(report["keptOnLeave"] == "true", "\(report)")
        #expect(report["restored"] == "true", "\(report)")
    }

    /// Finding 5: the app's focused element is the page's web area (no text field), at the draft's start and on return:
    /// the draft goes, as before 0.7.6; an element told whose field can't be told (its subrole not read) too; no element
    /// at all, either time, brings it back.
    @Test(arguments: [("kept-web-area", false), ("kept-element-no-field", false), ("kept-no-element", true)])
    func onlyNoElementToldBringsAChromiumDraftBack(_ way: String, _ back: Bool) throws {
        let report = try Self.run(way)
        #expect(report["keptOnLeave"] == "true", "\(report)")
        #expect(report["restored"] == "\(back)", "\(report)")
        if !back {
            #expect((report["drops"] ?? "").contains("the kept draft is dropped (another element has the focus, or none told)"),
                    "\(report)")
        }
    }

    /// Round 2: "~bold" ⏎ typed before the selection read after "~" is answered (⏎ parked for it), results typed out, in
    /// an Electron field whose inserts go in a moment later (`LateField`). Accessibility then tells `hello` selected: the
    /// result goes in its place, typed from where it was, never after the range the field still tells for a moment
    /// (`{5, 0}`, five units past the caret once `hello` is out: `**hello**` inside " world").
    @Test func aParkedCommandOnASelectionReadLateTypesItsResultInItsPlace() throws {
        let report = try Self.run("parked-told")
        #expect(report["parked"] == "true", "the test missed its moment (⏎ not parked for the read): \(report)")
        #expect(report["logSelectionReadAX"] == "true", "premise: \(report)")
        #expect(report["document"] == "**hello** world", "\(report)")
        let calls = (report["calls"] ?? "").components(separatedBy: " | ")
        #expect(calls.prefix(2) == ["insert @{NotFound}", "insert *@{NotFound}"], "\(report)")
        #expect(report["logInsertedAtTheCaret"] == "false", "\(report)")
    }

    /// Round 2, as before it: the same with no selection read (Obsidian's element tells no field): the read settles with
    /// none, and the result typed out goes after `hello`, which the field still selects, never in its place.
    @Test func aParkedCommandWithNoSelectionReadKeepsTheUntoldSelection() throws {
        let report = try Self.run("parked-untold")
        #expect(report["parked"] == "true", "the test missed its moment (⏎ not parked for the read): \(report)")
        #expect(report["logSelectionReadAX"] == "false", "premise: \(report)")
        #expect(report["document"] == "hello**** world", "\(report)")
        #expect((report["calls"] ?? "").hasPrefix("insert *@{5, 0}"), "\(report)")
        #expect(report["logInsertedAtTheCaret"] == "true", "\(report)")
    }
}

enum ObsidianFix1Child {
    static let compiled: Result<URL, Error> = Result { try compile() }

    /// The child run in `way`: what it said.
    static func run(_ way: String) throws -> ObsidianChild.Report {
        let executable = try compiled.get()
        let fm = FileManager.default
        let home = TestScratch.temporary("obsidian-fix1-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        let log = home.appendingPathComponent("output.log")
        fm.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = executable
        process.arguments = [way]
        process.currentDirectoryURL = ObsidianChild.repository
        process.environment = ProcessInfo.processInfo.environment.merging([
            "CFFIXED_USER_HOME": home.path, "HOME": home.path,
            "AWS_CONFIG_FILE": "/nonexistent", "AWS_SHARED_CREDENTIALS_FILE": "/nonexistent",
        ]) { $1 }
        (process.standardOutput, process.standardError) = (handle, handle)
        try process.run()
        let deadline = Date().addingTimeInterval(90)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        let output = { (try? String(contentsOf: log, encoding: .utf8)) ?? "" }
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.5)
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            throw ObsidianChild.Failure(description: "the child (\(way)) didn't finish in 90 s:\n\(output())")
        }
        var values: [String: String] = [:]
        for line in output().split(separator: "\n") where line.hasPrefix("KV\t") {
            let parts = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 3 else { continue }
            values[String(parts[1])] = Data(base64Encoded: String(parts[2])).flatMap { String(data: $0, encoding: .utf8) } ?? ""
        }
        guard process.terminationStatus == 0, process.terminationReason == .exit, values["FAIL"] == nil, !values.isEmpty else {
            throw ObsidianChild.Failure(description: "the child (\(way)) failed: \(values["FAIL"] ?? "")\n\(output())")
        }
        return ObsidianChild.Report(values: values)
    }

    /// Sources/AllInOneIME with the acceptance child's Swift, its dispatch replaced by `ways`, and its C stand-ins.
    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("obsidian-fix1-child-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = ObsidianChild.repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        let childDispatch = "MainActor.assumeIsolated { Obs.main() }"
        guard let cut = main.range(of: dispatch), ObsidianChild.swift.contains(childDispatch) else {
            throw ObsidianChild.Failure(description: "main.swift's or the acceptance child's dispatch line is gone")
        }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + ObsidianChild.swift.replacingOccurrences(of: childDispatch, with: ways))
            .write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let stubFile = scratch.appendingPathComponent("Stubs.c"), stubObject = scratch.appendingPathComponent("Stubs.o")
        try ObsidianChild.stubs.write(to: stubFile, atomically: true, encoding: .utf8)
        let clang = Process()
        clang.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        clang.arguments = ["clang", "-c", "-w", stubFile.path, "-o", stubObject.path]
        try clang.run()
        clang.waitUntilExit()
        guard clang.terminationStatus == 0 else { throw ObsidianChild.Failure(description: "compiling the C stand-ins failed") }
        let executable = scratch.appendingPathComponent("obsidian-fix1")
        let result = try SourceCompiler.compile(repository: ObsidianChild.repository, sources: [mainFile.path] + others,
                                                extraObjects: [stubObject.path], executable: executable, timeout: 900)
        guard result.status == 0 else {
            let errors = result.output.split(separator: "\n").filter { $0.contains("error:") }
            throw ObsidianChild.Failure(description: "compiling Sources/AllInOneIME with the child:\n"
                                        + (errors.isEmpty ? result.output : errors.joined(separator: "\n")))
        }
        return executable
    }

    /// The ways, in the acceptance child's `Obs` (its `make`, `selectionField`, `bold`, `startDraft`, `leaveAndReturn`).
    static let ways = #"""
/// An Electron app's field as its IMK client is (`ObsField`, wrapped): what is put in goes in a moment later, once the
/// call has returned (Electron hands it to its page), so right after an insert the field still tells what it had.
final class LateField: NSObject, IMKTextInput {
    let field: ObsField
    init(_ field: ObsField) { self.field = field }

    func insertText(_ string: Any!, replacementRange: NSRange) {
        let (field, text) = (field, ObsField.plain(string))
        DispatchQueue.main.async { field.insertText(text, replacementRange: replacementRange) }
    }
    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
        field.setMarkedText(string, selectionRange: selectionRange, replacementRange: replacementRange)
    }
    func selectedRange() -> NSRange { field.selectedRange() }
    func markedRange() -> NSRange { field.markedRange() }
    func attributedSubstring(from range: NSRange) -> NSAttributedString! { field.attributedSubstring(from: range) }
    func length() -> Int { field.length() }
    func characterIndex(for point: NSPoint, tracking mappingMode: IMKLocationToOffsetMappingMode,
                        inMarkedRange: UnsafeMutablePointer<ObjCBool>!) -> Int { NSNotFound }
    func attributes(forCharacterIndex index: Int, lineHeightRectangle lineRect: UnsafeMutablePointer<NSRect>!) -> [AnyHashable: Any]! {
        field.attributes(forCharacterIndex: index, lineHeightRectangle: lineRect)
    }
    func validAttributesForMarkedText() -> [Any]! { [] }
    func overrideKeyboard(withKeyboardNamed keyboardUniqueName: String!) {}
    func selectMode(_ modeIdentifier: String!) {}
    func supportsUnicode() -> Bool { true }
    func bundleIdentifier() -> String! { field.bundleIdentifier() }
    func windowLevel() -> CGWindowLevel { field.windowLevel() }
    func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { false }
    func uniqueClientIdentifierString() -> String! { field.uniqueClientIdentifierString() }
    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { nil }
    func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect {
        field.firstRect(forCharacterRange: aRange, actualRange: actualRange)
    }
}

extension Obs {
    static let weChat = "com.tencent.xinWeChat"

    /// The calls the field got from `from` on, joined.
    static func callsSince(_ from: Int) -> String { field.calls[from...].joined(separator: " | ") }

    /// Results typed out at once, no typos; the keys handed over by the key tap (`atTap`: nothing marked).
    static func typesOut() {
        var config = controller.services.loadSettings()
        (config.typeOut, config.typeOutMistakes) = (true, false)
        let settings = config
        controller.services.loadSettings = { settings }
        controller.applySettings()
        controller.typeOutSleep = { _ in }
        controller.atTap = true
    }

    /// `hello` selected and told through IMK unreadable, Obsidian's tree asleep for good (no selection read anywhere),
    /// results typed out (`typesOut`); "~bold" and ⏎.
    static func typeOut() {
        obsSleeps(app, -1)
        selectionField(app: electron, tells: .unreadable, passwordField: .some(false))
        typesOut()
        trigger()
        pump(3) { !controller.composer.selectionPending }
        type("bold")
        pump(0.3)
        say("beforeReturn", "\(field.text)|\(ObsField.shown(field.selection))")
        let before = field.calls.count
        press("\r", VirtualKey.returnKey)
        pump(2) { !controller.isTypingOut && field.text.filter { $0 == "*" }.count == 4 }
        pump(0.2)
        say("typeOutCalls", callsSince(before))
        say("document", field.text)
        say("logInsertedAtTheCaret", logLines().contains { $0.contains("inserted at the caret, selection not told") })
    }

    /// `hello` selected in "hello world", told through IMK unreadable, Obsidian's tree awake: its element tells `hello`
    /// selected (`told`) or no element (none read). What is put in goes in a moment later (`LateField`), results typed
    /// out (`typesOut`). "~bold" ⏎ typed with no run loop turn between the keys: the selection read after "~" (answered
    /// on the main queue) is still to come at ⏎, which is parked for it.
    static func parked(told: Bool) {
        if told {
            focus("obsidian-note", in: app, pid: pid)
            selected("hello", at: NSRange(location: 0, length: 5), in: "obsidian-note")
        }
        selectionField(app: electron, tells: .unreadable, passwordField: .some(false))
        field.text = "hello world"
        typesOut()
        controller.clientOverride = LateField(field)
        let before = field.calls.count
        var keys: [(String, UInt16, NSEvent.ModifierFlags)] = [("~", 0x32, .shift)]
        keys += "bold".map { (String($0), SelfTest.keyCodes[$0] ?? 0, []) }
        keys.append(("\r", VirtualKey.returnKey, []))
        for (characters, code, flags) in keys {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                                         windowNumber: 0, context: nil, characters: characters, charactersIgnoringModifiers: characters,
                                         isARepeat: false, keyCode: code)!
            _ = controller.handle(event, client: field)
        }
        say("parked", controller.composer.selectionPending)
        pump(3) { !controller.composer.selectionPending && !controller.isTypingOut && field.text.filter { $0 == "*" }.count == 4 }
        pump(0.3)
        say("calls", callsSince(before))
        say("document", field.text)
        let logs = logLines()
        say("logSelectionReadAX", logs.contains { $0.hasPrefix("selection read (AX") })
        say("logInsertedAtTheCaret", logs.contains { $0.contains("inserted at the caret, selection not told") })
    }

    /// The tree woken as the field took the focus (the password field's read), telling no element; the "@" read a while
    /// later timed. WeChat's and Obsidian's ways asked of the controller.
    static func awakeNoElement() {
        selectionField(app: electron, tells: .unreadable, passwordField: .some(false))
        pump(0.3)
        let start = ProcessInfo.processInfo.systemUptime
        trigger()
        pump(3) { !controller.composer.selectionPending }
        say("settled", String(format: "%.2f", ProcessInfo.processInfo.systemUptime - start))
        sayCalls()
        controller.chromiumApp = { $0 == electron || $0 == weChat }
        say("wakesElectron", controller.wakesTree(electron))
        say("wakesWeChat", controller.wakesTree(weChat))
        say("weChatFieldAppWakes", controller.fieldApp(weChat).chromium)
        let (weChatField, electronField) = (ObsField(app: weChat, tells: .unreadable), ObsField(app: electron, tells: .unreadable))
        for selected in [weChatField, electronField] {
            selected.text = "hello"
            selected.selection = NSRange(location: 0, length: 5)
        }
        controller.untoldSelection.command = true
        say("untoldEndWeChat", controller.untoldSelectionEnd(in: weChatField, key: true).map(ObsField.shown) ?? "nil")
        say("untoldEndElectron", controller.untoldSelectionEnd(in: electronField, key: true).map(ObsField.shown) ?? "nil")
    }

    /// A draft typed in Obsidian's field, left and back (`meanwhile`), the controller made first (`setUp` after that).
    static func keptDraft(setUp: () -> Void = {}, meanwhile: () -> Void = {}) {
        make()
        setUp()
        field = ObsField(app: electron)
        startDraft()
        leaveAndReturn(meanwhile: meanwhile)
        say("drops", logLines().filter { $0.hasPrefix("the kept draft is dropped") || $0.hasPrefix("back in the field") }
            .joined(separator: " ¶ "))
    }

    static func fix1(_ way: String) {
        obsTrusted(1)
        switch way {
        case "slack-empty":
            // Slack's empty message box: "\n", all of it selected, told through IMK and read back.
            selectionField(app: electron, tells: .readable, passwordField: .some(false))
            (field.text, field.selection) = ("\n", NSRange(location: 0, length: 1))
            bold()
        case "awake-no-element":
            awakeNoElement()
        case "typeout":
            typeOut()
        case "parked-told", "parked-untold":
            parked(told: way == "parked-told")
        case "other-app-sys", "own-app-sys":
            // #362: the system-wide focus is the focused application's own answer, so a field of Obsidian's process told
            // system-wide is told by its own element too: its tree is awake there (asleep, nothing could tell it).
            if way == "other-app-sys" { obsSleeps(app, -1) }
            focus("sys-field", in: "sys", role: "AXTextArea", pid: way == "own-app-sys" ? pid : 1)
            selected("hello", at: NSRange(location: 0, length: 5), in: "sys-field")
            selectionField(app: electron, tells: .unreadable, passwordField: .some(false))
            bold()
        case "kept-other-app-sys":
            obsSleeps(app, -1)
            focus("other-a", in: "sys", role: "AXTextField", pid: 1)
            keptDraft { focus("other-b", in: "sys", role: "AXTextField", pid: 1) }
        case "kept-web-area":
            focus("page", in: app, role: "AXWebArea", pid: pid)
            keptDraft()
        case "kept-element-no-field", "kept-no-element":
            // An element told whose field can't be told (a subrole read that failed), or none at all, each time.
            let told = way == "kept-element-no-field"
            keptDraft(setUp: { DraftKeeper.shared.readers.fieldIdentity = { _ in FieldRead(field: nil, told: told) } })
        default:
            fail("unknown way \(way)")
        }
    }
}

MainActor.assumeIsolated { Obs.fix1(arguments.first ?? "") }
"""#
}
